#!/usr/bin/env python3
"""Package same-run native output as genuine, non-production candidates."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile

from record_artifact_metadata import sha256


ROOT = Path(__file__).resolve().parents[2]
DIAGNOSTICS = ROOT / "build/ci/packaging"


def run(command: list[str], name: str, **kwargs) -> str:
    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, **kwargs)
    output = result.stdout or ""
    (DIAGNOSTICS / name).write_text(output, encoding="utf-8")
    print(output)
    if result.returncode:
        raise subprocess.CalledProcessError(result.returncode, command)
    return output


def download_tool(repo: str, asset_id: int, expected_name: str, destination: Path) -> None:
    """Use an audited upstream asset ID, not a moving download tag."""
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "QFLINote-CI"}
    token = os.environ.get("GH_TOKEN", "")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    url = f"https://api.github.com/repos/{repo}/releases/assets/{asset_id}"
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=90) as response:
        metadata = json.load(response)
    if metadata.get("id") != asset_id or metadata.get("name") != expected_name:
        raise ValueError("Pinned upstream tool asset identity changed.")
    # A public browser download avoids forwarding the workflow token through a
    # cross-host redirect. An upstream digest, when supplied, is mandatory.
    with urllib.request.urlopen(metadata["browser_download_url"], timeout=180) as response:
        with destination.open("wb") as output:
            shutil.copyfileobj(response, output)
    if destination.stat().st_size != metadata["size"] or metadata["size"] <= 0:
        raise ValueError("Pinned upstream tool download size differs.")
    digest = sha256(destination)
    if metadata.get("digest") and metadata["digest"] != f"sha256:{digest}":
        raise ValueError("Pinned upstream tool digest differs.")
    (DIAGNOSTICS / f"{destination.name}.json").write_text(json.dumps({
        "repository": repo, "assetId": asset_id, "name": expected_name,
        "sha256": digest, "upstreamDigest": metadata.get("digest"),
        "limitation": "Upstream did not publish a digest" if not metadata.get("digest") else "",
    }, indent=2) + "\n", encoding="utf-8")


def unpack_transport(platform: str) -> Path:
    directory = ROOT / "build/ci/transport"
    manifest = json.loads((directory / "transport.json").read_text(encoding="utf-8"))
    if (manifest["sourceRevision"] != os.environ["GITHUB_SHA"]
            or manifest["coreRevision"] != os.environ["CORE_REF"]
            or manifest["flutterRevision"] != os.environ["FLUTTER_REF"]
            or manifest["platform"] != platform):
        raise ValueError("Native transport is not bound to this source/core/toolchain/platform.")
    files = manifest["files"]
    if len(files) != 1 or files[0]["name"] != f"{platform}-native.tar.gz":
        raise ValueError("Unexpected native transport inventory.")
    record = files[0]
    payload = directory / record["name"]
    if payload.stat().st_size != record["bytes"] or sha256(payload) != record["sha256"]:
        raise ValueError("Native transport checksum mismatch.")
    destination = ROOT / "build/ci/unpacked"
    destination.mkdir(parents=True, exist_ok=True)
    with tarfile.open(payload, "r:gz") as archive:
        archive.extractall(destination, filter="data")
    return destination


def metadata(platform: str, files: list[Path], signing: str, limitation: str, installable: bool) -> None:
    output = ROOT / "dist" / platform / "candidate.json"
    command = [
        sys.executable, "tool/ci/record_artifact_metadata.py", "--root", ".", "--output", str(output),
        "--platform", platform, "--format", {"windows": "Inno Setup EXE", "linux": "AppImage",
        "macos": "DMG", "ios": "IPA", "android": "APK/AAB"}[platform],
        "--signing-state", signing, "--signing-limit", limitation,
        "--core-revision", os.environ["CORE_REF"], "--toolchain", os.environ["FLUTTER_REF"],
        "--blocker", "Production signing and platform acceptance remain unverified.",
    ]
    if installable:
        command.append("--installable")
    for path in files:
        command.extend(["--artifact", str(path)])
    run(command, "candidate-metadata.log")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=["android", "linux", "windows", "macos", "ios"])
    platform = parser.parse_args().platform
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise ValueError("Candidate packaging runs only in GitHub Actions.")
    DIAGNOSTICS.mkdir(parents=True, exist_ok=True)
    unpacked = unpack_transport(platform)
    output = ROOT / "dist" / platform
    output.mkdir(parents=True, exist_ok=True)
    tools = Path(os.environ["RUNNER_TEMP"]) / "qflinote-packaging"
    tools.mkdir(parents=True, exist_ok=True)

    if platform == "android":
        apk = unpacked / "build/app/outputs/flutter-apk/app-release.apk"
        aab = unpacked / "build/app/outputs/bundle/release/app-release.aab"
        for package, required in ((apk, "AndroidManifest.xml"), (aab, "BundleConfig.pb")):
            with zipfile.ZipFile(package) as archive:
                if required not in archive.namelist():
                    raise ValueError(f"Not a genuine Android package: {package.name}")
        files = []
        for package in (apk, aab):
            destination = output / f"QFLINote-android-debug-key-candidate{package.suffix}"
            shutil.copy2(package, destination)
            files.append(destination)
        metadata(platform, files, "candidate-debug-key", "Ephemeral runner debug key, not an upload/release key. AAB needs an APK delivery service.", False)
    elif platform == "windows":
        bundle = unpacked / "Release"
        if not (bundle / "qfli_note.exe").is_file():
            raise ValueError("Windows application bundle is absent.")
        installer = tools / "innosetup-7.1.1-x64.exe"
        download_tool("jrsoftware/issrc", 686090386, installer.name, installer)
        compiler_root = tools / "inno"
        run([str(installer), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", f"/DIR={compiler_root}"], "inno-install.log")
        run([str(compiler_root / "ISCC.exe"), f"/DBundleDir={bundle}", f"/DOutputDir={output}", "tool/ci/windows-installer.iss"], "inno-compile.log")
        candidate = output / "QFLINote-windows-x64-candidate.exe"
        if candidate.read_bytes()[:2] != b"MZ":
            raise ValueError("Inno Setup did not emit a PE installer.")
        metadata(platform, [candidate], "candidate-unsigned", "No Authenticode certificate. Windows may show an untrusted-publisher warning. Device installation is not verified.", False)
    elif platform == "linux":
        bundle = unpacked / "bundle"
        appdir = tools / "QFLINote.AppDir"
        shutil.copytree(bundle, appdir)
        (appdir / "AppRun").write_text('#!/bin/sh\nHERE="$(dirname "$(readlink -f "$0")")"\nexec "$HERE/qfli_note" "$@"\n', encoding="utf-8")
        (appdir / "AppRun").chmod(0o755)
        (appdir / "qfli_note").chmod(0o755)
        (appdir / "qflinote.desktop").write_text('[Desktop Entry]\nType=Application\nName=QFLINote\nExec=AppRun\nIcon=qflinote\nCategories=Office;TextEditor;\nTerminal=false\n', encoding="utf-8")
        shutil.copy2(ROOT / "assets/app_icon.png", appdir / "qflinote.png")
        tool = tools / "appimagetool-x86_64.AppImage"
        download_tool("AppImage/AppImageKit", 98605504, tool.name, tool)
        tool.chmod(0o755)
        candidate = output / "QFLINote-linux-x86_64-candidate.AppImage"
        environment = dict(os.environ, ARCH="x86_64", APPIMAGE_EXTRACT_AND_RUN="1")
        run([str(tool), str(appdir), str(candidate)], "appimage.log", env=environment)
        with candidate.open("rb") as stream:
            header = stream.read(16)
        if header[:4] != b"\x7fELF" or header[8:11] != b"AI\x02":
            raise ValueError("Packaging did not emit a type-2 AppImage.")
        candidate.chmod(0o755)
        metadata(platform, [candidate], "candidate-unsigned", "Unsigned. Compiled on Ubuntu 24.04; GTK and compatible glibc are required. Target installation is not verified.", False)
    elif platform == "macos":
        app = unpacked / "QFLINote.app"
        with (app / "Contents/Info.plist").open("rb") as stream:
            info = plistlib.load(stream)
        if info["CFBundleIdentifier"] != "com.azurekiln.qfli.note":
            raise ValueError("macOS bundle identity differs.")
        staging = tools / "dmg"
        staging.mkdir()
        shutil.copytree(app, staging / app.name, symlinks=True)
        (staging / "Applications").symlink_to("/Applications")
        candidate = output / "QFLINote-macos-candidate.dmg"
        run(["hdiutil", "create", "-volname", "QFLINote Candidate", "-srcfolder", str(staging), "-format", "UDZO", str(candidate)], "dmg-create.log")
        run(["hdiutil", "verify", str(candidate)], "dmg-verify.log")
        metadata(platform, [candidate], "candidate-no-developer-id", "No Developer ID or notarization. Xcode may apply a local ad-hoc signature; Gatekeeper acceptance is unverified.", False)
    else:
        app = unpacked / "Runner.app"
        with (app / "Info.plist").open("rb") as stream:
            info = plistlib.load(stream)
        if info["CFBundleIdentifier"] != "com.azurekiln.qfli.note":
            raise ValueError("iOS bundle identity differs.")
        payload = tools / "ios/Payload"
        payload.mkdir(parents=True)
        shutil.copytree(app, payload / app.name, symlinks=True)
        candidate = output / "QFLINote-ios-unsigned-non-installable-candidate.ipa"
        run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(payload), str(candidate)], "ipa-create.log")
        with zipfile.ZipFile(candidate) as archive:
            required = "Payload/Runner.app/Info.plist"
            if required not in archive.namelist() or "Payload/Runner.app/Runner" not in archive.namelist():
                raise ValueError("IPA lacks its genuine Payload application.")
        metadata(platform, [candidate], "candidate-unsigned-non-installable", "Unsigned IPA payload only. Not installable without Apple signing and a valid provisioning profile. No App Store export or device acceptance.", False)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, zipfile.BadZipFile, tarfile.TarError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

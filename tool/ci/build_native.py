#!/usr/bin/env python3
"""Compile real platform sources and retain bounded, checksummed transport."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile

from record_artifact_metadata import sha256


ROOT = Path(__file__).resolve().parents[2]
PLATFORMS = ("android", "linux", "windows", "macos", "ios")


def run(command: list[str], log_name: str) -> None:
    log = ROOT / "build/ci/native" / log_name
    log.parent.mkdir(parents=True, exist_ok=True)
    with log.open("w", encoding="utf-8") as output:
        result = subprocess.run(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT, text=True)
    print(log.read_text(encoding="utf-8", errors="replace"))
    if result.returncode:
        raise subprocess.CalledProcessError(result.returncode, command)


def require_file(relative: str) -> Path:
    path = ROOT / relative
    if not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Required fresh native output is missing or empty: {relative}")
    return path


def archive(path: Path, members: list[Path], base: Path) -> None:
    with tarfile.open(path, "w:gz") as output:
        for member in members:
            output.add(member, arcname=member.relative_to(base).as_posix(), recursive=True)
    if path.stat().st_size == 0:
        raise ValueError("Native archive is empty.")


def capture_native_outputs(platform: str, destination: Path) -> list[Path]:
    """Archive a bounded selection of real compiler/linker outputs only."""
    roots = {
        "android": [ROOT / "build/app/intermediates", ROOT / "build/app/tmp/kotlin-classes"],
        "linux": [ROOT / "build/linux/x64"],
        "windows": [ROOT / "build/windows/x64"],
        "macos": [ROOT / "build/macos/Build/Intermediates.noindex"],
        "ios": [ROOT / "build/ios/Build/Intermediates.noindex"],
    }[platform]
    suffixes = {
        ".class", ".jar", ".so", ".o", ".obj", ".a", ".lib", ".pdb", ".dSYM", ".swiftmodule",
        ".dia", ".d", ".ilk", ".tlog", ".linkfilelist", ".rsp", ".json",
    }
    selected: list[Path] = []
    total_bytes = 0
    max_files = 2000
    max_bytes = 128 * 1024 * 1024
    for root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*")):
            if not path.is_file() or path.is_symlink():
                continue
            if path.suffix.lower() not in suffixes and path.name not in {"link.txt", "build.ninja", "compile_commands.json"}:
                continue
            size = path.stat().st_size
            if len(selected) >= max_files or total_bytes + size > max_bytes:
                continue
            selected.append(path)
            total_bytes += size
    if not selected:
        raise ValueError(f"No compiler/linker intermediates found for {platform}.")
    archive_path = destination / f"{platform}-compiler-intermediates.tar.gz"
    archive(archive_path, selected, ROOT)
    return selected


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=PLATFORMS)
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise ValueError("Native builds run only in GitHub Actions.")
    flutter = shutil.which("flutter")
    if not flutter:
        raise ValueError("Flutter is absent from PATH.")
    platform = args.platform
    diagnostics = ROOT / "build/ci/native"
    transport = ROOT / "build/ci/transport"
    intermediates = ROOT / "build/ci/intermediates"
    for path in (diagnostics, transport, intermediates):
        path.mkdir(parents=True, exist_ok=True)
    base_arguments = ["--release", "--no-pub", f"--build-number={os.environ['GITHUB_RUN_NUMBER']}"]
    if platform == "android":
        run([flutter, "build", "apk", *base_arguments], "build-apk.log")
        run([flutter, "build", "appbundle", *base_arguments], "build-aab.log")
        members = [require_file("build/app/outputs/flutter-apk/app-release.apk"),
                   require_file("build/app/outputs/bundle/release/app-release.aab")]
        payload = transport / "android-native.tar.gz"
        archive(payload, members, ROOT)
        input_arguments = ["--input", "android/app/build.gradle.kts", "--input", "android/settings.gradle.kts",
                           "--input", "android/gradle/wrapper/gradle-wrapper.jar",
                           "--input", "android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt"]
    else:
        command = [flutter, "build", platform, *base_arguments]
        if platform == "ios":
            command.append("--no-codesign")
        run(command, f"build-{platform}.log")
        roots = {
            "linux": ROOT / "build/linux/x64/release/bundle",
            "windows": ROOT / "build/windows/x64/runner/Release",
            "macos": ROOT / "build/macos/Build/Products/Release/QFLINote.app",
            "ios": ROOT / "build/ios/iphoneos/Runner.app",
        }
        bundle = roots[platform]
        expected = {"linux": "qfli_note", "windows": "qfli_note.exe", "macos": "Contents/MacOS/QFLINote", "ios": "Runner"}
        require_file((bundle / expected[platform]).relative_to(ROOT).as_posix())
        payload = transport / f"{platform}-native.tar.gz"
        archive_base = ROOT / "build/windows/x64/runner" if platform == "windows" else bundle.parent
        archive(payload, [bundle], archive_base)
        input_arguments = ["--input", f"{platform}/{'Runner.xcodeproj/project.pbxproj' if platform in {'ios', 'macos'} else 'CMakeLists.txt'}"]
    run([
        sys.executable, "tool/ci/collect_native_inputs.py", "--root", ".",
        "--output", "build/ci/native/native-inputs.json", "--platform", platform,
        "--core-revision", os.environ["CORE_REF"], "--toolchain", os.environ["FLUTTER_REF"],
        "--input", "pubspec.yaml", "--input", "pubspec.lock", "--input", ".dart_tool/package_config.json",
        *input_arguments,
    ], "native-inputs.log")
    # Keep Flutter-generated intermediates, not a Dart/SDK dependency cache.
    flutter_build = ROOT / ".dart_tool/flutter_build"
    if not flutter_build.is_dir():
        raise ValueError("Flutter build intermediates were not generated.")
    archive(intermediates / "flutter-build.tar.gz", [flutter_build], ROOT)
    # Retain a deterministic, bounded sample of compiler/linker products. Do
    # not archive entire CMake, Xcode or Gradle build trees.
    captured_native = capture_native_outputs(platform, intermediates)
    generated = []
    for relative in (f"{platform}/flutter/generated_plugin_registrant.cc", f"{platform}/flutter/generated_plugin_registrant.h",
                     f"{platform}/flutter/generated_plugins.cmake", "android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java",
                     f"{platform}/Flutter/GeneratedPluginRegistrant.swift", f"{platform}/Runner/GeneratedPluginRegistrant.m",
                     f"{platform}/Runner/GeneratedPluginRegistrant.h"):
        path = ROOT / relative
        if relative.startswith(platform + "/") and path.is_file():
            generated.append(path)
    if generated:
        archive(intermediates / "generated-native-inputs.tar.gz", generated, ROOT)
    manifest = {
        "schemaVersion": 1,
        "sourceRevision": os.environ["GITHUB_SHA"],
        "coreRevision": os.environ["CORE_REF"],
        "flutterRevision": os.environ["FLUTTER_REF"],
        "platform": platform,
        "evidenceScope": "Native source compilation and transport only; not device acceptance or production signing",
        "files": [{"name": payload.name, "bytes": payload.stat().st_size, "sha256": sha256(payload)}],
    }
    (transport / "transport.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, sort_keys=True))
    native_manifest = {"files": [
        {"name": path.relative_to(intermediates).as_posix(), "bytes": path.stat().st_size, "sha256": sha256(path)}
        for path in sorted(intermediates.iterdir()) if path.is_file()
    ], "compilerInputFiles": len(captured_native), "compilerInputBytes": sum(path.stat().st_size for path in captured_native)}
    (diagnostics / "intermediate-checksums.json").write_text(json.dumps(native_manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(native_manifest, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

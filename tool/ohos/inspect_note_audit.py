"""Inspect an isolated Note audit HAP; static PASS never implies device acceptance."""

from __future__ import annotations

import argparse
from collections import Counter
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import struct
import subprocess
import tempfile
import zipfile

from collect_note_device_audit import build_environment


BUNDLE = "com.azurekiln.qfli.note.audit"
TARGET = "tool/note_device_audit_main.dart"
ASSETS = "resources/rawfile/flutter_assets/"
CONTENT_FILES = {
    "note_examples_blocks.json", "note_examples_documents.json",
    "note_examples_gfm.json", "note_examples_inline.json",
    "note_examples_languages.json", "note_examples_links.json",
    "note_examples_math.json", "note_examples_tables.json", "note_tutorials.json",
}
DEFINES = {
    "NOTE_AUDIT_BUILD_REVISION": "buildRevision",
    "NOTE_AUDIT_CORE_REVISION": "coreRevision",
    "NOTE_AUDIT_MANIFEST_SHA256": "manifestSha256",
    "NOTE_AUDIT_FLUTTER_VERSION": "flutterVersion",
    "NOTE_AUDIT_ENGINE_REVISION": "engineRevision",
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_digest(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8-sig"))


def run(*arguments: str | Path) -> str:
    result = subprocess.run([str(value) for value in arguments], capture_output=True,
                            text=True, encoding="utf-8", errors="replace", timeout=90)
    # SDK commands operate on ignored files and may emit the private UDID. Do
    # not include command output in a durable report or exception on failure.
    require(result.returncode == 0, f"SDK verification command failed: {arguments[2] if len(arguments) > 2 else arguments[0]}")
    return result.stdout


def check_archive_names(names: list[str]) -> None:
    require(all(count == 1 for count in Counter(names).values()), "Duplicate archive entry")
    require(all(name and not PurePosixPath(name).is_absolute()
                and ".." not in PurePosixPath(name).parts
                and "\\" not in name and ":" not in name for name in names),
            "Unsafe archive path")


def elf_machine(data: bytes) -> int:
    require(len(data) >= 64 and data[:6] == b"\x7fELF\x02\x01", "Expected a little-endian ELF64 library")
    return struct.unpack_from("<H", data, 18)[0]


def inspect(args: argparse.Namespace, report: dict) -> None:
    root = Path(__file__).resolve().parents[2]
    directory = args.build_directory.resolve()
    record = read_json(directory / "build.json")
    require(record["schemaVersion"] == 1, "Unsupported build record")
    require(record["bundleName"] == BUNDLE and record["target"] == TARGET, "Wrong audit bundle/entrypoint")
    require(record["metadataRestored"] is True and record["productionSigningProfileUnchanged"] is True,
            "Build did not confirm source metadata restoration")
    require(record["internetPermissionRemoved"] is True, "Build record permits Internet")
    require(record["deviceExecuted"] is False, "Build record must not claim target execution")
    identity = record["identity"]
    require(all(isinstance(identity[key], str) and identity[key].strip() for key in DEFINES.values()),
            "Incomplete audit build identity")
    require(re.fullmatch(r"[a-f0-9]{64}", identity["manifestSha256"]) is not None,
            "Invalid source manifest digest")
    defines = dict(value.split("=", 1) for value in record["dartDefines"])
    require(set(defines) == set(DEFINES), "Unexpected/missing audit compile define")
    require(all(defines[name] == identity[key] for name, key in DEFINES.items()),
            "Audit compile defines differ from recorded identity")
    manifest_path = Path(record["manifestPath"])
    require(file_digest(manifest_path) == identity["manifestSha256"], "Source manifest hash differs from build")
    require(file_digest(directory / "audit-input-manifest.json") == identity["manifestSha256"],
            "Copied source manifest hash differs from build")
    source_manifest = read_json(manifest_path)
    require(source_manifest["expectedCount"] == 244, "Independent source manifest is not the full 244-case audit")
    environment = build_environment(root)
    require(source_manifest.get("buildEnvironment") == environment,
            "Actual package roots or Hvigor SDK differ from frozen build environment")
    require(record.get("buildEnvironment") == environment,
            "Build record differs from frozen package/SDK environment")
    require(all(source_manifest["sourceFiles"].get(name) == sha for name, sha in environment["inputHashes"].items()),
            "Build configuration inputs missing from source snapshot")
    report["buildEnvironment"] = environment
    paths = [item["path"] for item in record["inputs"]]
    require(len(paths) == len(set(paths)) and TARGET in paths, "Duplicate/missing source snapshot input")
    require({item["path"]: item["sha256"] for item in record["inputs"]} == source_manifest["sourceFiles"],
            "Build inputs differ from independent manifest source snapshot")
    snapshot_text = ""
    for item in record["inputs"]:
        relative = PurePosixPath(item["path"])
        require(not relative.is_absolute() and ".." not in relative.parts and "\\" not in item["path"],
                "Unsafe source snapshot path")
        require(file_digest(root / item["path"]) == item["sha256"], f"Source changed after build: {item['path']}")
        snapshot_text += f"{item['path']} {item['sha256']}\n"
    require(digest(snapshot_text.encode()) == record["sourceSnapshotSha256"], "Source snapshot digest mismatch")
    dependency = source_manifest["dependencies"]["qfli_studio_core"]
    require(dependency["revision"] == identity["coreRevision"], "Shared-core manifest revision mismatch")
    core_root = root.parent / "qflistudio-core"
    core_head = subprocess.run(["git", "-C", str(core_root), "rev-parse", "HEAD"],
                               capture_output=True, text=True, timeout=10)
    require(core_head.returncode == 0 and core_head.stdout.strip() == identity["coreRevision"],
            "Shared-core actual git HEAD mismatch")
    dependency_record = record["dependencies"]["qfli_studio_core"]
    require(dependency_record["revision"] == identity["coreRevision"]
            and {item["path"]: item["sha256"] for item in dependency_record["inputs"]} == dependency["files"],
            "Shared-core build snapshot differs from independent manifest")
    dependency_text = identity["coreRevision"] + "\n"
    for item in dependency_record["inputs"]:
        relative = PurePosixPath(item["path"])
        require(not relative.is_absolute() and ".." not in relative.parts
                and "\\" not in item["path"] and ":" not in item["path"], "Unsafe shared-core source path")
        require(file_digest(core_root / item["path"]) == item["sha256"],
                f"Shared-core source changed after build: {item['path']}")
        dependency_text += f"{item['path']} {item['sha256']}\n"
    require(digest(dependency_text.encode()) == record["dependencySnapshotSha256"], "Shared-core snapshot digest mismatch")
    unsigned = directory / "note-audit-unsigned.hap"
    require(file_digest(unsigned) == record["artifact"]["sha256"] == record["unsignedSha256"],
            "Unsigned artifact hash mismatch")
    if args.unsigned:
        artifact = unsigned
    else:
        require(record["signed"] is True and record["signatureVerified"] is True, "Audit HAP has not been signed/verified")
        artifact = directory / "note-audit-signed.hap"
        require(file_digest(artifact) == record["signedArtifact"]["sha256"] == record["signedSha256"],
                "Signed artifact hash mismatch")
    report["identity"] = identity
    report["artifact"] = {"path": str(artifact), "sha256": file_digest(artifact), "bytes": artifact.stat().st_size}
    report["sourceSnapshotSha256"] = record["sourceSnapshotSha256"]
    report["dependencySnapshotSha256"] = record["dependencySnapshotSha256"]
    require(record["architecture"] in {"ohos-x64", "ohos-arm64"}, "Unsupported requested audit architecture")
    expected_abi = {"ohos-x64": "x86_64", "ohos-arm64": "arm64-v8a"}[record["architecture"]]
    with zipfile.ZipFile(artifact) as archive, zipfile.ZipFile(unsigned) as original:
        names = archive.namelist()
        check_archive_names(names)
        check_archive_names(original.namelist())
        require(set(names) - set(original.namelist()) <= {".pages.info"}
                and set(original.namelist()) <= set(names), "Signing changed archive entries")
        for name in original.namelist():
            with archive.open(name) as signed_stream, original.open(name) as unsigned_stream:
                require(hashlib.file_digest(signed_stream, "sha256").digest()
                        == hashlib.file_digest(unsigned_stream, "sha256").digest(), f"Signing changed payload: {name}")
        manifest = json.loads(archive.read("module.json"))
        app, module = manifest["app"], manifest["module"]
        require(app["bundleName"] == BUNDLE, "Packaged app bundle mismatch")
        require(app["debug"] is True and app["buildMode"] == "debug", "Expected debug audit HAP")
        require(module["type"] == "entry" and module["mainElement"] == "EntryAbility", "Unexpected native entrypoint")
        permissions = sorted(item["name"] for item in module.get("requestPermissions", []))
        require("ohos.permission.INTERNET" not in permissions, "Isolated audit HAP requests Internet")
        require(json.loads(archive.read("pack.info"))["summary"]["app"]["bundleName"] == BUNDLE,
                "Pack-info bundle mismatch")
        report["manifest"] = {"bundleName": BUNDLE, "target": TARGET, "debug": True,
                              "permissions": permissions, "compileSdkVersion": app["compileSdkVersion"]}
        local_assets = {path.name: path for path in (root / "assets/content").glob("*.json")}
        require(set(local_assets) == CONTENT_FILES, "Nine authored JSON asset inventory changed; review inspector")
        packaged_assets = {name.removeprefix(ASSETS + "assets/content/") for name in names
                           if name.startswith(ASSETS + "assets/content/") and name.endswith(".json")}
        require(packaged_assets == CONTENT_FILES, "Packaged authored JSON inventory mismatch")
        report["contentAssets"] = []
        for name, path in sorted(local_assets.items()):
            data = archive.read(ASSETS + "assets/content/" + name)
            require(data == path.read_bytes(), f"Stale or modified authored JSON: {name}")
            require(isinstance(json.loads(data), dict), f"Invalid authored JSON object: {name}")
            report["contentAssets"].append({"path": "assets/content/" + name, "sha256": digest(data),
                                            "bytes": len(data), "matchesSource": True})
        kernel = archive.read(ASSETS + "kernel_blob.bin")
        normalized_kernel = kernel.replace(b"\r\n", b"\n")
        audit_sources = [item["path"] for item in record["inputs"]
                         if item["path"] == TARGET or item["path"].startswith("lib/audit/")]
        require(any(path.startswith("lib/audit/") for path in audit_sources), "Audit source snapshot is absent")
        for path in audit_sources:
            require((root / path).read_bytes().replace(b"\r\n", b"\n") in normalized_kernel,
                    f"Kernel lacks exact current audit source: {path}")
        require(TARGET.encode() in kernel, "Kernel entrypoint path missing")
        require(all(value.encode() in kernel for value in identity.values()), "Kernel lacks compiled build identity")
        report["kernel"] = {"sha256": digest(kernel), "bytes": len(kernel), "auditSources": audit_sources,
                            "exactCurrentAuditSourcesEmbedded": True, "buildIdentityEmbedded": True,
                            "entryExecutionVerified": False}
        libraries = {}
        engines = []
        for name in names:
            if not name.startswith("libs/") or not name.endswith(".so"):
                continue
            parts = name.split("/")
            require(len(parts) == 3, "Unexpected native library path")
            abi, filename = parts[1:]
            require(abi in {"x86_64", "arm64-v8a"}, f"Unsupported native ABI: {abi}")
            data = archive.read(name)
            require(elf_machine(data) == {"x86_64": 62, "arm64-v8a": 183}[abi], f"ELF/path ABI mismatch: {name}")
            libraries[name] = {"sha256": digest(data), "bytes": len(data), "abi": abi}
            if filename == "libflutter.so":
                engines.append(abi)
        require(expected_abi in engines, f"Missing selected Flutter engine ABI: {expected_abi}")
        report["libraries"] = libraries
        report["requestedArchitecture"] = record["architecture"]
        report["flutterEngineAbis"] = sorted(engines)
    if not args.unsigned:
        require(bool(args.sdk), "Pass --sdk explicitly or set QFLI_OHOS_SDK/DEVECO_SDK_HOME.")
        require(bool(args.jdk), "Pass --jdk explicitly or set QFLI_JDK/JAVA_HOME.")
        sdk = Path(args.sdk)
        java = Path(args.jdk) / "bin/java.exe"
        jar = sdk / "toolchains/lib/hap-sign-tool.jar"
        with tempfile.TemporaryDirectory(prefix="qfli-note-signature-") as temporary:
            temp = Path(temporary)
            verify_log = run(java, "-jar", jar, "verify-app", "-inFile", artifact,
                             "-outCertChain", temp / "chain.cer", "-outProfile", temp / "profile.p7b")
            require("verify-app success" in verify_log, "SDK did not confirm app signature verification")
            run(java, "-jar", jar, "verify-profile", "-inFile", temp / "profile.p7b", "-outFile", temp / "profile.json")
            result = read_json(temp / "profile.json")
            require(result.get("verifiedPassed") is True, "SDK profile signature verification failed")
            profile = result["content"]
            require(profile == read_json(directory / "audit-profile.json"), "Signed profile differs from signing input")
            require(profile["bundle-info"]["bundle-name"] == BUNDLE
                    and profile["bundle-info"]["apl"] == "normal" and profile["type"] == "debug",
                    "Unexpected profile bundle/privilege/type scope")
            ids = profile["debug-info"]["device-ids"]
            require(profile["debug-info"]["device-id-type"] == "udid" and len(ids) == 1
                    and re.fullmatch(r"[A-Fa-f0-9]{32,128}", ids[0]) is not None, "Invalid profile device scope")
            require(digest(ids[0].strip().encode()) == record["deviceUdidSha256"],
                    "Signed profile device hash differs from the build record")
            now = datetime.now(timezone.utc).timestamp()
            require(profile["validity"]["not-before"] <= now < profile["validity"]["not-after"], "Profile is not currently valid")
            # Deliberately omit the UDID, raw profile and SDK stdout from reports.
            report["signature"] = {"verified": True, "profileVerified": True,
                                   "identity": "OpenHarmony SDK public test identity", "deviceCount": 1,
                                   "deviceUdidSha256": record["deviceUdidSha256"],
                                   "bundleName": BUNDLE, "type": "debug", "apl": "normal",
                                   "toolSha256": file_digest(jar), "deviceTrustVerified": False}
    else:
        report["signature"] = {"verified": False, "profileVerified": False, "deviceTrustVerified": False}
    report["status"] = "PASS"


def main() -> int:
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-directory", type=Path, default=root / "build/note-audit/ohos-x64")
    parser.add_argument("--sdk", default=None,
                        help="OHOS SDK root. Pass explicitly or set QFLI_OHOS_SDK/DEVECO_SDK_HOME.")
    parser.add_argument("--jdk", default=None,
                        help="JDK root. Pass explicitly or set QFLI_JDK/JAVA_HOME.")
    parser.add_argument("--unsigned", action="store_true", help="Inspect packaging only and leave signature unverified")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    args.sdk = getattr(args, "sdk", None) or os.environ.get("QFLI_OHOS_SDK") or os.environ.get("DEVECO_SDK_HOME")
    args.jdk = getattr(args, "jdk", None) or os.environ.get("QFLI_JDK") or os.environ.get("JAVA_HOME")
    report = {"status": "FAIL", "checkedAt": datetime.now(timezone.utc).isoformat(),
              "scope": "static isolated Note audit HAP", "deviceExecuted": False, "installationAccepted": False}
    destination = args.report or args.build_directory / ("unsigned-inspection.json" if args.unsigned else "inspection.json")
    destination.parent.mkdir(parents=True, exist_ok=True)
    # Invalidate any previous PASS before input reads or SDK verification. An
    # interrupted or malformed new attempt must never retain an active success.
    destination.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    try:
        inspect(args, report)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError,
            subprocess.SubprocessError, zipfile.BadZipFile) as error:
        report["error"] = str(error)
    destination.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{report['status']}: {destination}")
    if report["status"] != "PASS":
        print(report.get("error", "Unknown static inspection failure"))
        return 1
    print("Nine exact JSON assets; audit source/identity bound; device acceptance remains unverified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

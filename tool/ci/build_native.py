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


def run_verbose_bounded(command: list[str], log_name: str) -> None:
    """Run verbose output while keeping the Actions log and saved tail bounded."""
    log = ROOT / "build/ci/native" / log_name
    log.parent.mkdir(parents=True, exist_ok=True)
    max_saved_bytes = 8 * 1024 * 1024
    max_console_bytes = 256 * 1024
    truncation_marker = b"[verbose output truncated; final output follows]\n"
    tail_bytes = max_saved_bytes - len(truncation_marker)
    tail = bytearray()
    total_bytes = 0
    with subprocess.Popen(
        command,
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    ) as process:
        if process.stdout is None:
            raise OSError("Could not capture verbose iOS build output.")
        while True:
            chunk = process.stdout.read(64 * 1024)
            if not chunk:
                break
            total_bytes += len(chunk)
            tail.extend(chunk)
            if len(tail) > tail_bytes:
                del tail[: len(tail) - tail_bytes]
        returncode = process.wait()

    if total_bytes > tail_bytes:
        saved = truncation_marker + bytes(tail)
    else:
        saved = bytes(tail)
    log.write_bytes(saved)
    console_tail = saved[-max_console_bytes:]
    if len(saved) > len(console_tail):
        print(f"Verbose iOS log saved to {log.relative_to(ROOT).as_posix()} ({len(saved)} bytes); console shows final {len(console_tail)} bytes.")
    sys.stdout.write(console_tail.decode("utf-8", errors="replace"))
    sys.stdout.flush()
    if returncode:
        raise subprocess.CalledProcessError(returncode, command)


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
    archive_base = ROOT
    if platform == "ios":
        # iOS Flutter pins BUILD_DIR, not OBJROOT. Use only this build's
        # verified Runner object directory, never a DerivedData-wide search.
        archive_base = resolve_ios_intermediate_root()
        roots = [archive_base]
    else:
        roots = {
            "android": [ROOT / "build/app/intermediates", ROOT / "build/app/tmp/kotlin-classes"],
            "linux": [ROOT / "build/linux/x64"],
            "windows": [ROOT / "build/windows/x64"],
            "macos": [ROOT / "build/macos/Build/Intermediates.noindex"],
        }[platform]
    suffixes = {
        ".class", ".jar", ".so", ".o", ".obj", ".a", ".lib", ".pdb", ".dSYM", ".swiftmodule",
        ".dia", ".d", ".ilk", ".tlog", ".linkfilelist", ".rsp", ".json",
    }
    if platform == "ios":
        suffixes = {".o", ".swiftmodule", ".dia", ".d", ".linkfilelist", ".resp", ".rsp", ".swiftdeps"}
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
            if platform == "ios" and path.resolve(strict=True) != path:
                continue
            if path.suffix.lower() not in suffixes and path.name not in {"link.txt", "build.ninja", "compile_commands.json"}:
                continue
            size = path.stat().st_size
            if platform == "ios" and size == 0:
                continue
            if len(selected) >= max_files or total_bytes + size > max_bytes:
                continue
            selected.append(path)
            total_bytes += size
    if not selected:
        raise ValueError(f"No compiler/linker intermediates found for {platform}.")
    if platform == "ios" and not any(path.suffix.lower() == ".o" for path in selected):
        raise ValueError("No nonempty compiled Runner objects found for ios.")
    archive_path = destination / f"{platform}-compiler-intermediates.tar.gz"
    archive(archive_path, selected, archive_base)
    return selected


def record_ios_xcode_signing_settings(build_number: str, failure_code: int) -> Path:
    """Capture safe effective signing flags after a failed unsigned iOS build."""
    diagnostics = ROOT / "build/ci/native"
    diagnostics.mkdir(parents=True, exist_ok=True)
    output = diagnostics / "ios-xcode-signing-settings.json"
    xcrun = shutil.which("xcrun")
    record: dict[str, object] = {
        "schemaVersion": 1,
        "sourceRevision": os.environ.get("GITHUB_SHA", ""),
        "workflowRun": os.environ.get("GITHUB_RUN_ID", ""),
        "buildNumber": build_number,
        "platform": "ios",
        "buildAction": "release device build",
        "buildFailureExitCode": failure_code,
        "codesigningRequested": False,
        "verboseFlutterBuild": True,
        "signingValuesRecorded": False,
        "xcodebuildSettingsCaptured": False,
        "targets": [],
    }
    if not xcrun:
        record["diagnosticFailure"] = "xcrun unavailable"
        output.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
        return output

    command = [
        xcrun,
        "xcodebuild",
        "-workspace", "ios/Runner.xcworkspace",
        "-scheme", "Runner",
        "-configuration", "Release",
        "-sdk", "iphoneos",
        "-destination", "generic/platform=iOS",
        "-showBuildSettings",
        "-json",
        "CODE_SIGNING_ALLOWED=NO",
        "CODE_SIGNING_REQUIRED=NO",
        "CODE_SIGNING_IDENTITY=",
    ]
    try:
        result = subprocess.run(
            command,
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=300,
            check=False,
        )
        record["xcodebuildSettingsExitCode"] = result.returncode
        if result.returncode == 0:
            try:
                targets = json.loads(result.stdout)
            except json.JSONDecodeError:
                record["diagnosticFailure"] = "xcodebuild settings output was not JSON"
            else:
                safe_targets = []
                for item in targets if isinstance(targets, list) else []:
                    if not isinstance(item, dict):
                        continue
                    settings = item.get("buildSettings")
                    if not isinstance(settings, dict):
                        continue

                    def present(key: str) -> bool:
                        value = settings.get(key)
                        return value is not None and str(value).strip() != ""

                    identity_keys = sorted(
                        key for key in settings
                        if key in {"CODE_SIGN_IDENTITY", "CODE_SIGNING_IDENTITY", "EXPANDED_CODE_SIGN_IDENTITY"}
                        or key.startswith("CODE_SIGN_IDENTITY[")
                    )
                    identity_states = {}
                    for key in identity_keys:
                        value = str(settings[key]).strip()
                        identity_states[key] = (
                            "empty" if not value
                            else "ad-hoc" if value == "-"
                            else "configured"
                        )
                    safe_targets.append({
                        "target": str(item.get("target", "unknown")),
                        "configuration": settings.get("CONFIGURATION"),
                        "sdk": settings.get("SDKROOT"),
                        "codeSigningAllowed": settings.get("CODE_SIGNING_ALLOWED"),
                        "codeSigningRequired": settings.get("CODE_SIGNING_REQUIRED"),
                        "codeSignStyle": settings.get("CODE_SIGN_STYLE"),
                        "codeSigningIdentityStates": identity_states,
                        "developmentTeamPresent": present("DEVELOPMENT_TEAM"),
                        "provisioningProfilePresent": present("PROVISIONING_PROFILE"),
                        "provisioningProfileSpecifierPresent": present("PROVISIONING_PROFILE_SPECIFIER"),
                    })
                record["targets"] = safe_targets
                record["xcodebuildSettingsCaptured"] = bool(safe_targets)
        else:
            record["diagnosticFailure"] = "xcodebuild showBuildSettings failed"
    except (OSError, subprocess.SubprocessError) as error:
        record["diagnosticFailure"] = type(error).__name__
    output.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(f"iOS signing diagnostics: {output.relative_to(ROOT).as_posix()}")
    return output


def resolve_ios_intermediate_root() -> Path:
    """Verify the unsigned device build's exact Runner object root."""
    output = ROOT / "build/ci/native/ios-intermediate-settings.json"
    xcrun = shutil.which("xcrun")
    record: dict[str, object] = {
        "schemaVersion": 1,
        "sourceRevision": os.environ.get("GITHUB_SHA", ""),
        "coreRevision": os.environ.get("CORE_REF", ""),
        "flutterRevision": os.environ.get("FLUTTER_REF", ""),
        "workflowRun": os.environ.get("GITHUB_RUN_ID", ""),
        "target": "Runner", "configuration": "Release", "sdk": "iphoneos",
        "codesigningRequested": False, "signingValuesRecorded": False,
        "archiveMembersRelativeTo": "OBJECT_FILE_DIR_normal",
        "settingsVerified": False,
    }
    try:
        if not xcrun:
            raise ValueError("xcrun unavailable for iOS intermediate settings")
        result = subprocess.run([
            xcrun, "xcodebuild", "-workspace", "ios/Runner.xcworkspace",
            "-scheme", "Runner", "-configuration", "Release", "-sdk", "iphoneos",
            "-destination", "generic/platform=iOS", "-showBuildSettings", "-json",
            f"BUILD_DIR={ROOT / 'build/ios'}",
            "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGNING_IDENTITY=",
        ], cwd=ROOT, capture_output=True, text=True, timeout=300, check=False)
        record["settingsExitCode"] = result.returncode
        if result.returncode != 0:
            raise ValueError("iOS intermediate settings query failed")
        targets = json.loads(result.stdout)
        if not isinstance(targets, list):
            raise ValueError("iOS intermediate settings were not a target list")
        runners = [entry for entry in targets if isinstance(entry, dict) and entry.get("target") == "Runner"]
        if len(runners) != 1 or not isinstance(runners[0].get("buildSettings"), dict):
            raise ValueError("iOS intermediate settings did not identify exactly one Runner")
        settings = runners[0]["buildSettings"]
        record["configurationMatches"] = settings.get("CONFIGURATION") == "Release"
        record["platformMatches"] = settings.get("PLATFORM_NAME") == "iphoneos"
        record["codeSigningDisabled"] = (
            settings.get("CODE_SIGNING_ALLOWED") == "NO"
            and settings.get("CODE_SIGNING_REQUIRED") == "NO"
        )
        if not all(record[key] for key in ("configurationMatches", "platformMatches", "codeSigningDisabled")):
            raise ValueError("iOS intermediate configuration/platform/no-codesign contract differs")

        def setting_path(key: str) -> Path:
            value = settings.get(key)
            if not isinstance(value, str) or not value.strip() or not Path(value).is_absolute():
                raise ValueError(f"iOS intermediate setting is not an absolute path: {key}")
            path = Path(value)
            if path.resolve(strict=True) != path:
                raise ValueError(f"iOS intermediate setting contains a path alias or symlink: {key}")
            return path

        expected_paths = {
            "SRCROOT": ROOT / "ios",
            "PROJECT_FILE_PATH": ROOT / "ios/Runner.xcodeproj",
            "BUILD_DIR": ROOT / "build/ios",
            "TARGET_BUILD_DIR": ROOT / "build/ios/Release-iphoneos",
        }
        matches = {key: setting_path(key) == path for key, path in expected_paths.items()}
        record["effectivePathsMatchCheckout"] = matches
        if not all(matches.values()):
            raise ValueError("iOS intermediate settings do not match the built checkout")
        objroot = setting_path("OBJROOT")
        derived_data = (Path.home() / "Library/Developer/Xcode/DerivedData").resolve(strict=True)
        layout = objroot.relative_to(derived_data).parts
        record["derivedDataLayoutMatches"] = (
            len(layout) == 3 and layout[0].startswith("Runner-") and layout[0] != "Runner-"
            and layout[1:] == ("Build", "Intermediates.noindex")
        )
        if not record["derivedDataLayoutMatches"]:
            raise ValueError("iOS OBJROOT is outside the expected Runner DerivedData layout")
        target_temp = setting_path("TARGET_TEMP_DIR")
        object_root = setting_path("OBJECT_FILE_DIR_normal")
        if target_temp != objroot / "Runner.build/Release-iphoneos/Runner.build":
            raise ValueError("iOS target intermediate directory does not match Runner Release-iphoneos")
        if object_root != target_temp / "Objects-normal" or not object_root.is_dir():
            raise ValueError("iOS Runner object directory is absent or outside its target intermediates")
        # Retain only verified build paths, never the full settings or identities.
        record["effectivePaths"] = {
            **{key: path.as_posix() for key, path in expected_paths.items()},
            "OBJROOT": objroot.as_posix(), "TARGET_TEMP_DIR": target_temp.as_posix(),
            "OBJECT_FILE_DIR_normal": object_root.as_posix(),
        }
        record["settingsVerified"] = True
        return object_root
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        record["diagnosticFailure"] = type(error).__name__
        raise
    finally:
        output.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


def verify_macos_cocoapods_settings(build_exit_code: int) -> None:
    """Retain filtered Release/Profile CocoaPods settings before transport."""
    output = ROOT / "build/ci/native/macos-cocoapods-settings.json"
    support = ROOT / "macos/Pods/Target Support Files/Pods-Runner"
    xcrun = shutil.which("xcrun")
    configurations = []
    for configuration in ("Release", "Profile"):
        item: dict[str, object] = {"configuration": configuration, "passed": False}
        files = []
        for name in (
            "Pods-Runner.debug.xcconfig", "Pods-Runner.release.xcconfig",
            f"Pods-Runner-frameworks-{configuration}-input-files.xcfilelist",
            f"Pods-Runner-frameworks-{configuration}-output-files.xcfilelist",
        ):
            path = support / name
            present = path.is_file() and path.stat().st_size > 0
            files.append({
                "path": path.relative_to(ROOT).as_posix(), "present": present,
                "sha256": sha256(path) if present else None,
            })
        item["generatedFiles"] = files
        try:
            if not xcrun:
                raise ValueError("xcrun unavailable")
            result = subprocess.run([
                xcrun, "xcodebuild", "-workspace", "macos/Runner.xcworkspace",
                "-scheme", "Runner", "-configuration", configuration,
                "-showBuildSettings", "-json",
            ], cwd=ROOT, capture_output=True, text=True, timeout=180, check=False)
            item["settingsExitCode"] = result.returncode
            if result.returncode != 0:
                raise ValueError("xcodebuild settings query failed")
            targets = json.loads(result.stdout)
            if not isinstance(targets, list):
                raise ValueError("xcodebuild settings were not a target list")
            runners = [entry for entry in targets if isinstance(entry, dict) and entry.get("target") == "Runner"]
            if len(runners) != 1 or not isinstance(runners[0].get("buildSettings"), dict):
                raise ValueError("xcodebuild settings did not identify exactly one Runner")
            settings = runners[0]["buildSettings"]
            item["configurationMatches"] = settings.get("CONFIGURATION") == configuration
            matches = {}
            for key, expected in (
                ("PODS_ROOT", ROOT / "macos/Pods"),
                ("PODS_PODFILE_DIR_PATH", ROOT / "macos"),
            ):
                value = settings.get(key)
                matches[key] = (
                    isinstance(value, str) and bool(value.strip())
                    and Path(value).is_absolute()
                    and Path(value).resolve(strict=True) == expected.resolve(strict=True)
                )
            item["effectivePathsMatchCheckout"] = matches
            item["passed"] = bool(
                item["configurationMatches"] and all(matches.values())
                and all(entry["present"] for entry in files)
            )
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            # Never retain the full build-settings dump or signing values.
            item["diagnosticFailure"] = type(error).__name__
        configurations.append(item)
    record = {
        "schemaVersion": 1, "sourceRevision": os.environ.get("GITHUB_SHA", ""),
        "coreRevision": os.environ.get("CORE_REF", ""),
        "flutterRevision": os.environ.get("FLUTTER_REF", ""),
        "buildExitCode": build_exit_code, "signingValuesRecorded": False,
        "expectedPodsRoot": "macos/Pods", "expectedPodfileDirectory": "macos",
        "configurations": configurations,
        "passed": all(item["passed"] for item in configurations),
    }
    output.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(f"macOS CocoaPods settings: {output.relative_to(ROOT).as_posix()}")
    if not record["passed"]:
        raise ValueError("macOS CocoaPods Release/Profile settings contract failed; see diagnostics")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=PLATFORMS)
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise ValueError("Native builds run only in GitHub Actions.")
    # Flutter logs are UTF-8 even when redirected Windows Python streams use
    # a legacy code page. Console replay must not mask the child exit status.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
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
            command = [flutter, "--verbose", "build", platform, *base_arguments, "--no-codesign"]
            try:
                run_verbose_bounded(command, "build-ios.log")
            except subprocess.CalledProcessError as error:
                try:
                    record_ios_xcode_signing_settings(os.environ["GITHUB_RUN_NUMBER"], error.returncode)
                except Exception as diagnostic_error:
                    print(f"iOS effective signing settings capture failed: {type(diagnostic_error).__name__}", file=sys.stderr)
                raise
        elif platform == "macos":
            try:
                run(command, "build-macos.log")
            except subprocess.CalledProcessError as error:
                try:
                    verify_macos_cocoapods_settings(error.returncode)
                except Exception as diagnostic_error:
                    print(f"macOS CocoaPods settings capture failed: {type(diagnostic_error).__name__}", file=sys.stderr)
                raise
            verify_macos_cocoapods_settings(0)
        else:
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
        if platform in {"ios", "macos"}:
            input_arguments.extend(["--input", f"{platform}/Podfile"])
        if platform == "macos":
            input_arguments.extend([
                "--input", "macos/Flutter/Flutter-Debug.xcconfig",
                "--input", "macos/Flutter/Flutter-Release.xcconfig",
            ])
        if platform == "ios":
            input_arguments.extend([
                "--input", "ios/Flutter/Debug.xcconfig",
                "--input", "ios/Flutter/Release.xcconfig",
                "--input", "ios/Flutter/AppFrameworkInfo.plist",
            ])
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

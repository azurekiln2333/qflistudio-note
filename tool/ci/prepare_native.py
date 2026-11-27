#!/usr/bin/env python3
"""Regenerate missing ignored platform tooling on a disposable hosted runner."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]

ANDROID_GRADLE_VERSION = "9.5.0"
ANDROID_AGP_VERSION = "9.3.1"
ANDROID_KOTLIN_VERSION = "2.4.20"
ANDROID_JVM_TARGET = "17"
ANDROID_KOTLIN_JVM_TARGET = 'jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.fromTarget("17")'


def verify_android_toolchain_contract() -> None:
    wrapper = ROOT / "android/gradle/wrapper/gradle-wrapper.properties"
    settings = ROOT / "android/settings.gradle.kts"
    properties = ROOT / "android/gradle.properties"
    app_build = ROOT / "android/app/build.gradle.kts"
    wrapper_text = wrapper.read_text(encoding="utf-8") if wrapper.is_file() else ""
    settings_text = settings.read_text(encoding="utf-8") if settings.is_file() else ""
    properties_text = properties.read_text(encoding="utf-8") if properties.is_file() else ""
    app_build_text = app_build.read_text(encoding="utf-8") if app_build.is_file() else ""
    expected_wrapper = f"gradle-{ANDROID_GRADLE_VERSION}-all.zip"
    expected_settings = (
        f'id("com.android.application") version "{ANDROID_AGP_VERSION}" apply false',
        f'id("org.jetbrains.kotlin.android") version "{ANDROID_KOTLIN_VERSION}" apply false',
    )
    expected_properties = ("android.newDsl=false", "android.builtInKotlin=false")
    deprecated_kotlin_dsl = "kotlinOptions"
    expected_jvm = (
        f"sourceCompatibility = JavaVersion.VERSION_{ANDROID_JVM_TARGET}",
        f"targetCompatibility = JavaVersion.VERSION_{ANDROID_JVM_TARGET}",
        "kotlin {",
        "compilerOptions {",
        ANDROID_KOTLIN_JVM_TARGET,
        "flutter {",
        'source = "../.."',
    )
    missing = [
        f"android/gradle/wrapper/gradle-wrapper.properties: {expected_wrapper}"
        if expected_wrapper not in wrapper_text
        else "",
        *[
            f"android/settings.gradle.kts: {value}"
            for value in expected_settings
            if value not in settings_text
        ],
        *[
            f"android/gradle.properties: {value}"
            for value in expected_properties
            if value not in properties_text
        ],
        *[
            f"android/app/build.gradle.kts: {value}"
            for value in expected_jvm
            if value not in app_build_text
        ],
        "android/app/build.gradle.kts: deprecated kotlinOptions DSL"
        if deprecated_kotlin_dsl in app_build_text
        else "",
    ]
    missing = [item for item in missing if item]
    if missing:
        raise SystemExit(
            "Android Flutter 3.50.1 template contract is not satisfied: "
            + "; ".join(missing)
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=["android", "linux", "windows", "macos", "ios"])
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise SystemExit("This build preparation runs only in GitHub Actions.")
    flutter = shutil.which("flutter")
    if not flutter:
        raise SystemExit("Flutter is absent from PATH.")
    if args.platform == "android":
        verify_android_toolchain_contract()
    # Keep the checked-in application/bridge sources. A checked-in platform file
    # is authoritative; the seed supplies only missing ignored native tooling.
    if args.platform not in {"android", "ios", "macos"}:
        return
    if args.platform in {"ios", "macos"}:
        subprocess.run([flutter, "config", "--no-enable-swift-package-manager"], check=True, cwd=ROOT)
    with tempfile.TemporaryDirectory(prefix="qfli-native-seed-", dir=os.environ["RUNNER_TEMP"]) as temporary:
        seed = Path(temporary) / "seed"
        subprocess.run([
            flutter, "create", "--no-pub", f"--platforms={args.platform}",
            "--project-name=qfli_note", "--org=com.azurekiln.qfli", str(seed),
        ], check=True, cwd=ROOT)
        files = (
            ["android/gradlew", "android/gradlew.bat", "android/gradle/wrapper/gradle-wrapper.jar"]
            if args.platform == "android" else [f"{args.platform}/Podfile"]
        )
        for relative in files:
            destination = ROOT / relative
            if destination.is_file():
                continue
            source = seed / relative
            if not source.is_file():
                raise SystemExit(f"Pinned Flutter did not generate required native input: {relative}")
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, destination)
    if args.platform == "android":
        (ROOT / "android/gradlew").chmod(0o755)


if __name__ == "__main__":
    main()

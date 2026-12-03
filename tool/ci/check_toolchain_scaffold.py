#!/usr/bin/env python3
"""Static review of the standalone Note toolchain scaffold.

This checker is a cheap first gate on source text. It is NOT the acceptance
gate: .github/workflows/toolchain-scaffold.yml runs real Gradle (:app:help,
:app:processReleaseMainManifest, and a fail-closed :app:assembleRelease) and
tool/ci/verify_toolchain_manifest.py reviews the manifest AGP actually merges.

It deliberately asserts structure and pin agreement, not comment prose or
incidental Kotlin spelling. Two scopes:

  inspect   pins, isolation, package identity, source manifest, payload gate
  workflow  what the hosted workflow must not do, and the Gradle tasks it must run

Run both scopes on a GitHub-hosted runner.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
TOOLCHAIN = ROOT / "android/toolchain"
WORKFLOW = ROOT / ".github/workflows/toolchain-scaffold.yml"

EXTENSION_ID = "com.azurekiln.qfli.note.toolchain"
PRODUCT_ID = "com.azurekiln.qfli.note"
ROOT_NAME = "qfli-note-toolchain"

# Official Gradle 9.5.0 binary-only ZIP digest, published at
# https://gradle.org/release-checksums/ . The workflow downloads this exact URL
# and verifies this exact digest before executing Gradle.
GRADLE_BIN_SHA256 = "553c78f50dafcd54d65b9a444649057857469edf836431389695608536d6b746"

# Frozen Next contract: amendment 3 (canonical codec, query modes, compiled
# driver ABI, semantic NUL), design blob 8117175f49c174d190b340e29d4851a4bc8dba34.
# A scaffold that silently drifts off the frozen contract is worse than no
# scaffold, so the pin is asserted here as an exact value, not only as a shape.
CONTRACT_SHA = "2ceb001003b4185b01544242116bb7fb0d07e1e4"

PIN_KEYS = (
    "extension-root",
    "extension-id",
    "product-id",
    "contract-sha",
    "gradle",
    "android-gradle-plugin",
    "hosted-jdk",
    "compile-sdk",
    "build-tools",
    "target-sdk",
    "min-sdk",
    "java-bytecode",
    "abis",
    "driver",
    "payload-root",
    "version",
    "version-code",
)

# PINS.md rows are matched by label against the machine pins, so the human table
# cannot drift from toolchain.properties.
PIN_LABELS = {
    "Gradle": "gradle",
    "Android Gradle Plugin": "android-gradle-plugin",
    "Hosted JDK": "hosted-jdk",
    "Java bytecode": "java-bytecode",
    "compile SDK": "compile-sdk",
    "build-tools": "build-tools",
    "target SDK": "target-sdk",
    "min SDK": "min-sdk",
    "ABIs": "abis",
    "Driver": "driver",
    "Contract": "contract-sha",
    "Extension ID": "extension-id",
    "Payload root": "payload-root",
    "Version": "version",
}

# The seven values Next reads through PackageManager.
METADATA_NAMES = (
    "com.azurekiln.qfli.toolchain.protocol",
    "com.azurekiln.qfli.toolchain.language",
    "com.azurekiln.qfli.toolchain.version",
    "com.azurekiln.qfli.toolchain.actions",
    "com.azurekiln.qfli.toolchain.commands",
    "com.azurekiln.qfli.toolchain.assetsVersion",
    "com.azurekiln.qfli.toolchain.manifest",
)

MANIFEST_PLACEHOLDERS = (
    "${toolchainProtocol}",
    "${toolchainLanguage}",
    "${toolchainVersion}",
    "${toolchainActions}",
    "${toolchainCommands}",
    "${toolchainAssetsVersion}",
    "${toolchainManifestPath}",
)

# Declarations that would make the package an app or an installed component.
FORBIDDEN_MANIFEST = (
    "<uses-permission",
    "<permission",
    "<uses-feature",
    "<uses-library",
    "<uses-native-library",
    "<activity",
    "<service",
    "<receiver",
    "<provider",
    "<intent-filter",
    "<instrumentation",
    "<queries",
    "<uses-sdk",
    "android:sharedUserId",
    "android:sharedUserLabel",
    "android:exported",
    "android:label=",
    "android:icon=",
    "android:debuggable",
    "android:process=",
)

# Coupling that would make the extension depend on the product build or a
# Flutter SDK instead of the reviewed pins.
FORBIDDEN_MODULE_COUPLING = (
    "local.properties",
    "flutter.sdk",
    "flutter.ndkVersion",
    "flutter.compileSdkVersion",
    "flutter.minSdkVersion",
    "flutter.targetSdkVersion",
    "flutter.versionCode",
    "includeBuild",
    "dev.flutter",
    "build/app/outputs",
    "../app/src",
    "implementation(",
    "api(",
    "compose",
    "ndkVersion",
    "externalNativeBuild",
    "ndkBuild",
    "cmake {",
)

# Families whose tasks write payload bytes into a package. `package*` is not a
# family: packageReleaseResources is resource-only and sits near the manifest
# pipeline, so matching it would block the merged-manifest proof.
PACKAGING_FAMILIES = ("assemble", "bundle", "install")


class Failure(RuntimeError):
    pass


def require(condition: object, message: str) -> None:
    if not condition:
        raise Failure(message)


def read(relative: Path) -> str:
    require(relative.is_file(), f"missing file: {relative.relative_to(ROOT).as_posix()}")
    text = relative.read_text(encoding="utf-8")
    require(not text.startswith("\ufeff"), f"BOM in {relative.relative_to(ROOT).as_posix()}")
    require("\r\n" not in text, f"CRLF in {relative.relative_to(ROOT).as_posix()}")
    return text


def strip_kotlin_comments(text: str) -> str:
    """Remove block and line comments, keeping string literals intact."""
    output: list[str] = []
    index, length = 0, len(text)
    in_string = False
    while index < length:
        char = text[index]
        if in_string:
            output.append(char)
            if char == "\\" and index + 1 < length:
                output.append(text[index + 1])
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            output.append(char)
            index += 1
            continue
        if char == "/" and index + 1 < length and text[index + 1] == "/":
            end = text.find("\n", index)
            index = length if end < 0 else end
            continue
        if char == "/" and index + 1 < length and text[index + 1] == "*":
            end = text.find("*/", index + 2)
            require(end >= 0, "unterminated block comment")
            index = end + 2
            output.append(" ")
            continue
        output.append(char)
        index += 1
    return "".join(output)


def strip_xml_comments(text: str) -> str:
    while True:
        start = text.find("<!--")
        if start < 0:
            return text
        end = text.find("-->")
        require(end >= 0, "unterminated XML comment")
        require(start < end, "malformed XML comment")
        text = text[:start] + " " + text[end + 3 :]


def read_pins() -> dict[str, str]:
    """Parse the file the way java.util.Properties reads it: key=value, no quotes."""
    text = read(TOOLCHAIN / "toolchain.properties")
    values: dict[str, str] = {}
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        require(
            not stripped.startswith("["),
            f"toolchain.properties line {number} is a section header; "
            "java.util.Properties has no sections, use plain key=value",
        )
        match = re.fullmatch(r"([a-z][a-z0-9-]*)=(\S(?:.*\S)?)", stripped)
        require(
            match is not None,
            f"toolchain.properties line {number} is not unquoted key=value: {line!r}",
        )
        key, value = match.group(1), match.group(2)
        require('"' not in value and "'" not in value, f"toolchain.properties {key} is quoted")
        require("\\" not in value, f"toolchain.properties {key} uses a properties escape")
        require(key not in values, f"toolchain.properties repeats {key}")
        values[key] = value
    require(tuple(values) == PIN_KEYS, f"toolchain.properties keys are {tuple(values)}")
    return values


def check_pins(pins: dict[str, str]) -> None:
    require(pins["extension-root"] == "android/toolchain", "extension-root must be android/toolchain")
    require(pins["product-id"] == PRODUCT_ID, f"product-id must be {PRODUCT_ID}")
    require(pins["extension-id"] == EXTENSION_ID, f"extension-id must be {EXTENSION_ID}")
    require(
        pins["extension-id"] == pins["product-id"] + ".toolchain",
        "extension-id must be the product id plus .toolchain",
    )
    require(
        re.fullmatch(r"[0-9a-f]{40}", pins["contract-sha"]) is not None,
        "contract-sha must be a full 40-character commit SHA",
    )
    require(
        pins["contract-sha"] == CONTRACT_SHA,
        f"contract-sha is {pins['contract-sha']!r}, expected the frozen {CONTRACT_SHA}",
    )
    for key in ("gradle", "android-gradle-plugin", "build-tools"):
        require(
            re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", pins[key]) is not None,
            f"{key} must be a three-part version",
        )
    require(
        re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+(\.[0-9]+)?\.LTS", pins["hosted-jdk"])
        is not None,
        "hosted-jdk must name an exact Temurin LTS release",
    )
    for key in ("compile-sdk", "target-sdk", "min-sdk"):
        require(re.fullmatch(r"[0-9]+", pins[key]) is not None, f"{key} must be an integer")
    require(
        pins["compile-sdk"] == pins["target-sdk"],
        "compile-sdk and target-sdk must be installed together",
    )
    require(
        pins["build-tools"].split(".")[0] == pins["compile-sdk"],
        "build-tools major must match compile-sdk for the reviewed tuple",
    )
    require(int(pins["min-sdk"]) == 29, "min-sdk must be 29 for the Next API 29 probe")
    require(int(pins["min-sdk"]) < int(pins["compile-sdk"]), "min-sdk must be below compile-sdk")
    require(pins["java-bytecode"] == "17", "java-bytecode must stay 17")
    require(pins["abis"] == "arm64-v8a,x86_64", "abis must be arm64-v8a,x86_64 in that order")
    require(pins["driver"] == "libqfli_toolchain.so", "driver must be libqfli_toolchain.so")
    require(pins["payload-root"] == "src/main/jniLibs", "payload-root must be src/main/jniLibs")
    require(
        re.fullmatch(r"[0-9][A-Za-z0-9._-]{0,63}", pins["version"]) is not None,
        "version does not match the release version grammar",
    )
    require(
        pins["version"] == "0.0.0-scaffold",
        "the committed version must stay the scaffold marker, not a release claim",
    )
    require(
        re.fullmatch(r"[1-9][0-9]{0,9}", pins["version-code"]) is not None
        and 1 <= int(pins["version-code"]) <= 2_100_000_000,
        "version-code must be a positive Android version code",
    )


def check_pin_table(pins: dict[str, str]) -> None:
    text = read(TOOLCHAIN / "PINS.md")
    rows: dict[str, str] = {}
    for line in text.splitlines():
        match = re.fullmatch(r"\|\s*([^|]+?)\s*\|\s*`([^`]+)`\s*\|.*", line)
        if match:
            rows[match.group(1)] = match.group(2)
    require(bool(rows), "PINS.md has no pin table rows")
    for label, key in PIN_LABELS.items():
        require(label in rows, f"PINS.md pin table is missing the row {label!r}")
        require(
            rows[label] == pins[key],
            f"PINS.md {label} is {rows[label]!r} but toolchain.properties {key} is {pins[key]!r}",
        )
    for label in rows:
        require(label in PIN_LABELS, f"PINS.md pin row {label!r} has no toolchain.properties pin")
    # No NDK pin row belongs here: the runtime is built from Dart DEPS, and its NDK
    # is recorded later by the runtime receipt. Prose may explain that; a table row
    # must not claim one.
    require(
        not any("ndk" in label.lower() for label in rows),
        "PINS.md must not carry an NDK pin row for the Dart-built runtime",
    )
    require(
        GRADLE_BIN_SHA256 in text,
        "PINS.md must record the reviewed Gradle distribution digest",
    )


def check_settings(pins: dict[str, str]) -> None:
    code = strip_kotlin_comments(read(TOOLCHAIN / "settings.gradle.kts"))
    require(
        'id("com.android.application") version "' + pins["android-gradle-plugin"] + '"' in code,
        "settings plugin pin differs from toolchain.properties",
    )
    includes = re.findall(r"^include\((.+)\)$", code, re.MULTILINE)
    require(includes == ['":app"'], f"settings must include exactly :app, found {includes}")
    require(f'rootProject.name = "{ROOT_NAME}"' in code, f"settings root name must be {ROOT_NAME}")
    require("FAIL_ON_PROJECT_REPOS" in code, "settings must fail on project repositories")
    for forbidden in ("includeBuild", "local.properties", "flutter"):
        require(forbidden not in code, f"settings must not reference {forbidden!r}")


def check_root_build() -> None:
    code = strip_kotlin_comments(read(TOOLCHAIN / "build.gradle.kts"))
    require(
        "dev.flutter.fluttergradle.FlutterPlugin" in code,
        "root build must assert the Flutter Gradle plugin is absent",
    )
    require("includedBuilds" in code, "root build must assert no composite build is included")
    require("plugins {" not in code, "root build must not apply plugins")
    require("android {" not in code, "root build must not configure the Android extension")
    for forbidden in ("local.properties", "flutter.sdk", "build/app", "signingConfigs"):
        require(forbidden not in code, f"root build must not reference {forbidden!r}")


def check_module(pins: dict[str, str]) -> None:
    code = strip_kotlin_comments(read(TOOLCHAIN / "app/build.gradle.kts"))
    require('id("com.android.application")' in code, "module must apply com.android.application")
    require(
        'check(rootProject.name == "' + ROOT_NAME + '")' in code,
        "module must assert the expected root name",
    )
    require(
        "projectDir.parentFile == rootProject.projectDir" in code,
        "module must assert it is a direct child of the toolchain root",
    )
    for forbidden in FORBIDDEN_MODULE_COUPLING:
        require(forbidden not in code, f"module must not reference {forbidden!r}")

    require("namespace = extensionId" in code, "namespace must come from the extension id")
    require("applicationId = extensionId" in code, "applicationId must come from the extension id")
    for key in ("compile-sdk", "build-tools", "min-sdk", "target-sdk", "gradle"):
        require(f'pin("{key}")' in code, f"module must read {key} from toolchain.properties")
    require(
        'layout.projectDirectory.dir(pin("payload-root"))' in code,
        "module must derive the payload root from the pin",
    )
    require("useLegacyPackaging = true" in code, "module must keep legacy jniLibs packaging")
    require('keepDebugSymbols.add("**/*.so")' in code, "module must keep staged ELF bytes unchanged")
    require("buildConfig = false" in code, "module must disable BuildConfig")
    require("signingConfig = null" in code, "module must not sign; keys live in the release repo")
    require("JavaVersion.VERSION_17" in code, "module must target Java 17 bytecode")
    require(
        'check(abis == listOf("arm64-v8a", "x86_64"))' in code,
        "module must assert the reviewed ABI list",
    )

    require('manifestPlaceholders["toolchainActions"] = "[]"' in code, "actions must stay empty")
    require('manifestPlaceholders["toolchainCommands"] = "{}"' in code, "commands must stay empty")
    require(
        'manifestPlaceholders["toolchainProtocol"] = "qfli-toolchain/1"' in code,
        "protocol placeholder must be qfli-toolchain/1",
    )
    require(
        'manifestPlaceholders["toolchainLanguage"] = "note"' in code,
        "language placeholder must be note",
    )


def check_payload_gate() -> None:
    code = strip_kotlin_comments(read(TOOLCHAIN / "app/build.gradle.kts"))
    lines = code.splitlines()

    register = [
        index for index, line in enumerate(lines)
        if "val verifyToolchainPayloadStaged by tasks.registering" in line
    ]
    require(len(register) == 1, "module must register exactly one payload gate task")
    android_extension_blocks = [
        index for index, line in enumerate(lines)
        if line.strip() == "android {"
        or re.fullmatch(
            r"extensions\.configure<ApplicationExtension>\s*\{", line.strip()
        )
    ]
    require(
        len(android_extension_blocks) == 1,
        "module must configure the android extension through exactly one recognized DSL block",
    )
    require(
        register[0] < android_extension_blocks[0],
        "the payload gate must be registered before the android extension is configured",
    )
    require(
        not any("preBuild" in line for line in lines),
        "the payload gate must not hang on preBuild; manifest tasks must stay runnable",
    )

    # Every payload file must be checked per ABI and probed as an ELF image.
    require("abis.associateWith" in code, "payload paths must be derived per ABI from the pin")
    require("$abi/$driverName" in code, "payload path must use the ABI and driver pin")
    require("0x7f" in code and "'E'" in code, "the gate must probe the ELF magic")
    require("readNBytes(4)" in code, "the ELF header probe must read four bytes safely")
    require(
        'libapp.so' in code and 'one ABI for two' in code,
        "the gate must refuse libapp.so and refuse one ABI covering two",
    )
    require(
        'gradleProperty("toolchainPayloadRoot")' in code,
        "module must expose the external staging override",
    )
    require("isAbsolute" in code, "an external staging root must be absolute")

    wiring = [
        index for index, line in enumerate(lines)
        if "dependsOn(verifyToolchainPayloadStaged)" in line
    ]
    require(len(wiring) == 1, "the payload gate must be wired exactly once")
    matcher_start = max(
        (index for index in range(0, wiring[0]) if "tasks.matching" in lines[index]),
        default=None,
    )
    require(matcher_start is not None, "the payload gate must be wired through tasks.matching")
    matcher_block = "\n".join(lines[matcher_start : wiring[0]])
    require(
        "NativeLibs" in matcher_block,
        "the payload gate must cover merge*NativeLibs*, where payload bytes enter the package",
    )
    for family in PACKAGING_FAMILIES:
        require(
            f'"{family}"' in code and "packagingFamilies.any" in matcher_block,
            f"the payload gate must cover the {family} task family",
        )
    require(
        '"package"' not in matcher_block,
        "the payload gate must not match package*; packageReleaseResources would block "
        "the merged-manifest proof",
    )
    for forbidden in ("preBuild", "Manifest", "process"):
        require(
            forbidden not in matcher_block,
            f"the payload gate must not match {forbidden!r}; manifest tasks must run without payload",
        )


def check_manifest() -> None:
    code = strip_xml_comments(read(TOOLCHAIN / "app/src/main/AndroidManifest.xml"))
    for forbidden in FORBIDDEN_MANIFEST:
        require(forbidden not in code, f"manifest must not contain {forbidden!r}")
    require(code.count("<manifest") == 1, "manifest must declare one <manifest> element")
    require(code.count("<application") == 1, "manifest must declare one <application> element")
    require(code.count("</application>") == 1, "manifest <application> must be closed")
    require('android:hasCode="false"' in code, "manifest must declare hasCode=false")
    require(
        'android:extractNativeLibs="true"' in code,
        "manifest must declare extractNativeLibs=true",
    )
    require(
        'android:allowBackup="false"' in code,
        "manifest must disable backup for a payload-only package",
    )
    names = re.findall(r'android:name="(com\.azurekiln\.qfli\.toolchain\.[A-Za-z]+)"', code)
    require(tuple(names) == METADATA_NAMES, f"manifest metadata entries are {names}")
    for placeholder in MANIFEST_PLACEHOLDERS:
        require(placeholder in code, f"manifest must use the placeholder {placeholder}")


def check_gradle_properties(pins: dict[str, str]) -> None:
    text = read(TOOLCHAIN / "gradle.properties")
    for expected in (
        "android.useAndroidX=false",
        "android.nonTransitiveRClass=true",
        "android.builder.sdkDownload=false",
    ):
        require(expected in text, f"gradle.properties must declare {expected}")
    wrapper = read(TOOLCHAIN / "gradle/wrapper/gradle-wrapper.properties")
    require(
        f"gradle-{pins['gradle']}-bin.zip" in wrapper,
        "wrapper distributionUrl must match the Gradle pin exactly",
    )
    require(
        "distributionSha256Sum=" + GRADLE_BIN_SHA256 in wrapper,
        "wrapper must pin the reviewed Gradle distribution digest",
    )


def check_readme() -> None:
    text = read(TOOLCHAIN / "README.md")
    require("does not contain a runtime" in text, "README must state it holds no runtime")
    require(GRADLE_BIN_SHA256 in text, "README must record the Gradle distribution digest")
    require("assembleRelease" in text, "README must state the fail-closed assemble proof")


def inspect_scope() -> None:
    pins = read_pins()
    check_pins(pins)
    check_pin_table(pins)
    check_settings(pins)
    check_root_build()
    check_module(pins)
    check_payload_gate()
    check_manifest()
    check_gradle_properties(pins)
    check_readme()
    print(
        f"PASS scaffold inspect: {EXTENSION_ID}, "
        f"Gradle {pins['gradle']} / AGP {pins['android-gradle-plugin']}, SDK {pins['compile-sdk']}"
    )


def workflow_scope() -> None:
    """What the workflow must not do, and the Gradle tasks it must run.

    Acceptance is the hosted Gradle run and the merged XML, so this scope does
    not mirror the step list or assert prose.
    """
    pins = read_pins()
    text = read(WORKFLOW)

    triggers = text.split("\npermissions:", 1)[0]
    require("pull_request:" in triggers, "workflow must run on pull_request")
    require("workflow_dispatch:" in triggers, "workflow must be manually dispatchable")
    require("\npermissions:" in text, "workflow must declare permissions")
    permissions = text.split("\npermissions:", 1)[1].split("\njobs:", 1)[0]
    require("contents: read" in permissions, "workflow must request contents: read")
    require(": write" not in permissions, "workflow must not request a write permission")

    for line in text.splitlines():
        match = re.search(r"uses:\s*(\S+)", line)
        if match is None:
            continue
        reference = match.group(1)
        require(
            re.fullmatch(r"[^@\s]+@[0-9a-f]{40}", reference) is not None,
            f"action is not pinned to a full commit SHA: {reference}",
        )

    # The scaffold gate proves configuration, the merged manifest and a
    # fail-closed assemble. It must never upload a package or publish a release.
    for forbidden in (
        "upload-artifact",
        "action-gh-release",
        "gh release",
        "qfli-toolchain-note-android",
    ):
        require(forbidden not in text, f"scaffold workflow must not use {forbidden!r}")

    for required in (
        ":app:help",
        ":app:processReleaseMainManifest",
        ":app:assembleRelease",
        "verify_toolchain_manifest.py",
        GRADLE_BIN_SHA256,
        CONTRACT_SHA,
        "sha256sum --check",
        "--project-dir android/toolchain",
        "TOOLCHAIN_GRADLE: '" + pins["gradle"] + "'",
    ):
        require(required in text, f"workflow must use: {required}")

    print(f"PASS scaffold workflow: {WORKFLOW.relative_to(ROOT).as_posix()}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scope", choices=("inspect", "workflow", "all"))
    args = parser.parse_args()
    try:
        if args.scope in ("inspect", "all"):
            inspect_scope()
        if args.scope in ("workflow", "all"):
            workflow_scope()
    except Failure as error:
        print(f"FAIL {args.scope}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

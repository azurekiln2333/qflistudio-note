#!/usr/bin/env python3
"""Verify a real merged AndroidManifest.xml against the toolchain container contract.

This reads the manifest that Gradle and AGP actually produced, not the source
manifest. The source manifest is reviewed statically by
tool/ci/check_toolchain_scaffold.py; this file proves the merge result.

The scaffold has no payload, so actions must stay [] and commands must stay {}.
An installed package may only advertise capabilities it can serve.
"""

from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ElementTree
from pathlib import Path


ANDROID = "{http://schemas.android.com/apk/res/android}"

EXPECTED_PACKAGE = "com.azurekiln.qfli.note.toolchain"
EXPECTED_MIN_SDK = "29"
EXPECTED_TARGET_SDK = "36"

FORBIDDEN_TAGS = (
    "uses-permission",
    "uses-permission-sdk-23",
    "permission",
    "permission-group",
    "permission-tree",
    "uses-feature",
    "uses-library",
    "uses-native-library",
    "activity",
    "activity-alias",
    "service",
    "receiver",
    "provider",
    "intent-filter",
    "instrumentation",
    "queries",
)

FORBIDDEN_MANIFEST_ATTRIBUTES = (
    "sharedUserId",
    "sharedUserLabel",
)

FORBIDDEN_APPLICATION_ATTRIBUTES = (
    "debuggable",
    "process",
    "permission",
    "backupAgent",
    "manageSpaceActivity",
    "networkSecurityConfig",
    "usesCleartextTraffic",
    "requestLegacyExternalStorage",
    "testOnly",
    "appComponentFactory",
    "zygotePreloadName",
    "classLoader",
    "vmSafeMode",
)

EXPECTED_METADATA = {
    "com.azurekiln.qfli.toolchain.protocol": "qfli-toolchain/1",
    "com.azurekiln.qfli.toolchain.language": "note",
    "com.azurekiln.qfli.toolchain.actions": "[]",
    "com.azurekiln.qfli.toolchain.commands": "{}",
    "com.azurekiln.qfli.toolchain.manifest": "qfli-toolchain/manifest.json",
}

VERSIONED_METADATA = (
    "com.azurekiln.qfli.toolchain.version",
    "com.azurekiln.qfli.toolchain.assetsVersion",
)

# Android's android:versionCode is a signed 32-bit int rendered as ASCII decimal
# without sign, padding or leading zeros. Leading zeros are rejected because two
# spellings of one number must not both be acceptable in a provenance record.
VERSION_CODE = r"(?:[1-9][0-9]{0,9})"


class Failure(RuntimeError):
    pass


def require(condition: object, message: str) -> None:
    if not condition:
        raise Failure(message)


def attribute(element: ElementTree.Element, name: str) -> str | None:
    return element.get(ANDROID + name)


def verify(path: Path, expected_version: str) -> None:
    require(path.is_file(), f"merged manifest is missing: {path}")
    require(path.stat().st_size > 0, f"merged manifest is empty: {path}")
    require(
        not path.read_bytes().startswith(b"\xef\xbb\xbf"),
        "merged manifest must not start with a BOM",
    )
    root = ElementTree.parse(path).getroot()
    require(root.tag == "manifest", f"root element is {root.tag!r}, expected 'manifest'")

    package = root.get("package")
    require(package == EXPECTED_PACKAGE, f"merged package is {package!r}, expected {EXPECTED_PACKAGE}")

    # Root sharedUserId would share a uid and data directory between packages.
    for name in FORBIDDEN_MANIFEST_ATTRIBUTES:
        require(
            root.get("android:" + name) is None and attribute(root, name) is None,
            f"merged <manifest> must not declare {name}",
        )

    # AGP injects versionCode/versionName from defaultConfig onto <manifest>.
    version_code = attribute(root, "versionCode")
    require(version_code is not None, "merged manifest declares no android:versionCode")
    require(
        version_code.isascii() and version_code.isdigit() and version_code == version_code.strip(),
        f"merged android:versionCode is not canonical ASCII decimal: {version_code!r}",
    )
    require(
        re.fullmatch(VERSION_CODE, version_code) is not None,
        f"merged android:versionCode is not canonical positive decimal: {version_code!r}",
    )
    require(
        1 <= int(version_code) <= 2_100_000_000,
        "merged android:versionCode is outside the scaffold build's version range",
    )

    version_name = attribute(root, "versionName")
    require(
        version_name == expected_version,
        f"merged android:versionName is {version_name!r}, expected {expected_version!r}",
    )

    tags = [element.tag for element in root.iter()]
    for tag in FORBIDDEN_TAGS:
        require(tag not in tags, f"merged manifest declares a forbidden <{tag}> element")

    applications = root.findall("application")
    require(len(applications) == 1, f"merged manifest has {len(applications)} <application> elements")
    application = applications[0]

    require(
        attribute(application, "hasCode") == "false",
        "merged manifest must keep android:hasCode=false",
    )
    require(
        attribute(application, "extractNativeLibs") == "true",
        "merged manifest must keep android:extractNativeLibs=true; the packaged payload relies on it",
    )
    require(
        attribute(application, "allowBackup") == "false",
        "merged manifest must keep android:allowBackup=false",
    )
    for name in ("label", "icon", "name"):
        require(
            attribute(application, name) is None,
            f"a payload container must not declare android:{name}",
        )
    for name in FORBIDDEN_APPLICATION_ATTRIBUTES:
        require(
            attribute(application, name) is None,
            f"merged <application> must not declare android:{name}",
        )

    # Exactly one uses-sdk, declaring the reviewed bounds. AGP always emits one
    # for a package with minSdk/targetSdk set, so a missing or duplicated element
    # means the merge did not go through the reviewed configuration.
    uses_sdk = root.findall("uses-sdk")
    require(len(uses_sdk) == 1, f"merged manifest has {len(uses_sdk)} <uses-sdk> elements, expected 1")
    min_sdk = attribute(uses_sdk[0], "minSdkVersion")
    target_sdk = attribute(uses_sdk[0], "targetSdkVersion")
    require(min_sdk == EXPECTED_MIN_SDK, f"merged minSdkVersion is {min_sdk!r}, expected {EXPECTED_MIN_SDK}")
    require(
        target_sdk == EXPECTED_TARGET_SDK,
        f"merged targetSdkVersion is {target_sdk!r}, expected {EXPECTED_TARGET_SDK}",
    )

    metadata = application.findall("meta-data")
    declared: dict[str, str] = {}
    for entry in metadata:
        name = attribute(entry, "name")
        value = attribute(entry, "value")
        require(name is not None, "a <meta-data> entry has no android:name")
        require(value is not None, f"<meta-data> {name} has no android:value")
        require(not value.startswith("@"), f"<meta-data> {name} must be a literal value")
        require(name not in declared, f"<meta-data> {name} is declared twice")
        declared[name] = value

    expected = dict(EXPECTED_METADATA)
    for name in VERSIONED_METADATA:
        expected[name] = expected_version
    require(
        set(declared) == set(expected),
        "merged metadata set is "
        + repr(sorted(declared))
        + ", expected "
        + repr(sorted(expected)),
    )
    for name, value in expected.items():
        require(
            declared[name] == value,
            f"merged {name} is {declared[name]!r}, expected {value!r}",
        )

    # The scaffold must never advertise a capability it cannot serve.
    require(
        declared["com.azurekiln.qfli.toolchain.actions"] == "[]",
        "scaffold must not advertise actions",
    )
    require(
        declared["com.azurekiln.qfli.toolchain.commands"] == "{}",
        "scaffold must not advertise commands",
    )

    print(
        f"PASS merged manifest {path}: package={package} "
        f"versionCode={version_code} versionName={version_name} "
        f"hasCode=false extractNativeLibs=true components=0 permissions=0 "
        f"metadata={len(declared)} actions=[] commands={{}}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--expected-version", required=True)
    args = parser.parse_args()
    try:
        verify(args.manifest, args.expected_version)
    except Failure as error:
        print(f"FAIL merged manifest: {error}", file=sys.stderr)
        return 1
    except ElementTree.ParseError as error:
        print(f"FAIL merged manifest is not valid XML: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Hosted-only core preparation and post-pub package identity checks."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import urljoin, urlsplit
from urllib.request import url2pathname


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def revision(root: Path) -> str:
    return subprocess.check_output(
        ["git", "-C", str(root), "rev-parse", "HEAD"], text=True,
    ).strip()


def local_uri(uri: str, base: Path) -> Path:
    parsed = urlsplit(urljoin(base.as_uri(), uri))
    if parsed.scheme != "file" or parsed.netloc not in ("", "localhost") or parsed.query or parsed.fragment:
        raise ValueError("Package roots must be local file URIs")
    return Path(url2pathname(parsed.path)).resolve(strict=True)


def identity(args: argparse.Namespace) -> dict:
    core = args.root.parent / "qflistudio-core"
    for label, expected in (("core", args.core_ref), ("SDK", args.sdk_revision)):
        if not re.fullmatch(r"[0-9a-f]{40}", expected):
            raise ValueError(f"{label} revision must be a full immutable SHA")
    if revision(core) != args.core_ref or revision(args.sdk_root) != args.sdk_revision:
        raise ValueError("Core or Flutter checkout differs from the selected immutable revision")
    executables = {}
    for name in ("flutter", "dart"):
        found = shutil.which(name)
        expected = [args.sdk_root / "bin" / (name + (".bat" if os.name == "nt" else ""))]
        if name == "dart":
            expected.append(args.sdk_root / "bin/cache/dart-sdk/bin" / ("dart.exe" if os.name == "nt" else "dart"))
        if not found or not any(path.is_file() and Path(found).samefile(path) for path in expected):
            raise ValueError(f"PATH {name} does not belong to the selected Flutter SDK")
        executables[name] = str(Path(found).resolve())
    return {
        "note_ref": revision(args.root), "core_ref": args.core_ref,
        "sdk_revision": args.sdk_revision, "flavor": args.flavor,
        "sdk_root": str(args.sdk_root), "core_root": str(core.resolve(strict=True)),
        "executables": executables,
        "helper_sha256": digest(core / "tool/ci/prepare_flutter_core.py"),
    }


def preparation_report(args: argparse.Namespace, selected: dict) -> dict:
    report = json.loads((args.evidence / "core-preparation.json").read_text(encoding="utf-8"))
    if (report.get("flavor") != args.flavor
            or report.get("sdk_revision") != args.sdk_revision
            or Path(report["core_root"]).resolve(strict=True) != Path(selected["core_root"])):
        raise ValueError("Core preparation report does not match selected inputs")
    core = Path(selected["core_root"])
    view = (core / report["view"]).resolve(strict=True)
    if not view.is_relative_to(core) or digest(view) != report.get("view_sha256"):
        raise ValueError("Prepared core view differs from its recorded hash")
    if args.flavor == "ohos" and (
        report.get("native_ohos_view_preserved") is not True or report.get("changed") is not False
    ):
        raise ValueError("OHOS preparation must preserve the native view")
    return report


def prepare(args: argparse.Namespace, selected: dict) -> None:
    helper = Path(selected["core_root"]) / "tool/ci/prepare_flutter_core.py"
    with (args.evidence / "core-preparation.json").open("wb") as stdout, (
        args.evidence / "core-preparation.stderr.log"
    ).open("wb") as stderr:
        result = subprocess.run([
            sys.executable, str(helper), "--flavor", args.flavor,
            "--sdk-root", str(args.sdk_root), "--sdk-revision", args.sdk_revision,
        ], cwd=args.root, stdout=stdout, stderr=stderr, timeout=300)
    if result.returncode:
        print((args.evidence / "core-preparation.stderr.log").read_text(encoding="utf-8", errors="replace"), file=sys.stderr)
        raise ValueError(f"Core preparation failed with exit {result.returncode}")
    preparation_report(args, selected)
    write_json(args.evidence / "core-identity.json", selected)
    print((args.evidence / "core-preparation.json").read_text(encoding="utf-8"))


def verify(args: argparse.Namespace, selected: dict) -> None:
    prepared_identity = json.loads((args.evidence / "core-identity.json").read_text(encoding="utf-8"))
    if prepared_identity != selected:
        raise ValueError("Selected core/SDK identity changed after preparation")
    preparation_report(args, selected)
    config_path = args.root / ".dart_tool/package_config.json"
    config = json.loads(config_path.read_text(encoding="utf-8"))
    core = Path(selected["core_root"])
    expected = {
        "qfli_note": args.root, "qfli_studio_core": core,
        "re_editor": core / "vendor/re_editor", "xterm": core / "vendor/xterm",
        "flutter": args.sdk_root / "packages/flutter",
    }
    roots = {}
    for name, wanted in expected.items():
        entries = [entry for entry in config["packages"] if entry.get("name") == name]
        if len(entries) != 1 or entries[0].get("packageUri") != "lib/":
            raise ValueError(f"Missing, duplicate or unexpected package entry: {name}")
        actual = local_uri(entries[0]["rootUri"], config_path)
        if actual != wanted.resolve(strict=True):
            raise ValueError(f"Resolved package root differs from selected checkout: {name}")
        roots[name] = str(actual)
    if "flutterRoot" in config and local_uri(config["flutterRoot"], config_path) != args.sdk_root:
        raise ValueError("package_config Flutter root differs from selected SDK")
    report = {
        **selected, "package_roots": roots,
        "package_config_sha256": digest(config_path),
        "pubspec_lock_sha256": digest(args.root / "pubspec.lock"),
        "core_preparation_sha256": digest(args.evidence / "core-preparation.json"),
    }
    write_json(args.evidence / f"package-resolution-{args.phase}.json", report)
    print(json.dumps(report, indent=2))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("prepare", "verify"))
    parser.add_argument("--flavor", choices=("official", "ohos"), default="official")
    parser.add_argument("--sdk-root", default=os.environ.get("FLUTTER_ROOT", ""))
    parser.add_argument("--sdk-revision", default=os.environ.get("FLUTTER_REF", ""))
    parser.add_argument("--core-ref", default=os.environ.get("CORE_REF", ""))
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--phase", choices=("pub", "hap", "app"), default="pub")
    args = parser.parse_args()
    try:
        if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
            raise ValueError("Core integration is restricted to GitHub-hosted runners")
        if not args.sdk_root:
            raise ValueError("Explicit SDK root or FLUTTER_ROOT is required")
        args.root = Path.cwd().resolve(strict=True)
        args.sdk_root = Path(args.sdk_root).resolve(strict=True)
        args.evidence.mkdir(parents=True, exist_ok=True)
        selected = identity(args)
        if args.command == "prepare":
            prepare(args, selected)
        else:
            verify(args, selected)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"core integration: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

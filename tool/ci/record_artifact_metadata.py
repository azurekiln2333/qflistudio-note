#!/usr/bin/env python3
"""Write a safe checksum manifest for cloud-produced candidate files.

The command accepts files only. It rejects directories and symlinks so a raw
build folder cannot be reported as an installer. Paths in the manifest stay
relative to the checkout and never expose runner-local absolute paths.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import sys


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def relative_file(root: Path, value: str) -> tuple[Path, str]:
    path = Path(value)
    supplied = path if path.is_absolute() else root / path
    if supplied.is_symlink():
        raise ValueError(f"artifact must not be a symlink: {value}")
    candidate = supplied.resolve()
    if not candidate.is_file():
        raise ValueError(f"artifact must be a regular file: {value}")
    if candidate.stat().st_size == 0:
        raise ValueError(f"artifact must not be empty: {value}")
    try:
        relative = candidate.relative_to(root)
    except ValueError as error:
        raise ValueError(f"artifact must stay inside checkout: {value}") from error
    return candidate, relative.as_posix()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--platform", required=True)
    parser.add_argument("--format", required=True)
    parser.add_argument("--signing-state", required=True)
    parser.add_argument("--signing-limit", required=True)
    parser.add_argument("--artifact", action="append", required=True)
    parser.add_argument("--blocker", action="append", default=[])
    parser.add_argument("--source-revision", default=os.environ.get("GITHUB_SHA", ""))
    parser.add_argument("--core-revision", default="")
    parser.add_argument("--toolchain", default="")
    parser.add_argument("--installable", action="store_true")
    parser.add_argument("--production-ready", action="store_true")
    args = parser.parse_args()

    root = args.root.resolve()
    if not root.is_dir():
        raise ValueError(f"checkout root is not a directory: {root}")
    output = args.output if args.output.is_absolute() else root / args.output
    output = output.resolve()
    artifacts = []
    seen = set()
    for value in args.artifact:
        path, relative = relative_file(root, value)
        if relative in seen:
            raise ValueError(f"duplicate artifact: {relative}")
        seen.add(relative)
        artifacts.append({
            "path": relative,
            "bytes": path.stat().st_size,
            "sha256": sha256(path),
        })
    artifacts.sort(key=lambda item: item["path"])

    try:
        output_relative = output.relative_to(root).as_posix()
    except ValueError as error:
        raise ValueError("metadata output must stay inside checkout") from error
    if output_relative in seen:
        raise ValueError("metadata output cannot also be an artifact")

    document = {
        "schemaVersion": 1,
        "status": "candidate",
        "platform": args.platform,
        "format": args.format,
        "sourceRevision": args.source_revision,
        "coreRevision": args.core_revision,
        "toolchain": args.toolchain,
        "signingState": args.signing_state,
        "signingLimit": args.signing_limit,
        "productionReady": bool(args.production_ready),
        "installable": bool(args.installable),
        "blockers": list(dict.fromkeys(args.blocker)),
        "artifacts": artifacts,
        "workflowRun": os.environ.get("GITHUB_RUN_ID", ""),
        "createdAt": datetime.now(timezone.utc).isoformat(),
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    # Safe, relative-path provenance for Actions logs and handoff records.
    print(json.dumps(document, ensure_ascii=False, sort_keys=True))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

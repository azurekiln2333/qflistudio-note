#!/usr/bin/env python3
"""Record source and generated native inputs without uploading build trees."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import sys


SKIP_DIRECTORIES = {
    ".git",
    ".gradle",
    ".hvigor",
    ".pub-cache",
    "Pods",
    "node_modules",
    "oh_modules",
}


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def add_file(root: Path, path: Path, entries: dict[str, dict[str, object]]) -> None:
    if path.is_symlink():
        raise ValueError(f"symlink is not a native input: {path}")
    if not path.is_file():
        raise ValueError(f"native input is not a file: {path}")
    try:
        relative = path.resolve().relative_to(root).as_posix()
    except ValueError as error:
        raise ValueError(f"native input is outside checkout: {path}") from error
    entries[relative] = {
        "bytes": path.stat().st_size,
        "sha256": sha256(path),
    }


def add_tree(root: Path, value: str, entries: dict[str, dict[str, object]]) -> None:
    path = (root / value).resolve()
    if not path.is_dir():
        raise ValueError(f"generated root is not a directory: {value}")
    for current_root, directories, files in os.walk(path, followlinks=False):
        directories[:] = sorted(name for name in directories if name not in SKIP_DIRECTORIES)
        for name in sorted(files):
            current = Path(current_root) / name
            if current.is_symlink():
                continue
            add_file(root, current, entries)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--platform", required=True)
    parser.add_argument("--source-revision", default=os.environ.get("GITHUB_SHA", ""))
    parser.add_argument("--core-revision", default="")
    parser.add_argument("--toolchain", default="")
    parser.add_argument("--input", action="append", default=[])
    parser.add_argument("--generated-root", action="append", default=[])
    args = parser.parse_args()

    root = args.root.resolve()
    if not root.is_dir():
        raise ValueError(f"checkout root is not a directory: {root}")
    entries: dict[str, dict[str, object]] = {}
    for value in args.input:
        path = Path(value)
        if path.is_absolute():
            path = path.resolve()
        else:
            path = (root / path).resolve()
        add_file(root, path, entries)
    for value in args.generated_root:
        add_tree(root, value, entries)
    if not entries:
        raise ValueError("no native inputs were recorded")

    output = args.output if args.output.is_absolute() else root / args.output
    output = output.resolve()
    try:
        output_relative = output.relative_to(root).as_posix()
    except ValueError as error:
        raise ValueError("metadata output must stay inside checkout") from error
    entries.pop(output_relative, None)
    document = {
        "schemaVersion": 1,
        "platform": args.platform,
        "sourceRevision": args.source_revision,
        "coreRevision": args.core_revision,
        "toolchain": args.toolchain,
        "excludedDirectories": sorted(SKIP_DIRECTORIES),
        "inputs": [{"path": path, **entries[path]} for path in sorted(entries)],
        "createdAt": datetime.now(timezone.utc).isoformat(),
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

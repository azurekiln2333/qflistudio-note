#!/usr/bin/env python3
"""Regenerate missing ignored platform tooling on a disposable hosted runner."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=["android", "linux", "windows", "macos", "ios"])
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise SystemExit("This build preparation runs only in GitHub Actions.")
    flutter = shutil.which("flutter")
    if not flutter:
        raise SystemExit("Flutter is absent from PATH.")
    # Keep the checked-in application/bridge sources. The generated seed supplies
    # only ignored wrapper/Podfile tooling that is missing in a clean clone.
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

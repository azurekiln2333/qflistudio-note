"""Verify packaged Note resources and Flutter ABIs, without claiming device execution."""

import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hap", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--abi", action="append", default=[])
    args = parser.parse_args()
    hap = args.hap.resolve()
    required_abis = args.abi or ["arm64-v8a", "x86_64"]
    sources = sorted((root / "assets/content").glob("*.json"))
    if not sources:
        raise SystemExit("No authored content assets found")
    report = {
        "artifact": str(args.hap).replace("\\", "/"),
        "sha256": hashlib.sha256(hap.read_bytes()).hexdigest(),
        "evidenceScope": "Package contents only; no signing or device acceptance",
        "assetChecks": [],
    }
    with ZipFile(hap) as archive:
        names = archive.namelist()
        engines = [name for name in names if name.endswith("/libflutter.so")]
        report["engineLibraries"] = engines
        for abi in required_abis:
            if not any(f"/{abi}/" in name for name in engines):
                raise SystemExit(f"Missing Flutter engine ABI: {abi}")
        for source in sources:
            matches = [name for name in names if name.endswith(f"/assets/content/{source.name}")]
            if len(matches) != 1:
                raise SystemExit(f"Expected exactly one packaged asset: {source.name}")
            data = source.read_bytes()
            if archive.read(matches[0]) != data:
                raise SystemExit(f"Stale or modified packaged asset: {source.name}")
            report["assetChecks"].append({
                "asset": source.name,
                "bytes": len(data),
                "sha256": hashlib.sha256(data).hexdigest(),
                "matchesSource": True,
            })
    if args.report:
        args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"PASS: {len(sources)} exact assets; ABIs {', '.join(required_abis)}; SHA256 {report['sha256']}")


if __name__ == "__main__":
    main()

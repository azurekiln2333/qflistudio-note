"""Corruption regressions for static audit-package binding, without an SDK/device."""

from __future__ import annotations

import argparse
from contextlib import contextmanager, redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import struct
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile


SPEC = importlib.util.spec_from_file_location("note_inspector", Path(__file__).with_name("inspect_note_audit.py"))
assert SPEC and SPEC.loader
INSPECTOR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(INSPECTOR)


def write_json(path: Path, value: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value), encoding="utf-8")


@contextmanager
def package_fixture(mutate_payload=None, mutate_record=None):
    with tempfile.TemporaryDirectory(prefix="note-audit-inspector-test-") as temporary:
        root = Path(temporary) / "qfli_note"
        output = root / "build/audit"
        output.mkdir(parents=True)
        (root / "tool/ohos").mkdir(parents=True)
        sdk = Path(temporary) / "Flutter SDK"
        (sdk / "packages/flutter").mkdir(parents=True)
        (root.parent / "qfli_studio_core/vendor/re_editor").mkdir(parents=True)
        package_config = {"configVersion": 2, "flutterRoot": sdk.as_uri(), "packages": [
            {"name": name, "rootUri": uri, "packageUri": "lib/"}
            for name, uri in (("qfli_note", "../"), ("qfli_studio_core", "../../qfli_studio_core"),
                              ("re_editor", "../../qfli_studio_core/vendor/re_editor"),
                              ("flutter", (sdk / "packages/flutter").as_uri()))]}
        sources = {INSPECTOR.TARGET: b"void main() { audit(); }\n",
                   "lib/audit/runner.dart": b"void audit() {}\n",
                   ".dart_tool/package_config.json": json.dumps(package_config).encode(),
                   "ohos/local.properties": f"flutter.sdk={sdk.as_posix()}\n".encode()}
        sources.update({"assets/content/" + name: b'{"entries": []}' for name in INSPECTOR.CONTENT_FILES})
        for name, data in sources.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        inputs = [{"path": name, "sha256": INSPECTOR.digest(data)} for name, data in sorted(sources.items())]
        core_data = b"const sharedCore = true;\n"
        core_path = root.parent / "qfli_studio_core/lib/core.dart"
        core_path.parent.mkdir(parents=True)
        core_path.write_bytes(core_data)
        core_input = {"path": "lib/core.dart", "sha256": INSPECTOR.digest(core_data)}
        source_manifest = {"expectedCount": 244, "sourceFiles": {item["path"]: item["sha256"] for item in inputs},
                           "buildEnvironment": INSPECTOR.build_environment(root),
                           "dependencies": {"qfli_studio_core": {"revision": "fixture-core-revision",
                                                                  "files": {core_input["path"]: core_input["sha256"]}}}}
        manifest_path = output / "audit-input-manifest.json"
        write_json(manifest_path, source_manifest)
        identity = {"buildRevision": "fixture-note-revision", "coreRevision": "fixture-core-revision",
                    "flutterVersion": "fixture-flutter-version", "engineRevision": "fixture-engine-revision",
                    "manifestSha256": INSPECTOR.file_digest(manifest_path)}
        elf = bytearray(64)
        elf[:6] = b"\x7fELF\x02\x01"
        struct.pack_into("<H", elf, 18, 62)
        payload = {"module.json": json.dumps({
            "app": {"bundleName": INSPECTOR.BUNDLE, "debug": True, "buildMode": "debug", "compileSdkVersion": 26},
            "module": {"type": "entry", "mainElement": "EntryAbility", "requestPermissions": []},
        }).encode(), "pack.info": json.dumps({"summary": {"app": {"bundleName": INSPECTOR.BUNDLE}}}).encode(),
            "libs/x86_64/libflutter.so": bytes(elf),
            INSPECTOR.ASSETS + "kernel_blob.bin": b"\n".join([
                INSPECTOR.TARGET.encode(), sources[INSPECTOR.TARGET], sources["lib/audit/runner.dart"],
                *(value.encode() for value in identity.values())]),
        }
        payload.update({INSPECTOR.ASSETS + name: data for name, data in sources.items() if name.startswith("assets/")})
        if mutate_payload:
            mutate_payload(payload)
        unsigned = output / "note-audit-unsigned.hap"
        with zipfile.ZipFile(unsigned, "w") as archive:
            for name, data in payload.items():
                archive.writestr(name, data)
        artifact_hash = INSPECTOR.file_digest(unsigned)
        snapshot = "".join(f"{item['path']} {item['sha256']}\n" for item in inputs)
        record = {"schemaVersion": 1, "bundleName": INSPECTOR.BUNDLE, "target": INSPECTOR.TARGET,
                  "metadataRestored": True, "productionSigningProfileUnchanged": True,
                  "internetPermissionRemoved": True, "deviceExecuted": False,
                  "identity": identity, "manifestPath": str(manifest_path), "inputs": inputs,
                  "buildEnvironment": source_manifest["buildEnvironment"],
                  "dartDefines": [name + "=" + identity[key] for name, key in INSPECTOR.DEFINES.items()],
                  "sourceSnapshotSha256": INSPECTOR.digest(snapshot.encode()),
                  "dependencies": {"qfli_studio_core": {"revision": identity["coreRevision"], "inputs": [core_input]}},
                  "dependencySnapshotSha256": INSPECTOR.digest(
                      f"{identity['coreRevision']}\n{core_input['path']} {core_input['sha256']}\n".encode()),
                  "artifact": {"sha256": artifact_hash}, "unsignedSha256": artifact_hash,
                  "architecture": "ohos-x64"}
        if mutate_record:
            mutate_record(record)
        write_json(output / "build.json", record)
        args = argparse.Namespace(build_directory=output, unsigned=True)
        with patch.object(INSPECTOR, "__file__", str(root / "tool/ohos/inspect_note_audit.py")), \
                patch.object(INSPECTOR.subprocess, "run", return_value=SimpleNamespace(
                    returncode=0, stdout="fixture-core-revision\n")):
            yield args


class PackageBindingTests(unittest.TestCase):
    def test_complete_unsigned_package_has_no_execution_or_signature_claim(self):
        with package_fixture() as args:
            report = {}
            INSPECTOR.inspect(args, report)
            self.assertEqual(report["status"], "PASS")
            self.assertFalse(report["signature"]["verified"])
            self.assertFalse(report["kernel"]["entryExecutionVerified"])
            self.assertEqual(len(report["contentAssets"]), 9)

    def test_stale_packaged_content_rejected_even_with_updated_hap_hash(self):
        def change(payload):
            payload[INSPECTOR.ASSETS + "assets/content/note_examples_blocks.json"] = b'{"entries": ["stale"]}'
        with package_fixture(mutate_payload=change) as args:
            with self.assertRaisesRegex(ValueError, "Stale or modified authored JSON"):
                INSPECTOR.inspect(args, {})

    def test_production_entrypoint_in_kernel_is_rejected(self):
        def change(payload):
            payload[INSPECTOR.ASSETS + "kernel_blob.bin"] = b"lib/main.dart production only"
        with package_fixture(mutate_payload=change) as args:
            with self.assertRaisesRegex(ValueError, "Kernel lacks exact current audit source"):
                INSPECTOR.inspect(args, {})

    def test_arm64_image_under_x64_path_is_rejected(self):
        def change(payload):
            data = bytearray(payload["libs/x86_64/libflutter.so"])
            struct.pack_into("<H", data, 18, 183)
            payload["libs/x86_64/libflutter.so"] = bytes(data)
        with package_fixture(mutate_payload=change) as args:
            with self.assertRaisesRegex(ValueError, "ELF/path ABI mismatch"):
                INSPECTOR.inspect(args, {})

    def test_internet_permission_is_rejected(self):
        def change(payload):
            manifest = json.loads(payload["module.json"])
            manifest["module"]["requestPermissions"] = [{"name": "ohos.permission.INTERNET"}]
            payload["module.json"] = json.dumps(manifest).encode()
        with package_fixture(mutate_payload=change) as args:
            with self.assertRaisesRegex(ValueError, "requests Internet"):
                INSPECTOR.inspect(args, {})

    def test_incomplete_record_cannot_shrink_manifest_snapshot(self):
        def change(record):
            record["inputs"] = [item for item in record["inputs"] if item["path"] != "lib/audit/runner.dart"]
        with package_fixture(mutate_record=change) as args:
            with self.assertRaisesRegex(ValueError, "Build inputs differ"):
                INSPECTOR.inspect(args, {})

    def test_dirty_shared_core_is_rejected_even_when_git_revision_matches(self):
        with package_fixture() as args:
            core_path = args.build_directory.parents[2] / "qfli_studio_core/lib/core.dart"
            core_path.write_text("const sharedCore = false;\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "Shared-core source changed after build"):
                INSPECTOR.inspect(args, {})

    def test_changed_package_resolution_rejects_the_same_source_hashes(self):
        with package_fixture() as args:
            root = args.build_directory.parents[1]
            config_path = root / ".dart_tool/package_config.json"
            document = json.loads(config_path.read_text())
            redirected = root / "other-core"
            redirected.mkdir()
            next(item for item in document["packages"] if item["name"] == "qfli_studio_core")["rootUri"] = redirected.as_uri()
            write_json(config_path, document)
            with self.assertRaisesRegex(ValueError, "Package root differs"):
                INSPECTOR.inspect(args, {})

    def test_missing_build_environment_cannot_reuse_old_snapshot_record(self):
        with package_fixture(mutate_record=lambda record: record.pop("buildEnvironment")) as args:
            with self.assertRaisesRegex(ValueError, "Build record differs from frozen package/SDK environment"):
                INSPECTOR.inspect(args, {})

    def test_configuration_byte_drift_is_rejected_even_when_paths_match(self):
        with package_fixture() as args:
            root = args.build_directory.parents[1]
            properties = root / "ohos/local.properties"
            properties.write_text(properties.read_text() + "# changed after build\n")
            with self.assertRaisesRegex(ValueError, "differ from frozen build environment"):
                INSPECTOR.inspect(args, {})

    def test_cli_invalidates_stale_success_before_interrupted_inspection(self):
        with tempfile.TemporaryDirectory(prefix="note-inspector-interrupted-") as temporary:
            directory = Path(temporary)
            destination = directory / "inspection.json"
            write_json(destination, {"status": "PASS"})
            args = argparse.Namespace(build_directory=directory, unsigned=False, report=destination)
            with patch.object(INSPECTOR.argparse.ArgumentParser, "parse_args", return_value=args), \
                    patch.object(INSPECTOR, "inspect", side_effect=KeyboardInterrupt):
                with self.assertRaises(KeyboardInterrupt):
                    INSPECTOR.main()
            result = json.loads(destination.read_text(encoding="utf-8"))
            self.assertEqual(result["status"], "FAIL")
            self.assertFalse(result["deviceExecuted"])
            self.assertFalse(result["installationAccepted"])

    def test_cli_rejects_malformed_snapshot_shape_and_replaces_stale_success(self):
        with package_fixture() as args:
            manifest_path = args.build_directory / "audit-input-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["sourceFiles"] = []
            write_json(manifest_path, manifest)
            record_path = args.build_directory / "build.json"
            record = json.loads(record_path.read_text(encoding="utf-8"))
            record["identity"]["manifestSha256"] = INSPECTOR.file_digest(manifest_path)
            record["dartDefines"] = [name + "=" + record["identity"][key] for name, key in INSPECTOR.DEFINES.items()]
            write_json(record_path, record)
            args.report = args.build_directory / "unsigned-inspection.json"
            write_json(args.report, {"status": "PASS"})
            with patch.object(INSPECTOR.argparse.ArgumentParser, "parse_args", return_value=args), \
                    redirect_stdout(io.StringIO()):
                self.assertEqual(INSPECTOR.main(), 1)
            result = json.loads(args.report.read_text(encoding="utf-8"))
            self.assertEqual(result["status"], "FAIL")
            self.assertIn("error", result)


if __name__ == "__main__":
    unittest.main()

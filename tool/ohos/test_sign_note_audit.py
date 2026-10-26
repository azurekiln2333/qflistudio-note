"""Real-script signing preflight regressions; no SDK, crypto or device calls."""

from __future__ import annotations

from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "build"
SIGNER = ROOT / "tool/ohos/sign_note_audit.ps1"
PWSH = shutil.which("pwsh.exe") or shutil.which("pwsh")

HARNESS = r"""param(
    [string]$Signer, [string]$OutputDirectory, [string]$DeviceFile,
    [string]$Sdk, [string]$Jdk, [string]$LockPath, [switch]$HoldLock
)
$ErrorActionPreference = 'Stop'
$script:inspectorCalled = $false
function python {
    $script:inspectorCalled = $true
    throw 'Unexpected inspector launch in a signing preflight fixture.'
}
$failed = $false
$message = ''
$holder = $null
if ($HoldLock) {
    $holder = [IO.File]::Open($LockPath, [IO.FileMode]::OpenOrCreate,
        [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
}
try {
    & $Signer -BuildDirectory $OutputDirectory -DeviceUdidFile $DeviceFile -Sdk $Sdk -Jdk $Jdk
} catch {
    $failed = $true
    $message = $_.Exception.Message
}
# Check disposal while this same PowerShell process is still alive.
$lockReleased = $false
try {
    $probe = [IO.File]::Open($LockPath, [IO.FileMode]::OpenOrCreate,
        [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $lockReleased = $true } finally { $probe.Dispose() }
} catch {}
if ($null -ne $holder) { $holder.Dispose() }
[PSCustomObject]@{
    failed = $failed; message = $message; lockReleased = $lockReleased
    inspectorCalled = $script:inspectorCalled
} | ConvertTo-Json -Compress
"""


@unittest.skipUnless(os.name == "nt" and PWSH, "Actual signer fixtures require Windows PowerShell 7")
class SigningPreflightTests(unittest.TestCase):
    def setUp(self):
        BUILD.mkdir(exist_ok=True)
        self.fixture = Path(tempfile.mkdtemp(prefix="note-sign-preflight-", dir=BUILD)).resolve()
        self.assertTrue(self.fixture.is_relative_to(BUILD.resolve()))
        self.output = self.fixture / "artifact"
        self.output.mkdir()
        self.unsigned = b"synthetic unsigned provenance, never a real HAP"
        (self.output / "note-audit-unsigned.hap").write_bytes(self.unsigned)
        (self.output / "note-audit-signed.hap").write_bytes(b"old diagnostic signed bytes")
        self.identity = {"buildRevision": "synthetic-note", "coreRevision": "synthetic-core"}
        self.record = {
            "bundleName": "com.azurekiln.qfli.note.audit",
            "target": "tool/note_device_audit_main.dart",
            "identity": self.identity,
            "metadataRestored": True,
            "productionSigningProfileUnchanged": True,
            "unsignedSha256": hashlib.sha256(self.unsigned).hexdigest(),
            "artifact": {"path": "synthetic-unsigned", "sha256": hashlib.sha256(self.unsigned).hexdigest()},
            "signed": True,
            "signatureVerified": True,
            "deviceTrustVerified": True,
            "deviceExecuted": True,
            "installationAccepted": True,
            "accepted": True,
            "signedSha256": "old-signed-hash",
            "signedArtifact": {"path": "old-signed-path", "sha256": "old-signed-hash"},
            "signingIdentity": "old-signing-identity",
            "signingDeviceCount": 1,
            "deviceUdidSha256": "old-device-hash",
        }
        self.device = self.fixture / "synthetic-udid.txt"
        self.device.write_text("a" * 64, encoding="utf-8")
        self.harness = self.fixture / "invoke-signing-preflight.ps1"
        self.harness.write_text(HARNESS, encoding="utf-8")

    def tearDown(self):
        # Only delete the exact generated fixture, after resolving its boundary.
        fixture = self.fixture.resolve()
        if fixture.parent != BUILD.resolve() or not fixture.name.startswith("note-sign-preflight-"):
            raise AssertionError("Fixture cleanup escaped its generated build directory")
        shutil.rmtree(fixture)

    def invoke(self, *, device=None, hold_lock=False):
        command = [
            str(PWSH), "-NoProfile", "-NonInteractive", "-File", str(self.harness),
            "-Signer", str(SIGNER), "-OutputDirectory", str(self.output),
            "-DeviceFile", str(device or self.device),
            "-Sdk", str(self.fixture / "absent-sdk"), "-Jdk", str(self.fixture / "absent-jdk"),
            "-LockPath", str(BUILD / ".note-audit.lock"),
        ]
        if hold_lock:
            command.append("-HoldLock")
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True,
                                encoding="utf-8", errors="replace", timeout=15)
        self.assertEqual(0, result.returncode, result.stderr)
        return json.loads(result.stdout.strip().splitlines()[-1])

    def seed_previous_success(self, record=None):
        record_path = self.output / "build.json"
        inspection_path = self.output / "inspection.json"
        record_path.write_text(json.dumps(self.record if record is None else record), encoding="utf-8")
        inspection_path.write_text(json.dumps({
            "status": "PASS", "deviceExecuted": True, "installationAccepted": True,
            "signature": {"verified": True, "profileVerified": True, "deviceUdidSha256": "old-device-hash"},
        }), encoding="utf-8")
        return record_path, inspection_path

    def assert_preflight_stopped(self, observed, expected_error):
        self.assertTrue(observed["failed"])
        self.assertIn(expected_error, observed["message"])
        self.assertFalse(observed["inspectorCalled"], "Fixture must fail before SDK/static inspection")
        self.assertTrue(observed["lockReleased"], "Signer must release its lock before the caller exits")

    def assert_build_revoked(self, original):
        current = json.loads((self.output / "build.json").read_text(encoding="utf-8-sig"))
        for flag in ("signed", "signatureVerified", "deviceTrustVerified", "deviceExecuted", "installationAccepted", "accepted"):
            self.assertIs(current.get(flag), False, f"Stale {flag} survived a failed new attempt")
        for field in ("signedSha256", "signedArtifact", "signingIdentity", "signingDeviceCount", "deviceUdidSha256"):
            self.assertNotIn(field, current, f"Stale signing scope survived: {field}")
        for field in ("identity", "unsignedSha256", "artifact", "bundleName", "target",
                      "metadataRestored", "productionSigningProfileUnchanged"):
            self.assertEqual(original[field], current[field], f"Unsigned provenance changed: {field}")
        self.assertEqual(self.unsigned, (self.output / "note-audit-unsigned.hap").read_bytes())

    def assert_inspection_revoked(self):
        inspection = json.loads((self.output / "inspection.json").read_text(encoding="utf-8-sig"))
        self.assertEqual("FAIL", inspection["status"])
        self.assertIs(inspection["deviceExecuted"], False)
        self.assertIs(inspection["installationAccepted"], False)
        self.assertNotIn("deviceUdidSha256", inspection.get("signature", {}))
        self.assertIsNot(inspection.get("signature", {}).get("verified"), True)

    def assert_failed_attempt(self, expected_error, *, device=None, mutate=None):
        original = deepcopy(self.record)
        if mutate:
            mutate(original)
        self.seed_previous_success(original)
        observed = self.invoke(device=device)
        self.assert_preflight_stopped(observed, expected_error)
        self.assert_build_revoked(original)
        self.assert_inspection_revoked()

    def test_missing_device_file_revokes_prior_success(self):
        self.assert_failed_attempt("does not exist", device=self.fixture / "missing-udid.txt")

    def test_malformed_device_file_revokes_prior_success(self):
        self.device.write_text("not-a-udid", encoding="utf-8")
        self.assert_failed_attempt("single hexadecimal UDID")

    def test_device_file_outside_build_revokes_prior_success(self):
        self.assert_failed_attempt("inside ignored Note build output", device=Path(__file__).resolve())

    def test_wrong_bundle_revokes_prior_success(self):
        self.assert_failed_attempt("Only the isolated Note audit entrypoint", mutate=lambda record: record.update(bundleName="synthetic.other"))

    def test_wrong_target_revokes_prior_success(self):
        self.assert_failed_attempt("Only the isolated Note audit entrypoint", mutate=lambda record: record.update(target="lib/main.dart"))

    def test_unrestored_metadata_revokes_prior_success(self):
        self.assert_failed_attempt("production metadata restoration", mutate=lambda record: record.update(metadataRestored=False))

    def test_unsigned_hash_mismatch_revokes_prior_success(self):
        self.assert_failed_attempt("Unsigned audit HAP changed", mutate=lambda record: record.update(unsignedSha256="0" * 64))

    def test_singleton_array_is_rejected_before_attempt_inputs(self):
        record_path, _ = self.seed_previous_success([self.record])
        original = record_path.read_bytes()
        observed = self.invoke(device=self.fixture / "missing-udid.txt")
        self.assert_preflight_stopped(observed, "Expected an audit build record object")
        self.assertEqual(original, record_path.read_bytes(), "Malformed record must not be silently converted to an object")
        self.assert_inspection_revoked()

    def test_scalar_and_null_roots_are_rejected_before_attempt_inputs(self):
        shape_error = "Unable to revoke prior signing state: build.json: Expected an audit build record object."
        for label, value in (("boolean", True), ("integer", 1), ("string", "text"), ("null", None)):
            with self.subTest(root=label):
                record_path, _ = self.seed_previous_success()
                record_path.write_text(json.dumps(value), encoding="utf-8")
                original = record_path.read_bytes()
                observed = self.invoke(device=self.fixture / "missing-udid.txt")
                self.assert_preflight_stopped(observed, shape_error)
                self.assertEqual(shape_error, observed["message"])
                self.assertEqual(original, record_path.read_bytes(), "Invalid root must retain its original JSON bytes")
                self.assert_inspection_revoked()

    def test_readonly_inspection_still_revokes_writable_build(self):
        _, inspection_path = self.seed_previous_success()
        original = inspection_path.read_bytes()
        inspection_path.chmod(stat.S_IREAD)
        try:
            observed = self.invoke(device=self.fixture / "missing-udid.txt")
            self.assert_preflight_stopped(observed, "Unable to revoke prior signing state: inspection.json:")
            self.assertNotIn("does not exist", observed["message"])
            self.assert_build_revoked(self.record)
            self.assertEqual(original, inspection_path.read_bytes(), "Read-only failure must remain explicit")
        finally:
            inspection_path.chmod(stat.S_IWRITE)

    def test_readonly_build_still_revokes_writable_inspection(self):
        record_path, _ = self.seed_previous_success()
        original = record_path.read_bytes()
        record_path.chmod(stat.S_IREAD)
        try:
            observed = self.invoke(device=self.fixture / "missing-udid.txt")
            self.assert_preflight_stopped(observed, "Unable to revoke prior signing state: build.json:")
            self.assertNotIn("does not exist", observed["message"])
            self.assert_inspection_revoked()
            self.assertEqual(original, record_path.read_bytes(), "Read-only failure must remain explicit")
        finally:
            record_path.chmod(stat.S_IWRITE)

    def test_both_readonly_metadata_errors_are_retained(self):
        paths = self.seed_previous_success()
        originals = {path: path.read_bytes() for path in paths}
        try:
            for path in paths:
                path.chmod(stat.S_IREAD)
            observed = self.invoke(device=self.fixture / "missing-udid.txt")
            self.assert_preflight_stopped(observed, "Unable to revoke prior signing state: inspection.json:")
            self.assertIn("build.json:", observed["message"])
            self.assertNotIn("does not exist", observed["message"])
            for path, original in originals.items():
                self.assertEqual(original, path.read_bytes())
        finally:
            for path in paths:
                path.chmod(stat.S_IWRITE)

    def test_busy_output_lock_preserves_other_owner_records(self):
        record_path = self.output / "build.json"
        inspection_path = self.output / "inspection.json"
        record_path.write_text(json.dumps(self.record), encoding="utf-8")
        inspection_path.write_text('{"status":"PASS","owner":"other-fixture"}', encoding="utf-8")
        before = {path: path.read_bytes() for path in (record_path, inspection_path)}
        observed = self.invoke(hold_lock=True)
        self.assertTrue(observed["failed"])
        self.assertIn("being used by another process", observed["message"])
        self.assertFalse(observed["inspectorCalled"])
        self.assertFalse(observed["lockReleased"], "Fixture owner must still hold its original lock")
        for path, original in before.items():
            self.assertEqual(original, path.read_bytes(), "Rejected ownership must not invalidate another owner's output")


if __name__ == "__main__":
    unittest.main()

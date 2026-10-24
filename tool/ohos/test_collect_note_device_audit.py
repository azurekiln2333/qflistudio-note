"""Collector regressions use synthetic reports, never device acceptance evidence."""

import base64
from copy import deepcopy
import json
import subprocess
import sys
from pathlib import Path
import tempfile
import unittest

import collect_note_device_audit as audit


RUN_ID = "synthetic-test-only"
IDENTITY = {
    "operatingSystem": "ohos", "targetPlatform": "ohos",
    "buildRevision": "test-source", "coreRevision": "test-core",
    "flutterVersion": "test-flutter", "engineRevision": "test-engine",
    "manifestSha256": "test-manifest", "contentLoader": "NoteContentRepository(rootBundle)",
}


def log_record(record, value, run_id=RUN_ID):
    encoded = base64.b64encode(json.dumps(value, ensure_ascii=False).encode()).decode()
    parts = [encoded[i:i + 1536] for i in range(0, len(encoded), 1536)]
    return [audit.PREFIX + json.dumps({"event": "chunk", "runId": run_id, "record": record, "index": i, "total": len(parts), "encoding": "base64-utf8", "data": part}) for i, part in enumerate(parts)]


def synthetic_item(source):
    counts = {name: 1 for name in audit.COMMON_CHECKS}
    for field, name in (("expectedHtml", "expected-html"), ("forbiddenHtml", "forbidden-html"), ("expectedText", "visible-text")):
        counts[name] = len(source.get(field, []))
    if "exactHtml" in source:
        counts["exact-html"] = 1
    if source["kind"] == "lesson":
        counts["lesson-visible-oracle"] = 1
        counts["visible-text"] = max(1, counts["visible-text"])
    if audit.re.search(r"(?m)^ {0,3}(`{3,}|~{3,})", source["source"]):
        counts.update({key: 1 for key in ("full-code-fence", "source-fence-fidelity", "code-block-count", "full-code-painted", "code-font")})
    checks = [{"name": name, "passed": True, "detail": "synthetic test fixture"} for name, count in counts.items() for _ in range(count) if name not in ("expected-html", "forbidden-html", "visible-text", "exact-html")]
    def check(name, detail):
        checks.append({"name": name, "passed": True, "detail": detail})
    for field, name in (("expectedHtml", "expected-html"), ("forbiddenHtml", "forbidden-html"), ("expectedText", "visible-text")):
        for detail in source.get(field, []):
            check(name, detail)
    if "exactHtml" in source:
        check("exact-html", source["exactHtml"])
    for field, name in (("expectedHeadingLevels", "heading-levels"), ("expectedTaskCount", "authored-task-count")):
        if field in source:
            check(name, "synthetic")
    styles = []
    for text, style in source.get("expectedStyles", {}).items():
        check("authored-widget-style", f"{text}: {style}")
        styles.append({"text": text, style: True})
    for token in source.get("expectedHighlightTokens", []):
        check("authored-syntax-token", f"{token} must have a syntax color beyond the plain-code base style")
        styles.append({"text": token, "code": True, "color": 0xff123456})
    if source.get("minimumCodeColors"):
        check("syntax-highlight-colors", "synthetic")
        styles.append({"text": "other", "code": True, "color": 0xff654321})
    for fragment in source.get("expectedHtml", []):
        for anchor in audit.re.findall(r'<h[1-6] id="([^"]*)"', fragment):
            check("heading-anchor", anchor)
    has_code = bool(audit.re.search(r"(?m)^ {0,3}(`{3,}|~{3,})", source["source"])) or any("<pre>" in fragment for fragment in source.get("expectedHtml", []))
    if has_code:
        for name in ("full-code-fence", "code-block-count", "full-code-painted", "code-font"):
            if not any(c["name"] == name for c in checks):
                check(name, "synthetic")
    payloads = source.get("literalFencePayloads", audit.literal_fences(source["source"]))
    checks[:] = [c for c in checks if c["name"] not in ("source-fence-fidelity", "full-code-fence")]
    for payload in payloads:
        check("source-fence-fidelity", payload)
        check("full-code-fence", payload)
    if has_code and not payloads:
        check("full-code-fence", "synthetic indented code")
    if "fenceLanguage" in source:
        resolved = source.get("expectedFenceLanguage")
        check("fence-language-resolution", f"{source['fenceLanguage']} → {resolved if resolved is not None else 'null'}")
    png = source["source"].count("data:image/png;")
    glyphs = max(int(has_code), source.get("minimumCodeGlyphs", sum(len(audit.re.sub(r"\s", "", code)) for code in payloads)))
    paragraphs = max(int(has_code), len(payloads))
    metrics = {"frames": 2, "visitedScrollOffsets": [0], "networkImages": 0, "memoryImages": png, "codecFramesDecoded": png, "rawImagesWithDecodedFrames": png, "codeGlyphsExpected": glyphs, "codeGlyphsPainted": glyphs, "codeParagraphs": paragraphs, "monospacedCodeParagraphs": paragraphs, "visibleExpectedText": source.get("expectedText", []), "styleEvidence": styles, "headingLevels": source.get("expectedHeadingLevels", []), "taskStates": source.get("expectedTaskStates", [False] * source.get("expectedTaskCount", 0)), "tables": source.get("expectedTables", [])}
    result = {**{key: source[key] for key in ("id", "kind", "origin", "source")}, "status": "passed", "failures": [], "checks": checks, "metrics": metrics}
    if "highlightProbeSource" in source:
        probe = synthetic_item({"id": "doc-readme:syntax-probe", "kind": "syntax-probe", "origin": "authored-audit-bash-probe", "source": source["highlightProbeSource"], "expectedText": ['echo "offline"'], "expectedHtml": ['<pre><code class="language-bash">echo &quot;offline&quot;'], "expectedHighlightTokens": ["echo"]})
        metrics["syntaxProbe"] = {**probe, "passed": True}
        result["highlightProbeSource"] = source["highlightProbeSource"]
        check("supplementary-syntax-probe", "synthetic")
    return result


def synthetic_report(manifest):
    items = [synthetic_item(source) for source in manifest["cases"]]
    return {"schemaVersion": 1, "runId": RUN_ID, "complete": True, "accepted": True, "baselinePassed": True, "expectedCount": 244, "baselineCount": 2, "exampleCount": 220, "lessonCount": 22, "passedCount": 244, "failedCount": 0, "inventoryIssues": [], "journalIssues": [], "identity": deepcopy(IDENTITY), "expectedIds": [i["id"] for i in items], "executionOrder": [i["id"] for i in items], "items": items}


def assembled_report(report):
    return {"start": {"event": "start", "runId": RUN_ID, "expectedCount": 244, "identity": deepcopy(report["identity"])}, "records": {"report": report, **{f"item:{i['id']}": deepcopy(i) for i in report["items"]}}}


class BuildEnvironmentTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="note-build-environment-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / "qfli_note"
        self.sdk = Path(temporary.name) / "Flutter SDK with spaces"
        (self.sdk / "packages/flutter").mkdir(parents=True)
        (self.root.parent / "qfli_studio_core/vendor/re_editor").mkdir(parents=True)
        self.config = self.root / ".dart_tool/package_config.json"
        self.properties = self.root / "ohos/local.properties"
        self.properties.parent.mkdir(parents=True)
        self.document = {"configVersion": 2, "flutterRoot": self.sdk.as_uri(), "packages": [
            {"name": name, "rootUri": uri, "packageUri": "lib/"}
            for name, uri in (("qfli_note", "../"), ("qfli_studio_core", "../../qfli_studio_core"),
                              ("re_editor", "../../qfli_studio_core/vendor/re_editor"),
                              ("flutter", (self.sdk / "packages/flutter").as_uri()))]}
        audit.write_json(self.config, self.document)
        escaped_sdk = str(self.sdk).replace("\\", "\\\\").replace(":", "\\:")
        self.properties.write_text(f"# no property values are logged\nflutter.sdk = {escaped_sdk}\n", encoding="utf-8")

    def test_relative_and_percent_encoded_file_uris_bind_exact_roots_and_bytes(self):
        environment = audit.build_environment(self.root, self.sdk)
        self.assertEqual(environment["flutterSdk"], self.sdk.resolve().as_posix())
        self.assertEqual(environment["packageRoots"]["qfli_studio_core"], (self.root.parent / "qfli_studio_core").resolve().as_posix())
        for name, sha in environment["inputHashes"].items():
            self.assertEqual(sha, audit.digest((self.root / name).read_bytes()))
        self.assertTrue(set(audit.BUILD_CONFIG_INPUTS).issubset(audit.source_snapshot(self.root)))
        self.properties.write_text(self.properties.read_text() + "# identical paths, different bytes\n")
        changed = audit.build_environment(self.root, self.sdk)
        self.assertEqual(changed["packageRoots"], environment["packageRoots"])
        self.assertNotEqual(changed["inputHashes"], environment["inputHashes"])

    def test_redirected_missing_duplicate_and_library_roots_fail_closed(self):
        other = self.root / "other-source"
        other.mkdir()
        mutations = (
            lambda d: next(p for p in d["packages"] if p["name"] == "qfli_studio_core").update(rootUri=other.as_uri()),
            lambda d: next(p for p in d["packages"] if p["name"] == "re_editor").update(rootUri=other.as_uri()),
            lambda d: next(p for p in d["packages"] if p["name"] == "flutter").update(rootUri=other.as_uri()),
            lambda d: d.update(packages=[p for p in d["packages"] if p["name"] != "qfli_studio_core"]),
            lambda d: d["packages"].append(deepcopy(d["packages"][0])),
            lambda d: d["packages"][0].update(packageUri="../other/"),
            lambda d: d["packages"][0].update(rootUri="https://invalid.example/source"),
            lambda d: d.update(flutterRoot=other.as_uri()),
        )
        for mutation in mutations:
            document = deepcopy(self.document)
            mutation(document)
            audit.write_json(self.config, document)
            with self.assertRaises(ValueError):
                audit.build_environment(self.root, self.sdk)

    def test_hvigor_sdk_must_match_requested_sdk_and_package_configuration(self):
        other = self.root / "other-sdk"
        other.mkdir()
        with self.assertRaisesRegex(ValueError, "differs from requested Flutter SDK"):
            audit.build_environment(self.root, other)
        self.properties.write_text(f"flutter.sdk={other.as_posix()}\n")
        with self.assertRaisesRegex(ValueError, "flutterRoot differs"):
            audit.build_environment(self.root)

    def test_properties_reader_preserves_escaped_windows_paths_and_continuations(self):
        values = audit._local_properties("flutter.sdk = D\\:\\\\Program Files\\\\flutter\\u005fohos\nname=one\\\n  two\n")
        self.assertEqual(values["flutter.sdk"], "D:\\Program Files\\flutter_ohos")
        self.assertEqual(values["name"], "onetwo")
        for text in ("flutter.sdk=one\nflutter.sdk=two", "flutter.sdk=\\uBAD", "flutter.sdk=one\\"):
            with self.assertRaises(ValueError):
                audit._local_properties(text)


class CollectorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = audit.create_manifest(audit.ROOT)

    def test_independent_inventory_has_exact_sources_and_pins(self):
        self.assertEqual(len(self.manifest["cases"]), 244)
        self.assertEqual(self.manifest["counts"], {"baseline": 2, "example": 220, "lesson": 22})
        self.assertEqual(self.manifest["cases"][1]["source"], "# 未命名笔记\n\n")
        cases = {case["id"]: case for case in self.manifest["cases"]}
        self.assertEqual(cases["toc-no-headings"]["exactHtml"], "")
        self.assertEqual(cases["fence-python"]["expectedFenceLanguage"], "python")
        self.assertIn('void main() {', cases["fence-dart"]["literalFencePayloads"][0])
        for case in self.manifest["cases"]:
            self.assertEqual(case["sourceSha256"], audit.digest(case["source"].encode()))

    def test_manifest_rejects_removed_or_duplicate_authored_id(self):
        text = (audit.ROOT / "lib/content/note_content_manifest.dart").read_text(encoding="utf-8")
        with self.assertRaises(ValueError):
            audit.authored_groups(text.replace("'heading-h2'", "'heading-h1'"), "noteAuthoredExampleIdsByFile")

    def test_full_synthetic_report_passes_validator_only(self):
        self.assertEqual(audit.validate_report(assembled_report(synthetic_report(self.manifest)), self.manifest, IDENTITY, RUN_ID), [])

    def test_roundtrip_multichunk_unicode_and_identical_retransmission(self):
        value = {"source": "中文\n" * 2000}
        lines = [audit.PREFIX + json.dumps({"event": "start", "runId": RUN_ID})] + log_record("report", value)
        lines.append(lines[1])
        assembled, errors = audit.assemble_log("\n".join(lines), RUN_ID)
        self.assertEqual(errors, [])
        self.assertEqual(assembled["records"]["report"], value)

    def test_missing_conflicting_and_malformed_chunks_fail(self):
        lines = log_record("report", {"source": "x" * 10000})
        for altered in (lines[:-1], lines + [lines[0].replace('"data": "', '"data": "AAAA', 1)], [lines[0].replace('"total": ', '"total": true, "ignored": ', 1)], [audit.PREFIX + "not-json"]):
            with self.subTest(altered=altered[0][:100]):
                self.assertTrue(audit.assemble_log("\n".join(altered), RUN_ID)[1])

    def test_foreign_and_stale_runs_are_rejected(self):
        lines = log_record("report", {}, "old-run")
        self.assertTrue(audit.assemble_log("\n".join(lines), RUN_ID)[1])

    def test_missing_report_preserves_partial_item_record(self):
        lines = log_record("item:first", {"id": "first", "status": "failed"})
        assembled, _ = audit.assemble_log("\n".join(lines), RUN_ID)
        self.assertIn("item:first", assembled["records"])
        self.assertTrue(audit.validate_report(assembled, self.manifest, IDENTITY, RUN_ID))

    def test_runtime_denominator_order_and_identity_cannot_be_relabeled_pass(self):
        mutations = (
            lambda r: r["identity"].update(operatingSystem="windows"),
            lambda r: r["identity"].update(manifestSha256="different"),
            lambda r: r.update(items=r["items"][:-1], expectedCount=243, passedCount=243),
            lambda r: r["executionOrder"].reverse(),
            lambda r: r["expectedIds"].__setitem__(2, r["expectedIds"][1]),
            lambda r: r.update(complete=False),
            lambda r: r.update(journalIssues=["timeout"]),
        )
        for mutation in mutations:
            report = synthetic_report(self.manifest)
            mutation(report)
            self.assertTrue(audit.validate_report(assembled_report(report), self.manifest, IDENTITY, RUN_ID))

    def test_source_tampering_failed_or_omitted_checks_cannot_pass(self):
        mutations = (
            lambda i: i.update(source=i["source"] + "tampered"),
            lambda i: i.update(failures=["actual failure"]),
            lambda i: i.pop("failures"),
            lambda i: i.update(checks=[]),
            lambda i: i["checks"][0].update(passed=False),
            lambda i: i.update(checks=[c for c in i["checks"] if c["name"] != "offline-export"]),
            lambda i: i["metrics"].update(frames=0),
            lambda i: i["metrics"].update(networkImages=1),
        )
        for mutation in mutations:
            report = synthetic_report(self.manifest)
            mutation(report["items"][0])
            self.assertTrue(audit.validate_report(assembled_report(report), self.manifest, IDENTITY, RUN_ID))

    def test_item_log_must_match_final_report(self):
        assembled = assembled_report(synthetic_report(self.manifest))
        assembled["records"]["item:" + audit.BASELINE_IDS[0]]["status"] = "failed"
        self.assertTrue(audit.validate_report(assembled, self.manifest, IDENTITY, RUN_ID))

    def test_placeholder_build_identity_is_rejected_like_actual_runner(self):
        for key in audit.IDENTITY_KEYS:
            for placeholder in (" ", " unknown ", "UNSET", "Placeholder", "null", "none", "unspecified"):
                with self.subTest(key=key, placeholder=placeholder):
                    report = synthetic_report(self.manifest)
                    report["identity"][key] = placeholder
                    errors = audit.validate_report(assembled_report(report), self.manifest, report["identity"], RUN_ID)
                    self.assertIn(f"Runtime/build identity mismatch: {key}", errors)

    def test_bool_integer_coercion_cannot_fake_widget_structure(self):
        source = self.manifest["cases"][0]
        mutations = (
            ("taskStates", lambda i: i["metrics"].update(taskStates=[1, 0])),
            ("headingLevels", lambda i: i["metrics"]["headingLevels"].__setitem__(0, True)),
            ("tables", lambda i: i["metrics"]["tables"].__setitem__(0, [2.0, 2])),
        )
        for name, mutation in mutations:
            with self.subTest(metric=name):
                item = synthetic_item(deepcopy(source))
                mutation(item)
                self.assertTrue(any(f"malformed renderer {name}" in error for error in audit.case_evidence_errors(item, source)))

    def test_code_block_denominator_cannot_hide_a_whole_literal_block(self):
        source = {"id": "two-fence-fixture", "kind": "example", "origin": "synthetic", "source": "```dart\nfirst\n```\n\n```dart\nsecond\n```", "expectedHtml": ["<pre>"]}
        item = synthetic_item(source)
        self.assertEqual(audit.case_evidence_errors(item, source), [])
        item["metrics"].update(codeParagraphs=1, monospacedCodeParagraphs=1)
        self.assertIn("code block denominator is smaller than literal source", audit.case_evidence_errors(item, source))

    def test_inspection_profile_and_abi_must_bind_recorded_device_scope(self):
        build = {"identity": deepcopy(IDENTITY), "buildEnvironment": deepcopy(self.manifest["buildEnvironment"]), "architecture": "ohos-x64", "bundleName": "com.azurekiln.qfli.note.audit", "deviceUdidSha256": "a" * 64}
        inspection = {"status": "PASS", "identity": deepcopy(IDENTITY), "buildEnvironment": deepcopy(build["buildEnvironment"]), "artifact": {"sha256": "b" * 64}, "signature": {"verified": True, "profileVerified": True, "deviceCount": 1, "deviceUdidSha256": "a" * 64, "bundleName": build["bundleName"], "type": "debug", "apl": "normal"}, "requestedArchitecture": "ohos-x64", "flutterEngineAbis": ["x86_64"]}
        self.assertEqual(audit.inspection_binding_errors(inspection, build, "b" * 64), [])
        mutations = (
            lambda r: r["signature"].update(deviceUdidSha256="c" * 64),
            lambda r: r["signature"].update(bundleName="other.bundle"),
            lambda r: r["signature"].update(deviceCount=True),
            lambda r: r["signature"].update(apl="system_core"),
            lambda r: r["signature"].update(type="release"),
            lambda r: r.update(requestedArchitecture="ohos-arm64"),
            lambda r: r.update(flutterEngineAbis=["arm64-v8a"]),
            lambda r: r.pop("buildEnvironment"),
        )
        for mutation in mutations:
            altered = deepcopy(inspection)
            mutation(altered)
            self.assertTrue(audit.inspection_binding_errors(altered, build, "b" * 64))
        # A mutable build/device record cannot relabel the independently SDK-
        # verified single-device profile scope for the same signed HAP.
        changed_build = {**build, "deviceUdidSha256": "c" * 64}
        self.assertIn("SDK-verified profile differs from recorded signing scope", audit.inspection_binding_errors(inspection, changed_build, "b" * 64))

    def test_zero_paint_and_wrong_oracles_fail_despite_all_pass_flags(self):
        cases = {source["id"]: source for source in self.manifest["cases"]}
        mutations = (
            ("image-data-png", lambda i: i["metrics"].update(memoryImages=0, codecFramesDecoded=0, rawImagesWithDecodedFrames=0)),
            ("fence-c", lambda i: i["metrics"].update(codeGlyphsExpected=0, codeGlyphsPainted=0, codeParagraphs=0, monospacedCodeParagraphs=0)),
            (audit.BASELINE_IDS[0], lambda i: i["metrics"].update(styleEvidence=[])),
            (audit.BASELINE_IDS[0], lambda i: i["metrics"].update(visitedScrollOffsets=["not-a-number"])),
            (audit.BASELINE_IDS[0], lambda i: i["metrics"].update(networkImages=False)),
            ("inline-bold", lambda i: next(c for c in i["checks"] if c["name"] == "expected-html").update(detail="wrong authored oracle")),
            ("fence-c", lambda i: i.update(checks=[c for c in i["checks"] if c["name"] != "authored-syntax-token"])),
            ("doc-readme", lambda i: i["metrics"]["syntaxProbe"]["metrics"].update(codeGlyphsPainted=0)),
            ("fence-c", lambda i: i.update(checks=[c for c in i["checks"] if c["name"] != "fence-language-resolution"])),
            ("fence-longer-fence", lambda i: [c.update(detail="wrong full source") for c in i["checks"] if c["name"] in ("full-code-fence", "source-fence-fidelity")]),
            ("fence-c", lambda i: i["metrics"].update(codeGlyphsExpected=1, codeGlyphsPainted=1)),
        )
        for name, mutation in mutations:
            with self.subTest(name=name):
                item = synthetic_item(cases[name])
                mutation(item)
                self.assertTrue(audit.case_evidence_errors(item, cases[name]))

    def test_fatal_cli_attempt_replaces_stale_accepted_result(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            log = output / "input.log"
            log.write_text("\n".join(log_record("report", {"runId": "new-run"}, "new-run")), encoding="utf-8")
            for bad_manifest in ("missing.json", "manifest.json"):
                audit.write_json(output / "collection.json", {"accepted": True, "runId": "old-run"})
                audit.write_json(output / "manifest.json", {})
                (output / "bad-build.json").write_text("malformed-json", encoding="utf-8")
                result = subprocess.run([sys.executable, str(Path(audit.__file__)), "collect", "--run-id", "new-run", "--log", str(log), "--manifest", str(output / bad_manifest), "--build-record", str(output / "bad-build.json"), "--hap", str(output / "missing.hap"), "--device-record", str(output / "device.json"), "--inspection", str(output / "inspection.json"), "--output", str(output)], capture_output=True, text=True)
                self.assertEqual(result.returncode, 1)
                current = audit.read_json(output / "collection.json")
                self.assertIs(current["accepted"], False)
                self.assertEqual(current["runId"], "new-run")
                self.assertTrue(current["errors"])
                self.assertTrue((output / "reconstructed.json").exists())

    def test_artifact_and_snapshot_hashes_are_required(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest_path, hap = Path(directory) / "manifest.json", Path(directory) / "audit.hap"
            audit.write_json(manifest_path, self.manifest)
            hap.write_bytes(b"synthetic package fixture, not a signed device app")
            build = {"identity": {**IDENTITY, "manifestSha256": audit.digest(manifest_path.read_bytes()), "coreRevision": self.manifest["dependencies"]["qfli_studio_core"]["revision"]}, "buildEnvironment": deepcopy(self.manifest["buildEnvironment"]), "target": "tool/note_device_audit_main.dart", "bundleName": "com.azurekiln.qfli.note.audit", "signedArtifact": {"sha256": audit.digest(hap.read_bytes())}, **{key: True for key in ("signed", "signatureVerified", "metadataRestored", "productionSigningProfileUnchanged", "internetPermissionRemoved")}}
            self.assertEqual(audit.verify_binding(manifest_path, self.manifest, build, hap, audit.ROOT), [])
            hap.write_bytes(b"changed")
            self.assertTrue(audit.verify_binding(manifest_path, self.manifest, build, hap, audit.ROOT))
            altered = deepcopy(self.manifest)
            altered["sourceFiles"]["lib/workspace/cheat_sheet.dart"] = "stale"
            self.assertTrue(audit.verify_binding(manifest_path, altered, build, hap, audit.ROOT))


if __name__ == "__main__":
    unittest.main()

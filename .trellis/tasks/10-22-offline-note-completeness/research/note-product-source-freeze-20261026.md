# Note product source checkpoint (2026-10-26)

Read-only source checkpoint. This file **does not freeze, approve or declare READY** any other
owner's work. It records exact bytes so the root can reconcile a manifest later. No source change,
no SDK/Dart/Flutter/controls/native/device/signing-profile command, no commit. Tests are **UNRUN**.
English is used; `scripts/ste-lint-zh.py` does not apply.

## 1. Product lib/test files currently changed (13)

All 13 are exactly the set the current-host runner formats. Status column: `M` = tracked and
modified against HEAD, `??` = new untracked file.

| # | Path | Status | Bytes | SHA256 |
| --- | --- | --- | --- | --- |
| 1 | `lib/document/note_document.dart` | M | 14226 | `9e402c7f1a5c7709b937410876774cd619793ffd3936845dbec9c192bff6cd25` |
| 2 | `lib/document/external_open.dart` | M | 3365 | `dc30ee7df1f9fcbf0b74fb0d97498b7d926b36ce4d5c788b7b2bfc5c3807a9bf` |
| 3 | `lib/markdown/md_diagnostics.dart` | M | 32267 | `d26bad114f1ce72999342736f44ca84f40e53d9c919a594d60fd2a59ae4adc1b` |
| 4 | `lib/markdown/md_highlight_controller.dart` | M | 22687 | `a295d9fcc2cf28a1b6a5cd92c8b64494fb20be64737d70142f54965f415fb2da` |
| 5 | `lib/workspace/note_hub_page.dart` | M | 10536 | `d4e34a08018339bcd8ee123507b02245def8e0887efa3945a64818521893c78b` |
| 6 | `lib/workspace/cheat_sheet.dart` | M | 2377 | `7fcbefafea785ad85fcdf43263b8ac7b6f25b80efceb791fbb7e908981e4ff1a` |
| 7 | `test/external_open_test.dart` | M | 6651 | `daf729a9b6369641cdeecf2d48dbb297b670e49b2c013d30fea1e4ee87c055a5` |
| 8 | `test/markdown_diagnostics_test.dart` | M | 38801 | `59679ff01d27c510c68f901649029afacd5e0dbc663f0622eba7906703fee730` |
| 9 | `test/markdown_highlighting_test.dart` | M | 6686 | `cbb6371fd95f2fe8c8e0f5ab346bcc59fd162980ed2eb4e7324e0b744252880f` |
| 10 | `test/markdown_offline_test.dart` | M | 33193 | `95558d00c5213c7806e62b814bcddf8c1a1a7a6bda280bb70be8c5b4bfad90f8` |
| 11 | `test/note_document_offline_test.dart` | ?? | 13524 | `d840668b044330e46b69833a77dfce7822a37a848e8cb3d44dbd31d7717786ac` |
| 12 | `test/note_recent_offline_test.dart` | ?? | 7267 | `c205c892a1f5a5f266f75a96cdb3884795f3918e47932709b126bd7d2400aace` |
| 13 | `test/markdown_indented_highlighting_test.dart` | ?? | 13557 | `b1b200f3cdf34c9632b59ea7d9dee15c94b99c90ce78f95adb3dbd4d5730991b` |

Aggregate digest for reconciliation, computed over the 13 lines `"<sha256>  <path>"` sorted by
path with `\n` line endings and a trailing newline:

```
files=13
aggregate_sha256=4fb0fa5faf487d6c291930ac8ee310d4f4ef0c210d6ffeab5d150c00c065ff1a
```

Root updated the four comment-only rows after Pi2 split long and compound
sentences. Root independently reversed only the recorded comment replacements
in memory and reproduced every earlier reviewed whole-file hash. Every recorded
old/new fragment consists only of comment lines. The containing tool `26fcf5`
terminated with exit0. This preserves the source verdicts without claiming a
runtime result. The current13-file machine-readable checkpoint is
`note-product-current-source-20261026.json`. Its later generator tool `bb0c74`
also terminated with exit0. The earlier aggregate `85c10e84` remains historical.

## 2. Provenance of the 13-path list

The list is not my inference. It is declared in the ignored current-host runner:

- `build/note-audit/current-host-20261026/prepare_note_host_source.ps1:90-96` enumerates exactly
  these 13 paths.
- `build/note-audit/current-host-20261026/REPORT.md:206` — phase 3 `format-owned` is
  "`dart format` on exactly the 13 owned files"; `:324` repeats that the formatter may touch only
  the 13 owned files.
- `run_note_host_window.ps1:42-45` lists the 7 focused test files, which are a subset of the 13.

Set equality was checked programmatically: declared 13, actual `git status -- lib test` 13,
`only_in_declared` empty, `only_in_actual` empty. **No product `lib/` or `test/` file is changed
outside this list.**

## 3. Changes outside this checkpoint's scope

These are changed in the working tree but are not product source under this checkpoint. They are
listed only so the root does not mistake them for product scope.

Modified, non-product:

- `.trellis/spec/frontend/offline-note-contract.md`, `.trellis/tasks/10-22-offline-note-completeness/implement.md`,
  `.trellis/tasks/10-22-offline-note-completeness/research/acceptance-ledger.md`,
  `.trellis/tasks/10-22-offline-note-completeness/task.json` — task/spec documents.
- `ohos/build-profile.json5`, `ohos/entry/src/main/ets/entryability/EntryAbility.ets`,
  `ohos/entry/src/main/resources/base/profile/main_pages.json` — OHOS native/config, owned by the
  native track. Signing fields in `build-profile.json5` must not be committed casually.
- `windows/runner/Runner.rc` — Windows runner metadata.

Untracked, non-product:

- `.codex/`, `.opencode/`, `.trae/`, `AGENTS.md`, `.gitattributes` — tooling/agent scaffolding.
- `.trellis/tasks/10-01-markdown-editor-suite/` and every `research/*.md` report under the active
  task — documentation only.
- `linux/flutter/generated_plugin_registrant.{cc,h}`, `macos/Flutter/GeneratedPluginRegistrant.swift`,
  `windows/flutter/generated_plugin_registrant.{cc,h}` — generated registrants.
- `ohos/entry/src/main/ets/pages/AgreementReader.ets` — OHOS page, native track.

## 4. Git remote: absent

`git remote -v` produced no output. **No remote is configured**: there is no push target, no
upstream to fetch from, and no branch tracking. Any statement that this work was pushed, or that a
remote is reachable, would be false. HEAD is local only at `c0cd12687da5ba1e149408ad82a84c6c15031fb1`
("fix(audit): revoke stale signing state before retries", 2026-10-26). That commit is the root's;
this review made no commit.

## 5. Runtime status: UNRUN

- The current-host candidate directory `build/note-audit/current-host-20261026/` contains **only**
  runner sources and `REPORT.md` — no result, receipt or log output. Nothing has been executed
  from it.
- The newest product-runtime artefacts on disk are `build/note-audit/final-20261024T031025Z-5ac8ad2d/full-tests.stdout.log`
  and `host-report.json`, both dated 2026-10-24 11:11, i.e. two days before this checkpoint
  (2026-10-26 13:19). They describe an older tree and must not be read as evidence for these bytes.
- No `flutter test`, `dart analyze`, `dart format`, content validator or build was run against the
  13 files by this checkpoint.

The only suite executed anywhere in this task by this reviewer was the signer fixture suite
(`python -B -X utf8 -m unittest discover -s tool/ohos -p test_sign_note_audit.py -v`, 13 tests OK,
6.906 s). That is a Python fixture harness over PowerShell with absent SDK/JDK and a rejecting
inspector trap. It is **not** product Dart/Flutter runtime and says nothing about the 13 files.

## 6. Source-only review reports

The product-source reviews on record are source-only and each states that runtime is unestablished:

- `note-document-offline-final-review-20261026.md`
- `note-document-offline-followup-review-20261026.md`
- `note-diagnostics-final-review-20261026.md`
- `note-diagnostics-d1-followup-review-20261026.md`
- `note-highlighting-final-review-20261026.md`
- `note-highlighting-followup-review-20261026.md`
- `note-highlighting-padding-disposition-20261026.md`
- `note-offline-image-review-20261026.md`
- `note-current-host-plan-review-20261026.md` (plan only, no execution)
- `note-host-supervisor-source-review-20261026.md` (runner sources, not product)

I did not repeat their reviews here. Where a report is keyed to a hash, that hash is the authority
for the bytes it examined; see section 8 for files whose bytes moved after some of those reports.

## 7. Parser regression disposition (read, not re-reviewed)

`note-highlighting-followup-review-20261026.md` §4.1 retracts the earlier Medium claim that
`| a | b |\n    x\n` is a GFM table whose four-space line was mishandled. The disposition on record:

- The installed `TableSyntax.canParse` checks the **next** line (`parser.matchesNext(tablePattern)`),
  so `| a | b |` followed by `    x` is an ordinary paragraph line and its successor is a lazy
  paragraph continuation. Highlighting it as paragraph text is correct.
- For a valid table, `TableSyntax.parse` consumes body rows until `BlockSyntax.isAtBlockEnd`, and
  the installed `CodeBlockSyntax` reports `canEndBlock => false`, so a four-space line cannot end a
  table. The pre-Pi4 branch was the side that disagreed with the parser.
- Conclusion recorded there: no regression exists on those inputs, and no replacement regression
  claim is asserted.

Remaining item there is a stated limit, not a defect: the highlighter has no table block model, and
container-relative indentation is measured from the line start. I did not re-verify these traces;
I am recording the disposition only.

## 8. Drift to reconcile before any manifest

Four of the 13 files changed during this session, after earlier reviews had recorded their bytes.
Any manifest must use the hashes in section 1, not older ones:

| File | Earlier observed prefix | Current |
| --- | --- | --- |
| `lib/markdown/md_diagnostics.dart` | `37e777689449…` | `d26bad11…` |
| `lib/markdown/md_highlight_controller.dart` | `11515ed60de5…` | `a295d9fc…` |
| `test/markdown_diagnostics_test.dart` | `1eaea9c1d55f…` | `59679ff0…` |
| `test/markdown_indented_highlighting_test.dart` | `d26331e3ced8…` | `b1b200f3…` |

The current `test/markdown_highlighting_test.dart` hash is `cbb6371f…`.
Its change from `9aa7bc5d…` only splits a comment. The later comment-only proof
also covers diagnostics, the controller and `lib/document/note_document.dart`.
Root recovered each earlier reviewed hash by reversing the exact comment
fragments. Those source verdicts carry to the section1 hashes. The document
follow-up report otherwise remains applicable to its reviewed executable bytes.

The compile-risk scan in `note-current-host-plan-review-20261026.md` predates
later source review and is historical. Current scoped reviews and the exact
comment reverse-hash proof provide source evidence only. The fresh gate must
still run the formatter, analyzer and all required tests on the current bytes.
HEAD also advanced to `c0cd126`, which committed `tool/ohos/sign_note_audit.ps1` and
`tool/ohos/test_sign_note_audit.py`; the working tree is clean for `tool/`.

## 9. Limits

- Hash-only checkpoint. No behavioural claim is made about any of the 13 files.
- No runtime, no formatter, no analyzer, no build, no device, no signing-profile read.
- No READY, no freeze, no approval, and no statement about other owners' readiness. Freezing is the
  root's decision. The original checkpoint was 2026-10-26 13:19 +08:00. Section1
  and the JSON manifest were refreshed after later comment-only edits. They
  record that subsequent snapshot, not bytes attributed retroactively to13:19.
- The working tree is still moving. If any of the 13 hashes changes again, this checkpoint is stale
  and must be recomputed.

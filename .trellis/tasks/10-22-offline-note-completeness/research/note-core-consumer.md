# Note consumer and native offline acceptance — 2026-10-23

## Owned changes

- `test/note_core_consumer_test.dart` — four actual shared-core consumer widget tests. They use `noteProfile`, its real packaged-asset repository factory and `EditorPage`; no substitute repository/analyzer is installed.
- `ohos/entry/src/main/ets/entryability/EntryAbility.ets` — reject `openAgreement`/`openUrl` at channel entry with `OFFLINE_ONLY`, before reading arguments, routing or system launch. Login returns the same explicit offline failure and does not create an Account Kit provider/request/controller.
- `ohos/entry/src/main/module.json5` — remove only `ohos.permission.INTERNET`; retain persistent document access and pasteboard permissions.
- `tool/verify_native_document_bridges.cjs` — extend the existing SDK-transpiled actual-source harness with EntryAbility behavior and JSON5 permission checks.

The existing unowned agreement router import/branch and `AgreementReader.ets` remain intact. An early platform-channel guard prevents the offline product from entering that router draft. No signing/profile/bundle configuration, other product, shared-core source or document bridge implementation changed.

## Consumer evidence

`flutter test --no-pub --concurrency 1 test/note_core_consumer_test.dart` completed with **4 tests passed**. `dart analyze test/note_core_consumer_test.dart` reports **No issues found**.

1. The exact Note profile factory loads all 220 packaged examples, checks IDs against the independent authored manifest, then passes the repository to the real Examples page. The test combines MD language, level and title query filters, proves a mismatched level yields no results, opens the actual heading detail source/expected output, checks circular title-adjacent MD badges and resets to the full inventory.
2. The same factory loads all 22 authored lesson IDs. The real Tutorials page combines MD language, difficulty and a concept query; its diagnostics lesson detail exposes the authored objective/source and MD badge, then resets to 22 lessons.
3. The actual EditorPage uses `noteProfile.codeAnalyzer` on unsaved CRLF/Unicode Markdown. Broken-anchor and unclosed-fence findings reach the same real controller's wavy-span builder and Problems rows. Selecting Problems selects the actual source range without changing text. Fixing source immediately invalidates findings/waves and becomes clean; same-root file and cross-root tab switches clear stale findings, then reanalyze the selected Markdown buffer. Disk source stays unchanged.
4. Actual EditorPage reconstruction restores three Markdown tabs in order, root owner/type, active cross-root tab and its selected range. Two roots retain independent folder expansion, including expansion hidden behind a collapsed second root; opening that root reveals the saved nested folder. This covers the previously requested Note consumer multi-root/reopen case.

Fixtures use explicit temporary project/registry/settings paths. Real IO is drained through alternating `runAsync`/`pump` before fixture deletion. No device or process-list operations run.

## Native regression evidence

Before the native change, the extended harness failed against actual EntryAbility with `openAgreement(undefined)` returning `INVALID_URL` instead of `OFFLINE_ONLY`.

After the change, `node tool/verify_native_document_bridges.cjs` passes all three actual-source groups:

- DocumentBridge: cold/pre-handshake/live delivery, detach/rebind, exact order and read/write grant masks.
- PickerBridge: select/save persistence, separate read/write modes, unsupported capability, temporary-grant fallback, activation before IO and actionable revoked-access failures.
- EntryAbility: each URL method rejects nine undefined/empty/local/remote/custom-scheme inputs before any argument read; login rejects without provider/controller work; router, startAbility and Account Kit call counts remain zero. Actual EntryAbility routing still reaches local share, picker, save, read and write behavior. Cold/pre-ready/live/detached document delivery and window lifecycle remain connected. Parsed module permissions omit INTERNET while retaining FILE_ACCESS_PERSIST and READ_PASTEBOARD.

The harness uses the installed OHOS SDK TypeScript transpiler and mocked platform APIs. It is host native-source evidence, not ArkTS semantic compilation or device proof. A new Flutter/Hvigor build was intentionally not started after the coordinator announced the global serial build window. Current native package compilation, signed install, real provider permission persistence and device execution remain separate pending gates.

No shared-core bug was found. Early fixture failures came from waiting for real asset futures only with fake time, the deliberately hidden initial file tree, the selection toolbar replacing AppBar actions, and opening an LF file before assigning CRLF source. The final fixtures respect those actual UI/controller contracts.

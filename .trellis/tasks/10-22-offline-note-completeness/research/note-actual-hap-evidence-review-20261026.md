# Actual HAP evidence review — 20261025T202156Z-409dcd66

Verdict: **payload PASS and artifact identity are sound; coordination gate FAILED_BUDGET is correctly recorded; 3 actionable record-level findings.** Source/file reads only (hash + JSON inspection); no SDK/build/analyze/device/signing, no source or JSON writes. Root owns JSON/ledger edits; nothing here was modified.

## Verified — exact artifact identity
- HAP actual bytes: `sha256 bc507e59b75fa1074395b5cc4bf793a1bbf0e22c8928770c1cb1c8bb7d06bb66`, `109750160` bytes (recomputed from file).
- Same hash in `artifact/build.json` (`artifact.sha256`, `unsignedSha256`) and `artifact/unsigned-inspection.json` (`artifact.sha256`, `artifact.bytes`).
- `identity` block is byte-equal across runner report, `build.json`, and inspection: build `58198d86…-audit-20261025T202156Z`, core `2f9039a3…`, manifest `d6188b70…`, flutter `3.27.5-ohos-1.0.1`, engine `42d3d75a…`.
- All five `NOTE_AUDIT_*` dartDefines equal the recorded identity.
- Architecture: `build.json.architecture=ohos-x64`, `inspection.requestedArchitecture=ohos-x64`, `flutterEngineAbis=["x86_64"]`, `libs/x86_64/libflutter.so` present. Matches the requested target.

## Verified — nine assets
9 `contentAssets`, each `matchesSource:true`, and each hash triple-binds source ↔ packaged rawfile ↔ HAP: for all nine, `inspection.sha256 == build.inputs[assets/content/<f>].sha256 == build.inputs[ohos/entry/src/main/resources/rawfile/flutter_assets/assets/content/<f>].sha256`. Names: blocks, documents, gfm, inline, languages, links, math, tables, tutorials.

## Verified — SHA256 binding
- `manifest-before.json` == `manifest-final.json` == `artifact/audit-input-manifest.json` == `identity.manifestSha256` (`d6188b70…`). No source drift during the run.
- `environment-before.json` == `environment-final.json`; `toolInputsAfter` == `toolInputsBefore`; `sourceDrift:false`, `toolDrift:false`.
- Record hashes recomputed: `build.json` = `a673b520…`, `unsigned-inspection.json` = `563cfaa2…`, both equal to `runner.artifacts`.
- `noteGitHead 58198d86…` == current note HEAD. Manifest `expectedCount=244` with `counts {baseline:2, example:220, lesson:22}` = the fixed denominator.
- 8/8 phases PASS, all root `terminalConfirmed:true`, `payloadTerminalConfirmed:true`, `metadataRestored:true`, `lockReleased:true`, `readOnlyProfileAccessRestored:true`, `sourceSnapshotVerified:true`.

## Verified — dirty core attribution
`coreGitHead`/`coreRevision = 2f9039a3…` equals the actual core repo HEAD, but the core worktree is **dirty** (15+ modified files, e.g. `assets/content/examples.json`, `assets/content/tutorials.json`, `lib/pages/home_page.dart`, `lib/services/task_activity_service.dart`). The dirty content is what is bound and packaged: `dependencies.qfli_studio_core.inputs` enumerates per-file sha256 (e.g. `examples.json df0555c0…`, `tutorials.json 7d858d27…`) and those hashes also appear under the packaged `rawfile/flutter_assets/packages/qfli_studio_core/...` paths. So attribution is content-hash-correct, but implicit.

## Verified — accepted:false limits
Runner `accepted:false`/`deviceExecuted:false`; `build.json signed:false`, `signatureVerified:false`, `deviceExecuted:false`; inspection `deviceExecuted:false`, `installationAccepted:false`, `signature{verified,profileVerified,deviceTrustVerified}=false`, `kernel.entryExecutionVerified:false`; main result `accepted:false`, `deviceExecuted:false`. No acceptance, signing, device, or 244-render claim anywhere. Correct.

## Budget gate
Payload passed: runner `result:PASS`, `elapsedSeconds 29.522031`, `withinGrantedBudget:true`, plan 88+8+4+2=102s inside the 110s coordination window, publication delivered (seq 668, `publisher.stdout.log`). The gate that failed is the coordination layer, not the payload: ACK `20:21:56.016Z` → late publication start `20:31:48.914Z` = 592.9s, and ACK → publisher terminal observed `20:34:02.375Z` = 726.36s, both far over 110s. The earlier automatic relay ended `279.124243`s after pre-ACK start and did not publish, so it correctly stayed HOLD. `FAILED_BUDGET` with `accepted:false` is honest and consistent with `main-terminal-release.md`.

## Actionable findings (root owns the JSON/ledger edits)
1. **Active success records survive a FAILED_BUDGET outcome.** `artifact/build.json` (payload PASS record) and `artifact/unsigned-inspection.json` (`status:"PASS"`) are still active on disk. `main-final-relay.json.activeRecordInvalidation` is `DEFERRED_UNCONFIRMED_JOB` with `moved:[]`, computed before terminal observation; it was never recomputed although `allPayloadAndPendingPublisherTerminalActive0:true` and `publisherTerminalObservedAt` are now recorded. Re-evaluate invalidation now that every job is terminal active-0: quarantine those two records, or state an explicit retention rationale. Risk is a future reader taking them as an accepted release.
2. **`main-final-relay.json` mixes two attempts.** Its top level reads `status:"HOLD/UNRELEASED"` with `publication.delivered:false` (earlier automatic relay) while nested `lateTerminalRelease.status:"RELEASE"` carries `publicationDeliveredAt` and `publicationSeq:672` (late checkpoint). The authoritative late outcome is `main-terminal-release-result.json` / `main-terminal-release.md`. Name that authority in the ledger and mark the top-level HOLD fields superseded, so the HOLD is not accepted at face value and the RELEASE is not double-counted.
3. **No explicit dirty marker for the core.** `coreRevision 2f9039a3…` alone reads as a clean revision; only the per-file content hashes reveal the dirty worktree. Record an explicit dirty flag (e.g. `coreWorktreeDirty:true`) on the run so the HAP is attributed to dirty core content rather than to the revision.

## Compact evidence
`process-handle-report.json` (result PASS, 29.522s, 8/8 PASS, drift empty, publication PASS/delivered) · `artifact/build.json` (`a673b520…`) · `artifact/unsigned-inspection.json` (`563cfaa2…`, 9 assets, ohos-x64) · `manifest-{before,final}.json` (`d6188b70…`, 244) · `note-head-{before,final}.stdout.log` (`58198d86…`) · `publisher.stdout.log` (seq 668) · `main-final-relay.json` (HOLD + nested late RELEASE) · `main-terminal-release-result.json` (RELEASE, FAILED_BUDGET, accepted:false) · `main-terminal-release.md` (narrative of record).
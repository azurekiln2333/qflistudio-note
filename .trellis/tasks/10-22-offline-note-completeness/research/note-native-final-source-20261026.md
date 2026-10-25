# Note native final source review (Android batch)

Result: **PASS** — source-only review. No SDK/compiler/test/build commands run. No product/spec/core/device files modified. Only this report written.

Scope: `git diff` of `android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt` and `.trellis/spec/backend/document-bridge.md`; cross-checked against `prd.md`, `implement.md`, `.trellis/spec/frontend/offline-note-contract.md`, `build/note-audit/native-repair-20261025T175905Z-342c19a7/`.

## Refusal before arguments — PASS
- `MainActivity.kt:130-133`: `"openUrl", "openAgreement"` branch calls `result.error("OFFLINE_ONLY", ...)` and returns. It reads no `call.argument` value, builds no `Intent`, and calls no `startActivity`.
- Refusal is unconditional, so null, local and custom arguments take the same path (spec §4 matrix row "URL/agreement call, including null/local/custom arguments").
- The removed `openUrl` body previously parsed `url` first and then launched `Intent.ACTION_VIEW`; that path is gone. No remaining outbound `ACTION_VIEW` dispatch exists; the only `ACTION_VIEW` use is inbound intent classification in `describe()`.
- Channel method names match the shared core caller: core `runner_service.dart:232` invokes `openUrl`; core `agreement_page.dart:46` invokes `openAgreement`. The Android guard therefore covers real callers, not dead code.

## Retained local actions — PASS
- `shareText`, `pickDocument` (file and tree), `saveDocument`, `pickPhotos`, `readUri`, `writeUri` all retained unchanged.
- `qfli_note/documents` readiness path intact: `takePending` drain, `open` delivery, `documentsReady` reset in `cleanUpFlutterEngine`.
- Grant masking retained: `persistUriPermission` intersects only READ/WRITE flags and persists mode-independently; read-only providers still work (spec §3, §4).

## Spec consistency — PASS
- Spec §3 refusal sentence matches code exactly (rejects both methods with `OFFLINE_ONLY`, before argument read or router call).
- Spec diff only adds Android checker guidance (§6). No contract contradicts the handler.
- Top-of-file comment updated from "打开网址" to local-only capabilities; no stale claim that browser opening works.

## Evidence
- `android.stdout.log`: PASS, 23 assertions, OFFLINE_ONLY before argument parsing/system actions; negative control rejected. Runner records host evidence only, with device/local picker IO unverified.
- No unused imports introduced; every import still has a live use.

## Residual (out of this batch, unchanged)
- Android device picker/open/save IO and process-restart persistence remain unverified; `accepted:false`, `deviceExecuted:false`. OHOS device acceptance still open.

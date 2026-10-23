# Native document bridge

## 1. Scope / Trigger

OHOS/Android system open-with and document picker integration. Dart owns the UI queue; native bridges own grants and delivery readiness. Apple persistence/ready behavior is separately audited and must not inherit target acceptance from OHOS.

## 2. Signatures

Channel `qfli_note/documents`: Dart invokes `takePending`; native returns a list of `{uri: String, name: String}` (Dart additionally accepts path/shared-text forms). After readiness native invokes `open` with one document. Dart installs its method handler before bootstrap and attaches navigation after the first ready UI frame.

OHOS exports `attachDocumentChannel`, `detachDocumentChannel`, `queueDocument` and `deliverDocument`. Picker URI read/write uses the existing `qflistudio/platform` channel.

## 3. Contracts

Channel construction does not imply Dart readiness. Queue cold opens and any new Want/Intent until `takePending` atomically drains the older queue and sets ready. Reset readiness on engine detach. Dart holds live events arriving during handshake response and delivers them after older queued native events, exactly once in order.

Mask returned grants to actual READ/WRITE flags. Persist only granted modes, independently; capability-check OHOS FolderAuthorization. Activate persisted access before IO. Unsupported persistence must preserve currently valid temporary access; actual IO failure gives actionable reselect/Save As guidance. Do not assume a read-only provider grants writing.

The offline native platform channel rejects `openUrl` and `openAgreement` with
`OFFLINE_ONLY` before reading any argument or invoking a router/system activity.
OHOS keeps `qflistudio/huawei_account` compatibility but rejects `login` with
the same code without constructing Account Kit objects. Remove OHOS INTERNET;
retain FILE_ACCESS_PERSIST and local paste access. Preserve local share/picker/
URI IO and document readiness independently of this refusal.

## 4. Validation & Error Matrix

| Condition | Required behavior |
|---|---|
| A cold open, B before handshake, C during response | A then B then C, no lost/double delivery |
| Engine detached | Stop direct dispatch and clear readiness |
| READ only | Never request/persist invented WRITE grant |
| Persistence unavailable | Keep temporary access; do not fail valid IO solely for this |
| Expired/revoked URI | Actual IO reports failure and reselect guidance |
| Content/file URI has no authorized directory | No assumed sibling-resource access |
| URL/agreement call, including null/local/custom arguments | OFFLINE_ONLY before argument processing; zero router/browser calls |
| OHOS login | OFFLINE_ONLY; zero Account Kit requests |

## 5. Good/Base/Bad Cases

Good: read-only document opens and offers Save As when in-place write fails. Base: no pending documents returns an empty list. Bad: immediate dispatch merely because a MethodChannel exists, or reusing another product's signing profile/bundle identity.

## 6. Tests Required

`test/external_open_test.dart` covers Dart ordering and argv parsing. Compile the actual Android Kotlin and OHOS ArkTS sources; test native queue, detach and permission combinations with an SDK-backed harness. Actual target picker/open/save, process-restart permission persistence and signed install remain separate gates. An unsigned HAP proves packaging only.

`node tool/verify_native_document_bridges.cjs` also runs the actual SDK-transpiled
EntryAbility handler: malformed/local/remote URL refusals, no argument reads,
zero online calls, and retained local share/picker/read/write/lifecycle behavior.
Do not treat SDK transpilation/mocks as an actual OHOS install or URI provider.

## 7. Wrong vs Correct

Wrong: persist `READ | WRITE` unconditionally. Correct: mask provider-returned flags and persist each granted mode. Wrong: send whenever channel is non-null. Correct: require the Dart-ready handshake and reset it on detach.

Wrong: hide online UI while leaving a callable browser/login handler. Correct:
refuse at the native channel boundary and test that no online side effect ran.

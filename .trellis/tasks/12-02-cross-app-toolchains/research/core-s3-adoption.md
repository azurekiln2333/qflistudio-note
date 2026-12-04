# Core S3 delivery and Note adoption preparation

## Current status — 2026-12-04

Core S3 source is delivered and accepted. Note has not adopted its dependency pin or synchronized receiver. The reviewed Next implementation/Next-UID harness, uploader and verifier pins remain missing. These are separate states; do not describe accepted Core source as undelivered or describe Note adoption as complete.

| Identity | Exact value |
| --- | --- |
| Accepted Core implementation merge | `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524` |
| Receipt commit | `0fff0893c8faee2d2a6f72d5c703d5d9acdbe74a` |
| Receipt path in Core | `.trellis/tasks/12-03-cross-app-toolchains/research/accepted-merge-receipt.md` |
| Verified receipt Git blob | `2adbaa469ba2178c3a903ff133572d4a7ddf1ad5` |
| Next wire authority, unchanged | Amendment 5 `67b384e0be946af43796852ceb920f15ee0b5c42`, design blob `40c81bc0e2da3c9339ecaab8c0069627d92c637a` |

The receipt blob was read from the exact receipt commit and matched the expected blob. Its line 3 identifies the accepted implementation merge. Its lines 16–18 record both accepted hosted runs:

- Core run `47254204593`, attempt 1: 9/9 jobs success. This includes interop-contract job `144777261819` with 28 generation/sync and 152 production receiver tests, and ArkTS job `144777261962`.
- Consumer run `47254204633`, attempt 1: 2/2 jobs success at the accepted merge: official job `144777261710` and OHOS job `144777262098`.

These are received immutable acceptance records, not new runs or results produced by this Note work. Receipt line 30 accepts Core source, synchronization, Dart tests, Node receiver behavior, ArkTS compilation and consumer smoke checks. It does not authorize a dependency pin wave or prove OS identity injection, URI grants, runtime stop, preview lifetime, device execution, signing or release promotion. Keep prior dated evidence and chronology unchanged.

## Verified public APIs

All Core file references in this section are at `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`.

| Exact Dart import | Consumer contract and source evidence |
| --- | --- |
| `package:qfli_studio_core/interop/interop_toolchain.dart` | Public additive barrel, exporting capability, JSONL, snapshot, catalog, command and protocol modules (`lib/interop/interop_toolchain.dart:8–15`). Do not import internal `interop/src/` types. |
| `package:qfli_studio_core/interop/interop_capabilities.dart` | `ToolchainCapabilities.decode(List<int>)`, defensive `canonicalUtf8`, `sha256`, and isolated `profile(platform)` for Android or OHOS (`:99–174,186–199`). |
| `package:qfli_studio_core/interop/toolchain_catalog.dart` | `ToolchainProducts.byId`, `byAndroidExtensionId`, `byReceiverBundle` (`:58–64`). Note's exact identity row is `qflistudio-note`, language `note`, extension `com.azurekiln.qfli.note.toolchain`, OHOS bundle `com.azurekiln.qfli.note` (`lib/interop/src/toolchain_products.g.dart:43–48`). Identity lookup implies no installed support. |
| `package:qfli_studio_core/interop/toolchain_protocol.dart` | `ToolchainLease`, `ToolchainRequestEnvelope.decode(bytes, compiledAbi: ...)`, portable semantic validation and typed events. Lease grammar/223-byte limit are implemented at `:129–174`; owner filesystem/options admission remains separate. |
| `package:qfli_studio_core/interop/interop_project_snapshot.dart` | `InteropProjectSnapshotInput(projectRoot:, entry:, overlays:)`; deeply frozen encoded overlays, not a verified/materialized project (`:8–31,111–129`). |
| `package:qfli_studio_core/interop/interop_snapshot_capture.dart` | `captureInteropProjectSnapshot(projectRoot:, entry:, openFiles:)` synchronously freezes selected writable project buffers, including clean buffers, before awaits; preserves encoding (`:7–23,31–74`). |
| `package:qfli_studio_core/interop/interop_snapshot_handler.dart` | `InteropSnapshotHandler` receives an immutable snapshot. UI completion/disposal is not process cleanup or lease release (`:9–30`). |

### Not the legacy collector

`package:qfli_studio_core/interop/interop_payload.dart` exposes legacy `InteropProjectPayload.collect(projectRoot, {maxFiles, maxBytes})`. It reads disk, skips hidden/excluded entries, links and some invalid/unreadable entries, and uses the legacy bounded payload contract (`lib/interop/interop_payload.dart:16–45,67–116`). `filesDigest` belongs to `InteropRequest` in `interop_protocol.dart:319–324`; it is not a snapshot lease API.

Do not use `collect` as an Android snapshot fallback, as unsaved-editor capture, or as proof of complete admitted image/dependency capture. The new Core snapshot APIs freeze overlays only. Next still owns complete filesystem verification/materialization, aggregate 32 MiB/4096-file limits, no-follow confinement and lease retention through process/stream cleanup. Note's internal preview snapshot instead accepts already-admitted source/resource bytes and performs no implicit filesystem collection. OHOS retains its distinct 256 KiB/64-file ceiling.

## Adoption plan at the original source review

No pin, workflow, generated receiver or product route is changed by this record.

1. Carry the accepted implementation merge, receipt identity and received runs into the explicit Note adoption change. Existing workflow Core pins are still `8e031313ffc8d531c5a6b4d131f721f35da04c86`: `.github/workflows/cloud-validation.yml:17`, `native-artifacts.yml:12`, `app-installers.yml:11,92`, `ohos-build.yml:126,147` at Note baseline `0306013049e84ece42331ccc5f99d49cd6af284a`. Keep the sibling path dependency and existing preparation/provenance checks. Do not substitute the receipt commit for the implementation merge.
2. Use Core's hosted capability producer, not another canonicalizer: `dart run tool/interop/canonicalize_capabilities.dart --input "$CAPABILITIES_INPUT" --output "$CANONICAL_OUTPUT" --digest-output "$DIGEST_OUTPUT"`, then the same command with `--check`, from the pinned Core root. Canonical bytes and its 64-lowercase-hex digest have no final LF (`docs/interop-toolchains.md:90–114`). Generate one complete document for both platforms without advertising unproved actions.
3. Synchronize the receiver on a GitHub-hosted runner with the exact command below, then repeat with `--check`. This command is a future integration instruction, not an operation executed for this record.

```sh
python3 "$CORE_ROOT/tool/interop/sync_ohos_receiver.py" --sync \
  --core-root "$CORE_ROOT" \
  --core-ref 97cad7ed134f6f9f3f1dae00a1a4a51586b4a524 \
  --consumer-root "$NOTE_ROOT/ohos/entry/src/main/ets"
```

The output is `ohos/entry/src/main/ets/interop/shared/core/`: the ten `.ets` source files plus `CORE-SOURCE-MANIFEST.json` and `CORE-SOURCE.sha256`. The latter hashes exact manifest bytes and ends with LF. The receipt records expected manifest digest `075d71ab737c731414a804c094583484210efeb0ddd045df2e9f045a68c497de`. The tool reads exact Git objects and refuses unexpected files without deleting them (`tool/interop/sync_ohos_receiver.py:19–22,60–101,125–151`).

4. Add a distinct exported Note receiver Ability without changing `EntryAbility` or its document queue. From a receiver in `ets/entryability/`, import `createInteropReceiverHost` and typed ports from `../interop/shared/core/index`. The actual public host methods are `onColdStart(want)`, `onWarmWant(want)`, `requestCancel(want)`, `onReady()` and `dispose()` (`interop/ohos/receiver/v1/types.ets:248–255`). `ReceiverPorts` requires real identity, clock, capabilities, read-grant check, stage creation, synchronous runtime handle, fixed Studio reply and grant ports (`:222–243`). Honor preparation control and actual I/O quiescence; runtime completion is not cleanup (`:110–173`). The portable host supplies no OS services.
5. Run Note's exact-source adoption/receiver checks and product regressions on GitHub-hosted runners. Record Note/Core SHAs, generation digest and actual job results separately from Next-UID, device and release gates. Core's received tests do not execute Note's adapters.

## Approved internal preview implementation chunk

The same-renderer scope already authorizes this independent chunk. It adds no approval gate. Its scope is exactly six new files: three source files and three tests. Framing, capture, reply and injectable operation contracts share the backend-client source file; document/session state and cleanup coordination share the coordinator source file.

| Source file | Matching test file | Implementation responsibility and hosted test coverage |
| --- | --- | --- |
| `lib/preview/note_preview_snapshot.dart` | `test/note_preview_snapshot_test.dart` | `NotePreviewSnapshot.fromAdmittedBytes` deeply freezes source and admitted resource bytes, reuses canonical path validation, and enforces the aggregate 32 MiB/4096-file budget including the entry. It preserves empty/unsaved source and BOM and performs no disk/provider/network reads. Cover input/output mutation isolation, invalid paths/scalars, exact bounds and one-over rejection. |
| `lib/preview/note_backend_client.dart` | `test/note_backend_client_test.dart` | `NoteBackendFrames` encodes the existing metadata/source frames and decodes the exact two-frame response. `NoteBackendCapture` freezes bounded output; `NoteBackendReply` retains validated HTML/title/entry/asset mapping. `NoteBackendTransport.start` synchronously returns a `NoteBackendRun` with separate `completed`, `requestCancel` and `cleanedUp` contracts. Cover exact framing, fragmented input expectations, truncation, duplicate/unknown metadata, invalid UTF-8, trailing/oversized output and asset mismatch. No Next wire fields, second renderer or production process/FFI/MethodChannel/socket launcher are added. |
| `lib/preview/note_preview_coordinator.dart` | `test/note_preview_coordinator_test.dart` | `NotePreviewCoordinator` owns active/latest-pending snapshots, generation/session state and cleanup fences. `NotePreviewTicket` reports generation-owned results; `NotePreviewDocument` revokes subsequent HTML/asset access. Publish only a current result after confirmed cleanup, suppress superseded/cancelled/disposed results and block further runs after unconfirmed cleanup. Fake backend operations cover replacement, cancellation, deadlines, disposal, late handles/results, reentry, idempotence, cleanup failure and retained ownership. These controls are not platform proof. |

Implement in dependency order: snapshot and its test, backend client and its test, then coordinator and its race tests. Do not split framing, reply or session state into additional source files. Run these three focused test files, existing `markdown_snapshot_renderer_test.dart`, private backend corpus and applicable product regressions on GitHub-hosted runners. No local validation is authorized. Passing fake-port tests proves only internal behavior.

The chunk adds no UI route, WebView/browser presenter, HTTP listener/token/proof route, OS receiver, actual process transport, dependency pin, package payload or capability advertisement. It does not change the exporter, existing backend protocol or product preview owners. Product routing and same-ABI packaged identity remain later same-renderer integration work, not claims made by this plan.

## Remaining gates at the original source review

- Core source delivery/acceptance is complete; Note Core dependency and receiver adoption are not complete.
- The reviewed green Next implementation/Next-UID harness, uploader and verifier pins remain missing. API29/actual-16KiB Next-UID launch, installed native-directory loading, private snapshot lifetime and authenticated release handoff remain open.
- Core A5/A46 source validation exists (`toolchain_protocol.dart:129–174`; `test/toolchain_protocol_test.dart:85–123,388–451`). Note's actual request/lease/events, owner admission and Next integration still require their hosted A46 coverage. Add no unused parser to this internal chunk.
- Same-backend product presentation, byte-identical product/extension runtime packaging, OHOS OS identity/grants/preview lifetime, signing and release acceptance remain separate. Preserve unavailable profiles and fixed identity assertions until their actual gates pass.

This record was prepared from source/Git objects and the accepted receipt only. No new build, test, lint, analyzer, install, generator, workflow dispatch, CI polling, artifact download or product execution was performed.

## Note merge checkpoint, December 4, 2026

| Change | PR head | Merge commit on main | Successful PR checks |
| --- | --- | --- | --- |
| #4 Android shell UID probe | `1d57267c304817c29a53174e800c975451d2219f` | `55ea85186170609e6e1347247dc3f431bd3a0b8e` | 27 checks in 7 workflows |
| #6 Core S3 pin | `5ce91891fa967b781666a309455ca2c978edbbc6` | `7fe3c85198187256529eb4d8cf7d742175fc2b68` | 24 checks in 5 workflows |

PR #4 passed backend parity 47315715761, OHOS 47315715762, Cloud validation
47315715892, scaffold 47315715764, runtime 47315715860, Native 47315715777
and Installers 47315715766. The runtime exercised x86_64 at shell UID 2000.
PR #6 passed Cloud validation 47314924198, OHOS 47314924281, scaffold
47314924195, Native 47314924150 and Installers 47314924203. Its six pin
updates cover Cloud validation, Native, two installer settings and two OHOS
settings. All use Core `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`.

On the #6 merge SHA, Native run 47332399139 attempt 1 failed in Android job
145039106079. Maven Central returned HTTP 429 for the Kotlin 2.2.20 BOM. A
failed-job rerun was requested. PR #8 head
`46c24e3b600fbb701f23a55c97083966fb94ad6e` passed Cloud validation
47344630671. Jobs 145080992861 and 145080992865 compared the committed
receiver tree with Core on Windows and Ubuntu. Full main and receiver
integration gates remain open.

Core accepted Note's request to expose `StrictJsonNull` from the public
`package:qfli_toolchain/qfli_toolchain.dart` barrel. The SDK-only external
consumer will distinguish required explicit nulls in `frontConfigPath`,
`frontHost`, `frontPort`, `frontHealthPath` and `frontToken` from missing
fields and wrong values. It will exercise lexical integer validation at the
accepted-to-bad_request boundary. Program arguments use the existing
`envelope.validateSemantics` API. The standalone package still requires a
green Core merge pin before adoption.

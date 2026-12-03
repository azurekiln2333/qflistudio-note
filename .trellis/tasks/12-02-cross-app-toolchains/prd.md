# QFLINote cross-app Markdown preview

The preceding rollout completed at 2cba0d0e5bc2c779ea6c6afdda698a5855566326 with 23 passing jobs. Next froze revision 1 amendment 2 at 9e74ae678acf87573700161c38bc83e4aa09334f (design blob `e791debc8f9518009ba3b412461cce8ca1244cae`). Amendment 2 clarifies Android request parsing and the private project snapshot lease. Amendment 1's Note preview, capability, OHOS, runtime, and release-record contracts remain in force. Runtime availability still requires the renderer, green Core implementation, and green Next-UID acceptance gates.

## Goal

Provide a real Note Markdown preview action through the separately installed Android toolchain extension and the independent OHOS receiver. Preserve Note's existing document-open behavior. Publish and advertise each platform profile only after its renderer, protocol integration, and hosted acceptance gates pass.

The target action is preview with mode document-preview. Note advertises no compile, run, analyze, command, or nested PATH action in this task. A package, empty capability profile, or rejecting-only driver does not complete the preview task.

## Fixed inputs

- Frozen Next contract: revision 1 amendment 2, commit `9e74ae678acf87573700161c38bc83e4aa09334f`, design blob `e791debc8f9518009ba3b412461cce8ca1244cae`. It follows amendment 1, `a22773e89f6a04bfcb3006342c10da84fd1217cb`, and clarifies Android request parsing and the private project snapshot lease. Amendment 1's unchanged Note preview, capability, OHOS, runtime, and release-record contracts remain in force. Any further wire or capability change needs a reviewed amendment and a new freeze receipt.
- Note Android product ID remains com.azurekiln.qfli.note. The extension ID is com.azurekiln.qfli.note.toolchain. OHOS keeps bundle ID com.azurekiln.qfli.note.
- Android producer: .github/workflows/app-installers.yml. Extension artifact: qfli-toolchain-note-android. APK path: packages/qfli-toolchain-note-<version>-android-arm64-x64.apk. The existing qflistudio-note-android-candidate stays unchanged.
- Note's existing Dart/Flutter preview is not, by itself, an extension renderer or cross-app capability.

## Scope

1. Add an isolated pure Android extension package and integrate it with the selected producer workflow without coupling it to the Flutter product module.
2. Use Core's published canonical capability schema, catalog, codecs, and generated resources at a recorded green implementation SHA.
3. Prove a renderer adapter that preserves Note's supported Markdown output and safely resolves only resources in the owned source snapshot.
4. Add the independent OHOS receiver Ability through Core's shared generator/framework and Note-specific adapter.
5. Preserve Note's current EntryAbility, external document-open flow, and pending-document queue.
6. Add hosted package, protocol, parity, and cross-app acceptance evidence. Keep profiles unavailable until their platform gates pass.

## Prerequisites and decisions

- Core must provide a green merged implementation SHA and exact Note catalog/capability interfaces.
- Next must provide a green merged implementation SHA and hosted Next-UID integration harness.
- The Note mapping follows Next's `.trellis/tasks/12-02-cross-app-toolchains/design.md` §10 at amendment 1, preserved by amendment 2. Product/root language is note; preview request language is markdown. Next stages the current editor snapshot and authorized project resources. Android uses the existing closed direct-bridge options and a verified html-document before preview-ready. OHOS uses its separate closed Note options and receiver-owned presentation. Amendment 2 separately fixes Android request parsing, entry validation, and the complete private project snapshot lease.
- Consume the separate native-renderer feasibility review. Do not assume the current Flutter widget or exporter can run in the extension process. If no contract-compliant renderer can be proven, keep preview unavailable and report the blocker.
- If Note selects a standalone renderer backend, the Android product preview executes that same backend and same-ABI runtime artifacts as the extension. Section 2 of the frozen contract permits the Flutter editor/UI, but not a second preview backend. Pure Dart source reuse or a matching Dart revision against the Flutter-embedded runtime is insufficient.

## Acceptance

- Android and OHOS each advertise preview only when their own negotiated profile and real renderer pass hosted integration. Android uses caller presentation and JSONL delivery; OHOS uses receiver presentation and final delivery. Both carry the same full canonical capability document with truthful independent profiles.
- Unsaved and empty editor text, nested relative raster images, frontmatter/fallback title and dark=false match amendment §10. Unsafe or unavailable resources produce placeholders. Android delivers exactly one html-document artifact, verifies it before display, and expires the tokenized document/resource routes on close. OHOS retains its preview through focus changes and sends a final only on close, timeout, confirmed cancellation or failure.
- The Android input snapshot contains the complete required project input, including unsaved editor text and relative dependencies, in a fresh private per-run tree. Enforce the 32 MiB, 4096-file, 64-path-component, and 240-UTF-8-byte path limits. Inventory SDK/assets separately. Keep the snapshot and SDK/assets leases until the supervisor confirms execution and output-stream cleanup.
- The existing OHOS 256 KiB/64-file input ceiling and receiver contract remain unchanged. Core S3, the green Next implementation/Next-UID harness, renderer feasibility, and runtime acceptance remain separate pending gates.
- A parity corpus covers Note's supported Markdown features, sanitization, heading anchors, relative local assets, missing resources, data images, and blocked network/custom schemes. The receiver uses the same exact document snapshot as the caller.
- Android Next-UID tests launch the extension driver from Next's app process and verify UID, extension native-library path, dependencies, assets, I/O and confirmed cancellation on required API 29+ and actual 16 KiB-page x86_64 coverage.
- OHOS tests verify generated Core resource identity, the independent receiver route, document-queue regression behavior, and the frozen receiver protocol gates.
- Android request/snapshot conformance passes Next amendment 2's hosted cases A37–A41 plus Note-local derived acceptance A42 in `implement.md`: pre-accept syntax/envelope/lease rejection; accepted-before-semantic-error ordering and lexical integer rejection; canonical lease and entry grammars; complete bounded private snapshot capture, isolation and lease lifetime; and search-only-ancestor no-follow IO. The cases include 32 MiB, 4096-file, 64-component and 240-byte path bounds, with separately inventoried SDK/assets. OHOS remains at 256 KiB/64 files.
- If a standalone renderer is selected, hosted checks prove the Android product preview and the extension execute the same backend and byte-identical arm64-v8a/x86_64 runtime artifacts. Both package inventories record the runtime source, build inputs and per-ABI hashes. A corpus check drives the same staged Markdown through the product preview and the extension and compares rendered HTML, titles, anchors and resource resolution. A Flutter-embedded renderer result or a revision-only match fails this gate; keep preview unavailable instead.
- CI records immutable contract/Core/Next/Note source revisions, run IDs, job conclusions, and artifact hashes. Amendment 1 §13.2.1's closed candidate/gate/promotion records remain in force, bind the same run and attempt through direct job outputs, and promote original candidate bytes only after the real Next gate succeeds. Use amendment 2's SHA as the current contract pin. No production signing material enters Note.

## Out of scope

Other language toolchains, Note app identity changes, general JavaScript execution, package installation from the renderer, local validation, production signing, and changes to the existing document-open protocol.

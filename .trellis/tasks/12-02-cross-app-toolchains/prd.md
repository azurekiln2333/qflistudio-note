# QFLINote cross-app Markdown preview

The preceding rollout completed at 2cba0d0e5bc2c779ea6c6afdda698a5855566326 with 23 passing jobs. The current assignment covers independent wrapper and package research. Next confirmed it is preparing an immutable Note document-render amendment. Wire implementation waits for that published revision.

## Goal

Provide a real Note Markdown preview action through the separately installed Android toolchain extension and the independent OHOS receiver. Preserve Note's existing document-open behavior. Publish and advertise each platform profile only after its renderer, protocol integration, and hosted acceptance gates pass.

The target action is preview with mode document-preview. Note advertises no compile, run, analyze, command, or nested PATH action in this task. A package, empty capability profile, or rejecting-only driver does not complete the preview task.

## Fixed inputs

- Frozen Next contract: 8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c. Any wire or capability change needs a reviewed amendment and a new freeze receipt.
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
- Next/Core must resolve the Note-specific wire conflicts in the Note amendment confirmed by Next: Note versus Markdown language identifiers; current-editor snapshot and relative-resource inventory; base-directory derivation; title/theme defaults; Android closed preview options and result fields. Next's frozen `.trellis/tasks/12-02-cross-app-toolchains/design.md` §10 and `.trellis/tasks/12-02-cross-app-toolchains/research/capability-matrix.md` disagree about the Android preview result shape at contract SHA `8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c`. If the resolution adds or changes wire keys or semantics, obtain a reviewed amendment and new freeze before implementation.
- Consume the separate native-renderer feasibility review. Do not assume the current Flutter widget or exporter can run in the extension process. If no contract-compliant renderer can be proven, keep preview unavailable and report the blocker.

## Acceptance

- Android and OHOS each advertise preview only when their own negotiated profile and real renderer pass hosted integration. The Android profile uses caller presentation and JSONL delivery; OHOS uses receiver presentation and final delivery, subject to the resolved Note wire mapping.
- A parity corpus covers Note's supported Markdown features, sanitization, heading anchors, relative local assets, missing resources, data images, and blocked network/custom schemes. The receiver uses the same exact document snapshot as the caller.
- Android Next-UID tests launch the extension driver from Next's app process and verify UID, extension native-library path, dependencies, assets, I/O and confirmed cancellation on required API 29+ and actual 16 KiB-page x86_64 coverage.
- OHOS tests verify generated Core resource identity, the independent receiver route, document-queue regression behavior, and the frozen receiver protocol gates.
- CI records immutable contract/Core/Next/Note source revisions, run IDs, job conclusions, and artifact hashes. No production signing material enters Note.

## Out of scope

Other language toolchains, Note app identity changes, general JavaScript execution, package installation from the renderer, local validation, production signing, and changes to the existing document-open protocol.

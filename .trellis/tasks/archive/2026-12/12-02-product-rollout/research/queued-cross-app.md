# Cross-app toolchains: QFLINote research handoff

**Status:** research only. This draft waits for the explicit contract-freeze notice from `qflistudio-next` (`w6D:p1`). It authorizes no implementation.

## Scope and product boundary

The approved task asks sibling apps to declare capabilities and serve them across Android and OHOS. It distinguishes compile/run languages from apps whose capability is preview, query, validate, or format. QFLINote is the `note` app. Its current product runtime is Markdown preview, not an executable for fenced code.

QFLINote must expose only its real Markdown preview capability. Do not label it `compile` or `run`; do not claim a fenced language executes. Do not add a fake shell, CLI, compiler output, or success result. If the shared caller API accepts only compile/run, report the unsupported action using the frozen contract rather than synthesizing terminal output.

## Existing reusable implementation

- `lib/main.dart`: `noteProfile` sets `runtimeKind: 'markdown-preview'`, registers `NoteCodeAnalyzer`, and selects Markdown files. `_openExternal` routes document launches to `MarkdownWorkspace`.
- `lib/markdown/md_syntax.dart`: `MarkdownParser` is the Note Markdown parser.
- `lib/markdown/md_preview.dart`: `MarkdownPreview` renders the existing preview UI.
- `lib/markdown/md_export.dart`: `MarkdownHtmlExporter` exports HTML. Export is not a substitute for the in-app preview contract.
- `lib/markdown/md_resource_policy.dart`: `MarkdownResourcePolicy` is the shared gate for preview, export, and workspace navigation. It blocks HTTP(S), protocol-relative/UNC, and unsupported schemes from automatic requests. It permits existing local resources and supported raster data images.
- `lib/document/note_document.dart`: `DocumentLocation` and `NoteDocumentIO` preserve provider URI handling. Its locality checks reject network locations before filesystem or native calls.
- `../qflistudio-core/lib/interop/interop_protocol.dart`: current `InteropAction` has `compile`, `run`, and `analyze`. `analyze` is the empty-payload capability handshake, not Markdown preview.
- `../qflistudio-core/lib/interop/interop_transport.dart`, `interop_runner.dart`, and `interop_targets.dart`: current transport, runner, and target-table boundaries.
- `../qflistudio-core/lib/interop/interop_payload.dart`: current bounded collector skips hidden entries and symlinks. It does not by itself establish the right Markdown asset/base-directory behavior.

Reuse the pure-Dart parser, HTML exporter and resource policy. The existing visual preview is a Flutter widget, not a pure-Dart service or native CLI. The freeze must select a real rendering boundary while keeping the same Markdown semantics and resource policy. Do not create a second Markdown parser or resource loader.

## Android integration findings

The approved task in `qflistudio-next/.trellis/tasks/12-02-cross-app-toolchains/prd.md` §1 defines extension APKs, package visibility, capability metadata, signing, assets, and process execution. §3 requires Android metadata and OHOS capability replies to agree. The PRD explicitly permits Note/Web preview where that matches repository capability.

For executable language toolchains, the Android proposal uses a pure Android extension package, executable `.so` files under `nativeLibraryDir`, assets for runtime data, and an app-side `ProcessBuilder`. Those rules do not make QFLINote a CLI. QFLINote's capability response must advertise preview only. It must not expose fake executable names or route a preview request through a shell process.

Before freeze, specify:

1. The exact shared capability/action schema and how `preview` is represented without redefining `analyze`.
2. Whether Note needs an Android toolchain extension package at all. If the common rollout requires an artifact for every app, define it as a non-executable preview adapter or explicitly record the exception; do not ship a no-op fake CLI.
3. How the Note adapter receives Markdown source and bounded local assets, and what preview result/events the caller displays.
4. Metadata fields, supported-action values, package/artifact naming, versioning, Android debug-vs-release signature rules, and the error for absent or incompatible capability.
5. How permission-free/no-launcher requirements and merged-manifest checks apply to Note's package, if one is required.
6. How assets are staged without copying arbitrary files or widening local URI access.

The proposed extension package name follows the cross-app PRD's rule: use the Note bundle-name suffix plus `.toolchain`; confirm the exact string in the freeze document before implementation.

## OHOS integration findings

Current cross-app OHOS already uses `qfli-interop/1` with an explicit receiver Ability, a response bridge, and an authorized temporary payload ZIP. Relevant references:

- `qflistudio-next/.trellis/tasks/11-01-ohos-app-interop/design.md` §1, §3, and §5 describes `InteropAbility`, `InteropBridgeAbility`, request/event structure, and the URI-grant ZIP route.
- `qflistudio-next/ohos/entry/src/main/ets/interop/StudioInterop.ets` defines the Studio-side protocol and starts a target Ability.
- `qflistudio-next/ohos/entry/src/main/ets/interop/InteropBridgeAbility.ets` receives sibling response events.
- `qflistudio-next/ohos/entry/src/main/module.json5` declares the exported bridge Ability and its skill.
- `qflistudio-core/lib/interop/interop_protocol.dart` and `interop_transport.dart` hold the Dart request, event, and transport contracts.

QFLINote must use a separate interop receiver Ability and shared-core receiver API. Do not route an interop Want through Note's document-opening path:

- `ohos/entry/src/main/ets/entryability/EntryAbility.ets` calls `queueDocument` on cold start and `deliverDocument` on `onNewWant`.
- `ohos/entry/src/main/ets/entryability/DocumentBridge.ets` retains pending documents until Dart calls `takePending`; it queues new Want documents while the channel is not ready.
- `ohos/entry/src/main/module.json5` currently declares home, Markdown file open/edit, and share skills. Add a separate interop skill/Ability only if the frozen design requires it.

Keep the current document-ready queue, URI grant persistence, and delivery order unchanged. A cross-app request is not an opened Note document and must not enter recent-file history.

## Payload, URI, privacy, and offline boundaries

Treat the interop payload as a separate, bounded request. The existing core protocol limits payloads to 64 files and 256 KiB, validates relative paths, and excludes hidden paths. The existing OHOS ZIP flow grants a temporary read URI and stages data in the receiver's private cache. Confirm whether the shared freeze reuses those exact limits and mechanics for preview.

For Note, include only the selected Markdown document and explicitly permitted in-project assets needed for preview. Define size/count limits, path normalization, symlink handling, asset resolution base, temporary cache cleanup, and terminal failure behavior before coding. Never accept arbitrary absolute paths or read outside the declared payload. Do not persist the temporary payload URI as a user document grant. Do not copy transient request data into Note's recent-file store.

Run previews through `MarkdownResourcePolicy`. Keep network URLs, UNC/protocol-relative paths, and unsupported schemes inert. A sibling receiver must not gain a network fetch path through a new loader. Preserve existing user-selected local/provider document flows separately.

## Contract-freeze checklist

The handoff is ready for implementation planning only when `w6D:p1` freezes these decisions in the shared design:

- Capability schema lists preview separately from compile/run and from the no-payload `analyze` handshake.
- Android metadata and OHOS capability response use the same capability names and version semantics.
- Note request/result shape, Markdown rendering entry point, errors, payload limits, asset/base-directory rules, and cancellation/lifecycle behavior are explicit.
- Android package/artifact decision, package name, signing compatibility, and whether Note has executable commands are explicit.
- OHOS receiver Ability/skill, Studio allowlist addition, caller validation, URI-grant handling, staging and cleanup are explicit.
- Existing Note document queue and URI/offline policies are listed as invariants, with no shared mutable queue or recent-file side effect.
- Core and app ownership boundaries, PR ordering, and hosted/device acceptance are assigned.

Until the freeze notice arrives, keep this item as research only.

## Minimum acceptance after freeze

**GitHub-hosted checks:** protocol and capability encode/decode tests; caller and path validation; payload cap/cleanup cases; receiver contract tests; Note preview uses the existing parser/rendering and offline resource policy; no interop Want changes the cold-start/`takePending` or hot-start queue behavior; OHOS and Android project/package compilation on hosted runners. The Android end-to-end emulator test must demonstrate only capabilities the app declares. For Note, demonstrate preview output, not compiler execution.

**Device-only evidence:** record real OHOS cross-bundle ability start, temporary URI authorization, preview result delivery, missing-app behavior, and receiver window visibility. Record any UI lifecycle or startup interaction on a device. Hosted compilation or source contract tests do not establish those runtime properties.

## Source snapshot and limits

This draft consolidates the existing Note, core, and Next cross-app research. It does not change source, tests, workflows, or Git state. No build, test, lint, analyzer, install, artifact download, or device check was run. Re-check line-level contracts against the revisions selected by the coordinators after freeze; this draft intentionally does not prescribe unfrozen API field names.

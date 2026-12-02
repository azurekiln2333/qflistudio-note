# Note cross-app preview design

## Ownership and protocol boundary

The contract freeze is 8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c. Core owns capability codecs, catalog, shared receiver protocol/lifecycle, and deterministic OHOS resource generation. Next owns Android package discovery, supervision, caller preview session, and the Next-UID test harness. Note owns the renderer adapter, Android extension package, OHOS Ability declaration, and Note-specific UI/adapter behavior. Release owns central signing. Record green Core and Next implementation SHAs separately from the contract SHA.

Use the pinned Core synchronization tool for shared source and retain its provenance. Do not add an action to the catalog from file suffix or package presence. Keep platform profiles independent and fail closed on missing or mismatched capabilities.

## Capability target

The eventual Note capability uses the existing schema-1 fields: action preview, mode document-preview, an actual versioned engine identifier, declared input/output type tokens, platform profiles, delivery, presentation, and nestedPath=false. Do not add capability fields. Do not select Note's action languages, extensions, or input/output tokens until Core resolves whether catalog primary language note and document language markdown are separate identifiers and provides the canonical Note mapping.

Only preview is in scope. Android is caller-presented with JSONL event delivery; OHOS is receiver-presented with final delivery. No profile advertises preview until renderer proof and platform acceptance pass. Before that, actions and commands remain empty and Next reports the action unavailable.

## Source snapshot and resources

The proposed mapping asks Next to supply the exact owned-document snapshot, including the current editor buffer when it differs from saved content. The snapshot records a canonical relative Markdown entry and preserves relative directory structure. It includes only bounded, regular local resources allowed by the shared resource policy. Remote, protocol-relative, and custom-scheme resources remain blocked. Missing local resources produce the documented preview fallback/error, not a lookup outside the snapshot.

For Android, map the canonical project root and relative entry to the existing request fields projectRoot and entry. Derive a renderer base directory from the staged snapshot root plus the entry's parent directory. A candidate OHOS mapping uses Core's `InteropProjectPayload.collect` and `filesDigest` for the same relative inventory in the receiver-owned copy. Confirm those APIs and semantics against Core's green implementation SHA before relying on them. Do not pass an original Note-private absolute path across the boundary.

Next/Core must confirm that this mapping uses existing contract fields. If a new field is needed for editor content, base directory, asset inventory, title, or theme, stop and request a contract amendment/new freeze. Do not silently extend a closed options object.

## Renderer integration gate

The existing MarkdownHtmlExporter can be considered an internal implementation candidate. It accepts source and optional baseDirectory and emits HTML. Its current baseDirectory behavior can convert local images into absolute file URIs. A copied receiver snapshot cannot use the caller's private absolute paths. The adapter must preserve portable asset references or render from the staged snapshot and prove equivalent output. Reuse is allowed only after parity and ownership are proven; it does not itself prove a native extension renderer.

The renderer decision consumes the separate feasibility review. The extension may not load Flutter/Dex from Next, invoke the Note product APK as a renderer, or report success without rendered output. If the only feasible implementation needs new protocol fields or violates the frozen process boundary, keep the capability unavailable pending amendment.

## Android extension package

Create a separate Gradle root under android/toolchain. Do not include Flutter settings, Flutter plugins, or android/app. Preserve product ID com.azurekiln.qfli.note and the existing product candidate workflow.

Use extension application ID com.azurekiln.qfli.note.toolchain, one universal arm64-v8a plus x86_64 APK, and jniLibs.useLegacyPackaging=true. The merged manifest has no permissions, activities, services, receivers, providers, MAIN/LAUNCHER entries, or Flutter components. Use hasCode=false when payload is native/data only. Inventory actual PIE/shared ELF kinds and hashes, dependencies, 16 KiB PT_LOAD alignment, and final APK ZIP alignment.

The release manifest entry has exactly these values: workflow app-installers.yml; artifact qfli-toolchain-note-android; files glob packages/qfli-toolchain-note-*-android-arm64-x64.apk; applicationId com.azurekiln.qfli.note.toolchain. The upload contains exactly one matching APK plus toolchain-provenance.json and SHA256SUMS. Provenance binds repository, source SHA, run/attempt, version, application ID, longVersionCode, ABIs, APK/member hashes, manifest/capability hashes, runtime inputs, and unsigned/debug state. The product artifact is neither renamed nor reused.

Scaffolding may be merged and cloud-checked before Core/Next integration if it remains unavailable and does not publish a misleading candidate. A rejecting-only driver is scaffolding, not preview implementation, task completion, or release acceptance.

## OHOS receiver

Keep EntryAbility as mainElement and leave its document bridge and pending-document queue intact. Add a separate exported receiver Ability. Use only Core's green generated receiver resources and public adapter interfaces, pinned to the exact Core SHA. Record the source SHA/provenance of generated copies and compare them in CI. Do not invent Core API names or fork shared session/generation handling.

The Note adapter consumes the validated copied project and renders the owned Markdown document through the proven renderer path. Keep receiver preview presentation and final delivery consistent with the resolved contract. Existing document-open Wants continue through EntryAbility; receiver Wants do not enter or drain that queue.

## Verification and release

All builds, tests, analyzers, lint, dependency setup, emulator work, package verification, and artifact creation run on GitHub-hosted runners. Add pull_request triggers for changed implementation and workflow paths. CI must prove:

- schema and canonical generated-resource parity against the pinned Core source;
- pure-module manifest, exact package identity, both ABI inventories, actual PIE classification, dependency closure, 16 KiB alignment, and APK alignment;
- malformed request rejection and no false success/artifact behavior;
- output parity against the Note reference renderer on the same frozen corpus and source snapshot;
- Android Next-UID launch, asset/I/O/cancellation behavior at the contract-required API and page-size coverage;
- OHOS shared receiver provenance and preservation of the old EntryAbility/document queue;
- exact producer name, single APK cardinality, and same-run provenance.

Do not upload the release-contract artifact or advertise preview until the actual Note preview action passes. Central signing remains external and uses only the exact-source successful artifact. Never put signing keys in this repository.

# Note cross-app preview design

## Ownership and protocol boundary

The contract freeze is a22773e89f6a04bfcb3006342c10da84fd1217cb, revision 1 amendment 1. It replaces the changed boundaries of 8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c. Core owns capability codecs, catalog, shared receiver protocol/lifecycle, and deterministic OHOS resource generation. Next owns Android package discovery, supervision, caller preview session, and the Next-UID test harness. Note is assigned the renderer adapter, Android extension package, OHOS Ability declaration, and Note-specific UI/adapter behavior. Release owns central signing. Green Core S3 and Next harness implementation SHAs remain pending and are separate from this contract receipt.

Use the pinned Core synchronization tool for shared source and retain its provenance. Do not add an action to the catalog from file suffix or package presence. Keep platform profiles independent and fail closed on missing or mismatched capabilities.

## Capability target

The canonical root has language note and sorted languages [markdown,note]. A supported platform has one preview descriptor: languages [markdown], mode document-preview, inputs [source], acceptedExtensions [.md,.markdown], stdinPolicy none, commands [], and an actual versioned renderer engine token. Android outputs [html-document]; OHOS outputs []. The request language is markdown. Use the closed Core schema without extra keys.

Only preview is in scope. Android is caller-presented with JSONL delivery; OHOS is receiver-presented with final delivery. No profile advertises preview until renderer proof and platform acceptance pass. An unimplemented profile has actions [], commands {}, delivery none and nestedPath=false. Both platform resources contain the same complete canonical document; Next selects only the current platform.

## Source snapshot and resources

Next captures the current editor text once, including unsaved and empty text, as UTF-8 at a canonical .md or .markdown entry in a fresh session tree. A saved file without an open buffer is copied. An untitled document first needs a valid logical entry. Preserve the relative directory layout and prefer open buffers for selected text resources. Copy referenced user-authorized regular resources inside the selected project only; reject symlinks and escapes before reading. Missing or disallowed images produce placeholders.

For Android, map the canonical project root and relative entry to the existing request fields projectRoot and entry. Derive a renderer base directory from the staged snapshot root plus the entry's parent directory. A candidate OHOS mapping uses Core's `InteropProjectPayload.collect` and `filesDigest` for the same relative inventory in the receiver-owned copy. Confirm those APIs and semantics against Core's green implementation SHA before relying on them. Do not pass an original Note-private absolute path across the boundary.

Use a nonblank frontmatter title, otherwise the entry basename without its extension. Revision 1 fixes dark=false. Preserve safe fragments and bounded raster data images. Source references never grant access to original absolute paths, file: URIs, network shares or remote origins. Android maps admitted raster resources to assets/<individually encoded canonical staged path segments>, relative to the rendered index.html. Next separately enforces script-free HTML and session-only resource loading. The extension assetsRoot is the verified runtime-data lease, not the document base directory.

## Android document handoff

Use the closed amendment §10 options with frontMode none. Next starts the tokenized bridge and health route before driver launch. The real driver emits exactly one artifact before preview-ready: id document, type html-document, path preview/index.html, abi none, runMode none, and actual size/sha256. Next verifies and imports the bytes, serves them at bridgeBasePath + index.html, and serves admitted resources only under bridgeBasePath + assets/. Keep the exact closed ready descriptor: direct frontHost/frontPort equal bridgeHost/bridgePort, frontHealthPath equals bridgeHealthPath, and startURL is the tokenized index.html route. Do not log that token-bearing URL. Keep the driver and preview session active until close, timeout, confirmed cancel or failure.

Android request sessionId is exactly 32 lowercase hex characters. stdinPresent is a required boolean; Note declares stdinPolicy none. A trusted closed envelope and lease establish correlation. Unsafe/unreadable requests, malformed envelope/protocol/sessionId/lease produce empty stdout, one fixed diagnostic of at most 4096 UTF-8 bytes including LF on stderr, and exit 2. After correlation emit accepted with the exact lease before semantic validation; semantic errors are correlated error events and cause no action side effect. Next exclusively verifies the installed snapshot. The driver validates and echoes the closed lease without a second manifest hash or environment channel.

## Renderer integration gate

The existing MarkdownHtmlExporter can be considered an internal implementation candidate. It accepts source and optional baseDirectory and emits HTML. Its current baseDirectory behavior can convert local images into absolute file URIs. A copied receiver snapshot cannot use the caller's private absolute paths. The adapter must preserve portable asset references or render from the staged snapshot and prove equivalent output. Reuse is allowed only after parity and ownership are proven; it does not itself prove a native extension renderer.

The renderer decision consumes the separate feasibility review. The extension may not load Flutter/Dex into Next, invoke the Note product APK as a renderer, or report success without rendered output. Use the existing Flutter-free parser/exporter/resource-policy closure. Preserve ordinary export behavior when adding a session-scoped asset mapping seam. A host renderer pass alone does not prove the Android VM/PIE adapter or Next-UID execution. If the runtime cannot satisfy the frozen process boundary, keep the capability unavailable and report the exact failed proof.

## Android extension package

Create a separate Gradle root under android/toolchain. Do not include Flutter settings, Flutter plugins, or android/app. Preserve product ID com.azurekiln.qfli.note and the existing product candidate workflow.

Use extension application ID com.azurekiln.qfli.note.toolchain, one universal arm64-v8a plus x86_64 APK, and jniLibs.useLegacyPackaging=true. The merged manifest has no permissions, activities, services, receivers, providers, MAIN/LAUNCHER entries, or Flutter components. Use hasCode=false when payload is native/data only. Inventory actual PIE/shared ELF kinds and hashes, dependencies, 16 KiB PT_LOAD alignment, and final APK ZIP alignment.

The release manifest entry has exactly these values: workflow app-installers.yml; artifact qfli-toolchain-note-android; files glob packages/qfli-toolchain-note-*-android-arm64-x64.apk; applicationId com.azurekiln.qfli.note.toolchain. Candidate and final archives contain exactly one matching APK plus toolchain-provenance.json and SHA256SUMS. Use the closed provenance, gateReceipt, promotionReceipt and separate-runtime runtimeBuildReceipt definitions filed under Next's release-gate/ at the amendment SHA. Real pins.contractSha is a22773e89f6a04bfcb3006342c10da84fd1217cb; example pins are synthetic. Provenance binds immutable source/runtime inputs and unsigned/debug state. The product artifact is neither renamed nor reused.

One producer run/attempt executes toolchain_candidate, toolchain_gate, then toolchain_promote. The candidate name is qfli-toolchain-note-android-candidate-<runId>-<runAttempt>. Gate evidence and promotion evidence use the corresponding -gate- and -promotion- qualified names. The gate calls Next's reusable workflow at the reviewed full nextSha and directly needs only toolchain_candidate. Candidate ID/archive digest/APK subject hash/job ID/attempt flow directly from upload_candidate through job outputs, without fallbacks. Promotion directly needs both candidate and gate and consumes the five authenticated receipt outputs. It uploads the three original candidate members unchanged under the final selector, then signs a separate promotion record. Archive digests can differ; member bytes cannot. Partial reruns require a fresh candidate/gate, and a previously uploaded final name requires a new run.

Next owns the package/API29/actual x86_64-16KiB probes, generated execution plan and authenticated gate receipt. Release and Next must deliver reviewed action/verifier/test pins with hosted proof. No JSON success flag, illustrative receipt or API artifact name establishes eligibility. Test-signed APK copies stay in gate evidence; promotion retains original candidate bytes. Central signing remains separate.

Scaffolding may be merged and cloud-checked before Core/Next integration if it remains unavailable and does not publish a misleading candidate. A rejecting-only driver is scaffolding, not preview implementation, task completion, or release acceptance.

## OHOS receiver

Keep EntryAbility as mainElement and leave its document bridge and pending-document queue intact. Add a separate exported receiver Ability. Use only Core's green generated receiver resources and public adapter interfaces, pinned to the exact Core SHA. Record the source SHA/provenance of generated copies and compare them in CI. Do not invent Core API names or fork shared session/generation handling.

The Note adapter consumes the validated copied project and renders the staged entry/admitted resources in its Markdown view. Its optionsJson is exactly {schema:1,presentation:receiver,sourceMode:copied-project,closePolicy:final-on-close-timeout-cancel-error}. No URL or HTML artifact is returned in the final Want. Preserve the preview through focus loss and return; send one final only on close, timeout, confirmed cancel or failure. Existing document-open Wants continue through EntryAbility; receiver Wants do not enter or drain that queue.

Use Core's authenticated system Want caller fields before pending/busy/grant/cancel mutation. Preserve native boolean stdinPresent and numeric generation; enforce canonical installed receiverVersion and capabilitiesDigest and exact receiver/session binding. Input ZIP remains bounded to 256 KiB and 64 files. Core owns strict generation, queue, deadline, path and transfer validation. If a shared output grant is used by other actions, its fixed 900000ms monotonic expiry has no renew/release request and does not extend preview/runtime lifetime; Note preview itself returns no output grant. Confirm actual shared APIs against the delivered green Core SHA before wiring.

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

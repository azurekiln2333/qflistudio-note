# Note producer and renderer research

Next revision 1 amendment 5 is frozen at `67b384e0be946af43796852ceb920f15ee0b5c42`; its `design.md` blob is `40c81bc0e2da3c9339ecaab8c0069627d92c637a`. It defines decoded request and echoed lease packageName syntax with separate identity, correlation and semantic stages. Amendments 1–4 remain in force. Freeze chronology: original `8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c`, amendment 1 `a22773e89f6a04bfcb3006342c10da84fd1217cb`, amendment 2 `9e74ae678acf87573700161c38bc83e4aa09334f` (design blob `e791debc8f9518009ba3b412461cce8ca1244cae`), amendment 3 `2ceb001003b4185b01544242116bb7fb0d07e1e4` (design blob `8117175f49c174d190b340e29d4851a4bc8dba34`), amendment 4 `bd9a9e5fd29ed2fbdaef3309efb719ea43fcbfcd`. Amendment 4 specifies the decoded opaque ASCII identity grammar with no schema change. Amendment 3 fixes canonical capability string bytes and queryModes, and clarifies compiled-ABI and semantic-NUL request validation. Amendment 2's parser ordering, canonical entry and lease grammar, complete bounded Next-owned project snapshots, search-only ancestor traversal and lease retention through process/stream cleanup remain in force. Amendment 1's Note renderer and preview handoff, capability profile, OHOS receiver, runtime, and candidate/gate/promotion release records remain in force. Core S3 source is delivered and accepted at `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`. Note's consumer pin adoption remains pending in PR #6. Next's reviewed implementation/Next-UID harness, uploader and verifier pins remain missing. Core source acceptance is separate from Note adoption and runtime acceptance. Preview HTTP ownership proof stays unfrozen: `research/preview-http-draft.md` at `f13ef07` is a draft and carries no authority here.

## Current status checkpoint — 2026-12-04

This checkpoint records Main-delivered facts and immutable source identities, not a new GitHub status observation. Earlier experiment plans and failure receipts remain historical evidence at their own source revisions.

- PR #3 merged into main as `5084f45a89a69775ab5d99f478fc5718fd50e36b`. Its head was `6ad5b30466875c5d9eb0d13beeb5f0ad74f7c9a2`.
- Core S3 implementation merge `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524` is delivered and accepted. Receipt commit `0fff0893c8faee2d2a6f72d5c703d5d9acdbe74a`, blob `2adbaa469ba2178c3a903ff133572d4a7ddf1ad5`, distinguishes source acceptance from consumer adoption. See [Core S3 delivery and Note adoption preparation](core-s3-adoption.md).
- Note's consumer pin adoption in PR #6 and synchronized receiver adoption remain pending. The accepted implementation SHA, not the receipt commit, is the consumer pin target.

| PR | Source head checkpoint — 2026-12-04 | Scope and disposition |
| --- | --- | --- |
| [#4](https://github.com/azurekiln2333/qflistudio-note/pull/4) | `1d57267c304817c29a53174e800c975451d2219f` | Android shell-UID probe; final disposition pending. No merge or exact-head green receipt is recorded by this checkpoint. |
| [#5](https://github.com/azurekiln2333/qflistudio-note/pull/5) | `63820cb51d7ff50932484639b15e75f8f396f343` | Note-private snapshot/backend coordinator and received probe fixes; final disposition pending. No product routing or production transport is implied. |
| [#6](https://github.com/azurekiln2333/qflistudio-note/pull/6) | `5ce91891fa967b781666a309455ca2c978edbbc6` | Consumer workflow Core pin adoption; integration into main remains pending. |

These are fixed dated source checkpoints, not moving branch tips, synthetic checkouts or merge SHAs. Documentation-only commits do not advance these checkpoints or require self-referential SHA updates. Earlier CI results remain attached to their own heads and attempts, not these checkpoints. The task stays `in_progress`. Next-UID execution, same-ABI product/extension package identity, product presentation, OHOS runtime/device acceptance and release gates remain separate. This update adds no runtime, device, availability or release conclusion. Amendment 5 authority remains `67b384e0be946af43796852ceb920f15ee0b5c42`.

## Amendments 4 and 5 adoption boundary

Amendment 4 requires each complete decoded `ActionDescriptor.engine`, `Archive.id` and delivered artifact `id` to fullmatch `[\x21-\x7e]{1,64}`. Decode JSON escapes before counting. Do not trim, normalize, case-fold or impose an alphanumeric-leading rule. Punctuation, including slash, backslash, colon and quote, is valid only as an opaque exact identity. Never derive filesystem paths, URIs or shell commands from these values. Exact archive references and advertised-engine membership remain mandatory. Separate path, command, type, version, canonical-escaping and closed-schema rules remain unchanged.

Current Note source implements none of these three protocol parsers or a Next request/lease/event codec. `android/toolchain/app/build.gradle.kts` and `tool/ci/verify_toolchain_manifest.py` keep scaffold actions empty and commands empty. `tool/renderer/src/backend_protocol.dart` only defines private source/render frames, not Next leases or artifact IDs. Preserve exact fixed product/extension identity assertions. Update active contract pins together and preserve the amendment-3 vector blob and dated receipts. Add A45 and A46 with the actual owning codecs, not unused validators. Pin adoption and the shell-UID renderer corpus establish neither case nor Core/Next acceptance or capability availability.

The signature-member classifier remains separately accepted at `3ae0f5b7648df0f3585cbdbb6fb2243b135383d2`. Preview HTTP ownership, preserved-binary acquisition and the canonical ZIP/payload inventory adapter remain unadopted. Core S3 source delivery is accepted; Note's consumer pin adoption is pending in PR #6. The actual Next-UID harness/uploader/verifier pins remain undelivered.

## Android request and snapshot research

Amendment 5 requires request and echoed lease `packageName` to fullmatch `[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)+` over the complete decoded string, with 3..223 UTF-8 bytes after JSON decoding. Decode escapes before matching and counting. Preserve case and decoded escape equivalence without trimming, normalization, percent/URI decoding, suffix insertion or truncation. No lowercase-only rule, keyword blacklist, DNS-label limit or separate per-segment cap applies. Trailing LF/CR, controls, DEL, non-ASCII and out-of-grammar punctuation fail. This named grammar is not amendment 4's opaque-token rule and does not change the 200-character release `testApk.applicationId` limit or OHOS Want bundle grammar.

Invalid or missing/wrong-type request packageName fails before `accepted` with no stdout/JSONL, one fixed raw-stderr diagnostic <=4096 bytes including LF, exit 2 and no action side effect. A valid different package passes grammar and is echoed exactly with other correlation fields valid; lexical validity authorizes no work. Next retains prelaunch catalog/host and installed/returned-package/snapshot identity rejection with no launch or retarget. A mismatching first accepted lease remains a host/Core `protocol_error` with cleanup and no success. Later semantic failures stay correlated errors. Next's exact receipt `implement.md` section 10 owns the A46 vectors. Real hosted A46 remains pending with the wire implementation, not this scaffold or private renderer.

The amendment 2 request parser distinguishes syntax/envelope/lease validation from semantic validation. Duplicate decoded keys and unknown top-level or lease keys fail before correlation. Once a closed envelope and lease establish correlation, Next receives `accepted` before semantic errors. Fractional, decimal-point, and exponent tokens must remain distinguishable and cannot be coerced into integer request values. Lease `longVersionCode` stays a string and uses the canonical positive signed-64-bit range. The `entry` path uses canonical relative-path restrictions and a 240-byte UTF-8 ceiling. Amendment 3 adds three ordering rules. First, the lease `abi` must equal the running driver's compiled ABI; another globally supported ABI is an invalid lease and fails before `accepted`. Second, a valid escaped U+0000 in a semantic string such as `entry` or `argv` passes syntax parsing and is rejected as correlated `bad_request` after `accepted`. Third, invalid protocol, session and lease strings stay preaccept failures and capability strings keep their own NUL ban.

Next owns a complete per-run private Android project snapshot, including unsaved source and required relative dependencies, assets, and package configuration. The bounded snapshot has 32 MiB decoded input, 4096 regular files, 64 path components including filename, and 240 UTF-8 bytes per path. SDK/runtime assets remain a separate inventory. The request root and cwd refer to the staged copy. No package resolution or external workspace/provider-path reads are allowed. Keep the snapshot and SDK/assets leases until the supervisor confirms process and output-stream cleanup. This lease protects against cooperating-component races; it is not a same-UID hostile-code sandbox. OHOS retains amendment 1's independent 256 KiB/64-file transport limit.

No-follow path handling must work through search-only ancestors without directory listing while retaining final-file ownership, mode, confinement, and IO checks. Where supported, descriptor-bound compile output uses the same reserved regular file descriptor for hashing and reporting.

Next amendment 5 retains hosted acceptance cases A37–A45 and adds A46 for decoded packageName syntax and separate rejection stages in its `implement.md`. A45 remains amendment 4's opaque-identity case. A42–A44 add canonical string bytes, queryModes constraints, and compiled-ABI plus semantic-NUL ordering. `NOTE-RUNTIME-1` is Note-local derived acceptance for the standalone-backend identity rule and adds no Next contract case. It takes the label formerly used for Note-local A42, so Note-local and Next A42 no longer collide. The cases cover pre-accept rejection, correlated semantic errors and lexical integer tokens, lease and entry grammar, bounded complete snapshot/race/lease behavior, search-only ancestor traversal, canonical vector bytes, queryModes validity, and standalone-backend/runtime byte identity. Core S3 source acceptance is recorded separately above. These case definitions establish no Note/Next runtime, renderer, OHOS device or release acceptance without their exact hosted runs and implementation pins.

## Standalone backend identity

If Note chooses a standalone renderer, all three Android product preview surfaces—the inline project editor, Markdown workspace, and tools-tab scratchpad—must execute the same backend and byte-identical arm64-v8a/x86_64 runtime artifacts as the extension. The product keeps its Flutter editor/UI and routes preview through the standalone backend's HTML. A shared Dart source tree, a matching Dart version, or a backend built against the Flutter-embedded runtime does not satisfy the rule. Record runtime source, build inputs and per-ABI hashes in both package inventories. `NOTE-RUNTIME-1` compares all three product owners and the extension over a fixed corpus, including HTML, titles, anchors, assets and placeholders, and checks packaged bytes. This approved identity is a Note scope decision under the frozen §2 runtime rule; it adds no contract, schema or capability key and does not make preview available. Until `NOTE-RUNTIME-1` and the remaining gates pass, retain the existing unavailable profiles, pending Note Core pin/receiver adoption and pending Next implementation/Next-UID pins.

## Canonical capability bytes

Amendment 3 makes the canonicalizer normative. String spelling applies recursively to keys and values: escape quote and backslash, use `\b`, `\t`, `\n`, `\f` and `\r` for U+0008, U+0009, U+000A, U+000C and U+000D, and encode the remaining permitted U+0001..U+001F controls as lowercase `\u00xx`. Keep slash, U+007F, U+2028, U+2029 and supplementary characters literal in UTF-8. Do not normalize Unicode. Sort decoded keys by Unicode scalar value and reject decoded duplicate keys before sorting. The hashed bytes contain no BOM and no final LF, and the 16 KiB document limit measures those bytes.

`research/capability-canonical-vectors.json` is the normative fixture, receipt blob `e08296014837f5095f462db3e62af126d8a6bb85`. Four valid vectors carry authored canonical strings, byte lengths, lowercase hex and SHA-256: 35, 27, 48 and 41 bytes. Seven reject vectors cover NUL in a value, NUL in a key, lone high surrogate, lone low surrogate, decoded duplicate, fraction token and exponent token. The fixture objects are canonicalizer inputs, not complete capability documents. Note stages this exact fixture in its hosted check and compares bytes rather than decoded text, because decoded comparison hides escape and ordering defects. The vectors were authored and inspected as text and hashes; they prove nothing until a hosted run executes them.

Note advertises no query action. Every Note descriptor must omit `queryModes`, because the field is mandatory for query and forbidden for all other actions. A future query descriptor needs a nonempty unique array of `statement` and/or `script`, keeps declared array order, and must advertise the request `options.mode`. Missing, empty, duplicate, unknown or wrong-typed modes invalidate the whole document instead of a single profile.

## Android package and runtime

The product Gradle root reads flutter.sdk in android/settings.gradle.kts and configures the Flutter app. Give the extension its own Gradle root. The existing app uses com.azurekiln.qfli.note. The extension uses com.azurekiln.qfli.note.toolchain and carries both arm64-v8a and x86_64 in one APK. Build the packaged driver as an Android PIE. Check its entry point, interpreter, machine, dependencies and PT_LOAD alignment on each ABI. Inspect the packaged manifest and run the 16 KiB ZIP alignment check on the final bytes.

The candidate design has a real driver launch a fixed installed Android Dart runtime and invoke a renderer compiled from Note's parser, exporter and resource policy. Assess a matching Kernel or AOT payload on a hosted runner. The upstream build graph provides runtime and snapshot-generator targets. The two available sibling Dart packages use a different SDK revision. See runtime-source-identity.md. This historical runtime-source review supplied no Note Android execution result. It does not determine the outcome of later PR #4 runs.

Use the exact markdown 7.3.1 and path 1.9.1 dependencies. Compare heading IDs, CJK, raw HTML, task items, TOC, local and rejected resources and Mermaid source. Include actual in-app math expectations. The widget calls TexPrettifier.prettify while the existing HTML export keeps readable TeX. An export-to-export comparison would miss that difference. The renderer must handle the staged document and permitted relative resources using the published handoff. Use the Next-UID two-APK test on a hosted API 29+ x86_64 emulator with a verified 16 KiB page configuration.

Use app-installers.yml as the producer. The final extension artifact is qfli-toolchain-note-android and the sole files glob is packages/qfli-toolchain-note-*-android-arm64-x64.apk. Amendment 1 §13.2.1's candidate/gate/promotion artifacts and closed records remain normative; amendments 2–5 change no release schema or final selector. Set the current `contractSha` to `67b384e0be946af43796852ceb920f15ee0b5c42`. Bind actual source/runtime pins, numeric run ID/attempt, upload IDs and hashes through direct job outputs; promote original members only after the authenticated Next gate. Synthetic example pins establish no result. Protect the ordinary product's APK/AAB and OHOS candidates. Central release checks current signer-set equality and records the signed APK digest.

## OHOS adapter

The existing EntryAbility queues cold-start documents and DocumentBridge drains them on takePending. A separate exported Ability receives interop requests. The shared codec, caller identity, generation, bounded transfers, cancellation and single final callback must come from Core's accepted source at `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`; synchronization and Note-specific adoption remain pending. The Note adapter owns presentation and cleanup of its preview session. Switching focus leaves it active. A valid final result requires close, timeout, confirmed cancellation or failure. The document picker grant and recent-file store are independent of the temporary interop payload.

## Provenance

Note rollout baseline 2cba0d0e5bc2c779ea6c6afdda698a5855566326 passed Cloud 46819628314, Native 46819833407, direct OHOS 46819843078 and Installer 46819850840. Contract ownership was acknowledged to the Next owner. These source findings precede producer, action, Next-UID, OHOS device and production signing evidence for the extension.

## Internal backend feasibility boundary

The following host-only feasibility experiment plan is historical. It defines neither an accepted Next wire protocol nor an Android runtime result, product-preview routing decision or test pass. Later source checkpoints and bounded host proof are recorded separately.

### Isolated pure-Dart package

Build an isolated `tool/renderer` package with an entrypoint that imports exactly these five pure-Dart Note files: `lib/markdown/md_snapshot_renderer.dart`, `md_export.dart`, `md_analysis.dart`, `md_resource_policy.dart` and `md_syntax.dart`. Keep this as the transitive Note source closure; do not import Flutter, `dart:ui`, or widget preview code. Resolve `package:markdown` and `package:path` from the same reviewed Note lock inputs (`markdown 7.3.1`, `path 1.9.1`) and record the lock and source hashes. Do not resolve newer package versions for the probe.

### Private backend framing proposal

Use a local process pipe protocol for this experiment only. Prefix every frame payload with a four-byte big-endian unsigned length.

1. Input frame one is UTF-8 JSON metadata, at most 2 MiB. Its exact object schema is `{schema: 1, entry: ..., admittedAssets: [...]}` with no additional keys and no more than 4096 admitted assets. Encode keys in the fixed order `schema`, `entry`, `admittedAssets` using the selected Dart runtime's exact `jsonEncode` spelling. On input, require valid UTF-8, parse the object, validate types/limits, then re-encode with that fixed field order and require byte-for-byte equality with the received payload. This byte-equality check rejects duplicate keys and noncanonical JSON forms, including alternate spellings. Reject unknown fields. This private canonical metadata check is not Next's request-envelope grammar and must not be described or reused as such.
2. Input frame two is source UTF-8 bytes, at most 32 MiB. Decode strictly and require EOF immediately after the declared payload. Reject short reads, invalid UTF-8, missing second length, oversized lengths and trailing bytes.
3. On any invalid input, emit zero stdout, one fixed stderr diagnostic, and a nonzero exit. Do not emit partial output.
4. On success, emit two length-prefixed output frames: metadata then HTML. Bound their combined encoded output, including both four-byte length prefixes, to 128 MiB. Keep the output metadata private to this adapter; it does not define Next artifact/event fields.

The experiment should drive `MarkdownSnapshotRenderer` from the owned source and admitted-asset snapshot, preserving the renderer's path and resource policy. Its output must not expose host-private paths or fetch external resources. The frame protocol only isolates the host backend experiment; it does not alter any frozen Android request, preview-ready, artifact, or OHOS contract.

### Host-only comparison and evidence boundary

Compare a Kernel-compiled CLI running in a child Dart VM with an in-process `MarkdownSnapshotRenderer.render` call in the parent checker. Use byte-identical source, entry, admitted assets, title/options and lock inputs. Compare exact HTML bytes, resolved title and admitted-asset mapping against the established Note corpus. Record command/input identities and output digests. A host match demonstrates only that the isolated renderer path can run and produce the expected corpus output. It does not prove Android runtime compatibility, Android process launch, Next-UID execution, product-preview routing through this backend, APK member identity, or release eligibility.

### Host backend proof status

The standalone backend at Note commit `f00ef90f9894c10f813ce686f5822b886967071b` passed hosted run `47114210300`, job `144280708701`. The job completed pinned SDK setup, analyzer, Kernel subprocess parity cases C01-C08, and framed input/output boundary checks. This is host-only evidence for the isolated backend protocol and corpus output. It is not Android execution, packaged runtime identity, product integration, Core S3, Next-UID acceptance, or capability/release approval.

PR #2 (`https://github.com/azurekiln2333/qflistudio-note/pull/2`) merged as `e82f467bef80f3b70c782c873c1841d463a78ae2` after 27 successful checks. PR #3 (`https://github.com/azurekiln2333/qflistudio-note/pull/3`) merged as `5084f45a89a69775ab5d99f478fc5718fd50e36b`; its earlier open/review-pending state is historical. Core S3 source is delivered and accepted. Note's consumer pin adoption in PR #6, receiver adoption, Android runtime acceptance, Next implementation/Next-UID acceptance, the three-surface product wiring and NOTE-RUNTIME-1 remain pending.

### Three-surface product wiring

The backend feasibility plan does not route any Android product preview through the standalone renderer. The three product preview owners still build Flutter `MarkdownPreview`: inline project editor at `lib/workspace/main_markdown_layout.dart:245-258`, Markdown workspace at `lib/workspace/workspace_layout.dart:530-543`, and tools-tab scratchpad at `lib/workspace/markdown_tools.dart:763-772`. Their unsaved-source paths are available: `main_markdown_editor.dart:189-216` reads the active controller text and refreshes `_previewText`; `markdown_workspace.dart:218-268` reads `controller.text` and publishes it to `previewSource`; `markdown_tools.dart:254-278` recomputes from its source controller.

The separate “Preview in browser” action is not an embedded presenter. `main_markdown_actions.dart:421-438` and `workspace_actions.dart:270-284` render temporary HTML, write a temp file and open it with an external URL opener. The current Note and Core dependency declarations provide no embedded HTML/WebView presenter dependency (`pubspec.yaml` in both repositories); the shared `UrlOpener` in `qflistudio-core/lib/services/local_web_server.dart:201-213` opens external applications and does not present HTML inside Note.

Before `NOTE-RUNTIME-1` can pass, implementation must route all three product owners through the same standalone backend whose same-ABI runtime bytes ship in the product and extension, and present that backend's HTML within each product preview surface. Local-path workspace documents need bounded private asset capture rooted at the selected document parent. Provider URI and shared-text inputs use a synthetic logical `.md` entry with no relative assets. Core collector integration for standalone file-root capture remains pending. There is no old Flutter-renderer fallback for these Android product previews. Merely invoking the backend while continuing to show Flutter `MarkdownPreview`, or discarding its HTML, does not satisfy the same-backend identity contract. Until product routing, presentation, package-byte identity and corpus comparison all pass on hosted runners, the standalone-backend path remains unproved and preview stays unavailable.

### Historical runtime probe limitations — `424b82c`

The probe at Note commit `424b82cfeb2d33d0a3eef2c5b5baf56372b7510a` is source/build feasibility evidence only. Its workflow pins Dart `fa8c1270c374c1346931583a17c3b7f278d3822d`, Flutter `ae9b586f34a8443573f82ef57c3bf914a908cbf7`, and amendment 3 `2ceb001003b4185b01544242116bb7fb0d07e1e4` (`.github/workflows/note-runtime-probe.yml:25-27`). It enables pinned Android dependencies and records NDK `source.properties` (`:153-163,181-212`). Dart source selects Android API 24 for the two target ABIs; that is a compile floor, not evidence of API 29 success or incompatibility (pinned Dart `build/config/android/config.gni:56-82`; saved `runtime-probe-inputs-addendum.md` refs D02/D05).

The probe records ELF headers and `PT_LOAD` alignment, NDK source-properties text/hash, and direct `DT_NEEDED`/RUNPATH text (`tool/ci/probe_note_runtime.py:31-32,166-236,358-459`). It does not recursively resolve/hash the dynamic dependency closure or test API 29 loading. Its staged candidates are feasibility evidence; `runtimeAcceptance` and `consumerParity` remain false (`:529-583,665-684`). The three-day diagnostics retention is not durable same-ABI package provenance (`.github/workflows/note-runtime-probe.yml:246-253`). Obtain recursive dependency/provider evidence, a hosted API 29 Next-UID load/launch, and byte-identical backend/runtime member hashes from the actual Note product and extension packages before claiming runtime acceptance or standalone identity.

### Preview listener review remains unfrozen

Next's preview-HTTP draft successor `01b0ebb8072410beb109f78ed7e6be884ca35eaa` updates the predecessor draft `f13ef07`, but remains **unfrozen**. The continuous file-descriptor chain proof is open: Next must retain the actual bridge listening socket through view disposal and confirmed process/pipe cleanup; the proposed native launcher must retain a duplicate of the actual front listener through driver/exec to Nginx, with no release/rebind window. The proof still needs the selected Nginx build, CLOEXEC behavior across every exec, proof that the served socket is the reserved socket, Android FD handoff, worker-death handling and hostile-rebind coverage. Source-level inheritance alone does not close this gate. Do not use this draft as authority for implementation or advertise preview until the review freezes and the hosted proof passes.

No host experiment or build is claimed as run by this plan.

### Bounded Note-direct listener review

Next proposal `53e79830f9032746acb39681e51278cc5592bb04`,
`research/preview-native-listener-plan.md`, passed Note's bounded source review.
Direct mode retains only the actual BRIDGE listener. Verified HTML import precedes
the final live proof under the original monotonic startup deadline. The final
generation, cancellation, process and view checks fence late readiness. Revoke
denies document/proof access immediately while retaining the listener and leases
through acknowledged view disposal and confirmed process-tree/pipe cleanup.
Unconfirmed cleanup quarantines those resources; an explicit retry creates a
new session, generation, tokens and listeners. No Note compatibility issue was
found in this proposed order. The existing index.html and admitted-assets mapping
is unchanged.

Main sent this bounded PASS directly to Next `w6D:p1` through Herdr on
2026-12-03. Independent review evidence is
`E:/MyNewProjects/Temp/qflistudio-note-contract-review-20261202/native-listener-review.md`,
SHA-256 `6e5a8925bfd34d25bb245bf7ac95010731875e191922b57391fdf0e5932b3c1a`.
This is source review only. The adopted authority at that December 3 review was
`2ceb001003b4185b01544242116bb7fb0d07e1e4`. Amendment 4 superseded that pin; the
current authority is amendment 5 `67b384e0be946af43796852ceb920f15ee0b5c42`.
HTTP/startup remain unfrozen. Neither later receipt changes that dated review's
source, evidence or authority.

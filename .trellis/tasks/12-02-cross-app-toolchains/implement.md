# Note cross-app preview implementation plan

The rollout prerequisite passed. Code and workflow changes use a feature branch and pull request. Run validation and packaging on GitHub-hosted runners.

## Phase 0: close dependencies before protocol code

1. Wait for Core's reviewed, green merged implementation SHA and read its public Note catalog, codec, receiver adapter, and generation interfaces.
2. Wait for Next's reviewed, green merged implementation SHA and working hosted Next-UID harness.
3. Completed: read and ACK Next revision 1 amendment 2 at `9e74ae678acf87573700161c38bc83e4aa09334f` (design blob `e791debc8f9518009ba3b412461cce8ca1244cae`). Apply its Android request grammar, canonical entry/lease rules and private snapshot lease. Preserve amendment 1's Note capability, Android preview handoff, OHOS receiver and release-record contracts. Any later wire or capability change requires another reviewed freeze receipt.
4. Consume the separate native-renderer feasibility result. Choose an implementation only if it satisfies the frozen process boundary and parity gates. Otherwise leave the feature blocked and unadvertised.

Apply each dependency at its own boundary. Independent wrapper/package work and Note-owned source adapters may proceed against the published amendments. Core integration needs the delivered green Core S3 SHA. Runtime acceptance needs the actual Next implementation, private snapshot lease, and green Next-UID harness pins.

## Phase 1: independent Android scaffolding

In the Note repository, add the separate android/toolchain Gradle root, minimal pure application module, exact extension identity, both ABI packaging configuration, manifest checks, and hosted static/package gates. Preserve android/app, the product ID, and the existing qflistudio-note-android-candidate artifact.

A capability skeleton may have empty actions and commands while dependencies are missing. It must validate under the frozen schema and must not advertise Note preview. A bounded request parser/error path can be scaffolded, but a driver that only returns unsupported_action is not feature completion. Do not upload a placeholder APK under the release-contract artifact name.

Independent scaffold acceptance: pull-request workflow configures only the extension root for this job; merged manifest is pure/non-launchable; package identity and both-ABI inventory gates are present; no profile claims availability. This phase can merge independently if all repository CI passes.

## Phase 2: renderer adapter and parity

Implement the Note renderer adapter against amendment 1 §10 as preserved by amendment 2. Reuse the Flutter-free MarkdownHtmlExporter closure with an explicit session-scoped resource mapping seam; preserve ordinary export behavior. Use the staged editor snapshot, frontmatter/fallback entry title, dark=false and canonical assets/ URLs. Define a fixed corpus from Note-supported syntax and resource cases. Run a hosted differential check against the Note reference renderer, including unsaved/empty input, nested relative images, sanitized HTML, anchors, bounded data images, missing images and rejected remote/custom/out-of-root references. Record visual-preview math differences separately from HTML-export parity.

If a standalone renderer backend is selected, build it as the single preview implementation for both the Android product preview and the extension. Package the same backend and byte-identical arm64-v8a/x86_64 runtime artifacts in each APK, and route the product preview through that backend's HTML instead of the Flutter-embedded renderer. Keep the Flutter editor/UI if needed. Reusing Dart sources or matching a Dart version is not proof. Record runtime source, build inputs and per-ABI hashes in both package inventories before advertising preview.

If semantics cannot be matched, record the unsupported subset and keep preview unavailable. Do not publish a partial capability as full Markdown preview.

## Phase 3: Core and Next Android integration

Pin Core's green SHA in Note's generated manifest/capability check. Implement the actual driver and renderer path for the frozen request/options/result contract. Parse JSON syntax independently from the capability document. Reject malformed syntax, duplicate decoded keys, unknown envelope/lease keys, and invalid protocol/sessionId/lease before correlation with empty stdout, one fixed stderr diagnostic ending LF (<=4096 UTF-8 bytes), and exit 2. Emit accepted after the structural envelope and lease validate but before semantic validation. Return correlated bad_request for missing/wrong-type semantic fields and invalid options. Preserve fractional/exponent number tokens and reject them for integer fields without coercion. Enforce canonical positive decimal-string lease versions and the canonical 240-byte UTF-8 entry path rules. No rejection path may produce action side effects.

Use Next's complete private per-run project snapshot as projectRoot/cwd. Verify snapshot completeness, relative dependency/package configuration confinement, unsaved editor capture, file/path/byte ceilings, SDK/assets separation, no-follow access, and lease retention through confirmed process and output-stream cleanup. The Note driver must not access the original workspace or provider path. Emit the actual html-document artifact before preview-ready and retain the driver until terminal cleanup. Add Android profile values only after the real action works. Keep commands {} and nestedPath=false.

Use Next's hosted integration harness to install Next and the separately signed extension, start the driver from Next's process, and assert the Next UID and extension native-library directory. Verify dependency loading, snapshot assets, input/output, actual rendered result, cancellation and cleanup on the required API 29+ and actual 16 KiB-page x86_64 coverage. The profile stays unavailable until every gate passes.

### Amendment 2 hosted cases and Note-local derived acceptance

Next revision 1 amendment 2 defines cases A37–A41. A42 is Note-local derived acceptance for the standalone-backend identity rule; it adds no Next contract case. Run all six on GitHub-hosted runners through the Note and Next workflows; do not use local parser, filesystem, build, or runtime checks.

- **A37 — Pre-accept rejection:** malformed JSON/Unicode, duplicate decoded keys at nested depths, unknown top-level/lease keys, invalid protocol/sessionId/lease, unsafe request file, and invalid lease version produce no stdout, one fixed <=4096-byte UTF-8 stderr diagnostic ending LF, exit 2, and zero action side effects. Unknown action-option keys remain semantic, not envelope failures.
- **A38 — Correlated semantic rejection:** after a valid structural envelope and closed lease, test missing/wrong-type action, entry, timeoutMs, stdinPresent, argv, and unknown action-option fields. Require accepted first, followed by correlated bad_request, with no side effects. Integer-only fields reject lexical `1000.5`, `1000.0`, and `1e3` after accepted; prove the parser preserves those number tokens without rounding, truncation, or string coercion. Keep capability-document no-floats tests separate.
- **A39 — Lease and entry grammar:** accept only positive canonical decimal-string `longVersionCode` matching `^[1-9][0-9]{0,18}$` and <= `9223372036854775807`. Reject zero, leading zero, signs, whitespace, decimal/exponent spellings, and overflow. Check entry path UTF-8 byte limits at 240/241 bytes and reject absolute/drive paths, colons, backslashes, controls, empty/`.`/`..` segments, links, and escapes. Verify path components include the filename.
- **A40 — Complete private snapshot lease:** capture unsaved and saved input plus all required relative assets, imports, local packages, and package configuration into a fresh per-run projectRoot/cwd. Test exact 32 MiB/4096-file/64-component limits and one-over failures, plus 240-byte path ceilings. SDK/runtime assets are separately inventoried and excluded from project snapshot totals. No network/package resolution or access to original workspace/provider paths is allowed. Race editor saves, watchers, cache refresh, later runs, cancellation, view detach, early terminal frames, and cleanup against a live run. Require immutable snapshot contents and retained snapshot/SDK leases until the supervisor confirms process and output-stream cleanup. A change or incomplete capture must fail, never truncate or run partial input. Confirm OHOS remains at its separate 256 KiB/64-file input ceiling.
- **A41 — Search-only ancestors:** under a non-root runner identity, open a valid final file through ancestors with search-only permissions (including `/data` and `/data/user`) without requiring directory listing. Continue rejecting symlinks, escapes, and invalid final ownership/mode. Where descriptor-bound outputs are supported, hash and report the same reserved regular descriptor.
- **A42 — Note-local derived acceptance: same standalone backend and runtime bytes:** when a standalone renderer is selected, run the product preview and the extension against one fixed corpus from the same staged snapshot and options. Compare rendered HTML, title, anchors, image bytes and placeholders. Extract `lib/<abi>` backend and runtime members from the product APK and the extension APK and require byte-identical arm64-v8a and x86_64 artifacts with matching recorded source/build-input hashes. Fail if the product preview uses a Flutter-embedded renderer instead of the shared backend, or if only Dart source/version identity matches.

## Phase 4: independent OHOS receiver integration

After the Core receiver framework is green and pinned, add a distinct exported receiver Ability and the Note-specific adapter. Generate synchronized resources from that exact Core source and verify bytes/provenance in CI. Preserve EntryAbility, its document handlers, and DocumentBridge's pending-document queue; add regression coverage for cold/warm external document opens alongside receiver dispatch.

Run hosted source/protocol checks and applicable OHOS acceptance through repository workflows. Advertise the OHOS profile only after the real renderer, receiver, grants, and final result pass the contract gates. Do not route receiver Wants through the existing document-open queue.

## Phase 5: release integration and closeout

Add the exact four-key androidToolchain entry to .github/release-artifacts.json and toolchain_candidate/toolchain_gate/toolchain_promote jobs in app-installers.yml. Keep the existing product package job and artifact unchanged. Use amendment 1 §13.2.1's closed schemas and actual contract/Core/Next pins. Set `contractSha` to `9e74ae678acf87573700161c38bc83e4aa09334f`. Bind the gate to a full reviewed Next reusable-workflow SHA with direct candidate upload outputs and matching run/attempt. Require authenticated package/API29/16KiB reports and signed gate receipt before promotion. Promote exactly the original APK/provenance/SHA256SUMS members under qfli-toolchain-note-android, then emit separate authenticated promotion evidence. Record API archive digests separately from APK/member hashes. If a standalone renderer is selected, include the shared-backend and same-ABI runtime identity evidence from A42 in the candidate package report. Central release signs the exact-source artifact outside this repository.

Before merge, require every PR workflow on the exact PR head to succeed. Merge only after the required PR checks are green. Then require the main workflows for the exact merge SHA to succeed and record commit SHAs, run IDs, job conclusions, Core/Next pins, and release evidence in Trellis. Do not treat a later documentation commit as covered by earlier runs.

After merge, leave main as the only branch, close the PR, and move any merged worktree or temporary repository copy to E:/MyNewProjects/Temp/ARecyclerBin/ using git worktree move for worktrees. Do not delete files or workspaces. Never recycle the user's active primary worktree.

## Deferred when prerequisites fail

A missing green Core S3 or Next implementation/Next-UID pin, a newly discovered contract conflict, or an infeasible renderer blocks the affected integration and release. The wire questions resolved by amendments 1 and 2 remain fixed. Keep unproved profiles unavailable and record exact missing proof. A rejected-action-only package does not satisfy this task's preview goal.

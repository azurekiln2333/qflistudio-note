# Note cross-app preview implementation plan

The rollout prerequisite passed. Code and workflow changes use a feature branch and pull request. Run validation and packaging on GitHub-hosted runners.

## Phase 0: close dependencies before protocol code

1. Wait for Core's reviewed, green merged implementation SHA and read its public Note catalog, codec, receiver adapter, and generation interfaces.
2. Wait for Next's reviewed, green merged implementation SHA and working hosted Next-UID harness.
3. Obtain Next/Core's written resolution of the Note language, source snapshot, base-directory, title/theme, and Android preview options/result conflicts. If it changes the frozen wire contract, obtain a new reviewed freeze receipt first.
4. Consume the separate native-renderer feasibility result. Choose an implementation only if it satisfies the frozen process boundary and parity gates. Otherwise leave the feature blocked and unadvertised.

Apply each dependency at its own boundary. Independent wrapper and package research can proceed immediately. Wire implementation needs the Note amendment. Core integration needs the delivered green Core SHA. Runtime acceptance needs the actual Next harness.

## Phase 1: independent Android scaffolding

In the Note repository, add the separate android/toolchain Gradle root, minimal pure application module, exact extension identity, both ABI packaging configuration, manifest checks, and hosted static/package gates. Preserve android/app, the product ID, and the existing qflistudio-note-android-candidate artifact.

A capability skeleton may have empty actions and commands while dependencies are missing. It must validate under the frozen schema and must not advertise Note preview. A bounded request parser/error path can be scaffolded, but a driver that only returns unsupported_action is not feature completion. Do not upload a placeholder APK under the release-contract artifact name.

Independent scaffold acceptance: pull-request workflow configures only the extension root for this job; merged manifest is pure/non-launchable; package identity and both-ABI inventory gates are present; no profile claims availability. This phase can merge independently if all repository CI passes.

## Phase 2: renderer adapter and parity

After the feasibility and wire decisions, implement the Note renderer adapter in the owner-approved boundary. Reuse MarkdownHtmlExporter only if its source snapshot, base directory, resource handling, and output map to the resolved protocol without loading Flutter/Dex into Next. Define a fixed corpus from Note-supported syntax and resource cases. Run a hosted differential check against the Note reference renderer, including sanitized HTML, anchors, local and data images, missing images, and rejected remote/custom schemes.

If semantics cannot be matched, record the unsupported subset and keep preview unavailable. Do not publish a partial capability as full Markdown preview.

## Phase 3: Core and Next Android integration

Pin Core's green SHA in Note's generated manifest/capability check. Implement the actual driver and renderer path for the resolved request/options/result contract. Add Android profile values only after the real action works. Keep commands and nestedPath empty.

Use Next's hosted integration harness to install Next and the separately signed extension, start the driver from Next's process, and assert the Next UID and extension native-library directory. Verify dependency loading, snapshot assets, input/output, actual rendered result, cancellation and cleanup on the required API 29+ and actual 16 KiB-page x86_64 coverage. The profile stays unavailable until every gate passes.

## Phase 4: independent OHOS receiver integration

After the Core receiver framework is green and pinned, add a distinct exported receiver Ability and the Note-specific adapter. Generate synchronized resources from that exact Core source and verify bytes/provenance in CI. Preserve EntryAbility, its document handlers, and DocumentBridge's pending-document queue; add regression coverage for cold/warm external document opens alongside receiver dispatch.

Run hosted source/protocol checks and applicable OHOS acceptance through repository workflows. Advertise the OHOS profile only after the real renderer, receiver, grants, and final result pass the contract gates. Do not route receiver Wants through the existing document-open queue.

## Phase 5: release integration and closeout

Add the exact four-key androidToolchain entry to .github/release-artifacts.json and a separate gated toolchain job in .github/workflows/app-installers.yml. Keep the existing product package job and artifact unchanged. Upload exactly one universal APK as qfli-toolchain-note-android only after all advertised-action and package gates pass. Record artifact ID/API digest separately from APK and member SHA-256 values. Central release signs the exact-source artifact outside this repository.

Before merge, require every PR workflow on the exact PR head to succeed. Merge only after the required PR checks are green. Then require the main workflows for the exact merge SHA to succeed and record commit SHAs, run IDs, job conclusions, Core/Next pins, and release evidence in Trellis. Do not treat a later documentation commit as covered by earlier runs.

After merge, leave main as the only branch, close the PR, and move any merged worktree or temporary repository copy to E:/MyNewProjects/Temp/ARecyclerBin/ using git worktree move for worktrees. Do not delete files or workspaces. Never recycle the user's active primary worktree.

## Deferred when prerequisites fail

A missing Core/Next green pin, unresolved contract conflict, or infeasible renderer blocks integration and release. Keep scaffolding clearly marked unavailable, add no unsupported capability, and record the exact missing decision or proof for handoff. A rejected-action-only package does not satisfy this task's preview goal.

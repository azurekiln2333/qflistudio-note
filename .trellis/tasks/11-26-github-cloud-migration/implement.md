# Implementation plan

## Phase A — planning and read-only audit

1. Record the confirmed public visibility, hosted OHOS runner approach, and package formats in the planning documents.
2. Audit current source, all refs, local and ignored outputs, Trellis files, signing fields, and target checkout. Do not run builds, tests, package resolution, or dependency installation.
3. Use shared core URL https://github.com/azurekiln2333/qflistudio-core.git and wave-approved immutable SHA 8e031313ffc8d531c5a6b4d131f721f35da04c86. The 2026-11-28 03:30 ruling requires one focused commit updating all four workflow pin surfaces, current pin documentation and the core consumer contract. Invoke required hosted preparation before pub/analyze/tests/build, verify actual resolved vendor roots and SDK identity, then gate and refresh target parity/ACK. Require passing CI at this core SHA before done.json. Do not substitute an unapproved revision.
4. Plan Windows Inno Setup EXE, Linux AppImage, macOS DMG, iOS IPA, Android APK/AAB, and OHOS HAP/App Pack. Plan standard GitHub-hosted runner disk cleanup before the first OHOS HAP build attempt. Report insufficient disk space as a blocker. Inventory signing requirements without reading or printing secret values. Mark platforms without signing keys for non-production candidate packages only.

## Phase B — sanitize and prepare

5. Prepare an inclusion/exclusion inventory. Preserve all intended Trellis tasks, specs, workflow machinery, workspace progress, and reviewed project skills. Exclude runtime sessions, developer-only identity, Python caches, SDK-local paths, build output, binaries, and secrets.
6. Back up the original ohos/build-profile.json5 outside Git before any sanitization. Preserve the uncommitted releaseKey configuration as user-local signing material. Keep the backup out of every repository. Verify the backup matches the original without printing its contents. Retain the backup without deletion. Replace the current OHOS signing configuration. Rewrite every affected source-history revision while preserving safe history. Scan the resulting source and history for secret values and local signing paths. Review all intended Trellis tasks, logs, and specs for tokens, passwords, device serial numbers, and other private data. Sanitize private data before publication. Keep the empty GitHub target empty until these gates pass.
7. Change both relative pubspec paths and affected live metadata to ../qflistudio-core and its vendor/re_editor. Preserve package imports. Use the immutable core SHA in cloud jobs; update only on coordinator notice.
8. Add cloud-validation.yml, native-artifacts.yml and app-installers.yml. Append the exact shared cloud-only policy to the root AGENTS.md outside the managed Trellis block. Preserve existing Trellis and controlled-Chinese rules. Set 3-day retention for diagnostics/intermediates and 14 days for candidate packages/native transport. Configure the chosen six formats, runner disk snapshots/cleanup, and non-production labels.

## Phase C — GitHub cloud verification

9. Add only the approved GitHub origin. Confirm public visibility. Reconfirm identity, refs, repository contents, workflow permissions, runners, and signing-secret availability.
10. Verify private backup, tree inclusion, all reachable history, branch dispositions, unchanged-path evidence, and clean status. Ensure commit messages have no Co-Authored-By or Generated with lines. On main, submit only D:/MyNewProjects/_orchestra/push/qflistudio-note.json with repo, full HEAD and per-path reasons for allowed exceptions. Never run git push. Check result SHA and independent GitHub main. On cloud failure, fix in source and repeat the gate.
11. Inspect logs, intermediate/final artifact inventories, package identity, signing status, and platform blockers. Report insufficient OHOS runner disk space through Herdr. Retain packages without signing keys only as non-production candidates. Report packaging constraints as blockers. Publish production installers only after their cloud checks and signing gates pass.
12. Reconcile failures through source/config changes, then validate in GitHub Actions. Do not substitute local execution.

## Phase D — parity, cleanup, and handoff

13. Verify both fetch and push URL sets in the E-drive checkout; keep only the canonical GitHub origin. Preserve unexpected files. Fetch main and use pull --ff-only; handle the verified unborn checkout without reset or force. Do not run any output-producing validation in the target.
14. Compare commit SHA, tree ID, tracked file hashes, branch/tag inventory, remote URL set, Trellis files, artifact exclusions, and clean working-tree status.
15. Inventory exact local generated paths. Current authorization is inventory-only. Keep existing outputs and preservation backups in place. Do not relocate or delete files without separate approval. Do not follow junctions into SDKs or shared workspaces. List every owner-reported WSL guest in the cleanup procedure and leave each untouched.
16. Send SHA/tree, clean statuses, remote URLs, workflow/run IDs, artifact names/signing status, rule locations, backup disposition, cleanup scope and remaining blockers to Herdr w6S:p1. Record its independent ACK. Preserve migrated.json and historical blocked-1.json. Append progress outside Git and write done.json only after final core-wave CI passes. Target remains held between confirmed publications; source owns all repairs and gate requests.

## Validation and safety gates

The 2026-11-27 18:50 CI-decoupled decision supersedes serial execution of Phases C
and D. After the gated push, run target parity, branch/cleanup disposition and
receiver ACK in parallel with hosted CI. Main writes external `migrated.json`
after those repository checks pass; pending run IDs are valid. One Pi watches CI.
The 22:50 ruling further requires `done.json` to follow the final core publication
and coordinated CORE_REF bump with passing CI. Source is the sole writer. Preserve
the accepted migration checkpoint while repairs proceed; do not recreate a current
blocked.json solely for the held core dependency.
Retry infrastructure-only failures once. Fix migration-caused failures now.
Only an immutable pre-migration GitHub baseline can justify a pre-existing-failure
follow-up. This repository had no published baseline at migration start.

- Do not run local Flutter builds, Flutter tests, Dart tests, native builds/tests, dependency generation, or artifact-producing checks.
- Static review may inspect YAML/JSON/JSON5, source paths, Git history, refs, manifests, ignore rules, hashes, and workflow definitions.
- Keep the named repository public.
- Verify the external backup of the original ohos/build-profile.json5 before any sanitization. Preserve its uncommitted releaseKey configuration. Keep the backup out of every repository. Retain the backup without deletion.
- Block every push until the Trellis task/log/spec privacy review passes. Block the first push until history sanitization, branch accounting, dependency revision, and the hosted-runner workflow plan pass review.
- Attempt OHOS on a standard GitHub-hosted runner after runner disk cleanup. Report insufficient disk space as a blocker.
- Do not purchase services. Do not create an organization. Do not move the repository.
- Do not delete shared WSL images or distributions from this task.
- Never call unsigned candidates production installers.

## Herdr work allocation

### Accepted checkpoint and final documentation publication

The 2026-11-29 checkpoint at `42f0a42c` passed independent receipt review.
Validation `46173467568` passed all three jobs.
Installer `46173644065` attempt 2 passed all 13 resulting jobs.
One infrastructure-only failed-jobs retry resolved the macOS SDK download failure.
Seven jobs executed again. Six successful results came from attempt 1.
All eight package hashes and artifact expiries match their producing evidence.
OHOS strict equality and both package formats passed in attempt 1.
Signing, device and production acceptance remain unverified.
Full parity and the actual receiver ACK for this checkpoint are complete.

The coordinator approved one final six-file Trellis documentation commit.
Main owns the report, PRD, implementation plan, task metadata and journal/index.
The existing reviewer must approve its frozen exact diff before commit.
Use the existing exact push gate and keep the source clean.
P5 alone checks exact-SHA duplicates and observes automatic validation.
P5 may dispatch one installer workflow for the newly published SHA if absent.
P3 owns independent parity. The receiver sends one actual changed-SHA ACK.
Require the new SHA's validation, all six package candidates and receipt review.
Do not attribute the earlier `42f0a42c` runs to that documentation commit.

Task metadata stays `in_progress` with final publication acceptance pending.
After all final checks pass, record closure in external CI and handoff receipts.
External `done.json` must name the final SHA and explain the frozen task status.
Do not make another evidence-only commit or move the task into the archive.
Any actual final-SHA failure remains a blocker requiring its normal resolution.
All previous receipts, private backups and inventory-only cleanup holds remain.

### Earlier repair assignments

The earlier 31a837be follow-up used these disjoint assignments:

- p3 owns independent parity and external receipt updates.
- p4 completed the Android review. The existing native reviewer checks the helper.
- p5 alone monitors hosted CI and dispatches after exact-SHA duplicate checks.
- p6 completed bounded OHOS diagnosis, then stopped at a provider turn limit.
- Main owns the helper correction after the explicit writer transfer.
- The existing independent native reviewer checks the frozen helper and docs.
- Main owns durable evidence, specs, integration, commits and the push gate.

The exact 31a837be receiver ACK is accepted. Later source edits are separate.
The target remains held until the next confirmed publication.
Validation 46162019642 passed. Installer 46163220402 passed five platforms.
OHOS diagnostics show the independent stripped-stage bytes match the HAP member.
The module is an earlier input with a different hash.
The bounded repair selects the exact packaging-stage file and keeps equality fatal.
New-SHA hosted HAP and App Pack acceptance remain required.

Historical assertion/native repair assignments:

- p3 owns product source repairs for Windows file URI conversion, encoded network-path rejection and recent-entry display. Preserve every existing assertion.
- p4 owns Android Gradle/plugin configuration, native-artifacts.yml Linux prerequisites and prepare_native.py. Use documented compatible versions without bypass flags.
- p6 owns macOS Podfile, justified iOS settings or hosted diagnostics, and build_native.py. Coordinate native preparation with p4. Do not invent signing identities.
- p5 owns hosted monitoring and read-only failure evidence. Dispatch only after a new confirmed publication.
- Main owns planning/spec/evidence integration, static review, commits, the source push gate and target parity/ACK coordination. All source owners preserve originals externally before edits.

Completed migration assignments:

- p3: source preservation, privacy findings and original-to-sanitized map in isolation; no concurrent branch/index rewrites.
- p4: portable Trellis allowlist, inventory, repository cloud policy and old-directory cleanup procedure.
- p5: hosted validation, native and Flutter artifact contracts, desktop/Android/Apple package workflow.
- p6: isolated OHOS hosted build implementation and core path/pin changes; coordinate interfaces with p5.
- w5Z:p1 owns integration and acceptance. Review one SHA before each external gate request. Use separate file ownership, ASCII English, and no local builds, tests, analyzers, dependency installs, or artifact downloads.

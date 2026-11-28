# QFLINote GitHub migration and cloud-only delivery

## Goal

Publish a safe, complete and reproducible QFLINote repository, run all validation in GitHub Actions, compare the clean E-drive checkout to GitHub, and leave an evidence-backed handoff.

## Original baseline before publication

- Source: D:/MyNewProjects/qfli_note. Target: E:/MyNewProjects/QFLIProjects/qflistudio-note. Canonical remote: https://github.com/azurekiln2333/qflistudio-note.git.
- The repository is public and empty. The target checkout has an unborn main tracking the canonical GitHub origin. Both target fetch and push URLs point only to that origin.
- Source main is 759ed709f7d927e484efd17c178b26f58b278b30. It has 38 commits, one worktree, no tags, no other local branches, and no remote. The external GitHub repository currently advertises no branches or tags.
- The tracked history and current modified OHOS profile contain signing values and local paths. The exact working profile was copied before sanitization to D:/MyNewProjects/_migration-backup/qflistudio-note-20261127/source/ohos/build-profile.json5. SHA-256 equality was verified without printing values. The original unpublished main was preserved and verified in original-unpublished-main.bundle under the same external backup root.
- The repository has no GitHub Actions workflows. The existing pubspec dependency and override use the old sibling directory name ../qfli_studio_core. The canonical sibling checkout name is qflistudio-core.
- Portable Trellis content is incomplete in Git. The source has 19 specs, active and archived tasks, workflow/config/scripts, workspace records, agent definitions, and 46 project skill files. Review each candidate before publication.
- The old-output inventory and owner-reported WSL limits are recorded in research/cleanup-procedure.md and audit.md. No old output or WSL guest has been deleted.

## Confirmed decisions

1. Keep the GitHub repository public. Review every proposed public tree and reachable revision for credentials, passwords, device serial numbers, personal information, private paths, and unreviewed records before each push.
2. Use standard GitHub-hosted runners for the first OHOS HAP attempt. Record runner space, remove only unused preinstalled tools, measure again, and report insufficient capacity. Do not purchase services, create an organization, or move the repository.
3. Package Windows as Inno Setup EXE, Linux as AppImage, macOS as DMG, iOS as IPA, Android as APK/AAB, and OHOS as HAP/App Pack. Missing signing keys permit only accurately labeled non-production candidates.

## Requirements

1. Preserve QFLINote source, safe unpublished history, assets, every reviewed portable active and archived Trellis task, all 19 specs, project workflows/config/scripts/agent definitions, version metadata, project-owned skills, and intended workspace index/journal entries. Exclude developer identity, current task pointers, session/runtime state, local agent transcripts, caches, private records, and generated output from the public tree.
2. Keep the exact signing profile and original history outside every repository. Remove OHOS signing values and local signing paths from the working tree and every unpublished commit before the first push. Record old/new commit mappings and compare unaffected paths. Keep release secrets in GitHub Secrets and create runner-only signing configuration.
3. Use a narrow Trellis allowlist. Review every included task, research record, spec, journal entry and skill file for private or generated data. Redact private content while preserving useful progress. Do not force-add the entire Trellis directory.
4. Account for each local and remote branch in research/branch-disposition.md. Keep main as the integration branch. Do not force-push, delete remote refs, or publish backup refs. Keep commit messages free of Co-Authored-By and Generated with trailers.
5. Add only the canonical GitHub URL as origin. Submit every push using D:/MyNewProjects/_orchestra/push/qflistudio-note.json with the full commit and reasons for gate exceptions. Never run git push. Verify each gate result against GitHub main.
6. Add GitHub workflows for cloud validation, native artifact production and six-platform installers. Check out core at ../qflistudio-core with wave-approved revision 8e031313ffc8d531c5a6b4d131f721f35da04c86, released by the 2026-11-28 03:30 ruling. Preserve package/import identifier qfli_studio_core. Final delivery requires passing CI at this published core SHA, including its required hosted Flutter preparation and resolved vendor dependencies.
7. Pin compatible official Flutter and OHOS Flutter revisions, DevEco/HarmonyOS tools, SDK/API, JDK, Node and ohpm. Record runner disk capacity before and after job-local cleanup. Fail clearly if the standard runner cannot build OHOS.
8. Retain diagnostic and Flutter/native intermediate artifacts for 3 days. Retain candidate packages and required native transport payloads for 14 days. Do not upload SDK caches. Keep candidate status separate from signed production release status.
9. Copy the shared cloud-only AGENTS.md policy verbatim from E:/MyNewProjects/QFLIProjects/AGENTS.md into the repository root outside the existing Trellis-managed block. Preserve the current Trellis and controlled-Chinese rules. Direct agents to the repository's named workflows.
10. Fetch the accepted GitHub main into the existing target checkout using pull --ff-only. Check both fetch and push URL sets. Preserve unexpected files. Do not run output-producing commands in the target. Compare source, GitHub and target HEAD, tree IDs, tracked contents, durable Trellis inventory, ignore behavior, remotes, branches and clean statuses.
11. Record exact QFLINote output paths and a safe preservation/cleanup procedure. Preserve individually reviewed and owned generated/private items in the dated external backup without deleting them. This task may inventory and document only. Do not alter local outputs or start, mount, unregister, delete or clean any WSL distribution or VHD.
12. Send the evidence-backed handoff to target Codex w6S:p1 through Herdr. Require its independently observed SHA, tree and clean-status acknowledgement before marking handoff complete.
13. Keep source w5Z:p1 as the sole writer and gate owner during repairs. Target w6S:p1 stays held and only fast-forwards after a confirmed gate PASS. Preserve every existing assertion. Apply the approved core wave after the reviewed assertion/native repair checkpoint, and triage its actual hosted results before final acceptance.

## Accepted migration checkpoint and final delivery

GitHub, source and target were independently matched at
`bcd7c879d32ac95327f069b5d6fac5932c76765d`, tree
`39170ce38fe662618d177b4a0c0f90af47758f7e`: 588 tracked files, 204 portable
Trellis/skill files, clean worktrees and receiver ACK. This remains a historical
checkpoint while authorized source repairs are in progress. Refresh parity and
ACK after each new gated publication.

The 22:50 ruling supersedes the earlier rule permitting final completion on the
old core pin. Preserve `migrated.json` and the renamed `blocked-1.json` evidence.
Write `done.json` only after the core wave and passing final-SHA CI. Pending core
delivery does not revoke the accepted migration checkpoint.

## Acceptance criteria

The checked criteria below describe the independently verified checkpoint on
2026-11-29 at `42f0a42c02a5791413ab62eda7a4efc119ba6220`.
Validation `46173467568` passed. Installer `46173644065` attempt 2 passed.
Its 13 successful results contain seven new executions and six carried results.
The final receipt binds all eight files to their actual producing attempts.
See `research/ci-repair-round2.md` for hashes, signing limits and receiver evidence.

- [x] Public visibility, standard hosted OHOS first attempt, selected package formats, exact signing backup, and original-history bundle are recorded.
- [x] The reviewed public tree and every published revision contain no credentials, signing values, private paths, device identifiers, private records, build outputs or caches.
- [x] All intended source and portable Trellis progress are present in GitHub. Runtime/local metadata and generated data are excluded.
- [x] Every branch has a disposition. Published main is the reviewed source main, and all commits satisfy trailer rules.
- [x] Only the canonical GitHub remote is configured in source and target. Each publication has a successful external gate result and matching GitHub main.
- [x] Three GitHub workflows cover cloud validation, native intermediates and all six candidate installer formats. Runs record results, artifact names, retention, and signing state.
- [x] OHOS runner cleanup records free space before and after. Capacity failure is explicit and causes no paid/account change.
- [x] A fresh clone resolves the pinned shared core from the qflistudio-core sibling path and retains package name qfli_studio_core.
- [x] Root AGENTS.md carries the shared cloud-only policy and preserves existing project instructions.
- [x] Source, published and target HEAD/tree/content match. Source and target working trees are clean, and the target Codex acknowledgement is recorded.
- [x] The old-output procedure lists exact paths and shared WSL boundaries. This migration deletes no local output or WSL data.
- [x] No local build, test, analyze, dependency-install, simulator, or artifact-download command runs.

### Final documentation publication acceptance

- [ ] The final documentation commit passes its exact publication gate.
- [ ] Its own cloud validation and six-platform installer evidence pass review.
- [ ] Its own source/target parity and actual receiver ACK are complete.
- [ ] External `done.json` records that final SHA and independent receipt approval.

These final conditions remain pending in the committed task metadata.
The coordinator approved external closure after they pass.
Keep the task directory and tracked `in_progress` status at the validated commit.
The external completion record must explain this intentional frozen status.
Do not make another evidence-only commit or archive move after final validation.
Candidate success never establishes production signing or device acceptance.

## Out of scope

- Editing or pushing any sibling repository.
- Binding remotes other than the canonical GitHub repository.
- Running build, test, analysis, dependency installation, simulator or artifact download locally.
- Deleting local files, unregistering WSL distributions, deleting VHDs, or removing shared workspace data.
- Purchasing compute, creating an organization, or transferring the repository.
- Publishing unsigned candidates as production installers.

## Technical decisions

- Use .github/workflows/cloud-validation.yml, native-artifacts.yml, and app-installers.yml as the named cloud entry points. The root AGENTS.md must reference those exact paths.
- Use the 3-day/14-day artifact tiers from the reviewed sibling practice. Treat that research as a dated comparison, not a universal product-line rule.
- Do not copy sibling signing exceptions, identity/session files, or pane-status records into this public repository.
- Preserve owner-reported qflistudio and qfli-java WSL evidence in audit.md. The QFLINote workspace owns no identified WSL distribution.
- User authorization permits task.py start as soon as these planning documents and both context manifests validate.

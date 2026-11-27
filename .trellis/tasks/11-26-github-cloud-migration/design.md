# Design

## Boundaries

This task owns QFLINote under D:/MyNewProjects/qfli_note and its corresponding E-drive checkout under E:/MyNewProjects/QFLIProjects/qflistudio-note. Coordinate shared-core information and product-line cleanup through Herdr. Do not edit sibling repositories from this task. The SQL workspace owns the parent-level convenience policy. QFLINote still needs its own versioned AGENTS.md for standalone clones.

## Source and Trellis migration

1. Capture the old checkout's tracked tree, commit graph, refs, ignored output inventory, and durable Trellis inventory without running build or test commands.
2. Preserve all product-owned progress needed by a fresh clone: all active task folders and artifacts, archived task artifacts if present, all 19 reviewed spec files, workspace index and intended journal records, workflow.md, config.yaml, scripts, agent role definitions, .trellis/.gitignore, version/update metadata, and project-owned .agents/skills. Review each inclusion for private data.
3. Exclude local developer identity files, current-task pointers, runtime sessions, local agent logs, Python caches, tool installations, SDK-local property files, ignored build outputs, native intermediates, binaries, and generated test output. Keep the .trellis runtime ignore rules.
4. Before sanitizing, preserve the current ohos/build-profile.json5 at D:/MyNewProjects/_migration-backup/qflistudio-note-20261127/source/ohos/build-profile.json5. Verify equality by hash without displaying values. Preserve the original unpublished history as an external Git bundle under the dated backup directory. Rewrite affected history before the first push, keep safe history, record old-to-new mappings, and compare all unaffected paths. Keep credentials in GitHub Secrets and generate runner-only configuration.
5. Review all local and GitHub remote refs. Record one disposition for every branch in research/branch-disposition.md. Do not force-push, delete remote branches, or push backup refs.
6. Keep the repository public and add only its GitHub URL as origin. Require a public-content review before every push. Review source history and all intended Trellis tasks, research, specs, journals, and allowlisted files for credentials, passwords, device serials, personal information, private paths, and generated content. Push only through the external orchestra gate after all privacy, history, branch and Trellis checks pass. Record SHA and tree ID.

## Shared-core dependency

The package/import name remains `qfli_studio_core`. The sibling directory is `qflistudio-core`. The canonical remote is https://github.com/azurekiln2333/qflistudio-core.git, with `main` as its default branch. The 2026-11-28 03:30 wave approves immutable revision `8e031313ffc8d531c5a6b4d131f721f35da04c86`, following the gate PASS confirmed by the second-wave ruling. In Actions, check out both repositories side by side under `QFLIProjects/qflistudio-note` and `QFLIProjects/qflistudio-core`. Invoke the core-owned preparation helper after verifying the selected Flutter SDK and before dependency resolution or compilation. Official Flutter uses `--flavor official`; the OHOS fork uses `--flavor ohos` and preserves its native view. Verify resolved core, re_editor, xterm and Flutter roots after pub and retain lock/config hashes. Core directly declares vendored xterm; preserve Note's existing re_editor override without adding an xterm override. Final acceptance requires hosted CI on this pin. Do not inspect or edit the sibling local repository or change its pin independently.

## Cloud workflows

- Use GitHub Actions for source checks, Flutter tests, native checks, platform builds, intermediate retention, installer packaging, and release publication. Do not execute local builds or tests.
- Separate fast pull-request checks from on-demand/release builds. Limit release privileges to protected refs, set minimal workflow permissions, and never print signing values.
- Build Android on Linux, Windows on Windows, macOS/iOS on macOS, and Linux on Linux. Package Windows with Inno Setup EXE. Package Linux as AppImage. Package macOS as DMG. Package iOS as IPA. Package Android as APK/AAB. Package OHOS as HAP/App Pack. Do not label raw build directories as installers.
- The project uses a HarmonyOS Flutter fork and DevEco/HarmonyOS command-line tools. Pin the fork, tool versions, SDK/API level, JDK, Node, and ohpm inputs. Use a standard GitHub-hosted runner for the first OHOS attempt. Reclaim runner disk space before attempting the HAP build. Report insufficient disk space as a blocker.
- Separate Flutter/native intermediate artifacts, candidate installers, and caches. Retain diagnostic and build intermediates for 3 days. Retain candidate packages and required native transport payloads for 14 days. Do not upload SDK caches. Protect production release publication separately.
- Use GitHub Secrets for OHOS, Android, Apple, Windows, and other signing values. Missing secrets or platform accounts block signed publication. Produce only non-production candidate packages on platforms without signing keys. Preserve the selected package format where tooling permits. Report packaging constraints as blockers. Do not present a raw build directory as a completed package.

## Runner constraint

The GitHub owner is a personal user account. The repository has no registered Actions runners. The existing capacity review records 14 GB storage for standard hosted Linux runners. The same review records a 100 GB minimum in the HarmonyOS command-line guide. Treat this mismatch as a build risk. The user selected a standard GitHub-hosted runner for the first OHOS attempt. Reclaim runner disk space before tool installation and the HAP build. Record available space before and after cleanup. Keep the cleanup scoped to the disposable runner. Report insufficient space as a blocker through Herdr. Do not claim the hosted runner meets the documented minimum. Do not purchase services. Do not create an organization. Do not move the repository.

## Target workspace and handoff

The source coordinator remains the sole writer and gate owner under the 22:50
ruling. Target Codex only receives a confirmed publication through fast-forward
sync and independently checks parity. It must not edit, commit, push or run the
gate. Source repairs cover the three failing assertions and native configuration;
existing assertions remain intact. A completed migration checkpoint and pending
final cloud acceptance are separate states.

Include the parent AGENTS.md cloud policy verbatim outside the existing managed block in repository-root AGENTS.md. Preserve the existing writing and Trellis rules. Document the repository-specific workflow names separately.

Submit the reviewed full SHA and narrowly justified exceptions only through the external orchestra gate. Wait for a matching success result and independently verify GitHub main. No direct pushes. Use pull --ff-only after checking both target remote URLs, the branch, and unexpected files. Compare SHA, tree and tracked file contents without generating files in the target. Check that both worktrees are clean. Send the evidence and remaining blockers to w6S:p1 through Herdr. Require its independently observed SHA, tree and clean-status ACK before claiming handoff.

## Cleanup

See audit.md for the owner-reported three qflistudio guests and the separate qfli-java-build guest. Neither report authorizes removal. Keep all guests, VHDs and sibling workspaces untouched. List exact QFLINote-generated paths and distinguish portable source/assets from generated outputs. Only relocate reviewed, unambiguously owned items to the designated external backup; verify contents, never delete them or overwrite an existing backup. Preserve private originals and document later cleanup separately.

## Sibling-practice alignment

The sibling comparison is a snapshot, not a product-line mandate. Keep QFLINote's approved history cleanup and signing decisions. Adopt narrow Trellis allowlists, 3-day diagnostic/intermediate retention, 14-day candidate-package retention, runner-space telemetry, clear candidate-versus-production signing states, and an independent receiver acknowledgement. Do not copy another repository's signing exception or identity/session files.

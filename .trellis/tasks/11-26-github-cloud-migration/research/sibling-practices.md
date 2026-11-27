# QFLI sibling migration-practice comparison

Snapshot reviewed: 2026-11-27. Evidence came from read-only GitHub API queries for public repositories and workflows. No sibling local repository was opened. This summary keeps only practices needed by QFLINote. The unredacted coordination transcript is preserved outside Git at the dated migration backup root.

## Decisions are repository-specific

Sibling repositories do not use one history-cleaning rule. The JSON migration reports rewriting affected OHOS configuration commits and keeping the original history only in a private external backup. The C++ project documents a different, owner-approved treatment of encrypted DevEco configuration. That exception does not apply to QFLINote. QFLINote must remove signing material and machine paths from the worktree and every unpublished revision. Preserve the original history bundle and signing profile outside all repositories. Keep a commit map and compare paths outside the remediation set.

## Trellis inclusion and exclusion

The C++ project uses a reviewed allowlist for portable agents, skills, commands, hooks, workflow, scripts, config, tasks, research, specs and journals. It excludes identity, session state, caches, local settings and secrets. Other public siblings still vary: some ignore Trellis scripts, config, metadata or research; another snapshot included developer/session records. These are examples, not safe defaults.

QFLINote should include reviewed durable tasks and their research, all 19 specs, workflow/config/scripts, agent role definitions, version metadata, project-owned skills and intended journal/index records. Review public research and logs for device identifiers, credentials, personal information and local paths. Exclude developer identity, task pointers, runtime sessions, agent transcripts, caches and unreviewed private records. Use narrow allowlist rules rather than force-adding the whole Trellis tree.

## Repository instructions

The C++ public policy says builds, tests and lint run on GitHub-hosted runners, while local work remains source editing and read-only text/Git inspection. The JSON policy explicitly prohibits local build, test, analyze, dependency and SDK installation commands. QFLINote follows the exact shared policy from E:/MyNewProjects/QFLIProjects/AGENTS.md in a repository-owned root AGENTS.md, while retaining its Trellis block and controlled-Chinese requirements. Fresh clones must see the cloud-only policy.

## Flutter, OHOS runner and cleanup

Public sibling workflows use both official Flutter and OHOS Flutter forks. Forks, tool archives, SDK/API levels, JDK and Node/ohpm inputs are pinned. Different projects have different Flutter commits, so do not infer one product-line version. Core's confirmed OHOS Flutter input is 3.41.10-ohos-1.0.1 at adaf911c35c9136a7d18fc424d714c9ec7724e60; other application repos use different reviewed inputs. Validate a compatible QFLINote input in GitHub.

Some jobs report disk space or remove download staging. This does not establish a common full-runner cleanup. QFLINote should record runner space before and after removing only unused preinstalled tools, retain required pinned inputs, and fail clearly when the standard hosted runner has insufficient capacity. Do not claim cleanup meets the HarmonyOS guide's 100 GB recommendation.

The standard hosted Linux runner snapshot is 14 GB. The HarmonyOS command-line guide reviewed by the capacity report recommends at least 100 GB. User decision is to try the standard runner first, then report a capacity blocker. Do not buy compute, create an organization or move the repository.

## Artifact retention and signing

Sibling workflows use different retention values: examples include 3 days for diagnostics/intermediates, 7 days for selected logs, 14 days for candidate transport packages, and 30 days for some final application packages. The core check omits explicit retention. No single existing default is reliable.

QFLINote adopts 3 days for diagnostics and Flutter/native intermediates and 14 days for candidate packages and required native transport payloads. Do not upload SDK caches. Keep candidate-package status distinct from production release status. Missing signing credentials block signed production publication for the affected platform, not a package that can be safely emitted as a non-production candidate. A raw output directory is not an installer.

## Handoff

The sibling handoff design requests source and target identities, immutable source/target revisions, tree IDs, comparison evidence, workflow run results, artifact digests and retention, signing state, backup disposition, cleanup boundaries and remaining blockers. The receiver must independently confirm the expected SHA, tree and clean status. QFLINote adopts this acknowledgement gate for target Codex w6S:p1.

## QFLINote plan changes

- Keep the confirmed public-repository decision and clean all OHOS signing history.
- Preserve the exact modified signing profile and original Git history outside Git.
- Use narrow Trellis allowlists and exclude local identity/session state.
- Append the shared cloud-only policy to the repository root instructions.
- Use the provisional immutable core pin and rename both path references to ../qflistudio-core without changing the Dart package identifier.
- Record runner disk space and use 3-day/14-day artifact retention.
- Separate candidate package and signed production gates.
- Require a target Codex acknowledgement before calling parity handoff complete.
- Keep local output and shared WSL cleanup in inventory-only hold. This migration does not delete them.

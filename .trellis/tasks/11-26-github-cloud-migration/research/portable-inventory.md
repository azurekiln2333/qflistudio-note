# Portable Trellis inclusion and privacy inventory

Snapshot: 2026-11-27. Scope: QFLINote source checkout. Static text/Git inspection
only. No builds, tests, analyzers, lint, installs, artifact downloads, WSL actions,
Git index/ref changes, target edits or source deletions ran in this scope.

## Post-publication addendum

The reviewed `ci-triage-45997044708.md` records hosted analyzer evidence and the
one-line save-retry fix. Its exact allowlist entry raises the current portable
set to **204 files: 158 Trellis files and 46 shared-skill files**. The 203-file
counts below describe the initial published migration snapshot. History privacy
clearance is now documented by the final replacement graph in `privacy-history.md`.

## Inclusion contract

Root `.gitignore` exposes exactly 46 reviewed `.agents/skills/` Markdown files.
`.trellis/.gitignore` names each reviewed file, rather than allowing a whole task,
research, workspace or script tree. New files remain ignored until reviewed.
`git add -f` is not part of this migration. Ignore rules do not untrack files.
Main must remove the private originals from the index after replacement review.

| Portable category | Exact reviewed count | Disposition |
| --- | ---: | --- |
| Original backend/frontend/shared-guide specs | 19 | Preserve all. Main owns backend/index.md and the cloud-only addition. |
| New cloud-delivery spec | 1 | Explicitly approved by main; exact allowlist entry only. |
| Trellis Python source scripts | 28 | Preserve source only, not Python caches. |
| Platform-neutral role definitions | 2 | Preserve `agents/check.md` and `agents/implement.md`. |
| Workflow, config, ignore and version/update metadata | 5 | Preserve `workflow.md`, `config.yaml`, `.gitignore`, `.version` and `.template-hashes.json`. |
| Bootstrap task | 2 | PRD and neutral creator/assignee metadata. |
| Markdown editor suite task | 4 | Preserve planning state and both original empty context manifests. |
| Offline completeness task | 75 | Six task artifacts plus all 69 research/progress files. Preserve pending acceptance gates. |
| Privacy-history evidence | 1 | The initial P3 report is superseded for final clearance after discovery of a basename-only private signing identifier in historical native-audit content. P3 owns focused remediation and replacement graph evidence. |
| Later migration reports approved for exact inclusion | 4 | `ci-implementation.md`, `privacy-history.md`, `ohos-ci-implementation.md` and `final-review.md`. |
| Archived task files | 0 | Archive directory exists but contains no regular files. Do not invent archived progress. |
| Neutral workspace | 3 | Global index plus `project/index.md` and `project/journal-1.md`. All five sessions remain. |
| Project-owned shared skills | 46 | Preserve all 12 skills and their 34 reference files. |
| **Total portable Trellis and shared-skill files** | **203** | **157 under `.trellis/` plus 46 shared-skill files.** |

The previously reviewed `research/ci-implementation.md` increased the initial
199-file set to 200 files (154 Trellis and 46 shared-skill files). Main's exact
allowlist now includes that report and the three later reports named above. The
resulting expected count is 203. Main owns the exact allowlist lines and final
staging reconciliation.

The seven initially reviewed migration reports were `branch-disposition.md`,
`cleanup-procedure.md`, `cloud-runner-capacity.md`, `core-dependency.md`,
`initial-audit.md`, `portable-inventory.md` and `sibling-practices.md`. The
subsequent approved reports are `ci-implementation.md`, `privacy-history.md`,
`ohos-ci-implementation.md` and `final-review.md`. Do not infer permission to
include other files. In particular, `cloud-results.md` and `handoff.md` remain
excluded unless Main reviews and adds their exact paths.

The existing 116 tracked platform integration files remain unchanged and visible:
8 under `.codex/`, 56 under `.opencode/` and 52 under `.trae/`. Root ignore rules
do not exclude those project trees. They are outside the 203-file Trellis/shared-
skill count above.

## Exclusions and preservation

At the initial capture `.trellis/` contained 174 regular files: 151 durable
candidates, 19 Python cache files, three runtime session files and one local
identity file. Of the 151 durable candidates, two identity-named workspace files
are replaced by neutral copies. They remain in place and must stay outside the
public tree. These categories total **25 excluded original files**: 19 cache,
three runtime, one identity and two private-original workspace records.
Runtime counts can change during active sessions; exact-file allowlists keep
new runtime files excluded independently of the snapshot count.

Keep developer identity, current-task/session pointers, raw agent transcripts,
caches, SDK-local properties, credentials, signing files, device identifiers,
generated binaries, build output and private records ignored. Root rules cover
Gradle/CMake/OHOS/package caches, ephemeral platform files, signing containers,
local property files and candidate/native binary formats. Existing ignored output
stays in place. See `cleanup-procedure.md` for the nine exact output paths and
four owner-reported WSL holds. No cleanup is authorized.

Before redaction P4 copied 199 original portable/policy files into the dated
external backup's `portable-p4-originals/` subtree and verified every SHA-256.
The count covers 197 original durable Trellis/shared-skill files plus the root
ignore and AGENTS files. It excludes runtime state, identity and Python caches.
The exact old/new private-path mapping and original files remain outside Git in
`D:/MyNewProjects/_migration-backup/qflistudio-note-20261127/`.
No backup was overwritten. Main/P3 owns original Git-history preservation.

## Privacy-only transformations

- Replace personal creator/assignee fields in four task metadata files with
  `project`. Keep task status, dates, priorities, revision notes and open gates.
- Replace the private attachment location in the acceptance ledger with an
  explicit preservation marker. Keep every requirement and evidence statement.
- Replace only machine SDK/install/cache prefixes with portable tool roots:
  `<flutter-ohos-sdk>`, `<deveco-home>`, `<node-home>`, `<java-home>`,
  `<python-home>`, `<android-sdk>`, `<android-studio>`, `<gradle-user-home>` and
  `<pub-cache>`. Keep package coordinates, versions, source suffixes and hashes.
- Replace the private signing-file basename in the historical native audit with
  `<private-signing-basename>`. Preserve missing-signing and unsigned limitations.
- Replace checkout-absolute artifact paths with `<repo>/` plus the exact relative
  path. Preserve hashes, timing, terminal evidence and `FAILED_BUDGET` status.
- Preserve useful dates, model names, API/ABI evidence, acceptance flags, synthetic
  drive/UNC/URI fixtures and loopback test endpoints. No raw UDID or serial value
  was found in the current reviewed portable candidates. Field names and audit
  requirements are not device identifiers.
- Omit the public OpenHarmony test-password literal from progress prose. Retain
  installed-SDK provenance and audit-only-versus-production signing semantics.
  Gate handling of public constants in executable source belongs to main/P3.
- The initial P3 history report recorded zero findings under its original scan. Main later found a basename-only private signing identifier in historical native-audit content. P3 owns focused isolated remediation and new graph evidence. Treat the current graph as temporary, not finally cleared. P3 must replace or amend `research/privacy-history.md`. Keep supporting evidence external where practical.

The historical diagnostic and highlighting reviews both contained one concrete
package-cache root. Prefix-only `<pub-cache>` replacements preserve
`hosted/pub.dev/markdown-7.3.1/lib/src/` and the table-syntax source suffix.

## Workspace replacement and references

The two private identity-named index/journal files are preserved byte-for-byte in
the external backup and unchanged in the source checkout. Neutral replacements
are `.trellis/workspace/project/index.md` and
`.trellis/workspace/project/journal-1.md`. They retain all five dated sessions.
Only the author heading and one checkout-absolute package-config path change.
The original exact path mapping is held externally, not repeated publicly.

Cross-reference changes are confined to the global workspace index's two neutral
links, the initial migration audit's neutral workspace reference, the exact ignore
allowlist and this inventory. Main verifies normalized five-session parity before
untracking the private originals. P4 neither deletes nor untracks them.

## Cloud-only precedence and review limits

Root `AGENTS.md` retains the original Trellis block and controlled-Chinese rule.
It appends the shared workspace policy verbatim. It names
`.github/workflows/cloud-validation.yml`, `native-artifacts.yml` and
`app-installers.yml` as repository cloud entry points.

Historical plans, journals, specs, role prompts and skills contain local
Flutter/Dart/native/test/lint command examples. They remain dated technical
records, not execution permission. The root cloud-only policy takes precedence,
including for the controlled-Chinese lint command. Required future checks run on
GitHub-hosted runners. No historical pass is treated as current acceptance.

Current migration PRD/design/implementation files remain untouched by P4. Their
owner-approved source/target/orchestra/backup paths remain operational locations.
At the initial final check all 199 then-allowlisted files existed and were visible
without force-add. The 25 original excluded files matched ignore rules. No
allowlisted file exceeded 5 MB or matched a hard-gate binary/cache path. Six
edited JSON documents parsed as text. Neutral index/journal normalized comparison
matched the originals except for the approved heading/path substitutions.

The initial publication allowlist was Main-owned and yielded 203 expected files.
Reconcile the effective allowlist and visible files at final staging. This
inventory is not a claim that cloud CI passed, artifacts were accepted, target
parity completed, or cleanup occurred. Migration acceptance and CI acceptance
remain separate gates.

## Post-publication inventory update

Checkpoint `bcd7c879` added the exact allowlisted `ci-triage-45997044708.md`,
bringing the independently verified portable inventory to 204 files: 158 Trellis
and 46 skills. The current repair round adds only `ci-repair-round2.md`, giving an
expected 205 files after integration. Reconcile this count at staging and target
parity. Neighboring research files remain ignored unless separately reviewed.

The focused history correction described above is complete. Final baseline
`24928e9d0ba05b202956d5dc5c3fe0a73a81e357` preserves 38 commits and has zero
reported residuals across the 583 reviewed blob/path pairs. Published migration
commits descend from that corrected baseline. No further history rewrite is
authorized or needed for this source repair round.

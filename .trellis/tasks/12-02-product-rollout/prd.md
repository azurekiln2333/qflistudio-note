# QFLINote product rollout

## Authorization and scope

The user approved implementation on 2026-12-02. Source requirements:
qflistudio-next/.trellis/tasks/12-02-product-rollout/prd.md sections 0, 1, 2
and 5, including later PR, recycler and Pi recovery rules.

## Requirements

- Commit the collaboration rules and README policy in AGENTS.md.
- Review remaining Trellis 0.6.17 generated files before committing them.
- Audit defensive UI/l10n wording; preserve technical facts and actual errors.
- Keep release Android APK and unsigned OHOS HAP/App Pack production working.
- Publish the fixed central-signing contract in .github/release-artifacts.json.
- Add pull_request triggers to all build/test workflows with pinned inputs.
- Rewrite README.md in English, docs/README.zh-CN.md in Simplified Chinese and
  docs/README.zh-TW.md in Traditional Chinese: same facts/sections, 40–100 lines,
  displayed product name, user capabilities and app steps only.
- Preserve developer material in docs/development.md and use 中文-顺 writing.
- Preserve user-owned icon/ and unrelated work.

## Acceptance criteria

- Code/workflow changes use PRs; every PR workflow succeeds before merge.
- Manifest names actual workflow/artifact names and package identifiers.
- OHOS signingConfigs remains empty and no release signing key enters this repo.
- Each README has its own Conventional Commit without AI attribution.
- Hosted Chinese lint covers both new Chinese README paths.
- No open PRs or non-main branches remain. Archive obsolete work with remote tags.
- Temporary worktrees are detached and moved to ARecyclerBin, never deleted.
- All final main workflows succeed. Record exact SHAs and run IDs.

## Constraints

Run builds, tests, lint, analysis, installs and artifact handling only on hosted
GitHub runners. Local work is text/Git inspection and editing. Commit each
completed change and push it. Temporary material belongs under
E:/MyNewProjects/Temp/qflistudio-note-<purpose>-20261202. Never delete files.
Main owns Git mutations and CI; four Pi use newapi/gpt-6.1-sol/max with the
approved three-retry concurrency fallback.
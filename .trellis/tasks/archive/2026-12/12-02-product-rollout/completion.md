# Product rollout completion

## Accepted source and PR gate

PR #1: https://github.com/azurekiln2333/qflistudio-note/pull/1

Final PR head: `b8132d4e587c544dd75d83d5390acb53906ac9ab`.
All 23 checks succeeded before the merge. The merge commit is
`c47687b8364c9b5d525c7a5895cbc2c1546dfedf`, merged on
2026-12-02 at 04:08:45 UTC. A merge commit preserves the individual README
commits and the `docs/user-readmes` ancestry.

| Workflow | PR run | Successful jobs | Main run | Successful jobs |
| --- | --- | --- | --- | --- |
| Cloud validation | 46795081490 | 3/3 | 46807730512 | 3/3 |
| Native and Flutter artifacts | 46795081563 | 6/6 | 46808445848 | 6/6 |
| OHOS hosted candidate build | 46795081513 | 1/1 | 46808456484 | 1/1 |
| App installer candidates | 46795081641 | 13/13 | 46808497230 | 13/13 |

Every listed run concluded `success` in attempt 1. Main runs build the exact
merge commit above. PR runs report the head SHA, while their checkout builds
GitHub's synthetic merge revision `d50e3bc1146d322329386e9f0eddf87ec5365030`.
These identities are recorded separately. Hosted Cloud validation includes
the two Chinese README paths in `Check new Chinese CI documentation`.

The initial Chinese synonym failure was repaired in `54ba614`. Superseded runs
were cancelled after subsequent documentation corrections. The accepted four
PR runs and four main runs contain no failed or skipped job.

## Candidate delivery

`.github/release-artifacts.json` uses schema 1 and branch `main`. Android and
OHOS both identify `app-installers.yml`. Android applicationId and OHOS
bundleName both remain `com.azurekiln.qfli.note`.

Main installer run 46808497230 produced these manifest-matching artifacts.
GitHub returned `expired=false` for both at capture time.

| Candidate artifact | Artifact ID | Bytes | Archive SHA-256 | Expires (UTC) |
| --- | --- | --- | --- | --- |
| qflistudio-note-android-candidate | 15571552528 | 175963142 | 1005b12b706445087bb2ddf890f36077b56e960f60238057a7dc29f1d1027bf5 | 2026-12-16T04:47:16Z |
| qflistudio-note-ohos-candidate-ohos-arm64 | 15570715385 | 39767490 | 665457e2a5fbd936d8560c1ea2fcdbbab82f72269ac7134011e30e718b4d2801 | 2026-12-16T04:24:15Z |

The Android package job verifies the same-run release APK/AAB before uploading.
Installer run 46808497230 logs the release APK SHA-256 as
`84bb9fece3d02d75659248a4ae58b58449971f9eea9f332f5c8b8832e031e3a8`
(92845574 bytes), the HAP SHA-256 as
`b7f0c79f38701d4ff396dd73d3cf87cd8c2cf53a4762a419a12ad6a47a29ed2a`,
and the App Pack SHA-256 as
`611c26f3a72ab0ba9f47d977fc05c67f414d6b9c048d2b8f0a412e353e7849f2`.
Android metadata reports `candidate-debug-key`. OHOS logs report
`candidate-unsigned`; HAP and App Pack verification both succeed. The installer
summary job succeeds after the five platform package jobs and the OHOS job.
OHOS signing configuration remains empty. This change adds no release keys,
secrets or production signing configuration. Candidates retain their existing
signing status; device and production release acceptance are separate.

Direct main OHOS run 46808456484 provides independently attributable package
evidence at the same source SHA:

| Output | Bytes | SHA-256 |
| --- | --- | --- |
| qflistudio-note-ohos-ohos-arm64-c47687b8364c9b5d525c7a5895cbc2c1546dfedf.hap | 48591979 | 8a316345e084b30d81b410f1ab5718031c005aa66516af343d4c622acf3a3b8f |
| ohos-default-unsigned.app | 20545250 | e74416da2dff337bb998187cd81a997aea7c70c7633ee58f2145fae79549e431 |

The independent expected input is
`ohos/entry/build/default/intermediates/stripped_native_libs/default/arm64-v8a/libapp.so`.
The sole canonical HAP member is `libs/arm64-v8a/libapp.so`. Both actual digest
fields equal `02bd1da438dce4113390eba33de94d88b17d3d288a8e5d8583e730beb4ccb635`,
and both sizes are 16745392 bytes. The pre-packaging module hash remains
separate diagnostic evidence. The log confirms `assembleApp` and unsigned
output. No package or artifact was downloaded locally.

## README delivery

All three user READMEs have 60 lines and the title `QFLINote`. Their sections,
features, platforms, privacy statements and limits match. Developer build,
test, CI, signing and acceptance material is retained in `docs/development.md`.

| File | Original rollout commit | Latest correction |
| --- | --- | --- |
| README.md | 53336160dacdf81ccb45f39e69e2cb4471213ae6 | d4bfd0a38fa2a64aff9be63222f0b7f0d3cb883c |
| docs/README.zh-CN.md | 8a56a0962c48069464891e5c054c8f72ec83f811 | 0a9039d6b73b1043b36aad288bef7eeb619e77a7 |
| docs/README.zh-TW.md | edac1911e2c8e88c13d906ef1186db7e72ae35a1 | b8132d4e587c544dd75d83d5390acb53906ac9ab |
| docs/development.md | 7a5724bc54a5a0229af6d2c721c01eab68f9b8cb | same |

The final three corrections state that common TeX commands display as readable
symbols, full TeX typesetting is unsupported, and Mermaid remains source text.
The independent final delta review passed at the final PR head. The UI/l10n
audit required no product changes; real errors and tutorial facts remain.

## Branch and directory disposition

Both `docs/user-readmes` and `feat/product-rollout` passed ancestry checks
against main. Their local and remote branches were deleted after merge.
Remote heads contain only `main`; the local branch list contains `main`,
`origin/main` and the symbolic `origin/HEAD`. Open PR count is zero.
No obsolete unmerged branch required an `archive/` tag.

The README worktree was detached and moved with `git worktree move` from
`E:/MyNewProjects/Temp/qflistudio-note-readme-20261202` to
`E:/MyNewProjects/Temp/ARecyclerBin/qflistudio-note-readme-20261202`.
The PR text directory was moved to
`E:/MyNewProjects/Temp/ARecyclerBin/qflistudio-note-pr-20261202`.
The primary worktree remains at its existing path. User-owned `icon/` remains
untracked and untouched. No file cleanup or deletion was performed.

## Records and remaining sequence

The cloud-delivery specification records PR triggers, direct-event defaults,
release metadata and Chinese README lint. Reviewed generated Pi configuration
is tracked through eight exact allowlist entries; runtime data stays ignored.

This task is archived after the merge-source acceptance above. Archive and
journal changes affect only documentation and Trellis records. Their final main
SHA receives its own four hosted workflow runs. The final pane report and the
external `final-main.json` receipt identify that exact SHA and its run IDs,
avoiding a new bookkeeping commit solely to record its own validation.
External evidence is preserved under
`E:/MyNewProjects/Temp/ARecyclerBin/qflistudio-note-closeout-20261202` after
the final checks. The final receipt is created there at closeout.

Queued cross-app research is preserved in `research/queued-cross-app.md`.
Implementation waits for the explicit contract-freeze notice from next Main
`w6D:p1`. It is outside this completed rollout.

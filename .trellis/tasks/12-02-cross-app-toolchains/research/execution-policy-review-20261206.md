# Execution policy review — 2026-12-06

Owner: existing Pi execution agent. Owned paths: `AGENTS.md`, this file and the
single `/.trellis/.gitignore` allowlist line for this file.
No local build, test, analysis, lint or dependency installation was run. All
evidence below is static text inspection and Git metadata.

## Decision

`AGENTS.md` outside the Trellis managed block now names the prohibited actors
explicitly and finishes both temporary-path restrictions. No other wording changed.
The managed `<!-- TRELLIS:START -->` … `<!-- TRELLIS:END -->` block is untouched.

## Changed lines

`AGENTS.md` hunk 1 (`# QFLI product workspace rules`):

- Old line 27: `These rules apply to every agent and every repository under this directory.`
- New lines 27–28: names `main agents, every Pi, every subagent, and every
  repository under this directory` and states the prohibition binds each directly.
- Old line 30: `- Do not run local builds, tests, benchmarks, emulators, or native compilation.`
- New line 31: `- Do not run local builds, any tests, analysis, lint, benchmarks, emulators, or native compilation.`

`AGENTS.md` hunk 1 (validation source):

- Old line 35: `- Run validation through the repository's GitHub Actions workflows. Read results through GitHub API or log output.`
- New line 36: `- Run all validation through the repository's GitHub Actions workflows. Read results with gh or the Actions API.`

`AGENTS.md` hunk 2 (`## 协作规则`, temporary paths):

- Old line 68: 临时 worktree、仓库副本和临时文件只建在 `E:\MyNewProjects\Temp\<仓库>-<用途>-<YYYYMMDD>`。
- New line 69: same rule plus `不得放在仓库目录、`E:/MyNewProjects/QFLIProjects` 或 `E:/MyNewProjects`。`

Diffstat: 5 insertions, 4 deletions in `AGENTS.md`.

## Points already satisfied, preserved verbatim

Line numbers are the current post-edit `AGENTS.md`.

- `AGENTS.md:32` dependency/SDK installation and dependency restore prohibition
  already covers main agents, Pi and subagents through the widened scope sentence
  on lines 27–28, so its wording is unchanged.
- `AGENTS.md:71` `不在仓库和工作区目录放临时文件。不提交缓存、日志、下载产物和密钥。`
  already forbids temporary files inside the repository and workspace. Left as is.
- `AGENTS.md:72` `本机不跑构建、测试、分析和依赖安装。全部在 GitHub Actions 跑。gh 已登录，直接读 run 状态和日志。`
  already restricts local build, test, analysis and dependency installation and
  already routes validation to GitHub Actions with gh reads. Left as is.
- `AGENTS.md:73` `每次推送后修到 CI 全绿再汇报。` Left as is.
- `AGENTS.md:78` `CI 状态用 gh 读：`gh run list --branch main`。main 最新提交的全部工作流都要是 success。`
  already makes gh the reader. Left as is.
- The date stamp `-<YYYYMMDD>` and `Temp\<仓库>-<用途>-<YYYYMMDD>` pattern already
  matches `E:/MyNewProjects/Temp/qflistudio-note-<purpose>-20261206`.

## Consistency check

`.trellis/spec/backend/cloud-delivery.md:3-8` already states that root AGENTS.md
cloud-only policy overrides historical local validation examples and that builds,
tests, lint, analysis and dependency/SDK installation run only on GitHub-hosted
runners. It also notes the repo entry points. The policy wording above agrees with
it; the spec was read and not edited.

`.github/workflows/cloud-validation.yml` exists and stays the validation target:
analysis, lint, tests and source checks. Listed at `AGENTS.md:52`. No workflow or
script edit was needed, so the validation target is unchanged.

## Cloud validation target

This change is documentation-only. `AGENTS.md:75` allows it to go to main directly,
so a pull request is not required.

- Required: `.github/workflows/cloud-validation.yml` success for the exact main
  commit that lands this change, read with `gh run list --branch main` and
  `gh run view <run-id>`.
- A pull request with `gh pr checks <pr>` is mandatory only when the change touches
  code or workflows.

## Notes for main

- Commit exactly `AGENTS.md`, this file and the one
  `/.trellis/.gitignore` allowlist line. Do not stage untracked `icon/`.
- Main coordinates branch, PR, exact-head checks and merge; this agent performed
  no `git commit`, `git push`, branch switch or merge.

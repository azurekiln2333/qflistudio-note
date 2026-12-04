# PR 4 shell-UID probe closeout

PR 4 merged after all 27 checks in seven workflows succeeded at head
`1d57267c304817c29a53174e800c975451d2219f`. The main merge is
`55ea85186170609e6e1347247dc3f431bd3a0b8e`. The pre-merge receipt preserves
the observed PR head, checks and runs. Its OPEN state is historical.

All seven main workflows below completed successfully at that exact merge.
The Cloud run was triggered by push; the other six were dispatched.

| Workflow | Run ID | Conclusion |
| --- | --- | --- |
| Cloud validation | 47329086914 | success |
| Native and Flutter artifacts | 47329961746 | success |
| App installer candidates | 47329972093 | success |
| OHOS hosted candidate build | 47329983082 | success |
| Toolchain scaffold | 47329989887 | success |
| Note renderer backend process parity | 47330002697 | success |
| Note runtime probe + Android shell UID (draft) | 47330014110, attempt 2 | success |

The merged worktree was detached at the PR head and moved intact with
`git worktree move` to
`E:/MyNewProjects/Temp/ARecyclerBin/qflistudio-note-android-process-20261204`.
The local branch, remote-tracking ref and GitHub branch
`feat/note-android-process` are absent. The December 5 closeout inspection
checked the registered detached worktree, local refs and exact remote head.
The pre-merge receipt is preserved in
`E:/MyNewProjects/Temp/ARecyclerBin/qflistudio-note-pr4-closeout-20261204/pr-before-merge.json`.
No worktree or evidence file was deleted. The primary `icon/` is preserved.

These source and shell-UID results do not prove installed Note-UID or Next-UID
execution, product/extension runtime identity, OHOS grant lifetime or release
acceptance. The cross-app task remains in progress. These runs do not cover
later main commits. The subsequent documentation commit
`3048eaacad9e814e10c944b6dace176219758242` separately passed Cloud run
`47370171450`, three jobs, including 481 Flutter tests.

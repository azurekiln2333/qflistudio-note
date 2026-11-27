# Branch disposition before publication

Snapshot: 2026-11-27. Scope: QFLINote only. Recheck remote refs and URLs before
each publication gate. Main owns source refs/index and publication.

| Ref or scope | Evidence and disposition |
| --- | --- |
| Original unpublished main `759ed709f7d927e484efd17c178b26f58b278b30` | All 38 commits preserved in the private external bundle. Original signing history must never be published. |
| Superseded candidate `526e3a0d9dcb88a2abf60bb65e7cf23c9853ec81` | One signing stem survived in historical research. Final component review replaced it. No public ref may point to this candidate. |
| Final sanitized baseline `24928e9d0ba05b202956d5dc5c3fe0a73a81e357` | All 38 original commits mapped. Tree `c53381b99d39bd9180bf7b9820afaf1cf99ad929`. Independent privacy/component review passed. Main integrates current reviewed work as linear descendants. |
| GitHub heads and tags | No heads or tags advertised before first publication. No remote branch to merge. Gate pushes main only; never force-push or delete remote refs. |
| Other local refs/worktrees | Sole local branch main, no tags/stash/additional worktree. No other work requires merging. Private bundles/isolated refs remain external and are never pushed. |
| Target main | Clean unborn branch with no refs or independent commits. Fetch and pull --ff-only after the explicit published SHA. Receiver independently verifies parity. |

Source and target use only origin with canonical fetch and push URL
`https://github.com/azurekiln2333/qflistudio-note.git`. The published SHA/tree,
clean statuses and receiver ACK are recorded externally after the gate.

See privacy-history.md for the complete 38-pair mapping and preservation evidence.
Retained unreachable old objects/reflogs in the source are private local data.
Never copy the object store, mirror-push, push all refs or publish backup bundles.

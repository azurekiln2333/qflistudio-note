# Execution plan

- [x] Read global/repository rules, workflow and approved source PRD.
- [x] Verify model settings and audit UI/l10n.
- [x] Commit base collaboration rules; validation 46725609146 succeeded.
- [ ] Activate this approved task with curated context.
- [ ] Commit reviewed Trellis delta and remaining policies.
- [ ] Create rollout branch; dispatch workflow and manifest implementation.
- [ ] Rewrite user READMEs and preserve developer material, one commit per file.
- [ ] Review all changes, artifact metadata, translations and moved references.
- [ ] Open PR and inspect checks with gh; fix failures through follow-up commits.
- [ ] Merge after all PR workflows succeed.
- [ ] Detach/recycle worktrees and delete merged branches.
- [ ] Update cloud-delivery spec and durable completion records.
- [ ] Verify final main workflows, no open PRs and only main refs.

Main owns Git mutations and CI polling. Helper reports are static evidence.
Runtime conclusions require exact SHA, run ID and job results from gh.
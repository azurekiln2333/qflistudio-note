# Design

Preserve the existing six-platform packaging implementation, immutable core/SDK
pins, strict native-stage/package-member checksum equality and signing boundaries.
Add PR entry points to native, installer and OHOS workflows. Direct OHOS events
resolve absent reusable inputs to the same pinned defaults and event SHA.
The installer caller passes explicit inputs.

The release manifest identifies the installer workflow, where Android and OHOS
candidates coexist. It contains metadata only. Keep unsigned OHOS candidates and
debug-signed Android release APKs as inputs to the private signing repository.

Keep workflow changes on one feature branch. Main serializes Git mutations.
Pi p3 owns workflows, p4 owns release metadata, p6 reviews Trellis provenance
and branches. Pi p2 rewrites README files and docs/development.md in an isolated
authorized worktree. Integrate its separate file commits before PR validation.
Main owns task records, policy updates, outside references, review and merge.

The UI audit requires no product changes. Preserve real unavailable states,
conditional permission recovery and tutorial security facts.

Move old README developer information into docs/development.md without loss.
Link existing specs rather than copying their bodies. New READMEs have matching
user capabilities, platforms, privacy and limitations. Review translations and
validate Chinese on hosted CI.

Rollback uses follow-up commits or a revert PR. After merge, detach temporary
worktrees and move them to ARecyclerBin.
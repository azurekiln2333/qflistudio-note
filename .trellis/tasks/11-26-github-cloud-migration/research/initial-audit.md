# Initial QFLINote migration audit

Date: 2026-11-26
Scope: D:/MyNewProjects/qfli_note and its dedicated E-drive target only. Read-only audit; no builds, tests, pushes, merges, or cleanup ran.

## Git source state

- Source HEAD: 759ed709f7d927e484efd17c178b26f58b278b30 on main.
- The source has one local branch, no tags, and no remotes.
- The source has one modified OHOS signing configuration at ohos/build-profile.json5. Do not stage or publish this working copy unchanged.
- Historical OHOS build-profile.json5 content includes signing fields in commit fa97d11ab2. Sanitize every historical revision before publishing; do not print the stored values.
- Source .gitignore excludes Flutter/Dart caches, Flutter build directories, generated OHOS outputs, and local agent state. It also excludes some local Trellis files. Audit ignored and tracked inventories before selecting files.
- Current local generated output inventory: build (1.71 GB), .dart_tool (0.48 GB), ohos/build (0.09 GB), ohos/.hvigor (0.01 GB), ohos/oh_modules (less than 0.01 GB), android/.gradle (less than 0.01 GB), and .flutter-plugins-dependencies. Keep these off GitHub and in place. Cleanup is inventory-only and requires a separate preservation decision after parity.

## Trellis progress

- Existing progress includes active tasks 00-bootstrap-guidelines, 10-01-markdown-editor-suite, and 10-22-offline-note-completeness, plus frontend/backend specs and intended workspace journal/index records. Later static enumeration found the archive directory empty. The portable replacement records live under `.trellis/workspace/project/`.
- The source rule file .agents/skills/trellis-start/SKILL.md was ignored by the root .gitignore at this initial snapshot. The migration now uses exact reviewed allowlists. Do not force-add the whole tree.
- The current migration task is planning. Its prd.md, task.json, implement.jsonl, and check.jsonl are untracked at this point.
- Keep the user's intended project records. Exclude generated runtime state and machine secrets.

## GitHub and target state

- azurekiln2333 is a personal user account.
- azurekiln2333/qflistudio-note currently has public visibility and no commits, branches, or tags.
- E:/MyNewProjects/QFLIProjects/qflistudio-note contains only .git. Its origin is the intended GitHub repository; its main branch is unborn and has no local objects.
- E:/MyNewProjects/QFLIProjects contains a sibling named qflistudio-core. The source pubspec.yaml expects ../qfli_studio_core and ../qfli_studio_core/vendor/re_editor. Resolve the path with the shared-core owner before publishing.
- No .github/workflows or alternative CI pipeline exists in the source.
- No repository-level GitHub Actions secrets were listed.

## WSL and ownership boundary

The host lists shared distributions for the qflistudio terminal and qfli_java build workspaces. This QFLINote workspace has no identified WSL distribution. Their virtual disks belong to other workspaces. Do not remove or compact them from this task; coordinate with each owner through Herdr. The note-only generated outputs remain in place and ignored. The approved migration is inventory-only; parity alone does not authorize removal.

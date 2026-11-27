# Old-directory inventory and cleanup hold

Scope: the old QFLINote checkout only. Snapshot: 2026-11-27. This reviewer moved or deleted no paths. The target is source-only. Do not put generated files there.

| Old-checkout relative path | Regular files | Logical bytes | Nested reparse entries skipped |
| --- | ---: | ---: | ---: |
| `build/` | 4,149 | 1,830,716,278 | 0 |
| `.dart_tool/` | 151 | 518,441,360 | 0 |
| `ohos/build/` | 5 | 93,262,178 | 1 |
| `ohos/.hvigor/` | 29 | 8,299,585 | 0 |
| `ohos/oh_modules/` | 48 | 166,661 | 2 |
| `ohos/entry/build/` | 998 | 401,617,291 | 2 |
| `android/.gradle/` | 14 | 3,609,209 | 0 |
| `.flutter-plugins-dependencies` | 1 | 3,820 | 0 |
| `ohos/entry/libs/` | 2 | 30,426,976 | 0 |

The nine exact paths contain 2,886,543,358 logical bytes (2.69 GiB). This is not a disk-space recovery guarantee. Ignored files may be needed native inputs or historical evidence. Confirm the origin and cloud reproduction of the two native library files before classifying them as disposable.

## Latest inventory recheck

A read-only rescan found the same nine paths, file counts, logical byte totals, and nested reparse counts listed above. Each path has zero Git-tracked files. Representative files match the repository ignore rules. The `.flutter-plugins-dependencies` file is ignored directly. Enumeration did not follow reparse points. The two files under `ohos/entry/libs/` remain on hold pending provenance and cloud-reproduction evidence. No local item was moved or deleted.

## Preservation and cleanup procedure

1. Keep source and target workspaces separate. Preserve the modified OHOS profile and original commit bundle outside Git. Never move or delete those backups during cleanup.
2. Before any separately approved preservation copy, re-resolve both absolute paths. Confirm ownership. Check tracked files, worktrees, links, existing destinations, and concurrent writes. Classify each item. Mark HOLD when provenance or link handling is uncertain.
3. For separately approved preservation only, copy to `D:/MyNewProjects/_migration-backup/qflistudio-note-20261127/` with original relative paths. Do not move the source, overwrite an existing destination, or follow a reparse point. Record each regular file's relative path, length, and SHA-256 in an external manifest. Verify destination hashes and retain both copies. Do not traverse junctions into SDKs, sibling repositories, or shared caches. Do not remove unclassified local inputs.
4. This task authorizes inventory and instructions only. Before proposing later deletion, record matching source/GitHub/target SHA and tree, clean statuses, cloud output and signing evidence, target acknowledgement, backup disposition, and exact remaining paths. Keep the old checkout intact. No deletion is authorized.
5. QFLINote owns no identified WSL distribution. The qflistudio owner reported `ubuntu`, `al3-clean`, and `al3`. The Java owner reported `qfli-java-build`. Hold all four. See `../audit.md` for owner-reported VHD locations, sizes, and evidence limits. This task did not inspect sibling directories or guest filesystems. Do not start, mount, compact, export, unregister, move, or delete any guest or VHD. Do not clean the wider terminal `.artifacts/` or Java `build/` directories. Owners must inventory guest-only files, preserve required data, complete their own parity checks, and obtain separate cleanup approval.

## Retained source and private-original holds

- Keep `assets/`, `lib/`, `test/`, `tool/`, native source trees, and reviewed portable Trellis files. Do not infer generated status from a native platform directory name.
- Keep the exact signing-profile backup and original Git bundle outside Git. P4 copied and hash-verified 199 original portable/policy files under `portable-p4-originals/` before privacy edits. Those backups remain outside every repository.
- Two original identity-named workspace records remain in the old checkout. Neutral five-session replacements live under `.trellis/workspace/project/`. Main must verify parity and untrack only the private originals. Do not delete their source files. The exact old/new mapping remains in the external P4 remediation map.
- Keep all nine generated-output paths in place and ignored. This inventory authorizes no relocation or deletion. It also authorizes no `git clean`, recursive removal, old-checkout deletion, WSL command, or artifact download.
- Initial audit prose suggesting removal after parity is superseded by this inventory-only hold. Root `AGENTS.md` governs cloud-only validation even when historical plans, specs, skills, journals, or tool documents show local commands. Record cloud run IDs, artifact checksums, retention, and signing limits without downloading artifacts.

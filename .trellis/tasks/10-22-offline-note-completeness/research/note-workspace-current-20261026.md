# Note as shared-core consumer: named workspace / sidebar restore (2026-10-26)

Read-only source trace. No SDK/Flutter/compile/build/device commands. Core is owned by C;
this report records consumer-side findings only and changes nothing.

## Scope and method

Traced Note's consumption of the shared core for: Home save/reopen, multi-root projects,
sidebar visibility across restart, named-workspace expansion restore, and
document-to-file-tree association.

Files read: `qfli_note/lib/main.dart`, `lib/workspace/note_hub_page.dart`,
`lib/workspace/markdown_workspace.dart`, `test/note_named_workspace_test.dart`,
`test/offline_workspace_test.dart`, and core `lib/workspace/saved_workspace.dart`,
`lib/workspace/workspace_store.dart`, `lib/workspace/saved_workspaces_tab.dart`,
`lib/editor/editor_page.dart`, `lib/editor/file_explorer.dart`,
`lib/editor/project_history.dart`, `lib/store/project_store.dart`,
`lib/widgets/project_dialogs.dart`. Specs: `.trellis/spec/frontend/index.md`,
`frontend/offline-note-contract.md`, `backend/index.md`.

Wiring: `main.dart:36` sets `noteProfile` (`showHomeTabs: false`, `templates: [empty,
markdown]`, `entryFileNames: ['README.md','src/README.md']`,
`documentToolBuilder: MarkdownWorkspace.forRequest`). `main.dart:70` constructs the core
`ProjectStore`. Home, the file tree and named workspaces are core UI.

## Flow that works (traced, no defect found)

- Home save/reopen: `note_named_workspace_test.dart:66` mounts the real `QfliApp`, saves a
  named workspace through `FileExplorer`, tears the app down, reconstructs stores, reopens
  the named card, and re-checks both roots, cursors, expanded dirs and source bytes.
- Multi-root: two roots pinned, both `ownerProjectName` values, per-root
  `expandedDirs[nested]` after reconstruction.
- Document/file-tree association: `editor_page.dart:1297-1326` routes a project `.md`
  through `documentToolBuilder`; the `save` callback writes back into the same core buffer
  (`open.controller.text`, then `_editor.saveFile`). The document stays owned by the core
  editor, so the named session keeps tracking it.

## P1. Sidebar visibility is session-local; restart returns to hidden

This is about the file-tree **panel being visible**, not about expanded-directory state.
Expanded directories **are** persisted (`expandedDirs` / `rootExpanded`), and are verified
restored by the existing test.

- Declaration `lib/editor/editor_page.dart:177` `bool? _explorerVisible;`.
- Only writer: `:1137` toggle `setState(() => _explorerVisible = !(_explorerVisible ?? false))`.
- Only reader: `:1839` `final sidebarVisible = _explorerVisible ?? false;`.
- Absent from both persisted shapes: `WorkspaceSessionSnapshot`
  (`saved_workspace.dart:113-122`) holds only `primaryPath`, `documents`, `expandedDirs`,
  `rootExpanded`; `ProjectSession` (`project_history.dart:102-108`) holds only
  `expandedDirs`, `treeRootExpanded`, `workspaceRoots`, `documents`.
- Trigger order: open named card → tap 打开文件树 → close app → reopen card → panel is
  hidden again. Closing it first gives the same end state, so "never opened" and "closed
  then restarted" are indistinguishable.
- Classification: a real, current behavior gap, but not a spec violation. No spec clause
  requires persisting panel visibility; the contract only requires expanded paths, cursors,
  owners and dirty isolation.

## P2. Retracted: expansion-key casing asymmetry is not reachable

My earlier report claimed `expandedDirs`/`rootExpanded` keys could lose expansion when a
project path differs by casing or trailing separator. **Retracted.** The consumer
normalizes at every lookup.

Full real chain, Home card to tree lookup:

1. Card tap `saved_workspaces_tab.dart:261` → `:306` `onOpen()` → `:224` `_open` →
   `:65` `_workspaces.resolve(latest, widget.store)`.
2. `WorkspaceStore.resolve` matches a member by `projectId`, then by
   `workspacePathKey(member.path) == workspacePathKey(project.path)`
   (`workspace_store.dart:293-303`); primary by id then normalized key (`:312-318`);
   nonexistent roots are skipped (`:304-307`).
3. `editor_page.dart:373-384` `_applyWorkspace` sets `_workspaceMembers` and copies the
   session maps (keys copied verbatim here — this is the code my earlier claim rested on).
4. `file_explorer.dart:271-277` copies `widget.workspace?.session.expandedDirs` /
   `rootExpanded` verbatim too.
5. `file_explorer.dart:603-620` `_restoreExpanded` looks the key up through
   `_sessionKey` (`:587-594`), which compares both sides with `workspacePathKey` and
   tolerates Windows casing and separator differences. This is where the verbatim copy in
   steps 3-4 stops mattering.
6. `file_explorer.dart:523-540` `_captureWorkspaceExpansion` reuses the existing stored key
   via `_sessionKey(...) ?? project.path`, so saving does not create a duplicate
   differently-cased key.

Counter-evidence that the asymmetry cannot surface:

- No raw map indexing exists. `editor_page.dart` has zero `_workspaceExpandedDirs[` /
  `_workspaceRootExpanded[` occurrences, and no other file indexes `.expandedDirs[` or
  `.rootExpanded[`. `_sessionKey` is the only lookup route.
- Registration normalizes: `project_store.dart:443` `p.normalize(dir.absolute.path)`, which
  removes trailing separators.
- A casing-only re-add is rejected: `project_store.dart:445-448` compares
  `p.canonicalize`, returning "该项目已在列表中".
- No UI mutates a registered project path: `project_dialogs.dart` only creates or adds
  (`:399` `addExisting`), and `project_card.dart:51` only compares the path.

Reachability: a casing or separator change requires hand-editing `projects.json` or
`workspaces/*.json`. The UI cannot produce it. **P2 is a theoretical, storage-edit-only
scenario and is withdrawn as a defect.**

## Test gaps (Note side)

- `note_named_workspace_test.dart:434-448` `showTree` opens the panel only when
  打开文件树 exists, so the test passes with or without P1. No assertion pins panel
  visibility across reconstruction.
- Only a 2-root workspace; no single-root named workspace case.
- No missing/renamed member case, although `_orphanedPaths` exists
  (`editor_page.dart:669-693`) and `WorkspaceMember` documents reporting a missing one.
- `rootExpanded == false` (root collapsed) is never tested; the test only expands.
- Draft-after-process-death is explicitly out of scope (`:214` restores the draft in memory
  first), so named-session draft recovery is unproven.

## Limits

Core behavior is C's to change; P1 is reported, not fixed. P2 is withdrawn, not
reclassified. `test/note_named_workspace_test.dart` was not executed here, so the passes it
asserts are prior evidence, not my result. No device, package or signing evidence was
examined. Whether P1 should become persisted is a product decision; the current specs do not
require it.

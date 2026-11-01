# Markdown editor full suite + system open-with

## Background

QFLINote was a thin profile over `qfli_studio_core`. Markdown support was a
line-by-line toy renderer (`MarkdownToolPage`: `#`, `##`, `-`, fenced code only)
and the app could not be the target of an OS "open with" for `.md` files.

## Research: what comparable editors ship

Sources: MarkText / Zettlr / StackEdit / QOwnNotes READMEs (fetched 2026-10-01),
plus Typora, Obsidian, iA Writer, Markor, VS Code Markdown preview.

| Area | Common features |
|------|-----------------|
| Syntax | CommonMark + GFM (tables, task lists, strikethrough, autolinks, footnotes), front matter, emoji, math (KaTeX), Mermaid |
| Editing | Source mode with highlighting, toolbar + shortcuts for inline/block styles, list continuation on Enter, Tab indent, table insert/format, link/image insert, find & replace, undo/redo |
| Views | Edit / Preview / Split (side-by-side) with scroll sync, focus/typewriter mode, outline (TOC) panel, word/char count + reading time |
| Preview | Code highlighting, clickable links + heading anchors, local + remote images, check task boxes from preview, selectable text, light/dark |
| Files | Open/new/save/save-as, recent files, autosave, watch external changes, OS file association |
| Output | Export HTML (self-contained), PDF (print), copy as HTML, share |

## Scope delivered here

- Editor: highlighted source (TextField + span controller), toolbar, shortcuts
  (Ctrl+B/I/K/S/F, Ctrl+1..6, Ctrl+Shift+X/C/K), smart Enter/Tab for lists,
  quotes and task items, table insert + format, find & replace, undo/redo.
- Preview: GFM via `package:markdown` → Flutter widgets. Headings with anchors,
  nested lists, task lists (toggle writes back to source), tables with alignment,
  fenced code with re_highlight + copy, blockquotes, hr, images (file/relative/
  http), footnotes, front matter card, emoji shortcodes, `$math$` / Mermaid shown
  as styled source blocks (no JS runtime on OHOS).
- Layout: Edit / Preview / Split, split auto on wide screens, proportional
  scroll sync, outline drawer, status bar (words/chars/lines/reading time).
- Files: open, new, save, save-as, recent list, autosave, dirty guard on close,
  export HTML, copy HTML, share.
- Open-with: Windows (argv + per-user "Open with" registration), Linux (argv +
  desktop MimeType), macOS (document types + open-file channel), Android
  (VIEW intent filter + content URI read/write), HarmonyOS (FileOpen skill +
  want.uri read/write).
- Core integration: `.md` files inside a project open the same workspace via
  `StudioProfile.documentToolBuilder`; Markdown source highlighting in core editor.

## Out of scope (explicit)

- Real KaTeX / Mermaid rendering (needs a JS/WebView runtime not available on
  every target). Source is shown in a labelled block instead.
- PDF export (no print backend on OHOS). HTML export covers "print from browser".
- WYSIWYG (Typora-style inline) editing.

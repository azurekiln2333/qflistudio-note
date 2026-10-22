# Unified acceptance ledger

Original source: `[private user attachment; original preserved outside Git]`. All requirements remain open until current authoritative evidence proves them.

| ID | Required outcome | Owner/evidence needed | Current state |
|---|---|---|---|
| R1 | Follow Trellis; coordinate up to four workers without common-core conflicts | Task artifacts, explicit file claims, check logs | Planning recorded; Note owns only its repository |
| R2 | Audit every existing example in every language against current OHOS runtime before expansion | Complete per-product inventories and actual target results | Note host baseline 66/66; device-first requirement remains unmet. Target now live, Note matching signing absent; all-product gate open |
| R3 | Add substantially more than 100 useful examples and test every one | Inventory-bound validators, distinct sources, target evidence | Note authored 220 new examples +22 lessons, all host-tested with independent ID manifest; target acceptance pending |
| R4 | Language chips filter tutorials/examples; circular language badges near titles | Shared-core list/detail UI tests incl. C/C++ | C reports delivered shared core ef345913; Note repository integration passes; target UI pending |
| R5 | Useful language-specific offline tools directly on tools page | Per-product responsive UI and functional tests | Note direct tools pass actual FunctionsTab interaction at 360/1200px, including 1.8x text and real terminal callback |
| R6 | Source diagnostics with wavy markers and navigable Problems; useful Output/logs/terminal/debug facilities when runtime supports them | Buffer diagnostics, state/panel tests, actual backend proof | Note unsaved diagnostics/waves/Problems/real bounded Output integrated and host-tested; Markdown is preview, no simulated debugger |
| R7 | Explorer expansion survives sidebar reopen; multi-project workspace | Shared-core restoration/multi-root integration tests | C reports delivered daddce27 with 27 workspace regressions and 712 core passes/2 skips; Note consumes it without core writes |
| R8 | Complete highlighting; C/C++ user headers resolve and execute | Language grammar coverage plus actual compiler/runtime tests | Note 16 product language/alias token-color checks and full fence inventory pass; C header/runtime and other target gates product-owned |
| R9 | Python missing modules and offline package/pip feasibility addressed; no app networking | Module inventory/install/import tests, no network behavior | Note offline policy/export/navigation and escaped-source regressions pass; Python module work remains Python-owned |
| R10 | Appropriate tests, normalized commits, push when possible | Fresh analysis/tests/build/device evidence; reviewed commits/remotes | Note 264 tests pass, analyze clean, current dual-ABI unsigned HAP packages; commits recorded in final handoff. No remote, no push |

## Initial findings

- Note is an independent app with shared core at `../qfli_studio_core`; existing 36 dirty entries include an uncommitted Markdown editor suite and native open-with bridges. Preserve these until audited.
- `lib/markdown/md_preview_widgets.dart` constructs `NetworkImage`; `lib/markdown/md_export.dart` emits KaTeX/Mermaid CDN dependencies; `workspace_actions.dart` opens external URLs. These conflict with the user's explicit offline-only requirement.
- Flutter path `<flutter-ohos-sdk>`; version reports Flutter 3.27.5-ohos-1.0.1 and Dart 3.11.5. Toolchain execution evidence must be recorded independently of host-only tests.
- `hdc list targets` returned `[Empty]` on this audit. No claim of device success is permissible.
- Note has no configured Git remote. Do not invent one or push to another product's repository.

## Current evidence (2026-10-22)

`research/final-handoff.md` and `research/note-package-evidence.json` supersede stale interim worker logs. Current host suite: **264 passed**. All 220 examples and 22 lesson bodies render; code-fence assertions require complete visible source; PNG assertions require actual engine decoding. Unsupported TeX environments retain source. Unique anchors and literal entities agree across preview/export/TOC/diagnostics.

Read-only `hdc list targets` now returns `127.0.0.1:5555`, superseding initial Empty. Global channel reports Mate90Pro API26 x86_64, Java release119 to Web. Note has not installed, launched or manipulated the device, daemon or emulator. Note's configured bundle-matched signing material is missing; no sibling identity was reused. Packaging includes both ARM64 and x86_64 Flutter libraries, but is unsigned and is not runtime proof.

Shared-core evidence is attributed to C's published ef345913/daddce27 handoffs. Java reports actual OHOS 280/280 in its own durable handoff; this does not establish any other product's target result. The unified goal and this task remain **in_progress**. Physical ARM64 execution, Note signed install/renderer/native IO and the remaining products are still open.

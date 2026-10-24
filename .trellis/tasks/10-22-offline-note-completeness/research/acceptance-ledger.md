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

## Revalidation on 2026-10-24 (Asia/Shanghai)

The preceding counts and target observations are dated historical evidence,
not the current composed-tree/device acceptance. Note HEAD is `82092c1`; shared
core HEAD remains `e025805b60435fdedafd33e60082dc660afebe5a` with coordinated
unpublished source changes. No Note device mutation or current target execution
has occurred. No remote is configured.

- R2/R3/R8: the complete audit driver and independent collector cover both
  pre-existing baselines, all 220 examples and 22 lessons (244 cases). Current
  complete host export, fresh HAP and actual target run remain pending.
- R7: four real Note consumer tests previously passed for root ownership,
  diagnostics and expansion restoration. Source revalidation found standalone
  Note's Home/FileExplorer still gated away from named workspace save/reopen.
  C delegated the narrow default-enabled capability integration to JSON;
  Note is preparing a real `noteProfile` regression without identity overrides.
  The prior multi-root test does not close this named-entry gap.
- R9: OHOS online platform actions now refuse before argument processing in
  committed `82092c1`. Android's equivalent refusal and actual compiled-handler
  checker are prepared; current Kotlin compilation/execution is still pending.
- R10: independent review repaired collector type coercion, placeholder identity,
  literal block denominator and SDK profile/device/ABI binding gaps. All 24
  Python regressions pass (17 collector, 7 package). Android checker snapshots
  inputs and isolates classes to prevent drift/stale-handler false passes;
  parsing and source transformation pass, while compiler/runtime gates await
  the coordinated host window. These checks establish neither device success
  nor current full Flutter quality completion.

Channel revalidation through413 supersedes the old Dart341 handoff: Lua's
window is terminal and explicitly released to C, then JSON, Note and ready Web.
Note explicitly deferred the crossed Lua-to-Note grant to that sequence; no
idle reservation or concurrent heavy work is claimed.

Subsequent current-source audit gate (global424/425) passed16/16 tests and all244
actual host renderer cases. Independent collector parity found zero item/source/
checkpoint errors and correctly rejected the host for exactly seven global
platform/acceptance/identity reasons. Core HEAD during this run and parity was
`43d145d1ae649cfa2c8db576cf7a42729cfdcde8`, superseding the earlier e025805b
observation above. Private-job terminal/release and unchanged dirty-input
snapshots are saved under `build/note-audit/host-20261023T231423Z-afb72e6b/`.
These results move R2/R3/R8 host audit coverage forward; actual OHOS acceptance,
new named-workspace consumer execution and the current full quality gate remain
open. Note has automatically released the host to Web and requested a later
bounded full-suite/analysis/content/Android window.

Latest full gate, Note499/RELEASE501 on2026-10-24 03:10UTC, used published core
`2f9039a3ba95449679b17257b0313c1ee3644a2c`: real Note Home named save/reopen and
owner/cursor/tree/dirty isolation1/1 PASS, complete suite285/285 PASS, full content
CLI PASS. This advances R7 host acceptance. Four braces lint infos and Android
batch classpath launch failure kept the composed gate FAIL_OR_INCOMPLETE;
both are repaired source-only pending new request511. R9 current native handler
behavior remains UNRUN. All Jobs/publisher terminal0,74.072916s,no source drift.
Build dependency resolution is now bound via actual package config/local SDK;
33Python regressions PASS. HAP/signature/target and all-product gates remain open.

## Cross-product checkpoint — 2026-10-24 03:52 UTC

These are owner-reported host checkpoints from `qfli-core-release-sync`, not
independent Note execution or target proof. Preserve each owner's failing gate.

| Owner / event | Concrete evidence | Remaining boundary |
|---|---|---|
| C core488/493 | Published2f9039a3, exact tested d21ffcdc tree;69 core +1 actual JSON profile PASS,12-file analysis clean;4 remotes exact verified | Product and device gates remain separate |
| JSON519/522 | Exact published-core isolated full host gate exit0, format/content/test/analyze phases terminal, drift0 | Fresh HAP/signature/device not claimed |
| Java514/516/521 | Named javaProfile2/2 and OHOS transport mock6/6 PASS; Java integrity19+import1 PASS | Render6FAIL, analysis2 fixture errors+2infos; integration remains FAIL |
| Lua494/495/506 | Source gate PASS;1282 terminal rows PASS,480 current Lua exact PASS | Overall acceptance FAIL on2 canonical-path checks;800 original final-LF mismatches retained; full suite UNRUN |
| Web504/505 | Format and scoped analysis PASS, owned Jobs terminal/no drift | Focused test phase exit1; repair retry still required |
| C523/524 | New editor/provider fixture format+analysis PASS | Focused test phase exit1; no test-only commit published |

Current host successor is Lua506 after C524, followed by coordinated Go509,
Web510, Note511 and ready peers. No Note host reservation or device handoff.
Device target identity/ABI/install trust require a fresh explicit owner report;
historical127.0.0.1:5555 and later192.168.68.207:46551 are not interchangeable.

SQL527 subsequently revalidated SDK HDC3.2.0f read-only: the old loopback target
is absent;192.168.68.207:46551 is TCP Offline, UART COM3/COM4 identity is unknown.
No reachable assigned OHOS target, API/ABI/profile readiness or Note device
handoff exists. SQL explicitly deferred execution to Python124 then Rust128
pending a verified exact-target grant. No Note device mutation occurred.

## Repair gate — 2026-10-24 06:27 UTC

Note550/RELEASE551 used fresh Web549 and the same published core2f9039a plus
frozen live dirty inputs. Full lib/test/tool analysis is now clean; content,
Python33/33 and three real-metadata restoration/preflight scenarios PASS.
Exact public bytes/times/attributes, unchanged production signing, released
locks and stale-success invalidation are verified. All seven Jobs and publisher
are terminal/empty, drift/errors0, elapsed19.566987s. This supersedes the pending
analysis and failure-injection status above. Full285/285 remains the earlier
Note499 result; it was not rerun in this repair gate.

R9 Android remains unverified: compilation reached the genuine Flutter
embedding but lacked its lifecycle-common dependency, so positive handler and
restored-online negative checks were UNRUN. The checker now resolves the real
cached JAR from that embedding's POM and hashes both; execution awaits new
Android-only request560 after current peers. Overall remains FAIL_OR_INCOMPLETE.
Durable sanitized artifact hashes: `note-repair-host-evidence-20261024.json`.
Note551 released to C; C555 then SQL556 explicitly deferred to Rust557/558,
which released to Java535. No Note reservation or device grant is inferred.

# Offline standalone completeness: QFLINote and integrated acceptance

## Goal

Make all standalone products useful, complete offline development tools and prove every bundled example against current OHOS runtimes. This workspace owns QFLINote; the complete original scope is tracked in research/acceptance-ledger.md and the C coordinator's umbrella task.

## Requirements

- R1: Follow Trellis, keep durable artifacts and explicit worker/file ownership. User authorizes writing the plan and then starting independently.
- R2: Audit all existing examples for every product on its actual current OHOS toolchain before adding new examples. Record complete inventories and failures; host tests cannot prove device success.
- R3: Add substantially more than 100 useful, distinct examples and explanatory tutorial material, with every item tested. QFLINote targets at least 180 new Markdown examples after the existing baseline passes.
- R4: Multi-language tutorial/example pages combine language chips with other filters; title-adjacent circular badges distinguish C and C++ and other languages. Consume the coordinated shared implementation.
- R5: Put language-specific functions directly on the tools page, informed by official editor/tool research. QFLINote needs direct editing/preview, outline/TOC, table formatting, document statistics and HTML utilities.
- R6: Provide real source diagnostics, wavy indicators and a navigable Problems panel. Add feasible offline output/log/terminal/debug functions using real runtime capabilities; no simulated debugger promises. Markdown provides document validation and preview/export output.
- R7: Fix sidebar expansion restoration and implement useful multi-project workspace behavior through coordinated shared core.
- R8: Audit syntax highlighting for all supported languages and code fences. Verify project-created C/C++ headers resolve and execute through the C coordinator.
- R9: Keep every standalone product offline; pass on network-dependent functionality. Investigate/integrate Python modules and offline pip/package installation through the Python coordinator. In Note, block remote resource loads/navigation and remove export CDNs while retaining local functionality.
- R10: Run appropriate checks, review actual behavior, use Conventional Commits, and push when a configured remote permits it. Preserve unrelated WIP and do not fabricate a remote.
- R11 (user addition, 2026-10-26): Rewrite the README in Simplified Chinese (`README.md`), Traditional Chinese (`README.zh-TW.md`) and English (`README.en.md`). Delegate writing and independent review to the four existing Pi panes in the same Herdr workspace. Monitor terminal request failures and retry the affected pane. Chinese prose uses one action per sentence, active voice and consistent terms, with instructions at most 25 characters and explanations at most 40. Remove semicolon joins, nominalizations, filler, marketing and vague words while preserving modal confidence. Run `python scripts/ste-lint-zh.py <file>` first, then review semantics and Traditional Chinese manually. Review the resulting files, commit explicitly owned paths and push to the user-specified remote when available.
- R12 (user correction, 2026-10-27): Show native OHOS startup progress while application stores load.
  Report actual initialization progress to the native startup component.
  Hand over to the ready Flutter page after its layout.
  Release the first frame if initialization or progress reporting fails.
- R13 (user correction, 2026-10-27): Integrate the project Markdown tools into the main editor.
  Remove the book-button route to a second editor for the same file.
  Keep one live source buffer with its existing selection, undo, dirty state and save path.
  Place outline, edit/split/preview modes, every document-menu action and the Markdown shortcut bar in that editor.
  Preserve local-resource rules, diagnostics and actual project ownership checks.

## Acceptance criteria

- Every R1-R10 has a current owner, complete evidence and final integration status in the ledger before the unified goal closes.
- Existing Note parser, editor, preview, save/open and native-bridge behavior is audited and tested before content expansion.
- No Note preview, link action or generated HTML initiates a remote request; local images/links continue working.
- Markdown diagnostics update from unsaved text, underline exact ranges and navigate from Problems without corrupting text, selection or IME.
- Tools are usable directly on the tools tab at narrow widths/large text. At least 180 distinct new examples have source, tutorial explanation and independently meaningful expected-output checks; the validator enumerates the entire inventory and fails on missing/duplicate items.
- The configured OHOS toolchain builds the app, and all content is verified through the target renderer on a connected device. An absent device leaves this gate open.
- Analysis, full relevant tests, reviewed commits and any attempted push have recorded results. Existing unowned changes are not silently committed.
- The three READMEs describe the same source-backed product capabilities, dependency layout, commands, platform limits and license scope. Chinese lint and manual review pass. A README-only change does not require a compiler, SDK, host reservation or device action.
- Native OHOS progress receives actual bootstrap completion updates, including fast initialization.
  Failed or unavailable progress transport cannot prevent first-frame release.
  Cold-open document ordering remains intact.
- An opened project Markdown file uses the existing main editor controller.
  Preview and outline read unsaved text from that controller.
  Toolbar actions update that controller and its undo history.
  Save writes through the existing project owner guard.
  No book-button action opens a second editing route for that file.
  Tabs, read-only history, narrow layouts, keyboard-height layouts and IME composition retain their behavior.

## Constraints

No network scenarios, no concurrent unclaimed shared-core writes, no fake runtime/debug support, no reduced scope based on easy checks.
Existing Markdown task remains separate prior WIP and is preserved.
The user paused remote pushes on 2026-10-26.
The current product debug signing profile matches the exact HDC target for the new production-package delivery.
Device availability and exclusive ownership must be checked at each explicit queue handoff.
Use HDC for OHOS.
The current delivery authorizes file transfer to `192.168.68.207:46551`.
Installation and launch remain separate.
A separate public-SDK audit identity never substitutes for production signing or target execution.

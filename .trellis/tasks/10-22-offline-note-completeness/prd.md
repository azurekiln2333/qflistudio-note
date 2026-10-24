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

## Acceptance criteria

- Every R1-R10 has a current owner, complete evidence and final integration status in the ledger before the unified goal closes.
- Existing Note parser, editor, preview, save/open and native-bridge behavior is audited and tested before content expansion.
- No Note preview, link action or generated HTML initiates a remote request; local images/links continue working.
- Markdown diagnostics update from unsaved text, underline exact ranges and navigate from Problems without corrupting text, selection or IME.
- Tools are usable directly on the tools tab at narrow widths/large text. At least 180 distinct new examples have source, tutorial explanation and independently meaningful expected-output checks; the validator enumerates the entire inventory and fails on missing/duplicate items.
- The configured OHOS toolchain builds the app, and all content is verified through the target renderer on a connected device. An absent device leaves this gate open.
- Analysis, full relevant tests, reviewed commits and any attempted push have recorded results. Existing unowned changes are not silently committed.

## Constraints

No network scenarios, no concurrent unclaimed shared-core writes, no fake runtime/debug support, no reduced scope based on easy checks. Existing Markdown task remains separate prior WIP and is preserved. Note has no Git remote or production signing material. Device availability and exclusive ownership must be checked at each explicit queue handoff; the earlier local target is currently reported unavailable. A separate public-SDK audit identity never substitutes for production signing or target execution.

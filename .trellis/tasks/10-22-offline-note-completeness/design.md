# Design

The original user request is one all-product goal. This task owns QFLINote and an integration ledger; the C coordinator owns the umbrella at `../qflistudio-cpp/.trellis/tasks/10-22-offline-standalone-ide`. Product completion cannot close that umbrella.

## Boundaries

- Preserve and audit the existing uncommitted Markdown suite; never stage unknown platform/startup changes incidentally.
- Only this coordinator and its explicitly assigned workers write QFLINote. Do not edit sibling apps or shared core without an agreed claim.
- Shared language chips/badges belong to the C coordinator's `offline-content-explorer` task. Explorer/multi-root, common diagnostics and runtime debug APIs require a named common owner.
- QFLINote uses pure Dart Markdown parsing, Flutter rendering and local document bridges. Its runtime is document preview; arbitrary fenced languages are displayed, not executed.

## Product implementation

1. Centralize local-resource policy. Preview may read local files/data images; remote/protocol-relative resources remain text/placeholders and external navigation does not start a network flow. HTML export has inline CSS, no remote scripts/styles, active HTML or automatic remote media.
2. Implement a pure Markdown diagnostic analyzer with stable codes, exact offsets and severities; ignore code examples where appropriate. Connect the same results to source wavy decoration and an actionable Problems panel. Preserve composition, selection and editing styles.
3. Put useful Markdown tools directly on the tools tab: editable source, preview, outline/TOC, statistics, table formatting and HTML-copy/export actions. Do not add a launcher card leading to a second tools menu.
4. After the existing parser/renderer/editor baseline passes, author a substantial diverse Markdown library (target 180+ examples), with explanatory tutorials, source, category/language metadata and concrete expected output. Tests must enumerate the actual library, verify every item, and fail on truncation/duplicate content. Integrate through the app-owned content repository supported by core.
5. Treat local parsing/render tests, OHOS compile/package checks and actual OHOS device rendering as distinct evidence. No connected device means the device gate remains open.

## Integration and rollback

Maintain an evidence ledger linking every original requirement to its owner and authoritative command/artifact. Each worker owns disjoint files; root integrates shared wiring and commits. Revert only owned hunks if required. Conventional commits include only reviewed paths; push only to an existing configured remote after checking branch state.

## Main editor and native startup correction, 2026-10-27

The project book action currently snapshots source into a second controller.
The new integration keeps the core CodeEditor and its OpenFile authoritative.
An optional inline product contribution supplies Markdown tools around that source view.
The contribution must not create a second TextField or MarkdownWorkspace.
Its commands translate UTF-16 document ranges into the existing line controller.
The adapter must account for folded lines and the selected line-break style.
The controller's IME edit method is line-local and cannot apply document commands.

Mobile newline input bypasses the shortcut dispatcher.
Core wraps its existing controller with a stable forwarding delegate.
The product callback handles smart continuation on that same buffer.
The wrapper owns no source or undo history.
Its cleanup removes listeners without disposing the borrowed controller.
Each file retains its own focus mode through tab switching.
Project imports use `.md` or `.markdown` names.
Standalone aliases remain supported as independent documents.
Selecting an alias from project tools offers an explicit `.md` copy import.

The user's main-editor correction authorizes the necessary narrow shared-core seam.
The claim covers studio_profile.dart and editor_page.dart only.
Root published coordination request1043 and has not received a coordinator acknowledgement.
Implementers prepare candidate copies inside Note build output.
Root reviews that patch and checks its captured baselines before applying it.
Any conflicting live ownership or concurrent changes require reconciliation first.
Other products keep the default editor path.
Note owns its preview, outline, document actions and formatting toolbar.
The original independent-document workspace remains outside project-file integration.

OHOS uses FlutterPage's native splashScreenView while its first frame is deferred.
EntryAbility retains the latest validated progress in native application storage.
The native component reads both initial and live progress from that storage.
AppBootstrap reports actual store completion without artificial progress timers.
The ready Flutter layout precedes first-frame release in a finally block.
The external-document readiness handshake keeps its existing ordering.

The signed 2026-10-26 package records a historical source checkpoint.
It cannot represent these later editor and startup changes.
Any later device delivery needs a newly verified package and a separate HDC window.

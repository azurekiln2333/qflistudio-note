# Offline image review: cheat sheet data PNG + preview provider/frame-decode regression (2026-10-26)

Source-only independent review. No product edits. No Dart/Flutter/compiler/SDK/build/signing/device/native/core
execution. **Tests are UNRUN.** English is used; `scripts/ste-lint-zh.py` does not apply.

## Reviewed inputs

| File | SHA256 |
| --- | --- |
| `lib/workspace/cheat_sheet.dart` | `7fcbefafea785ad85fcdf43263b8ac7b6f25b80efceb791fbb7e908981e4ff1a` |
| `test/markdown_offline_test.dart` | `95558d00c5213c7806e62b814bcddf8c1a1a7a6bda280bb70be8c5b4bfad90f8` |
| `lib/markdown/md_preview_widgets.dart` (renderer, unchanged) | `799f20b750e6ddf72f5a593835295df5067289ff4850d66f41bdef059fd79c57` |

Diff scope: `cheat_sheet.dart` 1 line (remote PNG URL → inline data PNG),
`markdown_offline_test.dart` +28 lines (one new `testWidgets`, one import).

## 1. Renderer path (verified)

`MarkdownPreview` resolves images through `resolveImage` (`md_preview_widgets.dart:8-24`):

- data image → `MemoryImage(UriData.parse(data).contentAsBytes())` (`:12`), built only when
  `MarkdownResourcePolicy.dataImageUrl(src)` is non-null (`:9`).
- local path → `FileImage`, else `null`.
- remote / protocol-relative / custom scheme → `null`, so `_PreviewImage` renders
  `_fallback` (`:41-45`) with `blockedImageLabel`, giving the `已阻止远程资源：<src>` text
  that `test/markdown_offline_test.dart:524-535` already pins.

No `NetworkImage` construction exists on this path. The `data:` bytes are inline, so the
shipped cheat sheet produces no network flow. Verified independently that the added base64
is a well-formed 1x1 PNG: 68 bytes, signature OK, `IHDR w=1 h=1` bit depth 8 colortype 6,
`IHDR`/`IDAT`/`IEND` all CRC-valid. The new `width == 1`, `height == 1` assertions are
therefore factually supported rather than self-fulfilling.

`markdownCheatSheet` (`cheat_sheet.dart:1`) is the string actually shown to users via
`note_hub_page.dart` → `MarkdownWorkspace(initialText: markdownCheatSheet)`, so this is the
shipped path, not a test-only fixture. It contains exactly one image
(`cheat_sheet.dart:63`) and no `<img>` tag.

## 2. Old-source negative is meaningful

With the previous source `https://commonmark.org/help/images/favicon.png`, `resolveImage`
returns `null`, so the tree holds **zero** `Image` widgets and a blocked placeholder
appears. The new test fails on two independent assertions in that case:

- `expect(providers, hasLength(1))` (`:489`) — would be 0.
- `expect(find.textContaining('已阻止远程资源'), findsNothing)` (`:492`) — would find one.

So a revert of the shipped source is caught, and the same pattern is already demonstrated by
the existing remote-image test (`:514-536`, `providers` empty plus placeholder text). This is
a real regression guard, not a source-shape check.

## 3. Fake-async safety

- `_pumpPreview` (`:27-44`) sets the view size, `pumpWidget`, one `pump`, and asserts
  `takeException()` is null. No fake timers are created there.
- The decode block is wrapped in `tester.runAsync` (`:494-508`), which runs in the real
  async zone; `decoded.future.timeout(const Duration(seconds: 5))` therefore schedules a
  real, not fake, timer and cannot leave a pending fake timer after the test body.
- The listener is added inside `runAsync` and removed in a `finally` (`:505-507`), so a
  timeout or error still detaches it.
- This mirrors the pre-existing `FileImage` decode test (`:462-478`), so the approach is
  already accepted in this file.

No defect found. Note that `_pumpPreview` multiplies assertions across the whole cheat sheet
(tables, math, footnotes, TOC, task list); `takeException()` at `:39` covers preview throws
from that wider source, which strengthens the new test.

## 4. Image decode / release semantics

- `ImageStreamCompleter` hands each listener a cloned `ImageInfo`, so the listener owns a
  reference and must release it. The new test calls `info.dispose()` (`:511`) after the
  dimension checks, which is correct.
- Our listener is removed before disposal; the widget keeps its own listener, so the shared
  provider is unaffected.
- Observation (pre-existing, not introduced here): the earlier `FileImage` decode test
  (`:462-478`) checks dimensions but never disposes its `ImageInfo`, leaking one reference.
  Out of scope for this diff; worth a follow-up.

## 5. Findings

**No defect proven.** The change is source-to-data swap plus a genuine provider-type and
frame-decode regression that fails on the old source.

Observations only:

- **O1 (brittle count).** `expect(providers, hasLength(1))` (`:489`) is coupled to the cheat
  sheet containing exactly one image. A future edit adding a second image (even a local or
  data one) breaks the test for an unrelated reason. Minimal suggestion: assert that every
  collected provider `isA<MemoryImage>()` and that the count is at least one, or filter to
  the data-image provider before `single`.
- **O2 (allowed, intentional).** `cheat_sheet.dart:59` still contains remote **links**
  (`https://commonmark.org`, an autolink). These are links, not images, and the contract
  keeps remote references as readable inert text; `providers` excludes them, correctly.
- **O3 (pre-existing).** Missing `ImageInfo.dispose()` in the `FileImage` test, see §4.

## 6. Status and limits

- **Tests UNRUN.** No `flutter test`, `dart analyze`, SDK, build, signing, device or native
  command was executed, and no host slot exists. Every "passes"/"fails" statement above is a
  static trace of the code, not an observed result.
- No product, core, or test file was modified by this review.
- The 1x1 PNG structural check used a local base64/CRC parse only; it does not constitute an
  image-decode or rendering run.

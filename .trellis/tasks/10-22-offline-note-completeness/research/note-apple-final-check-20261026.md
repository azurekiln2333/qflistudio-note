# Apple bridge source and metadata review

Date: 2026-10-26. Scope: adopted iOS/macOS document bridge, both Info.plists,
macOS product/test-host references and the three README additions. This review
owns only this report. Product sources remain owned by the coordinator/Pi.

## Findings (fixed)

- Main split the long iOS comments into short, active sentences. It also
  replaced the detach comment that described scopes as already stopped.
- Main changed the macOS close comment to describe bridge reset only. It split
  the queue/delivery/reset comments into separate actions.
- Main removed the redundant `applicationDidFinishLaunching` fallback. The
  authoritative early attachment in `MainFlutterWindow.awakeFromNib()` remains.
  This removes the uncompiled optional-callback override uncertainty.
- Main updated `document-bridge.md` with exact iOS detach support, macOS window
  cleanup limits, file-type declarations and meaningful native test contracts.

The reviewer rechecked these final deltas. No product file was edited by this
report-only review.

## Findings (not fixed)

- No unresolved source blocker was found within the reviewed single-window
  startup, explicit handshake and supported detach/window-close boundaries.
- Apple builds, XCTest, Finder/Files cold/warm opening, scoped IO, Save As,
  entitlement embedding, arbitrary engine shutdown and hot restart remain
  unverified. No source check can close those gates. Current template native
  test stubs and mocked Dart replies do not prove native queue behavior.

## Verification

- Chinese first check: `python scripts/ste-lint-zh.py README.md README.zh-TW.md
  ios/Runner/AppDelegate.swift ios/Runner/Info.plist
  macos/Runner/AppDelegate.swift macos/Runner/MainFlutterWindow.swift
  macos/Runner/Info.plist` exited 0 with zero violations. The final recheck also
  exited 0. Python raw-length inspection found no comment above 40 characters
  in the three Swift files. Manual review confirmed the action splits. Each
  new Chinese README first sentence has 39 raw
  characters before punctuation and 40 including punctuation. Both state that
  system open-with acceptance remains unverified.
- Python `plistlib` parsed both Info.plists. Every original HEAD key/value is
  preserved. Both import `net.daringfireball.markdown` with the exact extensions
  `md`, `markdown`, `mdown`, `mkd`, `mkdn` and MIME types `text/markdown`,
  `text/x-markdown`. Both document declarations retain Editor/Alternate.
  macOS legacy extension tags match the imported UTI. iOS in-place opening is
  true and document-browser support is false. No broad txt/mdx association.
- Python ElementTree parsed the shared Runner scheme. All four app references
  name `QFLINote.app`. All three TEST_HOST paths name the QFLINote executable,
  matching `Runner/Configs/AppInfo.xcconfig`. Replacing only the new product and
  test-host names with the old names yields HEAD-equivalent project/scheme
  content after newline normalization. Target IDs, test bundle, signing and
  unrelated project settings are preserved.
- Read-through confirms explicit `takePending` readiness on both bridges.
  Earlier pending entries are captured/cleared before reply. Live delivery
  requires readiness and a channel. iOS publishes the plugin and clears the
  handler, channel, readiness, pending entries and successful scope starts at
  detach. macOS attaches before controller presentation and resets its handler
  and state on the owned window close path.
- The separate `apple_bridge_api` reviewer confirmed the iOS selector/publish
  hook and that the installed macOS engine accepts handlers before run. It
  found no additional blocker in narrow single-window startup/close behavior.
  SDK inspection is API evidence, not Swift compilation or runtime proof.
- The English bridge-spec additions accurately separate iOS engine deallocation
  from macOS window closure. They preserve the open hot-restart, arbitrary
  engine shutdown and real-provider gates. Applying the Chinese linter to this
  English spec reports 18 language-agnostic length/semicolon findings. The
  zero-violation Chinese claim above excludes this English-only document.
- Swift lint/type-check: UNRUN. Native/Flutter tests: UNRUN. No SDK, compiler,
  native build, device, WSL, shared-core write or old-grant replay occurred.

Disposition: narrow source/static and metadata review PASS. Swift compilation,
native/runtime acceptance and the broader task remain open.

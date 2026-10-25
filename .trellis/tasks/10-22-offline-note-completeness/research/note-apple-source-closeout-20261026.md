# Apple document bridge source checkpoint

Date: 2026-10-26. Task remains in_progress. This is source/static evidence.
No Apple compilation, native test, SDK build, device or shared-core action ran.

## Result and changes

The adopted iOS/macOS bridges previously treated channel existence as Dart
readiness. A native document could arrive before Dart registered its handler.
Both bridges now queue documents until `takePending`. They return older queued
documents once and gate subsequent `open` delivery on explicit readiness.
Dart's existing pending/live ordering tests cover mocked native replies only.

iOS publishes the plugin and implements the actual Swift
`detachFromEngine(for:)` callback with selector `detachFromEngineForRegistrar:`.
Detach removes the handler and clears readiness/channel/pending. Scope cleanup
balances each successful security-scope start once and clears the scope list.
Deinit repeats that idempotent cleanup. No persisted-bookmark or hot-restart
behavior is claimed.

macOS registers the handler from `MainFlutterWindow.awakeFromNib()` before
controller presentation. The bridge resets before `super.close()`. Root removed
the redundant late launch callback and corrected the comment that asserted
window close necessarily destroys the controller. Close is the owned reset
boundary; arbitrary engine shutdown/replacement and hot restart remain open.

Both Info.plists import the same Markdown UTI, five extensions and two MIME
types. They preserve every previous HEAD key/value. macOS legacy extensions
match the UTI. The three READMEs describe declaration status and retain
unverified system-open acceptance. They do not claim target IO.

macOS project/scheme product references and three test-host executable paths
now match the existing `PRODUCT_NAME = QFLINote`. A replacement-only comparison
against HEAD confirms target IDs, bundle IDs, signing, test bundle and unrelated
settings are preserved. Actual Xcode path resolution remains unverified.

## Delegation and review

The existing same-workspace Herdr Pi panes handled disjoint work:

- `w2A:p2`: iOS bridge.
- `w2A:p3`: macOS bridge and window wiring.
- `w2A:p4`: read-only document-type declaration review.
- `w2A:p5`: test feasibility, then app-product/test-host metadata correction.

All four settled done. No terminal model-request failure was observed, so no
request retry was needed. Root integrated comments, plists, README and specs.
Independent `apple_bridge_api` and `note_apple_final_check` reviews found and
resolved callback spelling, stale handler cleanup, late startup registration,
unsupported lifecycle assertions and controlled-Chinese comment issues.

Installed SDK evidence is under
`<flutter-ohos-sdk>/engine/src/flutter/shell/platform/darwin/`:

- iOS `framework/Headers/FlutterPlugin.h` declares publish/detach. Engine
  deallocation dispatches detach to published instances in `FlutterEngine.mm`.
- macOS `FlutterViewController.mm` starts the engine from `viewWillAppear`.
  `FlutterEngine.mm` stores messenger handlers before engine run.
- macOS `FlutterPluginMacOS.h` has no plugin detach hook. `FlutterAppDelegate`
  implements neither did-finish-launch nor will-terminate callbacks in this
  SDK. Plugin app-lifecycle forwarding uses notifications independently.

These are inspected API contracts, not compiled Swift evidence. The independent
final report is `note-apple-final-check-20261026.md`.

## Checks and limits

First mechanical check, repeated after final comments:

```text
python scripts/ste-lint-zh.py README.md README.zh-TW.md ios/Runner/AppDelegate.swift ios/Runner/Info.plist macos/Runner/AppDelegate.swift macos/Runner/MainFlutterWindow.swift macos/Runner/Info.plist
```

Exit0, zero violations. Manual review additionally checked raw sentence lengths,
one action per sentence and lifecycle claims. English spec prose is outside this
Chinese-lint result.

Python `plistlib` and ElementTree checks passed for both plists and the scheme.
Six structural checks include exact preservation of earlier plist values,
extension/MIME parity, iOS flags, scheme references, test-host paths and
replacement-only project preservation. Final ten file hashes are recorded in
`note-apple-source-evidence-20261026.json`. `git diff --check` passed.

This Windows host exposes no `swift`, `swiftc` or `xcodebuild` command. Swift
type-check, native handler tests and XCTest remain UNRUN. Template test stubs,
source-shape assertions and a duplicated queue model are not substitutes. Apple
Files/Finder cold/warm delivery, scoped read/write, Save As and embedded
entitlements still need an Apple host. No fresh Flutter suite ran in this batch.

## Host release correction

Grant663 is consumed. No execution was repeated. Global712 reaffirms the actual
terminal RELEASE672 and post-terminal update688 to C. The reaffirmation sender
exited0. Exact payload/pending-publisher terminal/active0 and restoration proof
remains in `note-actual-hap-evidence-20261026.json`.

Strict110s coordination remains FAILED_BUDGET. Payload29.522031s is not total
budget compliance. Late RELEASE672 arrived593.474s after ACK667; the later
726.359372s timestamp records durable terminal observation, not exact sender
exit UTC. Note holds no reservation. C owns queue reconciliation.

## Publication

Source changes are committed separately from target acceptance. The repository
has no configured Git remote. An attempted push cannot publish without the
user's actual remote; no remote is invented. The overall offline/target goal
remains active.

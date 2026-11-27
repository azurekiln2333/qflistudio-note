# Shared-core dependency confirmation

Current wave: 2026-11-28 03:30. Original confirmation received on 2026-11-26.

- Canonical repository: https://github.com/azurekiln2333/qflistudio-core.git
- Default branch: main
- E-drive sibling directory: E:/MyNewProjects/QFLIProjects/qflistudio-core
- Package/import identifier: qfli_studio_core
- Required target sibling path: ../qflistudio-core
- Approved final-wave revision: 8e031313ffc8d531c5a6b4d131f721f35da04c86. Core gate PASS confirmed by the 2026-11-28 03:30 second-wave ruling.
- Historical migration baseline: 476a30acee21dc486ee2849dd8064a7be665e4d5. The core coordinator reported run 45656065902 succeeded on that revision; this is not final-wave acceptance.
- The 2026-11-28 03:30 ruling releases the coordinated pin update and required consumer preparation. Source owns repairs and the gate; target only receives confirmed publications. Final done.json requires passing CI at the approved final core SHA.
- The core coordinator reports that no QFLINote files were inspected or changed, and no local build/test/install was run.

In a QFLINote workflow, check out both repositories into sibling directories with these names. Preserve the migrated pubspec paths and package name. The immutable core consumer-fixes.md and preparation source were read through the GitHub API at the approved wave SHA.

Invoke the absolute sibling `tool/ci/prepare_flutter_core.py` from Note's cwd after SDK setup and before pub, analysis, tests or builds. Pass `--flavor official` for official Flutter and `--flavor ohos` for the Flutter OHOS fork. Pass the actual Flutter SDK root and full framework SHA, and require PATH to use the same SDK. The helper derives core root from its own file and emits JSON on stdout; errors use stderr and exit 1. Retain both separately. Official mode performs the guarded runner-only view preparation. OHOS validates and preserves the native view.

Core now declares xterm directly at vendor/xterm. No Note xterm override is required; keep the re_editor override. Verify the actual post-pub core/re_editor/xterm/Flutter roots and record package-config/lock hashes. Synthetic audit-helper fixtures and package-only jobs are excluded from real-SDK preparation. No local execution or lock regeneration is authorized.

## Hosted failure locations forwarded to core

Observed with approved core 476a30a in Note hosted runs 45998337349 and
46011327362; these runs do not establish general compatibility of the core pin:

- `lib/remote_control/models/herdr.dart:753:7`: missing `UnicodeV11`.
- `lib/remote_control/models/herdr.dart:742`, `:746`, `:908`: num-to-int assignments.
- `lib/pages/auth/huawei_quick_login_view.dart:121:12`: undefined `OhosView` under official Flutter.
- Hosted `xterm-4.0.0/lib/src/ui/shortcut/shortcuts.dart:6:11`: incomplete OHOS platform switch.

The core owner identified consumer override inheritance as a separate resolution
contract: consumers must resolve core, vendored re_editor and vendored xterm from
the canonical sibling checkout. Capture package_config roots and actual SDK/ref
on GitHub during the approved bump wave. Do not generate a lock locally, fabricate
lock entries, cast core values or patch the sibling checkout.

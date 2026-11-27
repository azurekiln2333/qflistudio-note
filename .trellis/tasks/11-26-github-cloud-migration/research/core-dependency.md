# Shared-core dependency confirmation

Date received through Herdr: 2026-11-26

- Canonical repository: https://github.com/azurekiln2333/qflistudio-core.git
- Default branch: main
- E-drive sibling directory: E:/MyNewProjects/QFLIProjects/qflistudio-core
- Package/import identifier: qfli_studio_core
- Required target sibling path: ../qflistudio-core
- Approved migration revision: 476a30acee21dc486ee2849dd8064a7be665e4d5
- The core coordinator reports GitHub Actions run 45656065902 succeeded on that revision.
- The 2026-11-27 22:50 ruling supersedes the earlier completion rule. Note counts as migrated at the approved pin. Source owns repairs and the gate; target remains held. Core-caused compilation failures await the final core publication and coordinated CORE_REF bump. Final done.json requires passing CI at that final core SHA.
- The core coordinator reports that no QFLINote files were inspected or changed, and no local build/test/install was run.

In a QFLINote workflow, check out both repositories into sibling directories with these names. Change both old relative paths in the QFLINote pubspec as part of migration; keep the existing package name. Confirm that the workflow token can fetch the core repository before relying on it.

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

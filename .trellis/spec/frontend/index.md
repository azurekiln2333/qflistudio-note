# QFLINote frontend guidelines

QFLINote is an offline Markdown editor and preview app. `lib/main.dart` installs the Note profile; shared editor/explorer/content UI comes from the adjacent common-core package and has a separate owner.

## Guidelines

| Guide | Applies to |
|---|---|
| [Offline Note Contract](./offline-note-contract.md) | Resources, preview/export, unsaved diagnostics, Tools, authored content and tests |
| [Native Document Bridge](../backend/document-bridge.md) | Cross-layer open-with, URI permissions, IO and lifecycle |

## Pre-Development Checklist

Read the active task PRD/design/implementation plan and the Offline Note Contract before changing `lib/`, content assets or tests. Read the native contract when crossing URI/open/save boundaries. Coordinate shared-core changes with its owner before editing that repository.

Use the existing Markdown parser/renderers, `NoteStore` and product content repository. Keep exact source text through Tools and preview; new rendering behavior needs an authored expected-result regression.

## Quality Check

Run `dart analyze lib test tool`, `dart run tool/verify_note_content.dart` and `flutter test --no-pub --concurrency 1`. Review complete-library output, source fidelity, actual image decoding and real FunctionsTab/workspace interactions. Test narrow widths and large text where layout changes.

Record OHOS package compilation, signing and target execution separately. Inspect packaged assets with `tool/verify_note_package.py`; host renderer tests and an unsigned HAP cannot establish device acceptance.

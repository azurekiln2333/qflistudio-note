# QFLINote

[简体中文](README.md) | [繁體中文](README.zh-TW.md) | **English**

## Overview

QFLINote is an offline Markdown editor. Flutter provides the interface. A pure Dart parser processes Markdown.

This repository depends on the shared `qfli_studio_core` package. The core provides the project file explorer. It saves named workspaces.

## Features

- Documents: create notes, open local files, save edits and reopen recent files.
- Project editing: preview, outline and formatting controls share the main editor and its buffer.
- OHOS startup: a native progress bar follows local data loading before the ready page appears.
- Editing and preview: Markdown source highlighting with a preview that updates from your edits.
- Find and replace: plain-text and regular-expression searches with replacement.
- Outline and table of contents: heading navigation and TOC insertion at the cursor.
- Document statistics: word, line and paragraph counts.
- Table alignment: cell alignment based on the GFM delimiter row.
- Diagnostics: checks on unsaved Markdown and source markers. Select a diagnostic in the Problems panel to jump to its location.
- Output: a log of preview actions. Standalone documents retain up to 100 entries. Project output retains up to 128 Ki UTF-16 code units.
- HTML export: standalone HTML with inline styles and an option to copy HTML to the clipboard.
- File association: registration in the system's "Open with" options on Windows and Linux.
- Apple file types: Markdown declarations for iOS and macOS. System "Open with" acceptance remains unverified.
- Content library: 220 examples and 4 tutorials with 22 lessons in total.

## Platforms and limitations

The app blocks remote images and remote link navigation. HTML export does not depend on remote scripts or styles.

The app can load local images. It can open local Markdown links.
The document path determines the base directory for relative resources.
A content URI grant may not include the sibling directory, so relative images or links may fail to resolve.

Fenced code is displayed and highlighted. The app provides no runtime for fenced languages. Math and Mermaid remain source text.

The repository contains platform directories for Android, iOS, Linux, macOS, OHOS, Web and Windows. These directories do not establish device acceptance. OHOS device acceptance remains incomplete. Host tests do not replace device acceptance.

## Getting started

Use a Flutter SDK that includes Dart `>=3.11.5 <4.0.0`. OHOS targets require a Flutter toolchain with OHOS support.

Check out both repositories side by side:

```text
checkout-parent/
  qfli_studio_core/
    vendor/re_editor/
  qfli_note/
```

`pubspec.yaml` references `../qfli_studio_core`. The `dependency_overrides` section references `../qfli_studio_core/vendor/re_editor`.

Resolve dependencies from this repository's root:

```bash
flutter pub get
```

Run the app:

```bash
flutter run
```

Pass `-d <device-id>` to select a target.

## Checks

Run the host checks from this repository's root:

```bash
dart analyze lib test tool
flutter test --no-pub --concurrency 1
dart run tool/verify_note_content.dart
```

The content check covers every example and lesson. Missing, duplicate or mismatched items fail the check.

The native bridge check requires the DevEco SDK's `ets-loader` directory. Set `OHOS_ETS_LOADER` to that directory.

```bash
node tool/verify_native_document_bridges.cjs
```

The script loads the actual OHOS bridge source with mocked platform APIs. This check does not establish device behavior.

Check an ARM64 HAP with:

```bash
python tool/verify_note_package.py <hap> --abi arm64-v8a --report <report.json>
```

Use `--abi x86_64` for an x64 package. The package check proves resource contents and engine ABI only.

The [OHOS audit tools](tool/ohos/) cover builds, signing and evidence collection.
The build script requires a source manifest.
It binds the Flutter SDK path, Flutter version and engine revision.
It does not fully bind Node, JDK or OHPM.
Signing requires valid signing material.
Device acceptance also requires a connected target.
The audit package does not replace verification of the normal app.

## Layout

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | Product entry point |
| `lib/document/` | Document IO and file-open requests |
| `lib/markdown/` | Parsing, preview, export, highlighting and resource policy |
| `lib/workspace/` | Workspace, tools and Problems panel |
| `lib/content/` | Content models, manifest and validator |
| `lib/analysis/` | Shared-editor diagnostic adapter |
| `lib/audit/` | Separate device audit entry point |
| `assets/content/` | Example and tutorial JSON |
| `tool/` | Content, native bridge and package checks |
| `tool/ohos/` | OHOS audit scripts |
| `test/` | Host tests |
| `scripts/` | Chinese document checks |

## Contributing and license

Use Conventional Commits for commit messages. Keep facts consistent across all three READMEs. Preserve other contributors' uncommitted changes.

After editing Chinese prose, run the mechanical check first:

```bash
python scripts/ste-lint-zh.py README.md README.zh-TW.md
```

Then review each sentence for a single action, active voice and consistent terms.
Chinese instruction sentences must stay within 25 characters.
Explanations must stay within 40 characters.
Preserve confidence expressed by modal terms such as “可能” and “也许”.
The checker has limited coverage of Traditional Chinese word forms.

The repository provides no project-level `LICENSE` file. Content JSON records declare `CC-BY-4.0`. The content license does not establish a project license.

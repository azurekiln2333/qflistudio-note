# Core pure-Dart protocol distribution boundary

## Decision and evidence scope

The selected Core protocol libraries form a Flutter-free source closure. The accepted Core root package is not a standalone pure-Dart dependency that Note's isolated renderer can consume unchanged. A supported distribution boundary is still needed; do not create a Note-maintained second parser.

This record persists the completed exact-object inspection; it does not claim a new scan, build, dependency resolution or consumer adoption.

- Accepted Core implementation: `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`.
- Acceptance receipt commit: `0fff0893c8faee2d2a6f72d5c703d5d9acdbe74a`.
- Receipt path: `.trellis/tasks/12-03-cross-app-toolchains/research/accepted-merge-receipt.md`.
- Verified receipt blob: `2adbaa469ba2178c3a903ff133572d4a7ddf1ad5`.
- Received accepted runs: Core `47254204593`, consumer `47254204633`, both attempt 1. The receipt's lines 16–18 record those results; line 30 limits them to Core source, synchronization, tests, ArkTS compilation and consumer smoke checks. They do not establish Note driver integration.
- Note package evidence was read at `5ce91891fa967b781666a309455ca2c978edbbc6`. References below identify that exact source, not a claim about another worktree's live dependency resolution.
- Existing wire authority remains Next amendment 5 `67b384e0be946af43796852ceb920f15ee0b5c42`, design blob `40c81bc0e2da3c9339ecaab8c0069627d92c637a`. Distribution work adds no schema, protocol, error code, HTTP route or capability field.

## Exact three-file closure

For request/lease types plus host JSONL decoding, the Core source closure is exactly these three files at the accepted implementation:

| Core path | Exact Git blob | Imports |
| --- | --- | --- |
| `lib/interop/toolchain_protocol.dart` | `c5114340e56fba55cbc49e916b4769a8f2cf93c2` | `dart:convert`; `src/strict_json.dart` (`:4–6`). |
| `lib/interop/interop_jsonl.dart` | `19515652d62dd1005c841b81f34cf0f6e50b20fc` | `dart:async`, `dart:convert`, `dart:typed_data`; `src/strict_json.dart`; `toolchain_protocol.dart` (`:4–9`). |
| `lib/interop/src/strict_json.dart` | `bc17682b71e143083800ae02248c95fa6dc1853d` | `dart:convert` only (`:1`). |

There are no Flutter, `dart:ui`, third-party package, FFI or real process-launch imports in this closure. Request decoding alone needs only `toolchain_protocol.dart` and `src/strict_json.dart`; the third file is needed when consuming the host JSONL decoder/dispatcher.

`strict_json.dart` retains decoded duplicate-key checks and number lexemes (`:3–18,61–73,88–115`). It is part of the shared implementation, not permission for Note to fork or independently expose its internal API.

## Exact seven-file closure with capabilities

Adding capability decoding/canonicalization/catalog lookup extends the union to seven Core files. It retains the three above and adds:

| Core path | Exact Git blob | Imports |
| --- | --- | --- |
| `lib/interop/interop_capabilities.dart` | `67825f688f1d397e3a4e37a4b9b5fd81dc066c43` | `dart:typed_data`; `package:crypto/crypto.dart`; `src/capability_canonical_json.dart`; `src/strict_json.dart`; `toolchain_catalog.dart` (`:1–7`). |
| `lib/interop/src/capability_canonical_json.dart` | `2ae8515f1aa56edda642143bd86485f7c5c159ac` | `dart:convert`, `dart:typed_data`; `strict_json.dart` (`:1–4`). |
| `lib/interop/toolchain_catalog.dart` | `51ef4762d400a24e604369c9a40c5dd8c85f7cbd` | `src/toolchain_products.g.dart` (`:7`). |
| `lib/interop/src/toolchain_products.g.dart` | `b878d625a8aeef53840cda5690c49e3f5d6236ae` | No imports; generated identity rows. |

This is a seven-file **Core-owned** closure, not a claim that it has zero external dependencies. Its only external package import is `crypto`. Core declares `crypto: ^3.0.6` (`pubspec.yaml:26`); the accepted lock records `crypto 3.0.8` and `typed_data 1.4.0`. The external packages' recursive source implementations were not inspected in this review. Their exact dependency/SDK closure must be recorded and checked in any supported standalone distribution.

Capability canonicalization is not request syntax policy: its NUL/number restrictions are intentionally different (`src/capability_canonical_json.dart:6–10`). Reusing the shared source must preserve that separation.

## Why the current renderer cannot simply depend on Core

1. Core's root `pubspec.yaml:9–13` requires `flutter` and `flutter_localizations` from the Flutter SDK. It also declares plugin and wider IDE dependencies. Importing only pure files does not remove the dependency requirements of the declared root package.
2. Note's production package also declares Flutter and a sibling Core path (`pubspec.yaml:9–14`). That is an application dependency context, not a standalone driver distribution.
3. Note's isolated `tool/renderer/pubspec.yaml:4–9` declares Dart `>=3.11.5 <4.0.0`, `markdown 7.3.1` and `path 1.9.1` only. Its lock has no Core or crypto package (`tool/renderer/pubspec.lock:3–37`). Adding the full Core root as a normal path dependency would not preserve this package's current pure-Dart dependency boundary.
4. The existing renderer uses its own explicit source closure and package configuration. It neither implements nor promises the Next request/event protocol (`tool/renderer/src/backend_protocol.dart:25–28`). Do not silently broaden that private framing package into the production wire driver.

This is a packaging/distribution issue, not a need to increase Note's Dart SDK lower bound: both Note and Core currently declare `^3.11.5` at their root package (`pubspec.yaml:6–7`). Actual standalone resolution and compilation remain hosted checks, not results of this source review.

## Do not import the umbrella barrel in the driver

`package:qfli_studio_core/interop/interop_toolchain.dart` is the public Flutter consumer barrel, not a pure-Dart-only entry point:

- It exports `interop_snapshot_capture.dart` and `interop_snapshot_handler.dart` (`lib/interop/interop_toolchain.dart:10–12`).
- `interop_snapshot_handler.dart:1` directly imports `package:flutter/widgets.dart` and also references the run-dialog API.
- `interop_snapshot_capture.dart:3–5` imports editor `OpenFile` and file-encoding dependencies.

A standalone driver distribution must expose narrow supported protocol/capability entries without exporting editor/UI snapshot code. Avoiding the umbrella is necessary even after resolving the root-package issue.

## APIs needed by the Note driver versus the Next host

| Boundary | Shared API and remaining owner responsibility |
| --- | --- |
| Note driver request admission | `ToolchainRequestEnvelope.decode(bytes, compiledAbi: ...)` establishes structural protocol/session/lease correlation and compiled-ABI equality (`toolchain_protocol.dart:396–431`). Preserve the preaccept rejection tuple in the real driver. |
| Note driver portable semantics | `validateSemantics(limits:, stdinLength:)` runs after accepted/correlation. It does not validate filesystem ownership, negotiated capability, stdin policy or closed action-specific options (`:434–440`). Those remain real driver admission before action side effects. |
| Shared lease/capability values | Reuse `ToolchainLease` and, if needed at runtime, `ToolchainCapabilities.decode`, `canonicalUtf8`, `sha256` and isolated platform profiles. Keep installed/catalog identity verification separate from lexical package validity. |
| Next host event consumption | `ToolchainJsonlDecoder` validates accepted-first order, exact expected lease and typed events (`interop_jsonl.dart:133–167`). This is a host decoder, not a driver event writer. |
| Next host supervision | `ToolchainProcess`, injected `ToolchainLauncher` and `ToolchainDispatcher` preserve early output and separate result from confirmed cleanup (`interop_jsonl.dart:350–395,435–479`). They do not supply an Android launcher, installed-package verifier or process-tree cleanup implementation. |

The driver does not need the host JSONL dispatcher merely to parse a request. The accepted source supplies typed event definitions but no ready-made driver event writer. Define the smallest owner adapter around the frozen event grammar without introducing another JSON parser or inferring new event/schema fields.

`ToolchainRequestEnvelope.object` uses Core's strict JSON representation (`toolchain_protocol.dart:390–394`). The supported distribution must specify the public accessor/type surface required for Note's closed option validation. Do not solve a missing public surface by importing additional unreviewed `src/` modules, rewriting the strict parser, or changing wire shapes.

## Actionable minimal distribution request to Core

Request **one supported route**, not parallel competing parser implementations:

### Preferred: Core-owned pure-Dart package

- Package the existing narrow source closure under a Flutter-free package manifest, with a supported protocol entry point and optional capability/catalog/host-JSONL entry points.
- Keep one authoritative parser/canonicalizer implementation; the Flutter Core package and standalone consumers use the same implementation rather than maintained copies.
- Declare SDK and exact resolved dependency inputs, including crypto when capabilities are included. Do not re-export the Flutter umbrella or editor/receiver UI hooks.
- Record the originating accepted Core revision and the reviewed distribution revision. Run pure-Dart package resolution, analysis/tests and the standalone compiler route on GitHub-hosted runners.

### Alternative: Core-owned exact-source export/synchronization

- Explicitly support the two-file request subset, three-file protocol/host subset and seven-file capability union above, preserving relative directories and exact implementation bytes.
- Supply an allowlisted immutable-source export, deterministic manifest with revision/file hashes, public import/accessor contract and a read-only `--check` that fails on missing/changed/unexpected files.
- Export the accepted generated catalog bytes or regenerate them through the Core-owned catalog workflow. Record dependencies and their lock inputs; never fabricate package mappings or suppress package/SDK guards.
- Keep exported sources mechanically synchronized and never locally modify a vendored parser. Hosted tests must exercise the same production strict JSON, canonical vectors, A46 and JSONL behavior from the exported consumer context.

Neither route exists as a complete supported Dart distribution in the accepted source. `tool/interop/generate_catalog.py:18–20,78–98` generates only catalog Dart/JSON outputs. `tool/interop/sync_ohos_receiver.py:19–22` exports only the ArkTS receiver tree. Neither tool distributes these Dart codecs.

Cross-directory relative imports can reach the existing pure files at a source level, but they are not an accepted package/export contract and do not establish dependency resolution, provenance or standalone runtime compatibility. Do not make a manual source copy, rewritten canonicalizer, duplicate parser or hand-built package configuration the production integration route.

## Next step and unchanged gates

Core acknowledged this distribution request on December 4, 2026. Its bounded
review is considering a Core-owned exact Git-blob export with a real pure-Dart
pubspec and deterministic manifest/check parity. No supported distribution or
new accepted green implementation pin has been delivered. Note keeps its current
source boundary until that reviewed route is available.

The concrete next step is a minimal distribution request covering the public request/lease/option-accessor surface, immutable source identity and hosted pure-Dart consumer checks. Choose whether capability decoding is needed in the driver or remains a hosted packaging step; do not pull the seven-file/crypto union into the renderer without that need.

Core source acceptance and Note's application dependency pin are distinct from adopting a standalone codec distribution. A Note pin-only change does not modify the isolated renderer's package graph. Core's source receipt does not prove a real Note driver, Note-owned A46 admission paths, Next-UID execution, product/extension byte identity or cleanup.

Keep Next amendment 5 as the wire authority. HTTP ownership/proof and other unfrozen proposals remain unadopted. Packaging work must not add routes, event fields, schema changes, defaults, product UI, capability advertisement or release claims.

This document is a source-only handoff. It adds no code, generator, workflow or dependency change. No generator, build, test, lint, analyzer, dependency installation, artifact download, Git mutation, GitHub operation or external message was performed to prepare it.

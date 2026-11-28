# Cloud CI inputs and package limits

Reviewed: 2026-11-27.
No build, test, package installation or artifact download ran in the source checkout.
All compiler and packaging steps execute in GitHub Actions.

## Immutable workflow actions and SDK refs

| Use | Upstream input | Pinned revision | Evidence |
| --- | --- | --- | --- |
| Checkout | actions/checkout v4.2.2 | `11bd71901bbe5b1630ceea73d27597364c9af683` | GitHub API tag commit |
| Upload artifact | actions/upload-artifact v4.6.2 | `ea165f8d65b6e75b540449e92b4886f43607fa02` | GitHub API tag commit |
| Download artifact | actions/download-artifact v4.3.0 | `d3f86a106a0bac45b974a628896c90dbdf5c8093` | GitHub API tag commit |
| Flutter setup | subosito/flutter-action v2.20.0 | `395322a6cded4e9ed503aebd4cc1965625f8e59a` | GitHub API tag commit |
| Java setup | actions/setup-java v4.7.1 | `c5195efecf7bdfc987ee8bae7a71cb8b11521c00` | GitHub API tag commit |
| Python setup | actions/setup-python v5.6.0 | `a26af69be951a213d495a4c3e4e4022e16d87065` | Official GitHub release and linked commit. Selects Python 3.12 and logs the resolved patch version. |
| Official Flutter | 3.50.1 | `ae9b586f34a8443573f82ef57c3bf914a908cbf7` | `flutter/flutter` tag `3.50.1` resolves to commit |
| Shared core | Approved final wave | `8e031313ffc8d531c5a6b4d131f721f35da04c86` | 2026-11-28 03:30 ruling and core gate PASS. Required hosted preparation and final-SHA CI follow core-dependency.md. |
| OHOS Flutter | 3.41.10-ohos-1.0.1 | `adaf911c35c9136a7d18fc424d714c9ec7724e60` | `zhongdaiqi/flutter_flutter` commit |
| OHOS Flutter engine | Fork `bin/internal/engine.version` | `42d3d75a56efe1a2e9902f52dc8006099c45d937` | GitHub Contents API for the exact fork commit. Blob SHA `60d29e1828723fa44284f192cc47ef499e5ce648`. |

The earlier proposed engine value `f6344b75dcf861d8bf1f1322780b8811f982e31a` does not match the pinned fork's `engine.version`.
The caller passes the exact fork value above.
The OHOS reusable workflow owner is coordinating the matching field.

The candidate workflow uses only `workflow_dispatch`.
It calls the OHOS reusable job with the immutable Note SHA and approved final-wave core SHA.
Other inputs are the OHOS Flutter commit/version/engine and `ohos-arm64`.
It passes no signing secrets.
Expected signing state is `candidate-unsigned`.
The approved wave requires explicit core preparation in each real-SDK producer.
Final CI remains pending until observed at that pin.

## Independent hosted audit helper checks

- `cloud-validation.yml` adds an independent `audit-helpers` matrix on `ubuntu-24.04` and `windows-2022`.
  It has no dependency on the Flutter job, native builds or packaging.
  Matrix `fail-fast: false` preserves both platform results.
  The existing Flutter job and workflow triggers remain unchanged.
- Both jobs check out Note and the approved immutable core baseline.
  Their paths are `QFLIProjects/qflistudio-note` and `QFLIProjects/qflistudio-core`.
  Repository permissions are `contents: read`.
  Both checkouts disable credential persistence.
  No signing secrets are passed.
- The pinned Python setup action selects Python 3.12.
  Each runner records its resolved interpreter version.
  `python -m compileall -q -f tool/ci` compiles CI helper source remotely without importing or executing the packaging pipeline.
  This provides an early syntax check for OHOS pipeline edits without installing Flutter, HarmonyOS tools or Python dependencies.
- Existing collector regressions build a manifest from the checkout and require package-root metadata.
  The job writes explicitly test-only ignored `.dart_tool/package_config.json` and `ohos/local.properties`.
  These point core/editor roots at the actual pinned checkout and Flutter at a synthetic directory under `RUNNER_TEMP`.
  No SDK binaries are installed.
  These fixtures support unchanged helper assertions.
  They do not prove a real SDK resolution, build or device result.
- Both runners execute the exact existing discovery command: `python -m unittest discover -s tool/ohos -p test_*.py -v`.
  Windows explicitly requires PowerShell 7 and verifies that Python can locate it.
  The existing Windows-only signer preflight regressions therefore invoke the real PowerShell script rather than skipping for an absent interpreter.
  Linux retains the tests' existing Windows-only skip condition.
  No test source or assertions are changed.
- Bash steps use `set -euo pipefail` when capturing syntax and unittest output through `tee`.
  There is no `continue-on-error`.
  A compiler, fixture or regression failure fails that matrix job.
  The artifact step uses `always()`.
  It keeps per-platform Python, syntax, fixture, unittest and Windows PowerShell diagnostics for 3 days under `qflistudio-note-audit-helpers-<runner>-diagnostics`.
- The early signer SDK-path preflight regression is assigned to the OHOS source owner.
  This workflow exposes any remaining failure.
  It does not patch the signer, alter expected errors or suppress the regression.
  Both matrix results and the syntax gate remain unverified until GitHub Actions runs them.
  No local compilation or test command ran.

## Native artifacts and installer formats

- `native-artifacts.yml` checks out Note and core as siblings under `QFLIProjects/`.
  It runs `flutter pub get` on the hosted runner.
  It regenerates only missing ignored wrapper/Podfile inputs and compiles each real platform target.
- Transport artifacts bind source, core, Flutter revisions and SHA-256 values.
  The artifact contains only a platform bundle/package plus JSON provenance.
  It does not label a raw build directory as an installer.
- The three-day intermediate artifact contains Flutter compilation intermediates and a bounded sample of native compiler/linker products.
  It also contains regenerated native registration files, checksums and diagnostics.
  It excludes SDK and package caches.
  The selector caps native compiler output at 2,000 files and 128 MiB.
- Fourteen-day transport/candidate artifacts contain the checksummed transport, genuine installer formats and candidate metadata.
  A failed native platform does not suppress packaging evidence from other platforms.
  The corresponding package job fails when its own transport is absent or invalid.
- Windows uses Inno Setup 7.1.1 x64 from immutable release asset ID `686090386`.
  The recipe emits an EXE installer with an uninstall entry.
  The upstream release asset does not publish an API SHA-256 digest.
  The job checks asset ID, filename and size, then records a calculated checksum.
  No Authenticode key is configured.
- Linux uses AppImageKit's x86_64 appimagetool release asset ID `98605504` to emit a type-2 AppImage.
  The upstream release asset does not publish an API SHA-256 digest.
  The job checks asset ID, filename and size, then records a calculated checksum.
  The output targets the hosted Ubuntu 24.04 baseline and needs compatible GTK/glibc.
- macOS uses `hdiutil` to create and verify a DMG around the actual app bundle.
  No Developer ID or notarization credentials are configured.
- iOS uses Flutter `--no-codesign` output to make a real IPA ZIP with `Payload/Runner.app`.
  Flutter's pinned source reports that codesigning-disabled builds skip IPA export.
  The custom ZIP is explicitly unsigned and non-installable without Apple signing and provisioning.
  It is not an App Store export.
- Android emits APK and AAB.
  The checked-in Gradle config signs release builds with the debug config.
  Those files are debug-key candidates only, not production or store packages.
- OHOS must emit a real HAP and attempt the Flutter fork's real App Pack build independently.
  The caller keeps the HAP output path stable.
  It includes a `.app` only if the reusable job verifies the emitted package.
  Absence must be represented in provenance and the blocker output.

## Runner and validation constraints

- Native CI uses GitHub-hosted `ubuntu-24.04`, `windows-2022`, and `macos-15` runners with read-only repository permissions.
  Builds regenerate required Dart/plugin platform files remotely and record checksums.
- This repository has no Actions secrets or self-hosted runners.
  Missing signing credentials cannot produce production releases.
  Workflow summaries and per-package JSON state the signing limits.
  They must not claim production readiness.
- The task's official-capacity review reports 14 GB storage for the standard hosted Linux runner.
  The HarmonyOS CLI guide reports a 100 GB disk recommendation.
  The user chose one standard-hosted OHOS attempt.
  The reusable workflow must measure free bytes before/after runner-local cleanup and fail clearly on capacity exhaustion.
  It must not claim the runner satisfies the recommendation.
- The native OHOS document bridge verifier `tool/verify_native_document_bridges.cjs` runs once inside `.github/workflows/ohos-build.yml`.
  It runs after the pinned HarmonyOS CLT download, extraction and API-level check.
  The reusable job resolves the ETS loader from that pinned SDK.
  It records `dist/ohos/diagnostics/native-document-bridge-verification.json` plus `logs/native-document-bridge-verification.log` in the three-day diagnostics artifact.
  The fast official-Flutter workflow does not invoke this SDK-dependent verifier.
- The Android native artifact build stays on `ubuntu-24.04` and emits APK/AAB transport.
  A separate `windows-2022` job builds the Debug APK only to materialize the exact debug Flutter embedding.
  It runs the existing Kotlin negative-control harness and stages its result/logs under the three-day diagnostics artifact.
  GitHub's Windows 2022 runner-image README lists Kotlin 2.4.21 and an Android SDK.
  The job resolves the actual Kotlin compiler, SDK `android.jar`, Gradle debug embedding, and AndroidX jars at runtime.
  It fails clearly when a path/dependency is absent.
  This is host handler evidence, not device acceptance.
- No local build, test, analyzer, SDK install, dependency install, emulator or artifact download is permitted.
  Static review does not establish cloud run success.

## Current explicit blockers

1. The OHOS reusable workflow now exists at `.github/workflows/ohos-build.yml` and uses the documented required inputs and output paths.
   Static integration still needs review, and no hosted run has validated those contracts yet.
2. The personal repository has no signing secrets.
   All packages are candidates.
   iOS is explicitly non-installable and Android packages use the checked-in debug-signing configuration.
3. The standard OHOS runner may lack capacity for the pinned CLT/API.
   Record telemetry and report the blocker if HAP or App Pack generation fails.
4. The Android Kotlin offline-bridge check now runs on the Windows hosted runner after Android Gradle dependency resolution.
   Hosted paths, dependencies and the negative control remain unverified until a cloud run.
5. AppImageKit and Inno Setup upstream release assets lack published SHA-256 digests in the queried release API.
   Jobs bind asset ID/name/size and record local calculated SHA-256, but this is weaker than a published verified digest.
6. No GitHub Actions run has yet validated workflow syntax, downloads, package paths, or runner assumptions.
   Main must perform static integration review and hosted runs before accepting candidate outputs.

# Source repair round after accepted migration

## Authority and checkpoint

The 2026-11-27 22:50 ruling accepts Note as migrated for the core release.
Source w5Z:p1 remains the sole writer and gate owner. Target w6S:p1 is held.
It may fast-forward only after a confirmed gate PASS and must not edit or push.
Final `done.json` requires passing CI at wave-approved core
`8e031313ffc8d531c5a6b4d131f721f35da04c86` under the 2026-11-28 03:30 ruling.
The wave updates pins and required hosted preparation; it does not change the
assertion/native repair source boundaries recorded below. See core-dependency.md
for the exact consumer contract. Prior run evidence remains attributed to its
original core and Note revisions.
The prior blocked record is retained as `blocked-1.json` outside Git.

Published checkpoint: `bcd7c879d32ac95327f069b5d6fac5932c76765d`, tree
`39170ce38fe662618d177b4a0c0f90af47758f7e`. Independent receiver ACK covered
588 path/mode/blob entries, clean source/target, 204 portable files, 80 raw-equal
files and 508 line-ending-only differences with no other difference. This is
historical checkpoint evidence while the source repair worktree changes.

## Hosted evidence

Cloud validation run `46011327362` at the checkpoint fixed the analyzer warning.
Both audit-helper runners passed and the content verifier passed 220 examples.
Flutter reported 383 passes and eight failure entries. Five test files could not
compile with pinned core; three assertions failed. Documentation lint was not
reached. No prior published baseline exists to waive these failures.

| Assertion location | Observed failure | Required behavior |
| --- | --- | --- |
| `test/markdown_offline_test.dart:246:7` | Windows drive URI became `/C:/docs/a.png` | Preserve the expected Windows file path across host platforms |
| `test/markdown_offline_test.dart:345:7` | Encoded backslash network spelling became an accepted file URI | Preserve rejection and return null |
| `test/note_recent_offline_test.dart:136:7` | Expected recent filename widget absent | Preserve the existing UNC rejection/removal display contract |

App installer run `45998337349` belongs to the earlier `47c03bb6` checkpoint.
Its native configuration failures remain relevant until repaired and rechecked:

- Android release and Windows harness: Gradle 8.14.0 is below the pinned Flutter
  minimum 9.3.1. Select a documented compatible Gradle/AGP/Kotlin/JDK tuple.
- Linux: missing `libsecret-1>=0.18.4`; provide its hosted development package.
- macOS: native preparation expected a Podfile the pinned seed did not generate.
  Supply a real pinned-template CocoaPods configuration.
- iOS: the existing `--no-codesign` build emitted team/profile guidance after
  Xcode. Capture verbose underlying diagnostics before assigning a signing cause.
  Keep unsigned candidates and never invent a team or provisioning profile.
- Windows/OHOS: core compilation errors are forwarded to the core owner; see
  `core-dependency.md`. Do not repair sibling source or change the pin unilaterally.

OHOS disk capacity was sufficient in the observed job: 93,056,679,936 bytes free
before cleanup and 115,564,326,912 after. The native document bridge verifier
passed. These observations do not establish HAP/App Pack acceptance.
No native transport or candidate installer was produced. Missing-transport
package failures are downstream of native failures. Artifact evidence is metadata
only, with diagnostics retained for three days. Nothing was downloaded locally.

## Change ownership and verification

P3 owns the smallest product source changes that satisfy the three existing
assertions. P4 owns Android configuration, Linux workflow prerequisites and native
preparation. P6 owns Apple configuration and native-build diagnostics. P5 monitors
hosted CI and reviews evidence. Main integrates planning/specs, reviews stable
handoffs, commits, submits the gate and coordinates target parity/ACK.

Preserve every assertion. Preserve pre-edit originals in the external dated
backup. Record stable source hashes and static review before publication. This
report records source repairs before hosted acceptance. New runs must use the
exact newly published Note SHA.

### Frozen assertion repair and independent review

P3 changed only `lib/markdown/md_resource_policy.dart` and
`lib/document/note_document.dart` (+18/-4). P5 independently accepted the frozen
source statically. Main confirmed matching source and unchanged test hashes.

| Source | Raw-byte SHA-256 |
| --- | --- |
| `lib/markdown/md_resource_policy.dart` | `668557270e7a3be0498766ccb3e907ab571c9c3e7e7a4277c42b744601e5d67f` |
| `lib/document/note_document.dart` | `65802d5df61d5cbbfb8fbc508317b793177255f7894f5e4f0a0506839cfd9c43` |

Explicit Windows conversion and URI serialization preserve drive paths across
host platforms. Windows conversion rejects embedded encoded backslashes through
the existing null catch. Windows basename selection fixes the persisted UNC entry
display without changing its stored path or IO rejection. No import, API or
dependency changed. The three reviewed test files are unchanged. This static
approval is not a passing hosted assertion result.

### Frozen Android/Linux repair

P4 aligned Android with pinned Flutter `ae9b586` template values: Gradle 9.5.0,
AGP 9.3.1 and Kotlin 2.4.20. The hosted JDK and Java/Kotlin targets remain 17.
Typed `compilerOptions` replaces deprecated `kotlinOptions`. Documented
`android.builtInKotlin=false` and `android.newDsl=false` retain the supported
Flutter compatibility path without skipping dependency validation.

Native preparation checks the exact tuple, Java/Kotlin targets, compatibility
flags and Flutter source block before seed creation or wrapper permission changes.
The Linux runner installs `libsecret-1-dev` and requires libsecret-1 >= 0.18.4.
Android release stays on Linux; the independent debug harness stays on Windows.
Transport/intermediate retention and failure propagation are unchanged. Android
release still uses the existing debug key and remains a non-production candidate.

| Frozen source | Raw-byte SHA-256 |
| --- | --- |
| `android/gradle/wrapper/gradle-wrapper.properties` | `b6af85f4d33860b32baaa0b95368061157e4374b190b81cb658f8757b2db88df` |
| `android/settings.gradle.kts` | `fd28aa10f4f4f4d8adb544e83b8c7c80b27fb4425044f951f6a5434d01d0b8bb` |
| `android/gradle.properties` | `3494b1a6309f270201e01ce7108e0558661152d88ba9073cc5b3c16083d98501` |
| `android/app/build.gradle.kts` | `e020ce66910bebacc16046826613983d9b2a604fcfb84ec00b74e25c39e5f4f5` |
| `.github/workflows/native-artifacts.yml` | `76c3c413360c9661c33e862d5c54e126145fdf396969920dfbb0025f98f55d8a` |
| `tool/ci/prepare_native.py` | `5b85c9f38673f2d225f9b07aafc142fd396b01559d2b66680ee9b8b6c98615c8` |

Main verified all six raw hashes against the handoff. Runtime compatibility still
requires the repaired commit's hosted run. The selected tuple comes from the
exact pinned Flutter source, not a claim of successful local execution.
The final guard also rejects any deprecated `kotlinOptions` block. P3 independently
rechecked this final hash set and accepted it statically.

### Frozen Apple repair and independent review

P6 added the real macOS Podfile from the pinned Flutter template. Only the three
macOS Runner deployment fields changed in the Xcode project. Their minimum is
now 12.0, matching the Podfile/template; this raises the prior 10.15 support floor.
Existing native preparation preserves this checked-in Podfile.

iOS remains a real release device build with `--verbose --no-codesign`. The
helper retains at most an 8 MiB output tail with a truncation marker. On failure,
it queries effective Xcode settings and records categorical signing presence,
not team/profile/certificate values. Diagnostic-query failure does not replace
the original build failure. The existing always-upload path retains these
diagnostics for three days. The underlying iOS failure remains unresolved until
the next hosted run provides that evidence. No signing setting or team was added.

| Frozen source | Raw-byte SHA-256 |
| --- | --- |
| `macos/Podfile` | `3af2ae3ec5acf2f4fdc03eebcaea1b56215cb941f99a4fc2474351acdfa3d09d` |
| `macos/Runner.xcodeproj/project.pbxproj` | `a9cc8f4c0bbc5ba445ac5781017893198d3f51d4663e2eb15d9534fa2c28b385` |
| `tool/ci/build_native.py` | `9b7950f43c8944f1ee9ebe1becaf62c805d17192c0bc74647e8889a9f9f61477` |

Main and independent P3 review confirmed these hashes and the unchanged input
collector hash. Static review passed for the Apple set. No local code execution
or hosted success is claimed. All owners relinquished writes before integration.

Run all tests, compilation, analysis and package generation on GitHub. After the
core owner publishes its final revision, capture actual dependency roots and SDK
refs on hosted runners during the coordinated bump. Do not generate a lock locally
or fabricate package metadata as production evidence. Refresh target parity and
receiver ACK after every new gate PASS; keep cleanup inventory-only.

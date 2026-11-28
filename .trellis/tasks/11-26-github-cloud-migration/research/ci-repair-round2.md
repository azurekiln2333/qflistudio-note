# Source repair round after accepted migration

## Hosted stage evidence at 31a837be

Published Note `31a837be3d0c0f3e139dcc0e81712bf7b2cd4e60` passed the gate.
Its tree is `9a45ab628fc7ea84ad3690dfd431f2f250277b1c`.
Independent receiver ACK and parity completed on 2026-11-29.
Both clean snapshots match all 591 entries and 205 portable files.
All 492 distinct blobs match. Raw differences remain line endings only.
Core remains `8e031313ffc8d531c5a6b4d131f721f35da04c86`.

Validation `46162019642`, attempt 1, passed all three jobs.
Flutter passed 433 tests. Content passed 220 examples and 22 lessons.
Analysis, documentation lint and both 46-case audit suites passed.
Ubuntu skipped the 13 Windows-only fixtures. Windows used PowerShell 7.
Installer `46163220402`, attempt 1, ended with 11 successes and two failures.
All five official native and candidate package pipelines passed.
OHOS job `141034961467` failed strict equality before HAP staging.
Summary job `141037487745` correctly failed. App Pack was not reached.

| Candidate | Package-file SHA-256 |
| --- | --- |
| Android AAB | `31d5b08151ff9213976b1ae2e52d31abdaa76b781a480ea499ea743fdbb87300` |
| Android APK | `c0e24cdc547cdc67d3afc56288291ed0fefae98b2a14f5df56c815421d7b8998` |
| macOS DMG | `a3bf38af72f03ae485f54f14a318d405c6996e21ab7900b7d564b7c33ac95ad9` |
| iOS IPA | `2605cddd90f122e8891e77cc6102e738f60d2935e8409caefe788c63513962b4` |
| Linux AppImage | `3c2b83a24cfd1b40372c17e4edb7421b81e74ce1590b257c97756450c7cd73f9` |
| Windows EXE | `d6fbf849a73825d82c0817ccdd976e79811b40b26043d96571ca5a8cf84ff8c1` |

Candidate artifacts expire on 2026-12-12 and retain 14 days on GitHub.
All retain `installable=false` and `productionReady=false`.
Android uses the runner debug key. iOS remains unsigned and non-installable.
macOS lacks Developer ID/notarization. Windows lacks Authenticode.
Linux is unsigned. Device acceptance remains unverified on all platforms.

The diagnostic change exposed one entry FlutterTask and later entry tasks:
`ProcessLibs`, `DoNativeStrip`, `CacheNativeLibs`, then `PackageHap`.
The AOT generator also ran with `--strip` before these packaging tasks.
That earlier option did not make its bytes equal to the final member.

| Observed stage | SHA-256 |
| --- | --- |
| AOT, module and intermediate `libs` | `fb6b5d56df2bf1fef32ec1e1e21d8baadcdb60c30fef74e7a1d7f05463b98afe` |
| Independent `stripped_native_libs` and sole HAP member | `02bd1da438dce4113390eba33de94d88b17d3d288a8e5d8583e730beb4ccb635` |
| Whole HAP | `b52f15ecba3de705dea612a8509595e001e4c607c7d82f4c9a21bfb1971a7a62` |

Each library is 16,745,392 bytes. The HAP is 48,591,979 bytes.
The module and member differ at 91 bytes, from offset 16744594 to 16745328.
Their first 64 bytes match. The bounded windows show section-name differences.
The probed native-asset libapp path is absent.
Post-core-verification hashes are unchanged.
The exact native-strip executable and implementation were not captured.
Task order and stage hashes support the input-stage correction.
They do not establish the uncaptured transform command or algorithm.

The expected packaging input is the independent file at:
`ohos/entry/build/default/intermediates/stripped_native_libs/default/<ABI>/libapp.so`.
It was absent before HAP build and present afterwards with the member's hash.
The hosted cleanup removes the entry build tree before this build.
The proposed repair requires this exact nonempty file and rejects symlinks.
It keeps the original module requirement and module/member diagnostics.
The strict verifier compares the packaging-stage input with the HAP member.
Missing input or unequal hashes remain fatal. There is no fallback input.
Expected bytes never come from the HAP. Core and signing gates remain unchanged.
The retained module binary and its provenance keep their original meaning.

The complete hosted OHOS log has SHA-256
`bf74d2a8c0729e8e892aefea80d3b13266e58c010f5504a6c06fee3320e6aa47`.
The extracted diagnostic JSON has SHA-256
`59ac7c970449c70c5df7bb1bc84d417936e7d6d19724a855f65d1e7fa0a13ac1`.
The independent receiver receipt has SHA-256
`bf2d555d5fa0971c4ee45367354ac632f4461ec2dbd37a84d4b64e7c6c80f032`.
The complete hosted receipt has SHA-256
`76095d6b8f84b1b10e30825070b2ff848933ed87daad31fcee02a17ed7f16be4`.
These identify external text evidence. No artifact payload was downloaded.
The repair needs independent review and new-SHA hosted acceptance.
All candidate signing and device limitations remain open.

## Hosted follow-up at 81c77c0

Published Note `81c77c0a8508021ba9a1e141db23e3a2b6a7aca0` passed the gate.
Its tree is `5a17ccef1b58a13ae27608c957b61c1ecd24cce1`.
Independent source and receiver comparisons matched 591 tracked entries.
Both checkpoints were clean, with 205 portable Trellis and skill files.
Raw comparison found 80 equal files and 511 line-ending-only differences.
Core remains `8e031313ffc8d531c5a6b4d131f721f35da04c86`.

Validation `46113301796`, attempt 1, passed all three jobs.
Flutter passed 433 tests. Content checks passed 220 examples.
The analyzer and documentation lint passed.
The Windows audit job ran all 46 helper tests with actual PowerShell 7.
Ubuntu considered the same suite and skipped 13 Windows-only cases.

Installer `46148161687`, attempt 1, ended with 11 successful jobs.
OHOS job `140988670349` and summary job `140991202598` failed.
All five official native producers and candidate package jobs passed.
The independent Windows Android harness also passed.
It retained 23 handler assertions and the expected negative control.
The exact JDK selector resolved to Temurin runtime `21.0.13+9-LTS`.
Java, JAVA_HOME and Flutter's JDK configuration agreed on both runners.

| Candidate | Package-file SHA-256 |
| --- | --- |
| Android AAB | `6e02dd0424f44cf9487951f2ee93a919efe96bf87397b87b32231cd1675fe0ef` |
| Android APK | `63db03a3e07d2fd10b9cc18b14000b9dca77b9e7e5ad23eea225f0acd16e693f` |
| macOS DMG | `51f276b4e9383274a2741741ee1ad53008d1591eadafa286ae10f412949fa2bf` |
| iOS IPA | `042e6b1f2a1860340df45442db3d5b97bc229f7f01b46aa238b263657e15de4b` |
| Linux AppImage | `a6e557bfc2b97c3e9624fa54e9eecd0f622e39e397e70eb21ca1936dcf673359` |
| Windows EXE | `d59771db5725440a6e50fb8785152f6e0a7a31af0278ed7e55f748c07a51a450` |

These are file hashes from hosted provenance, not artifact ZIP digests.
All candidates retain `installable=false` and `productionReady=false`.
Android uses an ephemeral debug key. iOS remains unsigned and non-installable.
macOS lacks Developer ID and notarization. Windows lacks Authenticode.
Linux remains unsigned. No device or production acceptance is implied.
Candidate and native transport artifacts retain 14 days on GitHub.
Diagnostics and intermediate artifacts retain three days.

The OHOS HAP contains one exact `libs/arm64-v8a/libapp.so` member.
It and `ohos/entry/libs/arm64-v8a/libapp.so` are 16,745,392 bytes.
Their hashes differ:

- Module input: `fb6b5d56df2bf1fef32ec1e1e21d8baadcdb60c30fef74e7a1d7f05463b98afe`.
- HAP member: `02bd1da438dce4113390eba33de94d88b17d3d288a8e5d8583e730beb4ccb635`.
- Whole HAP: `8d4c18a5fe65aabac357d61027668bce21e643b04504de72acf201fd659da6fa`.

Strict equality failed before candidate staging and App Pack execution.
No OHOS candidate artifact exists. Disk capacity was sufficient in this run.
The completed log exposes no native transform command or stage hashes.
The sole matching member rules out member ambiguity for this run.
Equal sizes do not establish stripping or any other transformation.

The next helper change collects bounded HAP-stage and tool identity evidence.
It adds verbose build output and bounded byte-difference metadata.
It retains the same independent module input and fatal checksum comparison.
It does not derive expected bytes from the HAP or alter the pinned core.
New source requires a new gated SHA and actual hosted validation.
Six-platform completion remains open. No local validation or artifact download ran.

## Hosted follow-up at eb033c0

Published Note `eb033c062fe0689d18895b1888d195b7d7ec9ad1` passed the gate and
independent receiver parity at tree `394f7af745acf1e669f10dea72144801830b4eec`.
Both clean checkpoints matched 591 tracked entries and 205 portable files.
Core remains `8e031313ffc8d531c5a6b4d131f721f35da04c86`.

Validation `46085918727` passed all 433 Flutter tests, analyzer, content checks
and both audit-helper jobs. The strict capsule and phone-workspace tests pass.
Controlled-language lint then reported 27 findings in `research/ci-implementation.md`.
Its checker also counts English prose. Shorten physical lines and remove prose
semicolons while retaining code references, numbers and historical limitations.

Installer `46086189285` passed Linux, Windows, iOS and macOS native transports
and candidate packages. They remain unsigned/non-production, with iOS
non-installable. Android's producer and Windows harness stopped at setup-java.
The action requires exact build metadata, so select `21.0.13+9.0.LTS` from its
catalog for the same Temurin runtime. Keep target 17 bytecode and every harness
assertion. No Android build or harness assertion ran in that attempt.

OHOS compiled an unsigned HAP and cleared the earlier runtime-HAR check.
The strict packaged `libapp.so` checksum differed from the selected regenerated
library. No HAP or App Pack was accepted. Diagnose the exact generated path and
packaging transformation before changing evidence selection. Keep integrity
checks strict. These deterministic failures do not justify infrastructure retries.

The pinned plugin copies AOT output into the entry module without changing bytes.
Existing hosted logs omit the selected archive member and both file digests.
They do not prove stripping, wrong member selection or another transformation.
The next helper delta only records pre-comparison checksum diagnostics.
It retains the existing selected input, member ordering and strict comparison.
The JSON records the requested ABI, relative input/HAP paths, sizes and hashes.
It lists every matching member and identifies the selected member.
Both hashes also appear in the mismatch error. Candidate staging remains blocked.
The new run must establish the missing facts before any corrective path change.

The next source changes need a new gated SHA, hosted results and refreshed
receiver parity. The earlier checkpoint and all run evidence remain preserved.

## Hosted follow-up at 845fe879

Published Note `845fe879edf23dc2a4a6567ac0f34f2dcbcd76df` uses approved core
`8e031313ffc8d531c5a6b4d131f721f35da04c86`. Gate, target parity and independent
receiver ACK passed with 591 tracked files and 205 portable files. Earlier
sections retain their exact historical scope.

Validation `46061127018`, job `140715379711`, passed core preparation and actual
vendored dependency-root checks. The old compilation/load errors cleared. It
reported 430 passes and three assertion failures. Two require a circular Markdown
badge while core's current widget explicitly renders a capsule. The third uses a
phone-only observer and tree/minimize controls on the large-screen workspace.
At 1100x850, automatic selection uses desktop, which omits EditorProblemsBar
and those controls. The frozen fixture selects `AppFormFactor.phone` explicitly,
preserving every assertion and interaction. No product restoration defect was
proven. The 2026-11-28 07:25 ruling resolves badge geometry as described below.

Installer `46062063735` produced the Linux unsigned AppImage candidate, SHA256
`54c88eefbef3ceedbf20a8c61acfe3fff680791013fac8a5086a2b6dbfeae9b8`.
Installation and production signing were not verified. Other actual failures
define the next source repair boundaries:

- Android lint called Java 21 `List.removeLast` under JDK 17. Keep the pinned
  Gradle/plugin tuple, target 17 bytecode and lint; run tools with pinned JDK 21.
  The Windows debug APK built, but the harness's unnamed input guard failed.
  The log did not identify which input was empty. The repair resolves the image's
  PATH Kotlin compiler and reports each missing input by name.
- Windows log replay failed on the U+221A square-root symbol under a legacy Python
  console encoding. Use UTF-8 without changing retained child log bytes or exit handling.
- iOS compiled unsigned Runner.app (reported 41.3 MB), then its evidence collector
  searched the wrong directory. Query the actual target object root in DerivedData
  and collect bounded real outputs. This is not evidence of a signing failure.
- macOS pod installation succeeded, but checked-in Flutter xcconfigs omitted
  CocoaPods imports. Restore the pinned setup include edges and verify effective
  Release/Profile settings before native transport is accepted.
- OHOS preserved its native view, verified vendored roots and compiled a HAP
  (reported 48.6 MB), then required a runtime HAR that this plugin route does not
  generate. Verify exact SDK runtime inputs in place plus packaged libflutter.so;
  retain project intermediates without archiving the SDK.

These are source repairs pending a new gated SHA and hosted results. No local
build, test, analyzer, build helper, install or artifact download ran. Strict package
inspection, real compiler evidence, signing limits and failure propagation remain.

### Frozen post-845 source set

The native workflow, Windows/Apple helper and two CocoaPods includes passed P3
independent static review. P4 independently accepted the OHOS delta. The workspace
fixture passed independent static review with every assertion, interaction and
1100x850 size unchanged. These hashes identify working files before Git's text
normalization. Passing hosted checks remain required on the new published SHA.

| Source | Raw-byte SHA-256 |
| --- | --- |
| `.github/workflows/native-artifacts.yml` | `f62cd6b5de539078e0c83bf4cacba1acee8141f5bf65a5c5e08dbe1980c988cf` |
| `tool/ci/build_native.py` | `9a4fad824c4693b7d625d82c72753ee47fbedbb94e189bb2a515738a80790333` |
| `macos/Flutter/Flutter-Debug.xcconfig` | `802714a37a8fd3065fb3d8e21cbcfbb3147c7ad25f25934b64590085aa9f5b28` |
| `macos/Flutter/Flutter-Release.xcconfig` | `d575f436f8bab30d7096792396e73b65db242edc01913c4123d2c29e713b3a6d` |
| `tool/ci/ohos_pipeline.py` | `4df61ea09b6516b3b5fff61228faf0b52bb635f4d45cd6d9e86837667e3a4730` |
| `test/note_named_workspace_test.dart` | `449f8a9f393e846f9c2f90485d92d02207a643607ce10aec4671988f969b5d89` |

### Approved capsule assertion contract

The 2026-11-28 07:25 ruling keeps Core's capsule at the approved wave-two pin.
Note's old circle predicate predates Core's capsule contract. Rename its helper
to `_expectCapsuleMarkdownBadge` and preserve every call site and assertion.
The helper still requires exactly one LanguageBadge with language `markdown`
and exactly one `MD` label. Its descendant predicate requires exactly one
Container with BoxDecoration, `BoxShape.rectangle`, and a border radius equal
to `BorderRadius.circular(badge.size / 2)`. No shape-agnostic or loose matcher
is allowed. This matches Core's capsule test without changing Core or product UI.

No passing validation result or six-platform package acceptance is claimed for
this source set. The new published SHA must pass the existing hosted suite.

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

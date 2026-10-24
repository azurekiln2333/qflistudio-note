# Isolated Note audit packaging and public SDK signing

Date: 2026-10-23 (Asia/Shanghai). Ownership: Note `tool/ohos/{build_note_audit.ps1,sign_note_audit.ps1,inspect_note_audit.py,test_inspect_note_audit.py,test_build_note_audit.ps1}` and this research file only. Other workers own target Dart sources, collector, product/native changes and shared core. No sibling repository, SDK or production signing identity is modified.

## Contract and implementation

The audit bundle is exactly `com.azurekiln.qfli.note.audit`, with explicit Flutter target `tool/note_device_audit_main.dart`. Architecture selection accepts `ohos-x64` and `ohos-arm64`; default output is ignored `build/note-audit/<architecture>/`. These are separate from the production Note identity and entrypoint.

The build invokes installed Hvigor `default@PackageHap --no-daemon` directly. This avoids the production `SignHap` task and never rewrites `ohos/build-profile.json5`. Only public AppScope/module metadata is temporarily changed: audit bundle name and removal of `ohos.permission.INTERNET`. Original bytes, timestamps and attributes are restored in `finally`. Unexpected concurrent edits are preserved, exact original public-metadata backups are retained in ignored build output, and the build refuses to publish a successful record.

An OS-level `FileStream` lock (`OpenOrCreate`, `ReadWrite`, `FileShare.None`) protects build/sign operations. Its filename intentionally remains after release: ownership follows the actual lock, so a stale file cannot masquerade as an active owner. A previous successful record is moved aside before a new build starts, preventing a failed build from publishing stale success.

Installed primary implementation inspected:

- `<flutter-ohos-sdk>/packages/flutter_tools/lib/src/ohos/hvigor.dart`, `_appendCommands`: `FLUTTER_TARGET`, `TARGET_PLATFORM`, build environment properties.
- `<flutter-ohos-sdk>/packages/flutter_tools/hvigor/src/plugin/flutter-hvigor-plugin.ts`, `registerFlutterTask`: `FLUTTER_TARGET` becomes `-dTargetFile`; `DART_DEFINES` becomes `--DartDefines`; selected architectures become `-dOhosArchs`.

The five mandatory compile defines are `NOTE_AUDIT_BUILD_REVISION`, `NOTE_AUDIT_CORE_REVISION`, `NOTE_AUDIT_MANIFEST_SHA256`, `NOTE_AUDIT_FLUTTER_VERSION`, `NOTE_AUDIT_ENGINE_REVISION`. They are encoded individually as UTF-8 Base64 and joined with commas, matching Flutter's build environment contract. Installed `bin/cache/flutter.version.json` must match the supplied Flutter/engine values. BuildRevision begins with actual Note git HEAD; CoreRevision must equal actual adjacent shared-core HEAD.

The independent collector manifest binds all 244 audit cases, original source files and a separately scoped dirty shared-core dependency snapshot. The build validates source/dependency hashes before and after compilation and core HEAD before/after. Build records contain the collector's nested `identity`, `artifact` and optional `signedArtifact`, explicit target/bundle/ABI, frozen manifest path/hash, input file hashes, source/dependency snapshot digests and metadata-restoration status. The shared core remains read-only.

## SDK test signing

Production Note signing files are missing. The SDK's public `toolchains/lib/<private-signing-basename>`, documented password `<public-sdk-test-password>`, public profile template and certificate chain provide an independent audit-only test identity. The public SDK method was adapted from the sibling SQL scripts by read-only inspection; no sibling production identity, credential or private key was copied/exported. The SDK keystore itself is used in place, never copied or rewritten. Only public CA certificates are exported.

Primary references are the installed SDK files under `<local-machine-path>/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/lib/`: `hap-sign-tool.jar`, `<private-signing-basename>`, `OpenHarmonyProfileDebug.pem`, `UnsgnedDebugProfileTemplate.json`, and the installed Flutter plugin paths above. The coordinator supplied the official public-SDK signing contract; this worker does not claim to have independently retrieved or read remote documentation. Exact local commands are preserved in `sign_note_audit.ps1` (`sign-profile -mode localSign`, `sign-app -mode localSign`, `verify-app`, `verify-profile`).

The signer first runs the unsigned inspector, creates a new debug profile for this exact audit bundle, normal APL and one explicit UDID, and refreshes its validity to 30 days. UDID input must come from a file under ignored Note build output. Raw identity is never printed or added to committed records; build records retain only SHA256 of trimmed UTF-8 UDID. Signing calls `sign-profile`, `sign-app`, `verify-app`, then `verify-profile`. App leaf certificate comes from the SDK profile template; the chain appends the SDK public application CA/root certificates. This avoids incorrectly treating the store's self-signed release entry as a CA-issued leaf.

No device operation occurs in build, signer or inspector. Public SDK verification establishes local signature/profile consistency only. Device trust, installation acceptance and execution are distinct, still-open gates until separately observed.

## Static inspector

`inspect_note_audit.py` verifies exact HAP hashes and source/dirty-core bindings, unique safe ZIP paths, all unsigned payloads unchanged by signing, exact bundle/debug/native entry identity, no INTERNET permission, exact nine authored JSON assets byte-for-byte, selected Flutter ABI with each packaged ELF64 machine matching its path, and exact current audit Dart source plus all five build identity values embedded in the debug kernel. Signed mode independently reruns SDK app/profile verification and checks bundle/type/APL/one-device scope, matching sanitized UDID hash, exact profile input and validity. Reports omit raw profile, UDID and SDK stdout.

## Verified results so far

- PowerShell parser accepts build/sign scripts; Python compilation and CLI help pass.
- Seven offline package-corruption regression tests pass: valid unsigned package, stale packaged JSON, wrong entrypoint source, ELF/path ABI mismatch, Internet permission, truncated source snapshot, and dirty shared-core content despite unchanged git HEAD.
- Actual OS lock test rejects simultaneous ownership and reopens an existing stale lock filename after release.
- `tool/ohos/test_build_note_audit.ps1` ran against the real current public metadata while the coordinator granted exclusive metadata ownership. A fake Hvigor immediately returned exit 17. It confirmed exact original app/module/signing-profile bytes, creation/write/access timestamps and attributes, lock release and no successful build record. Result: `build/note-audit/failure-injection/result.json` (PASS).
- Failure injection exposed a Windows detail: read-only source hashing also updates LastAccess. Snapshots now precede source validation, and access times are restored after the final checks; production signing bytes are never rewritten.

The real heavy audit build and SDK signature verification have not yet run. Await the coordinator's final manifest, target-ready signal and memory/build slot. No install, launch, stop, daemon/emulator action or device mutation has been performed.

## Build-resolution repair — 2026-10-24

The manifest/build/inspection now require `buildEnvironment` from the shared
`environment` CLI. It hashes actual package_config/local.properties and verifies
product/core/vendor/Flutter package roots plus Hvigor's actual SDK before/after
compilation. The prior version-record-only check could not detect compiling
another tree or SDK through stale configuration. Python corruption tests now
cover redirects, missing fields and configuration drift; complete suite33/33
passes independently. Inspector also invalidates stale PASS before fallible
reads, including interrupted/malformed input.

Builder restoration now handles preflight failures before TemporaryHash exists,
restoring read-induced access metadata only for unchanged bytes. Active older
build records are invalidated before fallible identity/manifest validation.
Updated failure injection covers fake-Hvigor17, SDK mismatch and manifest digest
mismatch with stale output. Its current execution remains UNRUN pending fresh
Note request511; historical single-scenario PASS above is not the new test's
result. Current SQL527 observation has no reachable assigned target, so no
UDID/signature/install trust or device grant is inferred.

The builder now records known public original/temporary hashes before any
temporary write. The bounded parent captures original bytes/metadata and, after
the exact Job is empty, recovers only matching known temporary states. Unknown
concurrent bytes remain untouched; recovery errors do not block safe recovery
of the other file. Failure injection output is restricted to Note build paths.
This closes the forced-termination gap where PowerShell finally cannot execute;
all6 isolated parent recovery controls now PASS. Signing-profile handling is
read-only hash/stat recovery after the last source read, never a content write.
The current three-scenario real-metadata run remains pending a new host grant.

Superseding result, Note550/RELEASE551 at2026-10-24 06:27UTC: all three actual
metadata scenarios PASS, including exact bytes/timestamps/attributes, unchanged
production signing, stale-success invalidation and OS lock release. Normal
PowerShell finally handled restoration; parent fallback records are empty.
Read-only signing-profile access restoration succeeded. Python33/33 and full
lib/test/tool analysis are also green. The sanitized result and exact ignored
artifact hashes are in `note-repair-host-evidence-20261024.json`. This run used
fake Hvigor for the intended failure boundary and did not build an actual HAP,
verify an SDK signature, install or execute on any device.

The final source review then narrowed signing-profile capture inside the test
itself to digest/stat only. Public app/module still use exact bytes; changed
content is rejected before access metadata restoration. Four isolated fixture
checks pass. A new actual three-scenario run is included in request560's
pre-acceptance native-repair refresh564/566; do not attribute550 execution to
these later test bytes.

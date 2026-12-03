# Note toolchain extension scaffold

Standalone Gradle root for the pure Android Note toolchain package. Application
ID `com.azurekiln.qfli.note.toolchain`, one universal APK covering `arm64-v8a`
and `x86_64`.

This directory is a scaffold. It declares the container, the pins and the
fail-closed staging gate. It does not contain a runtime, does not build one, and
does not claim a package exists.

## Why this is a separate Gradle root

`android/settings.gradle.kts` reads `android/local.properties`, requires
`flutter.sdk`, includes the Flutter Gradle plugin as a composite build and
applies `dev.flutter.flutter-plugin-loader`. Adding this module there would make
the extension build depend on the Flutter SDK and on the product app build.
This root therefore declares its own plugin management, includes only `:app`,
and `build.gradle.kts:verifyToolchainRoot` proves the Flutter plugin is absent
from the classpath.

`app/build.gradle.kts` rejects the build when it is not the direct child of a
root named `qfli-note-toolchain`, so it cannot be pulled into the product root by
accident.

## Pins

All pins live in `toolchain.properties`, a plain Java properties file. It has no
section header and no quoted values, because `java.util.Properties` would keep
the quotes and fail the in-build pin assertions. `PINS.md` records the source
evidence for each value.

| Input | Value |
| --- | --- |
| Gradle | `9.5.0` (`-bin`), digest `553c78f50dafcd54d65b9a444649057857469edf836431389695608536d6b746` |
| Android Gradle Plugin | `9.3.1` |
| Hosted JDK | Temurin `21.0.13+9.0.LTS` |
| compile / target SDK | `36` |
| build-tools | `36.0.0` |
| min SDK | `29` |
| Java bytecode | `17` |

The frozen contract is `bd9a9e5fd29ed2fbdaef3309efb719ea43fcbfcd` (design blob
`9ea3fe76c25afe3e007d338c06b15d4dd84892fc`), amendment 4, preserving amendments
1–3. It requires decoded engine, archive and artifact IDs to be opaque exact
visible-ASCII identities of 1–64 characters. The scaffold implements none of
those codecs and continues to advertise no actions. The static checker asserts that
exact commit, so the scaffold cannot drift off the frozen contract unnoticed.

The build reads no `local.properties`, no `flutter.sdk` and no product project
state. It declares no `ndkVersion` and compiles no native code, so it needs no
NDK. The runtime's NDK belongs to the runtime's own build receipt.

## Payload: externally staged, product-shared, never rebuilt here

The future shared renderer pipeline must produce the driver
`libqfli_toolchain.so` and its runtime once for both consumers. The product
preview and extension must consume the same backend and same-ABI runtime bytes.
The product's Flutter `libapp.so` is separate and cannot substitute for this
executable driver. The shared renderer pipeline is not implemented here.

Expected staging layout, from `toolchain.properties:payload-root`:

```
src/main/jniLibs/arm64-v8a/libqfli_toolchain.so
src/main/jniLibs/x86_64/libqfli_toolchain.so
```

`src/main/jniLibs/` is gitignored. A staged root outside this directory is
accepted through an absolute `-PtoolchainPayloadRoot=<dir>`.

`verifyToolchainPayloadStaged` runs before every `assemble*`, `bundle*`,
`install*` and `merge*NativeLibs*` task and fails closed:

- both ABI files must exist and be non-empty;
- each must start with an ELF header, and a truncated header fails;
- the failure names every missing or invalid ABI, so a run cannot pass by
  supplying one ABI twice.

The gate is attached to `mergeNativeLibs` and to every `assemble*`, `bundle*`,
`install*` task. Resource-only `package*` tasks remain available to manifest work.

That is a staging prerequisite only. It is **not** an ELF gate: it does not
prove PIE, ABI/ISA, `DT_NEEDED` closure, 16 KiB `LOAD` alignment, or that both
files come from one runtime build. Those proofs require real bytes and belong to
the hosted package gate described below.

Manifest and configuration tasks stay runnable while the payload is absent, so a
hosted runner proves the merged manifest without inventing a runtime. `mergeNativeLibs`
is gated: it is the first task that would write payload bytes into the package.

## Version

The committed version is the marker `0.0.0-scaffold`. An `assemble*`, `bundle*` or
`install*` task whose name contains `release` fails at configuration time unless
the caller supplies both `-PtoolchainVersion=<version>` and
`-PtoolchainVersionCode=<code>`. Manifest and configuration tasks keep working,
so `:app:processReleaseMainManifest` is still usable.

## Capability honesty

`actions` is `[]` and `commands` is `{}` until Core's catalog and Note's proven
renderer make preview available. The packaged profile must never advertise an
action the extension cannot serve.

Amendment 3 adds recursive canonical JSON escaping with digest vectors, required
nonempty unique statement and script `queryModes`, compiled driver ABI equality in
preaccept lease validation, and rejection of escaped NUL in semantic request
strings. None of that gives this scaffold a capability: the backend is not green
and no action is available. The codec, the query-mode advertisement and the ABI
equality check belong to the real producer and to the package gate that runs once
a runtime exists. Do not encode a query mode or a codec vector into this package's
metadata before Core ships an action that needs it.

## Checks the hosted workflow actually runs

`tool/ci/check_toolchain_scaffold.py inspect` statically reviews the root, the
module, the source manifest and the pins. It is the cheap first gate, not the
acceptance gate.

The acceptance gate executes Gradle `9.5.0`, after verifying the official
binary-only digest:

```bash
gradle --project-dir android/toolchain :app:help
gradle --project-dir android/toolchain :app:processReleaseMainManifest
python tool/ci/verify_toolchain_manifest.py <merged AndroidManifest.xml> \
  --expected-version <version>
gradle --project-dir android/toolchain :app:assembleRelease   # must fail
```

- `:app:help` compiles the Kotlin DSL, so a DSL or syntax error fails the job.
- `:app:processReleaseMainManifest` is AGP's real merge step. It proves the
  merged package id, `hasCode=false`, `extractNativeLibs=true`, zero components,
  zero permissions, and `actions=[]` / `commands={}` while no payload exists.
- `:app:assembleRelease` must fail at `verifyToolchainPayloadStaged`, must name
  both missing ABIs, and must leave no APK behind.

`tool/ci/check_toolchain_scaffold.py workflow` only asserts what the workflow
must not do (no write permission, no package upload, unpinned actions). Its
acceptance is the Gradle run, not the text of the file.

## What is still missing before a package exists

A real package gate must run only after staged bytes for both ABIs exist. That
gate, not this scaffold, must:

- build the APK from the staged root;
- inspect the merged manifest of the built package;
- classify every member of `lib/<abi>/` as a PIE and check `DT_NEEDED` closure;
- check 16 KiB `LOAD` alignment per ABI;
- run `zipalign -c -P 16 4`;
- publish `qfli-toolchain-note-android`.

Signing: this repository holds no key. The build produces an unsigned APK, and
any provenance receipt must record `signing.state` as `unsigned` or `debug`,
never release signing. Central signing happens in the private release
repository.

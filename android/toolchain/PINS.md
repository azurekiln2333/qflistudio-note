# Toolchain Gradle pins and hosted build commands

This file is source evidence for `android/toolchain`. It does not claim a built
or installable package.

## Pins

Every value below is also a `toolchain.properties` pin.
`tool/ci/check_toolchain_scaffold.py inspect` fails when the two disagree.

`toolchain.properties` is a plain Java properties file: no section header, no
quoted values. The build reads it with `java.util.Properties`, so a quoted value
would arrive with its quotes attached and fail the in-build pin assertions.

| Input | Pin | Source |
| --- | --- | --- |
| Gradle | `9.5.0` | Product wrapper `android/gradle/wrapper/gradle-wrapper.properties` pins 9.5.0; `tool/ci/prepare_native.py:14` |
| Android Gradle Plugin | `9.3.1` | Product `android/settings.gradle.kts:20`; `tool/ci/prepare_native.py:15` |
| Hosted JDK | `21.0.13+9.0.LTS` | `.github/workflows/native-artifacts.yml:65,146` |
| Java bytecode | `17` | `android/app/build.gradle.kts:13-16`; `tool/ci/prepare_native.py:18` |
| compile SDK | `36` | `.github/workflows/app-installers.yml` installs `platforms;android-36`; Note audit records `android-36/android.jar` (`research/note-android-gate-review-20261026.md:54`) |
| build-tools | `36.0.0` | Same host installation list; required by the `aapt2`/`zipalign` gates |
| target SDK | `36` | Same SDK installation; no separate target pin exists in source |
| min SDK | `29` | Extension is loaded by Next's API 29 probe; contract requires API 29, 35+, and x86_64 16 KiB coverage |
| ABIs | `arm64-v8a,x86_64` | Contract §13.1 universal package; one APK, no splits |
| Driver | `libqfli_toolchain.so` | Contract §13.1 driver basename |
| Contract | `67b384e0be946af43796852ceb920f15ee0b5c42` | Amendment 5 (decoded lease packageName grammar), design blob `40c81bc0e2da3c9339ecaab8c0069627d92c637a`; preserves amendments 1–4, including amendment 4 `bd9a9e5fd29ed2fbdaef3309efb719ea43fcbfcd` |
| Extension ID | `com.azurekiln.qfli.note.toolchain` | Contract §13.1: product id plus `.toolchain` |
| Payload root | `src/main/jniLibs` | Gitignored staging path inside this module (`.gitignore:*.so`). The directory is created by the producer, so it may be absent until stages run |
| Version | `0.0.0-scaffold` | Scaffold marker. An `assemble`, `bundle` or `install` task whose name contains `release` requires `-PtoolchainVersion` and `-PtoolchainVersionCode` |

Gradle and AGP must move together: `9.5.0` is the only wrapper the product
checks in, and AGP `9.3.1` is the only version the product settings pin.

There is no NDK pin here. This module compiles no native code, and the runtime is
built from the pinned Dart DEPS; the NDK that build uses is recorded by that
runtime's own receipt, not asserted by this scaffold. Do not add an NDK pin from
another repository's Gradle file: a foreign NDK version is not evidence for our
Dart-built runtime.

## What amendments 3–5 do not add here

Amendment 3 adds recursive canonical JSON escaping with exact byte/digest
vectors, required nonempty unique statement and script `queryModes`, compiled
driver ABI equality during preaccept lease validation, and rejection of escaped
NUL in semantic request strings. Hosted acceptance rows A42–A44 cover them.

Amendment 4 requires the complete decoded `ActionDescriptor.engine`, `Archive.id`
and artifact `id` to match `[\x21-\x7e]{1,64}`. These are opaque exact identities,
including punctuation, never sources of paths, URIs or shell commands. Decode
escapes before counting. Do not trim, case-fold or require an alphanumeric prefix.
Named path grammars, canonical escaping and closed schemas remain unchanged.
Hosted A45 applies when an owning codec is implemented. This scaffold has no
engine, archive-ID or delivered-artifact parser, so pin adoption adds no unused
token helper and no claim that A45 has run.

Amendment 5 defines request and echoed lease `packageName` as a complete decoded
fullmatch of `[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)+`, with 3..223
UTF-8 bytes after JSON decoding. It keeps syntax validation separate from Next's
catalog/installed-identity checks and host/Core event correlation. The scaffold
has no request/lease or `accepted` event codec. Its fixed product and extension
identity assertions remain exact. Add hosted A46 with the real protocol boundary,
not an unused validator; neither pin adoption nor the shell-UID renderer corpus
establishes A46, Core S3 or Next-UID acceptance.

None of this gives the scaffold a capability. The container still advertises
`actions=[]` and `commands={}`, because the backend is not green and no action can
be served. The canonical codec, query-mode advertisement and ABI equality checks
belong to the real producer and to the package gate that runs once a runtime
exists. Do not encode a query mode, a codec vector or an ABI list into this
package's metadata until Core ships an action that needs it.

The distribution is the binary-only ZIP, digest
`553c78f50dafcd54d65b9a444649057857469edf836431389695608536d6b746`. That is the
official 9.5.0 checksum published at https://gradle.org/release-checksums/ . It
is pinned in `gradle/wrapper/gradle-wrapper.properties` and again in the
workflow, which verifies it with `sha256sum --check` before executing Gradle.

The scaffold uses these values directly. It does not read `flutter.sdk`,
`android/local.properties`, or any product Gradle project.

## Payload gate scope

`verifyToolchainPayloadStaged` proves presence only: both staged drivers exist,
are non-empty, and start with an ELF header. A truncated header fails. That is
not an ELF gate. It does not prove PIE, ABI/ISA, `DT_NEEDED` closure, 16 KiB
`LOAD` alignment, or that both files come from one runtime build.

## Hosted acceptance: real Gradle, real merged manifest

The scaffold workflow runs on `ubuntu-24.04` with Temurin `21.0.13+9.0.LTS`,
platform 36 and build-tools 36.0.0. It verifies the distribution digest, then
runs:

```text
python tool/ci/check_toolchain_scaffold.py inspect
python tool/ci/check_toolchain_scaffold.py workflow
gradle --project-dir android/toolchain :app:help
gradle --project-dir android/toolchain :app:processReleaseMainManifest
python tool/ci/verify_toolchain_manifest.py <merged AndroidManifest.xml>
gradle --project-dir android/toolchain :app:assembleRelease   # must fail
```

The static inspect is the cheap first gate. It parses the root, the module, the
source manifest and the pins as text. It does not run Gradle and it is not the
acceptance gate.

Acceptance is what AGP actually produces:

- `:app:help` compiles the Kotlin DSL, so a DSL or syntax error fails the job.
- `:app:processReleaseMainManifest` is AGP's real merge step. The verifier proves
  the merged `package`, `hasCode=false`, `extractNativeLibs=true`,
  `allowBackup=false`, zero components, zero permissions, `minSdkVersion=29`,
  `targetSdkVersion=36`, and `actions=[]` / `commands={}` while no payload exists.
- `:app:assembleRelease` must fail at `verifyToolchainPayloadStaged`, the log must
  name both missing ABI payloads, and a non-empty APK after that failure fails the
  job.

No payload is staged, no runtime is built and no release artifact is published by
this scaffold.

A real package gate must run only after actual staged `arm64-v8a` and `x86_64`
payload files exist. That gate, not this scaffold, must build the APK from the
staged root, inspect the merged manifest of the built package, classify ELF
kinds, check dependencies and 16 KiB alignment, run `zipalign -c -P 16 4`, and
publish `qfli-toolchain-note-android`.

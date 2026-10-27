# Note product delivery, 2026-10-26

Status: the signed product HAP passed build and package verification on 2026-10-26.
The user requested editor and startup corrections on 2026-10-27.
This package is now a historical source checkpoint.
Do not transfer it as the corrected product.

## Authorized delivery

- Build the normal `com.azurekiln.qfli.note` product from `lib/main.dart`.
- Use the installed Flutter OHOS wrapper in release mode for `ohos-arm64`.
- Preserve versionCode `1000000` with `--build-number 1000000`.
- Preserve the existing signing configuration and signing material.
- Use HDC to send the verified new HAP to `192.168.68.207:46551`.
- Destination: `/data/local/tmp/QFLINote-1.0.0-arm64-signed.hap`.
- The current delivery is file transfer only.
- Keep remote Git pushes paused, as the user instructed.

## Observed target and signing

The installed HDC client connected successfully to the exact target. Read-only
queries reported `aarch64`, model `MRT-AL10`, and `OpenHarmony-7.0.0.105`.
The configured profile has a valid CMS cryptographic signature. Its bundle is
`com.azurekiln.qfli.note`. The target identifier matches one of its three allowed
device identifiers. Only its SHA-256 is retained here:
`c53d97ffe1a4345803e5fd533afc97cd18345059bc71ab6cbb4f1644a974a3b9`.

An earlier ADB connection attempt was a tool-selection error. It failed and
terminated. It did not transfer or install files. Subsequent OHOS work uses HDC.

## Build and verification boundary

The exact product command is:

```text
<flutter-ohos-sdk>/bin/flutter.bat build hap --release --target-platform ohos-arm64 --no-pub -t lib/main.dart --build-number 1000000
```

The four original Herdr Pi panes own separate preparation tasks. Pi4 owns the
production build wrapper. Pi3 reviews metadata and source contracts. Pi2 owns
source, dependency and tool fingerprints. Pi5 owns structural HAP inspection.
Root owns admission, execution, signature verification and device transfer.

The wrapper uses the reviewed private-Job bridge and helper. It must retain the
actual bridge process until terminal. Resource release requires payload terminal,
an empty Job and closed handles. Product failure and budget failure remain
separate from resource release. Restore known normal metadata rewrites only after
terminal proof. Preserve unexplained concurrent edits.

Before delivery, inspect the new HAP for product identity, version, ARM64 AOT
payload and freshness. Run the official SDK signature verifier. A filename or a
signature marker alone does not establish a valid signature. Stale 24 October
product and 26 October audit outputs are excluded.

## Scheduling and remaining work

C coordinates the shared heavy-build queue. Fresh grant1032 admitted the normal
product build after SQL released its resources. The build and final publisher
are now terminal. Note holds no SDK reservation. Device file transfer needs a
separate exact-target window. Consumed audit grant663 is not reusable.

Current source formatting, analysis, full Flutter tests and actual device runtime
acceptance remain open. Successful packaging or file transfer cannot close them.
The three READMEs were already completed in commit `640c8f1`.

## Actual normal product build

The parent entered at `2026-10-26T14:59:15.4776047Z`. Original exec `c59235`,
session17824, ran the frozen `b83cc6b7` wrapper once. Direct poll `630344`
observed actual exit0. Flutter reported `assembleHap` in78.1 seconds.
The wrapper reported PASS. No rebuild or automatic retry ran.

The new package has these verified properties:

| Field | Actual value |
| --- | --- |
| Bundle | `com.azurekiln.qfli.note` |
| Version | `1000000` / `1.0.0` |
| Bytes | `42202577` |
| SHA256 | `4a2816e6fdbeeb57abc8ba17d88c417b4fbe66e64cbe878afe620d897e5069ed` |
| Artifact mtime | `2026-10-26T15:00:39.0842123Z` |
| ABI | ARM64 only |
| Flutter payload | AArch64 `libapp.so` and `libflutter.so`, no JIT kernel |

The retained delivery copy is under
`build/note-delivery-20261026/runs/note-product-build-1793026758656-57376/delivered/entry-default-signed.hap`.
This is a local copy. It does not establish a device transfer.

Post-build source verification passed19 compared sections. All11 product and
shared-core content members matched the frozen manifest. The existing package
checker also passed9 exact product assets with `--abi arm64-v8a`.

Official SDK `verify-app` succeeded in original exec `69d520`, actual exit0.
Its Java root58700, FILETIME134375006510151791, reached terminal0 with Job0
and closed handles. The extracted profile hash matches the configured profile.
The build root28452, FILETIME134375003596464527, also reached terminal0,
Job0 and closed handles. The bridge process57484 exited0.

The first structural-inspector invocation failed before inspection because
PowerShell converted the ISO timestamp to a culture-formatted native argument.
The original traceback remains in tool output. An explicit UTC ISO argument
corrected that read-only check. The structural inspection then passed. No SDK
command was repeated.

## Public metadata and release evidence

Root captured the exact public build profile, project package manifest and
project package lock before launch. Capture manifest SHA256 is
`c7a1a884011593fd97714fbc8b2d0b5bd1e2f581a252e72eae2eee3500d7e084`.
All three files remained byte-identical after the actual build. The predicted
comment/override rewrites were not observed. No root restoration ran.

The separate `c4a16980` restoration draft remains blocked by independent review
for concurrent-write and terminal-binding gaps. Its restoration mode was never
called. Its read-only validation established unchanged bytes. This unused draft
does not authorize a future restoration.

Final publisher original exec `dbbe6f` returned actual exit0. Publisher root39700,
FILETIME134375008398248699, reached terminal0 and Job0 with closed handles.
Elapsed time before the final publisher was484.2381453 seconds.
The publisher report records855.7501 milliseconds to terminal.
Root recorded its actual terminal observation at545.7898387 seconds.
That observation is within grant1032's600-second total window.
Channel1039 contains the final publication. Channel1040 contains actual terminal
corroboration.

Ignored machine receipts remain in `build/note-delivery-20261026/final-1032.json`
and the exact run directory. The signed artifact is ready for the separately
granted HDC file transfer. Installation and runtime acceptance remain open.

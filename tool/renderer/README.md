# Standalone Note renderer backend

This isolated pure-Dart package renders an in-memory Note snapshot. It reads only
standard input and writes framed output. It does not open source or resource
files, fetch URLs, load Flutter/Core, or implement Next's request/event protocol.
It establishes no Android execution, product integration or available capability.

## Source and dependencies

`src/backend_protocol.dart` imports the existing snapshot renderer by relative
path. Its complete Note source closure is the following files under
`../../lib/markdown/`, used directly rather than copied:

- `md_snapshot_renderer.dart`
- `md_export.dart`
- `md_analysis.dart`
- `md_resource_policy.dart`
- `md_syntax.dart`

The isolated manifest pins `markdown` 7.3.1 and `path` 1.9.1. The scoped lockfile
preserves exactly the root lock's entries for those packages, `args` 2.7.0 and
`meta` 1.17.0, including their original archive hashes. No Flutter/Core package or
new lint dependency is required. Scoped analyzer options do not include Flutter
lint configuration.

## Private backend input

Run `bin/render_snapshot.dart` as a one-request process. Lengths are unsigned
four-byte big-endian integers. There are no command-line options or file paths
for acquiring source bytes.

1. Metadata byte length, followed by that many UTF-8 JSON bytes (at most 2 MiB).
2. Source byte length, followed by that many UTF-8 source bytes (at most 32 MiB).
3. Mandatory EOF. The caller must close stdin after the second frame.

Metadata has exactly `schema`, `entry`, and `admittedAssets`. Schema must be the
integer 1, entry a string, and admittedAssets a list of at most 4096 strings.
After validating types, the parser requires the original bytes to equal the
UTF-8 encoding of `jsonEncode` of this fixed-order Dart map:

```dart
<String, Object>{
  'schema': 1,
  'entry': entry,
  'admittedAssets': admittedAssets,
}
```

Thus whitespace, reordered keys, alternate escapes, floating/exponent schema
spellings, duplicate decoded keys and unknown fields are rejected. This strict
canonical spelling belongs only to this internal backend format. It is not a
rule for Next's JSON wire parser. Both frames require strict UTF-8. Declared
lengths are checked before their buffers are allocated; input is consumed with
a stream iterator rather than collecting stdin. Snapshot entry/inventory paths
then use the existing renderer's validation and resource policy.

## Private backend output

Success exits 0 with empty stderr and exactly two frames, followed by EOF:

1. UTF-8 JSON metadata in order: `schema:1`, `title`, `entry`, `assets`.
   Each used asset has `path` and `url`; order is first use, without duplicates.
2. UTF-8 HTML bytes from `MarkdownSnapshotRenderer.render` without normalization.

The total output, including both four-byte prefixes, is at most 128 MiB. The
snapshot renderer also preflights generated TOC entries before creating TOC
nodes. It allows at most 65,536 generated links across all top-level `[TOC]`
markers and rejects the complete render above that budget. Ordinary exporter
calls remain unlimited unless they supply a budget. This limits the specific
markers-times-headings expansion; it does not bound all rendering memory or
change the wire output cap. The complete accepted response is still prepared
and size-checked before the first stdout write.

Input/path/render preparation failures exit 2 with zero stdout and exactly:

```text
renderer backend: invalid request
```

The diagnostic ends in one LF and contains no input data or stack trace. Source
UTF-8 decoding preserves a leading U+FEFF: Dart's default decoder consumes an
initial BOM, so the backend prefixes one ASCII guard byte before strict decoding
and removes that guard afterwards. Metadata BOMs are rejected by the canonical
byte comparison. Waiting for mandatory EOF has no backend timer; the caller owns
its deadline and kills the process to cancel it. Output transport failure after
a write cannot retract bytes already consumed by the caller.

## Hosted checks only

On a GitHub-hosted runner, with this package as the working directory, the owning
workflow runs:

```sh
dart pub get --enforce-lockfile
dart analyze bin src test
dart run test/backend_process_check.dart
```

The checker refuses non-hosted execution before creating output. It compiles the
real CLI to `build/renderer/backend.dill`, then launches that Kernel in separate
Dart processes. C01-C08 compare exact framed metadata and HTML bytes against the
parent's in-process `MarkdownSnapshotRenderer.render` result and apply literal
corpus expectations to both the in-process result and subprocess result.

Negative subprocess cases cover malformed/truncated frames, trailing bytes,
oversize declarations without large payloads, strict UTF-8, metadata duplicates,
noncanonical spellings, invalid types, rejected paths, and a compact 2048-marker
by 2048-heading request that must fail with fixed stderr and zero stdout. The
snapshot tests prove the 128-entry TOC boundary: eight markers by sixteen
headings matches ordinary export bytes; eight by seventeen rejects the whole
render. Parser-only boundary cases accept exact metadata/source/inventory caps;
output-size arithmetic checks include both prefixes without allocating a 128 MiB
result. Parser assertions
verify exact preservation of leading and repeated U+FEFF characters; a separate
BOM-prefixed corpus case compares rendered subprocess output. Empty input chunks
and a complete request held open without EOF are also covered.

The parent starts stdout/stderr drains concurrently with stdin writes. One
monotonic deadline covers `Process.start`, writes, drains and exit. On expiry it
kills the child and awaits exit, input closure and both pipe-reader cancellations
for up to three seconds. A late successful spawn is also killed and reaped within
a three-second cleanup budget before the checker fails; unconfirmed cleanup fails
the checker instead of returning a timeout result. Captured output stays bounded.
Host Kernel parity does not prove Android Kernel/AOT loading,
PIE launch, same-ABI packaged identity or Next-UID acceptance.

## Hosted Android process probe

The runtime workflow builds the Android VM and application Kernel from pinned
inputs. Its x86_64 job then invokes `tool/ci/check_note_android_process.py` on
API 29 with observed 4 KiB pages and API 35 with observed 16 KiB pages. Each
invocation checks the same-job staged file hashes, emulator identity, C01–C08/BOM01 framed responses,
literal corpus assertions, and cancellation/reaping while stdin remains open.
Results and bounded diagnostics live in `android-shell-<profile>/report.json`
under the runtime evidence directory. The workflow retains per-file SHA-256
values separately from the Actions artifact archive digest.

This probe runs through ADB as shell UID 2000. Arm64 is build-only. Product and
extension APK identity, execution under Next UID, and advertised preview remain
separate gates. A successful shell probe does not set those acceptance fields.

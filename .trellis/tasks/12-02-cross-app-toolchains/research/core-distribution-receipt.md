# Core distribution receipt, December 4, 2026

Core completed its standalone distribution and archive. Note has received this
handoff. Product adoption remains paused under the current CLI priority. The
Note application and synchronized OHOS source stay pinned to accepted S3
`97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`. Neither platform becomes available.
This dated update supersedes earlier statements that the standalone distribution
has no accepted green pin. It does not replace those earlier source records.

## Immutable upstream evidence

| Identity | Value |
| --- | --- |
| Accepted standalone implementation | `78ce55729e0c09fc64262703ebf6e666d54e9b84` |
| Reviewed PR source | `3c5a9d1d9fa6b7999e1ba96980e8b457d1eecefd` |
| Receipt commit | `1f399fb87d52bbdb6672e115ab874a1afc900b00` |
| Receipt path in Core | `.trellis/tasks/archive/2026-12/12-04-pure-dart-toolchain/accepted-merge-receipt.md` |
| Receipt blob, read as an exact Git object | `beecf7bd02f399639adf63f5122967a1c984f715` |
| Exporter blob at the implementation | `5b336a38e1d527c4856d8f0a52278bd179649962` |
| Generated source manifest SHA-256 | `b3f9ddc32d9c685fa42927551ee984f04d0e9518a3e689976461b8997b5fc2b8` |
| Evidence archive ID / SHA-256 | `15849687101` / `ce03f9c161adda50dd76b9f52b769622bd6da529b022a4d553052b35af34f420` |

The immutable receipt records these attempt-1 successes at the implementation
merge: Core `47349729105` (9/9 jobs), consumer `47349728985` (2/2), and portable
`47349729113` (job `145098669684`). The portable consumer used Dart 3.14.0
archive revision `fa8c1270c374c1346931583a17c3b7f278d3822d`, passed 74 tests and
two analyses, and exercised 24 direct Note option cases in a compiled executable.
The package check matched again after AOT compilation.

Core subsequently reported archive closure at the separate receipt commit:
Core `47360383843` (9/9), consumer `47360383868` (2/2), and portable
`47360383947` (1/1), all terminal success with the exact receipt head. These
are upstream handoff results, not Note executions or a new implementation pin.
The manifest digest and Actions archive digest identify different byte sets.

## Supported future adoption route

Use the same accepted implementation SHA for the exporter, embedded templates
and seven original Dart blobs. The seven implementation blobs remain identical
to accepted S3. On a GitHub-hosted runner, the supported command is:

```sh
python "$CORE_ROOT/tool/interop/sync_dart_toolchain.py" \
  --core-ref 78ce55729e0c09fc64262703ebf6e666d54e9b84 \
  --package-root "$OWNED_PACKAGE_PARENT/qfli_toolchain" --sync
# Repeat the same command with --check after consumer work.
```

The normal path dependency imports
`package:qfli_toolchain/qfli_toolchain.dart`. Its public barrel exposes four
modules and `StrictJsonNull`. Use `envelope.validateSemantics` for argv. Keep
the private renderer framing separate from shared request/JSONL admission.
The exported package has a real manifest and preserves Core source bytes.
No package mapping override, second parser or partial old/new source mix is
an accepted adoption route. No generator was run in the local Note checkout.

Actual Note driver integration, installed UID execution, same-ABI product and
extension byte identity, and the accepted Next harness/uploader/verifier pins
remain outstanding. Linux standalone acceptance does not satisfy those gates.

## OHOS incoming URI release hold

Core's decision keeps the Note receiver unavailable. The reviewed public Want
route establishes initial read access. No accepted ordinary-app API18/24
receipt proves that the same still-existing incoming URI rejects a later fresh
open by the same recipient before a correlated terminal is observed.

At accepted S3, `interop/ohos/receiver/v1/types.ets:148-162` makes
`ReceiverProjectStage.release()` uncancelled and awaits actual release.
`receiver_host.ets:291-308` waits for that result after runtime stop, attempts
the correlated terminal, and retains registry ownership on unconfirmed cleanup.
Next amendment 5 `67b384e0be946af43796852ceb920f15ee0b5c42`, design lines
1303-1318, requires actual cleanup before `confirmedStop`.

The output-artifact review at Next
`209aaa793e80914ac02382eb03479066d70074e8`, blob
`91f69ac8bcb6b07105dda1caaefd26bdcbe92b3d`, is a separate gate. Its 900000 ms
expiry applies only to outputs. Closing an FD, revoking persisted permission or
shutting down an Ability does not prove input release or original-session
terminal delivery. The reviewed system revoke API excludes ordinary apps.

Next owns either a specific public SDK/lifecycle route with independent
initial-open, denied-fresh-open and subsequent correlated-terminal evidence,
covering applicable API levels and stop/failure, or a separately reviewed
amendment defining release, observation, reporting and lost-terminal handling.
Until adoption, retain failure and lease ownership. Copied-project view work
does not authorize an Ability, privilege change, pin change or availability.

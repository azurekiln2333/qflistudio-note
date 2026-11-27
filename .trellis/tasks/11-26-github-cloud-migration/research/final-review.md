# Migration publication-preparation static review

This is the pre-publication review snapshot. Subsequent gate/parity/CI results and
the 2026-11-27 22:50 source-only repair ruling are recorded in
`ci-repair-round2.md`. Its current completion rule supersedes the earlier core
follow-up wording below: migration is accepted, but done.json awaits the final
core wave and passing CI. Source owns repairs; target remains held.

Snapshot: 2026-11-27. Static source/Git/text/hash review only. No local build,
test, lint, analyzer, dependency/SDK installation or project helper execution.

## Publication preparation

Static source and history preparation is accepted for the external publication
gate. Hosted acceptance, actual publication, target parity and receiver ACK remain
pending. This report does not claim successful builds or package delivery.

- Final sanitized history is `24928e9d0ba05b202956d5dc5c3fe0a73a81e357`, tree
  `c53381b99d39bd9180bf7b9820afaf1cf99ad929`. All 38 commits are retained.
- Independent review covers 583 blob/path pairs, 9,616 unchanged original file
  entries, 96 preserved synthetic fixture entries and 49 JSON artifacts.
- The component follow-up removed one signing stem in historical native-audit.md.
  Nine basenames and five stems were checked. Final scans report zero component,
  full-profile-value or general privacy residuals. Prior `526e3a0` is superseded.
- Original history, original signing profiles and private evidence remain in the
  external backup. The public privacy report retains all 38 original/final pairs.
- Current intended publication contains 587 files, including 203 exact portable
  Trellis/skill files. Runtime/private exclusions remain ignored. Root rules
  include `/dist/` and `/ohos/har/`; no generated binary is a proposed inclusion.
- Root AGENTS.md contains the shared cloud-only policy verbatim. Original private
  workspace records stay local and ignored; neutral five-session records survive.

## CI and package contracts

- P5 native/package interfaces are statically accepted. The package matrix waits
  for native completion and downloads only its same-run platform transport.
  Packaging verifies source/core/toolchain/platform identity and payload checksum.
- Android release APK/AAB builds stay on Linux. A separate Windows debug build
  provides embedding dependencies for the unchanged native harness and negative
  control. Diagnostics retain for three days.
- Independent Linux/Windows audit-helper jobs use actual pinned core source,
  synthetic test-only package metadata, exact unittest discovery, failure
  propagation, Windows PowerShell preflight and remote-only syntax compilation.
- P3 current helper changes preserve signer stale-success revocation, forward
  explicit SDK/JDK inputs, correct environment diagnostics and canonical sibling
  directories. Unsigned inspection does not require SDK/JDK. Hosted tests remain
  required; no local execution substitutes for them.
- OHOS uploads only its dedicated candidate directory. Hosted guards precede
  mutation; commands have bounded timeouts; cleanup is allowlisted; compile SDK
  insertion targets the product; the ETS verifier runs after SDK provisioning.
- The final HAP-preservation fix passed independent static review. HAP and atomic
  provenance staging precede App Pack work. Successful staging controls upload
  eligibility. Later diagnostic failures preserve HAP while failing the job.
  Pipeline SHA-256: `801a8f85c85b025ecedf3cbf710bc35fcdc74ae7f41b9563b69eef6d016a8721`.
  OHOS report SHA-256: `bda67eee4165b5335ef7b46a06e717c3d73ec2cc04e042bbad6f2255c00d148f`.
- Flutter/native intermediate capture is bounded to named output roots. SDK and
  package caches are not uploaded. Diagnostics/intermediates retain three days;
  candidates and required transport retain fourteen days.

## Migration and CI evidence are separate

Use approved core `476a30acee21dc486ee2849dd8064a7be665e4d5`. A later CORE_REF
bump is follow-up work. After gated publication, finish target fast-forward,
SHA/tree/content parity, clean status and receiver ACK while one Pi watches CI.
Write external migrated.json after these repository gates pass. Write done.json
only with final-SHA CI evidence and the approved failure triage.

Infrastructure failures may rerun failed jobs once. Fix migration-caused failures
and pass the gate again. A pre-existing-failure waiver requires immutable prior
GitHub-main evidence; this repository had no published baseline at migration start.

## Hosted limitations and cleanup

No hosted run has yet verified SDK/ETS layout, OHOS capacity, native regeneration,
package outputs or artifact contents. Record actual run/job/artifact metadata.
Absent signing keys permit candidate packages only. Unsigned iOS/OHOS outputs do
not establish device installation or production acceptance. AppImage/Inno release
assets lack published digest evidence; computed hashes do not remove that limit.

The nine old-output inventory paths remain ignored and untouched. Cleanup is
inventory-only. Shared WSL guests and sibling directories remain on hold. Keep
cleanup instructions, private preservation evidence and the independent target
ACK with migration status. Never download build artifacts into either checkout.

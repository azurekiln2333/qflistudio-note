# Cloud delivery contract

## 1. Scope and trigger

Apply this contract to GitHub Actions, packaging helpers, dependency checkout and
migration evidence. Root AGENTS.md cloud-only policy overrides historical local
validation examples. Edit source and inspect text/Git locally. Execute builds,
tests, lint, analysis and dependency/SDK installation only on GitHub-hosted runners.

## 2. Entry points

- `.github/workflows/cloud-validation.yml`: source validation and Flutter tests.
- `.github/workflows/native-artifacts.yml`: native and Flutter intermediate output.
- `.github/workflows/app-installers.yml`: six-platform candidate packaging.
- `.github/workflows/ohos-build.yml`: reusable hosted OHOS build called by packaging.

Read workflow results with `gh run view <run-id> --repo azurekiln2333/qflistudio-note`.
Read artifact metadata through the Actions API. Do not download artifacts locally.

## 3. Contracts

Check out Note and core as siblings named `qflistudio-note` and `qflistudio-core`.
Use a full immutable core commit supplied by its coordinator. Keep Dart identifier
`qfli_studio_core` and both dependency paths rooted at `../qflistudio-core`.
Record Note SHA, core SHA, tool revisions and platform in artifact provenance.

The 2026-11-27 22:50 ruling keeps the migration checkpoint on `CORE_REF`
`476a30acee21dc486ee2849dd8064a7be665e4d5`. Source is the sole writer and gate
owner. Target only fast-forwards after a confirmed gate PASS. Forward core-caused
compile errors to its owner and await the coordinated final core bump. Repair
consumer assertions and native configuration in source now, preserving every
assertion. Final `done.json` requires passing CI at the final published core SHA;
pending core delivery does not invalidate `migrated.json`.

Diagnostics and native/Flutter intermediates have 3-day retention. Candidate
packages and required native transport payloads have 14-day retention. Do not
upload SDK caches, dependency caches, local signing profiles or secret values.

Candidate formats are Windows Inno Setup EXE, Linux AppImage, macOS DMG, iOS IPA,
Android APK/AAB, and OHOS HAP/App Pack. Record whether each candidate is unsigned,
debug signed, ad hoc signed or appropriately release signed. An unsigned Apple or
OHOS candidate does not establish device installability or production acceptance.
No production publication is implied by successful artifact upload.

For official Flutter `ae9b586f34a8443573f82ef57c3bf914a908cbf7`, keep Android's
wrapper/plugin tuple aligned with the pinned template: Gradle 9.5.0, AGP 9.3.1
and Kotlin 2.4.20. Keep Java and Kotlin targets at 17. Use typed
`kotlin.compilerOptions` and the documented legacy-KGP compatibility flags;
deprecated `kotlinOptions` is an error with these Kotlin versions. Update
`prepare_native.py` contract checks together with the Gradle source. Its guard
must reject mismatches before seed creation. Never bypass Flutter dependency
validation. The Linux runner must resolve libsecret-1 >= 0.18.4 through
`libsecret-1-dev` before native compilation.

Keep the macOS Podfile and all Runner deployment configurations aligned with the
pinned Flutter template (12.0 for this framework revision). Preserve checked-in
Podfiles during hosted seed preparation. Missing iOS signing keys do not justify
inventing a team or hiding a no-codesign build failure. Capture verbose device
build diagnostics and categorical effective signing settings, then re-raise the
original build failure even if diagnostic capture fails. Cap the saved verbose
tail at 8 MiB, retain the truncation marker and upload it through the existing
three-day diagnostics path. Diagnose the actual Xcode failure before changing
signing settings.

For migration evidence record exact SHA/tree, remote fetch/push URLs, clean status,
branch disposition, run ID/job conclusions, artifact names/checksums/expiry,
signing limitations, cleanup holds and receiver acknowledgement. Keep secrets and
private originals in the external preservation location, outside every repository.

Privacy review must cover original signing values, full paths, filenames and
filename stems across all reachable revisions and current publication files.
Match private values in memory and report only paths, categories and counts.
Review public SDK fixtures separately. A full-path scan alone misses filenames
quoted without their directory in historical research.

The 2026-11-27 CI-decoupled decision separates repository migration from hosted
acceptance. After the gated push, finish target sync, branch disposition, cleanup
inventory and independent receiver ACK while CI runs. Record `migrated.json`
with the pushed SHA/tree, clean parity, ACK, cleanup path and known run IDs.
Pending CI is allowed in that file. `done.json` additionally requires passing
final-SHA CI after the final core wave. Repeat parity and ACK if SHA changes.

## 4. Validation and error matrix

| Condition | Required outcome |
| --- | --- |
| Build/test/package command fails | Failed job; retain available diagnostics |
| Expected installer missing or malformed | Packaging blocker, never a successful installer claim |
| Signing credentials absent | Clearly labeled candidate where tooling permits; no production claim |
| Hosted OHOS runner lacks capacity | Failed attempt with disk telemetry and explicit capacity blocker |
| Core revision unavailable | Dependency blocker; never silently follow main |
| Approved old core fails compilation during the held wave | Notify core owner with file:line; preserve migrated checkpoint; defer done until final core CI passes |
| Source/remote/target SHA or tree differs | Parity incomplete; preserve all directories |
| Target acknowledgement missing | Handoff incomplete |
| Private content found | Preserve externally and redact before any publication |
| Verified HAP followed by App Pack or diagnostic failure | Preserve HAP/provenance upload eligibility; fail incomplete packaging |
| Infrastructure-only hosted failure | Rerun failed jobs once; fix workflow configuration if repeated |
| Migration-caused hosted failure | Fix source, use the push gate, and refresh SHA/parity/ACK |
| Failure proven on pre-migration GitHub main | Record immutable baseline evidence and a follow-up; do not invent a baseline |

OHOS must record free space before and after scoped disposable-runner cleanup.
Attempt the approved standard runner. Do not purchase compute or alter account or
repository ownership. Do not mask required failures with `continue-on-error`.

## 5. Good, base and bad cases

Good: all requested hosted jobs pass, real candidate files are verified, metadata
records exact inputs and signing limits, and the target independently confirms
matching SHA/tree and clean status.

Base: unsigned candidates build successfully. Record signing and device-acceptance
limits separately from build success.

Bad: only a folder or renamed archive exists, a native dependency came from a local
binary, or a failed/missing platform is reported as completed six-platform delivery.

## 6. Required verification

On GitHub, validate source and platform packaging, assert required output files are
nonempty and structurally valid, and emit checksums and input provenance. Inspect
job conclusions and uploaded artifact metadata by API. Preserve original 19 specs,
all reviewed durable task/research progress, portable helper sources and intended
journal sessions. Review every newly included public file and reachable revision.

For final parity compare source and target Git trees, tracked file contents, and
clean statuses against the exact GitHub main SHA. Normalize Git-declared text line
endings for Git content comparison and report raw-byte differences explicitly.
Never create build/test outputs in the target checkout.

On GitHub, verify that a failed App Pack or intermediate-copy operation cannot
clear the already staged verified HAP outputs. Candidate retention must not rely
on diagnostic collection succeeding. The job still reports failure when required
App Pack packaging or evidence is incomplete.

## 7. Wrong and correct

Wrong: run Flutter locally to validate a workflow or label an unsigned IPA as a
production installer.

Correct: dispatch the repository workflow on GitHub, read its logs/API results,
record the immutable run evidence, and label the IPA signing limitation explicitly.

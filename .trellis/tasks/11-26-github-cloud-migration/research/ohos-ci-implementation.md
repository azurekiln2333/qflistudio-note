# OHOS hosted candidate workflow implementation

Updated: 2026-11-27

## Owned files

- `.github/workflows/ohos-build.yml`
- `tool/ci/ohos_pipeline.py`
- `tool/verify_native_document_bridges.cjs` (ETS-loader input only; verifier assertions unchanged)
- `pubspec.yaml`
- `pubspec.lock`

No changes were made to the profile owned by p3, p5 workflows, other CI scripts, or product source.

## Implemented contract

- Reusable workflow uses `workflow_call` only and a fixed GitHub-hosted `ubuntu-24.04` runner. It checks out Note and core into sibling `QFLIProjects/qflistudio-note` and `QFLIProjects/qflistudio-core` directories and verifies each requested SHA.
- Inputs are `note_ref`, `core_ref`, `flutter_ref`, `flutter_version`, `engine_revision`, and optional `architecture` (default `ohos-arm64`; accepted values are `ohos-arm64` and `ohos-x64`). The workflow is candidate-only and declares no signing secrets.
- Approved final-wave core SHA is `8e031313ffc8d531c5a6b4d131f721f35da04c86` under the 2026-11-28 03:30 ruling. The wave requires the core helper's OHOS mode with the Flutter fork root and exact fork SHA before pub/build; it validates and preserves the native view. Verify resolved vendor roots after resolution. Both pubspec path entries and their live lock metadata use `../qflistudio-core`; Dart package identifier remains `qfli_studio_core`.
- OHOS Flutter is pinned to tag `3.41.10-ohos-1.0.1`, commit `adaf911c35c9136a7d18fc424d714c9ec7724e60`. The script checks the supplied engine revision against that commit's `bin/internal/engine.version`, `42d3d75a56efe1a2e9902f52dc8006099c45d937`.
- HarmonyOS Command Line Tools are pinned to `clt-26.0.0.851`. The two release chunks are SHA-256 checked before extraction. SDK metadata must report API 26 / platform 26.0.0. The workflow inserts `compileSdkVersion: 26.0.0` into the default product object only in the runner checkout and rejects signing configuration in the public profile.
- Before building, the script removes ignored OHOS native outputs, raw Flutter assets, HARs, and build directories so the build cannot silently consume local native binaries. It requires Flutter to regenerate the target ABI's `libapp.so` and Flutter runtime HAR.
- After SDK extraction, the pipeline finds the pinned SDK ETS loader, sets `OHOS_ETS_LOADER`, and invokes `node tool/verify_native_document_bridges.cjs` exactly once. It retains the JSON status and verifier log as 3-day diagnostics. The verifier now fails with an actionable message when `OHOS_ETS_LOADER` or its TypeScript/json5 modules are absent; its existing checks are unchanged.
- The workflow verifies a real unsigned HAP, then immediately copies the verified HAP into the 14-day candidate staging directory and atomically writes its provenance before attempting App Pack or diagnostic work. Upload eligibility is set only after both staged files exist successfully; `hap_info` alone never enables upload. A staged HAP is not recopied or cleared during later finalization. Provenance updates use atomic replacement, so a later write failure leaves the prior staged evidence intact. The workflow then independently attempts the genuine Flutter/Hvigor App Pack build and verifies `pack.info` and embedded entry HAP contents. A missing/invalid App Pack sets an explicit blocker and fails the job while preserving the already-staged verified HAP candidate.
- Required outputs remain `artifact_name`, `artifact_path`, `provenance_path`, `app_pack_path`, `app_pack_available`, `signing_state`, `runner_disk_before_bytes`, `runner_disk_after_bytes`, and `blocker`. Candidate artifact name is `qflistudio-note-ohos-candidate-${architecture}`. HAP path is `dist/ohos/qflistudio-note-ohos-${architecture}-${note_ref}.hap`; provenance is adjacent. `.app` path/hash appears only after a genuine verified App Pack exists.
- Candidate artifact upload reads only `dist/ohos/candidate-artifact/`, requires files, and retains them for 14 days. Diagnostics/intermediates upload reads only `dist/ohos/diagnostics/` and retains them for 3 days. The bounded intermediate manifest covers regenerated native library/HAR and selected `.dart_tool/flutter_build` files, with per-file and total size limits and SHA-256 entries. SDK and dependency caches are excluded.
- Safe package checksums, input refs, signing state, intermediate checksums, runner disk telemetry, verification state, and blockers are written to the Actions log/summary. Runner cleanup uses an exact preapproved tool list, rejects symlinks/out-of-scope paths, invokes noninteractive `sudo rm` only for those paths, and fails clearly with telemetry if cleanup fails or available space remains critically low. The workflow does not claim the standard runner meets the 100 GB HarmonyOS recommendation.
- The command runner drains output asynchronously and enforces its per-command timeout while the child is running.

## Focused HAP preservation fix (static review)

- A verified `hap_info` record can exist before the HAP is copied and its upload evidence is staged. The pipeline now tracks the successful HAP copy and complete candidate stage separately. The workflow upload condition follows `hap_verified`, which is set only after the staged HAP and provenance are both available.
- The staged HAP is copied once before App Pack execution. Finalization updates provenance atomically and never clears or recopies the staged HAP. If intermediate copying, App Pack processing, provenance refresh, or diagnostic finalization fails later, the previously staged HAP and provenance remain available and the step still reports failure.
- Static failure-path review covered HAP copy failure, stage/provenance failure, App Pack missing or invalid, disk exhaustion during later intermediate copies, and diagnostic finalization failure. No local build, test, analyzer, install, download, or script execution was run. Hosted workflow validation remains pending.

## Evidence and limitations

- Official GitHub API evidence was read for the fork commit and engine version, CLT release and chunk digests, Actions pin SHAs, SDK/API pairing, and App Pack/HAP command support. No sibling local directories were inspected.
- No local build, test, analyzer, dependency install, SDK install, artifact download, or Python compilation was run. This report records implementation and static source evidence only.
- No GitHub-hosted workflow run has validated the SDK archive layout, ETS loader location, runner capacity, HAP output path, App Pack format, or package verifier. The first hosted run may expose a capacity/tool-layout blocker; it must remain visible in diagnostics and outputs.
- GitHub Actions has zero repository signing secrets and zero self-hosted runners. Output is always marked `candidate-unsigned`, never production.
- The standard hosted Linux runner's reported 14 GB storage is below the HarmonyOS CLI guide's 100 GB recommendation. The user-approved hosted attempt remains the only attempt; no paid runner, organization change, or repository transfer is included.

## Handoff status

The prior OHOS implementation received static review. The current approved core wave uses `8e031313ffc8d531c5a6b4d131f721f35da04c86` and the consumer contract in core-dependency.md. This is not completed cloud build or package-delivery acceptance. Review the wave's integration and exact hosted results before final acceptance. Any SDK/capacity/App Pack failure remains a blocker, with the HAP preserved when HAP verification succeeded.

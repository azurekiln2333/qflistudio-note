# Execution plan

User explicitly requested Trellis first, then autonomous implementation, conventional commits and pushes when possible. This overrides redundant process confirmation gates; original requirements are preserved.

1. [x] Read the attachment, existing task/dirty state, sibling ownership and current toolchain/device state.
2. [x] Persist complete PRD, design, execution plan and worker context; activate task.
3. [x] Host baseline clean: analyze +66 tests. Existing parser/editor/native source audited; this does not satisfy the target-first gate.
4. [x] Central offline resource policy/export/navigation integrated; entity/UNC/source-fidelity and real local-image decode regressions pass.
5. [x] Unsaved Markdown diagnostics, source wavy ranges and navigable Problems/real bounded Output integrated and tested.
6. [x] Direct FunctionsTab tools verified at 360/1200px and 1.8x text, preserving shell terminal callback.
7. [x] Candidate content library: 220 host-verified examples +4 tutorials/22 lessons, independent ID manifest and actual renderer assertions. Repository/profile/assets fully wired. Device acceptance remains open.
8. [ ] Audit native document bridges and build OHOS HAP with the configured current toolchain; verify every example on OHOS when a device is available.
9. [ ] Obtain cross-product/common-core evidence for each requirement; do not substitute Note checks for all-language runtime proof.
10. [ ] Run independent quality review; update executable specs; commit only owned reviewed changes; push if configured.
11. [ ] Audit all R1-R10 before marking the unified goal complete.

Latest host verification: 264 tests pass, `dart analyze lib test tool` clean; dual-ABI unsigned PackageHap succeeds. Exact artifacts/results and open signing/device gates are in `research/final-handoff.md`. Do not archive or close this task from host-only results.

## Verification

- `dart analyze lib test` and `flutter test` using `<flutter-ohos-sdk>`.
- Per-item source/expected HTML assertions plus real widgets, local resource negative/positive cases, selection/IME and navigation from Problems.
- `flutter build hap --debug` (or authoritative supported command discovered with `flutter build hap --help`); inspect ArkTS/build failures rather than weakening gates.
- `hdc list targets` and installed-package/device renderer coverage: currently `[Empty]`, therefore device acceptance is not proven.
- Logs under `build/offline-note/`; durable findings under this task's `research/`.

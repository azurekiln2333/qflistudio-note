# Android Actual-Handler Gate: Evidence Review and Commit Recommendation (2026-10-26)

Basis: C599 ran `tool/verify_android_offline_bridge.ps1 -CheckNegativeControl`;
result 23/23 assertions PASS and restored-online negative control rejected.
This is source/evidence review only. **Not executed**: Kotlin, Java, SDK, tests, builds.
No source edits. Prior review retained unmodified at `note-android-gate-review-20261026.md`.

## 1. Blockers to the narrow claim: **none**

The narrow claim — "the actually compiled Android offline handler refuses
`openUrl`/`openAgreement` on host" — is supported by four matching evidence links.

1. **Input binding.** `result.json` records `sourceSha256=bab13c4b…e8e6a`; the current
   `MainActivity.kt` hashes identically. Checker `b84a63e5…` and shim `bfcf03cf…` also
   match the files on disk. The snapshot
   `inputs-7463829553df4670904e9fe2d3b47a98/MainActivity.kt` is byte-identical to current
   source, which rules out "old compile labelled as new source".
2. **Artifact binding.** `compiledJarSha256=52b3dbbd…f7d8d7dc` matches the measured
   `main-activity.jar`. That jar holds only
   `com/azurekiln/qfli/note/MainActivity.class` and `$Companion`, no second MainActivity.
3. **Execution result.** `check.log` reads
   `PASS actual compiled Android handler: 23 assertions`. The 23 is
   9 urls x 2 methods + 1 non-Map x 2 + 1 unknown + 2 MIME, matching Java:35-63.
4. **Negative control discriminates.** `negative-check.log` reads
   `AssertionError: openUrl must refuse before parsing URL/launching Activity; got INVALID_URL`
   (Java:43). ps1:135-138 requires both a non-zero exit and that exact string;
   `negativeControlRejected=true`.

**No classpath shadowing** (prior concern resolved): `check-classes/` holds only the checker
and the shim, no MainActivity. The negative run uses `$classes,$negativeJar,$classpath`
(ps1:133), which excludes `$compiled`, so the negative MainActivity must come from
`negative.jar` (`2a2140ab…`). The negative snapshot differs from the original only in the
refusal branch; the diff is clean.

**Honest boundary.** `deviceExecuted=false`, `accepted=false`, and `evidenceScope` states
that no device or local picker/provider proof exists. This matches reality.

## 2. Non-blocking future improvements (prior numbering retained)

- **F1 Annotation not POM-bound** (ps1:20-23): `result.json.classpathInputs` shows
  `annotation-jvm-1.9.1.jar` was used, while the embedding POM declares
  `androidx.annotation:annotation:1.8.1`. This is a compile-time input and does not change
  handler behavior, so it does not block. The classpath is still not the app's full
  resolved dependency set.
- **F2 FlutterJar picked by sort-last** (ps1:16-18): only one version is cached now and its
  hash is recorded, so this is acceptable today.
- **F3 Negative control off by default** (ps1:8,112): it was enabled for this run, so the
  claim is backed. The residual risk is that a **future** default run reports PASS without
  negative-control evidence.
- **F4 Snapshots never collected** (ps1:69,162-165): three directories have accumulated —
  `inputs-7463…` (10/26, this run), `inputs-77cc…` and `inputs-e26f…` (10/24, older
  interrupted runs holding only three sources and no jar). Cost is disk and identification,
  not correctness.
- **F5 Negative regex coupled to indentation** (ps1:125, hardcoded 12 spaces): a reformat
  fails loudly, which is safe.
- **F6 Negative control stops at `INVALID_URL`**: a null url returns at `isNullOrEmpty()`
  and never reaches `startActivity`. The negative control therefore proves "reads arguments
  first, then refuses", and does **not** prove "blocks the launch". This bounds the claim
  wording; it is not a gate defect.

## 3. New in this pass

- **N1 Fragile JDK dependency.** The checker bypasses Activity construction with
  `Unsafe.allocateInstance` plus `theUnsafe` reflection. `compile.log` and
  `check-compile.log` already report "A terminally deprecated method in sun.misc.Unsafe"
  and three internal-API warnings. The current JDK works (already PASS); a future JDK may
  remove the method. Recommend a controlled seam (test-only factory or a protected
  construction entry) instead of Unsafe.
- **N2 Stale artifacts inside the evidence directory.** `fixture-check/` (the 10/23 fixture
  approach) still sits at the top of the evidence directory beside this run's
  `inputs-7463…`. A manual reader may pick the wrong one. Recommend cleanup, or a note in
  the ledger naming only `inputs-7463829553df4670904e9fe2d3b47a98` as C599 evidence.
- **N3 Evidence cannot be committed.** `build/` is ignored by `.gitignore:8,36`, so
  `result.json` and the logs never reach the repository. Without a separate digest summary,
  C599 evidence may vanish after a clone.

## 4. Diagnostic snapshots retained (not deleted this pass)

`build/note-android-offline/` is left untouched; digests recorded only:

| File | sha256 |
| --- | --- |
| result.json | `36ce9571…6a8400` |
| check.log | `7448f96c…28eec5` |
| negative-check.log | `7fe32ad3…2c34` |
| main-activity.jar | `52b3dbbd…f7d8d7dc` |
| negative.jar | `2a2140ab…3f3ca9b825` |

## 5. Commit recommendation

**Commit, with a narrowed scope. Do not present host evidence as device evidence.**

Worth committing:
1. `tool/verify_android_offline_bridge.ps1`, `tool/native/AndroidOfflineBridgeCheck.java`,
   `tool/native/android_stub/io/flutter/embedding/android/FlutterActivity.java`
   (all currently untracked, `??`).
2. The `MainActivity.kt` change (currently `M`), kept in step with
   `.trellis/spec/backend/document-bridge.md`.
3. A new evidence summary, e.g. `research/note-android-gate-evidence-20261026.json`,
   copying `sourceSha256`, `compiledJarSha256`, `inputHashes`, `classpathInputs`,
   `negativeControlRejected` and `checkedAt` from `result.json`, plus the five digests in
   section 4. This offsets N3.

Suggested commit message:
`test(note): gate the Android offline handler on the actual compiled source`

**Limits that the commit message and acceptance record must carry:**
- Host execution with `deviceExecuted=false`; no device, picker/provider or persisted-grant
  verification.
- Gradle is bypassed, so manifest merge, R, resource errors and applicationId packaging are
  **outside** this gate.
- The checker rejects the compiled restored-online copy at the expected refusal
  assertion. Its null-URL case returns `INVALID_URL` after argument parsing.
  That negative execution does not reach the Activity launch (F6).
- The compile classpath uses annotation 1.9.1 while the embedding declares 1.8.1 (F1). This
  proves handler behavior; it does not claim parity with the app's full dependency graph.

Do not fold F1-F6 or N1 into this commit. They are reproducibility hardening and would
change the script that produced the existing evidence. Track them as a separate task so a
verified gate is not mixed with a new script.

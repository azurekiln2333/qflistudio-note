# Hosted Android shell-UID green evidence

## Bounded result

Both reviewed x86_64 emulator profiles passed fixed-corpus execution and
cancellation/reaping in runtime run `47315715860`, attempt `1`.
The observed execution UID is Android shell UID `2000`.
This record is not Next-UID, product, extension-APK, runtime-acceptance or release
acceptance. Arm64 passed the build job only; its execution steps were skipped.
The cross-app toolchain task is not completed by this result.

## Exact source and run identity

| Field | Observed value |
| --- | --- |
| Repository / PR | `azurekiln2333/qflistudio-note`, PR `4` |
| PR head | `1d57267c304817c29a53174e800c975451d2219f` |
| Branch | `feat/note-android-process` |
| Event | `pull_request` |
| Actual synthetic checkout | `a6d064574e690425aea6ce4853958f8b7fcc6960` |
| Checkout base parent shown in log | `5084f45a89a69775ab5d99f478fc5718fd50e36b` |
| Workflow | `Note runtime probe + Android shell UID (draft)` |
| Run / attempt | `47315715860` / `1` |
| Run status / conclusion | `completed` / `success` |
| x64 job / workflow job key | `144982101830` / `probe` |
| x64 job status / conclusion | `completed` / `success` |
| x64 job started / completed, UTC | `2026-12-04T10:25:37Z` / `2026-12-04T10:46:11Z` |
| Run created / last updated, UTC | `2026-12-04T10:25:03Z` / `2026-12-04T10:46:11Z` |

Run: <https://github.com/azurekiln2333/qflistudio-note/actions/runs/47315715860>

x64 job: <https://github.com/azurekiln2333/qflistudio-note/actions/runs/47315715860/job/144982101830>

The checkout log records the merge of the PR head into the base at line `132`.
The full checkout SHA follows `git log -1 --format=%H` at lines `134–135`.
Both final result JSON objects bind `githubSha` and `noteCheckoutRef` to that
same synthetic checkout, not to the PR head.

## Per-profile execution results

| Field | API 29 | API 35 / 16 KiB |
| --- | --- | --- |
| Image package | `system-images;android-29;google_apis;x86_64` | `system-images;android-35;google_apis_ps16k;x86_64` |
| Result `status` | `passed` | `passed` |
| Actual `observedApi` | `29` | `35` |
| Actual `observedPageSize`, bytes | `4096` | `16384` |
| Actual `observedUid` | `2000` | `2000` |
| `cancellationAndReaping` | `true` | `true` |
| `cleanupUnconfirmed` | `false` | `false` |
| Original action outcome | `success` | `success` |
| Final JSON log line | `4626` | `4941` |
| Final JSON timestamp, UTC | `2026-12-04T10:44:00.3853411Z` | `2026-12-04T10:46:00.9349428Z` |

Both JSON objects report exactly this nine-case array, including its order:

```json
["C01","C02","C03","BOM01","C04","C05","C06","C07","C08"]
```

The field is `byteExactCases`. This records full framed-response byte parity,
not a normalized HTML comparison. The cancellation control is separate from
these nine corpus cases.

Both final JSON objects also record `workflowRunId=47315715860`,
`workflowRunAttempt=1` and `workflowJob=probe`.
Original outcomes are logged as `API29_OUTCOME: success` and
`API35_OUTCOME: success` at lines `4997–4998`.

Run metadata confirms success for KVM preflight (step `4`), runtime/Kernel build
(step `13`), both emulator actions (steps `14–15`), mandatory checker aggregation
(step `16`), summary (step `17`) and diagnostics upload (step `18`).
The aggregate requires each original action outcome to be success and each
completed checker marker to contain `0`; success here is not the old
missing-marker infrastructure-success path.

## Same-job subjects and report identities

Both profile JSON objects report identical staged x86_64 subjects:

| Subject, relative to runtime evidence | Bytes | Runner-reported SHA-256 |
| --- | ---: | --- |
| `stage/android-runtime/dartvm` | `132085880` | `f531f528cf0d5eaf5f9754185435c00f0526f920dbe1612a74fc57e296eb4133` |
| `stage/renderer-kernel/backend.dill` | `9577328` | `a5a0d658f8b85c89c47f1384a8b945b183e330347ce0e8c570241ce96b5472f7` |

The hosted runtime evidence root is `build/ci/runtime-probe/evidence/`.
The final JSON records these report identities under that root:

| Report | Bytes | Runner-reported SHA-256 |
| --- | ---: | --- |
| `android-shell-api29-google_apis-x86_64/report.json` | `102587` | `0d7cd844186a7fd1cd3186e480d6c0433f5abc63727b4f1c1068d7c66d530999` |
| `android-shell-api35-google_apis_ps16k-x86_64/report.json` | `100729` | `3f6b112ff6437be413394d437b37b24ec0f93556eddd0e75367fcd6736c74d5c` |

These are individual file digests emitted by the hosted checker. They are not
Actions artifact archive digests. No artifact was downloaded or locally rehashed
for this independent log review.

## Arm64 and unproved boundaries

Arm64 job `144982102408` (`Build Dart runtime (arm64)`) concluded `success`.
Its runtime/Kernel build step completed at `2026-12-04T10:42:48Z`.
Both Android execution steps and checker aggregation were `skipped` for arm64.
This record therefore contains no arm64 execution result.

Arm64 job: <https://github.com/azurekiln2333/qflistudio-note/actions/runs/47315715860/job/144982102408>

Both x64 final JSON objects retain all of the following as `false`:
`runtimeAcceptance`, `nextUidAcceptance`, `productAcceptance`, `consumerParity`
and `releaseAcceptance`. Shell execution does not establish installed
native-library-directory execution, product/extension packaged-byte identity,
Next-UID integration or signing. This probe supplies no production-signing
or release-eligibility evidence.

## Collection method and next gate

Collected on December 4, 2026 with one complete x64 job-log request and one run
metadata request. Log line references above are one-based positions in the
`5138` lines returned by that job-log request.

```text
gh api repos/azurekiln2333/qflistudio-note/actions/jobs/144982101830/logs
gh run view 47315715860 --repo azurekiln2333/qflistudio-note --json databaseId,attempt,name,headSha,headBranch,status,conclusion,event,url,createdAt,startedAt,updatedAt,jobs
```

Only GitHub log/API text was read. No polling, workflow dispatch, local
validation, dependency installation, artifact download or Git operation was
performed for this collection. This Markdown file is the sole write.

Subsequent acceptance still needs the independently reviewed product/extension
integration, same-ABI package
identity and actual Next-UID gates; this shell checkpoint does not replace them.

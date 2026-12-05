# OHOS receiver lifecycle and release/terminal gap, 2026-12-06

Repository: `E:/MyNewProjects/QFLIProjects/qflistudio-note`. Branch `main`.
Evidence head `e275fe876424163cc9b63fb5743ab93a11b3631f`. Working tree clean
except the untracked `icon/` directory owned by another worker.

This record answers one question: which parts of the copied-project receiver
lifecycle are implemented in Note source, which OS ports are missing, and what
observation order the missing Next-side API18/24 proof must satisfy before the
OHOS profile can become available.

Method: static inspection of tracked source, task records, workflow text and
build configuration, plus Git metadata (`git grep`, `git log`, `git status`).
This session also listed installed DevEco and SDK directories outside the
repository while looking for OHOS API declarations. The installed SDK tree
held no `@ohos.fileshare.d.ts`, so the session obtained no API declaration text
and made no claim from it. No runtime validation ran: no build, test, analyzer,
lint, dependency install, emulator, artifact download or package execution.
The API18/24 input-release receipt is owned by Next
(`research/core-distribution-receipt.md:82-84`) and is a pending gate, not a
Note-source defect. Its absence is recorded here, not investigated further.

Host source order and required OS proof are different things. Section 3
reports the order the synchronized host source executes. Section 5 states the
external observation Next must supply. The two are not interchangeable, and no
observation hook inside Note source can produce Section 5 by itself.

## 1. Conclusion

Note source has three implemented layers and one missing layer.

Implemented:

1. Portable receiver protocol host, synchronized from accepted Core S3 with no
   Note-local change (`ohos/entry/src/main/ets/interop/shared/core/`).
2. Copied-project preview widget that renders admitted bytes without any
   filesystem, provider or network read (`lib/preview/ohos_receiver_preview.dart`).
3. Existing document-open lifecycle for `EntryAbility` and its
   pending-document queue.

Missing:

4. The independent exported receiver Ability, the concrete `ReceiverPorts`
   implementation, and the presentation adapter that would host the preview
   widget inside a receiver session.

Nothing in the repository instantiates the receiver host. The only references
to `createInteropReceiverHost` and `ReceiverPorts` outside the synchronized tree
are documentation lines:

- `.trellis/tasks/12-02-cross-app-toolchains/design.md:95`
- `.trellis/tasks/12-02-cross-app-toolchains/research/core-s3-adoption.md:59`

`git grep createInteropReceiverHost|ReceiverPorts|hasInputReadGrant|createStage`
matches imports and type declarations only. No call site exists.

The arrival order that matters is fixed by Core and cannot be reordered by a
Note adapter. Release is confirmed only after the runtime stop returns its
cleanup outcome and the stage release returns true. The correlated terminal
reply is attempted after that confirmation is computed, whether or not the
confirmation value is true. An unconfirmed cleanup produces
`transport_failed`/`stop_unconfirmed` and retains the registry slot.

Terminal text is not preview input. `OhosReceiverPreview` consumes admitted
source and resource bytes (`lib/preview/ohos_receiver_preview.dart:11-37`).
The terminal carries bounded text, the result JSON and any output grants
(`event_writer.ets:63-86`). This record makes no claim that terminal text feeds
the preview widget.

## 2. Synchronized Core source identity

| Item | Value | Anchor |
| --- | --- | --- |
| Import commit | `bff2154` | `git log -- ohos/entry/src/main/ets/interop/shared/core` |
| Manifest digest | `075d71ab737c731414a804c094583484210efeb0ddd045df2e9f045a68c497de` | `ohos/entry/src/main/ets/interop/shared/core/CORE-SOURCE.sha256:1` |
| Core pin in CI | `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524` | `.github/workflows/cloud-validation.yml:17` |
| Source-parity check | `sync_ohos_receiver.py --check` | `.github/workflows/cloud-validation.yml:58-62` |
| Public barrel | exports host, ports, codecs, grants, reply writers | `index.ets:1-17` |
| Studio caller bundle constant | `com.azurekiln.qflistudio` | `identity.ets:3-6` |
| Caller keys | `ohos.aafwk.param.callerBundleName`, `callerUid`, `callerToken` | `identity.ets:4-6` |

The synchronized tree is imported bytes. Note owns no edit inside it, and this
record proposes none. Opening, revoking or reordering the URI release route
inside that tree would diverge from the pinned Core SHA and fail the
parity check above.

## 3. Implemented lifecycle, exact source lines

All Core paths below are repo-relative under
`ohos/entry/src/main/ets/interop/shared/core/`.

### 3.1 Entry points and pre-side-effect authentication

- `receiver_host.ets:32-34` maps `onColdStart`, `onWarmWant` and
  `requestCancel` onto `accept(want, false|false|true)`.
- `receiver_host.ets:82-88` normalizes the system caller and rejects
  `caller.bundle !== STUDIO_BUNDLE` before any state, clock, capability, reply,
  URI or grant operation.
- `receiver_host.ets:87-88` decodes correlation and returns `ignored` on
  failure, so no reply is attempted for an unauthenticated Want.
- `receiver_host.ets:96` rejects `execute` before admission when
  `ports.hasInputReadGrant(request.flags)` is false. This is the only place that
  decides whether the incoming URI carries a real read grant.
- `request_codec.ets:193-198` closes the parameter key set. `request_codec.ets:236-238`
  rejects a non-`file|content` payload URI, an over-long URI or a non-integer
  flag value.

### 3.2 Session admission and deadline

- `receiver_host.ets:131-136` admits through the registry; a refused admission
  produces a correlated `bad_request` reply.
- `receiver_host.ets:137-140` stores negotiated capabilities and schedules the
  deadline timer from the monotonic clock.
- `receiver_host.ets:141-147` handles an already-expired deadline and returns
  `queued` until `onReady` has set `ready`, which happens at
  `receiver_host.ets:36-41`.
- `session_registry.ets:67-79` keeps one slot. A later Want or a newer
  generation never replaces a retained session. Generation regression is
  refused at `session_registry.ets:73`.

### 3.3 Preparation order

`receiver_host.ets:166-228` fixes this order, and each step checks
`live(session)` before continuing:

1. `:167` read own identity with preparation control.
2. `:169-173` re-read capabilities and require the same digest plus a matching
   negotiation key.
3. `:174-177` build the runtime binding.
4. `:178-184` create the stage and require `stage.fresh`, an equal stage
   binding, equal receiver bundle/uid/token/version, and a valid project root.
5. `:186` read the payload URI through `stage.readArchive(uri, flags, control)`.
6. `:188-200` enforce 64-file and 256 KiB bounds, regular kinds, canonical
   relative paths, no duplicates and per-file SHA-256 equality against the
   request inventory.
7. `:201` materialize admitted files into the owned stage.
8. `:203-217` resolve the capability descriptor, derive the finite input
   and prepare input.
9. `:221-228` call `ports.startRuntime` and receive the handle synchronously.
10. `:229-234` latch completion and route `close`/`receiver_error` to the stop
    reason.

Budget constants are `request_codec.ets:12-13` (262144 bytes, 64 files).
`request_codec.ets:98-106` rejects nested-parent/child path overlap.

### 3.4 Stop, release and terminal ordering

`receiver_host.ets:253-272` latches the first stop reason, cancels the deadline
timer, publishes the cleanup Promise before notifying listeners, and only then
notifies preparation listeners. A `completed` or `close` reason that arrives at
or after the deadline is downgraded to `timeout` at `receiver_host.ets:259-261`.

`receiver_host.ets:274-309` performs the ordered release:

| Step | Line | Effect |
| --- | --- | --- |
| Await in-flight preparation | `:275-277` | Later stages observe the latched reason |
| Stop runtime and require both flags | `:281-287` | `runtimeStopped` and `resourcesReleased` must both be `true` |
| Release stage only after both are true | `:288-293` | Only with a non-null stage and both flags true; otherwise no `release` call and `inputReleased` keeps the `session.stage === null` value |
| Compute confirmation | `:294` | `confirmed = runtimeStopped && resourcesReleased && inputReleased`, three facts |
| Attempt at most one terminal send | `:295-306` | `terminalClaimed` latches the attempt at `:295-296`; the actual send additionally requires a non-null identity and the registry still owning the session at `:302`, and transport loss is swallowed at `:303-304` |
| Retain ownership when unconfirmed | `:307-308` | Registry left busy and `cleanup` cleared for a later retry |

The stage contract that this ordering depends on is `types.ets:148-163`. Its
`release` at `types.ets:162` is uncancelled, idempotent and settles only after
actual cleanup. `types.ets:156` also states that preparation Promises settle
after real I/O quiesces.

Terminal classification is `receiver_host.ets:311-330`. The unconfirmed branch at
`:321` runs first, so `!confirmed` maps to `transport_failed` and
`stop_unconfirmed` even when the stop reason is `timeout`. The `timed_out`
status and `timeout` reason at `:322` are reachable only through the `else`
branch, which requires `confirmed === true`. A release that returns false can
never be reported as `confirmedStop`.

### 3.5 Rejected requests and unauthenticated Wants

Invalid correlation never produces a rejection reply.
`receiver_host.ets:87-88` returns `ReceiverDecision.ignored` on a null
correlation, and `:86` does the same for a caller bundle outside
`STUDIO_BUNDLE`, so neither path calls `replyToStudio`.

`receiver_host.ets:348-353` defines `reject(correlation, code, reason)`. It
takes an already-decoded `ReceiverCorrelation`, so it can only run after
correlation succeeded. It builds a failed terminal with
`confirmedStop: false` at `:350-351` and sends it at `:352`. The call sites are
`:99`, `:106`, `:124`, `:128` and `:134`. Each of these replies is a rejection,
not a release receipt.

### 3.6 Output-artifact expiry is not input release

- `payload_grants.ets:7` fixes `ARTIFACT_GRANT_TTL_MS = 900000`.
- `receiver_host.ets:43-49` states that output expiry does not block confirmed
  stop and does not revoke a live retained output.
- `payload_grants.ets:170` is the output-grant revoke path.

Both stay separate from `stage.release()`. `receiver_host.ets:288-294` never
consults a grant record when computing `confirmed`.

### 3.7 The admission gate consumes the OS grant, it does not create it

`receiver_host.ets:96` asks the adapter whether the incoming flags carry a real
read grant. Note source contains no such adapter, so today nothing in the
repository answers that question for an incoming receiver Want.

## 4. Missing ports and declarations

### 4.1 No receiver Ability and no manifest entry

- `ohos/entry/src/main/module.json5:7` keeps `mainElement: EntryAbility`.
- `ohos/entry/src/main/module.json5:14-72` declares exactly one ability,
  `EntryAbility`, with home, `viewData`/`editData` FileOpen and `sendData`
  Markdown/plain-text skills.
- `ohos/entry/src/main/module.json5:74-84` requests
  `ohos.permission.FILE_ACCESS_PERSIST` and `ohos.permission.READ_PASTEBOARD`.
- No exported receiver Ability, receiver route, receiver skill or receiver
  permission exists. Absence is authoritative: the `abilities` array has one
  element.

### 4.2 Every `ReceiverPorts` member is unimplemented

`types.ets:222-243` declares eleven members. None has a Note implementation.

| Port | Line | Note status | What an implementation must supply |
| --- | --- | --- | --- |
| `receiverBundle` | `:223` | missing | `com.azurekiln.qfli.note` |
| `studioBridgeAction` | `:225` | missing | fixed reviewed Studio action, not a Want route |
| `clock` | `:226` | missing | monotonic `now`, `epoch`, cancellable `schedule` (`:174-179`) |
| `sha256` | `:227` | missing | digest used at `:196` and capability decode |
| `readOwnIdentity` | `:230` | missing | real bundle, uid, token, canonical decimal version |
| `readCapabilities` | `:231` | missing | canonical capability bytes with `actions: []` |
| `hasInputReadGrant` | `:233` | missing | real read-grant bit from the pinned SDK |
| `createStage` | `:236` | missing | fresh owned root, archive reader, materializer, input prep, uncancelled release |
| `startRuntime` | `:239` | missing | synchronous stop handle, no launch inside the call |
| `replyToStudio` | `:241` | missing | fixed destination Studio reply transport |
| `grants` | `:242` | missing | `create`, `persist`, `recover`, `revoke`, `deleteOwnedData` (`:213-221`) |

Identity validation that a future adapter must satisfy is
`identity.ets:36-41`: matching bundle, int32 uid and token, non-zero token, and
a canonical decimal `version`.

### 4.3 Existing document-open lifecycle stays separate and is intact

- `EntryAbility.ets:23-28` queues the cold-start document and does not touch
  the receiver host.
- `EntryAbility.ets:30-34` delivers a warm Want through `deliverDocument`.
- `DocumentBridge.ets:69-83` queues until the Dart `takePending` handshake sets
  `dartReady` at `DocumentBridge.ets:52-55`.
- `DocumentBridge.ets:39-44` accepts only `file://` documents and persists the
  masked read/write modes through `persistDocumentPermission`.
- `PickerBridge.ets:18-36` persists each granted mode separately and returns
  early when the persistence capability is absent.
- `PickerBridge.ets:38-48` activates a persisted mode before opening and treats
  activation failure as a non-fatal warning.
- `PickerBridge.ets:155-166` closes the descriptor in `finally` after a read.

The queue therefore already performs the two actions that the input-release
gate explicitly refuses to treat as proof. A closed descriptor
(`PickerBridge.ets:164`) and a successful persisted grant do not change the
incoming Want grant, and the spec records that distinction at
`.trellis/spec/backend/document-bridge.md:166-169`.

A receiver Want must not enter `DocumentBridge.queueDocument` or
`deliverDocument`. Both paths call `persistDocumentPermission`, which would
convert a temporary receiver grant into a persisted document grant and change
the ownership that the release proof depends on.

### 4.4 Preview widget exists without a host

- `lib/preview/ohos_receiver_preview.dart:11-37` accepts the admitted file map,
  enforces the 256 KiB/64-file budget at `:18-22`, requires the entry at
  `:23-26` and freezes resource copies at `:31-35`.
- `:92-97` and `:105-109` evict decoded images on resource replacement and
  disposal.
- `:111-117` renders the frozen source and returns an empty-state marker for
  blank input.
- `test/ohos_receiver_preview_test.dart:104-130` asserts the frozen source, the
  admitted images and the seven placeholder cases.

No production widget tree instantiates `OhosReceiverPreview`. The only import
outside the widget itself is the test file. The widget's only input is admitted
source and resource bytes; it takes no terminal, result or grant value.

### 4.5 No executable Note-side receiver regression exists

- `ohos/entry/src/ohosTest/ets/test/List.test.ets:1-5` registers only
  `Ability.test.ets`.
- `ohos/entry/src/ohosTest/ets/test/Ability.test.ets:27-38` contains the stock
  scaffold assertion.
- No workflow step invokes `ohosTest`, a local unit test, or a device test.
  `.github/workflows/cloud-validation.yml:58-62` runs the source parity check,
  and `:117-120` runs the Python audit helpers. Both are host-only.

A hosted Note receiver regression therefore has no current home. It needs a new
workflow job, not an edit to an existing one.

## 5. Required external proof versus synchronized host call order

Next owns the API18/24 receipt (`core-distribution-receipt.md:64-66,82-84`).
The spec fixes the evidence at `.trellis/spec/backend/document-bridge.md:164-180`.
That evidence is one ordered observation of one recipient on one still-existing
URI. It is not a sequence of separate sessions, and no second Want or second
terminal substitutes for it. A second session has a different grant and does
not prove what happened to the first.

Required evidence, in this order:

1. **Initial successful open of the incoming URI.** The same recipient opens the
   Studio-supplied URI and reads the Markdown bytes. The spec line 166 records
   that this establishes initial access only.
2. **Actual input release.** The temporary grant for that URI is released in
   fact. Spec lines 156-158 require the stage release to await actual cleanup,
   and line 171 requires the release and the terminal to be independently
   observed rather than inferred from each other.
3. **Denied fresh open on the same still-existing URI by the same recipient.**
   The recipient is the identity that held step 1. The URI must still exist;
   deleting it satisfies nothing (spec line 180).
4. **Correlated terminal delivery.** The delivered terminal carries the same
   session, token, generation, receiver version and capability digest as
   step 1, and its `confirmedStop` value agrees with the step 2 observation.
   Ordering between step 3 and step 4 must be proven, not assumed.

Coverage: ordinary-app API18 and API24 as applicable, plus the stop and failure
paths (spec line 179). The receipt must state which API level produced each
observation.

What Note source can and cannot contribute:

- The synchronized host enforces the call order at `receiver_host.ets:274-309`:
  runtime stop, then stage release, then one terminal attempt, and
  `confirmedStop` equals the conjunction of three facts — `runtimeStopped`,
  `resourcesReleased` and `inputReleased`. The terminal attempt itself is not
  gated on the confirmation value (`:295-306`). That is source evidence about
  call order only.
- Note source contains no observation of an OS grant release, no probe that
  reopens the same URI as the same recipient, and no receipt writer. Section 4.2
  lists the missing ports. There is no observation hook for steps 2-4 anywhere
  in this repository, and this record proposes no invented one.
- A host-side unit test, a fake port, a compiled HAP or a source-parity check
  cannot produce steps 2-4. The spec states this at lines 182-185.

The following observations do not satisfy steps 2-4 on their own. The spec
already encodes each as insufficient at
`.trellis/spec/backend/document-bridge.md:166-171`.

| Insufficient observation | Reason in this source |
| --- | --- |
| Receiving descriptor closed | `PickerBridge.ets:164` closes per read; the Want grant survives |
| Ability destroyed | `dispose` only stops the session (`receiver_host.ets:43-49`) |
| Persisted permission revoked | Receiver grants are temporary and distinct |
| Output grant expired after 900000 ms | Applies to outputs only (`payload_grants.ets:7`) |
| Same URI readable through a persisted grant | The document path persists the grant (`DocumentBridge.ets:39-44`) |

Two failure branches change what a receipt can assert, and both belong to the
stop/failure coverage the spec requires at line 179:

- Runtime stop unconfirmed: `receiver_host.ets:281-287` reads `runtimeStopped`
  and `resourcesReleased` independently from the stop outcome, so either one
  not `true` suffices; both become false together only in the `catch` branch.
  `:288-293` therefore skips `stage.release()`, and the boolean stays at its
  `:288` initial value, which is `session.stage === null`. That initial value is
  `true` only when no stage exists: no stage means no temporary input to release
  and no `release` call. When a stage does exist, the skipped call leaves
  `inputReleased` false. Either way `:294` can force `confirmed:false`, and
  because the unconfirmed branch runs first at `:321`, the terminal reports
  `transport_failed` with `stop_unconfirmed`, including when the stop reason was
  `timeout`; the `timed_out` status at `:322` is not reachable on this branch.
  The registry slot stays busy (`:308`). A later cancel for the same binding must
  still find the session (`session_registry.ets:83-86`,
  `receiver_host.ets:107-114`). A receipt taken on this branch cannot claim
  step 2 of Section 5.
- Deadline expiry with confirmed cleanup: `receiver_host.ets:141-144` and
  `:246-251` latch `timeout`. `:259-261` downgrades a late `close` to `timeout`.
  When all three confirmation facts are true, `:322` reports `timed_out` with
  reason `timeout`. A stage that exists must be released through `:291-293`
  before that classification is observed. A null stage contributes
  `inputReleased:true` from `:288` and requires no release call. The same three
  facts decide which of the two terminal branches applies.

## 6. API18/24 applicable scope

Note source applicability is fixed by the build profile, not by any receiver
code.

- `ohos/build-profile.json5:7` sets `compatibleSdkVersion` to `5.1.0(18)`. The
  receiver Ability must run on API 18.
- `ohos/build-profile.json5:9` sets `targetSdkVersion` to `6.1.1(24)`. The
  behavior at API 24 is what the target build is evaluated against.
- `ohos/entry/src/main/module.json5:8-10` lists `phone`, `2in1` and `tablet`, so
  the release proof must state which device types were exercised.
- `.trellis/spec/backend/document-bridge.md:179` requires coverage of "ordinary
  app API18/24 as applicable". The receipt must therefore report both API
  levels or state a source-backed reason why one level has no separate
  behavior.

The receipt must report the API level and device types it exercised. It must
not attribute the release to the existing document path. `PickerBridge.ets` and
`DocumentBridge.ets` serve the document-open queue, which `module.json5:7`
keeps as `mainElement`. The spec puts that queue outside the receiver gate
(`.trellis/spec/backend/document-bridge.md:154`). Persisting a document grant
(`PickerBridge.ets:18-36`) or activating one (`PickerBridge.ets:38-48`) is an
admission convenience for user-picked documents and stays unchanged. It is not
a route for releasing an incoming receiver grant, and this record proposes no
persist-then-revoke receiver branch on top of it.

The received-system revoke API excludes ordinary apps
(`core-distribution-receipt.md:80`). No Note source path, and no synchronized
Core path, calls a general URI revoke. `payload_grants.ets:170` revokes only an
output grant. A receipt that relies on a revoke call cannot be produced from
this source.

## 6a. Paused adoption state

Core package adoption stays paused under the current CLI priority
(`research/core-distribution-receipt.md:3-6`). The Note application and the
synchronized OHOS source stay pinned to accepted S3
`97cad7ed134f6f9f3f1dae00a1a4a51586b4a524` (`.github/workflows/cloud-validation.yml:17`).
Neither platform becomes available. This record records a gap. It does not
advance adoption, change the pin, or open the CLI-priority hold.

## 7. Exact proposed hosted regression paths

The table lists existing and proposed future paths. The preview row already
exists; the other rows do not. Each row names the coverage that would attach to
it. Nothing here is authorized by this record. Source changes require a branch
and PR with green exact-head checks.

| Path | Kind | Required observation | Blocks |
| --- | --- | --- | --- |
| `.github/workflows/ohos-receiver.yml` | new workflow | `pull_request` trigger, exact Core SHA checkout, parity check, then the receiver jobs | all OHOS receiver evidence |
| `ohos/entry/src/ohosTest/ets/test/OhosReceiverHost.test.ets` | new device test | synchronized host call order through a real `ReceiverPorts` implementation | receiver stage, runtime, terminal call order |
| `test/ohos_receiver_preview_test.dart` | existing Flutter widget test | admitted-byte preview, image-cache disposal and blank-input marker stay unchanged | preview byte ownership |
| `ohos/entry/src/ohosTest/ets/test/OhosDocumentQueue.test.ets` | new device test | cold and warm external document open, and no receiver Want entering `DocumentBridge` | existing document behavior |
| `tool/ci/verify_ohos_receiver_manifest.py` | new host-only checker | one exported receiver Ability, unchanged `mainElement`, unchanged permission list | declaration drift |

No row adds UI behavior. The preview test row extends existing coverage of
admitted-byte rendering, disposal and document-queue isolation. It decides no
presentation timing and no terminal display rule.

These paths are proposals, not authorizations. No path in the table carries
Section 5 evidence. Steps 2-4 of Section 5 require the Next-owned receipt or a
reviewed amendment, and no Note test file can stand in for them
(`.trellis/spec/backend/document-bridge.md:182-185`).

Ordering constraints for the future work:

- `OhosReceiverHost.test.ets` exercises host source order only. It runs against
  fake or real ports and says nothing about OS grant release.
- `verify_ohos_receiver_manifest.py` can land with the Ability declaration but
  proves declaration shape only.
- `test/ohos_receiver_preview_test.dart` covers admitted-byte rendering only. It
  is not a substitute for device evidence and asserts no presentation timing.

## 8. Preserved constraints

- No revoke API, Ability, permission, pin or availability flag is proposed
  here. The manifest, the Core pin and both capability profiles stay unchanged.
- The Note receiver profile stays unavailable. `ohos/entry/src/main/ets/interop/shared/core/capability_codec.ets:144`
  is the empty-profile admission that a future generated document must satisfy.
- This record adds no production source. It adds one research file.

# Hosted probe fixes and bounded status

This note records the hosted failures and source corrections reviewed on
December 3, 2026. It is source and log evidence only. The run results below do
not establish runtime acceptance, package availability, or release eligibility.

## Identity and pins

The amendment 3 contract pin is `2ceb001003b4185b01544242116bb7fb0d07e1e4`.
The known shared inputs remain Core
`8e031313ffc8d531c5a6b4d131f721f35da04c86`, official Flutter
`ae9b586f34a8443573f82ef57c3bf914a908cbf7`, and the Dart runtime probe pin
`fa8c1270c374c1346931583a17c3b7f278d3822d`. These pins identify source inputs;
they do not turn a successful source build into a runtime or device result.

Hosted pull-request runs have two identities that must remain separate: the
run's event head and the checkout selected by its workflow input. For OHOS run
`47044534199`, the recorded event head was `c6739d40fbee3103bf69cdb432d6b9d7e94cefc7`,
while the log records `NOTE_REF=af7c6ae8b6ff643e85126e7c7785a16897104d7d`.
The scaffold failure is associated with head `c6739d40fbee3103bf69cdb432d6b9d7e94cefc7`.
For runtime run `47044534084`, the known Dart/Flutter/contract pins are above,
but the event head and actual Note checkout ref are not present in the evidence
recorded here. Do not infer that checkout from a later source-fix commit.
Future closeout must record each run's event head and actual workflow checkout
from its own evidence.

## Android scaffold probe

Scaffold run `47044534172` checked head `c6739d40fbee3103bf69cdb432d6b9d7e94cefc7`
and failed the static checker because the module had moved from the legacy
`android {` accessor to the public
`extensions.configure<ApplicationExtension> {` DSL. The checker only recognized
the former and therefore reported that the module did not configure the Android
extension.

Commit `0fa2655df3b461ef2535c4816de76df39954cde1` fixes only this checker
boundary. It recognizes exactly one of the two supported configuration forms and
continues to require that `verifyToolchainPayloadStaged` is registered before
the Android extension is configured. Payload presence, ELF-header, packaging,
manifest, and workflow security checks remain unchanged. The failing run
predates this correction; the correction still needs exact-head hosted CI.

## Android runtime probe

Runtime run `47044534084` compiled the ARM64 candidate, then failed while
materializing the GN target `//runtime/vm:vm_platform`: the probe treated GN's
phony graph output as a filesystem file. The target is a graph action, not the
runtime data file itself.

Commit `dcc497957f0d29ab3d22703e007cd0f25311d937` preserves the graph output
`phony/runtime/vm/vm_platform` as an unstaged graph record and hashes the concrete
outputs `vm_platform.dill` and `vm_outline.dill` from the pinned output directory.
This correction keeps the graph target and concrete platform-data evidence
distinct. The probe remains feasibility evidence; it does not prove Android
loading, Next-UID execution, product-preview routing, APK member identity, or
release eligibility.

## OHOS bootstrap probe

OHOS run `47044534199` reached and passed the SDK-backed native DocumentBridge
verification. The first Flutter CLI call, `flutter config --enable-ohos`, then
downloaded the Dart SDK and began `Building flutter tool...` / `Resolving
dependencies...`. The pipeline's 120-second subprocess deadline expired and
returned exit 124. The App Pack was not produced because the HAP build had not
started; this is a bootstrap timeout, not an OHOS source failure.

Commit `1f44609e5f55fd453b75b7d180aa68fae7a1796c` raises only the
`flutter config --enable-ohos` invocation to 1800 seconds and leaves the ohpm
and hvigor probes at 120 seconds. It does not change the build, package, or
verification semantics. The correction still needs exact-head hosted CI.

## Bounded acceptance status

Cloud run `47044534327` and Native run `47044534483` were successful at the
older `c6739d4` source and are historical evidence only. They do not cover
`0fa2655`, `dcc4979`, or `1f44609`. The latest corrections require exact-head
pull-request workflows before they can be used as evidence. No runtime
acceptance, Next-UID proof, renderer parity, OHOS device acceptance, profile
availability, candidate release, or production signing claim follows from the
runs or corrections recorded here.

## December 4: PR #4 startup and gate correction

PR #4 head `3c5cad0d97b751376b611a422687b7b0ba65609b` had seven
successful workflow conclusions: Cloud `47242051846`, scaffold `47242051452`,
backend parity `47242051581`, runtime `47242051379`, OHOS `47242051480`,
Native `47242051406`, and installers `47242051589` (13 successful jobs).
These conclusions do not prove Android execution: the emulator actions used
blanket `continue-on-error`, and both emulator startup attempts failed.

Commit `3ce8d9d5377115c949d9da3771cb189621aec508` added per-profile checker
markers and aggregate enforcement. Runtime run `47272330024`, attempt 1,
x64 job `144837680690`, used synthetic checkout
`fafad140fcabf1df903d87da5237dc1c0415a2da`. Its full job log was read through
the GitHub API without downloading an artifact. Both emulator launches supplied
`-no-accel` and the action appended `-accel off`. Emulator 37.3.10 reported
that software CPU emulation is unsupported, exited, and the action subsequently
timed out waiting for boot. The log records both action outcomes as `failure`.
The aggregate step still exempted absent markers as infrastructure failure, so
the workflow concluded success without executing either Android corpus.

Independent source review found that absent markers also result from wrapper
syntax errors or inability to create the first marker. Remove that exemption.
Both original action outcomes must be `success`, and both completed checker
markers must contain `0`. Retain per-action tolerance only to attempt both
profiles before the mandatory aggregate step. Preserve always-run diagnostics.
Restore hosted KVM setup, wait for udev, distinguish absent/wrong-type/access
failures, and remove software-acceleration flags. These corrections need fresh
exact-head hosted evidence; the previous successful run is not an execution pass.

The earlier KVM preflight at head `4a4bf29326a99530376cda6a90bf2d5a985cf9aa`
failed in runtime run `47202707366`, attempts 1 and 2, jobs `144598429420`
and `144669721959`. It did not record device type or access diagnostics, so those
logs do not identify which prerequisite failed. The new preflight supplies that
evidence instead of increasing emulator boot timeouts.

Note adopted exact Next amendment 5
`67b384e0be946af43796852ceb920f15ee0b5c42`, design blob
`40c81bc0e2da3c9339ecaab8c0069627d92c637a`, in commit
`7feb15f12cbc9b831f8c303a704264c75bc60342`. Independent source review passed
the 12-file pin/planning change. A46 remains pending at the real wire boundary.
Core S3, Next-UID, three-surface product routing, same-ABI package identity,
OHOS receiver and release acceptance remain open. Keep the task in progress and
the profiles unavailable.

### Successful KVM startup exposed two metadata assumptions

Head `9a27ee1e345a1bbc24c231a696a241449c572124`, runtime run `47285213970`,
x64 job `144880269050`, used checkout `4cd7f7e6a0f4fa26efbe756894bbf5c96ac81134`.
The KVM preflight observed a character device with mode 666 and read/write
access. Both emulators booted. The checker then rejected the feature list
because it split `adb features` output on commas instead of lines. The strict
aggregate correctly failed. Commit `0306013049e84ece42331ccc5f99d49cd6af284a`
corrected the CLI parser, logged negotiated features and added a real remote
exit-37 calibration without changing the shell-v2 requirement.

Run `47292154268`, x64 job `144902886857`, at that head used checkout
`0f764654886349f4038d362b2460ea510ce99581`. Both profiles booted and returned
`shell_v2` with feature-query exit 0. Both then failed at the separate emulator
version query, before transport calibration or any corpus execution. The old
query discarded its captured diagnostic on nonzero exit; its exact failure
reason was therefore not recorded. Use the installed executable's supported
headless version path and retain bounded output, exit status and file hashes
before requiring success. This requires fresh hosted results, not a relabelled
pass. AOSP QEMU source `ae9d18d2b6261179fbd57fffec720a04f7bfb053`,
`android/emulator/main-emulator.cpp`, recognizes `-version` and `-no-window`
and selects the headless executable without Qt setup.

The failure class is an implicit CLI boundary assumption, compounded by missing
pre-rejection diagnostics. Keep actual command syntax/output contracts in the
cloud-delivery spec. Keep mandatory aggregate checks and calibrations separate
from mere workflow conclusions. No corpus, product, Next-UID or release pass
follows from either failed run.

### Preserve the first real Android process failure

Head `25ac8a7bdb527bb93c8524696355a0c23a950dcb`, runtime run `47301301543`,
x64 job `144933231335`, used checkout `7eb9d928b09e5c68d40694e1d148aa1d6b28816d`.
Both profiles returned emulator-version exit 0. The API 29 cancellation control
then reported output before EOF; API 35 reported process exit before EOF. Neither
message identified the underlying VM diagnostic because case captures remained
only in the uploaded evidence. Both gates correctly failed, with no corpus pass.

Emit bounded tails from the closed fixed-corpus stdout/stderr captures after
cleanup and before rejecting the case. Keep size/hash records and the original
binary evidence. Record the local ADB exit status and observed byte counts at
failure separately from cleanup's later wait/exit results. These diagnostics do
not change EOF, cancellation, process identity or cleanup acceptance.

Static review also found that the launch fallback could mark an already-exited
VM as observed before sending any request. The request is sent only after
`start()` returns, so a completed corpus cannot explain that branch. Retain the
identity-bound wait evidence and fail startup instead of accepting it as launch
proof. Fresh hosted results must identify the runtime failure before repair.

### Preserve Android mksh background input

Independent source review identified a launcher defect in `<&0 &`. At AOSP mksh
commit `2e46594a0b7f5014d1a6751020dabe80e576c954`, `src/exec.c:275-281` marks
background execution, `:71-73` enters `exchild`, and `src/jobs.c:578-591`
replaces background stdin with `/dev/null` before `:607` reenters `execute`.
The child's explicit redirections are applied later at `src/exec.c:143-158`.
Thus `<&0` copies the substituted descriptor, not the original ADB input.

Save the input descriptor in the parent before background execution. The child
duplicates it onto stdin and closes its extra descriptor; the parent closes its
copy after retaining `$!`. The process tree, wait identity and output pipes stay
unchanged. This corrects the source-proven input loss; fresh hosted VM diagnostics
and the unchanged binary/EOF/cancel controls must establish the runtime outcome.

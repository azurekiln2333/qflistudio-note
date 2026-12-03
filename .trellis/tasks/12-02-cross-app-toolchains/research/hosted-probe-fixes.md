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

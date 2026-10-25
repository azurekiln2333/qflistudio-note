# Actual audit HAP closeout — 2026-10-26

Grant `Note-audit-hap-20261026-01` at global663 was consumed once. The unsigned
OHOS x64 PackageHap and static inspection passed all eight runner phases in
29.522031 seconds. The strict ACK-to-final-publication coordination gate failed
its 110-second limit. Product and device acceptance remain false.

## Timing and release authority

- ACK667: `2026-10-25T20:21:56.016Z`.
- Runner completion: `2026-10-25T20:22:25.699876Z`.
- Retained outer execution session70745: authoritative terminal exit0.
- Pending notice668 did not grant a successor slot.
- The first external final relay exhausted its publication budget at
  279.124243 seconds after the pre-ACK start. It launched no final publisher.
- Late terminal RELEASE672 reached C at `2026-10-25T20:31:49.490Z`, exactly
  593.474 seconds after ACK. That sender returned exit0.
- The later durable sender-terminal recording was 726.359372 seconds after
  ACK. This is the recording time. Exact sender process-exit UTC was not
  captured. Its outer tool invocation took 0.7867792 seconds.

`build/note-audit/actual-20261025T202156Z-409dcd66/main-terminal-release-result.json`
is authoritative for the late terminal release. `main-final-relay.json` retains
the first failed attempt and explicitly points to that authority. Neither late
release nor payload success changes `FAILED_BUDGET` into a pass.

## Cleanup and artifact lifecycle

All eight payload roots and the pending publisher Job are terminal/active0.
Public metadata and profile access metadata were restored. The output lock was
released. Frozen source/tool comparisons found no drift during execution.

After terminal proof, active `artifact/build.json` and
`artifact/unsigned-inspection.json` were moved into `artifact/incomplete-records/`.
Their diagnostic bytes and SHA256s are unchanged. The unsigned HAP is retained.
The evidence JSON records the exact new paths. The historical readiness bytes
were saved as `frozen-readiness-consumed.json`. Current readiness is retired.

The HAP SHA256 is
`bc507e59b75fa1074395b5cc4bf793a1bbf0e22c8928770c1cb1c8bb7d06bb66`.
All nine packaged content assets match their source hashes. The kernel embeds
the bound audit source and identity. None of this verifies entry execution.
Core attribution is HEAD plus frozen dirty inputs, with an explicit
`coreWorktreeDirty:true` marker. Environment limitations L1-L6 remain open.

## Four actual caller Pi reviews

The existing right-side Pi sessions in caller workspace w2A were used. No new
workspace or pane was created. Root monitored their request state. No terminal
model-request failure was observed, so no failed request needed resubmission.

- p2 checked artifact identity, nine assets, ABI, input hashes and acceptance
  limits. Its three record findings were resolved: active successes quarantined,
  old HOLD marked historical, dirty core attribution explicit. Its review is a
  snapshot before those resolutions and before the later macOS commit.
- p3 checked publication failure. Its missing-launch-state concern is valid.
  Its proposed `terminal`/`terminalConfirmed` alias is not the cause: the retained
  external relay reads `pub.get('terminal')`, while the actual runner uses its
  separate `run_phase` result correctly. No alias was added. Its stale active-file
  observations preceded root's quarantine. Observation latency cause is unproven.
- p4 found stale UNRUN ledger text and overly broad README toolchain wording.
  Root corrected the ledger and narrowed all three READMEs to the actual Flutter
  bindings. Chinese mechanical checks report zero violations. Modal confidence
  and device-acceptance limits are preserved.
- p5 had already passed the macOS entitlement source review. Its next source lead
  is Apple bridge readiness/detach handling. Those AppDelegate/Info.plist edits
  remain unowned WIP and are excluded from the entitlement commit. A real Apple
  host is needed for compile and document-provider execution evidence.

## Local publisher repair and limits

The ignored coordinator helper now distinguishes a publisher never launched
from an uncertain started process. Never-launched failure reports
`launchAttempted:false`, `terminal:true`, `delivered:false`. A started or
uncertain publisher still requires positive terminal/active0 proof. Cleanup
exceptions remain recorded. Synthetic tests cover budget exhaustion, prelaunch
failure, uncertain start/query, successful terminal delivery, an active
descendant and cleanup failure. No real process or SDK is launched by them.

Independent implementation/check agents passed seven synthetic controls and AST
syntax checks. The check corrected the fixture so an exited root can still have
an active descendant. Existing helper cleanup closes handles after an uncertain
termination. It therefore cannot later re-observe those exact handles. The
conservative HOLD remains correct, but retained-handle recovery needs a separate
design before another ready request. No terminal-field alias was introduced.

This repair does not establish bounded external observation. No new readiness,
host reservation, signature, install, device action or grant replay is claimed.
Signed target trust/ABI, all244 target renderer cases, native provider IO and
the all-product objective remain open. The Trellis task stays in_progress.

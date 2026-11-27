# QFLINote native integration guidelines

Note has no remote application backend. The native layer supplies system document delivery, pickers, URI IO and platform sharing to the Dart editor.

## Guidelines

| Guide | Applies to |
|---|---|
| [Document Bridge](./document-bridge.md) | Native ready handshake, URI grants, lifecycle and validation limits |
| [Cloud Delivery](./cloud-delivery.md) | Hosted validation, packaging, retention and migration evidence |
| [Device Audit](./note-device-audit.md) | Separate audit build, exact inventory/source evidence and target acceptance |
| [Offline Note Contract](../frontend/offline-note-contract.md) | Product resource/navigation/export policy and diagnostic integration |

## Pre-Development Checklist

Read the native contract and current task artifacts before editing OHOS/Android sources or Dart document delivery. Trace native flags, persisted access, channel readiness and actual IO together. Other platform behavior needs its own evidence.

## Quality Check

Run all validation on GitHub-hosted runners. See the Cloud Delivery contract and root AGENTS.md. Historical local commands do not override this policy.

Compile actual target sources, run `test/external_open_test.dart` and the SDK-backed `tool/verify_native_document_bridges.cjs` harness. Check queue/handshake ordering and read-only/temporary/revoked access cases. Do not replace device open/save/process-restart verification with mocked native tests or a successful unsigned package.

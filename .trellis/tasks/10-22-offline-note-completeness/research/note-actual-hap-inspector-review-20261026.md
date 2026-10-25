# Unsigned audit HAP static inspection review (2026-10-26)

Scope: source-only read of `tool/ohos/inspect_note_audit.py`, `tool/verify_note_package.py`, `tool/ohos/collect_note_device_audit.py` (`build_environment`), `tool/ohos/build_note_audit.ps1`, `tool/ohos/test_inspect_note_audit.py`, and `.trellis/spec/backend/note-device-audit.md`. No SDK/compiler/build/node/java/device command ran; no source edited. Does not re-audit C599.

## Answer

Yes, conditionally. A genuinely produced unsigned audit HAP can be inspected honestly for packaged assets, 244-manifest binding, build identity and ABI, while the inspector keeps `signature.verified=false`, `deviceExecuted=false`, `installationAccepted=false` and `kernel.entryExecutionVerified=false` (`inspect_note_audit.py` unsigned branch + `main` initial report). It never claims signature, device trust or execution. The conditions are the blockers below.

## Concrete blockers to running an honest inspection

1. A bare HAP is not inspectable. `inspect()` reads `<build-directory>/build.json` first and requires many harness fields (`identity`, `inputs`, `sourceSnapshotSha256`, `dependencies`, `buildEnvironment`, `metadataRestored`, `productionSigningProfileUnchanged`, `internetPermissionRemoved`, `deviceExecuted=false`). A HAP produced outside `build_note_audit.ps1` (e.g. ad-hoc `flutter build hap`) fails with `status:FAIL`. The builder does emit a valid unsigned record (`build_note_audit.ps1:230-232,269-270`).
2. Current-source drift fails. Every `record["inputs"]` path and every shared-core path is re-hashed from disk; unrelated concurrent WIP in any snapshot input yields "Source changed after build". Under active multi-agent edits this is the most likely failure.
3. Exact environment equality is required. `build_environment(root)` recomputes `.dart_tool/package_config.json` + `ohos/local.properties` and the four package roots, and must equal both the manifest and record `buildEnvironment`; a sibling `git rev-parse HEAD` must equal `coreRevision`. Any `pub get`/config regeneration or core commit after the build breaks it.
4. Hard-coded nine-asset inventory. `set(local_assets) == CONTENT_FILES` (9 fixed names); adding or removing an authored JSON fails by design and needs an inspector edit.
5. Fixed debug/entry shape. `debug=true`, `buildMode=="debug"`, `mainElement=="EntryAbility"`, `pack.info` bundle match, and no `ohos.permission.INTERNET`.

## What the static PASS does and does not prove

- 244 cases: the inspector does not enumerate 244 items. It asserts `source_manifest["expectedCount"]==244` and byte-equality of the 9 packaged JSONs to current sources, with drift checks on those same files. So it binds "the 244-declared frozen manifest was used and packaged assets equal current sources"; the item enumeration itself is the collector's `manifest` output.
- Identity: the five defines must match the record and appear in `kernel_blob.bin`. This proves build-record-consistent compile-time identity, not SDK-verified versions (no SDK command on the unsigned path).
- ABI: real ELF64-LE header plus `e_machine` per `libs/<abi>/` path, and `libflutter.so` for the expected abi. Engine ABI is checked; the engine *revision* string is only required to be embedded, not matched to the `.so`.
- `verify_note_package.py` is weaker: it checks packaged assets byte-equal current sources and that required engine ABIs exist, with no `build.json`, no identity, no 244 count. It defaults to requiring `arm64-v8a` **and** `x86_64`, so a single-ABI HAP fails unless `--abi` is passed. Its own scope note is "Package contents only".

## Verdict

The inspection story is honest: an unsigned HAP built by the audit harness can yield a packaging/identity/ABI PASS that explicitly withholds signature and device acceptance. The practical blockers are the required harness build record and exact no-drift/environment binding, not the honesty of the claims.
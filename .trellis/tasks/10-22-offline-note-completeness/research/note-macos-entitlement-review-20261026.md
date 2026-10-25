# macOS Entitlements Review (2026-10-26)

Scope: exact `git diff` of `macos/Runner/DebugProfile.entitlements`,
`macos/Runner/Release.entitlements`, and the new `document-bridge.md` paragraph.
Source review only. No SDK, compiler, build, codesign or device commands; no native
edits. Root reports `plistlib` validation passed; that is not repeated here.

## Verdict: PASS (source scope)

## 1. Exact diffs

`macos/Runner/DebugProfile.entitlements` (`@@ -8,5 +8,7 @@`), two lines added:

    + com.apple.security.files.user-selected.read-write
    + <true/>

`macos/Runner/Release.entitlements` (`@@ -4,5 +4,7 @@`), two lines added:

    + com.apple.security.files.user-selected.read-write
    + <true/>

Both files are additions only: no key reordered, no value changed, no key removed.

## 2. HEAD baseline preserved

- DebugProfile HEAD: `app-sandbox`, `cs.allow-jit`, `network.server` — all three still
  present. The Flutter tooling incoming-connection and JIT exceptions are intact.
- Release HEAD: `app-sandbox` — still present.
- `com.apple.security.network.client` appears in **neither** file now, and did not
  appear in either HEAD version. Removal introduced no regression; the current files are
  HEAD plus the single user-selected grant.

The combined effective sets are:

| Config | Capabilities |
| --- | --- |
| DebugProfile | app-sandbox, cs.allow-jit, network.server, files.user-selected.read-write |
| Release | app-sandbox, files.user-selected.read-write |

## 3. Alignment with the official Flutter macOS distinction

The Flutter macOS building guidance distinguishes file-system access from
`network.client`: local Open/Save needs a files entitlement, while outbound network is a
separate `network.client` grant. These diffs follow that split. `user-selected.read-write`
covers user-initiated opens, including Finder "Open With" and NSOpenPanel/`NSOpenPanel`
saves, which is exactly the document-bridge path. No `network.client` is added, so the
offline product claim is not silently widened. This is the correct entitlement for a
sandboxed document editor, and Release previously lacked any file grant, so the addition
is required rather than optional.

## 4. New spec paragraph

`document-bridge.md` gains one paragraph after the OHOS refusal text stating that
DebugProfile and Release grant `files.user-selected.read-write` without adding
`network.client`, that the DebugProfile incoming-connection and JIT exceptions are
preserved, and that property-list validation does not establish a macOS build or
document-provider acceptance. All three claims match the diffs and the HEAD baselines
above. The paragraph is consistent with section 3's "Remove OHOS INTERNET; retain
FILE_ACCESS_PERSIST" posture.

## 5. Blockers

None at source scope.

## 6. Limits

- No macOS compile or run. Entitlement embedding at code-sign time is unverified; only a
  macOS host with `codesign`/Xcode can show the signed app carries the grant.
- `plistlib` acceptance is a format check owned by root, not build or runtime proof.
- Absence of `network.client` shows the capability was not requested; it does not by
  itself prove the app performs no network IO at runtime. Enforcement is the sandbox's.
- DebugProfile `allow-jit` and `network.server` exist for Flutter tooling and say nothing
  about Release behavior.
- Real Finder/Open-With dispatch, Save As, and in-place write behavior against a live
  document provider remain unverified here. Source leads are not runtime proof.
- Out of scope, still dirty and separately audited: `macos/Runner/AppDelegate.swift`,
  `macos/Runner/Info.plist`, and the untracked
  `macos/Flutter/GeneratedPluginRegistrant.swift`.
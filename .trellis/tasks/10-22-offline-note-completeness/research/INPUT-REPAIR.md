# INPUT-REPAIR — note host input binding

Task: `.trellis/tasks/10-22-offline-note-completeness`
Date: 2026-10-26

## Freeze record

Independent payload reviewer **SOURCE ACCEPTED** these exact bytes:

| file | bytes | sha256 |
|---|---|---|
| `note_host_inputs.ps1` | 60042 | `10a3455c0cc0b989d2da7468311f22197570cd05243d59fe370923b5b7aeb566` |
| `prepare_note_host_source.ps1` | 13934 | `6bd93455ee730a9b24f2dc83782d255d9b4e768a11568063833bf30484242add` |

Both files were re-hashed after acceptance and still match byte-for-byte. Last
source writes: `note_host_inputs.ps1` 2026-10-26T06:07:20Z,
`prepare_note_host_source.ps1` 2026-10-26T06:07:41Z. These two files are frozen;
no further edits to them are authorized on this lane without a concrete new
finding.

State of the gate:

- Actual `prepare` execution, SDK runs and controls remain **UNRUN**. Everything
  in this report is static analysis plus read-only library validation.
- Pi4 is still repairing runner wiring, so **no READY** is asserted for the host
  gate. No preparation was run.
- Root integrates this report, and eventual readiness follows a separate C
  protocol approval.

Status of the source review: **SOURCE ACCEPTED by the payload reviewer.** This is
not a readiness, freeze-of-product or approval claim for any other lane.

## Owned scope

Only these two files were edited:

- `build/note-audit/current-host-20261026/note_host_inputs.ps1`
  - bytes 60042, sha256 `10a3455c0cc0b989d2da7468311f22197570cd05243d59fe370923b5b7aeb566`
- `build/note-audit/current-host-20261026/prepare_note_host_source.ps1`
  - bytes 13934, sha256 `6bd93455ee730a9b24f2dc83782d255d9b4e768a11568063833bf30484242add`

Both files are gitignored by `.gitignore:36 **/build/`. No commit was made. No
source outside these two files was edited. Other agents' changes were left
untouched. Pi4's runner is unaffected: `schemaVersion` stays 2 and every addition
is a new key.

REPORT belongs to Pi3. This file is the input-repair report only.

## Method and limits

Static parse of both files passes with zero errors. `prepare_note_host_source.ps1`
was **not executed**. No SDK, Dart, Flutter, native, build, device or acceptance
command ran. The library `note_host_inputs.ps1` was dot-sourced under
`Set-StrictMode -Version Latest` and its functions were exercised read-only. That
dot-source is not a prepare run and writes no manifest. Files were only read;
hashing is read-only.

Evidence log (read-only, gitignored):
`build/reports/input_repair_direct_policy_20261026.log`
bytes 2047, sha256 `8585eac632147b57512df51cc6d3a06908340837439906943e3abc9b9f893555`

Earlier log: `build/reports/input_repair_final_20261026.log`, sha256
`9dc34c23e059f7fe9a72587a7b8b4833ae5089e61a183ca68d4152e2cee823b1`.

## Blocker 1 — required keys used short SDK paths

Before: preparation required `toolchain/dart.exe` and similar short keys, while
the inventory emitted `toolchain/bin/cache/dart-sdk/bin/dart.exe`. Preparation
always threw `Required input is absent or excluded`.

Fix: one derivation, `Get-NoteHostInventoryKey`, shared by `New-NoteHostInventory`,
`Get-NoteHostSpecKeys` and the prepare required-key check. Required keys are
derived from the spec, never hardcoded. Verified: `missing derived required
keys = 0`.

## Blocker 2 — only 4 packages were bound

Before: `Get-NoteHostCanonicalRoots` checked 4 packages.

Fix: `Get-NoteHostPackageGraphSet` parses both configs and freezes one union.

- product `.dart_tool/package_config.json`: configVersion 2, 65 packages
- sdk `packages/flutter_tools/.dart_tool/package_config.json`: configVersion 2,
  103 packages
- union keyed by canonical root: **148** roots, **20** shared, **299** bound scopes
- `ok=True`, `issues=0`; all packageUri values are `lib/`; roots classify to
  product 1, core 2, sdk 6, hosted 139; zero unexpected roots

Each package binds its `packageUri` tree, `pubspec.yaml`, and when present its
payload directories `assets`, `fonts`, `templates`. Two packages ship no `lib/`:
`cupertino_icons` binds `assets/`, `flutter_template_images` binds `templates/`.
Both are bound, not reported missing.

### Dedup keys on canonical root, not name

Six names resolve to two roots each: `archive` (4.3.0 / 3.6.1), `async`
(2.13.1 / 2.13.0), `ffi` (2.2.0 / 2.1.4), `petitparser` (7.0.2 / 7.0.1),
`source_span` (1.10.2 / 1.10.1), `vm_service` (15.3.0 / 15.0.2). A name-keyed
union would drop one root of each pair. `multiRootNames` records all six for
disclosure; a duplicate canonical root within one config is rejected.

### Point-in-time digest

Union aggregate digest at this snapshot:
`77a266b9227c52bc957d0092c6ef857e1ef989f157ff5087cd88a4424b99f8df`

This is **not stable while owners edit**, by design: the union binds the
`qfli_note` and `qfli_studio_core` trees, so any `lib/` edit moves it. It has
been observed at `20ae439c…`, `4201b99e…` and now `77a266b9…` across runs, while
package configs stayed old (product 2026-09-30, flutter_tools 2026-09-01) and no
pub-cache directory changed. Cause was measured: concurrent edits to
`lib/markdown/md_highlight_controller.dart`, `lib/markdown/md_diagnostics.dart`
and `qfli_studio_core/lib/services/process_supervisor.dart`. The repin baseline
must be recomputed at freeze time, after owners stop editing.

## Blocker 3 — whole-graph recheck after offline resolve

`Compare-NoteHostPackageGraphSet -Before -After` compares union size,
`productCount`, `toolsCount`, `sharedRootCount`, the union aggregate digest, then
**each config graph separately**, then the union per root.

The per-graph stage closes a real hole in a union-only comparison:

- A name swapped between two already-bound roots keeps the union root set
  identical, so a union-only check passes it.
- A shared root records the **product** config's `languageVersion` first, so a
  later flutter_tools change disappears behind it.

Per-graph comparison covers `configPath`, the graph's own digest, membership (the
exact name set), and for every name `root`, `rootUri`, `packageUri`,
`languageVersion`, `scope`, `sourceDigest`. Union comparison covers `root`,
`packageUri`, `scope`, `sourceDigest`, `languageVersion`, `names` and `configs`.

Negative controls:

| control | result |
|---|---|
| identical snapshots | 0 |
| two-way name swap in product config, union key set provably unchanged | 2, exact before→after for both names |
| tools `languageVersion` 3.3→9.99 on shared root `args`, union value unchanged | 1, `tools: package 'args' languageVersion changed` |
| name removed from product config | 2, membership + removed |
| tools `packageUri` `lib/`→`other/` | 1 |
| JSON round-trip baseline | 0 |

The JSON case matters because a runner reloads the manifest. Such objects are
`PSCustomObject` with no `.Keys` or indexer, so `Get-NoteHostField`,
`Get-NoteHostMapKeys` and `Get-NoteHostSortedKey` are used and work both ways.

Pi4 passes `$manifest.packageGraph` as `-Before`.

## Blocker 4 — bootstrap chain bound, direct commands

`bin/flutter.bat` and `bin/dart.bat` both `CALL` `bin/internal/shared.bat`, which
runs `update_engine_version.ps1` and can run `dart pub upgrade` and download a
Dart SDK. Even `bin/dart.bat` can bootstrap.

Fix, two parts.

1. A `bootstrap` spec group binds 14 inputs: `shared.bat`,
   `update_engine_version.ps1`, `update_dart_sdk.ps1`, `content_aware_hash.ps1`,
   `exit_with_errorlevel.bat`, `engine.version`, `engine.ohos.version`,
   `engine.stamp`, `engine.ohos.stamp`, `engine-dart-sdk.stamp`,
   `flutter_tools.stamp`, `packages/flutter_tools/.dart_tool/package_config.json`,
   `packages/flutter_tools/pubspec.yaml`, `packages/flutter_tools/pubspec.lock`.
   All were present and are pinned. `bin/internal/bootstrap.bat` is absent; if it
   appears, preparation hard-fails.
2. `Get-NoteHostDirectCommands` returns vectors that invoke the pinned
   executables directly.

### Flags

`--suppress-analytics` and `--no-version-check` are accepted and present on both
snapshot vectors. They are real global flags: `flutter_command_runner.dart:44`
`kSuppressAnalyticsFlag = 'suppress-analytics'`, `:46`
`kVersionCheckFlag = 'version-check'`.

```
resolve:
dart.exe --packages=<toolsConfig> <flutter_tools.snapshot>
    --suppress-analytics --no-version-check pub get --offline --no-precompile

test:
dart.exe --packages=<toolsConfig> <flutter_tools.snapshot>
    --suppress-analytics --no-version-check test --no-pub --concurrency 1
```

Measured resolve argument vector:

```
--packages=<flutter-ohos-sdk>\packages\flutter_tools\.dart_tool\package_config.json
<flutter-ohos-sdk>\bin\cache\flutter_tools.snapshot
--suppress-analytics --no-version-check pub get --offline --no-precompile
```

### Child-only environment

The environment applies to the child process only (`environmentScope =
'child-only'`). It is not a whole-process setting.

| variable | value |
|---|---|
| `FLUTTER_ROOT` | frozen SDK root |
| `PUB_CACHE` | frozen cache root |
| `FLUTTER_SUPPRESS_ANALYTICS` | `true` |
| `FLUTTER_STORAGE_BASE_URL` | `http://127.0.0.1:9` |
| `FLUTTER_OHOS_STORAGE_BASE_URL` | `http://127.0.0.1:9` |

`PUB_HOSTED_URL` is **not set** and is never overridden. It stays unchanged and
frozen so the offline pub cache identity is not rewritten. Its observed value is
recorded instead: `pubHostedUrlFrozen`, currently `(unset)` on this host, with
`pubHostedUrlOverridden = $false`.

Scope of the storage base URLs, stated precisely: port 9 is the discard port, so
the **known cache routes** are refused. This is not a whole-process no-network
claim. The file contains no "no network download" assertion; a scan for the
absolute phrases returns only the explicit negation, line 1004, "Do not treat this
vector as proof that the network is unreachable."

### Wrapper parity, from the installed SDK

- `pub.dart:572-591` `_computePubCommand` builds
  `<FLUTTER_ROOT>/bin/cache/dart-sdk/bin/dart pub --suppress-analytics`.
- `pub.dart:654-668` `_createPubEnvironment` supplies `FLUTTER_ROOT`, the
  `PUB_ENVIRONMENT` value and `PUB_CACHE` when available.
- `pub.dart:669-698` `_updateVersionAndPackageConfig` writes `.dart_tool/version`
  and requires `package_config.json` to exist.
- `cache.dart:285` `defaultFlutterRoot` reads `FLUTTER_ROOT` first, then
  self-derives from the snapshot path.

So the snapshot reproduces the wrapper: environment, platform record generation,
version file. A bare `dart pub get` is **not equivalent** — a statement about
missing semantics, not a claim that it would necessarily fail.

### Residual risk

The vector avoids the BAT bootstrap. It does not prove that no artifact request
can occur: `flutter_tools` `Cache.updateAll` may still request artifacts. The
exact process-local refusal endpoints and the no-version-check policy come from
the native reviewer. This binding does not invent them and does not modify the
SDK. Exact source references can come from the reviewer.

### Policy fields

`bootstrapFree = $true`, `cacheRefreshAllowed = $false`,
`requiresOwnPolicy = $true`, `environmentScope = 'child-only'`,
`pubHostedUrlFrozen`, `pubHostedUrlOverridden = $false`,
`cacheStampEqualityRequired = $true`, plus `launchersNeverUsed`
(`bin/flutter.bat`, `bin/dart.bat`, `bin/internal/shared.bat`) and a `policy`
string. Preparation asserts all of these, so a caller cannot silently drop them.

## Bounded cache stamps and presence

### Stamps bound as hash inputs

New `cacheStamps` group, 16 explicit small text files under the SDK root:

`bin/cache/engine.stamp`, `engine_stamp.stamp`, `engine_stamp.json`,
`engine.realm`, `engine.ohos.stamp`, `engine.ohos.realm`, `flutter_sdk.stamp`,
`flutter_sdk_ohos.stamp`, `material_fonts.stamp`, `gradle_wrapper.stamp`,
`font-subset.stamp`; `bin/internal/engine.version`, `engine.realm`,
`engine.ohos.version`, `material_fonts.version`, `gradle_wrapper.version`.

Measured: `cacheStamps = 16` entries, all present.

### Cached-version equality, required before launch

`Get-NoteHostCachedVersionPairs` defines 9 pairs; `Test-NoteHostCachedVersionEquality`
compares the pinned version file against the stamp cache resolution would use.
Trailing whitespace is ignored, because version files end with LF and stamps with
CRLF. A missing file is a mismatch.

| pair | version | stamp | mode |
|---|---|---|---|
| engine | `bin/internal/engine.version` | `bin/cache/engine.stamp` | trim |
| engineStamp | `bin/internal/engine.version` | `bin/cache/engine_stamp.stamp` | trim |
| engineStampJson | `bin/internal/engine.version` | `bin/cache/engine_stamp.json` | json `git_revision` |
| flutterSdk | `bin/internal/engine.version` | `bin/cache/flutter_sdk.stamp` | trim |
| fontSubset | `bin/internal/engine.version` | `bin/cache/font-subset.stamp` | trim |
| engineOhos | `bin/internal/engine.ohos.version` | `bin/cache/engine.ohos.stamp` | trim |
| flutterSdkOhos | `bin/internal/engine.ohos.version` | `bin/cache/flutter_sdk_ohos.stamp` | trim |
| materialFonts | `bin/internal/material_fonts.version` | `bin/cache/material_fonts.stamp` | trim |
| gradleWrapper | `bin/internal/gradle_wrapper.version` | `bin/cache/gradle_wrapper.stamp` | trim |

Measured on this host: `ok=True`, 9 pairs, 0 mismatches. Observed values, for
reference: `engine.version` = `42d3d75a56efe1a2e9902f52dc8006099c45d937` and
`engine.ohos.version` = `ab1841593ed352873a3d26cb41e942e90b813be0`; the two
`material_fonts`/`gradle_wrapper` pairs hold
`flutter_infra_release/flutter/fonts/3012db47f3130e62f7cc0beabff968a33cbec8d8/fonts.zip`
and `flutter_infra_release/gradle-wrapper/fd5c1f2c013565a3bea56ada6df9d2b8e96d56aa/gradle-wrapper.tgz`.

Negative control: a probe cache with `engine.version='aaaa'` and
`engine.stamp='bbbb'`, a matching ohos pair, and the rest absent returned
`ok=False` with 8 mismatches, `engine equal=False`, `engineOhos equal=True`. The
probe was created under gitignored `build/` and removed.

Preparation throws if equality fails, and `cacheStampEqualityRequired = $true`
tells the runner to re-assert before launch.

### Presence recorded, not recursed

`Get-NoteHostCachePresence -SdkRoot` tests `Test-Path -PathType Container` only —
no recursion, no binary walk — and records a `present|absent` sentinel for:

| directory | this host |
|---|---|
| `bin/cache/pkg/sky_engine` | present |
| `bin/cache/pkg/flutter_gpu` | present |
| `bin/cache/artifacts/engine/common/flutter_patched_sdk` | present |
| `bin/cache/artifacts/engine/common/flutter_patched_sdk_product` | present |
| `bin/cache/artifacts/engine/windows-x64` | present |
| `bin/cache/artifacts/material_fonts` | present |
| `bin/cache/artifacts/gradle_wrapper` | present |

## Bounded SDK scopes

Explicit spec groups only. No whole-SDK and no whole-pub-cache recursion.
Measured inventory contribution:

| group | bound | entries |
|---|---|---|
| sdkDartBin | `bin/cache/dart-sdk/bin/snapshots` + dart.exe, dartaotruntime.exe, dartvm.exe | 17 |
| sdkDartLib | `bin/cache/dart-sdk/lib` | 463 |
| sdkPatchedSdk | `common/flutter_patched_sdk` | 2 |
| sdkEngineWindows | `windows-x64/shader_lib`, `cpp_client_wrapper` + 19 explicit runtime files | 75 |
| sdkMaterialFonts | `bin/cache/artifacts/material_fonts` | 23 |
| flutterTools | `packages/flutter_tools/lib`, `bin`, pubspec.yaml, pubspec.lock, `.dart_tool/package_config.json` | 416 |
| cacheStamps | 16 explicit stamp/marker files | 16 |

`flutter_windows.dll.pdb` is 271 MB and is not bound (`.pdb` is in
`nativeBinaryGlobs`; `windows-x64` itself is not walked). Verified
`pdb-forbidden-keys = 0`. `packages/flutter_tools/templates` (638 files) is
deliberately not bound because `flutter test` and `dart analyze` do not read it.
Both are disclosed, not hidden. The new cache directories are presence-only, so no
unused binary set is recursed.

Total inventory: **1501** entries across 13 groups, all contributing — product 87,
core 363, config 1, generated 15, toolchain 9, bootstrap 14, sdkDartBin 17,
sdkDartLib 463, sdkPatchedSdk 2, sdkEngineWindows 75, sdkMaterialFonts 23,
flutterTools 416, cacheStamps 16.

The toolchain group and the bounded SDK scopes both bind `dart.exe`,
`flutter_tester.exe` and `flutter_windows.dll` under different keys. The overlap
is intentional and produces no duplicate key.

## Allowance model

### Mandatory keys

`resolutionWritableKeys` — 15 generated files plus `product/pubspec.lock`. All
must be pinned. Presence is reasserted by
`Test-NoteHostRequiredGeneratedPresence`.

### Optional keys and the predicate

`generated/macos/Flutter/ephemeral/flutter_export_environment.sh` moved out of the
mandatory list into `resolutionOptionalWritableKeys`, bound with an explicit
`present|absent` + sha256 sentinel from `Get-NoteHostOptionalPresence`. Before the
fix it was secretly mandatory; that is resolved.

`Test-NoteHostResolutionAllowance` previously consulted only the mandatory list, so
any creation, rewrite or deletion of the optional record was always rejected
despite the sentinel. It now tests the union of mandatory and optional keys.
Mandatory presence is a separate contract and was not weakened.

Measured: mandatory 15/15 admitted, optional 1/1 admitted; six non-allowance keys
still rejected (`sdkDartLib/…crypto.dart`, `core/lib/editor/editor_page.dart`,
`product/lib/document/note_document.dart`, `toolchain/bin/flutter.bat`,
`generated/ohos/…EntryAbility.ets`, `generated/macos/…/other.sh`).

### Whole graph, SDK and libs cannot be writable

`Test-NoteHostAllowanceBounded -ProjectRoot -Policy` rejects any allowance key
that has no `/`, ends with `/`, contains `*`, has fewer than two segments, sits in
`toolchain`, `bootstrap`, `sdkDartBin`, `sdkDartLib`, `sdkPatchedSdk`,
`sdkEngineWindows`, `sdkMaterialFonts`, `flutterTools`, `cacheStamps`, `core` or
`config`, is outside `generated/*` except `product/pubspec.lock`, resolves to a
directory, or reaches a `lib` tree.

Negative control: a policy carrying `sdkDartLib`, `generated`,
`product/lib/document/note_document.dart` and `generated/**` produced 4
violations. Real policy: 0.

A rewrite of `generated/.dart_tool/package_config.json` is permitted, but the
semantic graph comparison catches any change to a root, packageUri, scope,
language version or source digest.

## Presence reasserted after resolve, before repin

`Test-NoteHostRequiredGeneratedPresence -Stage` reasserts every
`requiredGeneratedKeys` entry and every mandatory writable key. Preparation runs
it with `-Stage 'pre-resolve'`; Pi4 must run it with `-Stage 'post-resolve'`
**before repinning**. Negative control: deleting
`generated/ios/Runner/GeneratedPluginRegistrant.h` yields 2 issues, one per rule.

## Focused tests: 7 test paths, not 13 owned paths

Before: preparation passed `-FocusedTests $owned`. `$owned` is 13 paths, of which
6 are `lib/` sources, so the focused-test list wrongly contained 6 library files.

Fix: `$ownedTests = @($owned | Where-Object { $_ -like 'test/*' })`, with two
guards — the count must be 7, and no entry may fall outside `test/`. Measured:
`owned total=13 lib=6 focusedTests=7`.

## Exact config key API for Pi4

Manifest `schemaVersion` stays **2**. Keys removed: `toolchain.flutter`,
`toolchain.dart`.

```
manifest
  inputs : { "<group>/<relative path>" : "<sha256>" }
      new groups: bootstrap/*, sdkDartBin/*, sdkDartLib/*, sdkPatchedSdk/*,
                  sdkEngineWindows/*, sdkMaterialFonts/*, flutterTools/*,
                  cacheStamps/*
      toolchain/* keys are full SDK-relative paths
  exclusions : policy object (now also carries resolutionOptionalWritableKeys[])
  canonicalRoots : { ok, issues[], roots{...} }       # unchanged, 4 packages
  packageGraph : {
      ok, issues[],
      product : { label, configPath, count, packages{name:record}, duplicateRoots[], aggregateDigest }
      tools   : { label, configPath, count, packages{name:record}, duplicateRoots[], aggregateDigest }
      productCount, toolsCount, unionCount, sharedRootCount,
      union : { "<lowercased canonical root>" : { root, names[], configs[], packageUri,
                scope, languageVersion, sourceFileCount, sourceBytes, sourceDigest, boundScopes[] } },
      multiRootNames, aggregateDigest
  }
  resolutionPolicy : {
      mode = 'offline-only',
      resolveCommand,
      bootstrapFree, cacheRefreshAllowed, networkPubUpgradeAllowed,
      mandatoryWritableKeys[], optionalWritableKeys[],
      optionalPresence : { "<key>" : { presence, sha256 } },
      allowanceBounded, recheck
  }
  directCommands : {
      execution, bootstrapFree, cacheRefreshAllowed, requiresOwnPolicy,
      environmentScope = 'child-only',
      pubHostedUrlFrozen, pubHostedUrlOverridden = $false,
      cacheStampEqualityRequired,
      cachePresence : { "<dir>" : { presence } },
      cachedVersionEquality : { ok, checks{name:{version,stamp,mode,versionPresent,stampPresent,equal}}, mismatches[] },
      policy, note, launchersNeverUsed[],
      resolve|format|analyze|test|content : { executable, arguments[], workingDirectory,
                                              [environment{}], [focused[]], [semantics] },
      projectPackageConfig, flutterToolsPackageConfig
  }
  toolchain : { sdkRoot, execution, dartExecutable, flutterToolsSnapshot,
                flutterToolsPackageConfig, bootstrapLaunchersPinnedOnly[], note }
```

Library API Pi4 must call:

| function | use |
|---|---|
| `Get-NoteHostPackageGraphSet` | freeze both graphs; `-ExpectedProductCount 65 -ExpectedToolsCount 103` |
| `Compare-NoteHostPackageGraphSet -Before $manifest.packageGraph -After $current` | drift must be empty |
| `Test-NoteHostRequiredGeneratedPresence -Stage 'post-resolve'` | reassert before repin |
| `Get-NoteHostOptionalPresence` | present/absent sentinels |
| `Test-NoteHostAllowanceBounded -ProjectRoot` | allowance stays bounded |
| `Test-NoteHostResolutionAllowance -Key` | admits mandatory + optional |
| `Test-NoteHostCachedVersionEquality -SdkRoot` | re-assert equality before launch |
| `Get-NoteHostCachePresence -SdkRoot` | presence only, no recursion |
| `Get-NoteHostDirectCommands -SdkRoot -ProjectRoot -PubCacheRoot -FocusedTests` | direct vectors + child env |
| `Get-NoteHostSpecKeys` / `Get-NoteHostInventoryKey` | derive keys, never hardcode |
| `Get-NoteHostField` / `Get-NoteHostMapKeys` / `Get-NoteHostSortedKey` | shape-tolerant access |

Pi4 must never execute `bin/flutter.bat`, `bin/dart.bat` or
`bin/internal/shared.bat`, must never run a plain or network `pub get`, must apply
the environment to the child only, must leave `PUB_HOSTED_URL` unchanged, and must
not launch unless cached-version equality holds.

## Defects found by this validation

1. **SDK scopes contributed zero entries.** Pruning used the group-root-relative
   path, so the literal `cache` in `bin/cache/...` pruned `sdkDartLib`,
   `sdkPatchedSdk` and `sdkMaterialFonts`. Inventory was 927. Fix: prune against
   the walked directory. Now 1501.
2. **Two data-only packages reported missing.** `flutter_template_images` ships
   `templates/`, no `lib/`; graph reported `ok=False`. Fix: bind `templates`.
3. **`product/pubspec.lock` rejected by the scope guard**; a key in both lists
   produced a duplicate presence issue.
4. **Allowance predicate ignored optional keys; vector wording implied a network
   guarantee.** Both fixed.
5. **`-FocusedTests $owned` included 6 `lib/` paths.** Fixed to the 7 test paths
   with count and prefix guards.

## Confidence and open items

- Key derivation, package graph, per-graph comparison, allowance boundedness,
  optional sentinels, presence reassertion, cached-version equality, cache
  presence and the direct vectors are validated read-only against the real host.
  Confidence: high for the logic.
- `prepare_note_host_source.ps1` end-to-end is **UNRUN**. Guard order was verified
  statically and by reproducing the same calls in order.
- The union digest is point-in-time and moves with `lib/` edits. Freeze and
  re-measure after owners stop editing.
- Cost: inventory binds about 500 MB of SDK inputs. Inventory hashing 2449 ms;
  graph hashing 3388 ms; cached-version equality is nine small file reads.
- Residual risk, restated: the vector avoids the BAT bootstrap, refuses known
  cache routes through the discard port, but does not prevent `Cache.updateAll`
  artifact requests. Exact refusal endpoints and the no-version-check policy come
  from review.
- The payload reviewer has independently accepted these exact bytes (see Freeze
  record). Preparation, SDK runs and controls remain UNRUN, and no READY is
  asserted for the host gate.
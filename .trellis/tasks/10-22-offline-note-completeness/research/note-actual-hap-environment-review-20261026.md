# Actual audit HAP: source-only environment readiness (2026-10-26)

Scope: `tool/ohos/build_note_audit.ps1`, `tool/ohos/collect_note_device_audit.py`, plus static reads of install paths, `release` files, `oh-uni-package.json` manifests, lock/manifest files, and SHA256 hashes. No `--version`, no SDK/compiler/device/build command ran. No signing field was read or printed. Reuses `note-build-environment-review-20261026.md`; that report's gap numbering is kept.

## Effective toolchain identity (static only)

| Role | Effective artifact | Static evidence |
| --- | --- | --- |
| Node (Hvigor) | `<local-machine-path>/nodejs\node.exe` | `hvigorw.bat` uses `NODE_HOME` if set, else PATH `node.exe`. `NODE_HOME` is empty, so PATH Node is used. SHA256 `3331e1ffe19874215472217c5e94f5a0c6d8e18c4ac7111d3937aa0ad5e9b4a5` |
| Node (bundled, unused) | `...\DevEco Studio\tools\node\node.exe` | Present, SHA256 `58e74bf02fc5bbacc41dcb8bef089961cd5bddd37830b87784e4fc624d145d1f`. Not selected |
| JDK (ambient) | `JAVA_HOME=<local-machine-path>/Java\jdk-25` | `release`: `JAVA_VERSION="25"`, `IMPLEMENTOR="Oracle Corporation"`. `hvigorw.bat` and `hvigorw.js` contain no Java logic |
| JDK (bundled, unused) | `...\DevEco Studio\jbr` | `release`: `JAVA_VERSION="25.0.2"`, `IMPLEMENTOR="JetBrains s.r.o."` |
| DevEco SDK | `hwsdk.dir=<local-machine-path>/Huawei\DevEco Studio\sdk` | Equals `DEVECO_SDK_HOME` and `HOS_SDK_HOME`. `ets/oh-uni-package.json` and `toolchains/oh-uni-package.json`: apiVersion 26, version 26.0.0.105, Release |
| Hvigor entry | `...\tools\hvigor\bin\hvigorw.bat` | SHA256 `74e3c1aaa9b91fa11f8a9c6eea52c5eb1de53783991055e05e507ff15fd6731e`; `hvigorw.js` `d58e18ba213b9c4b4adcf9d4d8ff6d479b77e266008a45c5146af631f136ef70` |
| Hvigor plugin | `...\hvigor-ohos-plugin\package.json` | version 6.26.4, SHA256 `175ad21e3710fc614ff95c7e71c0904c9938da5b41c7f18d18aeba5d4618adad` |
| Flutter hvigor plugin (installed) | `ohos\node_modules\flutter-hvigor-plugin\package.json` | version 1.0.0, SHA256 `f6b0a4f493b0146fe28163fedd0a527bea69c2ea08be54e52c2571d189615262`; manifest content identical to SDK source |
| Plugin pin (untracked) | `ohos\package.json` | `file:<flutter-ohos-sdk>\packages\flutter_tools\hvigor`, SHA256 `c9bdf412797392aa854d3946d3aa4c6694ac48b1fafe60ed0f0249a222937223` |
| OHPM | `...\tools\ohpm\bin\ohpm.bat` | SHA256 `07c834fc20406e85757142118b87aaff8dfa59eb52d103e6cab69c71baf285f1` |
| Lock files | `ohos\package-lock.json`, `ohos\oh-package-lock.json5` | `1a9741930aa76667bd4fe3e7df06d96432fa7ec56ee0cfb1ff33237bace2dc5a`, `afefb3b851a63111b64ca0348f1b95088128524c565bbb0d4c2daefd4771af51` |
| Python (env collector) | `<python-home>\Python313\python.exe` | SHA256 `d87063e5597f257004c731b66c59c56c91038861c6877b1a3dca6b8c4e919125` |

Gate coverage of the current script: `buildEnvironment` holds only two input hashes (`.dart_tool/package_config.json`, `ohos/local.properties`), four package roots, and `flutterSdk`. None of the rows above are asserted by that gate.

## Decision: attempt may proceed; six gaps are recordable limits

No confirmed gap mechanically prevents a bounded attempt from running. The gaps limit what the resulting record may truthfully claim, not whether the build can start. Only a claim of full toolchain binding would be blocked.

Limits to record verbatim in the attempt record:
- L1 Node unbound (gap 1): effective Node is ambient system Node, not the DevEco bundled copy. A later verifier cannot reproduce from `build.json` alone.
- L2 JDK unbound (gap 2): `JAVA_HOME` drives the JDK; the bundled `jbr` 25.0.2 is unused. Both are 25.x, so a major-version conflict is unlikely, yet the implementor differs and neither is asserted.
- L3 Dependency graph unbound (gap 3): `ohos/package.json`, both lock files, `hvigor-config.json5`, `node_modules`, and `oh_modules` sit outside `source_snapshot`. All are gitignored, so the plugin graph is a local, untracked input. The installed plugin manifest currently matches the SDK source, but the installed bytes are not hashed.
- L4 SDK path unvalidated (gap 4): `hwsdk.dir` is only covered by the `local.properties` byte hash. It exists and matches `DEVECO_SDK_HOME` today, verified statically, but the script never resolves it.
- L5 Plugin pin ties only to the default SDK (gap 5): the `file:` pin matches only while `-FlutterSdk` stays `<flutter-ohos-sdk>`. Overriding `-FlutterSdk` would leave the pin pointing elsewhere.
- L6 Collector runtime unbound (gap 6): `python` and the `json5` module path come from the environment; the json5 path has no existence check.

## Risk to interpret, not to harden yet

- R1 Version skew signal: `flutter-hvigor-plugin` declares `devDependencies.@ohos/hvigor` 5.2.2, while the installed `hvigor-ohos-plugin` is 6.26.4. Whether this skew breaks the build is unknown. Per the observation-first rule, do not harden before a build failure shows it; if it does fail, attribute the failure to environment skew rather than to Note source.
- R2 Freeze includes build output: `source_snapshot` globs `ohos/entry/src/main/**/*.json*`, which includes `rawfile/flutter_assets/**`. That directory is gitignored as build output. `Assert-SourceInputs` after the build skips only `app.json5` and `module.json5`. If the plugin regenerates those assets with different content, the post-build assertion may fail even though the compile succeeded. Byte-identical regeneration would pass, so this may not trigger.

## Minimal pre-attempt condition

Record L1-L6 and the table above as an out-of-band environment note next to the attempt output. Do not present `build.json` as binding Node, JDK, OHPM, SDK, or plugin identity. No source change is required first.

## Not covered

Signing and device execution remain separate gates (`signed` and `deviceExecuted` are false). This review does not predict build success.

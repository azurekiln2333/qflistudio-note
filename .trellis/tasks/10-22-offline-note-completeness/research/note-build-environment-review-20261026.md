# Note OHOS 审计构建环境绑定审查

日期：2026-10-26｜只读源码审查｜未运行 Node/Java/SDK/Flutter/Hvigor/构建/设备命令
范围：`tool/ohos/build_note_audit.ps1`、`tool/ohos/collect_note_device_audit.py`（另读 `ohos/local.properties`、`ohos/package.json`、`ohos/hvigor/hvigor-config.json5`、DevEco `hvigorw.bat`、JDK/Node 安装元数据）。未读出任何签名字段。

## 已证实：绑定到位（PASS）
- Hvigor 入口为绝对路径且存在性已校验：ps1:11 默认 `.../tools/hvigor/bin/hvigorw.bat`，ps1:94 `Test-Path`。
- 环境门禁在构建前后各一次：ps1:122 `'before'`、ps1:204 `'after'`，实际值与冻结清单逐字段比对（ps1:66-77）。
- `JAVA_TOOL_OPTIONS` 保存/设置/还原：ps1:34、197、283。
- Flutter SDK 与 Dart 包根已真正解析并比对：collect:138-143（`flutter.sdk` 解析 + 与 `--flutter-sdk` 相等）、collect:145-161（四个包根）。
- `local.properties`、`package_config.json` 以字节哈希进清单：collect:31、136。

## 已证实：未绑定（问题）
1. **Node 运行时未绑定，且实际用的是系统 Node 而非 DevEco 自带 Node。**
   ps1:158 `& node -e` 与 ps1:200 `& $Hvigor` 都继承环境 PATH。`hvigorw.bat` 逻辑为「NODE_HOME 已定义则用之，否则 PATH 中的 `node.exe`」；本机 `NODE_HOME` 为空，`Get-Command node` = `<local-machine-path>/nodejs\node.exe`（FileVersion 24.15.0），而 DevEco 自带 `tools/node/node.exe` 为 24.14.1，未被使用。
   `buildEnvironment` 不含 node 路径或版本，故换了 Node 也不触发门禁。
   修复：ps1 先 `$node = (Get-Command node).Source`，把 `$node` 的绝对路径 + SHA256 + `--version` 写入 `buildEnvironment`（collect:161 增加 `node` 字段）；构建时 `$env:NODE_HOME = Split-Path $node`，让 ps1:158 与 ps1:200 用同一二进制。

2. **JDK 身份未绑定。**
   ps1 只设 `JAVA_TOOL_OPTIONS`（ps1:197），从不设置或记录 `JAVA_HOME`。`hvigorw.bat` 与 `hvigorw.js` 均不处理 Java（已读，无 `JAVA_HOME` 逻辑），故 JDK 由环境决定。本机 `JAVA_HOME=<local-machine-path>/Java\jdk-25`（Oracle，`JAVA_VERSION=25`），DevEco 自带 `jbr` 为 25.0.2（JetBrains），PATH 上 `java` 指向 Oracle javapath。三者不同源，未记录也未断言。
   修复：在 `buildEnvironment` 增加 `javaHome` 与所解析 `release` 的 `JAVA_VERSION`/`IMPLEMENTOR`；或显式 `$env:JAVA_HOME = <DevEco jbr>` 并在 finally 还原，与 ps1:34/283 同一模式。

3. **OHPM 与 npm/ohpm 依赖图未绑定。**
   ps1 从不调用或记录 `ohpm`（PATH 上为 DevEco `tools/ohpm/bin/ohpm.bat`）。`source_snapshot`（collect:206-210）只收 `lib/**`、`assets/content/*.json`、`ohos/entry/src/main/**`、`pubspec.*`、`app.json5`、`BUILD_CONFIG_INPUTS`，**不含** `ohos/package.json`、`package-lock.json`、`ohos/oh-package.json5`、`oh-package-lock.json5`、`ohos/hvigor/hvigor-config.json5`、`node_modules`、`oh_modules`。因此 `flutter-hvigor-plugin` 与 `@ohos/hypium` 的实际来源不在冻结快照内。
   修复：把上述锁文件与清单加入 `source_snapshot`；`buildEnvironment` 增加 `ohpm` 可执行路径与版本。

4. **DevEco SDK 只被间接哈希，未被解析或校验。**
   `hwsdk.dir` 存在于 `local.properties`，但 `build_environment` 只哈希整文件（collect:136）并解析 `flutter.sdk`（collect:138-143），从不读取、`resolve(strict=True)` 或与 `DEVECO_SDK_HOME` 比对 `hwsdk.dir`。本机 `hwsdk.dir` 与 `DEVECO_SDK_HOME` 同为 `<local-machine-path>/Huawei\DevEco Studio\sdk`，但无断言保护。
   修复：解析 `hwsdk.dir`，要求 `Path(...).resolve(strict=True) == Path(os.environ['DEVECO_SDK_HOME']).resolve()`（或新增 `--sdk` 参数），并把结果写入 `buildEnvironment`。

5. **`ohos/package.json` 的插件路径与 `--FlutterSdk` 无关联。**
   `ohos/package.json` 把 `flutter-hvigor-plugin` 钉在绝对路径 `file:<flutter-ohos-sdk>\packages\flutter_tools\hvigor`。ps1 只校验 `local.properties` 的 `flutter.sdk` 等于 `--FlutterSdk`（collect:142），不校验该 `file:` 路径落在同一 SDK 下。改 `-FlutterSdk` 时插件仍指旧路径。
   修复：在 `build_environment` 断言该 `file:` 路径位于 `sdk` 之下。

6. **次要**：`$Json5Module` 绝对路径（ps1:12）无存在性检查，缺失只在 ps1:158 的 `node -e` 退出码暴露；ps1:68 的 `python` 亦为环境解析（本机 `<python-home>\Python313`），未记录。

## 推测（无证据）
- SQL575 的环境修复只是源码线索。此处第 1、2 项属同类机制（Hvigor 启动时的 Node/JDK 取环境默认值），可解释同类构建漂移；但本仓库没有出现 SQL575 那类失败的证据，故不判定 Note 存在同一缺陷。需以一次可复现构建日志（`build/note-audit/*/build.log` 中的 node/java 来源）确认后再定性。

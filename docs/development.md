# QFLINote development

All builds, tests, analysis, lint, dependency installation and packaging run on
GitHub-hosted runners. Read [the repository policy](../AGENTS.md) before using the
command reference below. Historical commands do not authorize local validation.
Keep installers, SDKs, caches and signing material off this workspace.

## Current delivery and implementation contracts

- [Cloud delivery](../.trellis/spec/backend/cloud-delivery.md): immutable toolchain
  pins, dependency preparation, validation, six-platform candidates and signing limits.
- [Offline editor](../.trellis/spec/frontend/offline-note-contract.md): source fidelity,
  diagnostics, preview/export, local-resource rules and output retention limits.
- [Native document bridge](../.trellis/spec/backend/document-bridge.md): file delivery,
  content URI grants, readiness and platform lifecycle.
- [Device audit](../.trellis/spec/backend/note-device-audit.md): separate audit entry
  point, source inventory, package checks and device acceptance.
- [Cloud migration record](../.trellis/tasks/11-26-github-cloud-migration/): dated
  verification and migration records.

Flutter provides the interface. A pure Dart parser processes Markdown. The shared
`qfli_studio_core` package supplies the project explorer and named workspaces.
On OHOS, a native progress bar follows local data loading before the ready page.
Windows and Linux register the app in system Open with options. iOS and macOS
provide Markdown file-type declarations. Device Open with acceptance requires
separate platform evidence.

The repository also contains a Web platform scaffold. The six-platform candidate
workflow covers Android, OHOS, Windows, macOS, Linux and iOS.
A source directory or a successful host check does not establish device acceptance.
Unsigned candidates do not establish production signing or installability.

The original READMEs described local images, local Markdown links and relative
resources. Their exact behavior, including URI grants that do not include sibling
directories, is maintained in the offline and native bridge contracts linked above.
Those contracts also retain preview/output limits, unsaved-buffer diagnostics and
unsupported code, math and Mermaid behavior.

开发规则：构建、测试、分析、依赖安装和打包都在 GitHub 托管环境执行。
旧 README 的平台验收、URI 权限和编辑器行为说明保存在上面的规范链接中。
Flutter 提供界面，纯 Dart 解析器处理 Markdown。
共享核心提供项目文件树和命名工作区。
鸿蒙原生进度条显示本地数据加载进度。

開發規則：建置、測試、分析、依賴安裝和封裝都在 GitHub 託管環境執行。
舊 README 的平台驗收、URI 權限和編輯器行為說明保存在上面的規範連結中。
Flutter 提供介面，純 Dart 解析器處理 Markdown。
共用核心提供專案檔案樹和具名工作區。
鴻蒙原生進度列顯示本機資料載入進度。

## Retained developer reference (English)

The following commands run from the checkout root in a hosted development or
validation job. The original sibling-folder spellings are updated to match the
current repository names. Device and signing examples describe separate acceptance
work and require its authorized environment.

## Getting started

Use a Flutter SDK that includes Dart `>=3.11.5 <4.0.0`. OHOS targets require a Flutter toolchain with OHOS support.

Check out both repositories side by side:

```text
checkout-parent/
  qflistudio-core/
    vendor/re_editor/
  qflistudio-note/
```

`pubspec.yaml` references `../qflistudio-core`. The `dependency_overrides` section references `../qflistudio-core/vendor/re_editor`.

Resolve dependencies from this repository's root:

```bash
flutter pub get
```

Run the app:

```bash
flutter run
```

Pass `-d <device-id>` to select a target.

## Checks

Run the host checks from this repository's root:

```bash
dart analyze lib test tool
flutter test --no-pub --concurrency 1
dart run tool/verify_note_content.dart
```

The content check covers every example and lesson. Missing, duplicate or mismatched items fail the check.

The native bridge check requires the DevEco SDK's `ets-loader` directory. Set `OHOS_ETS_LOADER` to that directory.

```bash
node tool/verify_native_document_bridges.cjs
```

The script loads the actual OHOS bridge source with mocked platform APIs. This check does not establish device behavior.

Check an ARM64 HAP with:

```bash
python tool/verify_note_package.py <hap> --abi arm64-v8a --report <report.json>
```

Use `--abi x86_64` for an x64 package. The package check proves resource contents and engine ABI only.

The [OHOS audit tools](../tool/ohos/) cover builds, signing and evidence collection.
The build script requires a source manifest.
It binds the Flutter SDK path, Flutter version and engine revision.
It does not fully bind Node, JDK or OHPM.
Signing requires valid signing material.
Device acceptance also requires a connected target.
The audit package does not replace verification of the normal app.

## Layout

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | Product entry point |
| `lib/document/` | Document IO and file-open requests |
| `lib/markdown/` | Parsing, preview, export, highlighting and resource policy |
| `lib/workspace/` | Workspace, tools and Problems panel |
| `lib/content/` | Content models, manifest and validator |
| `lib/analysis/` | Shared-editor diagnostic adapter |
| `lib/audit/` | Separate device audit entry point |
| `assets/content/` | Example and tutorial JSON |
| `tool/` | Content, native bridge and package checks |
| `tool/ohos/` | OHOS audit scripts |
| `test/` | Host tests |
| `scripts/` | Chinese document checks |

## Contributing and license

Use Conventional Commits for commit messages. Keep facts consistent across all three READMEs. Preserve other contributors' uncommitted changes.

After editing Chinese prose, run the mechanical check first:

```bash
python scripts/ste-lint-zh.py docs/README.zh-CN.md docs/README.zh-TW.md
```

Then review each sentence for a single action, active voice and consistent terms.
Chinese instruction sentences must stay within 25 characters.
Explanations must stay within 40 characters.
Preserve confidence expressed by modal terms such as “可能” and “也许”.
The checker has limited coverage of Traditional Chinese word forms.

The repository provides no project-level `LICENSE` file. Content JSON records declare `CC-BY-4.0`. The content license does not establish a project license.

## 保留的开发说明（简体中文）

以下命令在托管作业中运行。仓库路径采用现行名称。

## 开始使用

使用 Flutter SDK。
Dart 版本范围：`>=3.11.5 <4.0.0`。
OHOS 目标需要支持 OHOS 的 Flutter 工具链。

在同级目录检出两个仓库。

```text
checkout-parent/
  qflistudio-core/
    vendor/re_editor/
  qflistudio-note/
```

`pubspec.yaml` 引用 `../qflistudio-core`。
`dependency_overrides` 引用 `../qflistudio-core/vendor/re_editor`。

在本仓库根目录安装依赖。

```bash
flutter pub get
```

运行应用。

```bash
flutter run
```

用 `-d <device-id>` 指定目标。

## 检查

在本仓库根目录运行宿主检查。

```bash
dart analyze lib test tool
flutter test --no-pub --concurrency 1
dart run tool/verify_note_content.dart
```

内容检查覆盖全部示例与每节课。缺项、重复或预期不符会导致检查失败。

原生桥检查需要 DevEco SDK 的 `ets-loader`。
`OHOS_ETS_LOADER` 指向该目录。

```bash
node tool/verify_native_document_bridges.cjs
```

脚本加载真实 OHOS 桥接源码。脚本模拟平台接口。此检查不证明设备行为。

用以下命令检查 ARM64 HAP。

```bash
python tool/verify_note_package.py <hap> --abi arm64-v8a --report <report.json>
```

用 `--abi x86_64` 检查 x64 包。包检查只证明资源与引擎 ABI。

[OHOS 审计工具](../tool/ohos/)提供构建、签名与证据收集脚本。
构建脚本要求源码清单。脚本绑定 Flutter SDK 路径。
脚本还绑定 Flutter 版本和引擎修订号。
脚本尚未完整绑定 Node、JDK 和 OHPM。
签名脚本要求有效签名材料。
设备验收还要求已连接的目标设备。审计包不代替正式应用验收。

## 目录

| 路径 | 用途 |
| --- | --- |
| `lib/main.dart` | 产品入口 |
| `lib/document/` | 文档读写与外部打开 |
| `lib/markdown/` | 解析、预览、导出、高亮与资源策略 |
| `lib/workspace/` | 工作台、工具与 Problems 面板 |
| `lib/content/` | 内容模型、清单与检查器 |
| `lib/analysis/` | 共享编辑器诊断适配 |
| `lib/audit/` | 独立的设备审计入口 |
| `assets/content/` | 示例与教程 JSON |
| `tool/` | 内容、原生桥与包检查 |
| `tool/ohos/` | OHOS 审计脚本 |
| `test/` | 宿主测试 |
| `scripts/` | 中文文档检查 |

## 贡献与许可

采用 Conventional Commits。同步三份 README 的事实。保留他人的未提交修改。

修改中文后先运行机械检查。

```bash
python scripts/ste-lint-zh.py docs/README.zh-CN.md docs/README.zh-TW.md
```

随后人工检查单句动作。人工检查主动语态。人工检查术语与句长。
指令最多 25 字。说明最多 40 字。保留「可能」「也许」等情态。
检查工具对繁体词形的覆盖有限。

仓库未提供项目级 `LICENSE` 文件。内容 JSON 条目标注 `CC-BY-4.0`。
内容许可不等于项目许可。

## 保留的開發說明（繁體中文）

以下指令在託管作業中執行。儲存庫路徑採用現行名稱。

## 開始使用

使用 Flutter SDK。
Dart 版本範圍：`>=3.11.5 <4.0.0`。
OHOS 目標需要支援 OHOS 的 Flutter 工具鏈。

在同級目錄簽出兩個儲存庫。

```text
checkout-parent/
  qflistudio-core/
    vendor/re_editor/
  qflistudio-note/
```

`pubspec.yaml` 引用 `../qflistudio-core`。
`dependency_overrides` 引用 `../qflistudio-core/vendor/re_editor`。

在本儲存庫根目錄安裝依賴。

```bash
flutter pub get
```

執行應用程式。

```bash
flutter run
```

用 `-d <device-id>` 指定目標。

## 檢查

在本儲存庫根目錄執行主機檢查。

```bash
dart analyze lib test tool
flutter test --no-pub --concurrency 1
dart run tool/verify_note_content.dart
```

內容檢查涵蓋全部範例與每節課。缺項、重複或預期不符會導致檢查失敗。

原生橋接檢查需要 DevEco SDK 的 `ets-loader`。
`OHOS_ETS_LOADER` 指向該目錄。

```bash
node tool/verify_native_document_bridges.cjs
```

腳本載入真實 OHOS 橋接原始碼。腳本模擬平台介面。此檢查不證明裝置行為。

用以下指令檢查 ARM64 HAP。

```bash
python tool/verify_note_package.py <hap> --abi arm64-v8a --report <report.json>
```

用 `--abi x86_64` 檢查 x64 套件。套件檢查只證明資源與引擎 ABI。

[OHOS 稽核工具](../tool/ohos/)提供建置、簽章與證據收集腳本。
建置腳本要求原始碼清單。腳本綁定 Flutter SDK 路徑。
腳本還綁定 Flutter 版本和引擎修訂號。
腳本尚未完整綁定 Node、JDK 和 OHPM。
簽章腳本要求有效簽章材料。
裝置驗收還要求已連接的目標裝置。稽核套件不取代正式應用程式驗收。

## 目錄

| 路徑 | 用途 |
| --- | --- |
| `lib/main.dart` | 產品入口 |
| `lib/document/` | 文件讀寫與外部開啟 |
| `lib/markdown/` | 解析、預覽、匯出、語法著色與資源策略 |
| `lib/workspace/` | 工作台、工具與 Problems 面板 |
| `lib/content/` | 內容模型、清單與檢查器 |
| `lib/analysis/` | 共用編輯器診斷配接器 |
| `lib/audit/` | 獨立的裝置稽核入口 |
| `assets/content/` | 範例與教學 JSON |
| `tool/` | 內容、原生橋接與套件檢查 |
| `tool/ohos/` | OHOS 稽核腳本 |
| `test/` | 主機測試 |
| `scripts/` | 中文文件檢查 |

## 貢獻與授權

採用 Conventional Commits。同步三份 README 的事實。保留他人的未提交修改。

修改中文後先執行機械檢查。

```bash
python scripts/ste-lint-zh.py docs/README.zh-CN.md docs/README.zh-TW.md
```

隨後人工檢查單句動作。人工檢查主動語態。人工檢查術語與句長。
指令最多 25 字。說明最多 40 字。保留「可能」「也許」等情態。
檢查工具對繁體詞形的覆蓋有限。

儲存庫未提供專案層級的 `LICENSE` 檔案。內容 JSON 條目標註 `CC-BY-4.0`。
內容授權不等於專案授權。

## Third-party licenses

The project has no project-level LICENSE file. Example and tutorial records in
[assets/content](../assets/content/) declare CC-BY-4.0. That content license does
not license the application source as a whole.

The About page lists component licenses under **开源许可** (Open-source licenses). The [dependency manifest](../pubspec.yaml) identifies direct packages.
The shared core also retains [vendored component licenses](https://github.com/azurekiln2333/qflistudio-core/tree/main/vendor).

项目未提供项目级 LICENSE 文件。内容 JSON 条目标注 CC-BY-4.0。
请在应用“关于”页的“开源许可”中查看组件许可证。

專案未提供專案層級的 LICENSE 檔案。內容 JSON 條目標註 CC-BY-4.0。
請在應用程式的關於頁面選擇「开源许可」，查看元件授權條款。

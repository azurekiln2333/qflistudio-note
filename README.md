# QFLINote

**简体中文** | [繁體中文](README.zh-TW.md) | [English](README.en.md)

## 项目简介

QFLINote 是离线 Markdown 编辑器。Flutter 提供界面。纯 Dart 解析器处理 Markdown。

本仓库依赖共享核心 `qfli_studio_core`。共享核心提供项目文件树。共享核心保存命名工作区。

## 功能

- 文档编辑：创建笔记。打开本地文件。保存编辑内容。重开最近文件。
- 项目编辑：主编辑器整合预览、大纲与快捷栏。
- 鸿蒙启动：原生进度条显示本地数据加载进度。
- 编辑与预览：编辑器高亮 Markdown。预览区同步显示结果。
- 查找与替换：查找普通文本或正则表达式。替换匹配文本。
- 大纲与目录：大纲列出标题。工具把目录插入光标处。
- 文档统计：统计字数、行数与段落数。
- 表格对齐：按照 GFM 分隔行对齐单元格。
- 诊断：检查未保存的 Markdown。源码标出诊断范围。Problems 面板跳转到诊断位置。
- 输出：Output 面板记录预览动作。独立文档最多保留 100 条记录。项目输出最多保留 128 Ki UTF-16 单元。
- HTML 导出：导出包含内联样式的 HTML。把 HTML 复制到剪贴板。
- 系统关联：Windows 与 Linux 提供「打开方式」登记。
- Apple 文件类型：iOS 与 macOS 声明 Markdown 文件类型。「打开方式」尚未验收。
- 内容库：提供 220 个示例。提供 4 篇教程。教程共含 22 节课。

## 平台与限制

应用阻止远程图片。应用阻止远程链接跳转。HTML 导出不依赖远程脚本或样式。

应用可加载本地图片。应用可打开本地 Markdown 链接。文档路径决定相对资源的基准目录。
URI 权限可能不包含同级目录。此时相对图片或链接可能无法解析。

应用显示围栏代码。应用按语言高亮围栏代码。应用不提供围栏语言的运行时。
数学公式与 Mermaid 保留为源码。

仓库包含 Android、iOS、Linux、macOS 目录。
仓库也包含 OHOS、Web、Windows 目录。
平台目录不代表设备验收通过。OHOS 设备验收尚未完成。宿主测试不替代设备验收。

## 开始使用

使用 Flutter SDK。
Dart 版本范围：`>=3.11.5 <4.0.0`。
OHOS 目标需要支持 OHOS 的 Flutter 工具链。

在同级目录检出两个仓库。

```text
checkout-parent/
  qfli_studio_core/
    vendor/re_editor/
  qfli_note/
```

`pubspec.yaml` 引用 `../qfli_studio_core`。
`dependency_overrides` 引用 `../qfli_studio_core/vendor/re_editor`。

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

[OHOS 审计工具](tool/ohos/)提供构建、签名与证据收集脚本。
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
python scripts/ste-lint-zh.py README.md README.zh-TW.md
```

随后人工检查单句动作。人工检查主动语态。人工检查术语与句长。
指令最多 25 字。说明最多 40 字。保留「可能」「也许」等情态。
检查工具对繁体词形的覆盖有限。

仓库未提供项目级 `LICENSE` 文件。内容 JSON 条目标注 `CC-BY-4.0`。
内容许可不等于项目许可。

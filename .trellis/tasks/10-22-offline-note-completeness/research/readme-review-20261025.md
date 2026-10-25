# 三语 README 独立事实与受控中文审查

任务：`.trellis/tasks/10-22-offline-note-completeness`（沿用 in_progress）。
审查者身份：独立事实与受控中文审查者。
编辑权：仅本文件。三份 `README*.md` 归其他 pi。
方法：先取事实与出处，等初稿出现后核对一致性、事实、命令和链接。
限制：未运行 Flutter、dart、编译器、SDK 或设备操作。纯 Python 检查仅用于读文档。

## 1. 事实清单与出处

以下事实取自当前工作树，除非另注出处。

| # | 事实 | 出处 |
|---|---|---|
| F1 | 产品名为 `QFLINote` | `../qfli_studio_core/lib/services/studio_profile.dart:42`；`lib/main.dart`（`StudioProductCatalog.note`）；`ohos/entry/src/main/resources/base/element/string.json`（label） |
| F2 | OHOS 应用包名 `com.azurekiln.qfli.note` | `ohos/AppScope/app.json5` |
| F3 | Android applicationId `com.azurekiln.qfli.note` | `android/app/build.gradle.kts:24`；namespace 同行第 9 行 |
| F4 | 审计包名为 `com.azurekiln.qfli.note.audit` | `research/note-audit-signing.md`；`.trellis/spec/backend/note-device-audit.md` |
| F5 | 同级核心依赖 `qfli_studio_core`，路径 `../qfli_studio_core` | `pubspec.yaml` |
| F6 | 编辑器补丁在 `../qfli_studio_core/vendor/re_editor`，由 `dependency_overrides` 引入 | `pubspec.yaml`；`../qfli_studio_core/README.md` |
| F7 | 核心仓库需与产品仓库并排检出 | `../qfli_studio_core/README.md` |
| F8 | 功能入口：新建、打开、最近文件、源码编辑、实时预览、大纲/目录、文档统计、表格对齐、独立 HTML 复制 | `lib/main.dart`（`toolsTabBuilder`、`toolsPageBuilder`）；`lib/workspace/note_hub_page.dart`；`lib/workspace/markdown_tools.dart` |
| F9 | 诊断入口：源码波浪线、Problems 面板、Output 面板 | `lib/workspace/markdown_problems.dart`；`research/final-handoff.md` |
| F10 | 离线契约：`isOffline: true`，`runtimeKind: 'markdown-preview'`，远程资源改占位符 | `lib/main.dart`；`.trellis/spec/frontend/offline-note-contract.md` |
| F11 | 默认文档入口名 `['README.md','src/README.md']` | `lib/main.dart` |
| F12 | 围栏代码只显示和高亮，不执行 | `.trellis/spec/backend/note-device-audit.md`；`research/note-content.md` |
| F13 | OHOS 设备类型仅 `phone` | `ohos/entry/src/main/module.json5` |
| F14 | OHOS 主模块无 `INTERNET` 权限 | `ohos/entry/src/main/module.json5` |
| F15 | Android 主清单无 `INTERNET`，debug/profile 保留 Flutter 开发用 INTERNET | `android/app/src/main/AndroidManifest.xml` 无命中；`android/app/src/debug|profile/AndroidManifest.xml` 有注释式命中 |
| F16 | OHOS 在线动作入口拒绝，返回 `OFFLINE_ONLY` | `ohos/entry/src/main/ets/entryability/EntryAbility.ets`；`research/note-core-consumer.md` |
| F17 | 示例 220 条、教程 4 篇、课时 22 条（按 JSON `entries` 实测） | `assets/content/note_examples_*.json`、`note_tutorials.json`（纯 Python 计数） |
| F18 | 224 条内容条目的 `license` 全为 `CC-BY-4.0`，且都有 `source` | `assets/content/*.json`（纯 Python 计数） |
| F19 | 仓库无 `LICENSE`、`COPYING`、`NOTICE` 文件，git 也未跟踪 | 目录扫描；`git ls-files` |
| F20 | 无 git remote | `git remote -v` 空；`.git/config` 无 `[remote]` |
| F21 | 分支 `main`，HEAD `9ff748e` | `git branch --show-current`；`git log --oneline -1` |
| F22 | 工作树含未提交改动与未跟踪文件 | `git status --short` |
| F23 | 工具链版本 Flutter 3.27.5-ohos-1.0.1 / Dart 3.11.5，SDK 在 `<flutter-ohos-sdk>` | `research/note-content.md`；`research/acceptance-ledger.md`（本审查未重跑） |
| F24 | 内容校验 CLI 存在 | `tool/verify_note_content.dart` |
| F25 | 包校验脚本存在 | `tool/verify_note_package.py` |
| F26 | 原生桥接校验脚本存在 | `tool/verify_native_document_bridges.cjs` |
| F27 | OHOS 打包走 `hvigorw ... default@PackageHap --no-daemon` | `research/final-handoff.md` |
| F28 | 受控中文 linter 存在 | `scripts/ste-lint-zh.py` |

### 可运行命令（现有）

- 依赖与运行：`flutter pub get`、`flutter run`。
- 静态分析：`dart analyze lib test tool`。
- 测试：`flutter test`。
- 内容校验：`dart run tool/verify_note_content.dart`。
- 包校验：`python tool/verify_note_package.py ... --report ...`。
- 原生桥接：`node tool/verify_native_document_bridges.cjs`。
- 审计单测：`python -m unittest discover -s tool/ohos -p test_*.py`。
- OHOS 打包（在 `ohos/` 内）：见 F27。
- 受控中文：`python scripts/ste-lint-zh.py <文件>`。

上列命令来自仓库文件与任务报告。本审查未运行 Flutter、dart 或编译命令。

## 2. 事实要点与常见误写

- 产品名写作 `QFLINote`，不是 `qfli_note`。仓库名才是 `qfli_note`。
- 同级核心是 `qfli_studio_core`，不是 `qfli_studio`。
- 内容数量为 220 示例 + 22 课时，教程 4 篇。不要写成“180 条”之类旧目标。
- 内容许可证是 `CC-BY-4.0`（逐条字段）。仓库本身没有项目许可证文件。
- 没有 remote，因此不存在“已推送”。三份 README 都不得声称 push 成功。
- 围栏语言只是显示和高亮，不是可执行运行时。
- OHOS 设备类型为 `phone`。不要泛称“支持全部桌面端与移动端”。
- 联网功能被主动拒绝，不是“暂未实现”。

## 3. 初始仓库状态（2026-10-25 审查开始时）

- 仅存在 `README.md`（348 字节，英文，旧版）。
- `README.zh-TW.md` 与 `README.en.md` 尚未出现。
- 当前 `README.md` 标题为 `qfli_note`，内容只讲同级检出处、`flutter pub get`、`flutter run` 和编辑器补丁。
- 当前 `README.md` 未提到：产品名、离线策略、220 示例、功能入口、平台范围、校验命令、许可证和“无 remote”。
- 结论：现有 `README.md` 相对已实现功能严重过时。

## 4. 机械检查（受控中文）

待两份中文 README 出现后执行：

```
python scripts/ste-lint-zh.py README.md README.zh-TW.md
```

工具覆盖缺口（需人工补查）：

- 营销词表、套话表、名词化正则只收简体字形。繁体写法（如“無縫”“強大”“進行分析”）不会命中。
- 同义轮换表的成员是按简体词形。繁体用词（如“使用者”“終端用戶”）不在表内。
- 破折号规则只匹配 `——`，不匹配单破折号或全角连线。
- 结论：工具 0 违规不等于人工通过。繁体字形与术语轮换须人工复核。

## 5. 审查发现

待初稿出现后补充。记录格式：文件:行号 + 问题 + 修正建议。

### 待办

- [ ] 获取 `README.md`、`README.zh-TW.md`、`README.en.md` 初稿。
- [ ] 运行 `python scripts/ste-lint-zh.py README.md README.zh-TW.md`。
- [ ] 三语事实一致性核对（产品名、数量、命令、平台、许可证、remote）。
- [ ] 链接与命令可达性核对。
- [ ] 人工繁体字形与术语复核。
- [ ] 写出机械与人工检查结论。
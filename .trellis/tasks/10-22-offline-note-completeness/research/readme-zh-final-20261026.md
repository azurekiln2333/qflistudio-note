# README 简体中文终审（只读检查，2026-10-26）

结论：**不通过（3 处指令/说明超长）**；其余规则与事实全部通过。审查范围：README.md、README.zh-TW.md 中文逐句人工检查 + README.en.md 语法与 may 置信度 + 三语文档事实核对。仅读 README，未编辑。唯一写入本文件。

## 必须修复（超长硬规则）
- README.md:35 [49 字 > 40] `仓库包含 Android、iOS、Linux、macOS、OHOS、Web、Windows 平台目录。`
- README.zh-TW.md:35 [50 字 > 40] `儲存庫包含 Android、iOS、Linux、macOS、OHOS、Web、Windows 平台目錄。`
- README.md:40 [36 字 > 25] `准备包含 Dart `>=3.11.5 <4.0.0` 的 Flutter SDK。`
- README.md:121 [26 字 > 25] `提交信息遵循 Conventional Commits。`
- README.zh-TW.md:121 [26 字 > 25] `提交訊息遵循 Conventional Commits。`

## 建议（非硬违规，需主会话判断）
- README.en.md:33 术语混用 `device acceptance`（x2）与 `device verification`；中文/TW 统一「设备验收/設備驗收」，英文应统一。
- README.en.md:23 `4 tutorials containing 22 lessons` 有歧义，可能误读为每篇 22 节；中文含义为合计 22 节。
- README.en.md:99 `Document IO and external open` 名词短语拗口。
- README.md:42 / README.zh-TW.md:42 `OHOS 目标需要支持 OHOS 的 Flutter 工具链。` 重复 OHOS，可精简。
- README.md:53 / README.zh-TW.md:53 [63 字 > 40] 判定可接受：内容为 `dependency_overrides` 与仓库路径等代码标识符，拆分反而受损。

## 通过项
- 机械检查：`python scripts/ste-lint-zh.py README.md README.zh-TW.md` → 两文件硬违规 0、baseline 0。
- 分号 0；虚动词（进行/加以）、套话、营销形容词、含糊词（若干/一些/相关）均 0。
- 情态保留：README.md `可能` x2、README.zh-TW.md `可能` x2、README.en.md `may` x2，未删改。
- 繁体字形：无残留简体（仅第 3 行 `简体中文` 链接名，属正确语言名用法）。
- 一词一义：`节课/節課` x2、`示例/範例` x3、`诊断/診斷` x4，文件内一致；无 `课时/課時` 混用。
- 一句一动作、主动语态逐句复核无违规。
- 三语 8 条 shell 命令逐字一致（zh==tw==en）。
- 事实核对：220 示例（49+28+23+30+23+29+18+20）、4 教程、22 课（6+6+4+6）；Dart `^3.11.5` 与 README `>=3.11.5 <4.0.0` 等价；共享核心同级目录存在；OHOS 设备验收未完成表述正确；Output 上限 100 条与 `recordOutput` 一致；「打开方式」仅 Windows/Linux 与代码一致；`tool/verify_note_content.dart` 确枚举全部条目并校验缺失/重复/预期/离线；README 引用链接与目录路径全部存在。
# README 三语事实与命令终审

日期：2026-10-26
审查者：trellis-check（只读 README，唯一写入本报告）
范围：README.md / README.zh-TW.md / README.en.md；事实、命令、链接、机械检查、中文规则、繁体字形、英文语法与 may 置信度。

## 事实与命令
- PASS：8 条 shell 命令三语完全相同（flutter pub get / run，dart analyze lib test tool，flutter test --no-pub --concurrency 1，verify_note_content.dart，verify_native_document_bridges.cjs，verify_note_package.py arm64-v8a，scripts/ste-lint-zh.py）。
- PASS：引用路径全部存在：scripts/ste-lint-zh.py、tool/ohos/、tool/verify_note_content.dart、verify_native_document_bridges.cjs、verify_note_package.py、lib/* 各目录。
- PASS：220 示例 / 4 教程 / 22 节课与 JSON 计数一致；pubspec `sdk: ^3.11.5` 等价 `>=3.11.5 <4.0.0`；无项目级 LICENSE；条目 `CC-BY-4.0`；Output 上限 100（markdown_workspace.dart:284）；远程图片/链接阻止与设备验收未完成均与代码/状态一致。
- PASS：ste-lint-zh.py 对两份中文 README 硬违规 0；无分号、无「进行/加以」虚动词、无套话营销含糊词；中文句均 ≤40 字；「可能」情态保留；英文 may（may not include / may fail）保留置信度。

## 待修（具体行号）
1. README.md:23「22 节课」与 README.md:79「课时」同一概念两种词 → 统一为「节课」或「课时」。
2. README.zh-TW.md:23「22 節課」与 README.zh-TW.md:79「課時」同一概念两种词 → 统一（建议「節課」）。
3. README.en.md:48 `Its \`dependency_overrides\` references` 指代错：读作 qfli_studio_core 的属性。改为 `The \`dependency_overrides\` section references`。
4. README.en.md:19 `navigation from the Problems panel` 丢失中文「Problems 面板跳转到诊断位置」的跳转动作，且为名词化。改为 `the Problems panel jumps to a diagnostic`。
5. README.en.md:14 丢失中文「同步」语义（sync）。补 `synchronized`。
6. README.en.md:121 `Chinese instructions must stay within 25 characters` 应指句子：`Chinese instruction sentences must stay within 25 characters`。
7. README.md:9「工作区」与 README.md:109「工作台」/ README.zh-TW.md:9 与 :109 同词歧义，确认是否同一概念；同一则统一。

## 低优先（繁中字形 / 用词）
- README.zh-TW.md:15「匹配」→ 台灣多用「比對／符合」；:98-99「簽名」→ 台灣標準「簽章」；:9「倉庫」→ 多用「儲存庫」。
- README.md:22,130 简体用「」引号，大陆惯例为 “”；若项目房规用「」可忽略。

结论：事实与命令无错，仅余用词统一与英文指代/语义 7 项。

---

## 复核（只读改动处，初审记录保留）

已修并确认：
- 课时统一：README.md:23「22 节课」/ README.md:79「每节课」一致。
- 繁体：README.zh-TW.md:23「22 節課」/ :79「每節課」一致；:9、:133 改「儲存庫」；:15「比對」义改「符合」。
- 权限与许可分开：README.md:29「URI 权限」、README.zh-TW.md:30「URI 權限」；许可/授權仅用于内容与项目。
- 英文：README.en.md:48 改为 `The \`dependency_overrides\` section references`；:19 补「Select a diagnostic in the Problems panel to jump to its location.」；:14 改 `a preview that updates from your edits`；:121 改 `Chinese instruction sentences`。
- 工作区/工作台按主会话说明对应两个功能，不合并。初审第 7 项关闭。
- ste-lint-zh.py 复跑：两份中文硬违规 0，全文 2210 字。

遗留 2 项（低优先，不影响事实）：
1. README.md:119 标题「贡献与许可证」与 :133-134「项目许可」同一概念用「许可证」「许可」两种词 → 建议统一为「许可证」。
2. README.zh-TW.md:15「取代符合條件的文字」比中文版「替换匹配文本」多出「條件」，语义略泛 → 建议「取代匹配的文字」。

复核结论：三语事实、命令、链接、行数与许可表述一致，无阻断项。
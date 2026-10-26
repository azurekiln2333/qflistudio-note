# Note 源码诊断与 Problems 交互只读检查

日期：2026-10-26。角色：只读复核。未改产品源码。未运行 Dart、Flutter、编译或设备命令，因此本文不声称任何测试通过。

spec 依据：`.trellis/spec/frontend/offline-note-contract.md`。其中「Required behavior」要求诊断区间精确。「Contracts」要求两点。第一，诊断与波浪线共用同一份结果。第二，点击条目要设置真实选区与焦点。

## 一、链路追踪（正向结论）

| 环节 | 位置 | 结论 |
| --- | --- | --- |
| 未保存文本进入分析 | `lib/workspace/markdown_workspace.dart:265` `_flushPreview` | 取 `controller.text`。用的是缓冲区，不是磁盘内容。 |
| 分析入口 | `markdown_workspace.dart:275` | 调用 `MarkdownDiagnostics.analyze`。纯函数，无 IO。 |
| 编辑时立即清旧结果 | `markdown_workspace.dart:223-224` | 先清 `diagnostics.value`，再清控制器。旧波浪线先消失。 |
| 防抖后刷新 | `markdown_workspace.dart:270` 起 | 120 至 700 毫秒后重算。符合 spec 的「先清再刷」。 |
| 面板与波浪线同源 | `markdown_workspace.dart:276-277` | 同一个 `findings` 列表喂给两边。 |
| 波浪线绘制 | `md_highlight_controller.dart:408-412` | 逐条画 `TextDecorationStyle.wavy`。越界区间直接跳过。 |
| 关高亮或超大文件 | `md_highlight_controller.dart:312-325` | 走退化路径，仍画波浪线，并保留输入法组合区。 |
| 面板跳转 | `markdown_workspace.dart:291-301` | 设置真实选区，再请求焦点，再滚动到该偏移。 |

CRLF 偏移正确。`MarkdownAnalysis.lines` 逐行剥掉行尾 `\r`，区间不会包含回车。`test/markdown_diagnostics_test.dart` 的 CRLF 用例断言了这一点。

文档切换没有共享状态风险。全部打开入口都是 `Navigator.push` 新路由（`note_hub_page.dart:89`、`:102`、`:146`、`:174`，`workspace_actions.dart:214`、`:220`、`:227`）。`reload` 只重载同一路径（`workspace_actions.dart:321`）。

## 二、真实缺陷

### 缺陷 1：带标题的页内链接会误报为锚点缺失（中）

触发输入：

```markdown
# X

[a](#x "标题")
```

预期：锚点 `x` 存在，无诊断。实际：报一条 `broken-anchor`，提示 `页内锚点「#x "标题"」在本文档里不存在`。

原因（`lib/markdown/md_diagnostics.dart`）：

- `:411` 的 `_inlineLink` 把括号内全部内容当成目标。
- `:421` 只做 `trim`，没有剥离标题。
- `:422` 判断以 `#` 开头后，整串进入 `_anchorExists`。
- 对照 `:440` 的引用式定义分支：那里只取第一个词，标题因此不影响比对。

影响：CommonMark 允许 `[文字](#锚点 "标题")`。预览渲染为正常链接，编辑器却标黄线。这与模块文件头 `md_diagnostics.dart:3-4` 声明的「宁缺勿错」相反。波浪线区间也随缺陷一起覆盖了标题文字（`:428`）。

### 缺陷 2：诊断把通用 HTML 块内的链接文本当作 Markdown（中）

触发输入：

```markdown
<div>
[a](#missing) [p][missing]
</div>
```

预期：`<div>` 块是原始 HTML，块内文本不参与 Markdown 解析，无诊断。实际：同时报 `broken-anchor` 与 `undefined-reference`。

原因：

- `md_diagnostics.dart:213-232` 的裸 HTML 遮罩只认 `pre`、`code`、`script`、`style`（正则见 `:221`）。
- `<div>`、`<table>`、`<details>` 等块级标签不遮罩。
- 共享解析器确实把它们当 HTML 块：`md_syntax.dart:12-19` 走 `md.Document(extensionSet: gitHubWeb)`，而 `markdown-7.3.1/lib/src/document.dart:53` 与 `:67` 保留 `withDefaultBlockSyntaxes = true`，仍加入 `ExtensionSet.commonMark.blockSyntaxes`，其中含 `HtmlBlockSyntax`。

影响：预览里不是链接，编辑器里报链接错误。与 `md_diagnostics.dart:4` 的「原始 HTML 里的文本一律不参与检查」不符。

### 缺陷 3：只读窄屏点击诊断无可见反应（低）

`markdown_workspace.dart:293` 在预览模式下调用 `setMode(WorkspaceMode.edit)`。但 `effectiveMode` 对「只读 + 窄屏」强制返回预览（`markdown_workspace.dart` 中 `effectiveMode` 的只读分支）。结果编辑区不会出现。`:299-300` 的聚焦与滚动随之无效。用户看到的是点击后毫无反应。宽屏只读不受影响。

### 缺陷 4：面板没有传入 `selected`（低）

`workspace_layout.dart:677-681` 只传 `findings`、`onSelect`、`showSeverityFilter`。`markdown_problems.dart:319` 的选中高亮因此永不生效。组件的 `selected` 参数与 `markdown_problems.dart` 的类注释都预期由编辑器光标驱动。

### 缺陷 5：空列表兜底可能崩溃（低，潜在）

`markdown_problems.dart:166-171` 用 `findings.firstWhere(..., orElse: () => findings.first)`。当回调触发时 `findings` 已为空，`findings.first` 抛 `StateError`。列表变空即重建，正常路径难触发。属潜在崩溃点。

## 三、现有测试覆盖

按源码阅读，未运行。

已覆盖：

- 整条主链路。`test/markdown_panel_test.dart` 用未保存文本触发 `broken-anchor`，断言面板与控制器同源（`state.controller.diagnostics == state.diagnostics.value`），调用 `panel.onSelect` 后断言 `baseOffset`、`extentOffset` 与焦点。
- 偏移精度。`test/markdown_diagnostics_test.dart` 覆盖 CRLF 不含 `\r`、emoji 与中文的 UTF-16 偏移、区间切片、排序、越界。
- 忽略区域。同文件覆盖围栏、缩进、Front Matter、行内代码、`<pre>`。
- 共享编辑器路径。`test/note_code_analyzer_test.dart` 覆盖未保存快照与 CRLF 切片。
- 高亮关闭、超大文本、输入法组合区这三种情形。由 `markdown_diagnostics_test.dart` 内的高亮控制器用例覆盖。

未覆盖：

- 缺陷 1。全仓测试没有 `](#锚点 "标题")` 形态。`markdown_diagnostics_test.dart:71` 的「不误报」用例只覆盖 HTML `id` 与脚注锚点。
- 缺陷 2。`markdown_diagnostics_test.dart:141-147` 只测 `<pre>`。`:135` 的 `<div>` 用例只针对重复标题的放弃分支。
- 缺陷 3、4、5。无对应用例。
- 真实输入法组合过程。现有用例断言的是组合区样式共存，没有在组合未提交时触发防抖与跳转。

## 四、最小修复建议

1. 缺陷 1：在 `md_diagnostics.dart:421` 后剥掉可选标题。取与 `:440` 一致的处理，即 `destination.split(RegExp(r'\s+')).first`，或显式解析 `(<...>|非空片段)` 加可选 `("..."|'...'|(...))`。`:428` 的 `lastIndexOf` 同步改用剥离后的目标。补一条用例：`# X` 加 `[a](#x "标题")` 应为空。
2. 缺陷 2：把 `:221` 的裸 HTML 遮罩扩展到通用块级标签集合。可行做法是复用 `md_preview_blocks.dart` 的 `_blockTags` 概念，或在 `:213` 引入「块级 HTML 起始行到空行」的遮罩。补用例：`<div>` 内含 `[a](#missing)` 应为空。
3. 缺陷 3：只读窄屏下不要切模式。改为滚动预览到对应标题，或明示不支持。
4. 缺陷 4：把编辑器光标所在行的诊断传给 `selected`。
5. 缺陷 5：`orElse` 改为返回 `null` 并跳过跳转，避免 `findings.first`。
6. 补一条模拟组合未提交时触发防抖的用例，断言选区与组合区不变。

## 五、未发现问题的部分

以下按源码阅读未发现缺陷：

- 未保存文本与磁盘内容不会混淆。
- 诊断结果在面板与波浪线之间同源，没有二次解析。
- 跳转前检查 `diagnostics.value.contains(finding)`（`:292`），文本已变时不会跳到错误位置。
- 区间按 UTF-16 半开计，CRLF 与 emoji 均正确。
- 文档切换全部走新路由，无状态残留。
- 面板在窄宽度与大字号下走 `Wrap` 与自适应布局（`markdown_problems.dart:212-250`）。

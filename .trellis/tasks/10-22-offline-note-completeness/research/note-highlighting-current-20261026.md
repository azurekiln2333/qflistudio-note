# Note Markdown 围栏代码高亮 — 只读检查（2026-10-26）

只读源码审查。未执行任何 SDK/Flutter/编译/构建/设备命令，未改产品/core/签名。
本报告只记录静态跟踪结果，**不代表真实渲染行为**。渲染结论均需运行测试确认。

## 检查范围

- 预览高亮：`lib/markdown/md_code_highlight.dart`、`md_preview_blocks.dart:318-334`（`_code`）、`md_preview_widgets.dart:180-245`（`_CodeBlock`）。
- 编辑器高亮：`lib/markdown/md_highlight_controller.dart`（`_segments`/`_scanLine`/`_scanInline`/`buildTextSpan`）。
- 内容侧声明：`lib/content/note_content.dart:99-128`（`noteCanonicalFenceLanguages`）、`assets/content/note_examples_languages.json`。
- 测试：`test/markdown_highlighting_test.dart`、`test/note_content_test.dart`、`test/note_core_consumer_test.dart`。
- 依赖行为：`markdown-7.3.1/lib/src/block_syntaxes/fenced_code_block_syntax.dart`（只读 pub cache）。

## 调用链（预览，已静态确认）

1. `MarkdownParser.parse(body, forHtml: true)`（`md_syntax.dart:11-19`）用 `ExtensionSet.gitHubWeb`，围栏由 markdown 包解析。
2. markdown 包 `fenced_code_block_syntax.dart:44-50`：`languageString` = info string **第一个词**（`languageAndMetadata`），随后 `code.attributes['class'] = 'language-$processedLanguage'`；`_processAttribute` 解码实体并在 `encodeHtml` 时再转义。
3. `md_preview_blocks.dart:322-332`：`RegExp(r'language-(\S+)')` 取类名 → `decodeEntities` → `language`。
4. `md_preview_blocks.dart:333`：`node.textContent` 解码一次；`:334` 去一个尾部 `\n`。markdown 包在 `fenced_code_block_syntax.dart:37-39` 有 `if (text.isNotEmpty) text = '$text\n';`，故去一个恰好抵消，不多不少。
5. `_CodeBlock` → `CodeHighlighter.span(code, language, style, brightness)`（`md_preview_widgets.dart:235`）→ `Text.rich`。
6. `md_code_highlight.dart:127-133` `resolve`：`trim().toLowerCase()` → `_aliases` 命中或用原名 → `_languages.containsKey` 判定；未知返回 `null`。
7. `md_code_highlight.dart:136-149` `span`：`null`、`code.length > _maxLength(60000)`、或 `highlight`/`render` 抛异常时，返回 `TextSpan(text: code, ...)` 纯文本，**保留全部字符**。

实体解码安全：`decodeEntities` → `md_resource_policy.dart` `decodeHtmlAttribute`，用 `md.Document(encodeHtml:false, inlineSyntaxes:[_HtmlEntitySyntax])` 做**单次**解码（`&amp;amp;` → `&amp;`，不会二次解码）。

## 当前支持语言与别名（静态清点）

`_languages`（`md_code_highlight.dart:39-69`）29 项，与 `noteCanonicalFenceLanguages`（`note_content.dart:99-128`）29 项**集合完全相同**：bash, c, cpp, csharp, css, dart, diff, dockerfile, go, ini, java, javascript, json, kotlin, lua, makefile, markdown, objectivec, php, powershell, python, ruby, rust, scala, sql, swift, typescript, xml, yaml。

`_aliases`（`:71-118`）44 项，含 `sh/shell/zsh/console→bash`、`h→c`、`c++/cc/hpp→cpp`、`cs/c#→csharp`、`scss/less→css`、`patch→diff`、`docker→dockerfile`、`js/jsx/mjs/node→javascript`、`jsonc/json5→json`、`kt/kts→kotlin`、`make→makefile`、`md→markdown`、`objc→objectivec`、`ps1/ps→powershell`、`py/py3→python`、`rb→ruby`、`rs→rust`、`ts/tsx/arkts/ets→typescript`、`html/htm/svg/vue→xml`、`yml→yaml`。

未知语言（含 `mermaid`）→ `resolve` 返回 `null` → 纯文本，`_CodeBlock` 头部仍显示原始 info string（`:206`）。与 README「不提供围栏语言运行时／Mermaid 保留源码」一致。

编辑器侧（`md_highlight_controller.dart`）**不按语言高亮**：围栏内容整段记为 `MdToken.codeBlock`（`:113`），只做统一样式。这是设计范围，不是缺陷。

## 结论：未发现已证实的漏高亮或内容损失

- 内容保留有三层保证：`span` 的三条退化路径都返回 `text: code`；`markdown_highlighting_test.dart:39` 断言 `span.toPlainText() == example.value`；`note_content_test.dart:659-693` 把每条示例送进真实 `MarkdownPreview` 并断言 `expectedText` 可见。
- 名称解析有测试：`note_content_test.dart` 断言 29 个规范语言 `resolve(x) == x`。
- 实体往返、尾随换行、info string 取词均已按依赖源码逐一核对，无损失。

## 发现（真实，按严重度降序）

### G1（测试缺口，中）13 个已支持语言没有「确实产生颜色」的断言

`markdown_highlighting_test.dart` 的 16 个用例实际覆盖 16 个规范语言（`C++` 经小写+别名解析到 `cpp`，故 cpp 已覆盖）。以下 13 个规范语言**只被断言名称可解析，未被断言 token 真出颜色**：
`csharp, diff, dockerfile, ini, kotlin, makefile, objectivec, php, powershell, ruby, scala, swift, yaml`。

风险：`span` 的 `try/catch`（`md_code_highlight.dart:141-148`）会静默退回纯文本。若某语言语法未注册成功或 `render` 抛错，`note_content_test` 的 `resolve` 断言与 widget 的 `expectedText` 断言**都会通过**，缺陷不被发现。

最小输入（可直接加入 `markdown_highlighting_test.dart` 的 `examples`）：
- `'csharp': 'var x = 1; // c#'`
- `'diff': '--- a\n+++ b\n- old\n+ new'`
- `'dockerfile': 'FROM alpine\nRUN echo hi'`
- `'ini': '[core]\nname = value'`
- `'kotlin': 'fun main() { val x = 1 }'`
- `'makefile': 'all:\n\techo hi'`
- `'objectivec': '@interface A : NSObject\n@end'`
- `'php': '<?php echo "hi"; ?>'`
- `'powershell': 'Write-Output "hi"'`
- `'ruby': 'puts "hi"'`
- `'scala': 'object Main { def main(a: Array[String]) = {} }'`
- `'swift': 'let x: Int = 1'`
- `'yaml': 'key: value\nlist:\n  - a'`

最小修复：把这 13 项加入该用例表（沿用现成 `hasColor` + `toPlainText` 断言），不要新增测试框架。

### G2（编辑器外观误分类，低）缩进代码块中形如列表的行被当成列表

`md_highlight_controller.dart:89` 的 `_list` 允许前导任意空白（`^\s*`），而它在 `:175` 先于 `:185` 的四空格缩进判定执行。于是 4 空格缩进的 `    - item`、`    1. x` 会走 `MdToken.listMarker`，而不是 `MdToken.codeBlock`。

复现输入（编辑器高亮）：
```
para

    - not a list
    * still code
    1. also code
```
预期：这四行都是 `codeBlock`。实际：`- / * / 1.` 行是 `listMarker`，其余是 `codeBlock`。

影响：仅编辑器源码着色，且仅限缩进代码块（围栏代码走 `fence != null` 分支，不受影响）。不影响预览、导出或文档内容。

最小修复（不引入块上下文）：把 `:185` 的缩进判定提到 `:175` 的 `_list` 之前，或在 `_list` 前先判断 `^( {4}|\t)`。注意：改动会同时改变其它缩进行为，需回归 `markdown_diagnostics`/`markdown_commands` 相关断言。

### G3（语言保真度，低，记录用）别名把不同语法映射到同一语法

`md_code_highlight.dart:87-88` `toml/properties → ini`，`:93-94` `jsonc/json5 → json`。TOML 的数组、多行字符串、日期；JSONC/JSON5 的注释与尾随逗号，都不会被对应语法正确着色（会着色，但可能着色错误）。这是有意的近似，非漏高亮。若需精确，应新增对应 `re_highlight` 语言或在 `resolve` 返回 `null`（退化为纯文本）。

## 测试缺口汇总（可执行）

- 无：G1 的 13 个语言缺颜色断言。
- 无：任何预览 widget 测试断言围栏**颜色**（`markdown_widgets_test.dart` 无 `language-`/颜色断言；`note_content_test.dart` 只断言文本与 `expectedHtml` 中的 `language-<x>` 类，即 HTML 导出路径，不代表 Flutter span 着色）。
- 无：编辑器高亮对「缩进代码块 vs 列表」的区分断言（G2 因此长期不可见）。

## 限制

- 全部结论来自源码与测试静态阅读；未运行 `dart`/`flutter`，因此 G1 是「未见断言」而非「已知不工作」。G1 的 13 个语言在静态上均已导入并注册（`md_code_highlight.dart:1-34, 39-69, 122`），失败只可能来自运行时语法或渲染异常，需实际运行确认。
- 未检查导出路径的语法着色细节（`md_export.dart` 只把围栏转为 HTML 类名，不做 token 着色）。
- 未检查超长围栏（>60000 字符预览 / >200000 字符编辑器）的性能，只确认其退化路径保留全文。
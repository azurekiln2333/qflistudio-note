# Note 高亮最终审查（2026-10-26）

独立只读审查。未运行 Dart/Flutter/编译器/SDK/构建/原生/设备/core 命令。
未改任何源码与测试。诊断修复已冻结，本报告不涉及。

**全部结论来自源码与测试静态阅读。测试未运行（UNRUN）。**
下列「实际」是静态推演结果，需一次全新主机门禁确认。

## 受审文件（sha256）

| 文件 | 字节 | sha256 |
| --- | --- | --- |
| `lib/markdown/md_highlight_controller.dart` | 20580 | `AAF848E3970EBF726806E01227B93E27A67238E1A80C4900A3C58C4F14E46AAA` |
| `test/markdown_highlighting_test.dart` | 6680 | `9AA7BC5DCB53E6B6837A04B33ED01DF231C2B6180869169243195115F03B871F` |
| `test/markdown_indented_highlighting_test.dart` | 6988 | `57BC4B94593486CA85764A172DE80BD8E742301B497A154FC46D7A4D5CD49C87` |

对照只读来源：`markdown-7.3.1`、`re_highlight-0.0.3`（pub cache）。

## 结论摘要

- 29 个规范语言的断言**不是**计数断言。它们断言原文保真与「至少一处取到颜色」。
- 但它们**不区分是哪个 token 取色**。语法退化仍可能通过。
- 编辑器高亮有 7 处与真实解析器语义不一致，其中 3 处会误分类代码块。
- 叠加层（查找、诊断、组合区）重叠时只保留一层样式。无测试覆盖。

## 一、29 个规范语言：断言强度

`test/markdown_highlighting_test.dart:86-129` 每个语言断言三件事。

1. `span.toPlainText() == example.value`：原文保真，真实有效。
2. `CodeHighlighter.resolve(key) == key`：名字解析命中自身。
3. `_hasColor(span) == true`：至少一处取到颜色。

`_hasColor`（`:9-11`）遍历子 span，任一处 `style.color != null` 即通过。

**这不是同义反复。** 我按渲染链逐层核对：

- `_TokenTree.rootNode`（`token_tree.dart:44-46`）`scope` 为 null。
- `_text_span_render.dart:15-28` 只在 `top.node.scope != null` 时用 `_theme[scope]`。
- 因此纯文本走 `_base`，测试传的 `const TextStyle()` 无颜色。
- `githubTheme['root']` 的颜色不会套用（`github.dart:5-6`，渲染器不用 `root`）。

所以 `_hasColor` 为 true 只可能来自真实命中语法作用域。`退回纯文本` 组的三条反向断言也成立（`:141-186`）。

**弱在哪里：** 断言只问「有没有颜色」，不问「字符串是否取到颜色」。
例如 csharp 样例若只把 `keyword` 上色、`title` 全丢，`_hasColor` 仍为 true。
29 个样例都带关键字或字符串，所以「全不取色」能抓到，「取错 token」抓不到。

我另行核对每个样例是否至少命中一个主题内作用域，结论是能命中：

- `diff` 用 `addition`/`deletion`，两者都在 `githubTheme` 里。
- `dockerfile` 无 `className`，只有 `keywords`（`dockerfile.dart:9-14`），落到 `keyword`。
- `json` 的 `punctuation` 不在主题里，但 `attr` 在。
- `dart`/`swift`/`scala` 的 `class`/`class` 不在主题里，但 `string`/`keyword` 在。

结论：这 50 个用例应能通过，不会因为主题缺键而假红。这仍属静态推演。

`规范语言集合与样例表一致`（`:88-96`）是集合相等，不是计数比较。

## 二、缩进/列表分类：与解析器语义对照

解析器事实（只读确认）：

- `indentPattern = ^(?:    | {0,3}\t)(.*)$`（`patterns.dart:23`），按制表位计宽。
- `CodeBlockSyntax.canEndBlock` 返回 **false**（`code_block_syntax.dart:16-17`）。
- 因此缩进代码**不能打断段落**，但可以跟在标题、分隔线、围栏之后。

`markdown_indented_highlighting_test.dart` 的 13 条用例覆盖：父子上提、空行续块、制表位、嵌套列表、段落续行、引用、围栏。这些断言用精确颜色过滤（`colored`，`:41-44`），能区分 token。不是计数断言。

上一轮 G1（13 个语言无取色断言）与 G2（缩进代码误判为列表）**已修复**，我核对通过。

### F1（误分类，中）段落后的「缩进 + 列表符号」误判为列表

```
段落
    - 不算列表
```

- 实际：`_startsIndentedCode`（`:171`）因 `blankBefore == false` 返回 false，随后 `_list`（`:178`）命中，`    -` 记为 `listMarker`。
- 解析器：缩进代码不能打断段落，该行是段落续行，不含列表。
- 缺口：`段落紧跟的缩进行不算代码块`（测试 `:157-162`）只用普通文字，没覆盖带列表符号的续行。

同一根因也解释 F2。

### F2（漏高亮，中）空行要求过宽，标题后与围栏后的缩进代码不认

`_startsIndentedCode`（`:225`）要求 `blankBefore`。这比「不能打断段落」严格。

```
# 标题
    代码
```

- 实际：`blankBefore` 取自上一行 `# 标题`，非空，故不判代码。
- 解析器：`CodeBlockSyntax` 直接匹配，是缩进代码块。

同样失败于围栏之后与 Front Matter 之后：

~~~
```
x
```
    代码
~~~

以及：

~~~
---
title: x
---
    代码
~~~

三例都是漏高亮。修复方向：只在上一行属于段落时要求空行，其余放行。

### F3（误分类，中）缩进 ≥4 的引用行误判为引用

`_quote = ^(\s*(?:>\s?)+)`（`:88`）允许任意前导空白。
解析器 `blockquotePattern = ^[ ]{0,3}>[ \t]?.*$`（`patterns.dart:20`）只允许 0 到 3 个空格。

```
段落

    > 引用
```

- 实际：`_quote` 命中，`:158-166` 的代码分支跳过，整行记为 `quote`。
- 解析器：4 空格起是缩进代码块，整行是代码。

影响：代码着色成引用，且 `inIndentedCode` 重置为 false（`:190`）。

### F4（误分类，中）围栏内的引用/围栏组合不识别

围栏行 `_fence`（`:85`）只认行首 0 到 3 个空格，故 `` > ```dart `` 不开围栏。

```
> ```dart
> void main() {}
> ```
```

- 实际：三行都按引用加行内规则处理，围栏内的代码按 Markdown 着色。
- 解析器：引用内的围栏是围栏，内容是代码。

同类：`` \t``` `` 会被 `_fence` 的 `\s{0,3}` 当围栏，解析器 `codeFencePattern` 用 `[ ]{0,3}`
（`patterns.dart:26-29`），`\t` 起头走 `indentPattern`，是缩进代码。

### F5（误分类，低）列表标记用制表符时缩进按字符数算

`_listContentIndent`（`:213-218`）用 `group(1)!.length` 当列宽。
`_indentWidth`（`:196-211`）按制表位折算。两者单位不同。

```
- 父项
	- 子项

       续行
```

- 子项正文缩进实际是第 6 列，登记为 3。
- `_continuesIndentedCode`（`:230-234`）的阈值因此从 10 降到 7。
- 7 空格续行误判为代码，解析器认为它是子项的段落续行。

`空格混杂制表符按制表位计宽`（测试 `:99-107`）只覆盖缩进含制表符，不含标记行含制表符。

### F6（漏高亮，低）未闭合 Front Matter 把全文染成 Front Matter

`inFrontMatter`（`:110`）只判断开头，`:125-133` 没有「找不到结束行就放弃」的分支。

```
---
title: x

# 标题
```

- 实际：整篇都是 `frontMatter`（斜体、弱色）。
- 解析器与 `MarkdownAnalysis.frontMatter`（`md_analysis.dart:107-137`）在缺结束行时返回 null，正文按 Markdown 渲染。

另有一处反向偏差：`text.startsWith('---\n')` 不含 BOM 与行首空格。
`MarkdownAnalysis` 去 BOM 且允许 `  ---`（`trim()` 比较）。

### F7（叠加层，中）重叠的叠加区间只保留一层样式

`overlays.sort` 只按 `start` 排序（`:439`），`emit`（`:414-437`）单调推进 `o`。
第二个区间与第一个重叠的部分会丢弃。

同一区间同时是查找命中与诊断：

- 输入 `[跳](#不存在)`，`setSearchMatches([TextRange(start:4,end:8)], 0)`，诊断落在 4..8。
- 实际：4..8 只拿到一层样式，波浪线或背景色消失。
- 期望：背景色与波浪下划线同时存在。

组合区与诊断重叠同理。`_diagnosticOnlySpans` 更直接：`:528` 的
`if (range.start < cursor) continue` 直接跳过重叠的第二条诊断。

`_mergeOverlay`（`:495-505`）只合并「token 样式 + 一层叠加」，不合并两层叠加。

## 三、测试缺口（可直接落地）

- 无：两条叠加区间重叠的断言。`查找命中与诊断、输入法组合区可以同时存在`（测试 `:426-438`）用的是三个互不相交区间 0..3、4..8、10..12。
- 无：Front Matter 缺结束行的断言。
- 无：标题后、围栏后、Front Matter 后紧跟缩进代码的断言。
- 无：缩进 ≥4 的 `>` 行断言。
- 无：标记行含制表符的嵌套列表断言。
- 无：段落续行「缩进 + 列表符号」的断言（F1）。
- 无：29 个语言断言具体 token 取色。建议至少对 `string`、`keyword`、`comment` 各挑几例断言精确颜色。

## 限制

- 未运行测试。`F1` 到 `F7` 都是按源码推演，可能与现有断言冲突。
- 未评估性能：`_segments` 每次文本变化重扫全篇，缓存键是整串文本（`:105`）。
- 未评估 `re_highlight` 运行时异常，只在静态上确认 29 个语法都已导入注册（`md_code_highlight.dart:1-34`）。
- 未审查预览侧 `_CodeBlock` 的排版与滚动。

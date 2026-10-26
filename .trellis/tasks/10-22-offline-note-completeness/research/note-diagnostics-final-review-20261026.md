# Note 源码诊断最终复核（只读）

日期：2026-10-26。角色：独立源码复核，未改任何产品源码。

## 复核范围与哈希

| 文件 | SHA256 |
| --- | --- |
| `lib/markdown/md_diagnostics.dart` | `b437e5538f62a7b2b94778ee9af1c8cab2a81e96cadf420a5329817f8195f2c6` |
| `test/markdown_diagnostics_test.dart` | `cf991fc80c836abd81ed3872274158584ca4255758a508d7e36ab3700b43ae4a` |

对照的解析器源码：`markdown-7.3.1`（`pubspec.lock` 锁定 `7.3.1`），路径
`<local-machine-path>/Local\Pub\Cache\hosted\pub.dev\markdown-7.3.1\lib\src\`。

未运行 Dart、Flutter、编译器、SDK、构建、设备、原生或 core 命令。
**测试未运行（UNRUN）**。下文所有结论都来自源码与解析器源码对读，不声称任何测试通过。

## 结论

标题语法、UTF-16 区间、CRLF、emoji、非法标题处理都已对齐解析器，可判为正确。

仍有 7 处与真实解析器不一致，集中在**块级遮罩的覆盖范围**上。其中两处会向用户报出
预览里并不存在的问题（误报），两处会漏掉真实问题并按错误原因解释（误报加漏报同源）。

上一份复核（`note-diagnostics-current-20261026.md`）的缺陷 1 与缺陷 2 现已消失：当前源码已修复这两处，本报告撤回这两条线索。
缺陷 2 的修复只覆盖顶层，嵌套场景仍然误报，见 D1。

## 一、已修复，撤回旧线索

### 撤回：带标题的页内链接误报（旧缺陷 1）

旧结论是 `[a](#x "标题")` 会把标题一起当成锚点。当前源码已改为：

- `_inlineLink`（`md_diagnostics.dart:475`）放行一层圆括号。
- `_linkTarget`（`:534`）按 `LinkSyntax` 规则切出目标，`_titleEnd`（`:601`）单独解析标题。

对读 `link_syntax.dart` 的 `_parseInlineBareDestinationLink`、`_parseInlineBracketedLink`
与 `_parseTitle`，逐条一致：

| 规则 | 解析器 | `_linkTarget` / `_titleEnd` | 一致 |
| --- | --- | --- | --- |
| 裸目标遇空白结束 | 停在 space/lf/cr/ff | 停在 0x20/0x09/0x0B/0x0C | 见 D8 |
| 裸目标内成对圆括号保留 | `parenCount` 计数 | `depth` 计数 | 是 |
| 未配对 `)` 结束目标 | `parenCount == 0` 返回 | `depth == 0` 时 break | 是 |
| 反斜杠转义下一字符 | 跳过并保留 | `i += 2` | 是 |
| `<…>` 目标 | `_parseBracketedLink` | `indexOf('>')` | 是 |
| 标题分隔符 | `"` `'` `(` | 同 | 是 |
| 标题必须紧跟空白 | `_moveThroughWhitespace` 后取分隔符 | `i == spaceStart` 返回 null | 是 |
| 标题必须闭合 | 扫描未转义闭合符 | `_titleEnd` 返回 -1 | 是 |
| 标题后不得有其它内容 | 要求 `)` | `j != inner.length` 返回 null | 是 |

非法标题的行为也已正确：标题未闭合（`[a](#missing "未闭合)`）或标题后有多余字符
（`[a](#missing "标题" 多余)`）时，整段不构成链接，`_linkTarget` 返回 null，
不产生诊断。这与解析器「不构成链接」的结论一致，属于正确的少报。

### 撤回：旧诊断把通用 HTML 块内文本当作 Markdown（旧缺陷 2）

当前源码已用真实解析器判定边界：`_computeHtmlMask`（`:182`）按 `BlockParser` 的语法顺序
整篇走一遍，只对 `HtmlBlockSyntax` 命中的行置遮罩（`:226`、`:230`）。`<div>`、`<table>`、
`<details>` 等 type 6 块级标签因此不再误报，`test/markdown_diagnostics_test.dart` 已补
`<div>`、`<table>`、注释、处理指令、CDATA、DOCTYPE 与「块结束后恢复检查」用例。

该遮罩构造的文档是 `md.Document(extensionSet: gitHubWeb, blockSyntaxes: [MathBlockSyntax()])`，
与 `MarkdownParser.parse`（`lib/markdown/md_syntax.dart:8-19`）的块语法选择完全相同。
块语法选择无误，缺陷在遍历深度，见 D1。

## 二、真实缺陷

### D1（高）容器内的 HTML 块不遮罩，误报锚点与引用

输入：

```markdown
- 项目

  <div>
  [a](#missing)
  </div>
```

真实解析器：`UnorderedListSyntax` 为列表项另建子解析器（`list_syntax.dart:265`），
子解析器命中 `HtmlBlockSyntax`，`<div>` 到块尾都是原始 HTML，`[a](#missing)` 不是链接。

当前源码：`_computeHtmlMask` 只在**顶层**选中的语法是 `md.HtmlBlockSyntax` 时置遮罩
（`:226` `final isHtml = chosen is md.HtmlBlockSyntax;`，`:230`）。这一行是列表语法，
`isHtml` 为 false，于是第 3、4 行都不进遮罩。`brokenAnchors`（`:480`）随后扫到
`[a](#missing)`，`_masked` 为 false，`_escaped` 为 false，`#missing` 不在锚点集里，报一条
`broken-anchor`。

预期：无诊断。实际：1 条 `broken-anchor`。

引用块同理，`BlockquoteSyntax.parse` 也是另建子解析器
（`blockquote_syntax.dart` 末段 `BlockParser(childLines, parser.document)`）：

```markdown
> <div>
> [a](#missing)
> </div>
```

影响：与模块头部承诺「原始 HTML 块里的文本一律不参与检查」（`md_diagnostics.dart:4`）冲突。
列表项里贴 HTML 片段是常见写法，旧缺陷 2 的修复没有覆盖这条路径。

### D2（高）引用块内的围栏代码不遮罩，误报锚点

输入：

```markdown
> ```
> [a](#missing)
> ```
```

真实解析器：`BlockquoteSyntax.parseChildLines` 剥掉 `> ` 后交给子解析器，子解析器看到围栏，
三行都是代码。

当前源码：块级遮罩用的是逐行正则 `_fencePattern`（`:306`
`r'^( {0,3})(`{3,}|~{3,})(.*)$'`），行首是 `>`，不匹配，围栏没有建立，三行都不遮罩。
`brokenAnchors` 于是报出 `#missing`。

预期：无诊断。实际：1 条 `broken-anchor`。

同一根因的镜像后果：引用块里**未闭合**的围栏不报 `unclosed-fence`（漏报），方向安全。

### D3（中）反引号信息串含反引号时误报 `unclosed-fence`，并压掉真实链接

输入：

```markdown
```a`b
[x](#missing)
```

真实解析器：`codeFencePattern`（`patterns.dart:26-28`）对反引号围栏要求信息串 `[^`]*`，
`` ```a`b `` 不匹配，所以不是围栏，整段是段落，`[x](#missing)` 是真实的坏链接。

当前源码：`_fencePattern`（`:306`）第三组是 `(.*)`，接受信息串里的反引号，于是把
`` ```a`b `` 当成开围栏。结果是两个错误同时出现：

- 遮罩盖住第 2 行，压掉真实的 `broken-anchor`（过度抑制）。
- 文档结束仍未闭栏，`_unclosedFenceLines` 记下第 1 行，报 `unclosed-fence`，并提示
  「后面的内容都会被当成代码」。而预览里根本没有代码块。

预期：1 条 `broken-anchor`。实际：1 条 `unclosed-fence`。

对照：闭合围栏一侧是正确的。`_computeBlockMask` 要求 `marker == trimmed.trim()`，
`` ```extra `` 因而不算闭合，与 `FencedCodeBlockSyntax.parseChildLines` 的 `!closingFence.hasInfo`
一致。

### D4（中）诊断把不能起始块的引用定义当成定义

输入（注意没有空行）：

```markdown
段落
[def]: #nope
```

真实解析器：`LinkReferenceDefinitionSyntax.canEndBlock => false`
（`link_reference_definition_syntax.dart:16`），而 `interruptedBy` 只接受
`canParse && canEndBlock`（`block_syntax.dart:41-47`）。因此该行不能打断段落，
两行是同一个段落，`[def]: #nope` 是普通文字，既不是定义也不是链接。

当前源码：`_definition`（`:478`）是纯逐行正则，不要求块边界。于是：

- `brokenAnchors`（`:506`）把它当定义行，取出 `#nope`，报 `broken-anchor`（误报）。
- `_collectDefinitions`（`:645`）登记标签 `def`，后续 `[x][def]` 反而不报（漏报）。

预期：无诊断。实际：1 条 `broken-anchor`。

### D5（中）跨行引用定义不收，误报「引用未定义」

输入：

```markdown
[a]:
  https://example.com

[x][a]
```

真实解析器：`LinkReferenceDefinitionSyntax.parse` 把行收集到块尾再连成一段
（`e.content.join('\n')`），`LinkParser._parseDestination` 用
`moveThroughWhitespace(multiLine: true)` 跳过换行，因此目标落在第二行也是合法定义。

当前源码：`_collectDefinitions`（`:645`）用 `_definition` 的第四组，且要求
`match.group(2)!.trim().isEmpty` 时 `continue`。第一行 `[a]:` 的目标为空，标签 `a`
没有登记，`undefinedReferences` 随后报 `[x][a]` 引用未定义。

预期：无诊断。实际：1 条 `undefined-reference`。

把目标换行书写是长 URL 的常见做法（折叠定义）。

### D6（低）标签大小写归一与解析器不同

`_normalizeLabel`（`:640`）用 `toLowerCase()`；解析器用 `caseFoldingMap`
（`util.dart:29-38`）。二者对 ASCII 一致，对少数非 ASCII 字符不同。

输入：

```markdown
[straße]: https://e.com

[x][STRASSE]
```

真实解析器把 `ß` 折叠成 `ss`，引用可解析；当前源码里定义是 `straße`、引用是 `strasse`，
不相等，报 `undefined-reference`（误报）。

### D7（低）`$$` 数学块不在块级遮罩里

输入：

```markdown
$$
[a](#missing)
$$
```

真实解析器：`MathBlockSyntax` 排在 `blockSyntaxes` 首位（`md_syntax.dart:8-19`），
从 `$$` 消费到闭合 `$$`，内容是公式文本，不是链接。

当前源码：块级遮罩只认 Front Matter、围栏与缩进代码（`_computeBlockMask`）。
`_htmlMask` 只覆盖 `HtmlBlockSyntax`，不覆盖数学块。三行都不遮罩，
`brokenAnchors` 报出 `#missing`（误报）。

### D8（低）裸目标里的制表符与纵向制表符

`_isLinkSpace`（`:626`）把 0x09 与 0x0B 当空白；解析器
`_parseInlineBareDestinationLink` 的 switch 只对 space/lf/cr/ff 结束目标，
制表符属于目标本身。

输入 `[a](#x<TAB>y)` 且文档里有标题 `x`：解析器得到的目标是含制表符的串，指向不存在的
锚点；当前源码在制表符处切开，把 `y` 当标题候选，`_linkTarget` 返回 null，不报（漏报）。
方向安全，不产生误报。

## 三、复核为正确的部分

- **UTF-16 区间**。`_make`（`:396` 起）用 `lines[start]` 的原始偏移与行内下标相加，
  全程按 UTF-16 单元计数。emoji 占两个单元，中文占一个，正则下标与列号同源，因此
  `finding.column` 与编辑器选区可直接对齐。用例
  「CRLF 与 emoji 下…列 5」与手算一致：第 3 行 `[a](#缺失…` 的 `#` 在下标 4。
- **CRLF**。`MarkdownAnalysis.lines` 逐行剥掉行尾 `\r` 但保留原始偏移，所以区间不含 `\r`，
  且同一文档的 LF 与 CRLF 版本偏移只差换行符数目。已有用例断言。
- **偏移算式**。行内链接用 `base + match.start + label.length + 3 + target.start`
  （`[` + 标签 + `]` + `(` 共 3 个字符外加标签），定义行用
  `def.start + (group0.length - rest.length) + target.start`，两处都验证正确，
  区间只覆盖目标本身，不含标题与尖括号。
- **HTML 块的结束条件**。注释、处理指令、CDATA、DOCTYPE 与 type 1 由
  `HtmlBlockSyntax._endConditions` 决定，诊断侧不手写规则，与预览一致。
- **围栏先于 HTML**。围栏里的 `<pre>`、`<div>` 不会开遮罩，因为整篇走真实
  `BlockParser` 时围栏语法先消费这些行。用例已覆盖。
- **缩进代码的启发式没有过度抑制**。`_computeBlockMask` 要求
  `previousBlank || previousIndented` 才进入缩进代码，因此
  `段落` 后紧跟 4 空格缩进的 `[x](#missing)` 仍会报（解析器也确实是段落续行，链接有效）。
  而 `- 项目` + 空行 + 6 空格缩进的行按解析器是列表项内的缩进代码，诊断选择不报，
  用例与解析器结论一致。
- **未闭合围栏里的其它问题不重复报**。围栏遮罩先于行内扫描，用例断言只有一条
  `unclosed-fence`。
- **重复标题的放弃条件**。大纲与解析器顶层标题数不一致时整类放弃（`:708` 起），
  这是保守正确的选择。

## 四、测试覆盖缺口

按源码阅读，以下缺口存在：

- D1：没有任何「容器内 HTML 块」用例。现有 HTML 用例全是顶层 `<div>`、`<pre>`、`<table>`。
- D2：没有「引用块内围栏」用例。
- D3：没有信息串含反引号的开围栏用例。
- D4：没有「定义行紧跟段落且无空行」用例。
- D5：没有跨行定义用例。
- D6：标签归一用例只覆盖 ASCII（`[My  Label]` / `[my label]`）。
- D7：没有 `$$` 块用例，尽管 `MathBlockSyntax` 是预览的一部分。

`MarkdownDiagnostics.analyze(markdownCheatSheet)` 与 `newNoteTemplate` 的回归用例有价值，
但它只证明这两份固定文档没有误报，不能覆盖上述结构。

性能用例只构造行内链接、没有行内代码区间，因此没有覆盖 `_inInlineCode`（`:364` 起）
对每条链接线性扫描全部行内代码区间的 O(链接数 × 行内代码数) 行为。这是复杂度风险，
不是正确性缺陷。

## 五、最小修复建议（供实现者参考，本次不改）

1. D1：遮罩改为按解析器实际消费的块树递归。可行做法是在 `_computeHtmlMask` 里于容器语法
   处进入子解析器并同样置遮罩，或直接用 `Document.parse` 得到的节点树定位 HTML 块所在行区间。
2. D2、D7：块级遮罩不要用手写正则。改为「先跑一遍真实 `BlockParser`，把
   `FencedCodeBlockSyntax`、`CodeBlockSyntax`、`HtmlBlockSyntax`、`MathBlockSyntax`
   命中的行区间统一置遮罩」。这样 D1、D2、D3、D7 一起消失，且只需一处与解析器对齐。
3. D3（若保留手写围栏）：开围栏判据补上「反引号围栏的信息串不得含反引号」，
   与 `codeFencePattern` 的 `[^`]*` 一致。
4. D4：`_definition` 只在前一行是空行或行首时才当定义，模拟块的起始条件。
5. D5：定义收集改为按块收集，允许目标落在后续行，与 `LinkParser` 的
   `multiLine: true` 一致。
6. D6：用解析器的 `normalizeLinkLabel`（`package:markdown` 未导出时，按
   `caseFoldingMap` 语义实现），不要用 `toLowerCase()`。
7. 每个修复各补一条最小用例，输入即上文 D1 至 D7 的示例。

## 六、边界说明

- 本报告只读 `lib/markdown/md_diagnostics.dart`、`test/markdown_diagnostics_test.dart`
  与 `markdown-7.3.1` 解析器源码，未追踪 Problems 面板与高亮控制器的运行期行为
  （那些属于上一份复核的正向结论，本次未复验）。
- 未运行测试，因此无法确认现有用例是否全部通过，也无法确认修复建议是否引入回归。
- `_inlineLink` 的内层分组不允许两级圆括号与换行，因此
  `[a](#x((y)))` 这类真实链接，诊断不予检查。这是设计上的少报，与「宁缺勿错」一致，
  不计为缺陷。

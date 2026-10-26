# Note diagnostics: classification correction of the historical final review

Date: 2026-10-26. Role: independent read-only review. Report only.
No product source, test, or historical report was modified.
No Dart / Flutter / compiler / SDK / build / device / native / core command was run.
**Tests UNRUN.** Every statement below is static source reading.

Purpose: correct the provenance claims in
`research/note-diagnostics-final-review-20261026.md` (D1-D8), using the committed
baseline instead of inference, and replace one invalid reproduction.

## 1. Sources and hashes

Working tree under review:

| File | Bytes | SHA256 |
| --- | --- | --- |
| `lib/markdown/md_diagnostics.dart` (revision reviewed, A) | 27011 | `b437e5538f62a7b2b94778ee9af1c8cab2a81e96cadf420a5329817f8195f2c6` |
| `test/markdown_diagnostics_test.dart` (revision reviewed, A) | 33784 | `cf991fc80c836abd81ed3872274158584ca4255758a508d7e36ab3700b43ae4a` |
| `lib/markdown/md_diagnostics.dart` (mid-review snapshot, B) | 30779 | `6a49634f24f595ac3988774f168e6603188bd56c3b4a4acb4d3d71f97574d9f9` |
| `test/markdown_diagnostics_test.dart` (mid-review snapshot, B) | 37765 | `b854825f076440629682992afd7dda039fffb4b3c972f25467b89391162fa43e` |
| `lib/markdown/md_diagnostics.dart` (observed later, B') | 30795 | `37e7776894490e6245764853259fe3f427010459e07afaebc0596e3502ff79d2` |

Sections 3 to 6 describe revision A, which is what I read for the eight findings.
Revision B landed concurrently while this report was being written, and the file
changed again during the final proofread. `note_nested_html_repair` is still editing
it. No hash above should be read as the final state of the repair. Section 8 records
what changed and which verdicts that affects.

Baseline used for provenance (`git show HEAD:lib/markdown/md_diagnostics.dart`,
commit `a750915`, the only commit that ever touched this file):

| File | Bytes | SHA256 |
| --- | --- | --- |
| `lib/markdown/md_diagnostics.dart` @ HEAD | 21024 | `cf29de74d34db7c1aa1dee1d864b8d1741e3cfda7c903f8aed35819f3ef317c4` |

Historical report being corrected (not modified):

| File | Bytes | SHA256 |
| --- | --- | --- |
| `research/note-diagnostics-final-review-20261026.md` | 14748 | `6f90921c4f743a8a789a58fb8e80941ab620a71932d55a1af0c2aef76e3fb50d` |

Parser sources read (pub cache, `markdown-7.3.1`, pinned by `pubspec.lock`):

| File | SHA256 |
| --- | --- |
| `lib/src/patterns.dart` | `1eb43b0ef4c7210d759437f0d69681323aa24f17bcd59bf97c13dd4b794ff3ef` |
| `lib/src/util.dart` | `f6fb2cd2e620b2c290a2e2a73a0b5fd94b9ad5aaa3d50bb918b04a95dc0ea012` |
| `lib/src/assets/case_folding.dart` | `da951871be2c69f34076ef7532765fa4c3fa9db7df8cb668d5e5008c60133dc5` |
| `lib/src/block_syntaxes/list_syntax.dart` | `9a378587c558fd105b3fb4263389b363077f0ffe4545b252ad56ebc9cb9c4b4b` |
| `lib/src/block_syntaxes/blockquote_syntax.dart` | `60a5fcc998169bf07fef03cf0ab9df32b5b0cbfe934c26c1c94932c467187cea` |
| `lib/src/block_syntaxes/link_reference_definition_syntax.dart` | `f5a7ba7a4cd3b07871f79f8a438d8edcf3e68e494f00141b77136f1ac96a7749` |

## 2. Provenance verdict

"Baseline" means the defect already exists at HEAD. "New" means the current
working tree introduced it. Provenance was decided by reading both versions of the
two masking paths, not by assumption.

| ID | Valid defect | Provenance | Correction to the historical report |
| --- | --- | --- | --- |
| D1a | yes, false positive | **baseline** | Historical text implies the repair merely "did not cover" it. HEAD also fails: its raw-HTML branch matched only `pre|code|script|style`. |
| D1b | yes, false positive | **new regression** | Not listed historically. Container `pre|script|style` masking is lost. |
| D2 | yes, false positive | baseline | Confirmed. |
| D3 | yes, wrong code plus suppressed real finding | baseline | Confirmed. |
| D4 | yes, false positive plus false negative | baseline | Confirmed. Fix guidance is wrong, see §5. |
| D5 | yes, false positive | baseline | Confirmed. |
| D6 | yes, false positive | baseline | **Historical repro is invalid.** Replacement repro in §4.6. |
| D7 | yes, false positive | baseline | Confirmed. |
| D8 | yes, false negative | **new, conservative** | Correct as written, provenance now stated. |

Status in revision B: D1a and D1b are closed by a concurrent repair, described in
§8. D2 to D8 are unchanged in B and in the later snapshot I re-checked. Their anchor
lines are stable: `_fencePattern` group 3 is still `(.*)` (B:441), `_definition` is
unchanged (B:613), `_normalizeLabel` still calls `toLowerCase()` (B:775-776),
`_isLinkSpace` is unchanged (B:761), and the observer walk masks only
`HtmlBlockSyntax` children, so container fences and math blocks stay unmasked.

Baseline evidence, per item:

- D1a: HEAD masked raw HTML through an unanchored `rawOpen` regex
  (`<(?<tag>pre|code|script|style)\b`, HEAD:221). `div` is absent from that
  alternation, so `<div>` was never masked at HEAD.
- D2: HEAD fence detection is the same line-start pattern `_fencePattern`
  (HEAD:243, working tree:269). A line starting with `>` never opens a fence in
  either version.
- D3: `_fencePattern` group 3 is `(.*)` in both versions (HEAD:243, working tree:269).
- D4: `_definition` is byte-identical in both versions (HEAD:412, working tree:478).
  HEAD's definition branch also had no block-boundary test (HEAD:438-451).
- D5: `_collectDefinitions` skips empty destinations in both versions
  (HEAD:481, working tree:653).
- D6: `_normalizeLabel` is byte-identical in both versions (HEAD:468-469,
  working tree:640-641), both `toLowerCase()`.
- D7: neither version mentions math blocks. `MathBlockSyntax` is absent from both
  `_computeBlockMask` implementations.
- D8: HEAD had no `_linkTarget` / `_isLinkSpace`. It used
  `def.group(2)!.trim().split(RegExp(r'\s+')).first` (HEAD:440). The tab/VT
  divergence therefore cannot predate the working tree.

## 3. D1 corrected: two different defects

### D1a (baseline) type-6 container HTML is not masked

Input:

```
- 项目

  <div>
  [a](#missing)
  </div>
```

- Parser: `ListSyntax.parse` consumes the item body and re-parses it with a child
  parser (`list_syntax.dart:265`). That child parser selects `HtmlBlockSyntax`, so
  the `<div>` block is raw HTML and `[a](#missing)` is not a link.
- Working tree: `_computeHtmlMask` (line 182) walks only the top-level parser. The
  list syntax consumes lines 0-4, so the walk never offers `  <div>` to
  `HtmlBlockSyntax`. `_htmlMask` stays false. `brokenAnchors` reports
  `broken-anchor`.
- Expected: no diagnostics. Actual: 1 `broken-anchor`.
- Baseline: same failure, because HEAD's branch had no `div` alternative.

Blockquote variant behaves the same way. The child parser is created at
`blockquote_syntax.dart:90`.

Limit: the false positive needs container content indent below 4. At 4 or more
leading spaces `_computeBlockMask` treats the line as indented code
(`_isIndented(line, 4)`, working tree:259) and masks it by accident, which hides
the defect rather than fixing it.

### D1b (new regression) container `pre|script|style` masking is lost

Input:

```
> <pre>
> [a](#missing)
> </pre>
```

- Parser: `blockquote_syntax.dart:90` re-parses the stripped lines with a child
  parser, which selects `HtmlBlockSyntax` for `<pre>` (type 1). All three lines are
  raw HTML.
- HEAD: the unanchored `rawOpen` regex matched `<pre` at offset 2, masked the line,
  set `inRawHtmlPre`, and masked until `</pre\s*>`. All three lines were masked, so
  the link was not reported. This matched the parser.
- Working tree: `htmlBlockPattern` is anchored with `^ {0,3}`
  (`patterns.dart:99`), so `> <pre>` does not match. `last < 0` makes
  `_computeHtmlMask` return early. Nothing is masked, and `broken-anchors` reports
  `#missing`.
- Expected: no diagnostics. Actual: 1 `broken-anchor`.

Scope of the regression, stated precisely:

- Affected tags: `pre`, `script`, `style` (type 1, `patterns.dart:101`), and `code`
  in type-7 shapes, because `namedTagDefinition` (`patterns.dart:66`) matches any
  tag name and a lone `<code>` line is therefore a real HTML block.
- Not affected: `textarea`. HEAD never covered it either, so that remains a
  baseline gap.
- The removal also *fixed* a baseline over-suppression: HEAD masked any line
  containing `<code`, including inline `<code>` inside a paragraph, where links are
  real Markdown. The working tree correctly stops masking those. So the change is a
  regression for containers and a fix for inline `<code>`, not a pure regression.

The worker `note_nested_html_repair` is repairing this. This report does not judge
the in-flight repair.

## 4. Findings that remain valid

### 4.1 D2 (baseline) container fence is not masked

Input:

```
> ```
> [a](#missing)
> ```
```

- Parser: the blockquote child parser selects `FencedCodeBlockSyntax`. All three
  lines are code.
- Working tree: `_fencePattern` requires the marker at line start
  (working tree:269), so the fence never opens. `_htmlMask` is empty for this input.
- Expected: no diagnostics. Actual: 1 `broken-anchor`.
- Mirror direction: an unclosed fence inside a blockquote produces no
  `unclosed-fence`. That is a false negative and therefore safe.

### 4.2 D3 (baseline) backtick info string containing a backtick

Input:

```
```a`b
[x](#missing)
```

- Parser: `codeFencePattern` requires `(?<backtickInfo>[^`]*)` (`patterns.dart:26-28`),
  so this line is not a fence. Both lines form one paragraph and
  `[x](#missing)` is a real broken link.
- Working tree: `_fencePattern` group 3 is `(.*)`, so the line opens a fence. Two
  errors follow. Line 2 is masked, which suppresses the real `broken-anchor`. At end
  of input `fence != null`, so `_unclosedFenceLines` records line 0 and
  `unclosedFences()` (line 552) reports `unclosed-fence`.
- Expected: 1 `broken-anchor`. Actual: 1 `unclosed-fence`, with a message claiming
  the rest of the document is code, which the preview does not show.
- Closing-fence handling is correct in the working tree and needs no change.

### 4.3 D4 (baseline) a definition that cannot start a block

Input (no blank line):

```
段落
[def]: #nope
```

- Parser: `LinkReferenceDefinitionSyntax.canEndBlock` returns `false`
  (`link_reference_definition_syntax.dart:19`), and `interruptedBy` accepts only
  `canParse && canEndBlock` (`block_syntax.dart:41-47`). The line cannot interrupt
  the paragraph, so both lines are one paragraph and `[def]: #nope` is plain text.
- Working tree: `_definition` (line 478) is a per-line regex with no block-boundary
  test. `brokenAnchors` (line 509) reports `broken-anchor` for `#nope`, and
  `_collectDefinitions` (line 653) registers `def`, which suppresses a later
  `[x][def]`.
- Expected: no diagnostics. Actual: 1 `broken-anchor`, plus one suppressed
  `undefined-reference` if `[x][def]` appears later.

### 4.4 D5 (baseline) folded definition target on the next line

Input:

```
[a]:
  https://example.com

[x][a]
```

- Parser: `LinkReferenceDefinitionSyntax.parse` joins the collected lines
  (`link_reference_definition_syntax.dart:41`) and `LinkParser._parseDestination`
  calls `moveThroughWhitespace(multiLine: true)` (`link_parser.dart:145-146`), so a
  destination on the following line is valid.
- Working tree: `_collectDefinitions` skips the label when the destination is empty
  (line 653), so `a` is not registered and `undefinedReferences` reports `[x][a]`.
- Expected: no diagnostics. Actual: 1 `undefined-reference`.

### 4.5 D6 (baseline) label folding differs, historical repro invalid

The historical reproduction was:

```
[straße]: https://e.com

[x][STRASSE]
```

That input does **not** demonstrate a defect against `markdown-7.3.1`.
`normalizeLinkLabel` (`util.dart:29-38`) does not lowercase. It trims, collapses
whitespace, then applies `caseFoldingMap` per character. That map contains no entry
for `ß` (U+00DF), and does contain ASCII uppercase entries. So the parser folds the
definition label to `straße` and the reference label to `strasse`. They differ, the
reference is unresolved, and the parser also treats `[x][STRASSE]` as plain text.
The diagnostic reports `undefined-reference`, which agrees with the parser.
No defect is shown.

Replacement reproduction, valid for the installed version:

```
[ẞ]: /local

[x][ss]
```

- `caseFoldingMap` contains `"ẞ": "ss"` (`case_folding.dart`, U+1E9E), a multi-character
  folding. The parser folds the definition label to `ss`, folds `[x][ss]` to `ss`,
  and resolves the reference.
- `_normalizeLabel` (line 640) applies `toLowerCase()` instead. It maps U+1E9E to
  U+00DF (`ß`), so the definition registers as `ß` while the reference is `ss`.
  `_definitions.contains('ss')` is false and `undefined-reference` is reported.
- Expected: no diagnostics. Actual: 1 `undefined-reference`.

Second independent instance, not dependent on the sharp s: `caseFoldingMap` contains
`"ᾈ": "ἀι"` (U+1F88, two characters), while `toLowerCase()` yields the single
character U+1F80. Definition `[ᾈ]: /x` plus reference `[y][ἀι]` therefore diverges
the same way.

Defect class: any label whose case folding expands to more than one character.
The class is baseline. Only the historical reproduction was wrong.

### 4.6 D7 (baseline) math block is not masked

Input:

```
$$
[a](#missing)
$$
```

- Parser: `MathBlockSyntax` is first in `blockSyntaxes` (`lib/markdown/md_syntax.dart:8-19`)
  and consumes through the closing `$$`. The content is formula text.
- Working tree: `_computeBlockMask` covers front matter, fences, and indented code
  only. `_computeHtmlMask` masks only lines consumed by `md.HtmlBlockSyntax`, and the
  math syntax is a different class, so no line is masked.
- Expected: no diagnostics. Actual: 1 `broken-anchor`.

### 4.7 D8 (new, conservative) tab and vertical tab in a bare destination

- `_isLinkSpace` (line 626) treats 0x09 and 0x0B as whitespace.
  `_parseInlineBareDestinationLink` ends the destination only on space, LF, CR, and
  FF, so a tab or vertical tab belongs to the destination.
- Input: a link whose bare destination is `#x`, then a tab, then `y`, in a document
  that has a heading producing anchor `x`. The parser's destination is the
  tab-containing string and points at no anchor. The working tree stops at the tab,
  finds `y` where a title would have to start, and returns `null`, so nothing is
  reported.
- Direction: false negative only. No user-visible false positive. This matches the
  module's under-report bias.
- Provenance: new, introduced by the `_linkTarget` rewrite. The baseline had no such
  path.

## 5. D4 fix guidance corrected: block boundaries, not a blank-line test

The historical report proposed: treat a line as a definition only when the previous
line is blank or the line is at document start. That rule is wrong in both
directions and would add a new false positive.

Counterexample to the blank-line rule:

```
# 标题
[def]: /url

[x][def]
```

- Parser: the heading ends its block. `LinkReferenceDefinitionSyntax` is then
  selected for `[def]: /url` even though the previous line is not blank. The
  definition is valid and `[x][def]` resolves. Expected: no diagnostics.
- Blank-line rule: the previous line is `# 标题`, not blank, so `[def]: /url` would
  not be treated as a definition, `def` would not be registered, and
  `[x][def]` would be reported as `undefined-reference`. That is a new false
  positive on valid input.

The same failure occurs after a thematic break, a closing fence, a blockquote, and
inside a list item.

Correct rule, in parser terms: a definition line counts only when the parser selects
`LinkReferenceDefinitionSyntax` for it as a block start. That is exactly what
`canEndBlock => false` plus `interruptedBy` implement. The cheapest faithful
implementation is the same lockstep `BlockParser` walk that `_computeHtmlMask`
already performs: mask or accept a definition only for lines consumed by
`LinkReferenceDefinitionSyntax`, and let `LinkParser.parseDefinition()` validate the
definition. That also resolves D5 by construction, because `LinkParser` handles the
multi-line destination and the title.

Note that `linkReferenceDefinitionPattern` is only `^[ ]{0,3}\[`
(`patterns.dart:146`), so `canParse` alone is far weaker than the working tree's
`_definition` regex. Validation must come from `LinkParser`, not from the pattern.

## 6. Precise limits

- Tests are unrun. All eight verdicts are static. D1a, D1b, D2, D3, D4, D5, D7 are
  expected-false-positive claims. D8 is an expected-false-negative claim.
- D6 depends on one runtime step I could not execute: `String.toLowerCase()` mapping
  U+1E9E to U+00DF and U+1F88 to U+1F80. Those are the Unicode simple lowercase
  mappings Dart documents, but they were not executed here. The defect class does not
  depend on that step: any `caseFoldingMap` entry whose value has two or more
  characters diverges from a single-character lowercase mapping.
- D1a was checked against a list container at content indent 2. At indent 4 or more
  the indented-code heuristic masks the line and the false positive disappears, which
  is an accident of the heuristic, not correct behaviour.
- D1b was checked for a blockquote container. A list container with a type-1 tag at
  content indent 2 fails the same way. At indent 4 or more it is masked as indented
  code instead.
- D2, D3, D4, D5, D7, D8 were each derived from one minimal input. No claim is made
  about every combination of container depth.
- Nested containers, lazy continuation lines, and tab-based list indentation were not
  traced.
- `brokenAnchors`, `undefinedReferences`, `unclosedFences`, and `duplicateHeadings`
  were read in the working tree. The Problems panel, the highlight controller, and
  the export path were not re-examined.
- The in-flight `note_nested_html_repair` work is not evaluated. Hashes above pin the
  tree this report describes. A later edit invalidates them.

## 7. Test coverage note

The historical report's coverage-gap list stays accurate for D2 through D8.

In revision A there was no test for container HTML at all, so neither D1a nor D1b
could be detected by the suite. Every HTML test used a top-level block. That is the
coverage gap that allowed the D1b regression to land.

Suggested minimal inputs, one per finding, are the eight code blocks in §3 and §4.
They are already minimal and each has a single expected diagnostic set. All eight
are still absent from the suite in revision B, except the D1a and D1b shapes.

## 8. Revision drift: the concurrent repair in revision B

While this report was being written, `note_nested_html_repair` replaced the masking
walk. Revision A walked only the top-level parser and read `parser.current` after
`parse`. Revision B subclasses the syntaxes so they report the original lines they
consume, including inside containers. The repair was still being edited at the time
of writing, so the verdicts below are provisional and apply to snapshot B.

The mechanism, read from B:150-310:

- `_source` maps each `md.Line` to its original index, keyed by identity.
- `_SourceHtmlBlockSyntax.parseChildLines` reports the lines an HTML block consumed,
  then `htmlLines` masks their origins.
- `_SourceBlockquoteSyntax.parseChildLines` maps stripped quote children back to the
  original lines by position, guarded by a length equality test (B:217).
- `_SourceListSyntax.parse` wraps each list in a frame, and `_ObserveHtmlLines`
  reconciles a child parser's lines against the frame with `endsWith` matching
  (B:180-198). A mismatch sets `failed`, which abandons the frame instead of
  borrowing lines from a later item.
- `canParse` on the observer always returns false, so the syntax order and the parse
  result are unchanged.

Assessment against D1a and D1b:

- D1a: the list frame maps the item's dedented `<div>` block back to source lines 2
  to 4, so those lines are masked and `[a](#missing)` is no longer reported. Read as
  closed.
- D1b: the blockquote maps the stripped children back by position, so `> <pre>` and
  its body are masked. Read as closed, and this restores the pre-regression
  behaviour without restoring HEAD's over-suppression of inline `<code>`.
- Residual risk, stated honestly: the list reconciliation is a suffix match, not an
  identity match. Where dedented content of two items shares a suffix, the walk can
  pick the wrong origin. The `failed` guard converts that into a missed mask, which
  is a conservative false positive, not a wrong mask. That failure mode is bounded
  and acceptable under the module's under-report bias.
- Neither claim is executed. Tests for these shapes exist in revision B (`引用内的
  HTML 只遮罩块内文本`, `列表内的 HTML 保留块前后的诊断`, `列表和引用嵌套时仍映射到原行`,
  `空列表项和代码项不抢占后续 HTML 的来源`, `未知容器不借用下一列表项的来源`), and they
  are UNRUN here.

Still open in revision B: D2, D3, D4, D5, D6, D7, D8. None of them is touched by the
observer design, because fences, definitions, and labels are still handled by the
hand-rolled paths identified above.

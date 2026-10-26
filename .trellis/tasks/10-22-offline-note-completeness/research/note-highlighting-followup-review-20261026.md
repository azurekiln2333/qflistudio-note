# Highlighting follow-up review (20261026)

Scope: independent source review of the highlighting follow-up that Pi4 owns. I read source and diff only. I edited no highlight file. I ran no Dart, Flutter, SDK, compiler, build, device, core, or commit command. All tests are UNRUN.

## 1. Reviewed snapshot

| File | Bytes | SHA256 (restored, final disposition) |
| --- | --- | --- |
| `lib/markdown/md_highlight_controller.dart` | 22680 | `5db8c85f5b94d6a48abd342e4b1dc359760bce646b0ca9d259e4d720640389cc` |
| `test/markdown_highlighting_test.dart` | 6680 | `9aa7bc5dcb53e6b6837a04b33ed01df231c2b6180869169243195115f03b871f` |
| `test/markdown_indented_highlighting_test.dart` | 13557 | `b1b200f3cdf34c9632b59ea7d9dee15c94b99c90ce78f95adb3dbd4d5730991b` |

These are Pi4's restored bytes. The source and the indented test equal the revision-1 candidate I reviewed at the start of this thread, and the grammar file never changed. Verified directly on the restored bytes: `_listContentIndent` is back to `list.group(1)!.length` and `list.group(2)!.length`, `_sourceAt` uses the inline `final next = width + 4 - (width % 4);` at line 232, `_tabStop` and `_widthFrom` leave no residue, and the indented test holds 28 `testWidgets` cases with the three tab-padding tests removed.

Timeline, all observed by hashing the files:

- Revision 1: source `5db8c85f…`, indented test `b1b200f3…`, mtimes 11:33:15 and 11:34:00. Reviewed first.
- Revision 2, retired: source `2a84639b…`, indented test `0735073c…`, mtimes 12:49:00 and 12:51:29. I reviewed those bytes at root's request; section 3 records what happened to them.
- Restored: the table above, mtimes 13:06:31 and 13:06:58, after root withdrew the visual-column instruction.

This is the final disposition snapshot for a source-only review. Root retired the speculative helper and its tests, and `note-highlighting-padding-disposition-20261026.md` holds the decision, the parser oracle, and the restored hashes. The pending question from my earlier revisions is now closed, so nothing in this report is still waiting on a semantics ruling. Tests remain UNRUN.

Baseline for regression judgement: the working tree against `HEAD` (`git diff -- lib/markdown/md_highlight_controller.dart`), which shows Pi4's change set directly.

## 2. Verdict on the reported defect

The root case is fixed. Input `12345. a\n\t\t> q\n`, as pinned by the new test at `markdown_indented_highlighting_test.dart:264`.

Trace: the list marker `12345.` plus one space yields a content indent of 7 columns. The second line has two tabs, so its visual indent is 8. `_sourceAt(line, 7)` consumes the first tab to column 4 and stops inside the second tab, returning `index = 2` and `pad = 1`. `_quoteProbe` prepends one virtual space, so the probe is `' > q'`, which matches ` {0,3}>[ \t]?`. The quote span is `quote.end - pad = 3 - 1 = 2` real characters from index 2, giving the source range `(2, 4)`, which is exactly `> `.

I verified the tab math around that path:

- A straddling tab returns the index of the first real character after the tab, and `pad` is the leftover width of that tab. Both are correct for tab stops of four.
- `_sourceAt` cannot return `index > line.length`, so `_quoteProbe`'s `substring` cannot throw.
- The span cannot go negative, because a match must contain `>` at or after the virtual padding.
- Container-in-a-tab and tab-in-container-stops are mutually consistent, because `_indentWidth` and `_sourceAt` both expand from the line start.

## 3. Marker padding: resolved, and my earlier claim is superseded

My earlier revisions argued that `_listContentIndent` was wrong because it used character counts where visual columns were required, and I offered `- \ta\n       > q\n` as a case whose correct output was a quote. That reading is settled and it was false. Root retired the visual-column helper and its three tests, and Pi4 restored the character-based candidate byte for byte.

### 3.1 The decision

`note-highlighting-padding-disposition-20261026.md` records it: the visual-column change to `_listContentIndent` was a regression rather than a fix. `_tabStop` and `_widthFrom` were removed, `_listContentIndent` returned to `group(1)!.length` and `group(2)!.length`, `_sourceAt` returned to its inline tab-stop expression, and the three tab-padding tests were deleted. I confirmed each of those points on the restored bytes rather than taking them from the disposition text.

### 3.2 Why the character form is correct

`TextParser.moveThroughWhitespace()` returns a character count, so `ListSyntax.parse` derives its dedent amount from characters. `precedingWhitespaces += digits.length + 2` credits the first whitespace after the marker as one column even when that whitespace is a tab, which is why the padding amount is character-based.

I re-derived the parser arithmetic and compared it with the restored helper:

| List line | Helper (`group(1).length + group(2).length`) | Parser `indent` |
| --- | --- | --- |
| `- \ta` | 3 | 3 |
| `12345.\ta` | 7 | 7 |
| `- \t\ta` | 4 | 4 |
| `-\t\ta` | 3 | 3 |
| `1.\t\ta` | 4 | 4 |
| `    - b` | 6 | 6 |

The retired column helper returned 4, 8, 2, 2 and 3 for the first five rows, which matched neither the parser nor the pre-existing behaviour. That is the regression the disposition retired.

### 3.3 The four disputed inputs, by parser oracle

The disposition records these verdicts, and each matches the parse path I traced for it:

| Input | Oracle result |
| --- | --- |
| A `- \ta\n       > q\n` | two indented code lines, no quote |
| B `12345.\ta\n           > q\n` | lazy paragraph continuation, no quote |
| C `- \t\ta\n      > q\n` | first line code, then a nested quote |
| D `- \t\ta\n  > q\n` | top-level quote |

For A the first child keeps its leading tab and `indentPattern` matches it, so the item is indented code, and the seven-space successor dedents to four columns, which is still code. For B the first child is the paragraph text `a`, and the successor dedents to a four-space code candidate, but `CodeBlockSyntax.canEndBlock` is false, so it cannot interrupt the open paragraph and becomes a lazy continuation. For C and D the first child is `'\t\ta'`, also code, and the successor dedents to two columns, which lands inside the 0-3 window; C stays inside the item and D dedents past the item indent, so the list ends.

The retired helper produced a quote for A and B, where the parser produces none, and produced prose for C, where the parser produces a nested quote. That is the failure the oracle settled.

One consequence is recorded as a baseline limit rather than open work, and I am not adding anything here beyond reconciling it: the item content of `- \ta` is indented code in the parser, while the highlighter's indented-code entry point needs `_indentWidth(line) >= 4` and the list line starts at column 0, so the content after the marker is never considered for indented code.

### 3.4 Preserved and still proven: the `_sourceAt` column-to-index fix

The root-reported crash was visual columns used as substring indices. That fix is separate from the padding dispute and remains proven.

`_sourceAt(line, column)` converts a container column into a source index and a `pad` count. A tab that straddles the container column returns the index of the next real character, with the tab's leftover width as `pad`, and `_quoteProbe` prepends that many virtual spaces. The result cannot pass `line.length`, and the quote span `quote.end - quoteAt.pad` cannot go negative.

The restored bytes keep this contract. `_sourceAt` uses `final next = width + 4 - (width % 4);` at line 232, which is the same tab-stop rule in its inline form, and `_indentWidth` uses the matching inline expression. The straddle branch is `return (index: index + 1, pad: next - column)`. The fix therefore holds on the restored candidate, and it never depended on the retired padding helper.

## 4. Classification changes against HEAD

### 4.1 Retracted: no table regression was demonstrated

I claimed that `| a | b |\n    x\n` is a GFM table whose four-space line became a paragraph continuation instead of indented code, and I called that a Medium regression. That claim is retracted. It was wrong twice over.

First, that input is not a table. The installed `TableSyntax.canParse` reads the next line, not the current one:

```dart
// <local-machine-path>/Local/Pub/Cache/hosted/pub.dev/markdown-7.3.1/lib/src/block_syntaxes/table_syntax.dart
bool canParse(BlockParser parser) {
  // Note: matches *next* line, not the current one.
  return parser.matchesNext(tablePattern);
}
```

`BlockParser.matchesNext` is `regex.hasMatch(next!.content)`, and the installed `tablePattern` requires a delimiter row of hyphens and colons between pipes. The next line is `    x`, which cannot match it. So `| a | b |` is an ordinary paragraph line, and its four-space successor is a lazy paragraph continuation. Highlighting that line as paragraph text is correct. No regression exists on this input.

Second, my premise that a valid table ends at a four-space line is also wrong. `TableSyntax.parse` consumes body rows in a loop bounded by `BlockSyntax.isAtBlockEnd`:

```dart
while (!parser.isDone && !BlockSyntax.isAtBlockEnd(parser)) {
  final row = _parseRow(parser, alignments, 'td');
  ...
}
```

`BlockSyntax.isAtBlockEnd` accepts only a syntax where `canParse` and `canEndBlock` are both true. The installed `CodeBlockSyntax` reports `canEndBlock => false`, so a four-space nonblank line cannot end the table. The parser consumes it as a table body row.

So for a valid table the pre-Pi4 four-space branch was the side that disagreed with the parser, not the follow-up. I do not replace this with another regression claim, because the parser trace supports none.

Unchanged by this retraction, and listed as a limit rather than a finding: the highlighter has no table block model. `_scanLine` colours `|` as `MdToken.table` and then returns true, so a table row keeps `paragraphOpen` open and contributes no `listStack` state.

### 4.2 Container-relative indentation is still measured from the line start (Low, unchanged limit)

`_indentWidth` counts only the whitespace at the start of the line, and `_list` is matched against the full line. A list inside a blockquote, such as `> 1. a`, never registers in `listStack`, because `_list` requires the marker at the line start and the line starts with `>`. Indented code inside a quote, such as `>     code`, is therefore never detected. `HEAD` also required `quote == null` before its code branch, so this is an unchanged limit rather than a regression.

## 5. Verified correct

- `_sourceAt`, `_quoteProbe`, and the quote span arithmetic. Checked against the two-tab case, the container-inside-tab case, a line shorter than the container column, and the empty-tail case. The restored `_sourceAt` keeps the same contract in its inline form, `final next = width + 4 - (width % 4);` at line 232.
- `_listContentIndent` in its restored character form agrees with the parser's `indent` for the tab shapes in section 3.2.
- `_quote` is now `^((?: {0,3}>[ \t]?)+)`. The three-space limit matches the installed `blockquotePattern`, and a `>` at four columns falls through to the indented-code branch. Pinned by tests at lines 206 and 243.
- Container-relative quotes work for the plain list case and the ordered list case, and for the nested list after dedent. Pinned by tests at lines 216, 225, 234 and 271.
- The dedent pop loop `while (leadIndent < listStack.last)` and the `while (listStack.last >= content)` reset both keep outer contexts, which preserves the nested-list case.
- `inIndentedCode` continues while the line is blank or still deep enough, and it is cleared on a fence, on a shallower line, and when the line is not an indented continuation.
- `paragraphOpen` is reset on front matter, on a fence open, on a fence body, on a blank line, and whenever `_scanLine` reports a leaf line such as a heading or a rule.
- List registration is skipped for a paragraph continuation and for a line already classified as indented code, which matches the two documented ordering rules.
- Character-based indices in `_scanLine` are source indices, not columns. The marker, checkbox, and inline offsets use `group(...).length` and `list.end` against a source string, so they stay correct.

## 6. Limits of this review

### 6.1 Limits of my own evidence

- Tests UNRUN. Nothing here is a runtime result, and every input is traced by reading, not by execution.
- Section 3 reconciles to the disposition in `note-highlighting-padding-disposition-20261026.md`. The A/B/C/D verdicts are that report's oracle, not a run I performed. What I did independently was re-derive the parser `indent` arithmetic in section 3.2 and confirm the restored bytes in section 1.
- I read the working tree against `HEAD`. Intermediate commits or unstaged history between `HEAD` and the working tree are not visible, so a behaviour that changed across revisions could be attributed to the wrong step. Hashing at each step is what pinned the three snapshots.
- I did not review the highlighting path that runs through the preview renderer, only this controller and its tests.

### 6.2 Remaining baseline limits of the product source

These are pre-existing and are not addressed by the restored candidate. They stay open for a later actual gate, which should read them as expected divergence rather than a new regression.

1. **Tab padding versus columns.** The container value is a character-derived proxy that follows `ListSyntax`, not the visual column, so where a tab sits inside the marker padding, `listStack` and the true visual column differ.
2. **First-child tab remainder.** The parser carries a first child's raw whitespace plus `tabRemaining`, while the controller has no equivalent. An item whose first line begins with a tab is therefore not modelled as indented code.
3. **Flat column stack, not a parser.** Multi-level nested container combinations are not exhaustively enumerated.
4. **Marker-leading tab.** `_list` accepts `\s*` before the marker while `listPattern` allows spaces only, so `\t- a` is matched as a list by the highlighter.
5. **Heading and rule indentation.** `_heading` and `_rule` accept a leading tab where the parser would see indented code.
6. **Unmodelled blocks.** Setext headings, tables, and HTML blocks are still not modelled. The table case is the one my earlier revision wrongly called a regression, and section 4.1 retracts it.
7. **Container-relative indentation** is measured from the line start, so a list inside a blockquote never registers in `listStack` and indented code inside a quote is not detected. See section 4.2.

Items 1 and 2 are the ones a real render should settle.
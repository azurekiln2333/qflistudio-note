# Highlighting marker-padding: disposition and retraction

Task: `.trellis/tasks/10-22-offline-note-completeness`
Date: 2026-10-26
Status: retraction complete. No open work from this thread.

## 1. Decision

The last change to `_listContentIndent` is **retired in full**. It was a regression,
not a fix. The controller is restored byte-for-byte to the candidate that the
independent reviewer had already proven, and the three tests written for the
retired helper are removed.

Root withdrew the instruction after a native installed-parser review showed the
"characters where columns are expected" reading was **false** for the padding
helper. In `markdown-7.3.1`, the list-item dedent amount is *derived from
character counts by design*. Matching that is correct. Converting it to visual
columns made the highlighter disagree with the parser it exists to mirror.

## 2. What was reverted

Four edits, all in the two owned files:

| # | file | reverted change |
| --- | --- | --- |
| 1 | `lib/markdown/md_highlight_controller.dart` | removed `_tabStop()` and `_widthFrom()`; `_indentWidth()` back to its inline tab-stop expression |
| 2 | `lib/markdown/md_highlight_controller.dart` | `_sourceAt()` back to `final next = width + 4 - (width % 4);` |
| 3 | `lib/markdown/md_highlight_controller.dart` | `_listContentIndent()` back to `group(1).length` / `group(2).length` character arithmetic |
| 4 | `test/markdown_indented_highlighting_test.dart` | removed 3 tests (4 sources) asserting visual-column padding |

## 3. Restored hashes

| file | bytes | SHA-256 |
| --- | --- | --- |
| `lib/markdown/md_highlight_controller.dart` | 22680 | `5DB8C85F5B94D6A48ABD342E4B1DC359760BCE646B0CA9D259E4D720640389CC` |
| `test/markdown_highlighting_test.dart` | 6680 | `9AA7BC5DCB53E6B6837A04B33ED01DF231C2B6180869169243195115F03B871F` |
| `test/markdown_indented_highlighting_test.dart` | 13557 | `B1B200F3CDF34C9632B59EA7D9DEE15C94B99C90CE78F95ADB3DBD4D5730991B` |

The first two hashes equal the previously proven candidate exactly. The grammar
file is unchanged from the reviewer snapshot. Test count is back to **28**.
`_tabStop` and `_widthFrom` leave no residue anywhere in either file.

## 4. Why the helper was already correct

`TextParser.moveThroughWhitespace()` returns a **character count**, not a column
width. It increments `i` once per character consumed (`text_parser.dart:26-42`,
with `i++` at `:39` and `return i` at `:42`).

`ListSyntax.parse` therefore builds its dedent amount from characters:

- `list_syntax.dart:158` — `var precedingWhitespaces = textParser.moveThroughWhitespace();`
- `list_syntax.dart:200` — `precedingWhitespaces += digits.length + 2;`
- `list_syntax.dart:181` — `contentWhitespances = textParser.moveThroughWhitespace();`
- `list_syntax.dart:205` — `} else if (contentWhitespances >= 4) {`
- `list_syntax.dart:210` / `:212-215` — `indent = precedingWhitespaces;` or
  `indent = precedingWhitespaces + contentWhitespances + (parser.current.tabRemaining ?? 0);`

Note `digits.length + 2` at `:200`: it credits the marker glyphs as characters
and credits the **first whitespace after the marker as exactly one column, even
when that whitespace is a tab**. That single line is why the padding amount is
character-based rather than column-based.

The controller's character-based `_listContentIndent` reproduces this for every
tab shape examined:

| source | `group(1).length` | `group(2).length` | helper result | parser `indent` |
| --- | --- | --- | --- | --- |
| `- \ta` | 1 | 2 | 3 | 3 |
| `12345.\ta` | 6 | 1 | 7 | 7 |
| `- \t\ta` | 1 | 3 | 4 | 4 |
| `-\t\ta` | 1 | 2 | 3 | 3 |
| `1.\t\ta` | 2 | 2 | 4 | 4 |
| `- a` | 1 | 1 | 2 | 2 |
| `1. a` | 2 | 1 | 3 | 3 |
| `12345. a` | 6 | 1 | 7 | 7 |
| `    - b` | 5 | 1 | 6 | 6 |

The retired helper produced 4, 8, 2, 2, 3 for the first five rows, matching
neither the parser nor the pre-existing behaviour.

## 5. Actual parser trace for the four disputed inputs

`indent` is used at `list_syntax.dart:134` (`indent <= currentIndent`) and
`:141` (`content.dedent(indent)`). `currentIndent` at `:124-127` is
`content.indentation() + (tabRemaining ?? 0)`, and `indentation()` is
column-based (`util.dart:150`, `4 - (length % 4)`). The first child line keeps
its raw remainder (`:219-220`, `substring(contentBlockStart)`) together with
`tabRemaining: containsTab ? 2 : null` (`:227`).

**A — `'- \ta\n       > q'`**
`indent` 3. First child `'\ta'` with `tabRemaining: null`; `'\ta'.indentation()`
is 4, so that child is an indented code block. Next line has `currentIndent` 7,
`3 <= 7`, `dedent(3)` leaves `'    > q'` — four columns, so still indented code.
Result: **two indented code lines, no quote.**

**B — `'12345.\ta\n           > q'`**
`indent` 7. First child `'a'` with `tabRemaining: 2`. Next line has
`currentIndent` 11, `dedent(7)` leaves `'    > q'`. That is an indented code
*candidate*, but `CodeBlockSyntax.canEndBlock` is false, so it cannot interrupt
the open paragraph `'a'`. Result: **lazy paragraph continuation, no quote.**

**C — `'- \t\ta\n      > q'`**
`indent` 4. First child `'\t\ta'` is indented code. Next line has `currentIndent`
6, `dedent(4)` leaves `'  > q'` — two columns, inside the 0–3 window. Result:
**first line code, then a real nested quote.**

**D — `'- \t\ta\n  > q'`**
Same first line. Next line has `currentIndent` 2 and `indent` 4, so `4 <= 2` is
false, the list ends, and `'  > q'` is a **real top-level quote**.

The retired helper produced a quote for A and B, where the parser produces none,
and produced prose for C, where the parser produces a nested quote. That is the
exact failure root reported: it invented A/B quotes and dropped C.

## 6. Why root withdrew the instruction

The earlier premise was that `listStack` holds visual columns and therefore the
padding helper had to convert to columns. The premise is half true: `listStack`
entries are compared against `_indentWidth()` results, which are column-based.
But the *value the parser dedents by* is character-based, so the controller's
container value has always been a deliberate proxy that tracks the parser rather
than the visual column. Converting the helper to columns broke the proxy in the
two directions shown above. The independent native reviewer confirmed the
"defect" did not exist, and root withdrew the fix rather than replace the
helper.

No part of this is being re-implemented. Reproducing parser tab handling exactly
is out of scope for the highlighter and is recorded below as a baseline limit.

## 7. Preserved work

Because both files were restored to the previously proven candidate, everything
from the earlier accepted rounds is intact by construction:

- F1: a paragraph followed by four-space `- text` stays paragraph text.
- F2: indented code may follow a heading, fence, or Front Matter with no blank
  line; only an open paragraph forbids the interrupt.
- F3: top-level four-space `> text` is indented code, not a quote.
- Container-relative quote eligibility after list dedent.
- `_sourceAt()` visual-column to source-index mapping, which removes the
  `line.substring(container)` crash for short tab-indented lines and keeps
  emitted UTF-16 ranges exact.
- All 29 canonical fence languages and their colour assertions.

## 8. Baseline fidelity limit (for the later actual gate)

The highlighter does not model parser tab handling faithfully, and this change
does not attempt to. Known consequences, all pre-existing:

1. **Tab padding versus columns.** The controller's container value is a
   character-derived proxy, matching `ListSyntax` for the shapes above. Where a
   tab sits inside the marker padding, `listStack` and the true visual column
   differ; classification is chosen to follow the parser, not the column.
2. **First-child tab remainder.** The parser carries a first child's raw
   whitespace plus `tabRemaining` (`list_syntax.dart:219-227`). The controller
   has no equivalent, so an item whose first line begins with a tab is not
   modelled as indented code.
3. **Container model is a flat column stack**, not a parser. Multi-level nested
   container combinations are not exhaustively enumerated.
4. **Marker-leading tab.** The controller's `_list` accepts `\s*` before the
   marker, while `listPattern` allows spaces only; `\t- a` is therefore matched
   as a list by the highlighter. Pre-existing.
5. **Heading and rule indentation.** `_heading` and `_rule` accept a leading tab
   where the parser would see indented code. Pre-existing.
6. **Unmodelled blocks.** Setext headings, tables, and HTML blocks are still not
   modelled.

Items 1 and 2 are the ones a real render should settle. They are recorded here so
the later actual gate can treat them as expected divergence rather than a new
regression.

## 9. Test status

**28 cases, all UNRUN.** No Dart, Flutter, SDK, build, device, or core command
was executed during this disposition. Restoration was verified by SHA-256 match
against the previously source-reviewed candidate. This proves source restoration
only. It does not replace a runtime test of the current integrated candidate.

## 10. Scope

Files touched: the two owned highlight files (restored), plus this report.
No other source, test, spec, or report was modified. No commit. Other agents'
work in progress was not touched.

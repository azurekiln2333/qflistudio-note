# Nested HTML diagnostics: source review checkpoint

This records the independent `note_diagnostics_review_verify` review of the
`note_nested_html_repair` implementation. It is source evidence only.

| File | Final reviewed SHA256 |
| --- | --- |
| `lib/markdown/md_diagnostics.dart` | `d26bad114f1ce72999342736f44ca84f40e53d9c919a594d60fd2a59ae4adc1b` |
| `test/markdown_diagnostics_test.dart` | `59679ff01d27c510c68f901649029afacd5e0dbc663f0622eba7906703fee730` |

No D1 source blocker remains. The implementation observes actual HTML parsing
and maps child lines through quote, list, alert and footnote containers. It
retains the installed Markdown7.3.1 syntax order and concrete syntax types.
List mapping stays inside the consumed parent span and rejects a nonblank
mismatch. Quote and alert mapping requires exact consumed-line cardinality.
Footnote mapping includes the definition line and restores its scoped frame.
These are version-sensitive parser assumptions, not an independent grammar.

Ten new methods cover quoted raw tags, nested containers, HTML before/after
active Markdown, duplicate tag text, empty/code list items and CRLF/emoji
ranges. Existing optional-title splitting and UTF-16 target helpers are
preserved. Tests, formatter and analyzer remain UNRUN.

The reviewer first accepted source hash `4eb2178f`. Root then replaced one
passive Chinese comment with three short active lines. The reviewer restored
the old comment in memory and reproduced the exact old hash. Every other byte
was unchanged, so the intermediate source verdict carried to `f23724e7`.

Pi2 later split two long introductory comment sentences. Root independently
reversed those comment fragments in memory and reproduced `f23724e7` exactly.
The current `d26bad11` row therefore retains the same executable bytes and source
verdict. Tests remain UNRUN. The prose report and root reverse-hash proof record
this later comment-only change separately.

Scoped diff checks passed. Extracted new Chinese comment/test-name prose passed
hard-rule checks. Whole Dart files contain syntax semicolons and are not a
passing prose-lint result. A fresh bounded host gate must execute these tests.

The classification report separates historical D2-D7 defects and conservative
D8 from this D1 repair. The lowercase sharp-S reproduction was invalid for
Markdown7.3.1. Its corrected uppercase sharp-S reproduction remains open.
This checkpoint grants no SDK, device, shared-core or host-window authority.

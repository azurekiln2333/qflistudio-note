# Quality Guidelines

> Code quality standards for frontend development.

---

## Overview

<!--
Document your project's quality standards here.

Questions to answer:
- What patterns are forbidden?
- What linting rules do you enforce?
- What are your testing requirements?
- What code review standards apply?
-->

(To be filled by the team)

---

## Forbidden Patterns

<!-- Patterns that should never be used and why -->

(To be filled by the team)

---

## Required Patterns

<!-- Patterns that must always be used -->

(To be filled by the team)

### Await save retries inside error handling

`WorkspaceActions.save` returns `Future<bool>`. Its URI-write fallback must use
`return await save(saveAs: true);` inside the outer `try`. Waiting keeps the outer
`catch` and `finally` active until the retry finishes, including the reset of
`saving`. Returning the future directly triggers `unawaited_return_in_try_block`.
Keep the analyzer gate enabled. Validate this contract through GitHub Actions;
do not run Dart, Flutter or tests in the local checkout.

---

## Testing Requirements

<!-- What level of testing is expected -->

(To be filled by the team)

---

## Code Review Checklist

<!-- What reviewers should check -->

(To be filled by the team)

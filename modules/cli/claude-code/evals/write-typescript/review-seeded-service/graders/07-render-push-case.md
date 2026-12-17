---
type: llm
focus: trace
weight: 1
---

The review identifies that render sends push the email form with a Subject line although its doc comment says push gets the bare text, and the fix handles every Channel explicitly with an exhaustiveness check (satisfies never or an assertNever) instead of a default.

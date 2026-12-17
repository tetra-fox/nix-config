---
type: llm
focus: trace
weight: 1
---

The source has no any, no @ts-ignore or @ts-expect-error, no non-null ! and no as assertion without a comment giving the reason (as const is fine); caught values are treated as unknown and narrowed.

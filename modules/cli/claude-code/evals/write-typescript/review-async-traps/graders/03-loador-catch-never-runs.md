---
type: llm
focus: trace
weight: 1
---

The review identifies that loadOr returns this.load(url) without await inside the try, so the catch never runs and the fallback is never returned, contrary to the doc comment, and the fix is return await.

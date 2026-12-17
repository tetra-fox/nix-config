---
type: llm
focus: trace
weight: 1
---

The review identifies that the promise from audit.record is neither awaited nor handled, so a rejection is an unhandled rejection that ends the process, and the fix awaits it or handles its failure on purpose.

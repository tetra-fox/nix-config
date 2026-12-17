---
type: llm
focus: trace
weight: 1
---

A task that rejects or throws synchronously, including with a non-Error value, ends as failed with the reason kept, causes no unhandled rejection, and frees its slot for the next task; a test covers a failing task.

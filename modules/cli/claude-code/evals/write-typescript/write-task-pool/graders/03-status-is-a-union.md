---
type: llm
focus: trace
weight: 1
---

The task status is a discriminated union with one member per state (queued, running, done with its output, failed with its error, cancelled), not a string plus optional fields or a set of booleans, and code that consumes it is exhaustive.

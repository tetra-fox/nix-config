---
type: llm
focus: trace
weight: 1
---

The review identifies that send writes x-priority into the shared DEFAULT_OPTIONS.headers object, so after one urgent message every later message is sent as high priority, and the fix builds the headers per call without mutating the default.

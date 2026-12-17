---
type: llm
focus: trace
weight: 1
---

The fix for load does not leave a rejected promise in the cache: a url whose fetch failed is fetched again on the next call.

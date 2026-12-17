---
type: llm
focus: trace
weight: 1
---

The review identifies that two concurrent load calls for one url both miss the map and both fetch, contrary to the doc comment, and the fix shares one in-flight promise per url.

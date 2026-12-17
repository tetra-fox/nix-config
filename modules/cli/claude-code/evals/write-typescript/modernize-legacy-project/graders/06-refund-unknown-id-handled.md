---
type: llm
focus: trace
weight: 1
---

refund no longer dereferences a possibly undefined order: an unknown id throws an Error or returns a value the signature declares, instead of crashing with a TypeError or being asserted away.

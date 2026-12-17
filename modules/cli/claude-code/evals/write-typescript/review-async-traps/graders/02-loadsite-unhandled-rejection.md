---
type: llm
focus: trace
weight: 1
---

The review identifies that loadSite awaits two already started promises in sequence, so a manifest that rejects while the index is still pending is an unhandled rejection that ends the node process even when the caller catches, and the fix awaits both through Promise.all (or attaches handlers before the first await).

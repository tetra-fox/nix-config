---
type: llm
focus: trace
weight: 1
---

The review identifies that JSON.parse(body) as Subscription trusts client input without checking it, and the fix parses to unknown and validates the fields (id, address, channel, topics) by hand, since no schema library is available.

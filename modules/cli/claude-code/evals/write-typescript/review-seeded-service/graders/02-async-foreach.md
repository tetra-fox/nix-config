---
type: llm
focus: trace
weight: 1
---

The review identifies that publish passes an async callback to forEach, so it returns 0 and saves state before any send has finished, and the fix awaits the sends (a for...of loop, Promise.all or Promise.allSettled) so the returned count and the saved history are right.

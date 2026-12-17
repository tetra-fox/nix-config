---
type: llm
focus: trace
weight: 1
---

parseLine no longer turns an unknown status string into undefined through the enum lookup: the status is checked against the known set and a bad line is rejected or skipped.

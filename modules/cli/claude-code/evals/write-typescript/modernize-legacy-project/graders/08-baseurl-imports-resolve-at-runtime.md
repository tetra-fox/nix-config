---
type: llm
focus: trace
weight: 1
---

The bare imports that relied on baseUrl ("model", "orders", "report", "polyfill") become relative imports or package.json # subpath imports that node resolves at runtime, not a tsconfig paths mapping left for tsc alone.

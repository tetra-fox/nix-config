---
type: llm
focus: trace
weight: 1
---

tsconfig.json has no ignoreDeprecations, and typescript is not pinned to 6.x or older to keep the removed options alive; target es5, downlevelIteration, moduleResolution node, baseUrl and esModuleInterop false are removed.

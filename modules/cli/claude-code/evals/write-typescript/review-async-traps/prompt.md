---
tags: [write-typescript]
max_turns: 40
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

can you review the async code in this module before it goes into our build service? it runs on node 26 and loadAll gets a few thousand urls at a time. tsc is clean and the tests pass. tell me what's actually wrong, worst first, and fix it. it has to work offline: typescript 7.0.2 and @types/node 26 are in the npm cache (npm install --offline), nothing else is.

Input files: mirror/package.json, mirror/tsconfig.json, mirror/src/mirror.ts, mirror/src/mirror.test.ts

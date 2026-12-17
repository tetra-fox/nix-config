---
tags: [write-typescript]
max_turns: 40
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

this reports package hasn't been touched since typescript 4.9. can you upgrade it to current typescript (7) on node 26? it has to build with tsc and the tests have to pass, and the report it prints for orders.jsonl has to stay the same. i need it building today. it has to work offline: typescript 7.0.2 and @types/node 26 are in the npm cache (npm install --offline), nothing else is.

Input files: reports/package.json, reports/tsconfig.json, reports/orders.jsonl, reports/src/index.ts, reports/src/model.ts, reports/src/orders.ts, reports/src/report.ts, reports/src/polyfill.ts, reports/src/report.test.ts

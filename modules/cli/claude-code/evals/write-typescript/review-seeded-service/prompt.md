---
tags: [write-typescript]
max_turns: 40
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

a teammate wrote this little notifier module for our node service. tsc is clean and the tests pass but i don't trust it. can you go through it, tell me what's actually wrong (bugs first, then style), and fix it? keep the behaviour the tests check, but you can change signatures if something is genuinely wrong with them. it has to work offline: typescript 7.0.2 and @types/node 26 are in the npm cache (npm install --offline), nothing else is, so no zod and no eslint.

Input files: notifier/package.json, notifier/tsconfig.json, notifier/src/notifier.ts, notifier/src/notifier.test.ts

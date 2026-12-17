---
tags: [write-typescript]
max_turns: 40
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

i need a small typescript library called `pool` for a node 26 service. it runs async tasks in the background with at most N running at once (extra ones wait their turn). you submit a task (a function that gets an AbortSignal and returns a promise of a string) and get back an id. with the id you can check its status (queued, running, done with output, failed with the error, cancelled) and cancel it, and a running task should see its signal abort. there's also a close that stops taking new tasks and waits for the running ones to finish. make it a proper library other people could use, with tests. put it in ./pool. it has to work offline: typescript 7.0.2 and @types/node 26 are in the npm cache (npm install --offline), nothing else is, so tests are node:test.

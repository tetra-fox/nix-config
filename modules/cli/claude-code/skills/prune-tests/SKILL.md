---
name: prune-tests
description: Prune tests that guard no behavior, in a named area or the whole repo. Use when asked to prune, trim or cut tests, when a test suite or CI gate has grown slow or noisy, or when tests duplicate stronger tests, re-assert the implementation, or keep test-only seams alive.
argument-hint: "[optional path]"
---

Prune every test in the named area (or the repo) that fails the test bar in `~/.claude/CLAUDE.md`
("tests"). This skill is the procedure; the bar lives there. Read the project's own `CLAUDE.md`,
`AGENTS.md` and `CONTRIBUTING` first, since a repo can draw the line tighter.

**1. Read before judging**

For each candidate, read the whole test and the production code it reaches: the entry point,
callers, callees, sibling implementations, overlapping tests, how CI runs it, and its history
(`git log -S`, `git blame`). When the test claims behavior that comes from a dependency, read the
dependency's source or types.

**2. Find what each test depends on**

A test that should stay depends on intended behavior. Prune tests that depend on:

**The past:** it asserts that removed code stays gone. Bringing it back would be a decision, not a
regression.

- A feature was removed, and tests assert it's gone.
- A module was moved, and a test asserts it's absent from its old path.

**Nothing:** no change to the code can make it fail.

- It tests the browser, the toolchain or the type system: a `<button>` renders, a click event
  fires, a value has the type the signature already guarantees.
- It mocks the unit under test, then asserts what the mock returns.
- It has no assertion, or compares a value with itself or a copy of itself.
- A negative control that passes for an unrelated reason, such as a denial from a different guard
  or a rejection the production path never reaches.

**The implementation:** it changes whenever the code does, even when behavior didn't.

- The expected value is derived from the same logic as the code (or produced by the helper or
  renderer under test), so a wrong result still passes.
- It asserts private state, internal call order, or which helper was invoked.
- It greps source text, imports or exact strings, or copies a fixture, inventory, manifest or
  export list that has to be updated by hand.
- A fixture supplies the ordering, callback or receipt the code under test should produce, or
  persistence is asserted against a store the path never writes.
- A capability test restates a declared flag instead of exercising what the flag promises.

**Another test:** a stronger test already guards the same behavior.

- Duplicate invocations of the same contract, a private predicate re-tested next to its real
  boundary, or a provider-local replay of a shared helper.

**A seam:** its only purpose is keeping a test-only export, global or wrapper alive, or the
production code it covers has no callers outside tests.

**The session:** it was written to measure one fix (a pixel width, a focus check, a scroll landing)
and kept as if that fix could regress.

A name or fixture that promises more than the input exercises ("retires the window" asserting the
window was not cleared) is a sign the test guards less than it claims.

**3. Keep what is a contract**

Keep a test that independently enforces something callers rely on: a public API, protocol or wire
format, config, migration, storage, security boundary, platform behavior, default, package or
release contract. Also keep:

- call ordering when the order is observable behavior
- a regression test for a failure that can credibly happen again
- a source inspection when it is the cheapest independent guard: it fails when the contract changes
  (the user-facing key, byte or path) and survives an identifier-only refactor
- a test that fails on the current code: treat it as a possible product bug, reproduce it, and fix
  the code rather than delete the test

Static or slow is not by itself a reason to delete. A test that resembles the implementation may
still be the only guard of a contract; show otherwise before removing it.

**4. Record the evidence**

Before editing, write down for each candidate:

- the test's name and location
- what failure it can detect
- non-test callers of the code or seam it covers
- the stronger test that remains, or why none is needed
- why the test or seam exists, from its history
- the production or test-support code its removal frees
- the risk, and the command that validates the change

A missing field means the candidate is not ready.

**5. Prune**

- Work one coherent batch at a time, grouped by the code that owns the behavior.
- Delete every test that guards no behavior. Where one also covers behavior something relies on,
  rewrite it against that behavior instead.
- Delete production code, test-only exports, globals and wrappers that existed only for the removed
  tests, instead of keeping aliases.
- Move retained regression tests next to the code they guard, and fold repeated package or
  dependency assertions into one test of the contract.
- Prefer a net-negative diff in production code. Don't add replacement tests that restate the same
  implementation, and don't delete uncertain candidates to raise the count.
- Run the project's gate once at the end of the batch.

**What done looks like**

- Every test left meets the bar in `~/.claude/CLAUDE.md`.
- No test asserts code that no longer exists, and no two tests guard the same behavior.
- No production code exists only for tests.

**Report**

- the categories removed, with counts
- production code simplified or deleted
- candidates kept on purpose, and why each still guards something
- the gate run and its result

**Example**

```diff
--- a/pricing.test.ts
+++ b/pricing.test.ts
@@ rewritten: the expected value repeated the code's logic @@
 test("applies the discount", () => {
-  const price = 100;
-  expect(applyDiscount(price, 0.2)).toBe(price - price * 0.2);
+  expect(applyDiscount(100, 0.2)).toBe(80);
 });
--- a/cart.test.ts
+++ b/cart.test.ts
@@ rewritten against what callers see: it asserted private state @@
 test("adds an item to the cart", () => {
   const cart = new Cart();
   cart.add(book);
-  expect(cart._items.length).toBe(1);
+  expect(cart.total()).toBe(book.price);
 });
@@ deleted: checkout.test.ts already guards the same total @@
-test("total includes tax", () => {
-  expect(cartTotal([book], { tax: 0.1 })).toBe(11);
-});
--- a/export.test.ts
+++ b/export.test.ts
@@ deleted: it guards code that no longer exists @@
-test("legacy exporter is gone", () => {
-  expect(existsSync("src/export/legacy.ts")).toBe(false);
-});
--- a/session.test.ts
+++ b/session.test.ts
@@ deleted, with the production code that only existed for it @@
-test("clears the cache", () => {
-  _resetCacheForTests();
-  expect(_getCacheSize()).toBe(0);
-});
--- a/session.ts
+++ b/session.ts
@@ @@
-export function _resetCacheForTests() { cache.clear(); }
-export function _getCacheSize() { return cache.size; }
```

Adapted from openclaw's test-audit skill (MIT, OpenClaw Foundation); see LICENSE-openclaw. Source: hex/claude-council@093f32a152 (removed upstream 2026-10-20).

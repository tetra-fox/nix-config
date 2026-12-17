---
name: write-typescript
description: How to write idiomatic, correct, strictly typed TypeScript and how to review or audit TypeScript for real problems, current through TypeScript 7.0 (the native Go compiler), Node 26 and ES2025/ES2026. Covers modelling with discriminated unions and branded types, parsing unknown input at boundaries, when an `as`, a `!` or an `any` is fine or a smell, erasable syntax and running .ts on Node directly, error design, async pitfalls (floating promises, async callbacks, missing return await, unhandled rejections, AbortSignal, unbounded concurrency), ESM and tsconfig, the 6.0 default changes and 7.0 removals, the lint and build toolchain around TS 7, and the modern standard library and compiler features models get wrong. Use it whenever writing, reviewing, refactoring, migrating or auditing TypeScript or a tsconfig, when asked whether some TypeScript is idiomatic, when a type error, a strict-mode or deprecation error, an unhandled rejection, a module resolution failure or a typescript-eslint warning needs fixing, when upgrading a project to a new TypeScript or Node, or when someone asks to "audit", "review", "modernize" or "clean up" a TypeScript package, even if they don't mention types.
---

# Write TypeScript

How to write TypeScript the way the language wants to be written, and how to review it without
inventing problems. Current through **TypeScript 7.0.2 stable (2026-07-08; 7.1 is at RC),
Node 26 LTS, ES2025 with ES2026 landing**.

Check the project's `typescript` version, its `tsconfig.json` (`target`, `lib`, `module`) and
the runtimes it supports (`engines`, browserslist) before using a feature: no syntax newer than
its compiler, no API newer than its `lib` and its oldest runtime. `references/modern.md` has the
version of every feature named here.

The through-line: **say what's true in the types and let the compiler prove it.** Trust
inference inside a function and annotate at boundaries. Start with plain data, functions,
inferred types and sequential code, and move down a level only with a reason that fits in one
sentence.

| Need | Reach for | Move down only when |
|---|---|---|
| A value with several shapes | a discriminated union on a literal `kind` | the shapes share no behaviour -> separate types |
| A local's type | inference | it is exported or a boundary -> annotate the signature |
| Data from outside | `unknown`, parsed by a schema | both ends are this code and a test pins the shape -> `as` with a comment |
| A fixed set of names | a union of string literals, or an `as const` object | an existing API hands out an `enum` -> keep using it |
| Abstraction | a function and a plain object type | two real implementations -> `interface`. State with invariants -> `class` |
| Failure | `throw` an `Error` subclass | every caller branches on the outcome -> a result union |
| Several awaits | one after the other | the work is independent -> `Promise.all`. Many items -> a bounded pool |
| Running the code | Node on the `.ts` file | JSX, decorators, bundling or an old target -> a build step |

## Verify, don't trust

A comment, a doc line, a type annotation or memory that claims a property is a claim. "This
`as` is safe", "this can't be undefined", "the catch handles that", "the request is cancelled
after the timeout", "this builds on TypeScript 7": check each before relying on it or
repeating it.

- Ask the compiler: run the project's own `tsc` after every change. `value satisfies T` or an
  `expectTypeOf` line settles a type claim.
- A type describes a value only as far as something checked it. `JSON.parse(text) as Config`
  and a hand-written `.d.ts` are assertions about the outside world that nothing has tested.
- Write the test that fails if the claim is false (a rejecting dependency for a `catch`, two
  concurrent callers for "fetched once", an empty array for an index) and run it against the
  original code before fixing.
- When the code and its comment disagree, the comment is the bug until shown otherwise.

This matters most where it's least visible. `try { return load() } catch { return fallback }`
reads as a fallback, but without `return await` the promise leaves the `try` before it rejects
and the `catch` never runs.

## 1. Strictness is not negotiable

A stricter default exists for a reason. TypeScript 6.0 turned `strict` on, made `types` default
to `[]`, added `noUncheckedSideEffectImports`, and deprecated a list of options that 7.0
removes (`references/lints.md` has the list). Each new error is a real defect or a migration
that is due. **Fix the code or the type. Never turn the checker down to make an error go
away:**

- no `"strict": false`, and no strict sub-flag (`noImplicitAny`, `strictNullChecks`,
  `strictPropertyInitialization`, `useUnknownInCatchVariables`, ...) set to `false`
- no `"ignoreDeprecations"`, and no pin to an older `typescript` to keep a removed option alive
- no `"types": ["*"]`, `"noUncheckedSideEffectImports": false`, or `skipLibCheck` added to hide
  errors in the project's own declarations
- no `as any`, `as unknown as T`, `@ts-ignore`, `@ts-expect-error`, `@ts-nocheck` or non-null
  `!` added to quiet an error
- no `eslint-disable` for a typed rule that found something

A deprecation is a migration to do. The one exception is a transitional step that cannot be
finished yet because of something upstream: it gets a comment naming the upstream reason (the
issue or the package version waited on) and a `TODO` to remove it. "It has to build today" is a
reason to work faster, and if the full fix is large, say so in one line and let the owner pick.

New code turns on more than `strict`: `noUncheckedIndexedAccess` and
`exactOptionalPropertyTypes` are in `tsc --init` now, and both find real bugs.

## 2. Modelling with types

- **Make invalid states unrepresentable.** A `status` string with three optional fields, or
  two booleans that can't both be true, is a discriminated union:
  `{ kind: "loading" } | { kind: "done"; value: T } | { kind: "failed"; error: Error }`.
- **Exhaustiveness is checked.** A `switch` on the discriminant lists every case and ends with
  `default: return value satisfies never` (or an `assertNever(value)` that throws). A bare
  `default` for "the rest" swallows the next variant added (`switch-exhaustiveness-check`).
- **Parse, don't validate.** Input from JSON, env, a request or storage is `unknown` until one
  function at the boundary has checked it and returned the refined type. With a schema library
  (Zod 4, Valibot, ArkType) the type is inferred from the schema, so the two cannot drift. A
  library that accepts a caller's schema takes Standard Schema (`~standard`). With no library,
  narrow by hand with `typeof`, `in` and `Array.isArray`.
- **A branded type carries an invariant** the structure can't show (`UserId` vs `OrderId`, a
  checked email, cents): `string & { readonly [brand]: true }`, granted in exactly one function.
- **`readonly` where it's true:** fields, `readonly T[]` parameters, `as const` tables.
- **Optional means absent.** Under `exactOptionalPropertyTypes`, `x?: T` and `x: T | undefined`
  are different types. Pick the one that matches the data.
- **`interface` or `type`:** unions, tuples, mapped and conditional types need `type`.
  Declaration merging needs `interface`. For a plain object shape the choice is the repo's.

## 3. Inference, annotations and assertions

- **Annotate boundaries, infer the rest:** exported signatures and public fields get types.
  Locals, callbacks and private helpers rely on inference.
- **`satisfies` checks a value against a type and keeps the narrower inferred type.** A `: T`
  annotation widens to `T`. `as const` freezes literals. A lookup table is usually
  `{...} as const satisfies Record<Key, Value>`.
- **`any` is a hole in the checker** that spreads to everything it touches. A value of unknown
  shape is `unknown`, and a third-party `any` (`JSON.parse`, `response.json()`) is assigned to
  an `unknown` at once.
- **An `as` is a claim the compiler stops checking.** It is fine when the code around it proves
  it and a comment says how: the one function that grants a brand, a `Record<string, unknown>`
  view of a value just checked to be an object. It is a smell on parsed input, on a catch
  variable (`(e as Error).message`), and wherever a narrowing check would do. `as unknown as T`
  is never a fix.
- **`!` is the same claim about `undefined`.** It needs an invariant the compiler can't see and
  a comment stating it (a capture group that always participates, an index just bounds
  checked). Otherwise narrow with a check, `??` or `?.`.
- **Guards:** since 5.5 `xs.filter((x) => x !== undefined)` infers its type predicate, so an
  `(x): x is T =>` annotation there is redundant. `filter(Boolean)` narrows nothing. A
  hand-written `x is T` is unchecked, so keep each one small and tested.
- **Generics:** `const` type parameters (5.0) keep literal arguments literal. `NoInfer<T>`
  (5.4) stops a parameter from widening `T`. A type parameter used once is not generic.

## 4. Erasable syntax

Node runs `.ts` files by stripping the types, which works only for syntax that erases to
JavaScript. `erasableSyntaxOnly` (5.8) makes the compiler enforce that, and Node's docs
recommend it. Write erasable TypeScript by default, in bundled projects as well:

- `enum` and `const enum` -> a union of string literals, or `const Level = {...} as const`
  with `type Level = (typeof Level)[keyof typeof Level]`. Enums emit code and Node refuses them.
- `namespace N {}` holding values -> an ES module. Type-only namespaces are fine. The
  `module N {}` spelling is an error in 7.0.
- `constructor(private x: T)` -> a declared field and an assignment.
- `import x = require()` and `export =` -> `import`/`export`.
- `private x` is erased and `#x` is enforced at runtime. New code uses `#x`.
- Decorators are a parse error under type stripping and are not in the standard yet. Use them
  only where a framework requires them, with a build step.

## 5. Errors

- **Throw only `Error` objects**, usually a subclass with a fixed `name` or a `code` callers
  can branch on. A thrown string has no stack and fails `instanceof Error` (`only-throw-error`).
- **A caught value is `unknown`.** Narrow before reading it: `error instanceof Error`, or
  `Error.isError(error)` (ES2026) when errors may cross realms.
- **Wrap with `cause`:** `throw new ConfigError("cannot read config", { cause: error })`.
  Rethrowing a vaguer error without it destroys the diagnosis.
- **Never drop an error silently.** `catch {}`, `.catch(() => {})` and `void promise` on a
  promise that can reject each lose it. Where ignoring is right, a one-line comment says why.
- **Catch where something can be done** (retry, fall back, translate at a boundary, report at
  the top). A `try` around every call that logs and continues hides the failure from callers.
- **Results as values** (`{ ok: true; value } | { ok: false; error }`) fit where every caller
  branches on an expected outcome: parsing, validation, a lookup that can miss. Elsewhere
  exceptions are the language's error channel, and the standard library throws.
- No defensive checks for states the types rule out (`no-unnecessary-condition`).

## 6. Async

- **No floating promises.** Every promise is awaited, returned, passed to a combinator, or
  discarded on purpose with `void` plus a reason. An unhandled rejection ends a Node process
  (`no-floating-promises`).
- **No async function where the caller ignores the result:** `array.forEach(async ...)`, an
  async event listener or timer callback. The caller neither waits nor catches. Use `for...of`
  with `await`, or `Promise.all(items.map(...))` (`no-misused-promises`).
- **`return await` inside `try`.** A bare `return promise` there skips the `catch` and runs
  `finally` early (`return-await`).
- **Start together, await together.** `const a = f(); const b = g(); await a; await b;` leaves
  `b` unobserved while `a` is pending, and its rejection is unhandled. Use `Promise.all`, which
  rejects on the first failure, or `Promise.allSettled` when every outcome matters.
- **An `await` in a loop is right when order matters** or each step depends on the last.
  Parallelise only independent work, and bound it: `Promise.all(urls.map(fetch))` over a few
  thousand items opens a few thousand requests. Use a few workers over a shared iterator.
- **Cancellation is an `AbortSignal` parameter** passed down to `fetch`, timers and child work.
  `AbortSignal.timeout(ms)` and `AbortSignal.any([a, b])` replace `Promise.race` timeouts,
  which leave the work running and the timer armed.
- **An `await` is where other code runs.** Check-then-act across it races: two callers both
  miss a cache and both load. Cache the promise, and remove it when it rejects.
- **Cleanup:** `try/finally`, or `using` / `await using` (5.2) for anything with
  `Symbol.dispose`/`Symbol.asyncDispose`. Both run on Node 24 and 26, under type stripping too.

## 7. Modules and config

- **ESM everywhere:** `"type": "module"` in Node packages, `import`/`export` in source.
  `require(esm)` works on every supported Node line, so a library can ship ESM only when its
  module graph has no top-level `await`.
- **`verbatimModuleSyntax`:** type-only imports say `import type` or `import { type T }`. Under
  type stripping a missing `type` fails at runtime.
- **Relative imports carry the real extension.** Code Node runs imports `./x.ts`, with
  `rewriteRelativeImportExtensions` (5.7) so `tsc` emits `./x.js`. A bundled app uses
  `moduleResolution: "bundler"`.
- **Aliases are `#` subpath imports** in `package.json` `imports` (`"#/*": "./src/*"`, the `#/`
  form from 6.0), which Node and `tsc` both resolve. `baseUrl` is gone in 7.0, and `paths`
  exists only in the compiler, so emitted code still fails to resolve at runtime. Only
  relative specifiers get their extension rewritten on emit, so a package that emits keeps
  cross-directory imports relative or maps `#` to its output.
- **Config by project type** (full files in `references/lints.md`):
  - Node app or script: `module: "nodenext"`, `target: "esnext"`, `erasableSyntaxOnly`,
    `rewriteRelativeImportExtensions`, `verbatimModuleSyntax`, `types: ["node"]`.
  - Bundled app: `module: "esnext"`, `moduleResolution: "bundler"`, `noEmit`,
    `verbatimModuleSyntax`.
  - Library: `module: "node18"` or newer, `target` at the lowest runtime supported,
    `declaration`, `declarationMap`, `rootDir`/`outDir`, optionally `isolatedDeclarations`.
- State the options the project depends on (`strict`, `module`, `target`, `types`, `rootDir`)
  even where they match the default. Defaults moved in 6.0 and `target` floats.

## 8. Toolchain

- **`tsc` from `typescript@7` is the Go compiler.** It type checks, emits JS and declarations,
  and has watch, build and incremental modes. It has no programmatic API in 7.0, so tools that
  import `typescript` (typescript-eslint, framework template checkers) need TypeScript 6
  installed beside it. `references/lints.md` has the side-by-side recipe.
- **Lint with types:** typescript-eslint's `strictTypeChecked` and `stylisticTypeChecked`
  presets plus the opt-in rules in `references/lints.md`, or oxlint `--type-aware`, which is
  built on the TS 7 checker. Rule names in this skill are typescript-eslint's.
- **Tests:** `node:test` with `node:assert/strict` needs nothing installed and runs `.ts`
  directly. Vitest 5 where the project has Vite or wants mocking and type tests.
- **Libraries:** build with tsdown (tsup is unmaintained and points to it). `package.json` has
  `"type"` and an `exports` map with `"types"` first and `"default"` last. Run `publint` and
  `attw` before publishing.
- **Running TypeScript:** `node file.ts` on Node 24 and 26 when the code is erasable, with no
  `ts-node`, `tsx` or flag. Node ignores `tsconfig.json`, checks no types and refuses `.ts`
  under `node_modules`, so CI still runs `tsc`.

## 9. Standard library

Gate each of these on the project's `lib` and oldest runtime, the way Rust code gates on its
MSRV. `references/modern.md` has both for every entry. In place of lodash and hand-rolled
helpers:

- arrays: `toSorted`, `toReversed`, `with`, `findLast`, `at(-1)`, `Object.groupBy`,
  `Map.groupBy`, `Array.fromAsync`
- iterators and sets: `.values().filter(..).map(..).toArray()` with no intermediate array,
  `union`/`intersection`/`difference`/`isSubsetOf`
- maps: `getOrInsert`/`getOrInsertComputed` instead of has-then-set (Node 26)
- promises: `Promise.try`, `Promise.withResolvers`, `AbortSignal.timeout`/`any`
- values: `structuredClone` instead of a JSON round trip, `Object.hasOwn`, `RegExp.escape`,
  `Error.isError`
- time: `Temporal` (Node 26, current browsers) instead of `Date` arithmetic or moment
- Node built-ins: `fetch`, `WebSocket`, `node:test`, `--watch`, `--env-file`, `node --run`

## 10. Stale knowledge

Models get these wrong. Check `references/modern.md` and `references/lints.md` before relying
on memory about a version, a flag or a rule.

- `tsc` is the native compiler since 7.0. `tsgo` and `@typescript/native-preview` are the
  retired preview, and nightlies are `typescript@next`.
- `esModuleInterop` and `allowSyntheticDefaultImports` are always on. `baseUrl`,
  `moduleResolution: "node"`/`"node10"`/`"classic"`, `target: "es5"`, `downlevelIteration`,
  `module: "amd"`/`"umd"`/`"system"` and `module Foo {}` are errors in 7.0.
- `strict` is the default, `types` defaults to `[]` (name `"node"` and friends explicitly), and
  `rootDir` defaults to the tsconfig's directory.
- ESLint config is `eslint.config.mjs` with `defineConfig` from `eslint/config`.
  `tseslint.config()` is deprecated, and typed linting is `projectService: true`.
- `import x from "./data.json" with { type: "json" }`. The `assert` form is an error.
- Zod 4 is the `zod` root import, and `zod/v3` is the legacy API.
- Node's `--experimental-transform-types` was removed in 26, so nothing built in runs enums.
- Not usable yet: the `es2026` target and lib, `import source` and the new compiler API are 7.1
  (RC). `Math.sumPrecise` and `Iterator.zip` are not in Node 26.

## 11. Reviewing code

A review that invents problems costs the author time and teaches them to ignore you.

1. **A pattern match is a candidate.** Read the code around every grep hit or lint before
   calling it wrong. Most `as const`, many `as` and `!` with a stated invariant, an `await` in a
   loop, and a `void` with a comment are right in good code.
2. **State what goes wrong, concretely,** with how to trigger it. "`publish` returns before any
   send finishes, so it reports 0 and a rejected send is an unhandled rejection" is a finding.
   "Avoid async forEach" is a rule name. Reproduce it when that's cheap.
3. **Rank by consequence:** crashes and data loss (unhandled rejections, lost writes), then
   wrong results, then unchecked input and type holes (`any`, assertions on parsed data), then
   API shape that is costly to change, then idiom. Report in that order.
4. **Separate defects from preferences.** `interface` vs `type`, `#x` vs `private`, type-only
   import style, result types vs exceptions, a schema library vs hand-written narrowing are the
   repo's call. Offer them as optional.
5. **Fixes keep behaviour** unless the behaviour was the bug, and leave `tsc`, the tests and
   the linter green without loosening any of them. Run them.
6. **Say what's good.** "This assertion is correct because the regex was tested on the line
   above" is a useful result. List what wasn't covered.

For a whole package or monorepo, follow `references/audit.md`, which makes coverage systematic.

## Before handing code back

- `tsc` is clean with the project's own config and compiler, tests pass, the linter is clean,
  and no option, rule or assertion was loosened to get there (section 1).
- Every claim made about it (a cast is safe, a value can't be undefined, a catch runs, the
  version it needs) was checked.
- Nothing from outside is typed by assertion. It is parsed, and `any` does not leak.
- Every promise is awaited, returned or discarded with a reason. No async callback where a
  sync one is expected. `return await` inside `try`.
- Thrown values are `Error`s with `cause` where they wrap, and no error is dropped silently.
- Every `as` and `!` added has a one-line reason, and unions are matched exhaustively.
- Syntax is erasable, imports carry extensions and `type`, and nothing newer than the project's
  compiler, `lib` or runtime is used.

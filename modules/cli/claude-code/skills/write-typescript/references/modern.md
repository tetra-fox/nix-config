# Modern TypeScript and JavaScript features and the idioms they replace

Versions from the TypeScript release notes, the Node.js docs and the TC39 finished-proposals
list as of 2026-12-16: TypeScript 7.0.2 stable (7.1 at RC), Node 26 LTS (24 and 22 in
maintenance). Check a project's `typescript` version, `target`/`lib` and oldest runtime before
suggesting any of these.

## Language and compiler

| Feature | Since | Replaces / note |
|---|---|---|
| `satisfies` | 4.9 | A `: T` annotation that widens, or an `as T` that stops checking. |
| `const` type parameters | 5.0 | `as const` at every call site. |
| `moduleResolution: "bundler"` | 5.0 | `node`/`node10` in bundled apps. Allowed with `module: "commonjs"` since 6.0. |
| `verbatimModuleSyntax` | 5.0 | Guessing which imports are elided. Type-only imports must say `type`. |
| Standard decorators | 5.0 | `experimentalDecorators`. Still not erasable, see "Not available yet". |
| `using` / `await using` | 5.2 | `try/finally` around a resource. Runs on Node 24 and 26 **[verified]**. |
| `NoInfer<T>` | 5.4 | A second type parameter added only to block inference. |
| Inferred type predicates | 5.5 | Hand-written `(x): x is T =>` on simple filters. `filter(Boolean)` still narrows nothing **[verified]**. |
| `isolatedDeclarations` | 5.5 | Declaration emit that needs the whole checker. Exported signatures become explicit. |
| Regex literal syntax checking, `${configDir}` in tsconfig | 5.5 | - |
| `--noCheck`, `--noUncheckedSideEffectImports`, `--strictBuiltinIteratorReturn`, `IteratorObject` types | 5.6 | - |
| `--rewriteRelativeImportExtensions` | 5.7 | Writing `./x.js` to import `./x.ts`. Relative `.ts`/`.tsx`/`.mts`/`.cts` specifiers only: a `.ts` import through a `#` alias is TS2877 **[verified]**. |
| `es2024` target and lib | 5.7 | - |
| `--erasableSyntaxOnly` | 5.8 | Errors on enums, namespaces with runtime code, parameter properties, `import =`, `export =` (TS1294) **[verified]**. |
| `require()` of ESM under `module: "nodenext"`, `module: "node18"`, `--libReplacement` | 5.8 | - |
| Return-branch checking in conditional returns | 5.8 | - |
| Minimal `tsc --init` | 5.9 | The wall of commented options. |
| `import defer * as ns` | 5.9 | Namespace form only, `module: "preserve"`/`"esnext"` only. TC39 stage 3. |
| `module: "node20"` | 5.9 | Allows `require(esm)`, implies `target: "es2023"`. |
| `#/` subpath imports | 6.0 | `baseUrl` and `paths` aliases. Resolves on Node 24 and 26 **[verified]**. |
| `es2025` target and lib | 6.0 | `RegExp.escape`, `Promise.try`, iterator and `Set` methods leave `esnext`. |
| `Temporal` and `Map.getOrInsert` types | 6.0 | In `lib: "esnext"`. |
| `dom` lib includes `dom.iterable` and `dom.asynciterable` | 6.0 | Listing them separately. |
| `--stableTypeOrdering`, `--ignoreConfig` | 6.0 | Type ordering is always stable in 7.0. |
| **Native (Go) compiler**, LSP language server, rebuilt `--watch` | **7.0** | 8 to 12 times faster full builds. No new language features. |
| `--checkers` (default 4), `--builders`, `--singleThreaded` | 7.0 | The first two are experimental. |

## Defaults since 6.0

Inherited by 7.0. A tsconfig written before 6.0 changes meaning when the compiler is upgraded.

| Option | Default |
|---|---|
| `strict` | `true` |
| `module` | `esnext` |
| `target` | the latest stable ES edition, floating (currently `es2025`) |
| `types` | `[]`. Name each global types package (`["node"]`). `["*"]` restores the old behaviour and is an opt-out. |
| `rootDir` | the tsconfig's directory. An emitting project with sources in `src/` sets it (TS5011) **[verified]**. |
| `noUncheckedSideEffectImports` | `true`. `import "./missing"` is an error. |
| `libReplacement` | `false` |

`tsc --init` (7.0.2) **[verified]** writes: `module: "nodenext"`, `target: "esnext"`,
`types: []`, `strict`, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes`,
`verbatimModuleSyntax`, `isolatedModules`, `noUncheckedSideEffectImports`,
`moduleDetection: "force"`, `skipLibCheck`, `sourceMap`, `declaration`, `declarationMap`,
`jsx: "react-jsx"`.

## Standard library

`lib` is the lowest `lib` setting whose types include the API in `tsc` 7.0.2. Node is the first
release with it where the Node docs or V8 notes say, otherwise the lines it was run on.

| API | Edition | `lib` | Node | Replaces |
|---|---|---|---|---|
| `Array.prototype.at`, `Object.hasOwn`, `Error` `cause` | ES2022 | `es2022` | 24, 26 **[verified]** | `xs[xs.length - 1]`, `hasOwnProperty.call`, error-wrapping libraries |
| `toSorted`, `toReversed`, `with`, `findLast` | ES2023 | `es2023` | 24, 26 **[verified]** | `[...xs].sort()`, lodash `findLast` |
| `Object.groupBy`, `Map.groupBy`, `Promise.withResolvers` | ES2024 | `es2024` | 24, 26 **[verified]** | lodash `groupBy`, the deferred-promise helper |
| Iterator helpers (`map`, `filter`, `take`, `toArray`, ...) | ES2025 | `es2025` | 24, 26 **[verified]** | Spreading an iterator into an array to map it |
| `Set` methods (`union`, `intersection`, `difference`, `isSubsetOf`, ...) | ES2025 | `es2025` | 24, 26 **[verified]** | lodash `union`/`difference` |
| `Promise.try` | ES2025 | `es2025` | 24, 26 **[verified]** | `new Promise((resolve) => resolve(f()))` |
| `RegExp.escape` | ES2025 | `es2025` | 24.0 | `escape-string-regexp` |
| Import attributes, JSON modules | ES2025 | - | - | `assert { type: "json" }`, an error in 7.0 |
| `Array.fromAsync` | ES2026 | `esnext` | 24, 26 **[verified]** | A `for await` loop that pushes |
| `Error.isError` | ES2026 | `esnext` | 24.3 | `instanceof Error` across realms |
| `Map.getOrInsert`, `getOrInsertComputed` | ES2026 | `esnext` | 26.0 | `if (!m.has(k)) m.set(k, v)` then `m.get(k)!` |
| `Uint8Array` `toBase64`/`fromBase64`/`toHex` | ES2026 | `esnext` | 25.0 | `Buffer.from(..).toString("base64")` in portable code |
| `Iterator.concat` | ES2026 | none in 7.0.2 **[verified]** | 26.0 | Generator that yields from each |
| `Temporal` | ES2027 (stage 4) | `esnext` | 26.0 | `Date` arithmetic, moment, most date-fns use. Chrome 144, Firefox 139, Safari 27.3, Deno 2.7, Bun 1.4.0. |
| `structuredClone`, `AbortSignal.timeout`, `AbortSignal.any` | web platform | `dom` or `@types/node` | 24, 26 **[verified]** | `JSON.parse(JSON.stringify(x))`, `Promise.race` timeouts |

## Node

| Feature | Since | Note |
|---|---|---|
| Type stripping (`node file.ts`) | flag in 22.6, default in 23.6/22.18, stable in 25.2/24.12 | Opt out with `--no-strip-types`. |
| `require(esm)` | unflagged 22.12/20.19, stable 25.4 | Top-level `await` in the graph is `ERR_REQUIRE_ASYNC_MODULE`. |
| `node:test`, `--watch` | stable | `node --test` finds `*.test.ts` under type stripping **[verified on 26.14]**. |
| `--env-file`, `process.loadEnvFile` | stable 24.10/22.21 | `dotenv`. |
| `fetch` | stable 21 | `node-fetch`, `axios` for plain requests. |
| `WebSocket` client | stable 22.4 | `ws` for clients. |
| `node --run` | - | `npm run` for plain scripts. |
| `Temporal` on by default | 26.0 | - |

What type stripping does with TypeScript-only constructs:

- Enums, namespaces with runtime code, parameter properties and import aliases fail with
  `ERR_UNSUPPORTED_TYPESCRIPT_SYNTAX`. Decorators are a parse error. `.tsx` is unsupported.
- Import specifiers need their extension (`./file.ts`), in `require()` too.
- Type imports need the `type` keyword or they fail at runtime.
- `tsconfig.json` is ignored: no `paths`, no downlevelling, no type checking.
- `.ts` files under `node_modules` are refused.
- `--experimental-transform-types` was removed in 26.0.

## Not available yet (don't suggest on stable)

- `es2026` target and lib, `import source` / `import.source()`, import attributes on ambient
  modules, the new compiler API (`typescript/sync`, `/async`, `/ast`), content mappers,
  `--disableDynamicImportExtensionRewriting`: TypeScript 7.1, at RC.
- A programmatic API or language-service plugins in TypeScript 7.0. Vue, MDX, Astro, Svelte and
  Angular template checking stay on 6.0.
- `Math.sumPrecise` (ES2026) and `Iterator.zip` (ES2027): not in Node 26 **[verified]**.
- Decorators as erasable or standard syntax: stage 2.7 at TC39, a parse error under Node's type
  stripping.
- Source phase imports and `import defer` in runtimes: stage 3.

## Outdated idioms to flag

- `enum` -> a union of literals or an `as const` object. `namespace` -> ES modules.
  Parameter properties -> declared fields.
- `import x = require("x")`, `import * as x from "x"` for a CommonJS default -> `import x from
  "x"` (interop is always on).
- `baseUrl`/`paths` aliases -> `#` subpath imports.
- `"moduleResolution": "node"` -> `nodenext` or `bundler`.
- `// @ts-ignore` -> fix the type. Where a suppression is the transitional exception,
  `@ts-expect-error` with the reason (`ban-ts-comment`).
- `catch (e: any)` or `(e as Error)` -> `unknown` and a narrowing check.
- `(x): x is T =>` on a plain filter -> inferred predicate.
- `Promise.race` with a timer -> `AbortSignal.timeout`.
- `ts-node`, `tsx`, `nodemon` for erasable code on current Node -> `node file.ts`, `node --watch`.
- `tsup` -> tsdown. `tseslint.config()` -> `defineConfig`. `.eslintrc` -> `eslint.config.mjs`.
- `import { z } from "zod/v3"` in new code -> `zod` (v4).
- `moment`, `Date` arithmetic -> `Temporal` where the runtimes have it.
- `lodash` `groupBy`, `uniq`, `cloneDeep`, `sortBy` on a copy -> the built-ins above.
- `dotenv`, `node-fetch`, `ws` client, `jest` for a small Node package -> Node built-ins.
- `tsgo`, `@typescript/native-preview` -> `typescript@7`.

## Sources

- RN: TypeScript release notes, https://www.typescriptlang.org/docs/handbook/release-notes/overview.html
- B70, B71: "Announcing TypeScript 7.0" and "Announcing TypeScript 7.1 RC", https://devblogs.microsoft.com/typescript/
- NODE: Node.js docs, https://nodejs.org/docs/latest/api/typescript.html and the release schedule
- TC39: finished and active proposals, https://github.com/tc39/proposals
- NPM: registry metadata for `typescript`, `@types/node` and the tools named, https://registry.npmjs.org/
- [verified]: compiled with `tsc` 7.0.2 or run on Node 24.22 and 26.14 while this was written

# Compiler and lint configuration

Facts from the TypeScript 6.0 and 7.0 release notes, `tsc --init` on 7.0.2, the Node.js docs
and typescript-eslint 8.76 with ESLint 10.17. Preset membership changes between releases:
check it, don't assume it.

## The rule

A check that is on stays on. No `strict: false`, no strict sub-flag set to `false`, no
`ignoreDeprecations`, no `types: ["*"]`, no `noUncheckedSideEffectImports: false`, no
`skipLibCheck` added to hide the project's own declaration errors, no older `typescript` pinned
to keep a removed option, no `eslint-disable` for a typed rule that found something. A
transitional exception carries a comment naming the upstream reason and a `TODO`:

```jsonc
// @acme/legacy-types 3.x declarations fail under exactOptionalPropertyTypes (their issue 412)
// TODO: turn this on when 4.0 ships
"exactOptionalPropertyTypes": false
```

## tsconfig baselines

All three typecheck on `tsc` 7.0.2 **[verified]**. Every option a project depends on is stated,
including the ones that match today's default.

Node app, script or service, run by Node from source (NODE's recommendation plus the
`tsc --init` strictness set):

```jsonc
{
  "compilerOptions": {
    "module": "nodenext",
    "target": "esnext",
    "types": ["node"],
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "erasableSyntaxOnly": true,
    "rewriteRelativeImportExtensions": true,
    "moduleDetection": "force",
    "noEmit": true
  },
  "include": ["src"]
}
```

Drop `noEmit` and add `rootDir`/`outDir` when the app ships compiled JS.

Bundled app (Vite and the like). The handbook advises against `"type": "module"` and `.mts`
here, since the bundler decides the format:

```jsonc
{
  "compilerOptions": {
    "module": "esnext",
    "moduleResolution": "bundler",
    "target": "es2022",
    "lib": ["es2022", "dom"],
    "types": [],
    "jsx": "react-jsx",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "erasableSyntaxOnly": true,
    "allowImportingTsExtensions": true,
    "moduleDetection": "force",
    "noEmit": true
  },
  "include": ["src"]
}
```

`target` and `lib` follow the browsers supported. `es2022` above is a placeholder.

Library:

```jsonc
{
  "compilerOptions": {
    "module": "node18",
    "target": "es2023",
    "lib": ["es2023"],
    "types": ["node"],
    "rootDir": "./src",
    "outDir": "./dist",
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true,
    "isolatedDeclarations": true,
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "erasableSyntaxOnly": true,
    "rewriteRelativeImportExtensions": true,
    "moduleDetection": "force"
  },
  "include": ["src"]
}
```

`target` is the lowest runtime supported. A library sets it deliberately, since the default
floats.

**Contested points:**

- **`isolatedDeclarations` and `erasableSyntaxOnly` as defaults.** Neither the handbook nor
  `tsc --init` turns them on. Node's docs recommend `erasableSyntaxOnly` for code Node runs.
  This skill recommends both. A project that relies on decorators or an existing enum-heavy API
  keeps `erasableSyntaxOnly` off and says why.
- **`skipLibCheck`.** `tsc --init` turns it on. It also skips the project's own hand-written
  `.d.ts` files, so a project that has any leaves it off. Never add it to make an error go away.
- **`noPropertyAccessFromIndexSignature`, `noUnusedLocals`, `noUnusedParameters`,
  `noImplicitReturns`.** Commented out in `tsc --init`. The unused checks overlap with lint
  rules. Enable per repo.
- **`exactOptionalPropertyTypes` with third-party types.** Some packages' declarations assume
  `x?: T` accepts `undefined`. Fix at the call site (omit the key) before considering the
  transitional exception above.

## Deprecated in 6.0, removed in 7.0

`"ignoreDeprecations": "6.0"` silences these on 6.0 only. On 7.0 each is a hard error (TS5102,
TS5108 **[verified]**). Do the migration.

| Option or syntax | Migration |
|---|---|
| `target: "es5"` | The floor is ES2015. Set `target` from the runtimes supported. |
| `downlevelIteration` (any value) | Delete it. |
| `moduleResolution: "node"`/`"node10"`/`"classic"` | `module: "nodenext"`, or `moduleResolution: "bundler"` in a bundled app. |
| `module: "amd"`/`"umd"`/`"system"`/`"none"`, `/// <amd-module>` | ES modules. A bundler produces other formats. |
| `baseUrl` | Relative imports or `#` subpath imports. The compiler's own hint, `"paths": {"*": ["./src/*"]}`, typechecks but the emitted bare specifiers do not resolve at runtime **[verified]**. |
| `esModuleInterop: false`, `allowSyntheticDefaultImports: false` | Delete them (always on). `import x = require("x")` becomes `import x from "x"`. |
| `alwaysStrict: false` | Delete it. |
| `module Foo {}` | TS1540. `namespace Foo {}` compiles, an ES module is the fix. `declare module "x"` is unaffected. |
| `import ... assert { type: "json" }` | `with { type: "json" }`. |
| `/// <reference no-default-lib="true" />` | Delete it. |
| `outFile` | Treat as gone (the release notes disagree with each other). Use a bundler. |

Also changed: `tsc file.ts` in a directory with a tsconfig is error TS5112 from 6.0. Use
`tsc -p .`, or `--ignoreConfig` for a one-off file.

After the removed options are gone, an old project usually shows these next **[verified on a
4.9-era project]**: TS5011 (`rootDir` must be set), missing Node globals (`types` is `[]`),
then the strict family (TS7006 implicit `any` parameter, TS2564 uninitialised field, TS18046
`unknown` catch variable, TS18048/TS2532 possibly `undefined`, TS2322 `null` not assignable).
Each of those is fixed in the code.

## TypeScript 7 beside TypeScript 6

`typescript@7` has no programmatic API. typescript-eslint 8.76 peers on
`typescript >=4.8.4 <6.1.0`, and framework template checkers need the 6.0 language service.
The side-by-side install from the 7.0 announcement:

```jsonc
"devDependencies": {
  "typescript": "npm:@typescript/typescript6@^6.0.2",
  "@typescript/native": "npm:typescript@^7.0.2"
}
```

Tools that `import "typescript"` get the 6.0 API (its compiler binary is `tsc6`), and
`tsc` is the native compiler. A project with no API consumer installs `typescript@^7` alone.

## ESLint and typescript-eslint

```js
// eslint.config.mjs
import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import tseslint from "typescript-eslint";

export default defineConfig({
  files: ["**/*.ts"],
  extends: [
    js.configs.recommended,
    tseslint.configs.strictTypeChecked,
    tseslint.configs.stylisticTypeChecked,
  ],
  languageOptions: {
    parserOptions: { projectService: true },
  },
  rules: {
    "@typescript-eslint/switch-exhaustiveness-check": "error",
    "@typescript-eslint/consistent-type-imports": "error",
    "@typescript-eslint/no-unsafe-type-assertion": "error",
    "@typescript-eslint/strict-void-return": "error",
  },
});
```

`tseslint.config()` is deprecated in favour of `defineConfig` from `eslint/config`.

**Where the rules this skill names live (typescript-eslint 8.76):**

- **`recommended`:** `no-explicit-any`.
- **`recommendedTypeChecked`:** `no-floating-promises`, `no-misused-promises`,
  `only-throw-error`, `prefer-promise-reject-errors`, `no-unnecessary-type-assertion`,
  `restrict-template-expressions`.
- **`strictTypeChecked` only:** `no-unnecessary-condition`, `return-await`, `no-deprecated`,
  `no-misused-spread`, `no-unnecessary-type-conversion`,
  `use-unknown-in-catch-callback-variable`, `no-confusing-void-expression`,
  `no-useless-default-assignment`.
- **`stylisticTypeChecked`:** `prefer-nullish-coalescing`.
- **In no preset (opt in):** `switch-exhaustiveness-check`, `consistent-type-imports`,
  `consistent-type-exports`, `strict-boolean-expressions`, `no-unsafe-type-assertion`,
  `strict-void-return`.
- **Deprecated rule names:** `no-empty-interface` -> `no-empty-object-type`. `no-var-requires`
  -> `no-require-imports`. `prefer-ts-expect-error` -> `ban-ts-comment`. `no-type-alias` ->
  `consistent-type-definitions`. `no-loss-of-precision`, `no-loop-func` and
  `no-restricted-imports` -> the core ESLint rules.

**Contested points:**

- **`strict-boolean-expressions`.** Catches `if (count)` on a number that may be 0. Noisy on
  existing code. Enable in new projects.
- **`no-unsafe-type-assertion`.** Flags every narrowing `as`. Pairs with the rule that each
  remaining `as` carries a reason. Existing code bases enable it per directory.
- **`switch-exhaustiveness-check` and `default`.** With its default options the rule reports a
  missing union member even when the switch has a `default`
  (`considerDefaultExhaustiveForUnions: false`) and allows a `default` on an exhaustive switch.
  The `default: return x satisfies never` form is checked by the compiler either way.
- **`consistent-type-definitions`** (`interface` vs `type`) is the repo's style choice.

## Other linters and formatters

- **oxlint 1.98:** type-aware linting is stable, through oxlint-tsgolint on the TS 7 checker.
  `--type-aware` runs the typed rules (60 of typescript-eslint's 62), and `--type-check` also
  reports compiler errors. It does not support `baseUrl`.
- **Biome 2.6:** type-aware rules sit in the opt-in `types` domain and use Biome's own
  inference. `noFloatingPromises` and `noMisusedPromises` are still nursery.
- **Formatting:** Prettier 3. Biome's formatter is about 97% Prettier compatible and defaults
  to tabs. oxfmt is pre-1.0. Use the one the repo has.

## Process

- CI runs `tsc` (with `--noEmit` when a bundler emits), the linter with types, and the tests.
  The CI job calls the same script a developer runs.
- A library also runs `publint` and `attw` (`@arethetypeswrong/cli`) on the packed tarball.
  tsdown can run both.
- The transitional exception in code is `// @ts-expect-error` followed by the upstream reason
  and a `TODO`. It fails when the error goes away. `@ts-ignore` stays silent forever
  (`ban-ts-comment`).
- Vitest 5 fails a test with an unawaited async assertion. `expectTypeOf`/`assertType` in
  `*.test-d.ts` test types (experimental).

## Sources

- RN: TypeScript release notes, https://www.typescriptlang.org/docs/handbook/release-notes/overview.html
- HB: TypeScript handbook, "Modules: choosing compiler options", https://www.typescriptlang.org/docs/handbook/modules/guides/choosing-compiler-options.html
- B70: "Announcing TypeScript 7.0", https://devblogs.microsoft.com/typescript/
- NODE: Node.js docs, "Modules: TypeScript", https://nodejs.org/docs/latest/api/typescript.html
- TSE: typescript-eslint docs, https://typescript-eslint.io/getting-started/typed-linting and https://typescript-eslint.io/rules/
- OXC: oxlint docs, https://oxc.rs/
- [verified]: compiled with `tsc` 7.0.2 while this was written

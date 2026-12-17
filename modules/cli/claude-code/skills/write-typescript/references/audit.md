# Auditing a TypeScript codebase

Use this when asked to audit, review or clean up a whole package or monorepo instead of a single
change. The point is coverage: every file is looked at for every class of problem, so the
result doesn't depend on which files happened to be opened. The judgement comes from
`SKILL.md`. This is the procedure.

## 1. Orient (read-only)

- Read the repo's own rules first: `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md`, the README.
  Its conventions (error style, `interface` vs `type`, lint set) override the generic advice.
- Note the `typescript` version (and whether TS 6 sits beside TS 7), every `tsconfig*.json`
  with its `extends` chain and project references, `package.json` `type`, `exports`, `imports`
  and `engines`, and the lint config. Advice must fit them.
- List the packages and the files in each. Separate library code, application code, tests,
  scripts and generated files: the standards differ (a `!` in a test is fine, generated code is
  not reviewed).
- Find the gate: how the project typechecks, tests and lints (package scripts, justfile, CI
  workflow). Run it once to know the starting state.
- Note what is switched off: `strict: false` or a sub-flag, `ignoreDeprecations`,
  `skipLibCheck`, `types: ["*"]`, lint rules set to `off`. Each is a finding to explain or
  remove.

## 2. Mechanical sweep

These produce candidates, not findings.

The compiler beyond the project's flags, without changing its config (flags on the command line
override the tsconfig):

```sh
tsc -p . --noEmit --noUncheckedIndexedAccess --exactOptionalPropertyTypes \
  --noImplicitOverride --noFallthroughCasesInSwitch --noImplicitReturns \
  --noUnusedLocals --noUnusedParameters --erasableSyntaxOnly
```

The typed lint rules, when the project has ESLint or oxlint: run with `strictTypeChecked` plus
`switch-exhaustiveness-check`, `no-unsafe-type-assertion` and `strict-void-return` from a
scratch config, or `oxlint --type-aware`. Read the output selectively:
`restrict-template-expressions` and `no-confusing-void-expression` are noise for most findings.

Greps worth running (count per file, then read each hit in context):

| Target | Pattern (ripgrep, `-P` for the lookarounds) |
|---|---|
| `any` | `: any\b`, `as any\b`, `<any>`, `any\[\]`, `Record<string, any>` |
| Assertions | `\bas (?!const\b)`, `as unknown as`, `<[A-Z]\w*>\w` in `.ts` files |
| Non-null | `\w!\.`, `\w!\[`, `\)!`, `\]!` |
| Suppressions | `@ts-ignore`, `@ts-expect-error`, `@ts-nocheck`, `eslint-disable` |
| Untyped input | `JSON\.parse\(`, `\.json\(\)`, `process\.env\.`, `localStorage`, `searchParams` |
| Swallowed errors | `catch \{\s*\}`, `catch \(\w+\) \{\s*\}`, `\.catch\(\(\) => (\{\}|undefined|null)\)` |
| Thrown non-errors | `throw (?!new\b)`, `reject\((?!new\b)` |
| Catch handling | `catch \(\w+: any\)`, `as Error\)`, `\.message` inside a catch |
| Async callbacks | `forEach\(async`, `\.on\([^,]+, async`, `setTimeout\(async`, `addEventListener\([^,]+, async` |
| Unawaited calls | `^\s*\w+(\.\w+)*\(.*\);$` on functions known to be async, `void \w` |
| Try and return | `return (?!await)\w.*\(` inside `try` |
| Parallelism | `Promise\.all\(`, `Promise\.race\(`, `\.map\(async` |
| Timers and aborts | `setTimeout\(`, `AbortController`, `signal` |
| Non-erasable syntax | `\benum \w`, `\bnamespace \w`, `\bmodule \w+ \{`, `constructor\((private|public|protected|readonly) `, `import \w+ = require`, `export =` |
| Module style | `require\(`, `module\.exports`, `from "\.[^"]*(?<!\.ts|\.js|\.json)"` |
| Boolean state | `is\w+: boolean` pairs, `status: string`, runs of `\?:` in one type |
| Defaults | `\|\| \{\}`, `\|\| \[\]`, `\|\| ""`, `\|\| 0` where `??` is meant |
| Stale tooling | `ts-node`, `tsx`, `tsup`, `tseslint\.config`, `\.eslintrc`, `baseUrl`, `moment`, `lodash` |

For assertions especially, group the hits by what they do (`as const`, a brand's constructor, a
view of a checked object, a DOM lookup, parsed input, a catch variable, silencing an error).
Most of a well-written package's assertions fall in the first three groups and need no further
look.

## 3. Read and classify

Read each candidate in context and put it in exactly one bucket:

- **Fine**: correct as written (an `as const` table, a `!` with a stated invariant that holds,
  a sequential `await` loop where order matters, a `void` with a reason). Count these. Don't
  list them individually.
- **Improve**: correct but weaker than it could be (a boolean pair that is one state, an enum,
  a hand-rolled helper the standard library has, a stale tool). Note the fix.
- **Wrong**: a crash, an unhandled rejection, lost data, a wrong result, unchecked external
  input, a swallowed error, a suppression hiding a real type error. Note the input or the
  sequence of calls that triggers it.

Then read for what greps can't find, file by file, focusing on the areas that matter most: the
boundaries where data enters (section 2 of `SKILL.md`), every `async` function and promise
combinator (6), error paths (5), and the public API and `exports` of a library (7, 8). Check
the claims a module's doc comments make against what its code does.

Verify anything about to be called a bug: write a failing test or a few lines run with `node`
when it's cheap. A finding with a reproduction is worth five without. Verify the code's own
claims the same way: a comment saying a value is always set, a request is cancelled or a cache
loads once is a candidate finding until a test agrees.

## 4. Report

Before changing anything, report:

```
## Findings
### Wrong
1. <file:line> <what goes wrong, concretely, and how to trigger it> -> <fix>
...
### Improve
...
## Fine
<counts per category, e.g. "41 assertions: 30 as const, 6 brand constructors, 5 listed above">
## Not covered
<what wasn't read or run>
```

Order within each section by consequence: crashes and lost data, then wrong results, then
unchecked input and type holes, then API cost, then idiom.

## 5. Fix

- One logical change per commit, in the repo's commit style. Wrong before improve.
- Keep the gate green after each fix: `tsc`, tests and lint with the project's own config. No
  flag, rule or assertion is loosened to get there.
- Behaviour-changing fixes get a test that fails before and passes after.
- Turning on a stricter flag is its own commit, with the errors it exposes fixed in the code.
- Don't mix mechanical cleanups (import order, `interface` vs `type`) with bug fixes, and don't
  make a contested style change the repo hasn't asked for.
- Changes to a published library's exported types or `exports` map are breaking: note them for
  the changelog.

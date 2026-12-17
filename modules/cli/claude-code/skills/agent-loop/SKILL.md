---
name: agent-loop
description: Run two models in a loop, an implementer and a reviewer, until the reviewer finds no violation left. Three modes. audit - audit a codebase domain by domain, each in its own git worktree. docs - the same audit over every piece of text a person reads (doc comments, code comments, README, manifest, CLI help and output, error and log messages) under the write-docs rules. build - implement an approved plan or feature phase by phase with subagents while the session only orchestrates. The reviewer makes every call and nothing is handed back to the owner. Use when asked to "audit in a loop", for a reviewer/implementer back and forth, a docs audit or docs pass in a loop, to "build this plan in a loop", "have subagents implement it, you orchestrate", to audit only the commits since a rev, to work through a list of known issues and open decisions, or to repeat this audit on a repo.
argument-hint: "[audit|docs|build] [implementer model] [reviewer model] [plan file or feature, paths, since <rev>, efforts, focus]"
---

# Agent loop

Runs `workflow.js` (next to this file) through the Workflow tool. Invoking this skill is the
opt-in to multi-agent orchestration.

The rule that shapes everything: **the reviewer makes every call.** Findings end fixed or
disputed, the reviewer closes or reopens each one, and a domain is done when the reviewer finds
no violation left. There is no "owner" or "defer" outcome, in the loop or in the report. The
round cap is only a backstop against a loop that never converges.

## Arguments

`/agent-loop [audit|docs|build] [implementer model] [reviewer model] [anything else]`

| Part | Default | Notes |
|---|---|---|
| mode | `audit` | `docs` adds `references/docs.md`, `build` adds `references/build.md`. Read the one that applies before step 1 |
| implementer model | `claude-opus-5-5[1m]` | named first |
| reviewer model | `claude-mythos-5-2[1m]` | named second |
| the rest | | free text, parsed below |

From the free text, take:

- efforts per role ("max effort reviewer, med effort implementer") -> `reviewerEffort`,
  `implementerEffort`: `low`, `medium`, `high`, `xhigh` or `max`. Unset means the session's
- a range (step 2) -> `since`
- paths or domains to look at
- a plan file or a feature description, in build mode
- a list of known issues or open decisions -> `mode: "items"` (step 5)
- a focus ("make sure the backends are generic"). A focus is one extra check: one line in
  `auditBrief` or in a domain's `focus`. It never becomes the domain split or the whole run

## 1. Orient (inline, before the workflow)

- Leave plan mode first. Agents inherit the session's permission mode, and a read-only one
  answers every round without changing a file.
- Read the repo's CLAUDE.md and README if they exist, its toolchain and its gate (justfile,
  Makefile, CI). Never create, restore or copy in a CLAUDE.md the repo lacks.
- Note what the repo says is out of scope for a change: for example, a threshold retune that
  needs corpus scores. That becomes `outOfScope`, so the reviewer leaves it out instead of
  raising something the implementer cannot settle.
- Run the gate once on the base branch. A red base gets fixed and committed before the loop
  starts, so the loop isn't blamed for it.
- Check free disk where the worktrees go (`df -h`) and free memory (`free -g`): each domain
  in flight holds a build tree and a running build.

### Guides

The agents read `guides` before they start. Pick them from the languages in scope, weighted by
lines:

```sh
git ls-files -- <paths> | while read -r f; do printf '%s %s\n' "$(wc -l < "$f")" "${f##*.}"; done | awk '{n[$2]+=$1} END {for (e in n) print n[e], e}' | sort -rn
```

A language counts when it holds about 5% of the lines or fills a domain. Data and markup
formats (JSON, TOML, Markdown) don't count.

- A language with a `~/.claude/skills/write-<language>/` skill: add its `SKILL.md` and every
  file in its `references/` to `guides`. Close names match: JavaScript, TSX and JSX use
  `write-typescript`.
- A language without one: add `{ language, out: "<scratchpad>/write-<language>.md" }` to
  `preflight`. Before the domains start, the script has the reviewer model research the
  language from primary sources and write a rules file there, and every agent reads it. Tell
  the owner in one line when the run starts ("no write-go skill, using researched rules").
  The file stays in the scratchpad until the final report. It never goes into the repo or a
  CLAUDE.md.
- Text in scope: the write-docs skill.

## 2. Scope

When the request names commits, a range, a date, "the new stuff" or a change ("the socks5
change"), the scope is that set of changes. Resolve it to a rev and pass `since`. The script
then tells the reviewers to judge only what `git diff <since>..<base>` changed in their files,
plus text a move made wrong. Domains can then list only the changed files
(`git diff --stat <since>..<base>`).

If the request leaves open whether it means the whole tree or a range, ask that one question
before anything else.

Uncommitted work that belongs in scope gets committed on the base branch first, in the owner's
commit style. Never onto a new branch.

## 3. Split into domains

List every file in scope with its line count, then group the files into domains, one subsystem
each. Size them by the repo: 8,000 to 15,000 lines per domain works with a 1M-context
reviewer, a few thousand with a smaller one. Keep tests with what they test unless the test
suite is big enough to be a domain of its own. Every file belongs to exactly one domain, so
nothing goes unread. Give each domain:

- `key`: short kebab-case, also used for the worktree and branch name
- `files`: the paths in scope
- `focus`: one sentence on what is most likely to be wrong there (hostile input in parsers,
  cancel and deadline paths in an engine, exit status and output in a program, tests that would
  pass on broken code)
- `gate`, `testGate`: only when this domain needs different commands, such as another dev shell

## 4. One worktree per domain

Implementers edit in parallel, so each domain gets its own worktree and branch, outside the repo
on a disk with room for a build per worktree (not a tmpfs). The prefix is the mode: `audit`,
`docs` or `build`.

```sh
mkdir -p ../<repo>-<prefix>
for d in <keys>; do git worktree add -q ../<repo>-<prefix>/$d -b <prefix>/$d <base>; done
```

Copy the locally excluded instruction files that exist (a CLAUDE.md or `.claude/` listed in
`.git/info/exclude`) into each worktree. The exclude file is shared, so the copies stay out of
commits.

### Core caps

`concurrency` (default 5) is how many domains the script keeps in flight. Each one builds and
runs tests, and every build tool sizes itself to the whole machine by default. Cap each
worktree to its share: cores divided by `concurrency`, whatever the number of domains.

```sh
jobs=$(( $(nproc) / <concurrency> )); [ "$jobs" -ge 1 ] || jobs=1
```

Where the tool reads an untracked config file, write one per worktree and list it in
`.git/info/exclude`, so runs already in flight pick it up. For cargo:

```sh
for d in ../<repo>-<prefix>/*; do
  mkdir -p $d/.cargo $d/.config
  printf '[build]\njobs = %s\n\n[env]\nRUST_TEST_THREADS = "%s"\n' $jobs $jobs > $d/.cargo/config.toml
  printf '[profile.default]\ntest-threads = %s\n' $jobs > $d/.config/nextest.toml
done
printf '/.cargo/\n/.config/\n' >> .git/info/exclude
```

When the repo tracks those paths, or for any other tool, set the cap in the gate commands:

| Tool | Cap |
|---|---|
| cargo | `CARGO_BUILD_JOBS=$jobs`, `RUST_TEST_THREADS=$jobs`, `NEXTEST_TEST_THREADS=$jobs` |
| vitest, jest | `--maxWorkers=$jobs` |
| playwright | `--workers=$jobs` |
| go | `go build -p $jobs`, `go test -p $jobs -parallel $jobs` |
| make, ninja | `-j$jobs` |

### Probe

Before the run, check that both models resolve at the efforts asked for and that their agents
can write and commit:

```
cp -L ~/.claude/skills/agent-loop/probe.js <scratchpad>/agent-loop-probe.js   # then Read it
Workflow({ scriptPath: "<scratchpad>/agent-loop-probe.js", args: {
  dir: "<one worktree>", agents: [
    { role: "implementer", model, effort }, { role: "reviewer", model, effort } ] } })
```

Each agent writes a file, commits it and removes both. Go on only when every entry has
`ok: true`. A `refusal` names what blocked it, usually the permission mode.

## 5. Run the workflow

```
cp -L ~/.claude/skills/agent-loop/workflow.js <scratchpad>/agent-loop.js   # then Read it
Workflow({ scriptPath: "<scratchpad>/agent-loop.js", args: {
  mode: "audit", project, root, base, prefix, since,
  implementer, reviewer, implementerEffort, reviewerEffort, maxRounds: 20, concurrency: 5,
  auditBrief, fixBrief, closeBrief, guides: [...], preflight: [...],
  gate: [...], testGate: [...], outOfScope, domains: [...]
}})
```

The Workflow tool refuses a `scriptPath` that resolves into the nix store, where the skill is
installed. So copy the script into the session's scratchpad first, and Read the copy so the
session can load it. Keep the copy until the final report: a resume or a follow-up run needs
it. Pass `args` as a JSON object, never as a string, and leave out the optional ones that
don't apply.

The three briefs for a code audit (`references/docs.md` has the ones for text):

- `auditBrief`: "Audit the files in scope systematically: orient, run the mechanical sweep the
  guides describe (extra lints, greps), then read every candidate in context and read each file
  for what a sweep misses. A pattern match is a candidate. It becomes a finding once it says
  concretely what goes wrong and how to trigger it. Reproduce it (a failing test or a small
  program, then discard it) when that is cheap. Doc and comment findings count when a doc claims
  more than the code does or breaks the project's documentation rules."
- `fixBrief`: "Fix root causes. A behaviour-changing fix comes with a test that fails before it
  and passes after."
- `closeBrief`: "root cause, a test that fails without it, docs and comments in the project's
  voice"

A change to the loop itself goes in `workflow.js`. The briefs stay in this skill.

### Gates

| Arg | Runs | Holds |
|---|---|---|
| `gate` | in every implementer round | the fast checks: format, lint, build |
| `testGate` | once the reviewer is satisfied with a domain, and again only if later rounds commit | the test suite and anything else slow |

A test-gate failure gets a root-cause fix, and the reviewer rules on that fix. Use the repo's
own targets, so each gate is defined in one place, and run them through the repo's dev shell
(`nix develop -c just lint`): tools like `just` may not be on PATH in a worktree. Split a
target only to drop a step a worktree can't run.

### Items mode

For a list of known issues and open decisions (a status file, a TODO list), pass
`mode: "items"` and give each domain `items`, its share of the list. The reviewer verifies each
item and decides it: act, with the option it chose, or drop, with the reason. Each domain's
`decisions` in the result say how every item ended. Update the status file from them.

### While it runs

Implementers commit unsigned (`git -c commit.gpgsign=false`) because parallel signing would
raise a 1Password prompt per commit. Step 6 signs what lands. Tell the owner this when the run
starts. Report what is happening when asked. Never predict the results.

The script stops a domain at once, with the reason in `stalled`, when a round makes no commits
and disputes nothing, when two rounds in a row leave the same findings open, when the test gate
stays red, or when an agent call fails twice.

## 6. Bring it home

The tool result is the report data. Each domain has `rounds`, `satisfied`, `stalled`, `counts`,
`commits`, `fine`, `not_covered` and its `open` findings. `outsideDomain` and `notCovered`
collect the leftovers of every domain, and `researched` lists the rules files the preflight
wrote.

1. **Unfinished domains.** For each domain with `satisfied: false`, read `stalled`, fix the
   cause (permission mode, a gate that can't run, a missing tool), then resume the workflow
   (`resumeFromRunId`) or run that domain again. Its open findings are never handed to the
   owner.
2. **Integrate in a scratch worktree** cut from the base
   (`git worktree add ../<repo>-<prefix>/_land -b <prefix>/_land <base>`). Cherry-pick each
   domain in order (`git cherry-pick <base>..<prefix>/<key>`). When several domains fixed the
   same thing, keep the best fix and skip the others. Resolve conflicts keeping both intents,
   and if one fix makes another wrong, fix that too.
3. **Run the full gate there**, with everything the loop's gates left out: the whole test
   suite, e2e and browser specs. A failure is a bug in the merge or in a fix. Bisect it over
   the picked commits and fix the cause in a new commit.
4. **Leftovers.** Every `outsideDomain` item and every `notCovered` area goes into a follow-up
   run in worktrees cut from `_land`: the `outsideDomain` items as one sweep domain in items
   mode, the uncovered files as an audit domain. Pick their commits too. Repeat until a run
   comes back with both lists empty. Nothing is left as "still open".
5. **Squash** as `~/.claude/CLAUDE.md` asks: one commit per domain, or per group of fixes that
   would be reviewed or reverted together, with a subject of 50 characters or fewer. With the
   picked commits grouped in order, each squashed commit is the tree at the end of its group on
   top of the squashed commit before it:
   `new=$(git commit-tree -S -p <previous> -m '<subject>' <last commit of the group>^{tree})`.
   `commit-tree` signs only with `-S`.
6. **Land** on the base from the main checkout: `git merge --ff-only --autostash <new>`.
   `--autostash` carries a dirty tree across. If the base moved during the run, rebase `_land`
   onto it and run the gate again first.
7. **Check signatures** with `git cat-file commit <hash> | grep -q gpgsig` for each landed
   commit. `git log --format=%G?` fails on a machine with no `allowedSignersFile`.
8. **Clean up**: the worktrees and branches (`git worktree remove`, `git branch -D`), the lines
   added to `.git/info/exclude`, and at the very end the scratchpad copies.

A change that is judged by eye or ear (UI, rendering, motion, audio) does not land. Its domain
stays on its branch and worktree until the owner has looked, and the report says where it is
and how to see it.

## 7. Report

- per domain: findings by severity, fixed, disputed and upheld, rounds, and what the reviewer
  judged fine
- what landed: the commit list, and the base commit the run covered, so a later run can pass
  it as `since`
- what waits on a branch for the owner to look at, if anything
- which guides were used, and which rules files were researched
- "not pushed"

The report ends there. No push command, no offer to open a PR, no closing question.

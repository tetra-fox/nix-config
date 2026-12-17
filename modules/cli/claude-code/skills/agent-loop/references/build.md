# Build mode

Implements a plan with the loop of SKILL.md: the session orchestrates and subagents do all the
building. The implementer builds one phase, the reviewer checks the result against the plan and
rules until no violation remains, then the next phase starts. Everything in SKILL.md applies
except the domain split and the per-domain worktrees. This file gives what differs.

## Plan and phases

- The plan is a file the agents can read. Given a feature description instead, write the plan
  into the scratchpad first: what gets built, in phases, with what must exist at the end of
  each. Make its open calls now and list them in the report. Nothing goes back to the owner
  as a question.
- Phases come from the plan, in its order. Each is one reviewable diff that leaves the gate
  green. Split a phase that is larger than that.
- `domains` holds the phases:
  - `key`: short kebab-case
  - `task`: the plan section it covers and what must exist when it is done
  - `files`: optional, where the phase is expected to work
  - `focus`: what is most likely to go wrong in it
  - `gate`, `testGate`: optional, the checks only this phase needs
- A check against a baseline (rendered frames compared, output diffed against a recording)
  goes in that phase's `gate`. Capture the baseline from the base into the scratchpad before
  the run, and give the gate the command that compares against it.

## Worktree and args

One worktree and one branch for the whole build, since each phase builds on the one before:

```sh
git worktree add -q ../<repo>-build -b build <base>
```

- `mode: "build"`, `plan`: the plan's absolute path
- `root`: the worktree itself. `prefix`: the branch, `build`
- `auditBrief`: the code brief of SKILL.md. The script already tells the reviewer to check the
  diff against the phase
- `fixBrief`, `closeBrief`, `guides`, `preflight`, `gate`, `testGate`, `outOfScope`: as in
  SKILL.md
- `concurrency` has no effect: one phase runs at a time, so builds get every core

Run the probe of SKILL.md step 4 in this worktree first.

## Result

Each phase comes back like a domain, plus:

| Field | Description |
|---|---|
| `built` | what the phase delivers, as the reviewer confirmed it by reading or running |
| `decisions` | the calls the implementer made where the plan left room |
| `skipped` | on a later phase, the earlier phase that did not converge |

A phase that does not converge ends the run. Read its `stalled`, fix the cause and resume
(`resumeFromRunId`).

## Bring it home

SKILL.md step 6 with one branch: no cherry-picking between domains. Run the full gate in the
build worktree, send `outsideDomain` and `notCovered` through the follow-up run, then squash
into one commit per feature, or per phase when a phase would be reviewed or reverted on its
own.

A build that changes anything judged by eye or ear waits on its branch for the owner. Say how
to run it from the worktree.

## Report

Say what exists from each phase's `built`, never from the plan's wording: a plan's claim that
the reviewer did not confirm is not in the report. List every entry of `decisions` in a line,
so the owner can overrule it.

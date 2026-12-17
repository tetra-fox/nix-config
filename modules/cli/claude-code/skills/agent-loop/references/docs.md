# Docs mode

The audit of SKILL.md over text: doc comments, code comments, README, manifest, CLI help and
output, error and log messages. Everything in SKILL.md applies. This file gives what differs:
orienting, the domains, the measured targets, and the briefs and guides passed as `args`.
`prefix` is `docs`.

## Orient

- Load the write-docs skill.
- If the project has no `.claude/docs-voice.md`, run write-docs' "Learn the voice from the
  field first" inline now and write the measured targets there, never into CLAUDE.md, before
  the workflow starts. Every agent judges against the same targets, so none of them should
  survey the field on its own. Copy it into each worktree with the other excluded instruction
  files.
- Find the docs gate: the doc build with warnings denied, the doc tests, a README compiled as a
  doc test, and the tests that assert on printed lines or messages. Run it once on the base.
- Note anything the project keeps out of a docs change, such as wording that is behaviour only
  with a changelog entry, or text that follows a format another tool parses. That goes in
  `outOfScope`.

## Domains

Group by the text a reader meets, so one reviewer holds one voice:

- the front door: README, the manifest's description and keywords, the crate or package root
  docs, and any README compiled into doc tests
- one domain per public module, or a group of small ones: the rendered docs on everything
  exported, with their examples
- one domain per subsystem for implementation comments: the private modules' module docs,
  `//` comments, and docs on items that aren't exported
- the program's text: `--help`, printed lines and JSON keys, exit-status docs, error and log
  messages, `expect`/`assert!`/`unreachable!` messages
- the tests' comments and messages, when the suite is large

Each file's rendered docs and its comments may fall in different domains. When that happens,
give `files` with what to read in each (for example "src/grid.rs: rendered docs only") so two
implementers never edit the same lines.

### README

The README is always in scope, in the front-door domain. When it has uncommitted owner edits:

1. Copy the working copy over the README in the front-door worktree and commit it there, so the
   agents work on the owner's current text.
2. Add to that domain's `focus`: "README changes go in commits that touch nothing else."
3. When integrating, leave the README commits out.
4. After landing, write the branch's README into the main checkout
   (`git show docs/<key>:README.md > README.md`) and leave it uncommitted for the owner.

## Measured targets

The summary targets in `.claude/docs-voice.md` (length, one line, a closing period) are a
mechanical check. `~/.claude/skills/agent-loop/doc-summaries.mjs` measures the summary of every
public doc comment and lists each miss:

```sh
# rust: rustdoc json holds exactly the rendered items. the flag is unstable, and RUSTC_BOOTSTRAP lets a stable toolchain take it
RUSTC_BOOTSTRAP=1 cargo rustdoc --lib -- -Z unstable-options --output-format json
node ~/.claude/skills/agent-loop/doc-summaries.mjs --max <chars> --only <src path prefix> target/doc/<crate>.json
# typescript, javascript: exported declarations and their non-private members
node ~/.claude/skills/agent-loop/doc-summaries.mjs --max <chars> <files or dirs>
```

| Option | Description |
|---|---|
| `--max <chars>` | longest summary allowed, from the docs voice |
| `--only <prefix>` | count only items in files under this path, repeatable |

It prints one line of totals (count, median, 90th percentile, longest, wrapped, no period),
then one line per miss, and exits 1 when there is a miss. Run node through the repo's dev shell
or `nix shell nixpkgs#nodejs_24 -c node`.

- Put the exact commands for the project, with the target filled in, at the end of
  `auditBrief`. The reviewer runs them in the audit and before closing, and every miss is a
  finding.
- Run it on the base before the workflow and on the landed result after. The report shows
  both totals lines per domain with rendered docs.
- For another language, the reviewer measures summaries while reading.

## Args

- `guides`: `~/.claude/skills/write-docs/SKILL.md`,
  `~/.claude/skills/write-docs/references/docs-pass.md`,
  `~/.claude/skills/write-docs/references/comments.md`, and
  `~/.claude/skills/write-docs/references/readme.md` for the front-door domain, and the
  project's `.claude/docs-voice.md`. The language guides of SKILL.md step 1 come on top, since
  a docs fix can turn into a code fix.
- `auditBrief`: "Audit every piece of text in the files in scope under write-docs and the
  project's docs voice: rendered docs, implementation comments, README and manifest
  text, help and printed output, and error, log, expect and assert messages. Check every claim
  (a default, a unit, an error or panic condition, what a result means) against the code, and
  treat the code as the truth. A finding quotes the text, names the rule it breaks or the code
  it contradicts, and gives the replacement text. A comment that only says what the code says
  is a finding, and its fix is deleting it. Measure doc-comment summaries with: <the commands
  above>. Every miss it lists is a finding."
- `fixBrief`: "Fix the text. When the text describes the intended behaviour and the code is the
  bug, fix the code instead, with a test that fails before and passes after. A rewrite keeps
  exactly the claims the old text made, except a claim the code shows to be false. Printed lines
  and JSON are behaviour: update the tests that assert on them in the same commit and name the
  change in the note. Run write-docs' 'Before handing back' checklist over every line changed."
- `closeBrief`: "the new text is true to the code, keeps every old claim that was true, follows
  write-docs and the project's docs voice, and passes the checklist; the summary measurement
  lists no miss in scope; a code change has a test that fails without it"
- `outOfScope`: what orienting found, plus "rewording text that already follows the rules"
- `gate`: the formatter, the linter and the doc build with warnings denied, since doc lints
  and formatting run on comments too
- `testGate`: the doc tests and the tests that assert on printed lines or messages

## Report

Add the summary totals before and after for each domain with rendered docs, and list every
change to printed output or messages.

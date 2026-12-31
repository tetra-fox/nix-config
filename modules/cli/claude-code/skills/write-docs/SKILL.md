---
name: write-docs
description: How to write and audit every piece of text a person reads in a software project, in the owner's voice and in the voice of well-regarded projects in the same field. Covers code comments, doc comments (rustdoc and the like), READMEs, crate and package metadata, CLI help and output, error and log messages, and UI copy. Use it whenever writing or editing any of these, when asked for a "docs pass", a "comment audit", a README, or to "clean up the docs/comments/copy", and before handing back any change that adds or rewrites text, even when docs are not the main task.
---

# Write docs

Every piece of text a person reads, written so they get what they came for fast and nothing
they have to wade through. The owner's `~/.claude/CLAUDE.md` holds the comment voice ("comment
voice"); this skill owns everything else about text a person reads.

| Text | Reader wants | Shape |
|---|---|---|
| Code comment | why this line is the way it is | the comment voice, or nothing |
| Doc comment | what an item is and how to use it | one-line summary, then detail paragraphs |
| README | what this is, can I use it, how | skimmable sections, tables, short bullets |
| CLI help | what a flag does | imperative phrase, then sentences in long help |
| Error / log message | what went wrong, where | lowercase clause, no period |
| UI copy | what this does | a few plain words |

Procedures live in `references/`:
- `references/comments.md`: auditing code comments (keep, rewrite, delete)
- `references/docs-pass.md`: a full documentation pass over a crate or package
- `references/readme.md`: README structure and how to model it on reference projects

## Learn the voice from the field first

Before writing docs or a README for a project, find out how the best projects shaped like it
write theirs. Memory of "how READMEs usually look" is a poor guide.

1. Pick 6 to 10 widely used projects in the same field and shape: a CLI tool next to CLI tools,
   an audio library next to audio libraries, an async client next to async clients. Check
   popularity (crates.io downloads, stars) and say which you chose and why.
2. Fetch their current text: READMEs from the repository's raw URL, crate sources from
   `https://static.crates.io/crates/NAME/NAME-VERSION.crate` into a scratch directory. Read
   them. Never build or run anything inside them.
3. Measure what numbers can show (summary length median and 90th percentile, share
   capitalized and ending in a period, which `#` sections appear, how often examples appear,
   first and second person per 1000 lines) and read for what they cannot (README section
   order, how a handle or option or error is worded, how examples are written).
4. Write the derived rules to `.claude/docs-voice.md` in the project, naming the projects and
   the measured targets, so the next session follows them without measuring again. Never write
   them into `CLAUDE.md`. If `.claude/docs-voice.md` already exists, follow it.

The owner's rules win where the field disagrees with them.

## Rules for all text

- **Say what a thing is, then stop.** No contrast framing: "x, not y", "it's not y, it's x",
  "evidence, not proof", "a dependency rather than a subproject", "the name is not proof".
  State the positive fact ("a peer names itself; `confirmed` says whether that is known").
- **Nothing that is true of every project of its kind.** A client library's caller decides
  policy; a codec crate does no I/O; a CLI takes arguments. Saying so ("Policy is the
  application's", "No I/O and no async runtime") tells the reader nothing and reads as
  padding. Write only what sets this project apart or what a reader needs to use it.
- **No possessive predicates** ("is the application's", "is the caller's to run"). Name who
  does what, or drop the sentence.
- **No "x's own y" or "of its own".** "One of the dongle's own screens" becomes "a CatPlay
  screen", "a position of its own" becomes "a position". A "no first person" fix tends to
  produce it ("our screens" turned into "the dongle's own screens"), so name the thing.
- **No guard qualifiers.** A word that only rules out a misreading nobody would make comes
  out: "in its own Bluetooth settings" becomes "in Bluetooth settings". The same goes for
  "respective", "itself" and "in question".
- **A named actor does the thing, with a plain verb.** "The dongle says no and removes that
  phone", never "a paired phone that answers the reconnect call by asking to pair again is
  turned down". No metaphor verbs or jargon ("churn", "materialize", "canonical", "the readlink
  dance").
- **The reason sits in the same sentence**, after "so", "since" or "because", and one real case
  replaces the general point ("I ran into this when I forgot a phone and it got invited right
  back in").
- **A sentence listing more than three things is a list:** bullets, or a table when each item
  has attributes (a method and its default, an option and its effect).
- **No negative tail** that restates the sentence before it ("Policy belongs to the
  application ... and the client decides none of them itself"), and no twist ending ("the same
  types have the same names and do not match"; say "are different types").
- **No prose that retells an adjacent code block.** If the code needs a caption, one plain line
  naming what comes back ("A search returns a stream of responses; a started transfer returns a
  handle."); otherwise none.
- **Name things; no placeholder phrases.** "What starts something of its own", "the rest",
  "things like that" become the actual list ("the operations: `connect`, `search`,
  `download`, `upload`").
- **Short active sentences.** Lead with the verb or the subject and keep stacked prepositional
  phrases out: "Each is given as `Config`, through the handler or as a setting of an operation"
  becomes "Set in `Config`, through the `Handler`, or per operation."
- **Show a pattern with code** when describing it takes an abstract sentence ("an operation
  with settings of its own returns a value to set up and await" becomes one line of
  `client.download(user, file).size(n).to_file(path).await`).
- **The first sentence names concrete things** a reader recognizes ("Connects to the Soulseek
  network: searches, transfers, rooms"), never an abstraction ("offers actions and reports what
  happens as events").
- **No lead-in sentence** that announces or summarizes the list or section under it.
- **No three-item lists by reflex** and no parallel triplets ("fast, reliable, simple"). If the
  real answer is two or four, write two or four.
- **Sections take the shape their content needs.** Not every section gets the same layout of
  intro, bullets and summary. Use structure only where it helps a reader find something.
- **No trailing periods on bullet fragments.** A bullet that is a full sentence keeps its period.
- **No semicolons in prose.** Split the clauses with a period or reword ("x, and y"). Semicolons
  in code (Nix attribute sets, shell) are fine.
- **Promotional and filler wording** reads as generated: "robust", "seamless", "powerful",
  "comprehensive", "production-ready" used to praise the project, "it's worth noting that",
  sentences opening on "moreover" or "additionally". Say the concrete property or cut the clause.
  The words themselves are fine in their literal sense.
- **Test and tool names say what they exercise** (`stream-check`, `chamber-probe`), never "smoke
  test" or "sanity check".
- **Headings and table headers are nouns**, the plain ones a reader expects: "Option" and
  "Description", "Exit code" and "Description", "Usage", "Limitations". Never verbs, verb
  phrases or questions ("Does", "When", "Means", "Adds", "Asked for", "What it reads", "How to
  use").
- **Present tense, current state.** No session narrative: what was tried, what changed, "now",
  "no longer", "new". Those belong in the commit message.
- **Claims come from the code.** A rewrite keeps exactly the claims the old text made. A claim
  that looks wrong is checked against the code and fixed if the code settles it, listed in the
  report if not. Never invent a rationale, a guarantee or a default.
- **Person depends on the text.** Doc comments, CLI help, error and log messages and UI copy
  have no first or second person: no I, we, us, our, you, your. Name the role instead: the
  caller, the client, the server, the user, the file. READMEs of the owner's projects, PR text
  and replies are the owner talking, see "The owner's voice".
- **When a phrase is rejected, the whole register is rejected.** Rewrite in a plainer register,
  don't swap in a synonym of the same kind. When unsure about a phrase, ask before committing it.
- **Standard boilerplate stays word for word**: license notices (the Rust "Licensed under
  either of ... at your option" block), contribution terms, legal headers. None of these rules
  apply inside them, including the one on "you".
- **ASCII only**, no em-dashes, no arrows, no curly quotes.
- **No spec section numbers, ticket ids or finding ids** in code text. Papers and specs go in a
  README's References section, with full citations.
- **Units in words** next to the number ("in seconds", "in Hz", "in bytes"), and a fraction
  says what it is a fraction of.

## Code comments

Comments follow the comment voice in `~/.claude/CLAUDE.md`. A comment exists only to carry what
the code cannot: a reason, a constraint, an invariant, an external quirk, or a line that looks
wrong on purpose. The default for anything else is deletion. `references/comments.md` has the
full decision procedure and the taxonomy of bad comments for an audit.

## Doc comments

Rendered documentation: the crate or module docs and docs on public items.

- **Summary:** one line, never wrapped, ending in a period. A capitalized noun phrase for a
  type, field, variant or constant ("Thresholds the measures are read with."); a third-person
  verb for a function ("Returns the reading of a measured file."). Aim under 60 characters.
- **Detail** goes in later paragraphs after a blank doc line, as full sentences.
- **Fields, variants, options:** terse. A default is stated once, where the project keeps its
  defaults.
- **`# Errors`** on public fallible functions and **`# Panics`** where one can happen, one
  sentence per condition, stated from the code. Async behaviour (cancel safety, what dropping
  a future does) only where the code was read for it.
- **Intra-doc links** for every type named.
- **`# Examples`** at the density the reference projects use, usually the crate root and the
  main entry points. An example compiles as a doc test (`no_run` when it would touch the
  network or a placeholder path; never `ignore` or a `text` block standing in for code), keeps
  setup in hidden lines, handles errors with `?`, uses placeholder names and hosts, and shows
  only behaviour the code establishes. Its comments follow the comment voice.
- **Crate root:** one-line summary, a short introduction, a quick-start example, then sections
  by topic.
- Docs describe the item, never one application that uses it.

## READMEs

The first thing a stranger reads. It must be skimmable in under a minute.

- The smallest README that does the job. A popular library's README is about 300 words, four
  headings and one or two code blocks; a CLI's is about 800 words, ten headings and eight code
  blocks (`references/readme.md` has the survey). Every section beyond the top block and
  Usage earns its place with content a reader could not infer from the summary; libraries
  almost never have Installation or Limitations.
- Plain section names when a section is there (Features, Usage with `### CLI` and
  `### Library`, Methodology, Limitations, References). Never clever headings ("What it
  reads", "The program").
- Tables for anything with columns (formats, options, exit codes, verdicts, feature flags).
  One-line bullets for lists of facts. A paragraph that explains is fine under about 50 words
  (the median popular README paragraph is 15).
- After the title and badges, one or two plain sentences on what it is ("A push parser for the
  HTTP 1.x protocol."). A tagline only when the project has one worth keeping; 2% of popular
  crates use one.
- Code first in Usage: a real command with real output, then the options.
- The library example is compiled as a doc test from the crate (`#[cfg(doctest)]` including the
  README) so it cannot drift.
- `references/readme.md` has the section order and how to model it on reference projects.

## CLI help, output and messages

- A flag's short help is an imperative phrase without a period ("Print each file as one line
  of JSON"); long help adds sentences after a blank line.
- Exit codes are stated: what each code means.
- Errors go to stderr as `program: what: why`, lowercase, no trailing period.
- Error types' messages (`#[error]`, `Display`) and log messages: lowercase, no trailing period,
  one consistent form across the project.
- `expect`, `assert!` and `unreachable!` messages say what holds, lowercase.
- Progress and result lines are glanceable while the program runs: a short label and the value,
  in the style of the established CLI tools in the field, not full sentences.
- Printed lines and JSON output are behaviour: a wording change is listed in the report, and
  any test asserting on the string is updated in the same commit.

## UI copy

- Say what it does in a few plain words: "Deletes old data, as set in Retention".
- Labels drop articles: "Show job", "Copy path". Sentences keep proper grammar.
- A hint stays only if it tells the user something they could not guess. No "click X" or "press
  Enter" instructions, no internal mechanics, no enumeration where a category name works.
- Single-sentence captions and notices drop the trailing period. Tool names spelled properly
  ("Nix", "FLAC").
- Titles and subtitles name the thing ("Answers", "Queries by hour"). No taglines, clauses,
  questions or prompts ("Who asks", "What your network asked"). A subtitle shows a fact the page
  doesn't show elsewhere, or is omitted.
- Formal and proper over chatty, since it is product text. No "the x's thing does this"
  narration. Prose for people goes the other way, see "The owner's voice".

## The owner's voice

For text where the owner talks to other people: READMEs of the owner's projects, PR
descriptions, replies, release notes. The reference is how the owner writes: the `activated`
README and their recent PR text. Read one before drafting.

The test for every sentence: would the owner say it out loud to someone who codes, across a
desk? "The dongle says no and removes that phone" passes. A sentence that holds its verb until
the end does not.

- "You" for the reader, "I" for what the owner did or ran into, and the software named as the
  one acting: "on cars where CatPlay can't parse the input yet", never "where I can't parse
  it".
- A fragment that reads fine beats a correct manual sentence: "Was needed for gray muted
  text.", "Open to discussing scrolling/pagination if that interests you."
- Everyday verbs: "says no", "stops chasing phones", "just sits there".
- Caps for stress ("but NOT the CatPlay UI"), a slash for near-synonyms
  ("scrolling/pagination"), asides in speaking rhythm ("and of course only if it's wanted").
- Text is as long as the occasion. A thanks is one line, and a PR line stays only if the
  reviewer needs it.
- A README is short and casual. Tables and option lists stay terse and plain.
- When the owner asks for a check of their text, flag only what a real reader would trip on: a
  wrong claim, a missing word, a broken link. Leave the phrasing and the fragments alone.

## PR descriptions and replies posted under the owner's name

Drafted for the owner to review and never posted directly (see `~/.claude/CLAUDE.md`).

- A short title. A small fix is a summary in plain paragraphs: why, how the change fixes it,
  the owner's case where it came up, and whether existing setups are affected. A feature gets
  flat lists under plain headings (Added, Behavior changes, Known limits, Testing as
  checkboxes), related lines next to each other, no sub-headings.
- Replies lead with evidence (measured numbers, captures, repro steps in a `<details>` block),
  quote the other person's line with `>` and answer each point under it.
- Sentence case and normal punctuation, since it is public prose, not a code comment. Written
  in the owner's voice. The decision goes back to the maintainer explicitly.

## Before handing back

Run this over every line of text you added or changed:

- [ ] no "x, not y" or "not y, x" framing; no lead-in sentence summarizing what follows
- [ ] headings and table headers are plain nouns ("Option", "Exit code", "Description")
- [ ] no negative tail or twist ending; patterns shown as code; the first sentence concrete
- [ ] no prose retelling a code block; no placeholder phrases; short active sentences
- [ ] table cells one phrase each, caveats as bullets under the table
- [ ] no sentence true of every project of its kind; no possessive predicates, no "x's own y",
      no guard qualifiers
- [ ] a named actor with a plain verb; the reason in the same sentence
- [ ] sentences listing more than three things turned into bullets or a table
- [ ] every claim traced to the code; no invented rationale, guarantee or default
- [ ] no promotional or filler wording, no prose semicolons; ASCII only
- [ ] no first or second person in doc comments, help, messages or UI copy; READMEs, PR text
      and replies pass the across-a-desk test
- [ ] no session narrative ("now", "no longer", "we tried", "verified on")
- [ ] summaries one line, period, under about 60 characters
- [ ] README skimmable: plain headings, tables, short bullets, compiled examples
- [ ] doc tests and the project's docs build pass (`cargo test --doc`,
      `RUSTDOCFLAGS="-D warnings" cargo doc --no-deps` or the project's equivalent)

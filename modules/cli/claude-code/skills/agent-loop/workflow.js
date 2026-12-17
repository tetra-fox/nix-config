export const meta = {
  name: 'agent-loop',
  description: 'A reviewer model and an implementer model go back and forth, per audit domain or per plan phase, until the reviewer finds no violation',
  phases: [
    { title: 'Preflight', detail: 'researches rules for each language that has no write-<language> skill' },
    { title: 'Review', detail: 'the reviewer audits each domain or phase, then rules on every answer until no violation remains' },
    { title: 'Implement', detail: 'the implementer builds, fixes or disputes, and runs the gates' },
  ],
}

// args, filled in by the agent-loop skill:
// {
//   mode: 'audit',                               // 'audit' | 'items' | 'build'
//   project: 'one line on what the project is',
//   root: '/abs/path/to/the/worktrees',          // each domain works in `${root}/${key}`. build: the one worktree
//   base: 'main',                                // the branch the worktrees were cut from
//   prefix: 'audit',                             // branches are `${prefix}/${key}`. build: the one branch
//   since: 'abc1234',                            // optional rev. only what changed in since..base is in scope
//   auditBrief: 'how the reviewer sweeps a domain and what counts as a finding',
//   fixBrief: 'what a fix must come with',
//   closeBrief: 'what the reviewer checks before closing a fixed finding',
//   reviewer: 'claude-mythos-5-2[1m]',
//   implementer: 'claude-opus-5-5[1m]',
//   reviewerEffort: 'max',                       // optional, low | medium | high | xhigh | max
//   implementerEffort: 'medium',                 // optional
//   maxRounds: 20,                               // a backstop against a loop that never converges
//   concurrency: 5,                              // domains in flight at once. build runs one phase at a time
//   guides: ['~/.claude/skills/write-rust/SKILL.md', ...],  // read before starting
//   preflight: [{ language: 'go', out: '/abs/scratchpad/write-go.md' }],  // languages with no write-<language> skill
//   gate: ['just fmt-check', 'just lint'],       // fast, run green in every implementer round
//   testGate: ['just test'],                     // optional and slow, run once the reviewer is satisfied
//   outOfScope: 'what is not a finding in this project (e.g. tunings that need corpus scores)',
//   plan: '/abs/path/to/plan.md',                // build only
//   domains: [{
//     key: 'engine', files: 'src/engine.rs, ...', focus: 'what to look hardest at',
//     gate: [...], testGate: [...],              // optional overrides, e.g. another dev shell
//     items: ['known issue or open decision'],   // items mode: the work list
//     task: 'what this plan phase builds',       // build mode: domains are the phases, in order
//   }],
// }
const A = args
const MODE = A.mode ?? 'audit'
const BUILD = MODE === 'build'
const MAX_ROUNDS = A.maxRounds ?? 20
const PREFIX = A.prefix ?? (BUILD ? 'build' : 'audit')
const CONCURRENCY = A.concurrency ?? 5

const dirOf = (d) => (BUILD ? A.root : `${A.root}/${d.key}`)
const branchOf = (d) => (BUILD ? PREFIX : `${PREFIX}/${d.key}`)
const unit = BUILD ? 'phase' : 'domain'
const PREFLIGHT = A.preflight ?? []
const GUIDES = [...A.guides, ...PREFLIGHT.map((p) => p.out)]

const FINDING = {
  type: 'object',
  properties: {
    id: { type: 'string', description: 'stable id like ENGINE-3; never reuse one' },
    severity: { type: 'string', enum: ['wrong', 'improve'], description: 'wrong = a defect: a bug, unsoundness, a reachable panic, a swallowed error, a false claim, a broken rule; improve = correct but costly, unidiomatic or harder to read than it needs to be' },
    file: { type: 'string' },
    line: { type: 'integer' },
    title: { type: 'string' },
    scenario: { type: 'string', description: 'concretely what goes wrong: the trigger and its result, or the text and how it misleads or breaks a rule' },
    fix: { type: 'string' },
  },
  required: ['id', 'severity', 'file', 'line', 'title', 'scenario', 'fix'],
}

const OUTSIDE = {
  type: 'array',
  description: 'defects seen outside your scope: another domain\'s file, code the scoped diff did not touch, a gate failure that was already red. Empty when there are none',
  items: {
    type: 'object',
    properties: {
      file: { type: 'string' },
      line: { type: 'integer' },
      issue: { type: 'string', description: 'what is wrong and how it shows' },
    },
    required: ['file', 'issue'],
  },
}

const MODE_FIELDS = {
  audit: {},
  items: {
    decisions: {
      type: 'array',
      description: 'one entry per item on the work list',
      items: {
        type: 'object',
        properties: {
          item: { type: 'string', description: 'the item, quoted or by its id' },
          decision: { type: 'string', enum: ['act', 'drop'], description: 'act = raised as the findings listed; drop = verified and needs no change' },
          reason: { type: 'string', description: 'for an open decision, the option chosen and why' },
          findings: { type: 'array', items: { type: 'string' }, description: 'ids of the findings this item became' },
        },
        required: ['item', 'decision', 'reason', 'findings'],
      },
    },
  },
  build: {
    built: { type: 'string', description: 'what this phase delivers, limited to what you confirmed by reading or running it' },
  },
}[MODE]

const AUDIT_SCHEMA = {
  type: 'object',
  properties: {
    findings: { type: 'array', items: FINDING },
    fine: { type: 'string', description: 'counts of candidates judged fine, by category' },
    not_covered: { type: 'string', description: 'what in scope you did not read or could not judge; empty when nothing' },
    outside_domain: OUTSIDE,
    ...MODE_FIELDS,
  },
  required: ['findings', 'fine', 'not_covered', 'outside_domain', ...Object.keys(MODE_FIELDS)],
}

const COMMITS = { type: 'array', items: { type: 'string' }, description: 'short hash and subject of each commit made' }

const IMPL_SCHEMA = {
  type: 'object',
  properties: {
    responses: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: { type: 'string' },
          action: { type: 'string', enum: ['fixed', 'disputed'] },
          commits: COMMITS,
          note: { type: 'string', description: 'what changed and why it is right, or why the finding is wrong, with evidence' },
          outside_scope_files: { type: 'array', items: { type: 'string' } },
        },
        required: ['id', 'action', 'commits', 'note', 'outside_scope_files'],
      },
    },
    gate_passed: { type: 'boolean' },
    gate_notes: { type: 'string', description: 'which gate commands ran and any failures' },
    outside_domain: OUTSIDE,
    blocked: { type: 'string', description: 'set only when you could not edit or commit at all: what refused, word for word' },
  },
  required: ['responses', 'gate_passed', 'gate_notes', 'outside_domain'],
}

const BUILD_SCHEMA = {
  type: 'object',
  properties: {
    start: { type: 'string', description: 'output of `git rev-parse HEAD` before your first change' },
    commits: COMMITS,
    summary: { type: 'string', description: 'what now exists, and anything the plan asked for in this phase that does not' },
    decisions: { type: 'string', description: 'each call you made where the plan left room, one line each' },
    gate_passed: { type: 'boolean' },
    gate_notes: { type: 'string', description: 'which gate commands ran and any failures' },
    outside_domain: OUTSIDE,
    blocked: { type: 'string', description: 'set only when you could not edit or commit at all: what refused, word for word' },
  },
  required: ['start', 'commits', 'summary', 'decisions', 'gate_passed', 'gate_notes', 'outside_domain'],
}

const TEST_SCHEMA = {
  type: 'object',
  properties: {
    passed: { type: 'boolean', description: 'true when the test gate is green, or red only for failures listed in outside_domain' },
    commits: COMMITS,
    notes: { type: 'string', description: 'which commands ran, what failed and the cause of each failure' },
    outside_domain: OUTSIDE,
  },
  required: ['passed', 'commits', 'notes', 'outside_domain'],
}

const RULING_SCHEMA = {
  type: 'object',
  properties: {
    verdicts: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: { type: 'string' },
          status: { type: 'string', enum: ['closed', 'reopened'], description: 'closed = the fix is right or the dispute convinced; reopened = not right yet' },
          note: { type: 'string' },
        },
        required: ['id', 'status', 'note'],
      },
    },
    new_findings: { type: 'array', items: FINDING, description: 'regressions the diff introduced, or a clear defect missed before; not churn' },
    satisfied: { type: 'boolean' },
    outside_domain: OUTSIDE,
  },
  required: ['verdicts', 'new_findings', 'satisfied', 'outside_domain'],
}

const common = (d) => `You are working on ${A.project} in the git worktree ${dirOf(d)}, on branch ${branchOf(d)}, cut from ${A.base}. Work ONLY in that directory: cd there first, and never touch the main checkout or another worktree. The CLAUDE.md files that apply are the project's rules. Before starting, read: ${GUIDES.join(', ')}.

${BUILD ? `Plan: ${A.plan}\nPhase` : 'Domain'}: ${d.key}${d.task ? `\nTask: ${d.task}` : ''}
Files in scope: ${d.files ?? 'whatever the phase needs'}
Focus: ${d.focus ?? 'none given'}`

const SCOPE = A.since
  ? `

SCOPE IS A SET OF CHANGES, not the whole of these files. Run \`git diff ${A.since}..${A.base}\` limited to the files in scope and judge only what that diff added or changed, plus text a move, a rename or a behaviour change in the diff made wrong (a comment, a doc or a message that now describes something else). Read the unchanged code around a change to judge it. A defect the diff neither introduced nor touched is not a finding: list it in outside_domain.`
  : ''

const REVIEWER_RULES = `Never edit tracked files and never commit. You may build, run the tests and write a scratch test or program to reproduce something. Remove it afterwards so \`git status\` is clean. Read the tests as closely as the code they test. A defect you see outside your scope goes in outside_domain, never in findings.

Nothing is left for the owner. There is no "defer", "owner" or "needs a decision" outcome: you make every call.`

const commitRules = (base) => `Commit each logical change on its own on this branch with \`git -c commit.gpgsign=false commit\`. The landing step signs, so these stay unsigned. The message is one line and nothing else: a semantic scoped subject like \`fix(engine): reject empty frames\`, 50 characters or fewer, no body, no Co-Authored-By or other trailer. Before answering, check \`git log --format='%h %s' ${base}..HEAD\` and reword any commit of yours that breaks this. Nothing here is pushed, so rewriting this branch is fine. Never commit CLAUDE.md or .claude/, never push.`

const STAY_IN_SCOPE = `Stay in your scope. A change may touch another file only as far as the change itself needs (a call site, a test that asserts the old behaviour): keep that minimal. Never fix a bug that lives outside your scope, and never fix a gate failure that was already red on ${A.base} or sits in files outside your scope: another agent owns those lines. Report each in outside_domain and carry on. A gate that is red only for such a reason counts as passed, with the failure named in the notes.

Comments follow the comment voice in ~/.claude/CLAUDE.md. Every other piece of text follows the write-docs skill.`

const cmds = (list) => list.map((c) => `- \`${c}\``).join('\n')
const show = (fs) => JSON.stringify(fs, null, 1)

// an overloaded api fails a call that would pass a minute later, so each call gets one retry
async function ask(prompt, opts) {
  const first = await agent(prompt, opts)
  if (first) return first
  log(`${opts.label}: agent call failed, retrying once`)
  return agent(prompt, { ...opts, label: `${opts.label}:retry` })
}

const reviewer = (label) => ({ label, phase: 'Review', model: A.reviewer, ...(A.reviewerEffort ? { effort: A.reviewerEffort } : {}) })
const implementer = (label) => ({ label, phase: 'Implement', model: A.implementer, ...(A.implementerEffort ? { effort: A.implementerEffort } : {}) })

const auditLead = {
  audit: () => `${A.auditBrief}

Report only violations you want fixed.`,
  items: (d) => `This domain comes with a work list of known issues and open decisions. Decide every item yourself. Verify it against the code first, then either raise it as one or more findings with the fix you chose (act), or drop it with the reason it needs no change (drop). For an open decision, pick the option and say why. Findings come only from the work list: any other defect you meet goes in outside_domain.

${A.auditBrief}

Work list:
${show(d.items)}`,
  build: (d, start) => `The implementer has just built this phase of the plan. Review \`git diff ${start}..HEAD\` against what the plan asks of this phase. Check each thing the phase is meant to deliver by reading or running it: neither the plan's wording nor the implementer's summary is evidence. Something the phase promises that is missing, partial or different is a finding, and so is any defect in what was built. Put in \`built\` only what you confirmed.

${A.auditBrief}`,
}[MODE]

async function runDomain(d, index) {
  const gate = d.gate ?? A.gate
  const testGate = d.testGate ?? A.testGate
  const base = { domain: d.key, branch: branchOf(d) }
  const outside = []
  const commits = new Set()
  const touched = new Set()
  const noteOutside = (by, list) => outside.push(...list.map((o) => ({ domain: d.key, by, ...o })))
  const blockedBy = (r) => (r.blocked ? `: ${r.blocked}` : '. Check the session permission mode, since agents inherit a read-only one')

  let diffBase = A.base
  let builtSummary
  let calls
  if (BUILD) {
    const built = await ask(`${common(d)}

ROLE: implementer, phase ${index + 1} of ${A.domains.length}. Earlier phases are already on this branch. Record \`git rev-parse HEAD\` first, then read the plan and build this phase and only this phase. Where the plan leaves room, make the call yourself and list it in \`decisions\`: nothing is left for the owner. If the plan claims something that turns out to be untrue or impossible, build what is right and say so in \`summary\`.

${A.fixBrief}

${STAY_IN_SCOPE}

${commitRules(A.base)}

Before answering, run the gate in the worktree and get it green, never by loosening a test:
${cmds(gate)}`, { ...implementer(`impl:${d.key}:build`), schema: BUILD_SCHEMA })
    if (!built) return { ...base, rounds: 0, satisfied: false, stalled: 'the build agent failed twice' }
    noteOutside('implementer', built.outside_domain)
    if (!built.commits.length) return { ...base, rounds: 0, satisfied: false, stalled: `the implementer made no commits${blockedBy(built)}` }
    for (const c of built.commits) commits.add(c)
    diffBase = built.start
    calls = built.decisions
    builtSummary = `Implementer's summary: ${built.summary}\nCalls it made: ${built.decisions}\nIts gate: passed=${built.gate_passed}; ${built.gate_notes}\n\n`
  }

  const audit = await ask(`${common(d)}${SCOPE}

ROLE: reviewer. ${REVIEWER_RULES}

${builtSummary ?? ''}${auditLead(d, diffBase)}

Contested style choices are not findings. Not findings in this project: ${A.outOfScope}

Use ids ${d.key.toUpperCase()}-1, -2, ...`, { ...reviewer(`review:${d.key}:audit`), schema: AUDIT_SCHEMA })
  if (!audit) return { ...base, rounds: 0, satisfied: false, stalled: 'the review agent failed twice' }
  noteOutside('reviewer', audit.outside_domain)

  const all = new Map()
  for (const f of audit.findings) all.set(f.id, { ...f, status: 'open', thread: [] })
  const openNow = () => [...all.values()].filter((f) => f.status === 'open')
  log(`${d.key}: ${audit.findings.length} findings`)

  let round = 0
  let stalled
  let satisfied = audit.findings.length === 0
  // true while the test gate has passed on the current head
  let tested = !testGate
  let testRuns = 0
  let lastOpen = ''

  async function rule(label, lead, open) {
    const rr = await ask(`${common(d)}${SCOPE}

ROLE: reviewer, ${label}. ${REVIEWER_RULES}

${lead} Read \`git log --format='%h %s%n%b' ${diffBase}..HEAD\` and \`git diff ${diffBase}...HEAD\`, run what you need, and rule on each open finding:
- closed: the fix is right (${A.closeBrief}), or the dispute convinced you
- reopened: not right yet. Say exactly what is wrong and what would close it

A commit breaks the rules when its subject is over 50 characters or is not a semantic scoped subject, or when it has a body or a trailer. Reopen the finding it belongs to, or raise a new finding when it belongs to none.

You make the final call on every finding, disputes included. Hold your ground where you are right and concede where you were shown wrong. List new_findings only for regressions the diff introduced or a clear defect you missed, not churn or style. Set satisfied=true only when no violation remains: every finding closed and new_findings empty.

Findings under review, each with its thread:
${show(open)}`, { ...reviewer(`review:${d.key}:${label.replace(/\W+/g, '-')}`), schema: RULING_SCHEMA })
    if (!rr) return false
    noteOutside('reviewer', rr.outside_domain)
    for (const v of rr.verdicts) {
      const f = all.get(v.id)
      if (!f) continue
      f.thread.push({ round, by: 'reviewer', status: v.status, note: v.note })
      f.status = v.status === 'reopened' ? 'open' : v.status
    }
    for (const nf of rr.new_findings) {
      if (all.has(nf.id)) nf.id = `${nf.id}-r${round}t${testRuns}`
      all.set(nf.id, { ...nf, status: 'open', thread: [] })
    }
    satisfied = rr.satisfied && openNow().length === 0
    return true
  }

  while (!stalled) {
    if (satisfied) {
      if (tested) break
      testRuns++
      const t = await ask(`${common(d)}

ROLE: implementer. The reviewer is satisfied with this ${unit}, so run the slow gate now:
${cmds(testGate)}

Find the cause of every failure and fix the cause, never by loosening, skipping or deleting a test.

${STAY_IN_SCOPE}

${commitRules(diffBase)}`, { ...implementer(`impl:${d.key}:tests${testRuns}`), schema: TEST_SCHEMA })
      if (!t) { stalled = 'the test-gate agent failed twice'; satisfied = false; break }
      noteOutside('implementer', t.outside_domain)
      for (const c of t.commits) commits.add(c)
      if (!t.passed) { stalled = `test gate red: ${t.notes}`; satisfied = false; break }
      tested = true
      log(`${d.key}: test gate green, ${t.commits.length} commits to get there`)
      if (!t.commits.length) break
      const ruled = await rule(`test gate ${testRuns}`, `The implementer ran the test gate and made these commits to get it green: ${t.commits.join(', ')}. Its notes: ${t.notes}\nReview those commits. One that loosens or skips a test, or patches a symptom, is a new finding.`, [])
      if (!ruled) { stalled = 'the review agent failed twice after the test gate'; satisfied = false }
      continue
    }

    if (round >= MAX_ROUNDS) { stalled = `hit the ${MAX_ROUNDS}-round cap`; break }
    round++
    const open = openNow()
    const impl = await ask(`${common(d)}

ROLE: implementer, round ${round}. A reviewer went through this ${unit}. Answer every open finding below: fix it, or dispute it with evidence (code, a test, the compiler) when you are confident it is wrong. Hold the line when you are right and concede plainly when you are not. Nothing is left for the owner: every finding ends fixed or disputed, and the reviewer rules on disputes. A finding an earlier commit already fixed is answered fixed, naming that commit.

${A.fixBrief}

${STAY_IN_SCOPE} Files touched outside your scope go in outside_scope_files.

${commitRules(diffBase)}

Before answering, run the gate in the worktree and get it green, never by loosening a test:
${cmds(gate)}

Open findings, each with its thread so far:
${show(open)}`, { ...implementer(`impl:${d.key}:r${round}`), schema: IMPL_SCHEMA })
    if (!impl) { stalled = `the implementer failed twice in round ${round}`; break }
    noteOutside('implementer', impl.outside_domain)
    for (const r of impl.responses) {
      const f = all.get(r.id)
      if (f) f.thread.push({ round, by: 'implementer', action: r.action, commits: r.commits, note: r.note })
      for (const c of r.commits) commits.add(c)
      for (const p of r.outside_scope_files) touched.add(p)
    }
    const made = impl.responses.flatMap((r) => r.commits).length
    if (!made && !impl.responses.some((r) => r.action === 'disputed')) {
      stalled = `round ${round}: the implementer made no commits and disputed nothing${blockedBy(impl)}`
      break
    }
    if (made) tested = !testGate

    const ruled = await rule(`round ${round}`, `The implementer has answered. Its gate: passed=${impl.gate_passed}; ${impl.gate_notes}`, open)
    if (!ruled) { stalled = `the reviewer failed twice in round ${round}`; break }
    const ids = openNow().map((f) => f.id).sort().join(', ')
    log(`${d.key}: round ${round}, ${openNow().length} open, satisfied=${satisfied}`)
    if (ids && ids === lastOpen) stalled = `rounds ${round - 1} and ${round} left the same findings open: ${ids}`
    lastOpen = ids
  }
  if (stalled) log(`${d.key}: stopped, ${stalled}`)

  const fs = [...all.values()]
  const closed = fs.filter((f) => f.status === 'closed')
  // a finding the reviewer closed without an implementer answer counts as fixed
  const upheld = closed.filter((f) => f.thread.filter((t) => t.by === 'implementer').at(-1)?.action === 'disputed').length
  return {
    ...base,
    rounds: round,
    satisfied,
    ...(stalled ? { stalled } : {}),
    counts: {
      wrong: fs.filter((f) => f.severity === 'wrong').length,
      improve: fs.filter((f) => f.severity === 'improve').length,
      fixed: closed.length - upheld,
      disputed_upheld: upheld,
      open: fs.length - closed.length,
    },
    commits: [...commits],
    touched_outside: [...touched],
    fine: audit.fine,
    not_covered: audit.not_covered,
    ...(BUILD ? { built: audit.built, decisions: calls } : {}),
    ...(MODE === 'items'
      ? { decisions: audit.decisions.map((x) => ({ ...x, done: x.findings.every((id) => all.get(id)?.status === 'closed') })) }
      : {}),
    open: fs.filter((f) => f.status === 'open').map((f) => ({ id: f.id, severity: f.severity, file: f.file, line: f.line, title: f.title, last: f.thread.at(-1)?.note })),
    outside,
  }
}

// a throw in one domain (the token budget, a bad schema answer) must not take its worker's other domains with it
const guarded = async (d, i) => {
  try {
    return await runDomain(d, i)
  } catch (e) {
    log(`${d.key}: ${e.message}`)
    return { domain: d.key, branch: branchOf(d), rounds: 0, satisfied: false, stalled: `threw: ${e.message}` }
  }
}

const RULES_SCHEMA = {
  type: 'object',
  properties: {
    version: { type: 'string', description: 'the current stable release and its date' },
    sources: { type: 'array', items: { type: 'string' }, description: 'the urls the rules were taken from' },
    written: { type: 'boolean', description: 'the rules file exists at the path given' },
  },
  required: ['version', 'sources', 'written'],
}

// every agent in the loop judges by the guides, so a language without one gets its rules researched once, up front
phase('Preflight')
const researched = await parallel(PREFLIGHT.map((p) => async () => {
  const r = await ask(`Write a rules file for writing and reviewing ${p.language}, for the agents of a code review loop on ${A.project}. They will hold code to it, so every rule must be current and checkable.

Research from primary sources only: the language's official documentation and release notes, its official style and idiom guides, and the documentation of its standard formatter and linters. No blog posts, no answers from memory. Find:
- the current stable version, and what recent releases added, changed, deprecated or removed
- the official style and idiom guidance
- the standard formatter and linters, and their recommended configuration
- common pitfalls, and idioms that were once standard and are now stale

Then write ${p.out} in the shape of a write-<language> skill. For the shape, read ~/.claude/skills/write-rust/SKILL.md if it exists. Sections: verify, don't trust (how to check a claim against the compiler, the linter or the docs); modelling data; errors; concurrency and async; stale knowledge (what models get wrong about current ${p.language}); review discipline (what is a finding and what is a contested style choice). Keep it compact: rules with a one-line reason and a short example where one helps, the version it is current through at the top, the sources at the bottom. Write only that one file, and nothing inside any git repository.`, { ...reviewer(`preflight:${p.language}`), phase: 'Preflight', schema: RULES_SCHEMA })
  return { ...p, ...(r ?? { written: false }) }
}))
// parallel() turns a thunk that threw into null
const unwritten = PREFLIGHT.filter((p, i) => !researched[i]?.written)
if (unwritten.length) {
  // the guides would name a file that is not there, and agents would review from memory
  return { mode: MODE, error: `preflight wrote no rules for: ${unwritten.map((p) => p.language).join(', ')}`, researched }
}

phase(BUILD ? 'Implement' : 'Review')
const results = []
if (BUILD) {
  // each phase builds on the one before, so the first that fails to converge ends the run
  for (const [i, d] of A.domains.entries()) {
    results[i] = await guarded(d, i)
    if (!results[i].satisfied) {
      for (const later of A.domains.slice(i + 1)) results.push({ domain: later.key, skipped: `phase ${d.key} did not finish` })
      break
    }
  }
} else {
  // a fixed number of workers drain one queue, so a slot refills as soon as its domain ends
  const queue = [...A.domains.entries()]
  await parallel(Array.from({ length: Math.min(CONCURRENCY, queue.length) }, () => async () => {
    for (let next = queue.shift(); next; next = queue.shift()) results[next[0]] = await guarded(next[1], next[0])
  }))
}

return {
  mode: MODE,
  researched,
  domains: results.map(({ outside, ...r }) => r),
  outsideDomain: results.flatMap((r) => r.outside ?? []),
  notCovered: results.filter((r) => r.not_covered).map((r) => ({ domain: r.domain, area: r.not_covered })),
}

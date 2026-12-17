export const meta = {
  name: 'audit-loop-probe',
  description: 'Checks that each model of a loop resolves and that its agents can write, delete and commit in a worktree',
  phases: [{ title: 'Probe', detail: 'one agent per role writes, commits and removes a file' }],
}

// args: { dir: '/abs/path/to/one/worktree', agents: [{ role: 'reviewer', model: '...', effort: 'max' }, ...] }
// a reply of "ok" proves nothing: agents inherit the session's permission mode, and a read-only one
// answers every prompt while refusing every edit
const SCHEMA = {
  type: 'object',
  properties: {
    wrote: { type: 'boolean', description: 'the file existed with the right content after the write' },
    committed: { type: 'boolean', description: 'the commit was made and then removed again' },
    clean: { type: 'boolean', description: '`git status --porcelain` printed nothing at the end' },
    refusal: { type: 'string', description: 'word for word what refused a step, empty when nothing did' },
  },
  required: ['wrote', 'committed', 'clean', 'refusal'],
}

// one at a time, since every probe commits on the same branch
const results = []
for (const a of args.agents) {
  const file = `probe-${a.role}.txt`
  const r = await agent(`cd ${args.dir}, a scratch git worktree. Do exactly this and report what happened, never what should have happened:
1. write the file ${file} containing the single word ${a.role}, with your file-writing tool
2. \`cat ${file}\`
3. \`git add ${file} && git -c commit.gpgsign=false commit -q -m 'chore(probe): write check'\`
4. \`git reset -q --hard HEAD~1\`, which removes the commit and the file
5. \`git status --porcelain\`
If a step is refused or fails, stop and quote the refusal.`, { label: `probe:${a.role}`, phase: 'Probe', model: a.model, schema: SCHEMA, ...(a.effort ? { effort: a.effort } : {}) })
  results.push({ ...a, ok: Boolean(r && r.wrote && r.committed && r.clean), ...(r ?? { refusal: 'the agent call failed: the model or effort did not resolve' }) })
}
return results

#!/usr/bin/env node
// measures the summary line of every public doc comment, for the docs mode of agent-loop
//
//   node doc-summaries.mjs [--max <chars>] [--only <path prefix>]... <input>...
//
// an input is a rustdoc json file (see references/docs.md for the command), a ts or js file,
// or a directory of them. exits 1 when any summary misses
import fs from 'node:fs'
import path from 'node:path'

const TS_EXT = /\.(ts|tsx|mts|cts|js|jsx|mjs|cjs)$/
const TS_SKIP = /\.d\.[mc]?ts$|\.(test|spec)\.[^.]+$/
const SKIP_DIRS = new Set(['node_modules', 'dist', 'build', 'out', 'target', 'coverage', '.git'])

function usage() {
  console.error('usage: doc-summaries.mjs [--max <chars>] [--only <path prefix>]... <rustdoc.json | file | dir>...')
  process.exit(2)
}

const argv = process.argv.slice(2)
const inputs = []
const only = []
let max = null
while (argv.length) {
  const a = argv.shift()
  if (a === '--max') max = Number(argv.shift())
  else if (a === '--only') only.push(argv.shift())
  else if (a.startsWith('-')) usage()
  else inputs.push(a)
}
if (!inputs.length || Number.isNaN(max) || only.includes(undefined)) usage()

// the summary is the first paragraph. null when the docs open on something else (a tag, a heading, a code block)
function summaryOf(docs) {
  const lines = []
  for (const raw of docs.split('\n')) {
    const line = raw.trim()
    if (!line) {
      if (lines.length) break
      continue
    }
    if (!lines.length && /^(@|#|```)/.test(line)) return null
    if (/^@/.test(line)) break
    lines.push(line)
  }
  return lines.length ? { text: lines.join(' '), wrapped: lines.length > 1 } : null
}

// rustdoc json holds only what rustdoc renders, so walking it from the root module reaches the
// public api exactly: re-exports from private modules included, private items left out
function rustdoc(file) {
  const doc = JSON.parse(fs.readFileSync(file, 'utf8'))
  const found = []
  const seen = new Set()
  const fields = (kind) => kind?.plain?.fields ?? kind?.struct?.fields ?? (kind?.tuple ?? []).filter((id) => id !== null)
  const children = (kind, v) => {
    switch (kind) {
      case 'module': return v.items
      case 'struct': return [...fields(v.kind), ...v.impls]
      case 'union': return [...v.fields, ...v.impls]
      case 'enum': return [...v.variants, ...v.impls]
      case 'variant': return fields(v.kind)
      case 'trait': return v.items
      // a trait impl repeats the trait's docs, and rustdoc renders those from the trait
      case 'impl': return v.trait ? [] : v.items
      default: return []
    }
  }
  const visit = (id) => {
    const item = doc.index[id]
    if (!item || seen.has(id) || item.crate_id !== 0) return
    seen.add(id)
    const [kind, v] = Object.entries(item.inner)[0]
    if (kind === 'use' || kind === 'import') {
      // a glob re-exports the module's items without the module itself
      if (v.id === null) return
      const target = doc.index[v.id]
      if (v.is_glob ?? v.glob) for (const c of target ? children(...Object.entries(target.inner)[0]) : []) visit(c)
      else visit(v.id)
      return
    }
    if (item.visibility !== 'public' && item.visibility !== 'default') return
    if (item.docs && item.span) found.push({ file: item.span.filename, line: item.span.begin[0], name: item.name ?? kind, docs: item.docs })
    for (const c of children(kind, v)) visit(c)
  }
  visit(doc.root)
  return found
}

// replaces every string, template, regex and comment with spaces, keeping offsets and newlines,
// so braces and keywords in what is left are code. doc comments are returned on the side
function stripTs(src) {
  const out = src.split('')
  const docs = []
  const blank = (from, to) => {
    for (let k = from; k < to; k++) if (out[k] !== '\n') out[k] = ' '
  }
  // depth of `${` nesting per open template literal
  const templates = []
  let i = 0
  let lastCode = ''
  const quoted = (q, from) => {
    let k = from + 1
    while (k < src.length && src[k] !== q && src[k] !== '\n') k += src[k] === '\\' ? 2 : 1
    return k + 1
  }
  const template = (from) => {
    let k = from
    while (k < src.length) {
      if (src[k] === '\\') k += 2
      else if (src[k] === '`') return { end: k + 1, open: false }
      else if (src[k] === '$' && src[k + 1] === '{') return { end: k + 2, open: true }
      else k++
    }
    return { end: k, open: false }
  }
  while (i < src.length) {
    const c = src[i]
    const two = src.slice(i, i + 2)
    if (two === '//') {
      const end = src.indexOf('\n', i)
      const to = end < 0 ? src.length : end
      blank(i, to)
      i = to
    } else if (two === '/*') {
      const end = src.indexOf('*/', i + 2)
      const to = end < 0 ? src.length : end + 2
      if (src[i + 2] === '*' && src[i + 3] !== '/') docs.push({ start: i, end: to, text: src.slice(i + 3, to - 2) })
      blank(i, to)
      i = to
    } else if (c === '"' || c === "'") {
      const to = quoted(c, i)
      blank(i + 1, to - 1)
      i = to
      lastCode = c
    } else if (c === '`' || (c === '}' && templates.at(-1) === 0)) {
      if (c === '}') templates.pop()
      const t = template(i + 1)
      blank(i, t.end)
      if (t.open) templates.push(0)
      i = t.end
      lastCode = '`'
    } else if (c === '/' && (/[(,=:[!&|?{};+\-*%<>~^]/.test(lastCode) || lastCode === '' || /\b(return|typeof|case|void|in|of)$/.test(src.slice(Math.max(0, i - 8), i).trimEnd()))) {
      // a slash where a value is expected opens a regex literal
      let k = i + 1
      let cls = false
      while (k < src.length && src[k] !== '\n' && (cls || src[k] !== '/')) {
        if (src[k] === '\\') k++
        else if (src[k] === '[') cls = true
        else if (src[k] === ']') cls = false
        k++
      }
      blank(i, k + 1)
      i = k + 1
      lastCode = '/'
    } else {
      if (templates.length && c === '{') templates[templates.length - 1]++
      if (templates.length && c === '}') templates[templates.length - 1]--
      if (!/\s/.test(c)) lastCode = c
      i++
    }
  }
  return { code: out.join(''), docs }
}

// a doc comment counts when it sits on an exported declaration, or on a member of an exported
// class, interface, enum or object type that is not private, protected or tagged internal
function tsdoc(file) {
  const src = fs.readFileSync(file, 'utf8')
  const { code, docs } = stripTs(src)
  const listed = new Set([...code.matchAll(/\bexport\s*\{([^}]*)\}/g)].flatMap((m) => m[1].split(',').map((n) => n.trim().split(/\s+/)[0])))
  const found = []
  // one entry per open brace: whether docs directly inside it are public
  const stack = []
  let header = ''
  let next = 0
  const open = () => stack.every((s) => s)
  for (let i = 0; i < code.length; i++) {
    const d = docs[next]
    if (d && i === d.start) {
      i = d.end - 1
      next++
      // decorators sit between the comment and the declaration
      const decl = code.slice(d.end).replace(/^(\s*@[\w$.]+(\([^)]*\))?)*\s*/, '').slice(0, 300)
      const name = decl.match(/^(?:export\s+)?(?:default\s+)?(?:declare\s+)?(?:abstract\s+)?(?:async\s+)?(?:function\*?|class|interface|type|enum|const|let|var|namespace)\s+([\w$]+)/)
      const top = stack.length === 0 || stack.at(-1) === 'namespace'
      const pub = top
        ? /^export\b/.test(decl) || (name && listed.has(name[1]))
        : stack.at(-1) === 'members' && !/^(private|protected|#)/.test(decl)
      if (pub && stack.filter((s) => s !== 'namespace' && s !== 'members').length === 0 && open() && !/@(internal|private|hidden|ignore)\b/.test(d.text)) {
        const text = d.text.split('\n').map((l) => l.replace(/^\s*\*? ?/, '')).join('\n')
        const member = decl.match(/^(?:(?:public|static|readonly|abstract|override|async|get|set|export|default|declare)\s+)*([\w$]+)/)
        found.push({ file, line: src.slice(0, d.start).split('\n').length, name: name?.[1] ?? member?.[1] ?? '?', docs: text })
      }
      continue
    }
    const c = code[i]
    if (c === '{') {
      const h = header.trim()
      const exported = /^export\b/.test(h) || listed.has(h.match(/\b(?:class|interface|enum|type|namespace|module)\s+([\w$]+)/)?.[1])
      const atTop = stack.length === 0 || stack.at(-1) === 'namespace'
      if (atTop && /\b(namespace|module)\s+[\w$.]+\s*$/.test(h)) stack.push(exported ? 'namespace' : false)
      else if (atTop && (/\b(class|interface|enum)\s+[\w$]+[^=(]*$/.test(h) || /\btype\s+[\w$]+[^=]*=\s*$/.test(h))) stack.push(exported ? 'members' : false)
      else stack.push(false)
      header = ''
    } else if (c === '}') {
      stack.pop()
      header = ''
    } else if (c === ';') header = ''
    else header += c
  }
  return found
}

function walk(p) {
  const st = fs.statSync(p)
  if (st.isDirectory()) {
    return fs.readdirSync(p).filter((n) => !SKIP_DIRS.has(n)).flatMap((n) => walk(path.join(p, n)))
  }
  if (p.endsWith('.json')) return rustdoc(p)
  if (TS_EXT.test(p) && !TS_SKIP.test(p)) return tsdoc(p)
  return []
}

const items = inputs.flatMap(walk).filter((it) => !only.length || only.some((o) => it.file.startsWith(o)))
const rows = items.flatMap((it) => {
  const s = summaryOf(it.docs)
  if (!s) return []
  const why = [
    s.wrapped && 'wrapped',
    !s.text.endsWith('.') && 'no period',
    max !== null && s.text.length > max && `over ${max}`,
  ].filter(Boolean)
  return [{ ...it, ...s, why }]
})

const lengths = rows.map((r) => r.text.length).sort((a, b) => a - b)
const pct = (p) => (lengths.length ? lengths[Math.min(lengths.length - 1, Math.ceil(p * lengths.length) - 1)] : 0)
const misses = rows.filter((r) => r.why.length)
console.log(`summaries ${rows.length}  median ${pct(0.5)}  p90 ${pct(0.9)}  longest ${pct(1)}  wrapped ${rows.filter((r) => r.wrapped).length}  no period ${rows.filter((r) => !r.text.endsWith('.')).length}  misses ${misses.length}`)
for (const r of misses.sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line)) {
  console.log(`${r.file}:${r.line}  ${r.name}  ${r.text.length}  [${r.why.join(', ')}]  ${r.text}`)
}
process.exit(misses.length ? 1 : 0)

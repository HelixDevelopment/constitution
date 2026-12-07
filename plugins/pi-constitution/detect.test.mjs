#!/usr/bin/env node
// Test for the Constitution self-detection predicate shipped in
// pi-constitution.ts.
//
// HOW THIS RUNS WITHOUT A BUILD: the plugin is a Pi TypeScript extension with
// runtime imports (@sinclair/typebox, @earendil-works/pi-coding-agent) that are
// not resolvable from this directory, so the module cannot simply be imported.
// Instead the detection predicate lives inside explicit
//   // >>> pi-constitution:detection BEGIN ... // <<< pi-constitution:detection END
// markers, is written as plain JS (no type syntax), and this test extracts that
// region from the real shipped file verbatim and instantiates it. The test
// therefore exercises the shipped logic, not a re-implementation, and cannot
// silently drift from it.
//
// A control needle (§11.4.273) asserts the extracted region is non-trivial and
// actually contains the four closed-set state literals, so "nothing extracted"
// can never read as "all cases passed".
//
// Run: node plugins/pi-constitution/detect.test.mjs
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
// Mutation mode (§1.1): detect.mutation.mjs points this at a mutated COPY of the
// shipped file so the same assertions are proven load-bearing. Default: shipped.
const SHIPPED = process.env.PI_CONSTITUTION_SRC || path.join(HERE, "pi-constitution.ts")
const USER_COPY = path.join(os.homedir(), ".pi/agent/extensions/pi-constitution.ts")
const REPO_ROOT = path.resolve(HERE, "..", "..")

const BEGIN = "// >>> pi-constitution:detection BEGIN"
const END = "// <<< pi-constitution:detection END"

function extractPredicate(source) {
  const start = source.indexOf(BEGIN)
  const end = source.indexOf(END)
  assert.ok(start >= 0, `marker BEGIN missing from ${SHIPPED}`)
  assert.ok(end > start, `marker END missing from ${SHIPPED}`)
  return source.slice(start + BEGIN.length, end)
}

function loadPredicate() {
  const source = fs.readFileSync(SHIPPED, "utf8")
  const region = extractPredicate(source)

  // Control needle: the region must be real and must contain every closed-set
  // state literal, so a truncated/empty extraction fails loudly.
  assert.ok(region.length > 1500, `extracted predicate suspiciously small: ${region.length} bytes`)
  for (const needle of ['"self"', "submodule:", "legacy:", '"missing"', "function detectConstitution", "function constitutionSummary", "function constitutionDiagnosisLine"]) {
    assert.ok(region.includes(needle), `control needle missing from extracted region: ${needle}`)
  }

  const factory = new Function(`${region}\nreturn { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, DETECT_WALKUP_MAX_DEPTH, DETECT_ANCHOR_MIN }`)
  return factory()
}

// Real-filesystem io adapter (no mocks: every probe hits the real OS).
function realIo() {
  return {
    fileExists: async (p) => {
      try {
        return fs.statSync(p).isFile()
      } catch {
        return false
      }
    },
    pathExists: async (p) => {
      try {
        fs.lstatSync(p)
        return true
      } catch {
        return false
      }
    },
    gitToplevel: async (root) => {
      try {
        const out = execFileSync("git", ["-C", root, "rev-parse", "--show-toplevel"], {
          encoding: "utf8",
          stdio: ["ignore", "pipe", "ignore"],
          // F2: never discover a repository above the test sandbox (a $TMPDIR
          // nested in a work tree must not turn "not a git root" fixtures git-rooted).
          env: { ...process.env, GIT_CEILING_DIRECTORIES: path.dirname(root.startsWith(TMP_BASE) ? TMP_BASE : root) },
        }).trim()
        return out === "" ? null : out
      } catch {
        return null
      }
    },
    samePath: async (a, b) => {
      const real = (p) => {
        try {
          return fs.realpathSync(p)
        } catch {
          return p
        }
      }
      return real(a) === real(b)
    },
    countMatchedLines: async (p, needle) => {
      try {
        const out = execFileSync("grep", ["-c", "-F", "--", needle, p], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] })
        const n = Number.parseInt(out.trim(), 10)
        return Number.isFinite(n) ? n : 0
      } catch (err) {
        // grep exits 1 with "0" on no match
        const s = String(err.stdout ?? "").trim()
        const n = Number.parseInt(s, 10)
        return Number.isFinite(n) ? n : 0
      }
    },
  }
}

const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]

function writeTriad(dir) {
  fs.mkdirSync(dir, { recursive: true })
  const anchorLine = "anchor §11.4.35 sample line\n"
  for (const f of TRIAD) fs.writeFileSync(path.join(dir, f), `# ${f} — canonical\n${anchorLine.repeat(5)}`)
  fs.writeFileSync(path.join(dir, "constitution_index.yaml"), "schema_version: 1\n")
}

function gitInit(dir) {
  execFileSync("git", ["-C", dir, "init", "-q"], { stdio: "ignore" })
  execFileSync("git", ["-C", dir, "config", "user.email", "t@t"], { stdio: "ignore" })
  execFileSync("git", ["-C", dir, "config", "user.name", "t"], { stdio: "ignore" })
}

// Sandbox base (the dir that contains every fixture). Declared before realIo() runs.
const TMP_BASE = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), "pi-constitution-detect-"))
const results = []
function record(name, fn) {
  return (async () => {
    try {
      const note = await fn()
      results.push({ name, ok: true, note })
      console.log(`PASS ${name}${note ? ` :: ${note}` : ""}`)
    } catch (err) {
      results.push({ name, ok: false, note: String(err.message ?? err) })
      console.log(`FAIL ${name} :: ${err.message ?? err}`)
    }
  })()
}

const { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, DETECT_WALKUP_MAX_DEPTH } = loadPredicate()
const io = realIo()
const tmp = TMP_BASE
process.on("exit", () => {
  try {
    fs.rmSync(tmp, { recursive: true, force: true })
  } catch {}
})

// (a) The Constitution repository itself => self, no warning.
await record("a/self: repo root detects as self and emits no warning", async () => {
  const d = await detectConstitution(REPO_ROOT, io)
  assert.equal(d.state, "self", `expected self, got ${d.state}`)
  assert.equal(d.path, REPO_ROOT)
  const line = constitutionDiagnosisLine(d)
  const summary = constitutionSummary(d)
  assert.equal(line, `pi-constitution: state=self path=${REPO_ROOT}`)
  assert.equal(summary, `Constitution: self (canonical root at ${REPO_ROOT})`)
  // The historical false alarm must be gone from BOTH strings.
  for (const s of [line, summary]) {
    assert.ok(!/not found|not present|Proceed anyway|missing/i.test(s), `alarm wording leaked: ${s}`)
  }
  return `${line} | ${summary} | evidence git-root=${d.evidence.isGitRoot} anchor-lines=${d.evidence.anchorCount} index=${d.evidence.hasIndex}`
})

// (b) Consumer with a real submodule binding => submodule:<path>.
await record("b/submodule: consumer with bound submodule triad", async () => {
  const proj = path.join(tmp, "consumer-submodule")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj) // F2: real consumers are git work trees; keeps the test independent of $TMPDIR ancestors
  writeTriad(path.join(proj, "submodules", "constitution"))
  const d = await detectConstitution(proj, io)
  const expected = `submodule:${proj}/submodules/constitution`
  assert.equal(d.state, expected, `expected ${expected}, got ${d.state}`)
  assert.equal(constitutionDiagnosisLine(d), `pi-constitution: state=${expected} path=${proj}/submodules/constitution`)
  return constitutionDiagnosisLine(d)
})

// (c) Nothing bound => missing, wording unchanged.
await record("c/missing: empty project keeps the historical warning wording", async () => {
  const proj = path.join(tmp, "consumer-empty")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj) // F2
  const d = await detectConstitution(proj, io)
  assert.equal(d.state, "missing")
  assert.equal(d.path, null)
  const summary = constitutionSummary(d)
  const expected = `Constitution submodule not found at ${proj}/submodules/constitution. Run: git submodule update --init submodules/constitution`
  assert.equal(summary, expected, `wording changed: ${summary}`)
  assert.equal(constitutionDiagnosisLine(d), `pi-constitution: state=missing path=${proj}/submodules/constitution`)
  return summary
})

// (d) A directory that merely CONTAINS the governance files but is not a git
//     work-tree root is NOT self.
await record("d/not-self-no-git: triad + index without being a git root", async () => {
  const dir = path.join(tmp, "not-a-git-root")
  writeTriad(dir) // full triad + constitution_index.yaml, deliberately no git init
  const d = await detectConstitution(dir, io)
  assert.notEqual(d.state, "self", "non-git directory was wrongly accepted as self")
  assert.equal(d.state, "missing")
  assert.equal(d.evidence.rootTriad, true)
  assert.equal(d.evidence.isGitRoot, false)
  assert.equal(d.evidence.toplevel, null)
  return `state=${d.state} rootTriad=${d.evidence.rootTriad} isGitRoot=${d.evidence.isGitRoot}`
})

// (d2) Only a lone Constitution.md (no triad, no git) is not self either.
await record("d2/not-self-lone-file: only Constitution.md present", async () => {
  const dir = path.join(tmp, "lone-file")
  fs.mkdirSync(dir, { recursive: true })
  fs.writeFileSync(path.join(dir, "Constitution.md"), "# stub\n§11.4.35\n")
  const d = await detectConstitution(dir, io)
  assert.equal(d.state, "missing")
  assert.equal(d.evidence.rootTriad, false)
  return `state=${d.state} rootTriad=${d.evidence.rootTriad}`
})

// (e) Legacy layout is accepted, and the submodule layout wins when both exist.
await record("e/legacy: consumer binding constitution/ (legacy layout)", async () => {
  const proj = path.join(tmp, "consumer-legacy")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj) // F2
  writeTriad(path.join(proj, "constitution"))
  const d = await detectConstitution(proj, io)
  assert.equal(d.state, `legacy:${proj}/constitution`)
  return constitutionDiagnosisLine(d)
})

await record("e2/preference: submodule layout preferred over legacy", async () => {
  const proj = path.join(tmp, "consumer-both")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj) // F2
  writeTriad(path.join(proj, "constitution"))
  writeTriad(path.join(proj, "submodules", "constitution"))
  const d = await detectConstitution(proj, io)
  assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
  return `both present -> ${d.state}`
})

// (f) Anti-false-self: a CONSUMER that carries its own root triad must not be
//     mistaken for the canon, even when it is a git root with a large
//     Constitution.md — the binding veto decides.
await record("f/veto: consumer git root with root triad + big canon-like file is NOT self", async () => {
  const proj = path.join(tmp, "consumer-bigtriad")
  writeTriad(proj)
  gitInit(proj)
  // Canon-like corpus: enough anchor-bearing lines to pass the corpus threshold.
  fs.writeFileSync(
    path.join(proj, "Constitution.md"),
    `# consumer copy\n${"§11.4.35 reference line\n".repeat(900)}`,
  )
  writeTriad(path.join(proj, "submodules", "constitution"))
  const d = await detectConstitution(proj, io)
  assert.equal(d.evidence.isGitRoot, true)
  assert.ok(d.evidence.anchorCount >= 500, `anchorCount ${d.evidence.anchorCount} below threshold`)
  assert.notEqual(d.state, "self", "consumer with a binding was wrongly accepted as self")
  assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
  return `state=${d.state} anchorCount=${d.evidence.anchorCount} (binding veto held)`
})

// (g) Guard on the git-root requirement: a SUBDIRECTORY of a repo holding the
//     triad is not the repository root.
await record("g/not-self-subdir: triad in a subdirectory of a git repo", async () => {
  const proj = path.join(tmp, "repo-with-subdir")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj)
  const sub = path.join(proj, "nested")
  writeTriad(sub)
  const d = await detectConstitution(sub, io)
  assert.notEqual(d.state, "self", "subdirectory was wrongly accepted as self")
  assert.equal(d.evidence.isGitRoot, false)
  return `toplevel=${d.evidence.toplevel} isGitRoot=${d.evidence.isGitRoot} state=${d.state}`
})

// (h) The two shipped copies stay in step (marker region byte-identical), but
//     ONLY when the user-level copy is an independent regular file. F3 (review
//     2026-12-07): on a host where ~/.pi/agent/extensions/pi-constitution.ts is a
//     symlink into a checkout of this repo, h compared the vehicle with main (red
//     in every vehicle touching the predicate) or a file with itself (always
//     green). Both paths are resolved; same file => note, other checkout of this
//     repository (a .git above the target) => SKIP with reason; otherwise compare.
await record("h/copies-in-step: plugin copy and user-level copy share the predicate", async () => {
  if (!fs.existsSync(USER_COPY)) return "SKIP (no user-level copy on this host)"
  const ra = fs.realpathSync(SHIPPED)
  const rb = fs.realpathSync(USER_COPY)
  if (ra === rb) return "same file, no second copy to compare"
  if (path.relative(REPO_ROOT, rb).startsWith("..") && fs.existsSync(path.join(path.dirname(rb), "..", "..", ".git"))) {
    return `SKIP (user-level copy is a symlink into another checkout of this repo: ${rb})`
  }
  const a = extractPredicate(fs.readFileSync(SHIPPED, "utf8"))
  const b = extractPredicate(fs.readFileSync(USER_COPY, "utf8"))
  assert.equal(a, b, "detection predicate region drifted between the two extension copies")
  return `identical across ${ra} and ${rb}`
})

// (i) THE PRODUCTION FAILURE THAT KEPT FIRING (2026-12-03). The `git rev-parse`
//     probe can fail (permission gate, missing git, symlinked path) while the
//     root plainly IS the canon. The structural `.git`-entry fallback must keep
//     the state at `self`, so no "missing" confirm is ever shown inside the canon.
await record("i/self-with-broken-git-probe: .git entry rescues self detection", async () => {
  const proj = path.join(tmp, "repo-broken-git")
  writeTriad(proj)
  gitInit(proj)
  const brokenIo = {
    ...io,
    gitToplevel: async () => null,   // the git subprocess fails
    samePath: async () => false,     // and path normalisation disagrees
  }
  const d = await detectConstitution(proj, brokenIo)
  assert.equal(d.state, "self", "self was lost when the git subprocess failed")
  assert.equal(d.evidence.gitRootSource, ".git-entry", "fallback provenance not recorded")
  return `state=${d.state} gitRootSource=${d.evidence.gitRootSource}`
})

// (j) WALK-UP (BUG 1, 2026-12-07): cwd in a SUBDIRECTORY must resolve to the
//     enclosing repo root, not be judged at the subdirectory itself.
await record("j1/walkup-self: scripts/ subdir of the canon repo => self", async () => {
  const d = await detectConstitution(path.join(REPO_ROOT, "scripts"), io)
  assert.equal(d.state, "self", `expected self, got ${d.state}`)
  assert.equal(d.path, REPO_ROOT)
  return constitutionDiagnosisLine(d)
})

await record("j2/walkup-self: plugins/pi-constitution/ subdir of the canon repo => self", async () => {
  const d = await detectConstitution(HERE, io)
  assert.equal(d.state, "self", `expected self, got ${d.state}`)
  assert.equal(d.path, REPO_ROOT)
  return constitutionDiagnosisLine(d)
})

await record("j3/walkup-consumer: nested subdir of a consumer with bound submodule", async () => {
  const proj = path.join(tmp, "walk-consumer")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj)
  writeTriad(path.join(proj, "submodules", "constitution"))
  const deep = path.join(proj, "src", "deep", "er")
  fs.mkdirSync(deep, { recursive: true })
  const d = await detectConstitution(deep, io)
  assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
  return constitutionDiagnosisLine(d)
})

await record("j4/walkup-unbound: git project subdir with NO constitution stays missing", async () => {
  const proj = path.join(tmp, "walk-unbound")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj)
  const deep = path.join(proj, "src", "a")
  fs.mkdirSync(deep, { recursive: true })
  const d = await detectConstitution(deep, io)
  assert.equal(d.state, "missing")
  assert.equal(d.path, null)
  return constitutionDiagnosisLine(d)
})

await record("j5/walkup-nogit: plain tmp dir without .git stays missing", async () => {
  // Precondition (environment, not product): no ancestor of the sandbox may be a
  // project root, else a walk-up legitimately resolves to it.
  for (let a = path.dirname(tmp); a !== "/" && a !== path.dirname(a); a = path.dirname(a)) {
    if (fs.existsSync(path.join(a, ".git"))) return `SKIP (sandbox ancestor ${a} holds .git; walk-up would legitimately adopt it)`
  }
  const dir = path.join(tmp, "walk-nogit", "x", "y")
  fs.mkdirSync(dir, { recursive: true })
  const d = await detectConstitution(dir, io)
  assert.equal(d.state, "missing")
  assert.equal(d.root, dir, "fallback must be the START dir, not a boundary ancestor")
  return constitutionDiagnosisLine(d)
})

await record("j6/walkup-symlink: symlinked subdir path resolves, never escapes to link-target parents", async () => {
  const proj = path.join(tmp, "walk-sym")
  fs.mkdirSync(path.join(proj, "sub"), { recursive: true })
  gitInit(proj)
  writeTriad(path.join(proj, "submodules", "constitution"))
  const outside = path.join(tmp, "walk-sym-outside")
  fs.mkdirSync(outside, { recursive: true })
  gitInit(outside) // a different, unbound repo
  const link = path.join(proj, "sub", "link")
  fs.symlinkSync(outside, link)
  // cwd via the symlink: the link target is itself a (unbound) git work tree,
  // so root is the lexical link path; the walk must NOT hop to the target's
  // real parents (tmp). NOTE (F9): the walk is LEXICAL by design, so for a
  // NON-git link target it would adopt the lexical parent project (pinned by j6b).
  const d = await detectConstitution(link, io)
  assert.equal(d.root, link, `root escaped: ${d.root}`)
  assert.equal(d.state, "missing")
  return `root=${d.root} state=${d.state}`
})

await record("j7/walkup-bounded: never walks above HOME", async () => {
  const savedHome = process.env.HOME
  try {
    const fakeHome = path.join(tmp, "fakehome")
    fs.mkdirSync(path.join(fakeHome, "w", "p"), { recursive: true })
    gitInit(fakeHome) // dotfiles-style repo AT home must not be adopted
    process.env.HOME = fakeHome
    const d = await detectConstitution(path.join(fakeHome, "w", "p"), io)
    assert.equal(d.state, "missing")
    assert.ok(d.root !== fakeHome, "walked up into HOME")
    return `root=${d.root}`
  } finally {
    process.env.HOME = savedHome
  }
})

// j8 (F1, review 2026-12-07): a sub-project WITHOUT its own .git inside an outer
//     git work tree (monorepo package) that itself binds the constitution. The
//     nearest binding ancestor wins, BEFORE the .git stop (same as the canon's
//     find_constitution.sh phase 1). Both layouts, cwd at the package and below.
for (const [label, rel, kind] of [["submodule", "submodules/constitution", "submodule"], ["legacy", "constitution", "legacy"]]) {
  await record(`j8/walkup-binding-before-git: monorepo package binds ${label} layout`, async () => {
    const mono = path.join(tmp, `mono-${label}`)
    const pkg = path.join(mono, "svcA")
    fs.mkdirSync(path.join(pkg, "src"), { recursive: true })
    gitInit(mono)
    writeTriad(path.join(pkg, rel))
    const expected = `${kind}:${pkg}/${rel}`
    for (const cwd of [pkg, path.join(pkg, "src")]) {
      const d = await detectConstitution(cwd, io)
      assert.equal(d.state, expected, `cwd=${cwd}: expected ${expected}, got ${d.state} (root=${d.root})`)
      assert.equal(d.root, pkg)
    }
    return expected
  })
}

await record("j6b/walkup-symlink-lexical: non-git link target adopts the LEXICAL parent project (pinned choice)", async () => {
  const proj = path.join(tmp, "walk-sym2")
  fs.mkdirSync(path.join(proj, "sub"), { recursive: true })
  gitInit(proj)
  writeTriad(path.join(proj, "submodules", "constitution"))
  const outside = path.join(tmp, "walk-sym2-outside")
  fs.mkdirSync(outside, { recursive: true }) // plain dir, no .git
  const link = path.join(proj, "sub", "link")
  fs.symlinkSync(outside, link)
  const d = await detectConstitution(link, io)
  assert.equal(d.root, proj)
  assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
  return `root=${d.root}`
})

// j9 (F4): depth cap pinned exactly. The walk covers the start dir plus 15
//     ancestors: a project root 15 levels up is found, 16 levels up is not.
const deepFrom = (base, n) => {
  const d = path.join(base, ...Array.from({ length: n }, (_, i) => `d${i}`))
  fs.mkdirSync(d, { recursive: true })
  return d
}
await record("j9a/depth-cap: constant is 16", async () => {
  assert.equal(DETECT_WALKUP_MAX_DEPTH, 16)
})
await record("j9b/depth-cap: project root exactly 15 levels above cwd is found", async () => {
  const proj = path.join(tmp, "depth15")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj)
  const cwd = deepFrom(proj, 15)
  assert.equal(await findDetectRoot(cwd, io), proj)
})
await record("j9c/depth-cap: project root 16 levels above cwd is NOT found; fallback is the START cwd", async () => {
  const proj = path.join(tmp, "depth16")
  fs.mkdirSync(proj, { recursive: true })
  gitInit(proj)
  const cwd = deepFrom(proj, 16)
  assert.equal(await findDetectRoot(cwd, io), cwd)
  const d = await detectConstitution(cwd, io)
  assert.equal(d.root, cwd)
  assert.equal(d.state, "missing")
})

// F4: HOME with a trailing slash must still guard.
await record("j7b/walkup-bounded: HOME with trailing slash still guards", async () => {
  const savedHome = process.env.HOME
  try {
    const fakeHome = path.join(tmp, "fakehome-slash")
    fs.mkdirSync(path.join(fakeHome, "w", "p"), { recursive: true })
    gitInit(fakeHome)
    process.env.HOME = `${fakeHome}/`
    // samePath disabled so ONLY the lexical trailing-slash normalisation can guard
    const d = await detectConstitution(path.join(fakeHome, "w", "p"), { ...io, samePath: async () => false })
    assert.equal(d.state, "missing")
    assert.ok(d.root !== fakeHome, "walked up into HOME")
  } finally {
    process.env.HOME = savedHome
  }
})

// F6: HOME guard compares real paths (symlinked HOME, physical cwd).
await record("j7c/walkup-bounded: symlinked HOME vs physical cwd still guards", async () => {
  const savedHome = process.env.HOME
  try {
    const realHome = path.join(tmp, "realhome")
    fs.mkdirSync(path.join(realHome, "w", "p"), { recursive: true })
    gitInit(realHome)
    const homeLink = path.join(tmp, "homelink")
    fs.symlinkSync(realHome, homeLink)
    process.env.HOME = homeLink
    const d = await detectConstitution(path.join(realHome, "w", "p"), io)
    assert.equal(d.state, "missing")
    assert.ok(d.root !== realHome, "adopted HOME via physical path")
  } finally {
    process.env.HOME = savedHome
  }
})

// F7: a non-string cwd keeps returning "missing" (as main did), never throws.
await record("j10/non-string-cwd: undefined cwd => missing, no throw", async () => {
  const d = await detectConstitution(undefined, io)
  assert.equal(d.state, "missing")
})

const failed = results.filter((r) => !r.ok)
console.log(`\n${results.length - failed.length}/${results.length} passed`)
process.exit(failed.length === 0 ? 0 : 1)

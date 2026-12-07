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
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh,
//   recognised by scripts/validation/git_env_class_census.py). It runs before any
//   other statement of this module (ES imports are hoisted, but they load built-in modules only) so an exported GIT_DIR (git hook, wrapper) can never redirect the
//   fixtures' `git init` / `git config` into a foreign repository. Extra: every
//   GIT_CONFIG* variable is removed too (GIT_CONFIG / GIT_CONFIG_GLOBAL redirect
//   `git config` writes on their own).
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
import assert from "node:assert/strict"
import { execFileSync, spawnSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
// Mutation mode (§1.1): detect_mutation.test.mjs points this at a mutated COPY of the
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

  const factory = new Function(`${region}\nreturn { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, DETECT_WALKUP_MAX_DEPTH, DETECT_ANCHOR_MIN }`)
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
      // R2-7: a SKIP is never counted as a PASS (§11.4.3 / §11.4.289(E)).
      results.push({ name, ok: true, skip: typeof note === "string" && /(^|:: )SKIP\b/.test(note) || (typeof note === "string" && note.startsWith("SKIP")), note })
      console.log(`${results[results.length - 1].skip ? "SKIP" : "PASS"} ${name}${note ? ` :: ${note}` : ""}`)
    } catch (err) {
      results.push({ name, ok: false, note: String(err.message ?? err) })
      console.log(`FAIL ${name} :: ${err.message ?? err}`)
    }
  })()
}

const { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, DETECT_WALKUP_MAX_DEPTH } = loadPredicate()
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
  gitInit(dir) // R2-6: independent of $TMPDIR ancestry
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

await record("j22/walkup-root-boundary: an empty filesystem walks to / and falls back to the normalised START (env-independent, unit-class)", async () => {
  // Gate-logic/unit test with an EMPTY-WORLD io (§11.4.289(C)): it must not depend on
  // what sits above $TMPDIR, so it also kills the root-boundary mutant when j5 SKIPs.
  const empty = { ...io, fileExists: async () => false, pathExists: async () => false, gitToplevel: async () => null }
  const d = await detectConstitution("/q/r//s/./t", empty)
  assert.equal(d.state, "missing")
  assert.equal(d.root, "/q/r/s/t", "fallback is the normalised start, never a popped ancestor")
  const r = await detectConstitution("/", empty)
  assert.equal(r.root, "/")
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
await record("j10/non-string-cwd: every non-string / empty cwd => missing, no throw (class table)", async () => {
  // R4-4 / C14: the CHANGELOG claims "a non-string cwd keeps returning missing instead of throwing".
  // Symbol is excluded on purpose: it cannot be interpolated into a path by ANY caller.
  const cases = [["undefined", undefined], ["null", null], ["number 0", 0], ["number 5", 5], ["NaN", NaN], ["true", true], ["false", false], ["object", {}], ["array", []], ["empty string", ""]]
  for (const [label, v] of cases) {
    let d
    try {
      d = await detectConstitution(v, io)
    } catch (e) {
      assert.fail(`${label}: threw ${e && e.message}`)
    }
    assert.equal(d.state, "missing", `${label}: state ${d.state}`)
    assert.equal(d.path, null, `${label}: path`)
  }
  return `${cases.length} kinds`
})

// j11 (R2-1, review round 2): a binding found at an INTERMEDIATE directory that is
//     not a project root must not be adopted. HOME is pointed at a sandbox dir so
//     the walk is bounded and independent of $TMPDIR ancestry.
const withHome = async (home, fn) => {
  const saved = process.env.HOME
  if (home === undefined) delete process.env.HOME
  else process.env.HOME = home
  try {
    return await fn()
  } finally {
    if (saved === undefined) delete process.env.HOME
    else process.env.HOME = saved
  }
}
await record("j11a/not-a-project-parent: non-git dir beside a canon checkout in a Projects folder stays missing", async () => {
  const outer = path.join(tmp, "h11a-outer")
  const home = path.join(outer, "home")
  fs.mkdirSync(home, { recursive: true })
  gitInit(outer) // a .git above HOME: still must not make the Projects folder a binder
  const projects = path.join(home, "Projects")
  writeTriad(path.join(projects, "constitution")) // a canon checkout, NO .git on Projects
  const cwd = path.join(projects, "newproj")
  fs.mkdirSync(cwd, { recursive: true })
  await withHome(home, async () => {
    const d = await detectConstitution(cwd, io)
    assert.equal(d.state, "missing", `got ${d.state} (root=${d.root})`)
    assert.equal(d.root, cwd)
  })
})
await record("j11b/submodules-dir: cwd in an uninitialised submodule dir resolves to the consumer, not to submodules/", async () => {
  const consumer = path.join(tmp, "consumer11b")
  fs.mkdirSync(path.join(consumer, "submodules", "engine"), { recursive: true })
  gitInit(consumer)
  writeTriad(path.join(consumer, "submodules", "constitution"))
  const expected = `submodule:${consumer}/submodules/constitution`
  for (const cwd of [path.join(consumer, "submodules", "engine"), path.join(consumer, "submodules")]) {
    const d = await detectConstitution(cwd, io)
    assert.equal(d.state, expected, `cwd=${cwd}: got ${d.state}`)
    assert.equal(d.root, consumer)
  }
})

// j13 (R2-3): `..` segments are collapsed lexically before the walk, so the
//     "never above HOME" bound holds. samePath disabled so only lexical logic counts.
await record("j13/dotdot-vs-home: cwd with .. segments staying inside HOME never adopts a binding at HOME", async () => {
  const outer13 = path.join(tmp, "h13-outer")
  const home = path.join(outer13, "home")
  fs.mkdirSync(path.join(home, "a"), { recursive: true })
  gitInit(outer13)
  gitInit(path.join(home, "a")) // a nested repo inside HOME: un-collapsed `a/..` would make HOME's binder adoptable
  fs.mkdirSync(path.join(home, "b"), { recursive: true })
  writeTriad(path.join(home, "constitution"))
  await withHome(home, async () => {
    const d = await detectConstitution(`${home}/a/../b`, { ...io, samePath: async () => false })
    assert.equal(d.state, "missing", `got ${d.state} (root=${d.root})`)
  })
})

// j14 (R2-4): a `.git` FILE (submodule checkout / linked worktree) stops the walk
//     exactly like a `.git` directory.
await record("j14/gitfile-stop: a .git FILE stops the walk (non-binding submodule checkout inside a binding consumer)", async () => {
  const consumer = path.join(tmp, "consumer14")
  const sub = path.join(consumer, "sub")
  fs.mkdirSync(path.join(sub, "src"), { recursive: true })
  gitInit(consumer)
  writeTriad(path.join(consumer, "submodules", "constitution"))
  fs.writeFileSync(path.join(sub, ".git"), "gitdir: ../.git/modules/sub\n")
  const d = await detectConstitution(path.join(sub, "src"), io)
  assert.equal(d.root, sub, `walk did not stop at the .git file: root=${d.root}`)
  assert.equal(d.state, "missing")
})

// j15 (R2-5): a binding AT HOME is never adopted (the HOME guard runs before the
//     binding probe). A .git above HOME makes the binding adoptable by the
//     R2-1 rule, so only the guard order keeps it out.
await record("j15/home-binding: binding at HOME itself is not adopted from a subdir", async () => {
  const outer = path.join(tmp, "h15")
  const home = path.join(outer, "home")
  fs.mkdirSync(path.join(home, "sub"), { recursive: true })
  gitInit(outer)
  writeTriad(path.join(home, "constitution"))
  await withHome(home, async () => {
    const d = await detectConstitution(path.join(home, "sub"), io)
    assert.equal(d.state, "missing", `got ${d.state} (root=${d.root})`)
    assert.equal(d.root, path.join(home, "sub"))
  })
})

// j12 (R2-2 / I-3, data safety): exported repository-locating git variables must not
//     let the suite touch an unrelated repository. EXPECTED_SCRUB is an INDEPENDENT
//     literal oracle (it is not read from this file's own scrub line, or a mutant
//     that drops a name would also stop exporting it). jg ties it to the canon list.
const EXPECTED_SCRUB = "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")
const EXPECTED_CONFIG_VARS = ["GIT_CONFIG", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS"]

await record("jg/scrub-list-is-canon: the scrub list equals CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh", async () => {
  const lib = path.join(REPO_ROOT, "scripts", "lib", "constitution_layout.sh")
  if (!fs.existsSync(lib)) return `SKIP (no ${lib} in this checkout)`
  const m = fs.readFileSync(lib, "utf8").match(/^CL_GIT_SCRUB_VARS="([^"]+)"/m)
  assert.ok(m, "CL_GIT_SCRUB_VARS not found (instrument blind)")
  assert.deepEqual(EXPECTED_SCRUB, m[1].split(/\s+/))
})

await record("j12b/scrub-effective: no repository-locating or GIT_CONFIG* variable survives in this process", async () => {
  const leaked = Object.keys(process.env).filter((k) => EXPECTED_SCRUB.includes(k) || /^GIT_CONFIG/.test(k))
  assert.deepEqual(leaked, [], `git variables survived the scrub: ${leaked.join(",")}`)
})

if (!process.env.PI_CONSTITUTION_TEST_CHILD) {
  await record("j12/git-env-scrub: exported git variables cannot alter an unrelated repository", async () => {
    const victim = path.join(tmp, "victim")
    fs.mkdirSync(victim, { recursive: true })
    execFileSync("git", ["-C", victim, "init", "-q"], { stdio: "ignore", env: process.env })
    execFileSync("git", ["-C", victim, "config", "user.email", "victim@example.invalid"], { stdio: "ignore", env: process.env })
    const gd = path.join(victim, ".git")
    const snap = () => {
      const out = []
      const walk = (d) => {
        for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((x, y) => x.name.localeCompare(y.name))) {
          const p = path.join(d, e.name)
          if (e.isDirectory()) { if (e.name !== "logs") walk(p) } else out.push(`${path.relative(gd, p)}:${fs.readFileSync(p, "utf8")}`)
        }
      }
      walk(gd)
      return out.join("\n")
    }
    const before = snap()
    // control needle: the snapshot instrument must see a change
    fs.appendFileSync(path.join(gd, "config"), "# needle\n")
    assert.notEqual(snap(), before, "snapshot instrument is blind (control needle not seen)")
    fs.writeFileSync(path.join(gd, "config"), fs.readFileSync(path.join(gd, "config"), "utf8").replace("# needle\n", ""))
    assert.equal(snap(), before, "needle removal did not restore the snapshot")
    const leak = {}
    for (const k of EXPECTED_SCRUB) leak[k] = "x"
    Object.assign(leak, { GIT_DIR: gd, GIT_COMMON_DIR: gd, GIT_WORK_TREE: victim, GIT_INDEX_FILE: path.join(gd, "index"), GIT_NO_REPLACE_OBJECTS: "1" })
    for (const k of EXPECTED_CONFIG_VARS) leak[k] = path.join(gd, "config")
    leak.GIT_CONFIG_COUNT = "0"
    leak.GIT_CONFIG_NOSYSTEM = "1"
    leak.GIT_CONFIG_PARAMETERS = "'user.email=leak@x'"
    const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url)], {
      env: { ...process.env, ...leak, PI_CONSTITUTION_TEST_CHILD: "1" },
      encoding: "utf8",
    })
    assert.equal(snap(), before, "victim repository (.git, logs excluded) was modified under exported git variables")
    assert.equal(r.status, 0, `child suite failed under exported git variables:\n${(r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL")).join("\n")}`)
  })
}

// ---- round 4: proof-of-batch additions (review r3: reviewer mutations N1..N8) ----

// I-1: the lexical normaliser pops the previous segment on `..` (kills N4), and
//      the start is normalised even without `..` (kills N6).
await record("j16a/normalise: detectNormalizePath table", async () => {
  for (const [inp, out] of [["/a/b/../c", "/a/c"], ["/a/./b//c/", "/a/b/c"], ["/../a", "/a"], ["/a/..", "/"], ["/a/b/c/../../d", "/a/d"], ["rel/../x", "rel/../x"], ["", ""]]) {
    assert.equal(detectNormalizePath(inp), out, `normalise(${inp})`)
  }
})
await record("j16b/normalise-walk: repo/x/../y resolves to the OUTER repo, not the nested repo x", async () => {
  const repo = path.join(tmp, "j16")
  fs.mkdirSync(path.join(repo, "x"), { recursive: true })
  fs.mkdirSync(path.join(repo, "y"), { recursive: true })
  gitInit(repo)
  gitInit(path.join(repo, "x")) // a nested repo: dropping `..` without popping would stop here
  assert.equal(await findDetectRoot(`${repo}/x/../y`, io), repo)
  assert.equal(await findDetectRoot(`${repo}/./y`, io), repo, "`.` segment not normalised")
  assert.equal(await findDetectRoot(`${repo}//y//`, io), repo, "`//` not normalised")
})

// I-2 / N1: a .git AT HOME (dotfiles HOME) must not qualify a non-project binder.
await record("j17/dotfiles-home: a .git AT HOME does not make ~/Projects (holding a canon clone) a binder", async () => {
  const home = path.join(tmp, "h17")
  const projects = path.join(home, "Projects")
  fs.mkdirSync(path.join(projects, "newproj"), { recursive: true })
  gitInit(home)
  writeTriad(path.join(projects, "constitution"))
  await withHome(home, async () => {
    const d = await detectConstitution(path.join(projects, "newproj"), io)
    assert.equal(d.state, "missing", `got ${d.state} (root=${d.root})`)
    assert.equal(d.root, path.join(projects, "newproj"))
  })
})

// I-2 / N2, N3, N7: the binder scan reaches exactly as far as the walk does. With
//     cwd = binder/s (binder at walk index 1), a .git at walk index 15 qualifies
//     the binder and one at index 16 does not. HOME is pointed at a sandbox so
//     ancestry above it never matters.
const depthFixture = (label, gitIndex) => {
  const home = path.join(tmp, `h18${label}`)
  const base = path.join(home, "base") // gets the .git; walk index = gitIndex
  const chain = Array.from({ length: gitIndex - 1 }, (_, i) => `c${i}`)
  const binder = path.join(base, ...chain)
  fs.mkdirSync(path.join(binder, "s"), { recursive: true })
  gitInit(base)
  writeTriad(path.join(binder, "constitution"))
  return { home, binder, cwd: path.join(binder, "s") }
}
await record("j18a/binder-scan-depth: .git at walk index 15 qualifies the binder", async () => {
  const f = depthFixture("a", 15)
  await withHome(f.home, async () => {
    const d = await detectConstitution(f.cwd, io)
    assert.equal(d.state, `legacy:${f.binder}/constitution`, `got ${d.state}`)
  })
})
await record("j18b/binder-scan-depth: .git at walk index 16 (beyond the cap) does not", async () => {
  const f = depthFixture("b", 16)
  await withHome(f.home, async () => {
    const d = await detectConstitution(f.cwd, io)
    assert.equal(d.state, "missing", `got ${d.state} (root=${d.root})`)
  })
})

// N5: a non-git binder AT cwd is adopted even when a non-git triad dir lies above
//     it (otherwise the walk would continue and return the triad dir).
await record("j19/start-binder: a non-git binder at cwd wins over a triad-holding parent", async () => {
  const home = path.join(tmp, "h19")
  const parent = path.join(home, "P")
  const proj = path.join(parent, "proj")
  writeTriad(parent)
  writeTriad(path.join(proj, "submodules", "constitution"))
  await withHome(home, async () => {
    const d = await detectConstitution(proj, io)
    assert.equal(d.root, proj)
    assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
  })
})

// N8: the submodule-layout probe still applies at a directory NAMED submodules.
await record("j20/submodules-named-dir: a submodule-layout binder inside a directory named submodules is found", async () => {
  const consumer = path.join(tmp, "consumer20")
  fs.mkdirSync(path.join(consumer, "submodules"), { recursive: true })
  gitInit(consumer)
  writeTriad(path.join(consumer, "submodules", "submodules", "constitution"))
  const cwd = path.join(consumer, "submodules")
  const d = await detectConstitution(cwd, io)
  assert.equal(d.root, cwd)
  assert.equal(d.state, `submodule:${cwd}/submodules/constitution`)
})

// n-4: a cwd that is HOME (with a trailing or doubled slash) reports a clean root.
await record("j21/home-root-shape: cwd == HOME with trailing/double slash reports a normalised root", async () => {
  const home = path.join(tmp, "h21")
  fs.mkdirSync(home, { recursive: true })
  writeTriad(path.join(home, "constitution"))
  await withHome(home, async () => {
    for (const cwd of [`${home}/`, `${home}//`]) {
      const d = await detectConstitution(cwd, io)
      assert.equal(d.root, home, `root=${d.root}`)
      assert.ok(!d.path.includes("//"), `double slash in path ${d.path}`)
    }
  })
})


// ============================================================================
// R4 CLASS ROUND (§11.4.276(C)): the preconditions and fallbacks of findDetectRoot are
// pinned as ONE table per dimension instead of one mutant at a time.
//   dimension 1 (j23): every kind of HOME value x a dotfiles-HOME fixture
//   dimension 2 (j24): every return statement x a normalised and an unnormalised start
//   dimension 3 (j25): every kind of directory NAME around `submodules`
// Env-independent (empty-world io) wherever the filesystem above $TMPDIR could matter.
// ============================================================================
const emptyWorld = { ...io, fileExists: async () => false, pathExists: async () => false, gitToplevel: async () => null }

// j23 (R4-1 / C5 class): the HOME bound must hold for EVERY shape of HOME. A HOME that
// is not a usable absolute path cannot bound the walk, so there is NO walk-up then.
await record("j23/home-values: every HOME kind x dotfiles fixture (usable HOME bounds the walk; unusable HOME means no walk-up)", async () => {
  const home = path.join(tmp, "h23")
  const projects = path.join(home, "Projects")
  const proj = path.join(projects, "newproj")
  const consumer = path.join(tmp, "consumer23")
  fs.mkdirSync(proj, { recursive: true })
  fs.mkdirSync(path.join(consumer, "src"), { recursive: true })
  gitInit(home) // dotfiles repo AT home
  writeTriad(path.join(projects, "constitution")) // a canon clone in a plain parent folder
  gitInit(consumer)
  writeTriad(path.join(consumer, "submodules", "constitution"))
  const usable = [
    ["fixture home", home],
    ["trailing slash", `${home}/`],
    ["double slash", `${home}//`],
    ["dot segment", `${home}/./`],
    ["dotdot segment", `${path.join(home, "Projects")}/..`],
  ]
  const unusable = [["unset", undefined], ["empty", ""], ["root", "/"], ["relative", "h23"], ["relative dotdot", "../h23"], ["normalises to root", "/a/.."], ["whitespace", " "]]
  for (const [label, h] of usable) {
    await withHome(h, async () => {
      const d = await detectConstitution(proj, io)
      assert.equal(d.state, "missing", `usable HOME ${label}: got ${d.state} (root=${d.root})`)
      assert.equal(d.root, proj, `usable HOME ${label}: root ${d.root}`)
    })
  }
  for (const [label, h] of unusable) {
    await withHome(h, async () => {
      // the dotfiles .git at the real home must NOT make ~/Projects a binder
      const d = await detectConstitution(proj, io)
      assert.equal(d.state, "missing", `HOME ${label}: got ${d.state} (root=${d.root})`)
      assert.equal(d.root, proj, `HOME ${label}: root ${d.root}`)
      // no walk-up at all: a subdir of a bound consumer is NOT resolved to the consumer ...
      const s = await detectConstitution(path.join(consumer, "src"), io)
      assert.equal(s.state, "missing", `HOME ${label}: consumer subdir got ${s.state}`)
      assert.equal(s.root, path.join(consumer, "src"), `HOME ${label}: subdir root ${s.root}`)
      // ... but the start dir ITSELF is still evaluated (no walk needed)
      const c = await detectConstitution(consumer, io)
      assert.equal(c.state, `submodule:${consumer}/submodules/constitution`, `HOME ${label}: start dir itself ${c.state}`)
    })
  }
  return `${usable.length} usable + ${unusable.length} unusable HOME kinds`
})

// j24 (C8 / n-4 class): EVERY return of findDetectRoot, with a normalised and an
// unnormalised start. The reported root is always the NORMALISED path.
await record("j24/return-statements: every return of findDetectRoot x normalised/unnormalised start", async () => {
  const home = path.join(tmp, "h24")
  fs.mkdirSync(home, { recursive: true })
  const norm = (p) => p
  const messy = (p) => p.replace(/\/([^/]+)/, "//$1") + "/" // doubled first slash + trailing slash
  const dotted = (p, extra) => `${p}/${extra}/..` // .. returns to p
  await withHome(home, async () => {
    // (1) non-string / empty start: returned unchanged (j10). (2) unusable HOME: j23.
    // (3) root boundary and (9)/(10) exhaustion, with an empty world:
    for (const [label, start, want] of [
      ["root boundary, messy", "/q/r//s/./t/", "/q/r/s/t"],
      ["root boundary, dotdot", "/q/r/s/../t", "/q/r/t"],
      ["root itself", "/", "/"],
      ["exhaustion (20 levels), normalised", "/" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("/"), "/" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("/")],
      ["exhaustion (20 levels), messy", "//" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("//./") + "/", "/" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("/")],
      ["exhaustion (20 levels), dotdot", "/" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("/") + "/x/..", "/" + Array.from({ length: 20 }, (_, i) => `d${i}`).join("/")],
    ]) {
      const d = await detectConstitution(start, emptyWorld)
      assert.equal(d.state, "missing", `${label}: state`)
      assert.equal(d.root, want, `${label}: root ${d.root} != ${want}`)
    }
    // (9) relative start (up === p): returned as given, never throws
    const rel = await detectConstitution("rel/a//b", emptyWorld)
    assert.equal(rel.state, "missing")
    assert.equal(rel.root, "rel/a//b")
    // (4) at HOME: normalised root, messy forms
    for (const start of [home, `${home}/`, `${home}//`, `${home}/./`, dotted(home, "x")]) {
      const d = await detectConstitution(start, io)
      assert.equal(d.root, home, `HOME start ${start}: root ${d.root}`)
    }
    // (5) own .git at the start, (6) binder, (7) .git above, (8) triad above, each messy
    const proj = path.join(tmp, "p24")
    const sub = path.join(proj, "src", "deep")
    fs.mkdirSync(sub, { recursive: true })
    gitInit(proj)
    for (const f of [norm, messy, (p) => dotted(p, "zz")]) {
      const dd = await detectConstitution(f(sub), io)
      assert.equal(dd.root, proj, `(7) .git above, start ${f(sub)}: root ${dd.root}`)
      const d0 = await detectConstitution(f(proj), io)
      assert.equal(d0.root, proj, `(5) own .git, start ${f(proj)}: root ${d0.root}`)
    }
    const tri = path.join(tmp, "t24")
    fs.mkdirSync(path.join(tri, "a", "b"), { recursive: true })
    writeTriad(tri)
    for (const f of [norm, messy, (p) => dotted(p, "zz")]) {
      const d = await detectConstitution(f(path.join(tri, "a", "b")), emptyWorld === io ? io : { ...io, gitToplevel: async () => null })
      assert.equal(d.root, tri, `(8) triad above, start ${f(path.join(tri, "a", "b"))}: root ${d.root}`)
    }
    const mono = path.join(tmp, "m24")
    const pkg = path.join(mono, "pkg")
    fs.mkdirSync(path.join(pkg, "src"), { recursive: true })
    gitInit(mono)
    writeTriad(path.join(pkg, "submodules", "constitution"))
    for (const f of [norm, messy, (p) => dotted(p, "zz")]) {
      const d = await detectConstitution(f(path.join(pkg, "src")), io)
      assert.equal(d.root, pkg, `(6) binder scan, start ${f(path.join(pkg, "src"))}: root ${d.root}`)
      const d0 = await detectConstitution(f(pkg), io)
      assert.equal(d0.root, pkg, `(6) binder at start, start ${f(pkg)}: root ${d0.root}`)
    }
  })
  return "9 returns x 3 start shapes"
})

// j25 (R4-3 / C13 class): directory NAMES around `submodules`. Only a directory named
// EXACTLY `submodules` is exempt from the legacy `constitution/` binder rule.
await record("j25/submodules-names: exact `submodules` is exempt, names merely ending in or containing it are binders", async () => {
  const home = path.join(tmp, "h25")
  fs.mkdirSync(home, { recursive: true })
  await withHome(home, async () => {
    for (const [name, isBinder] of [["mysubmodules", true], ["git-submodules", true], ["submodules2", true], ["xsubmodules", true], ["submodules", false]]) {
      const consumer = path.join(tmp, `c25-${name}`)
      const dir = path.join(consumer, name)
      fs.mkdirSync(path.join(dir, "s"), { recursive: true })
      gitInit(consumer)
      writeTriad(path.join(dir, "constitution")) // legacy-layout triad inside a dir called <name>
      const d = await detectConstitution(path.join(dir, "s"), io)
      if (isBinder) {
        assert.equal(d.state, `legacy:${dir}/constitution`, `${name}: expected legacy binder, got ${d.state} (root=${d.root})`)
        assert.equal(d.root, dir)
      } else {
        // consumer/submodules/constitution IS the consumer's own submodule layout: the walk
        // must pass the `submodules` dir (never adopt it as a legacy binder) and bind the PROJECT.
        assert.equal(d.root, consumer, `${name}: must walk on to the project root, got ${d.root}`)
        assert.equal(d.state, `submodule:${consumer}/submodules/constitution`, `${name}: got ${d.state}`)
      }
    }
    // `submodules` deeper in the path (not the last segment) never exempts anything
    const c2 = path.join(tmp, "c25-deep")
    const inner = path.join(c2, "submodules", "pkg")
    fs.mkdirSync(path.join(inner, "s"), { recursive: true })
    gitInit(c2)
    writeTriad(path.join(inner, "constitution"))
    const d2 = await detectConstitution(path.join(inner, "s"), io)
    assert.equal(d2.state, `legacy:${inner}/constitution`, `deep: got ${d2.state} (root=${d2.root})`)
  })
  return "5 names + deep"
})

const failed = results.filter((r) => !r.ok)
const skipped = results.filter((r) => r.ok && r.skip)
console.log(`\n${results.length - failed.length - skipped.length} passed, ${skipped.length} skipped, ${failed.length} failed (${results.length} total)`)
process.exit(failed.length === 0 ? 0 : 1)

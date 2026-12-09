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
import { execFile, execFileSync, spawn, spawnSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
// Mutation mode (§1.1): detect_mutation.test.mjs points this at a mutated COPY of the
// shipped file so the same assertions are proven load-bearing. Default: shipped.
const SHIPPED = process.env.PI_CONSTITUTION_SRC || path.join(HERE, "pi-constitution.ts")
// Hermetic suite environment (T3, review R5-5/R5-6): HOME, TMPDIR and
// GIT_CEILING_DIRECTORIES are pinned to the sandbox BEFORE any fixture exists, so the
// result does not depend on the parent HOME (unset, empty, real) or on a TMPDIR that
// sits inside a git repository. The sandbox location honours PI_CONSTITUTION_TEST_TMP.
const TMP_BASE = fs.realpathSync(fs.mkdtempSync(path.join(process.env.PI_CONSTITUTION_TEST_TMP || os.tmpdir(), "pi-constitution-detect-")))
fs.mkdirSync(path.join(TMP_BASE, ".home"))
fs.mkdirSync(path.join(TMP_BASE, ".tmp"))
process.env.HOME = path.join(TMP_BASE, ".home")
process.env.TMPDIR = path.join(TMP_BASE, ".tmp")
process.env.GIT_CEILING_DIRECTORIES = path.dirname(TMP_BASE)
// Test h compares with a user-level copy only when one is named explicitly; the suite
// never reads the operator's real ~/.pi.
const USER_COPY = process.env.PI_CONSTITUTION_USER_COPY || ""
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

  // Round-4 functions are looked up with typeof, so the suite still RUNS against a region
  // that lacks them (the RED baseline): every row that needs one then fails as ABSENT.
  const opt = (n) => `${n}: typeof ${n} === "function" ? ${n} : null`
  const factory = new Function(`${region}\nreturn { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, DETECT_ANCHOR_MIN, ${["detectBoundHead", "detectGitEnv", "detectGitRepo", "detectSubmodulePathMap", "detectConfigEntries"].map(opt).join(", ")} }`)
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
    // The shipped adapter's contract (pi-constitution.ts constitutionIo.runGit): null when
    // git cannot be started, { code: null } when it was killed or timed out, otherwise the
    // exit code and output. The shipped region builds argv and env itself (detectGit /
    // detectGitEnv); this adapter only runs it. One test seam: GIT_TEST_ASSUME_DIFFERENT_OWNER
    // stands in for a repository owned by another user (the suite cannot chown), so it is
    // passed through the shipped scrub. F2: GIT_CEILING_DIRECTORIES is pinned at suite
    // level (above) and survives the scrub, so git never discovers a repository above the
    // sandbox.
    // A whole answer keeps the shipped 1 MiB buffer; a head read (review r6 NEW-F) returns
    // exactly the first `head` bytes as { code: null, stopped: true } when git printed more
    // (k23 runs the shipped adapter itself).
    runGit: async (argv, env, head) => {
      const e = { ...env }
      if (process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER !== undefined) e.GIT_TEST_ASSUME_DIFFERENT_OWNER = process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER
      const r = spawnSync("git", argv, { env: e, timeout: 5000, maxBuffer: head === undefined ? 1 << 20 : 1 << 30 })
      if (r.error && (r.error.code === "ENOENT" || r.error.code === "EACCES")) return null
      if (r.error || r.status === null) return { code: null, stdout: "", stderr: "" }
      if (head !== undefined && r.stdout.length > head) return { code: null, stopped: true, stdout: r.stdout.subarray(0, head).toString("utf8"), stderr: r.stderr.subarray(0, head).toString("utf8") }
      return { code: r.status, stdout: r.stdout.toString("utf8"), stderr: r.stderr.toString("utf8") }
    },
    environ: async () => ({ ...process.env }),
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
    readText: async (p) => {
      try {
        return fs.readFileSync(p, "utf8")
      } catch {
        return null
      }
    },
    // realpath(3), as the shipped adapter (k15): symlinks and `..` are taken in order, the
    // way chdir and git resolve a cwd. fs.realpathSync collapses `..` lexically first
    // (measured: <link>/../b names the link's own sibling, not the target's).
    realPath: async (p) => {
      try {
        return fs.realpathSync.native(p)
      } catch {
        return null
      }
    },
    envValue: async (name) => process.env[name],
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

const { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, detectBoundHead, detectGitEnv, detectGitRepo, detectSubmodulePathMap } = loadPredicate()
const need = (fn, name) => {
  assert.equal(typeof fn, "function", `ABSENT: ${name} is not defined in the shipped detection region`)
  return fn
}
const io = realIo()
const tmp = TMP_BASE
process.on("exit", () => {
  try {
    // §11.4.287(C)(3): delete only the sandbox this test created (a mkdtemp child named for it)
    if (path.basename(tmp).startsWith("pi-constitution-detect-")) fs.rmSync(tmp, { recursive: true, force: true })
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
  // SPEC 5.3 D2/D3: a nested triad does not stop the walk; the root is the git anchor,
  // which holds no triad, so the state is missing (it was missing before as well).
  assert.equal(d.root, proj)
  assert.equal(d.state, "missing")
  return `root=${d.root} state=${d.state}`
})

// (h) The two shipped copies stay in step (marker region byte-identical), but
//     ONLY when the user-level copy is an independent regular file. F3 (review
//     2026-12-07): on a host where ~/.pi/agent/extensions/pi-constitution.ts is a
//     symlink into a checkout of this repo, h compared the vehicle with main (red
//     in every vehicle touching the predicate) or a file with itself (always
//     green). Both paths are resolved; same file => note, other checkout of this
//     repository (a .git above the target) => SKIP with reason; otherwise compare.
await record("h/copies-in-step: plugin copy and user-level copy share the predicate", async () => {
  if (USER_COPY === "" || !fs.existsSync(USER_COPY)) return "SKIP (no user-level copy named; set PI_CONSTITUTION_USER_COPY to compare)"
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
    runGit: async () => null, // git cannot be started (permission gate, not installed)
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
  // Precondition: GIT_CEILING_DIRECTORIES (pinned to the sandbox's parent) hides any
  // .git above the sandbox, so this case no longer depends on where TMPDIR lives.
  assert.equal(process.env.GIT_CEILING_DIRECTORIES, path.dirname(tmp), "ceiling not pinned")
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
  // The empty world: every directory exists, holds nothing and is no symlink, so realPath
  // names any directory as it is spelled (normalised) and no .git entry resolves.
  const empty = { ...io, fileExists: async () => false, runGit: async () => null, realPath: async (p) => (p.split("/").includes(".git") ? null : detectNormalizePath(p)) }
  const d = await detectConstitution("/q/r//s/./t", empty)
  assert.equal(d.state, "missing")
  assert.equal(d.root, "/q/r/s/t", "fallback is the normalised start, never a popped ancestor")
  const r = await detectConstitution("/", empty)
  assert.equal(r.root, "/")
})

// j6 (G3 decided by the operator, 2026-12-08, SPEC 5.3.4): the walk starts at the PHYSICAL
//     cwd. A link inside a bound project that points at another repository IS that
//     repository: the root is the target repository, never the link spelling, never the
//     project the link sits in and never a parent of the target.
await record("j6/walkup-symlink: a cwd symlinked into another repository is that repository (physical cwd, G3)", async () => {
  const proj = path.join(tmp, "walk-sym")
  fs.mkdirSync(path.join(proj, "sub"), { recursive: true })
  gitInit(proj)
  writeTriad(path.join(proj, "submodules", "constitution"))
  const outside = path.join(tmp, "walk-sym-outside")
  fs.mkdirSync(outside, { recursive: true })
  gitInit(outside) // a different, unbound repo
  const link = path.join(proj, "sub", "link")
  fs.symlinkSync(outside, link)
  const d = await detectConstitution(link, io)
  assert.equal(d.root, outside, `root is not the physical repository: ${d.root}`)
  assert.equal(d.evidence.anchor, outside, `anchor: ${d.evidence.anchor}`)
  assert.equal(d.state, "missing", "the link's own project bound through the link")
  return `root=${d.root} state=${d.state}`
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

// j6b (G3): a link to a directory outside any repository adopts nothing: the physical cwd
//     has no anchor, so nothing is bound (the old lexical walk bound the link's project).
await record("j6b/walkup-symlink-nogit: a cwd symlinked to a non-git directory binds nothing (physical cwd, G3)", async () => {
  const proj = path.join(tmp, "walk-sym2")
  fs.mkdirSync(path.join(proj, "sub"), { recursive: true })
  gitInit(proj)
  writeTriad(path.join(proj, "submodules", "constitution"))
  const outside = path.join(tmp, "walk-sym2-outside")
  fs.mkdirSync(outside, { recursive: true }) // plain dir, no .git
  const link = path.join(proj, "sub", "link")
  fs.symlinkSync(outside, link)
  const d = await detectConstitution(link, io)
  assert.equal(d.root, outside, `root: ${d.root}`)
  assert.equal(d.evidence.anchor, null, `anchor: ${d.evidence.anchor}`)
  assert.equal(d.state, "missing", "the link's own project bound through the link")
  assert.equal((await detectConstitution(path.join(proj, "sub"), io)).state, `submodule:${proj}/submodules/constitution`, "control needle: the project itself binds")
  return `root=${d.root}`
})

// j6c (review r2 G3, decided 2026-12-08): a cwd spelled through a symlink INTO ANOTHER
//     REPOSITORY gives the same answer as its physical spelling: repository B, which binds
//     nothing. The old lexical walk bound the spelling's project A.
await record("j6c/walkup-symlink-into-repo: both spellings give the physical answer (B binds nothing; G3)", async () => {
  const A = path.join(tmp, "g3-A")
  const B = path.join(tmp, "g3-B")
  fs.mkdirSync(A, { recursive: true })
  fs.mkdirSync(path.join(B, "sub", "x"), { recursive: true })
  gitInit(A)
  gitInit(B)
  writeTriad(path.join(A, "constitution"))
  fs.symlinkSync(path.join(B, "sub"), path.join(A, "link"))
  const lexical = await detectConstitution(path.join(A, "link", "x"), io)
  const physical = await detectConstitution(path.join(B, "sub", "x"), io)
  assert.equal(lexical.state, "missing", `symlinked spelling: ${lexical.state}`)
  assert.equal(physical.state, "missing", `physical cwd: ${physical.state}`)
  assert.equal(lexical.root, B, `symlinked spelling root: ${lexical.root}`)
  assert.equal(physical.root, B, `physical root: ${physical.root}`)
  assert.equal((await detectConstitution(A, io)).state, `legacy:${A}/constitution`, "control needle: A itself binds")
  return `symlinked=${lexical.state}@${lexical.root} physical=${physical.state}@${physical.root}`
})




// F7: a non-string cwd keeps returning "missing" (as main did), never throws.
await record("j10/non-string-cwd: every non-string / empty cwd => missing, no throw (class table)", async () => {
  // R4-4 / C14: the CHANGELOG claims "a non-string cwd keeps returning missing instead of throwing".
  // R5-9: Symbol is included; detectConstitution converts with String() before any path use.
  const cases = [["undefined", undefined], ["null", null], ["number 0", 0], ["number 5", 5], ["NaN", NaN], ["true", true], ["false", false], ["object", {}], ["array", []], ["empty string", ""], ["Symbol", Symbol("cwd")]]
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



// N5: a non-git binder AT cwd is adopted even when a non-git triad dir lies above
//     it (otherwise the walk would continue and return the triad dir).
await record("j19/start-binder: a non-git binder at cwd wins over a triad-holding parent", async () => {
  const home = path.join(tmp, "h19")
  const parent = path.join(home, "P")
  const proj = path.join(parent, "proj")
  writeTriad(parent)
  writeTriad(path.join(proj, "submodules", "constitution"))
  void home
  const d = await detectConstitution(proj, io)
  assert.equal(d.root, proj)
  assert.equal(d.state, `submodule:${proj}/submodules/constitution`)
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



// ============================================================================
// R4 CLASS ROUND (§11.4.276(C)): the preconditions and fallbacks of findDetectRoot are
// pinned as ONE table per dimension instead of one mutant at a time.
//   dimension 1 (j23): every kind of HOME value x a dotfiles-HOME fixture
//   dimension 2 (j24): every return statement x a normalised and an unnormalised start
//   dimension 3 (j25): every kind of directory NAME around `submodules`
// Env-independent (empty-world io) wherever the filesystem above $TMPDIR could matter.
// ============================================================================
const emptyWorld = { ...io, fileExists: async () => false, runGit: async () => null }
void emptyWorld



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

// ============================================================================
// ROUND 4 (structural, §11.4.276(E)(1)): the class "the code's idea of which repository
// holds a path, and of what that repository registers, differs from git's facts". The
// shipped code now ASKS git (detectGit / detectGitRepo / detectBoundHead); these rows pin
// that seam: how git is run (environment, bare repositories), how its three answers are
// read (a repository, "no repository", a refusal) and that the audit uses the same seam.
// ============================================================================
const withEnv = async (vars, fn) => {
  const saved = {}
  for (const k of Object.keys(vars)) {
    saved[k] = Object.prototype.hasOwnProperty.call(process.env, k) ? process.env[k] : undefined
    if (vars[k] === undefined) delete process.env[k]
    else process.env[k] = vars[k]
  }
  try {
    return await fn()
  } finally {
    for (const k of Object.keys(saved)) {
      if (saved[k] === undefined) delete process.env[k]
      else process.env[k] = saved[k]
    }
  }
}
const gitOut = (dir, args) => execFileSync("git", ["-C", dir, ...args], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim()
function commitAll(dir) {
  execFileSync("git", ["-C", dir, "add", "-A"], { stdio: "ignore" })
  execFileSync("git", ["-C", dir, "commit", "-q", "--allow-empty", "-m", "c"], { stdio: "ignore" })
}

// k1 (review r3 F1): the audit's bound HEAD. A bare repository planted at the binding
//     answers a plain `git -C <binding> rev-parse HEAD` with ITS commit (forged); git run
//     with safe.bareRepository=explicit refuses it. HEAD must also name a commit.
await record("k1/bound-head: detectBoundHead returns git's HEAD commit, never a forged or non-commit one", async () => {
  const bound = need(detectBoundHead, "detectBoundHead")
  const real = path.join(tmp, "k1-real")
  writeTriad(real)
  gitInit(real)
  commitAll(real)
  const head = gitOut(real, ["rev-parse", "HEAD"])
  assert.match(head, /^[0-9a-f]{40,64}$/, "control needle: fixture HEAD")
  assert.equal(await bound(real, io), head, "real repository")
  // F1: a bare repository planted inside a work tree, at the binding directory.
  const src = path.join(tmp, "k1-src")
  fs.mkdirSync(src)
  gitInit(src)
  commitAll(src)
  const forged = gitOut(src, ["rev-parse", "HEAD"])
  execFileSync("git", ["clone", "-q", "--bare", src, path.join(tmp, "k1-bare")], { stdio: "ignore" })
  const host = path.join(tmp, "k1-host")
  fs.mkdirSync(host)
  gitInit(host)
  const b = path.join(host, "constitution")
  writeTriad(b)
  fs.cpSync(path.join(tmp, "k1-bare"), b, { recursive: true })
  assert.equal(gitOut(b, ["rev-parse", "HEAD"]), forged, "control needle: plain git reports the forged commit")
  assert.equal(await bound(b, io), null, "a planted bare repository's HEAD was reported")
  // unborn HEAD (no commit yet): null
  const unborn = path.join(tmp, "k1-unborn")
  fs.mkdirSync(unborn)
  gitInit(unborn)
  assert.equal(await bound(unborn, io), null, "unborn HEAD")
  // HEAD detached at a TREE object: `rev-parse HEAD` prints the tree, HEAD^{commit} fails
  const tr = path.join(tmp, "k1-tree")
  fs.mkdirSync(tr)
  gitInit(tr)
  commitAll(tr)
  const tree = gitOut(tr, ["write-tree"])
  fs.writeFileSync(path.join(tr, ".git", "HEAD"), `${tree}\n`)
  assert.equal(gitOut(tr, ["rev-parse", "HEAD"]), tree, "control needle: plain HEAD names the tree")
  assert.equal(await bound(tr, io), null, "a HEAD naming a tree was reported as a commit")
  // the answer is read strictly: one full hexadecimal object name and one newline
  const fake = (r) => ({ ...io, runGit: async () => r })
  for (const [label, r] of [["git unavailable", null], ["killed", { code: null, stdout: `${head}\n`, stderr: "" }], ["exit 1", { code: 1, stdout: `${head}\n`, stderr: "" }], ["garbage", { code: 0, stdout: "not-a-sha\n", stderr: "" }], ["two lines", { code: 0, stdout: `${head}\n${head}\n`, stderr: "" }], ["no newline", { code: 0, stdout: head, stderr: "" }], ["short", { code: 0, stdout: `${head.slice(0, 12)}\n`, stderr: "" }]]) {
    assert.equal(await bound(real, fake(r)), null, `${label}: read as a HEAD`)
  }
  assert.equal(await bound(real, fake({ code: 0, stdout: `${head}\n`, stderr: "" })), head, "control needle: a well-formed answer is read")
  return `real=${head.slice(0, 12)} forged-refused unborn tree strict-read`
})

// k2: the audit reads the bound HEAD through the same git seam (no raw `rev-parse HEAD`).
await record("k2/audit-uses-bound-head: auditConstitution reads the bound HEAD only through detectBoundHead", async () => {
  const src = fs.readFileSync(SHIPPED, "utf8")
  const outside = src.slice(0, src.indexOf(BEGIN)) + src.slice(src.indexOf(END))
  assert.ok(outside.includes("async function auditConstitution"), "instrument blind: auditConstitution not seen outside the region")
  assert.ok(/await detectBoundHead\(cPath, /.test(outside), "the audit does not call detectBoundHead(cPath, ...)")
  assert.ok(!/"rev-parse",\s*"HEAD"/.test(outside), "a raw `git rev-parse HEAD` is still run outside the detection region")
})

// k3: the environment git is run with. Every GIT_* variable could redirect discovery
//     (GIT_DIR, GIT_WORK_TREE, GIT_CONFIG_*: review r3 G8); only the two discovery inputs
//     of the contract survive. LC_ALL=C pins the messages the "no repository" test reads.
//     GIT_NO_LAZY_FETCH=1 is set by the seam itself (review r5 NEW-A, k16/k17): an
//     inherited value, "0" included, never survives.
await record("k3/git-env: detectGitEnv keeps only the two discovery GIT_* inputs, drops LANGUAGE, pins LC_ALL=C and GIT_NO_LAZY_FETCH=1", async () => {
  const ge = need(detectGitEnv, "detectGitEnv")
  const input = {
    PATH: "/bin", HOME: "/h", LANG: "fr_FR.UTF-8", LC_ALL: "fr_FR.UTF-8", LANGUAGE: "fr",
    GIT_DIR: "/x/.git", GIT_WORK_TREE: "/x", GIT_INDEX_FILE: "/x/i", GIT_COMMON_DIR: "/x/.git",
    GIT_CONFIG_PARAMETERS: "'core.worktree=/x'", GIT_CONFIG_COUNT: "1", GIT_CONFIG_KEY_0: "core.worktree", GIT_CONFIG_VALUE_0: "/x",
    GIT_CONFIG_GLOBAL: "/x/g", GIT_OPTIONAL_LOCKS: "0", GIT_TEST_ASSUME_DIFFERENT_OWNER: "1",
    GIT_CEILING_DIRECTORIES: "/c", GIT_DISCOVERY_ACROSS_FILESYSTEM: "1", GIT_NO_LAZY_FETCH: "0",
  }
  const out = ge(input)
  assert.deepEqual(Object.keys(out).sort(), ["GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM", "GIT_NO_LAZY_FETCH", "HOME", "LANG", "LC_ALL", "PATH"])
  assert.equal(out.LC_ALL, "C")
  assert.equal(out.GIT_NO_LAZY_FETCH, "1", "an inherited GIT_NO_LAZY_FETCH=0 survived")
  assert.equal(out.GIT_CEILING_DIRECTORIES, "/c")
  assert.equal(out.PATH, "/bin")
  assert.equal(input.GIT_DIR, "/x/.git", "the input object was modified")
  assert.equal(input.GIT_NO_LAZY_FETCH, "0", "the input object was modified")
  assert.deepEqual(ge(undefined), { LC_ALL: "C", GIT_NO_LAZY_FETCH: "1" })
  assert.deepEqual(ge(null), { LC_ALL: "C", GIT_NO_LAZY_FETCH: "1" })
})

// k4 (review r3 F6): a relative cwd is out of scope. No walk and no probe: the state is
//     missing and the root is the start as given. The io budget runs FIRST, before any
//     unbudgeted call: a guard that lets a relative cwd through is counted there (O16),
//     and is caught by assertion below as well. The double mutant D-O16 (guard removed AND
//     loops that end only at "/") dies by assertion too: the realPath of the cwd (G3)
//     resolves a relative spelling against the process cwd, so its walk ends at "/".
await record("k4/relative-cwd: a relative cwd is never walked or probed (missing, root unchanged)", async () => {
  const base = path.join(tmp, "k4")
  fs.mkdirSync(path.join(base, "rel", "app"), { recursive: true })
  gitInit(path.join(base, "rel"))
  writeTriad(path.join(base, "rel", "constitution"))
  writeTriad(path.join(base, "nr", "app", "constitution"))
  const saved = process.cwd()
  process.chdir(base)
  try {
    let calls = 0
    const budget = Object.fromEntries(Object.entries(io).map(([k, f]) => [k, async (...a) => {
      calls += 1
      if (calls > 400) throw new Error(`io budget exceeded at ${k}`)
      return f(...a)
    }]))
    const budgeted = await detectConstitution("rel/app", budget)
    assert.equal(calls, 0, `a relative cwd was probed ${calls} times`)
    assert.equal(budgeted.state, "missing")
    // control needles: spelled absolute, both layouts bind (so "missing" below is the rule)
    assert.equal((await detectConstitution(path.join(base, "rel", "app"), io)).state, `legacy:${base}/rel/constitution`)
    assert.equal((await detectConstitution(path.join(base, "nr", "app"), io)).state, `legacy:${base}/nr/app/constitution`)
    assert.equal(await findDetectRoot("rel/app", io), "rel/app", "the walk ran on a relative cwd")
    for (const cwd of ["rel/app", "nr/app", "./nr/app", "nr/app/", "nr/app/constitution/.."]) {
      const d = await detectConstitution(cwd, io)
      assert.equal(d.state, "missing", `${cwd}: state ${d.state}`)
      assert.equal(d.root, cwd, `${cwd}: root changed to ${d.root}`)
      assert.equal(d.evidence.outOfScope, true, `${cwd}: not marked out of scope`)
    }
    return "5 spellings, 0 io calls"
  } finally {
    process.chdir(saved)
  }
})

// k5: the self check reads git's three answers. Git unavailable: the structural .git-entry
//     fallback (case i). Git says "no repository" (an empty .git directory, which git skips)
//     or REFUSES (dubious ownership): not self, although a .git entry is present.
await record("k5/self-tri-state: 'no repository' and a refusal never yield self; only an unavailable git falls back", async () => {
  const c1 = path.join(tmp, "k5-dubious")
  writeTriad(c1)
  gitInit(c1)
  assert.equal((await detectConstitution(c1, io)).state, "self", "control needle: the tree is self when git answers")
  const d1 = await withEnv({ GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" }, () => detectConstitution(c1, io))
  assert.equal(d1.state, "missing", `dubious ownership: ${d1.state} (${d1.evidence.gitRootSource})`)
  // since k10, git refusing the cwd itself decides first (the self check is not reached)
  assert.equal(d1.evidence.cwdRefused, true, "the refusal was not read at the cwd")
  assert.notEqual(d1.evidence.isGitRoot, true)
  const c2 = path.join(tmp, "k5-emptygit")
  writeTriad(c2)
  fs.mkdirSync(path.join(c2, ".git"))
  const d2 = await detectConstitution(c2, io)
  assert.equal(d2.state, "missing", `empty .git directory: ${d2.state} (${d2.evidence.gitRootSource})`)
  assert.equal(d2.evidence.isGitRoot, false)
  return `dubious=${d1.state} empty-git=${d2.state}`
})

// k6 (review r3 G8): exported GIT_DIR / GIT_WORK_TREE make plain git report ANY directory
//     as a work-tree root; the shipped git seam must not inherit them.
await record("k6/git-env-redirect: exported GIT_DIR / GIT_WORK_TREE cannot make a plain directory self", async () => {
  const other = path.join(tmp, "k6-other")
  fs.mkdirSync(other)
  gitInit(other)
  const c = path.join(tmp, "k6-canon")
  writeTriad(c)
  const vars = { GIT_DIR: path.join(other, ".git"), GIT_WORK_TREE: c }
  const top = await withEnv(vars, () => execFileSync("git", ["-C", c, "rev-parse", "--show-toplevel"], { encoding: "utf8", env: process.env }).trim())
  assert.equal(top, c, "control needle: the exported variables do redirect plain git")
  const d = await withEnv(vars, () => detectConstitution(c, io))
  assert.equal(d.state, "missing", `GIT_DIR/GIT_WORK_TREE redirected detection: ${d.state}`)
})

// k7: GIT_CEILING_DIRECTORIES reaches git too. A repository above the ceiling is invisible
//     to the walk AND to git, so the binding is the non-git containment case (owned).
await record("k7/ceiling-reaches-git: a repository above a ceiling is invisible to git as well", async () => {
  const o = path.join(tmp, "k7-outer")
  const cwd = path.join(o, "a", "b")
  fs.mkdirSync(cwd, { recursive: true })
  gitInit(o)
  writeTriad(path.join(cwd, "constitution"))
  const ceiling = `${path.join(o, "a")}:${process.env.GIT_CEILING_DIRECTORIES}`
  const plain = await withEnv({ GIT_CEILING_DIRECTORIES: ceiling }, () => spawnSync("git", ["-C", path.join(cwd, "constitution"), "rev-parse", "--show-toplevel"], { encoding: "utf8", env: process.env }))
  assert.notEqual(plain.status, 0, "control needle: git honours the ceiling")
  const d = await withEnv({ GIT_CEILING_DIRECTORIES: ceiling }, () => detectConstitution(cwd, io))
  assert.equal(d.state, `legacy:${cwd}/constitution`, `got ${d.state}`)
  assert.equal(d.evidence.anchor, null)
})

// k8: a .gitmodules text git reads as BYTES, decoded by Node as UTF-8. An invalid byte
//     decodes to U+FFFD and could then match a path that really holds U+FFFD although git
//     maps a different path; a text holding U+FFFD is therefore not read at all (safe side:
//     not registered). Declared cost (SPEC 5.3.4): a path that legitimately holds U+FFFD is
//     never registered either.
function registeredLayout(A, dirName, pathBytes) {
  const dir = path.join(A, dirName)
  const b = path.join(dir, "constitution")
  fs.mkdirSync(dir, { recursive: true })
  gitInit(A)
  writeTriad(b)
  gitInit(b)
  commitAll(b)
  const rel = `${dirName}/constitution`
  execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${gitOut(b, ["rev-parse", "HEAD"])},${rel}`], { stdio: "ignore" })
  fs.writeFileSync(path.join(A, ".gitmodules"), Buffer.concat([Buffer.from('[submodule "x"]\n\tpath = '), pathBytes, Buffer.from("\n\turl = ./x\n")]))
  const mapped = spawnSync("git", ["-C", A, "submodule--helper", "status", "--", `:(literal)${rel}`], { encoding: "utf8" }).status === 0
  return { dir, b, mapped }
}
await record("k8/gitmodules-invalid-utf8: a .gitmodules holding U+FFFD after decoding registers nothing", async () => {
  // positive control: the same construction with an ASCII name binds
  const ok = registeredLayout(path.join(tmp, "k8-ascii"), "p", Buffer.from("p/constitution"))
  assert.equal(ok.mapped, true, "control needle: git maps the ASCII path")
  assert.equal((await detectConstitution(ok.dir, io)).state, `legacy:${ok.b}`, "control needle: the ASCII layout binds")
  // an invalid byte in .gitmodules, a directory really named with U+FFFD: git maps nothing
  const bad = registeredLayout(path.join(tmp, "k8-badbyte"), "p\uFFFD", Buffer.concat([Buffer.from("p"), Buffer.from([0xff]), Buffer.from("/constitution")]))
  assert.equal(bad.mapped, false, "control needle: git does not map the invalid byte")
  const d = await detectConstitution(bad.dir, io)
  assert.equal(d.state, "missing", `an invalid byte decoded to U+FFFD registered the binding: ${d.state}`)
  // the declared cost: a valid U+FFFD that git maps is not registered either (false missing)
  const valid = registeredLayout(path.join(tmp, "k8-valid"), "p\uFFFD", Buffer.from("p\uFFFD/constitution", "utf8"))
  assert.equal(valid.mapped, true, "control needle: git maps the valid U+FFFD spelling")
  assert.equal((await detectConstitution(valid.dir, io)).state, "missing", "declared safe divergence changed")
})

// k9: asking git must not run a command the repository's config names. Measured on git
//     2.53.0: `git ls-files` (the gitlink check) runs the core.fsmonitor hook of the anchor's
//     config; the shipped seam passes -c core.fsmonitor=false.
await record("k9/no-config-command: detection never runs the anchor's core.fsmonitor hook", async () => {
  const A = path.join(tmp, "k9-anchor")
  const b = path.join(A, "constitution")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  writeTriad(b)
  gitInit(b)
  commitAll(b)
  execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${gitOut(b, ["rev-parse", "HEAD"])},constitution`], { stdio: "ignore" })
  fs.writeFileSync(path.join(A, ".gitmodules"), '[submodule "constitution"]\n\tpath = constitution\n\turl = ./constitution\n')
  const mark = path.join(tmp, "k9-MARK")
  const hook = path.join(tmp, "k9-hook.sh")
  fs.writeFileSync(hook, `#!/bin/sh\necho ran >> "${mark}"\nexit 1\n`, { mode: 0o755 })
  execFileSync("git", ["-C", A, "config", "core.fsmonitor", hook], { stdio: "ignore" })
  spawnSync("git", ["-C", A, "ls-files", "--stage", "--", ":(literal)constitution"], { stdio: "ignore" })
  assert.equal(fs.existsSync(mark), true, "control needle: plain `git ls-files` runs the hook")
  fs.rmSync(mark)
  const d = await detectConstitution(A, io)
  assert.equal(d.state, `legacy:${b}`, `control needle: the registered binding binds (got ${d.state})`)
  assert.equal(fs.existsSync(mark), false, "detection ran the repository's core.fsmonitor hook")
})

// k16/k17 (review r5 NEW-A, probes p5 and p6): on a partial clone, an object git needs and
//     does not have is fetched from the promisor remote, and that fetch runs the command the
//     repository's config names (remote.<name>.uploadpack). The seam sets GIT_NO_LAZY_FETCH=1.
//     The remote is a nonexistent LOCAL path and the command a local stub that only writes a
//     marker and exits 1: no network. Each row first shows (control needle) that the same git
//     question asked without the variable DOES run the stub.
const promisorRemote = (A, id) => {
  const mark = path.join(tmp, `${id}-MARK`)
  const stub = path.join(tmp, `${id}-uploadpack.sh`)
  fs.writeFileSync(stub, `#!/bin/sh\necho ran >> "${mark}"\nexit 1\n`, { mode: 0o755 })
  for (const [k, v] of [["remote.origin.url", path.join(tmp, `${id}-no-such-remote`)], ["remote.origin.promisor", "true"], ["remote.origin.uploadpack", stub], ["extensions.partialClone", "origin"]]) {
    execFileSync("git", ["-C", A, "config", k, v], { stdio: "ignore" })
  }
  return mark
}
const lazyEnv = () => { const e = { ...process.env }; delete e.GIT_NO_LAZY_FETCH; return e }
const removeObject = (A, sha) => fs.rmSync(path.join(A, ".git", "objects", sha.slice(0, 2), sha.slice(2)))

await record("k16/no-lazy-fetch-head: detectBoundHead never runs a promisor remote's configured command (p5)", async () => {
  const bound = need(detectBoundHead, "detectBoundHead")
  const A = path.join(tmp, "k16-anchor")
  const b = path.join(A, "constitution")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  writeTriad(b)
  commitAll(A)
  const mark = promisorRemote(A, "k16")
  removeObject(A, gitOut(A, ["rev-parse", "HEAD"]))
  spawnSync("git", ["-C", b, "rev-parse", "--verify", "--quiet", "HEAD^{commit}"], { stdio: "ignore", env: lazyEnv() })
  assert.equal(fs.existsSync(mark), true, "control needle: a lazy fetch of the missing HEAD commit runs the configured uploadpack")
  fs.rmSync(mark)
  const d = await detectConstitution(A, io)
  assert.equal(d.state, `legacy:${b}`, `control needle: the vendored binding binds (got ${d.state})`)
  assert.equal(fs.existsSync(mark), false, "detectConstitution ran the promisor remote's uploadpack")
  assert.equal(await bound(b, io), null, "a HEAD commit that is not in the object store is no bound HEAD")
  assert.equal(fs.existsSync(mark), false, "detectBoundHead ran the promisor remote's uploadpack")
})

await record("k17/no-lazy-fetch-sparse: the gitlink and slot checks never run a promisor remote's configured command (p6)", async () => {
  const notes = []
  for (const kind of ["registered", "vendored"]) {
    const A = path.join(tmp, `k17-${kind}`)
    const b = path.join(A, "constitution")
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    writeTriad(b)
    if (kind === "registered") {
      gitInit(b)
      commitAll(b)
      execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${gitOut(b, ["rev-parse", "HEAD"])},constitution`], { stdio: "ignore" })
      fs.writeFileSync(path.join(A, ".gitmodules"), '[submodule "constitution"]\n\tpath = constitution\n\turl = ./constitution\n')
    }
    for (const d of ["other", "src"]) { fs.mkdirSync(path.join(A, d)); fs.writeFileSync(path.join(A, d, "f"), `${d}\n`) }
    commitAll(A)
    execFileSync("git", ["-C", A, "sparse-checkout", "init", "--cone", "--sparse-index"], { stdio: "ignore" })
    execFileSync("git", ["-C", A, "sparse-checkout", "set", "src", ...(kind === "vendored" ? ["constitution"] : [])], { stdio: "ignore" })
    const mark = promisorRemote(A, `k17-${kind}`)
    const sparseDir = gitOut(A, ["ls-files", "--stage", "--sparse"]).split("\n").find((l) => l.endsWith("\tother/"))
    assert.ok(sparseDir && /^040000 /.test(sparseDir), `control needle: the sparse index holds other/ as one tree entry (${kind}: ${sparseDir})`)
    removeObject(A, sparseDir.split(/\s+/)[1])
    spawnSync("git", ["-C", A, "ls-files", "--stage", "-z", "--", ":(literal)constitution"], { stdio: "ignore", env: lazyEnv() })
    assert.equal(fs.existsSync(mark), true, `control needle: expanding the sparse index lazily fetches the missing tree and runs the configured uploadpack (${kind})`)
    fs.rmSync(mark)
    const d = await detectConstitution(path.join(A, "src"), io)
    assert.equal(fs.existsSync(mark), false, `detection ran the promisor remote's uploadpack (${kind})`)
    assert.equal(d.state, `legacy:${b}`, `the ${kind} binding still binds (got ${d.state})`)
    notes.push(kind)
  }
  return notes.join(", ")
})

// k18 (review r5 NEW-C, fail closed): the vendored rule now asks the anchor's index whether
//     the binding lies in a submodule slot. An index git cannot read gives no answer, so the
//     binding is not owned (missing), never bound on an unanswered question (SPEC 5.3.3,
//     known limits). Control: the same tree with its index intact binds.
await record("k18/slot-check-fails-closed: an anchor index git cannot read leaves a vendored binding unowned", async () => {
  const A = path.join(tmp, "k18-anchor")
  const b = path.join(A, "constitution")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  writeTriad(b)
  commitAll(A)
  const before = await detectConstitution(A, io)
  assert.equal(before.state, `legacy:${b}`, `control needle: the vendored binding binds with a readable index (got ${before.state})`)
  fs.writeFileSync(path.join(A, ".git", "index"), "not an index\n")
  const ls = spawnSync("git", ["-C", A, "ls-files", "--stage"], { encoding: "utf8" })
  assert.notEqual(ls.status, 0, "control needle: git cannot read the damaged index")
  assert.equal(spawnSync("git", ["-C", b, "rev-parse", "--show-toplevel"], { encoding: "utf8" }).stdout.trim(), A, "control needle: git still names the anchor from inside the binding")
  const d = await detectConstitution(A, io)
  assert.equal(d.state, "missing", `an unreadable anchor index bound the vendored binding (got ${d.state})`)
})

// k19 (review r5 TI-1, reviewer mutant RV8): a consumer git root holding its own root triad
//     (no constitution_index.yaml) is self only when at least 500 lines of Constitution.md
//     cite a `§11.4.` anchor (the canonical corpus of SPEC 5.3.3 item 7). The literal 500 is
//     pinned here, not DETECT_ANCHOR_MIN: a test that reads the constant moves with it.
await record("k19/canon-corpus-threshold: 1, 12 or 499 anchor lines without an index are not self, 500 are", async () => {
  const got = []
  for (const n of [1, 12, 499, 500]) {
    const C = path.join(tmp, `k19-${n}`)
    fs.mkdirSync(C, { recursive: true })
    gitInit(C)
    fs.writeFileSync(path.join(C, "Constitution.md"), `# Consumer project\n${Array.from({ length: n }, (_, i) => `- see §11.4.${i + 1}\n`).join("")}`)
    for (const f of ["CLAUDE.md", "AGENTS.md"]) fs.writeFileSync(path.join(C, f), `# ${f}\n`)
    assert.equal(await io.countMatchedLines(path.join(C, "Constitution.md"), "§11.4."), n, `control needle: the counter sees ${n} anchor lines`)
    const d = await detectConstitution(C, io)
    got.push(`${n}=${d.state}`)
    assert.equal(d.state, n >= 500 ? "self" : "missing", `${n} anchor lines without an index`)
  }
  return got.join(" ")
})

// ---- review r6 (NEW-F, NEW-G, NEW-H, TI-A) ----
// The slot query reads only the anchor's index, so a large tracked tree is built as index
// rows (git update-index -z --index-info), not as files on disk. r6IndexRows writes them;
// r6SlotAnswerBytes measures what the round-5 single query (every slot at once, read to the
// end) would print, the control needle that the row really is over the adapter's 1 MiB;
// r6GitSlot asks git itself (the oracle): `is in submodule '` means the path is a slot.
const R6_BLOB = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391" // the empty blob
const r6IndexRows = (A, rows) => {
  execFileSync("git", ["-C", A, "hash-object", "-w", "--stdin"], { input: "", stdio: ["pipe", "ignore", "ignore"] })
  execFileSync("git", ["-C", A, "update-index", "-z", "--index-info"], { input: rows.map((r) => `${r}\0`).join(""), stdio: ["pipe", "ignore", "ignore"], maxBuffer: 1 << 30 })
}
const r6Big = (prefix, n) => Array.from({ length: n }, (_, i) => `100644 ${R6_BLOB} 0\t${prefix}/f${String(i).padStart(5, "0")}-padding-to-a-realistic-length.txt`)
const r6SlotAnswerBytes = (A, rel) => {
  const segs = rel.split("/")
  const slots = segs.map((_, i) => segs.slice(0, i + 1).join("/"))
  return spawnSync("git", ["-C", A, "ls-files", "--stage", "-z", "--full-name", "--", ...slots.map((s) => `:(literal)${s}`)], { maxBuffer: 1 << 30 }).stdout.length
}
const r6GitSlot = (A, rel) => /is in submodule '/.test(spawnSync("git", ["-C", A, "add", "--dry-run", "--ignore-missing", "--", `:(literal)${rel}/Constitution.md`], { encoding: "utf8" }).stderr)
const r6Map = (A, rel) => fs.writeFileSync(path.join(A, ".gitmodules"), `[submodule "c"]\n\tpath = ${rel}\n\turl = ./x\n`)
const r6Gitlink = (A, rel, sha = "1111111111111111111111111111111111111111") => execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${sha},${rel}`], { stdio: "ignore" })

// k20 (review r6 NEW-F): the slot answer is read in a bounded way. Round 5 listed every
//     index entry under the binding's top-level directory in one answer, and once that
//     passed the adapter's 1 MiB the binding read `missing` with wrong advice. A vendored
//     binding with a large tracked tree, a plain submodules/constitution next to a large
//     sibling, and the real canon vendored as a directory all bind; a real uninitialised
//     slot next to a large sibling (review q8) still reads missing (git: slot).
await record("k20/slot-answer-bounded: a large tracked tree never turns a vendored binding into missing (NEW-F)", async () => {
  const got = []
  // (a) legacy, 20,000 tracked entries under the binding
  {
    const A = path.join(tmp, "k20a")
    const b = path.join(A, "constitution")
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    writeTriad(b)
    commitAll(A)
    r6IndexRows(A, r6Big("constitution/vendor", 20000))
    assert.ok(r6SlotAnswerBytes(A, "constitution") > 1 << 20, "control needle: the round-5 slot answer is over 1 MiB")
    assert.equal(r6GitSlot(A, "constitution"), false, "control needle: git says no slot")
    const d = await detectConstitution(A, io)
    assert.equal(d.state, `legacy:${b}`, `(a) legacy with 20,000 tracked entries (got ${d.state})`)
    got.push("a=legacy")
  }
  // (b) plain directory at submodules/constitution, 20,000-entry sibling submodules/big
  {
    const A = path.join(tmp, "k20b")
    const b = path.join(A, "submodules", "constitution")
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    writeTriad(b)
    commitAll(A)
    r6IndexRows(A, r6Big("submodules/big", 20000))
    assert.ok(r6SlotAnswerBytes(A, "submodules/constitution") > 1 << 20, "control needle: the round-5 slot answer is over 1 MiB")
    assert.equal(r6GitSlot(A, "submodules/constitution"), false, "control needle: git says no slot")
    const d = await detectConstitution(A, io)
    assert.equal(d.state, `submodule:${b}`, `(b) plain submodules/constitution next to a large sibling (got ${d.state})`)
    got.push("b=submodule")
  }
  // (c) review q8: a real uninitialised gitlink slot next to the large sibling
  {
    const A = path.join(tmp, "k20c")
    const b = path.join(A, "submodules", "constitution")
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    commitAll(A)
    r6IndexRows(A, r6Big("submodules/big", 20000))
    r6Gitlink(A, "submodules/constitution")
    r6Map(A, "submodules/constitution")
    writeTriad(b)
    assert.ok(r6SlotAnswerBytes(A, "submodules/constitution") > 1 << 20, "control needle: the round-5 slot answer is over 1 MiB")
    assert.equal(r6GitSlot(A, "submodules/constitution"), true, "control needle: git says slot")
    const d = await detectConstitution(A, io)
    assert.equal(d.state, "missing", `(c) a real slot next to a large sibling bound (got ${d.state})`)
    got.push("c=missing")
  }
  // (d) the real canon vendored as a plain directory (every tracked path of this checkout)
  {
    const canon = execFileSync("git", ["-C", REPO_ROOT, "ls-files", "--stage", "-z"], { encoding: "utf8", maxBuffer: 1 << 30 }).split("\0").filter((e) => e !== "")
    // The mutation harness's scrub section runs this suite in a sandbox canon made by a bare
    // `git init` with nothing tracked; the real canon is not there, so (d) cannot apply and
    // says so. Any other count below 10,000 still fails the needle below.
    if (canon.length === 0) { got.push("d=not applicable (REPO_ROOT tracks 0 paths: a sandbox canon, not the real canon)"); return got.join(" ") }
    assert.ok(canon.length > 10000, `control needle: the canon tracks over 10,000 paths (${canon.length})`)
    const A = path.join(tmp, "k20d")
    const b = path.join(A, "constitution")
    fs.mkdirSync(b, { recursive: true })
    gitInit(A)
    for (const f of [...TRIAD, "constitution_index.yaml"]) fs.copyFileSync(path.join(REPO_ROOT, f), path.join(b, f))
    commitAll(A)
    r6IndexRows(A, canon.map((e) => e.replace("\t", "\tconstitution/")))
    assert.ok(r6SlotAnswerBytes(A, "constitution") > 1 << 20, "control needle: the round-5 slot answer is over 1 MiB")
    const d = await detectConstitution(A, io)
    assert.equal(d.state, `legacy:${b}`, `(d) the real canon vendored as a directory (got ${d.state})`)
    fs.mkdirSync(path.join(b, "plugins"))
    const d2 = await detectConstitution(path.join(b, "plugins"), io)
    assert.equal(d2.state, `legacy:${b}`, `(d) cwd inside the vendored canon (got ${d2.state})`)
    got.push(`d=legacy(${canon.length} paths)`)
  }
  return got.join(" ")
})

// k21 (review r6 NEW-G): a sparse-index directory that covers the binding, with its tree
//     object absent. Plain `ls-files` expands the index, cannot read the tree, exits 0 and
//     prints nothing; git itself cannot answer (`git add --dry-run` fails). The slot query
//     must not read that as "no slot". Control (precision): a sparse SIBLING directory that
//     does not cover the binding leaves a plain submodules/constitution bound.
await record("k21/sparse-dir-missing-tree: a sparse directory covering the binding counts as a slot (NEW-G)", async () => {
  const A = path.join(tmp, "k21")
  fs.mkdirSync(path.join(A, "src"), { recursive: true })
  fs.mkdirSync(path.join(A, "deep", "other"), { recursive: true })
  gitInit(A)
  fs.writeFileSync(path.join(A, "src", "f"), "s\n")
  fs.writeFileSync(path.join(A, "deep", "other", "f"), "o\n")
  commitAll(A)
  execFileSync("git", ["-C", A, "branch", "plain"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "checkout", "-q", "-b", "withlink"], { stdio: "ignore" })
  r6Gitlink(A, "deep/submodules/constitution")
  r6Map(A, "deep/submodules/constitution")
  commitAll(A)
  execFileSync("git", ["-C", A, "checkout", "-q", "plain"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "sparse-checkout", "init", "--cone", "--sparse-index"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "sparse-checkout", "set", "src"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "checkout", "-q", "withlink"], { stdio: "ignore" })
  const sd = gitOut(A, ["ls-files", "--sparse", "--stage"]).split("\n").find((l) => l.endsWith("\tdeep/"))
  assert.ok(sd && /^040000 /.test(sd), `control needle: the sparse index holds deep/ as one tree entry (${sd})`)
  const b = path.join(A, "deep", "submodules", "constitution")
  writeTriad(b)
  removeObject(A, sd.split(/\s+/)[1])
  // detection first: the control needles below may rewrite the sparse index (review r6
  // measured `git add --dry-run` dropping deep/), so they run after it
  const d = await detectConstitution(path.join(A, "deep"), io)
  const ls = spawnSync("git", ["-C", A, "ls-files", "--stage", "-z", "--", ":(literal)deep"], { encoding: "utf8" })
  assert.equal(ls.status, 0, "control needle: plain ls-files exits 0")
  assert.equal(ls.stdout, "", "control needle: plain ls-files prints nothing")
  const add = spawnSync("git", ["-C", A, "add", "--dry-run", "--ignore-missing", "--", ":(literal)deep/submodules/constitution/Constitution.md"], { encoding: "utf8" })
  assert.notEqual(add.status, 0, "control needle: git itself cannot answer for the binding")
  assert.equal(d.state, "missing", `a sparse directory with a missing tree bound the binding (got ${d.state})`)
  // precision control: sparse sibling submodules/big/ does not cover submodules/constitution
  const C = path.join(tmp, "k21-sibling")
  const cb = path.join(C, "submodules", "constitution")
  fs.mkdirSync(path.join(C, "submodules", "big"), { recursive: true })
  gitInit(C)
  writeTriad(cb)
  fs.writeFileSync(path.join(C, "submodules", "big", "f"), "b\n")
  commitAll(C)
  execFileSync("git", ["-C", C, "sparse-checkout", "init", "--cone", "--sparse-index"], { stdio: "ignore" })
  execFileSync("git", ["-C", C, "sparse-checkout", "set", "submodules/constitution"], { stdio: "ignore" })
  const sib = gitOut(C, ["ls-files", "--sparse", "--stage"]).split("\n").find((l) => l.endsWith("\tsubmodules/big/"))
  assert.ok(sib && /^040000 /.test(sib), `control needle: the sparse index holds submodules/big/ as one tree entry (${sib})`)
  const dc = await detectConstitution(C, io)
  assert.equal(dc.state, `submodule:${cb}`, `a sparse sibling made a plain submodules/constitution unbound (got ${dc.state})`)
  return "covering sparse dir: missing; sparse sibling: bound"
})

// k22 (review r6 NEW-H): rows that pin the slot check against reviewer mutants R6-LITERAL
//     (H1), R6-SLOT-CODENULL-OPEN (H2), R6-SLOT-NULL-OPEN (H3) and R6-STAGE0 (H4), plus a
//     stopped read that decided nothing (H2b) and an unterminated whole answer (H5). Each slot
//     row is a real repository where git says "slot" (control needle) and the shipped code
//     must read missing. H2/H3 inject the slot answer (a timed-out, killed or overflowed
//     run is { code: null }; a git that cannot be started is null): unit-class rows
//     (§11.4.289(C)) that prove the answer is read fail-closed, on a real tree.
await record("k22/slot-pins: pathspec-magic binder, code-null, null and unmerged slot answers read missing (NEW-H)", async () => {
  const got = []
  for (const name of [":(top)y", ":(icase)Z"]) {
    for (const link of [true, false]) {
      const A = path.join(tmp, `k22-h1-${link ? "link" : "ctl"}-${name.replace(/[^a-zA-Z]/g, "")}`)
      const b = path.join(A, name, "constitution")
      fs.mkdirSync(A, { recursive: true })
      gitInit(A)
      writeTriad(b)
      if (link) { r6Gitlink(A, name); r6Map(A, name) } else commitAll(A)
      assert.equal(r6GitSlot(A, `${name}/constitution`), link, `control needle: git ${link ? "says slot" : "says no slot"} (${name})`)
      const d = await detectConstitution(path.join(A, name), io)
      assert.equal(d.state, link ? "missing" : `legacy:${b}`, `H1 binder ${JSON.stringify(name)} ${link ? "+ gitlink" : "control"} (got ${d.state})`)
    }
  }
  got.push("H1")
  for (const [id, answer] of [["H2 code null (killed, timed out, overflowed)", { code: null, stdout: "", stderr: "" }], ["H3 null (git cannot be started)", null], ["H2b stopped before any record", { code: null, stdout: "", stderr: "", stopped: true }], ["H5 a whole answer without its final NUL", { code: 0, stdout: "160000 1111111111111111111111111111111111111111 0\tconstitution", stderr: "" }]]) {
    for (const link of [true, false]) {
      const A = path.join(tmp, `k22-${id.split(" ")[0]}-${link ? "link" : "plain"}`)
      const b = path.join(A, "constitution")
      fs.mkdirSync(A, { recursive: true })
      gitInit(A)
      writeTriad(b)
      if (link) { r6Gitlink(A, "constitution"); r6Map(A, "constitution") } else commitAll(A)
      assert.equal(r6GitSlot(A, "constitution"), link, `control needle: git ${link ? "says slot" : "says no slot"}`)
      const ctl = await detectConstitution(b, io)
      assert.equal(ctl.state, link ? "missing" : `legacy:${b}`, `control needle: the real answer (${id}, ${link}) gives ${ctl.state}`)
      let asked = 0
      const inj = { ...io, runGit: async (argv, env, head) => (argv.includes("ls-files") ? (asked++, answer) : io.runGit(argv, env, head)) }
      const d = await detectConstitution(b, inj)
      assert.ok(asked > 0, `control needle: the slot query was asked (${id})`)
      assert.equal(d.state, "missing", `${id}: an unanswered slot query bound the binding (${link ? "real slot" : "plain"}, got ${d.state})`)
    }
  }
  got.push("H2", "H3", "H2b", "H5")
  {
    const A = path.join(tmp, "k22-h4")
    const b = path.join(A, "constitution")
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    writeTriad(b)
    execFileSync("git", ["-C", A, "update-index", "--index-info"], { input: [1, 2, 3].map((s) => `160000 ${String(s).repeat(40)} ${s}\tconstitution`).join("\n") + "\n", stdio: ["pipe", "ignore", "ignore"] })
    assert.ok(/ 3\tconstitution/.test(gitOut(A, ["ls-files", "--stage"])), "control needle: the slot holds an unmerged gitlink (stages 1..3)")
    assert.equal(r6GitSlot(A, "constitution"), true, "control needle: git says slot")
    const d = await detectConstitution(b, io)
    assert.equal(d.state, "missing", `H4 an unmerged gitlink at the slot bound the binding (got ${d.state})`)
  }
  got.push("H4")
  return got.join(" ")
})

// k23 (review r6 TI-A): the SHIPPED adapter's runGit (constitutionIo, outside the detection
//     region), cut from the shipped source like k15 and run on the real git: its exit-code
//     mapping, its 1 MiB buffer for a whole answer, its bounded (head) read, and detection
//     end to end through it on the k20 shapes. The suites' own adapters mirror it.
await record("k23/adapter-rungit: the shipped adapter's runGit maps answers, keeps 1 MiB whole and reads a head bounded", async () => {
  const mod = await import("node:module")
  if (typeof mod.stripTypeScriptTypes !== "function") return "SKIP: this node has no module.stripTypeScriptTypes"
  const src = fs.readFileSync(SHIPPED, "utf8")
  const s = src.indexOf("function constitutionIo(): DetectionIO {")
  assert.ok(s >= 0, "constitutionIo not found in the shipped source")
  const e = src.indexOf("\n}\n", s)
  const body = mod.stripTypeScriptTypes(src.slice(s, e + 3))
  const adapter = new Function("execFile", "spawn", "readFileSync", "realpathSync", "statSync", `${body}\nreturn constitutionIo()`)(execFile, spawn, fs.readFileSync, fs.realpathSync, fs.statSync)
  const env = { ...process.env }
  const A = path.join(tmp, "k23")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  r6IndexRows(A, r6Big("small", 100))
  const ls = ["-C", A, "ls-files", "--stage", "-z"]
  const full = spawnSync("git", ls, { encoding: "utf8" }).stdout
  assert.ok(full.length > 4096 && full.length < 1 << 20, `control needle: a mid-size answer (${full.length} bytes)`)
  const r1 = await adapter.runGit(ls, env)
  assert.deepEqual([r1?.code, r1?.stdout], [0, full], "a mid-size answer is returned whole with exit 0")
  const r2 = await adapter.runGit(["-C", A, "ls-files", "--no-such-option"], env)
  assert.ok(r2 !== null && typeof r2.code === "number" && r2.code !== 0, `a git error keeps its exit code (got ${JSON.stringify(r2)})`)
  r6IndexRows(A, r6Big("big", 20000))
  const bigLen = spawnSync("git", ls, { maxBuffer: 1 << 30 }).stdout.length
  assert.ok(bigLen > 1 << 20, `control needle: the large answer is over 1 MiB (${bigLen})`)
  const r3 = await adapter.runGit(ls, env)
  assert.deepEqual([r3?.code, r3?.stdout, r3?.stopped], [null, "", undefined], "a whole answer over 1 MiB is { code: null } (never a truncated answer)")
  const r4 = await adapter.runGit(ls, env, 65536)
  assert.equal(r4?.stopped, true, "a head read of a large answer is marked stopped")
  assert.equal(r4.code, null, "a stopped read carries no exit code")
  const prefix = spawnSync("git", ls, { maxBuffer: 1 << 30 }).stdout.subarray(0, 65536).toString("utf8")
  assert.ok(r4.stdout.length > 0 && r4.stdout === prefix, "a stopped read returns exactly the first head bytes of git's answer")
  const r5 = await adapter.runGit(ls, env, 1 << 30)
  assert.deepEqual([r5?.code, r5?.stopped, r5?.stdout.length], [0, undefined, bigLen], "a head read that fits returns the whole answer with exit 0")
  const r6 = await adapter.runGit(["version"], { ...env, PATH: path.join(tmp, "k23-no-such-dir") })
  assert.equal(r6, null, "git that cannot be started is null")
  const r7 = await adapter.runGit(["version"], { ...env, PATH: path.join(tmp, "k23-no-such-dir") }, 65536)
  assert.equal(r7, null, "git that cannot be started is null (head read)")
  // end to end through the shipped adapter, on the k20 (a) and (c) shapes
  const prod = { ...io, runGit: adapter.runGit }
  const da = await detectConstitution(path.join(tmp, "k20a"), prod)
  assert.equal(da.state, `legacy:${path.join(tmp, "k20a", "constitution")}`, `k20(a) through the shipped adapter (got ${da.state})`)
  const dc = await detectConstitution(path.join(tmp, "k20c"), prod)
  assert.equal(dc.state, "missing", `k20(c) through the shipped adapter (got ${dc.state})`)
  return "whole <=1 MiB, code null above, head stopped, null unstartable, k20 a/c end to end"
})

// k10 (round-4 differential B/binder-bare): git, run in the session cwd itself, may refuse
//     although the lexical anchor is a good repository: a bare repository between the cwd
//     and the anchor (it holds no .git entry, so the lexical walk passes it), or a cwd
//     inside a .git directory. git then gives the cwd no work tree; nothing is bound and
//     nothing is self. Controls: the same trees with a plain directory, or the cwd at the
//     anchor, bind (vendored through a symlink) and are self.
await record("k10/cwd-refused: git refusing the session cwd (bare repository on the way, inside .git) binds nothing", async () => {
  const mk = (name, bareApp) => {
    const P = path.join(tmp, name)
    fs.mkdirSync(P, { recursive: true })
    gitInit(P)
    writeTriad(path.join(P, "shared", "canon"))
    if (bareApp) execFileSync("git", ["init", "-q", "--bare", path.join(P, "app")], { stdio: "ignore" })
    fs.mkdirSync(path.join(P, "app", "src"), { recursive: true })
    fs.mkdirSync(path.join(P, "app", "submodules"), { recursive: true })
    fs.symlinkSync(path.join(P, "shared", "canon"), path.join(P, "app", "submodules", "constitution"))
    return P
  }
  const ok = mk("k10-plain", false)
  assert.equal((await detectConstitution(path.join(ok, "app", "src"), io)).state, `submodule:${ok}/app/submodules/constitution`, "control needle: a plain binder binds")
  const P = mk("k10-bare", true)
  const plain = spawnSync("git", ["-C", path.join(P, "app", "src"), "rev-parse", "--show-toplevel"], { encoding: "utf8" })
  assert.notEqual(plain.status, 0, "control needle: plain git gives the cwd no work tree (bare repository)")
  const d = await detectConstitution(path.join(P, "app", "src"), io)
  assert.equal(d.state, "missing", `a bare repository between the cwd and the anchor: ${d.state}`)
  // self: a canon tree with a bare repository below it, and the inside of its .git directory
  const C = path.join(tmp, "k10-canon")
  writeTriad(C)
  fs.writeFileSync(path.join(C, "constitution_index.yaml"), "x: 1\n")
  gitInit(C)
  execFileSync("git", ["init", "-q", "--bare", path.join(C, "app")], { stdio: "ignore" })
  fs.mkdirSync(path.join(C, "app", "src"), { recursive: true })
  assert.equal((await detectConstitution(C, io)).state, "self", "control needle: the canon root is self")
  assert.equal((await detectConstitution(path.join(C, "app", "src"), io)).state, "missing", "self through a bare repository")
  assert.equal((await detectConstitution(path.join(C, ".git", "refs"), io)).state, "missing", "self from inside .git")
  return "bare-binder, bare-under-canon, inside-.git: missing; controls bind / self"
})

// k11: two hand rules next to git's answer, pinned where git alone would not decide.
//  (a) no anchor: a binding whose own .git git REFUSES (dangling gitfile, invalid gitfile
//      format, gitfile naming a non-repository; measured on git 2.53.0: rc 128 "not a git
//      repository: <dir>" or "invalid gitfile format") is not owned. Only git's
//      "no repository (or any of the parent directories)" is the non-git containment case.
//  (b) a binding whose PHYSICAL path runs through a directory named .git that git does not
//      use (a plain directory, so git names the outer repository) is not work-tree content.
await record("k11/hand-rules: a refused .git at a no-anchor binding and a .git path component are never owned", async () => {
  const base = path.join(tmp, "k11")
  const ctl = path.join(base, "ctl")
  writeTriad(path.join(ctl, "constitution"))
  assert.equal((await detectConstitution(ctl, io)).state, `legacy:${ctl}/constitution`, "control needle: a plain no-anchor binding is owned")
  const forms = {
    dangling: () => "gitdir: /nonexistent-k11\n",
    garbage: () => "garbage\n",
    nonrepo: (d) => { fs.mkdirSync(path.join(d, "elsewhere"), { recursive: true }); return `gitdir: ${path.join(d, "elsewhere")}\n` },
  }
  for (const [form, content] of Object.entries(forms)) {
    const d = path.join(base, form)
    const b = path.join(d, "constitution")
    writeTriad(b)
    fs.writeFileSync(path.join(b, ".git"), content(d))
    const plain = spawnSync("git", ["-C", b, "rev-parse", "--show-toplevel"], { encoding: "utf8", env: { ...process.env, LC_ALL: "C" } })
    assert.equal(plain.status, 128, `control needle: git refuses the ${form} gitfile`)
    assert.ok(!/\(or any/.test(plain.stderr), `control needle: ${form} is a refusal, not "no repository": ${plain.stderr}`)
    const r = await detectConstitution(d, io)
    assert.equal(r.state, "missing", `no anchor, ${form} gitfile at the binding: ${r.state}`)
  }
  // (b): an anchor repository; the binding symlinks below a plain directory named .git
  const A = path.join(base, "anchor")
  fs.mkdirSync(path.join(A, "app"), { recursive: true })
  gitInit(A)
  writeTriad(path.join(A, "junk", "canon"))
  writeTriad(path.join(A, "junk", ".git", "canon"))
  fs.symlinkSync(path.join(A, "junk", "canon"), path.join(A, "app", "constitution"))
  assert.equal((await detectConstitution(path.join(A, "app"), io)).state, `legacy:${A}/app/constitution`, "control needle: the same shape without .git binds")
  fs.rmSync(path.join(A, "app", "constitution"))
  fs.symlinkSync(path.join(A, "junk", ".git", "canon"), path.join(A, "app", "constitution"))
  assert.equal(gitOut(path.join(A, "junk", ".git", "canon"), ["rev-parse", "--show-toplevel"]), A, "control needle: git names the outer repository there")
  const r = await detectConstitution(path.join(A, "app"), io)
  assert.equal(r.state, "missing", `a binding below a plain .git directory: ${r.state}`)
  return "3 refused gitfile forms + .git path component: missing; controls bind"
})

// k12: detectGitRepo reads git's answer strictly (closed set), and a canon tree whose .git
//      git skips, inside another repository, is not self (git names the OUTER root).
await record("k12/git-answer: detectGitRepo's closed answer set, and self needs git to name THIS root", async () => {
  const gr = need(detectGitRepo, "detectGitRepo")
  const fake = (r) => ({ ...io, runGit: async () => r })
  const none = "fatal: not a git repository (or any of the parent directories): .git\n"
  const table = [
    ["git unavailable", null, null],
    ["killed", { code: null, stdout: "", stderr: "" }, "refused"],
    ["no repository", { code: 128, stdout: "", stderr: none }, "none"],
    ["refused gitfile", { code: 128, stdout: "", stderr: "fatal: not a git repository: /x\n" }, "refused"],
    ["bare", { code: 128, stdout: "", stderr: "fatal: cannot use bare repository '/x'\n" }, "refused"],
    ["one line", { code: 0, stdout: "/top\n", stderr: "" }, "refused"],
    ["no final newline", { code: 0, stdout: "/top\n/top/.git", stderr: "" }, "refused"],
    ["empty top", { code: 0, stdout: "\n/top/.git\n", stderr: "" }, "refused"],
    ["empty git dir", { code: 0, stdout: "/top\n\n", stderr: "" }, "refused"],
    ["three lines", { code: 0, stdout: "/top\n/top/.git\n/x\n", stderr: "" }, "refused"],
  ]
  for (const [label, answer, want] of table) assert.deepEqual(await gr("/any", fake(answer)), want, label)
  assert.deepEqual(await gr("/any", fake({ code: 0, stdout: "/top\n/top/.git\n", stderr: "" })), { top: "/top", gitDir: "/top/.git" }, "control needle: a well-formed answer is read")
  // a canon tree with an empty .git directory (git skips it) inside another repository
  const outer = path.join(tmp, "k12-outer")
  const C = path.join(outer, "canon")
  fs.mkdirSync(C, { recursive: true })
  gitInit(outer)
  writeTriad(C)
  fs.writeFileSync(path.join(C, "constitution_index.yaml"), "x: 1\n")
  fs.mkdirSync(path.join(C, ".git"))
  assert.equal(gitOut(C, ["rev-parse", "--show-toplevel"]), outer, "control needle: git names the outer root")
  const d = await detectConstitution(C, io)
  assert.equal(d.state, "missing", `a canon tree git does not see as a root: ${d.state}`)
  return `${table.length + 1} answers read; skipped .git under a repository: missing`
})

// k13 (round 4, found when the mutation harness's sandbox canon lacked scripts/; G3 since
//     2026-12-08): a session cwd that does not resolve (absent, a dangling symlink) names
//     no directory: nothing is walked, probed, bound or self, and the root is the spelling
//     normalised (SPEC 5.3.3 item 1). The old lexical walk found the anchor above the
//     absent directory and bound it. A cwd that resolves to a regular file is refused by
//     git (it cannot change to it): missing too (item 6). Controls: the same trees from an
//     existing cwd bind, and are self.
await record("k13/cwd-absent: a session cwd that does not resolve binds nothing and is not self", async () => {
  const P = path.join(tmp, "k13-project")
  fs.mkdirSync(path.join(P, "src"), { recursive: true })
  gitInit(P)
  writeTriad(path.join(P, "constitution"))
  assert.equal((await detectConstitution(path.join(P, "src"), io)).state, `legacy:${P}/constitution`, "control needle: an existing cwd binds")
  const gone = await detectConstitution(`${P}/gone//./deeper/`, io)
  assert.equal(gone.state, "missing", `a cwd that does not exist: ${gone.state}`)
  assert.equal(gone.evidence.cwdUnresolved, true, "the cwd was not reported unresolved")
  assert.equal(gone.root, `${P}/gone/deeper`, `the unresolved root is not the normalised spelling: ${gone.root}`)
  assert.equal(gone.evidence.anchor, null, "an unresolved cwd has an anchor")
  fs.symlinkSync("/nonexistent-k13-target", path.join(P, "dangling"))
  const dangling = await detectConstitution(path.join(P, "dangling"), io)
  assert.equal(dangling.state, "missing", `a dangling-symlink cwd: ${dangling.state}`)
  assert.equal(dangling.evidence.cwdUnresolved, true, "the dangling cwd was not reported unresolved")
  fs.writeFileSync(path.join(P, "src", "file.txt"), "x\n")
  const file = await detectConstitution(path.join(P, "src", "file.txt"), io)
  assert.equal(file.state, "missing", `a regular-file cwd: ${file.state}`)
  assert.equal(file.evidence.cwdRefused, true, "git's refusal of a regular-file cwd was not read")
  const C = path.join(tmp, "k13-canon")
  writeTriad(C)
  fs.writeFileSync(path.join(C, "constitution_index.yaml"), "x: 1\n")
  gitInit(C)
  fs.mkdirSync(path.join(C, "scripts"))
  assert.equal((await detectConstitution(path.join(C, "scripts"), io)).state, "self", "control needle: an existing canon subdirectory is self")
  assert.equal((await detectConstitution(path.join(C, "absent"), io)).state, "missing", "self from a cwd that does not exist")
  return "absent, dangling and regular-file cwd: missing; controls bind / self"
})

// k14 (G3, operator decision 2026-12-08, SPEC 5.3.4): the cwd is resolved to its physical
//     path BEFORE the walk, with symlinks and `..` taken in order, as chdir and git take
//     them. Each case gives a different answer under the old lexical walk.
await record("k14/cwd-physical: the walk starts at the physical cwd (symlinks and '..' resolved in order)", async () => {
  const P = path.join(tmp, "k14-P")
  fs.mkdirSync(path.join(P, "src", "deep"), { recursive: true })
  gitInit(P)
  writeTriad(path.join(P, "constitution"))
  const want = `legacy:${P}/constitution`
  const ctl = await detectConstitution(path.join(P, "src"), io)
  assert.equal(ctl.state, want, "control needle: the physical spelling binds")
  // (1) a link in a directory outside any repository, pointing into the bound project:
  //     the lexical walk finds no anchor (missing); the physical cwd binds
  const out = path.join(tmp, "k14-out")
  fs.mkdirSync(out)
  fs.symlinkSync(path.join(P, "src"), path.join(out, "in"))
  const d1 = await detectConstitution(path.join(out, "in"), io)
  assert.equal(d1.state, want, `a link from outside into the project: ${d1.state}`)
  assert.equal(d1.root, P, `root: ${d1.root}`)
  assert.equal(d1.evidence.anchor, P, `anchor: ${d1.evidence.anchor}`)
  // (2) an alias of the project: the root and the binding are reported physically
  const alias = path.join(tmp, "k14-alias")
  fs.symlinkSync(P, alias)
  const d2 = await detectConstitution(path.join(alias, "src"), io)
  assert.equal(d2.state, want, `an alias of the project: ${d2.state}`)
  assert.equal(d2.root, P, `root: ${d2.root}`)
  // (3) `..` after a symlink is taken on the target (the target's parent, P/src), not on
  //     the spelling (which would name ${out}, outside any repository)
  fs.symlinkSync(path.join(P, "src", "deep"), path.join(out, "dl"))
  const d3 = await detectConstitution(`${out}/dl/..`, io)
  assert.equal(d3.state, want, `'..' after a symlink: ${d3.state} at ${d3.root}`)
  assert.equal(d3.root, P, `root: ${d3.root}`)
  const pwd = spawnSync("pwd", ["-P"], { cwd: `${out}/dl/..`, encoding: "utf8" })
  assert.equal(pwd.stdout, `${path.join(P, "src")}\n`, "control needle: the operating system resolves the spelling to P/src")
  return "link from outside, alias, '..' after a link: all physical"
})

// k15: the shipped io adapter (constitutionIo, outside the detection region) resolves a
//      path as chdir does: `..` after a symlink is taken on the target. node's
//      fs.realpathSync does not (it collapses `..` before resolving). The adapter is cut
//      from the shipped source, its types are stripped by node, and it runs on the real
//      filesystem; the test adapters above mirror it.
await record("k15/adapter-realpath: the shipped adapter's realPath resolves '..' after a symlink as chdir does", async () => {
  const mod = await import("node:module")
  if (typeof mod.stripTypeScriptTypes !== "function") return "SKIP: this node has no module.stripTypeScriptTypes"
  const src = fs.readFileSync(SHIPPED, "utf8")
  const s = src.indexOf("function constitutionIo(): DetectionIO {")
  assert.ok(s >= 0, "constitutionIo not found in the shipped source")
  const e = src.indexOf("\n}\n", s)
  assert.ok(e > s, "end of constitutionIo not found")
  const body = mod.stripTypeScriptTypes(src.slice(s, e + 3))
  const adapter = new Function("execFile", "spawn", "readFileSync", "realpathSync", "statSync", `${body}\nreturn constitutionIo()`)(execFile, spawn, fs.readFileSync, fs.realpathSync, fs.statSync)
  const base = path.join(tmp, "k15")
  fs.mkdirSync(path.join(base, "x", "y", "target"), { recursive: true })
  fs.mkdirSync(path.join(base, "x", "y", "b"))
  fs.mkdirSync(path.join(base, "a", "b"), { recursive: true })
  fs.symlinkSync(path.join(base, "x", "y", "target"), path.join(base, "a", "link"))
  const spelled = `${base}/a/link/../b`
  const pwd = spawnSync("pwd", ["-P"], { cwd: spelled, encoding: "utf8" })
  assert.equal(pwd.stdout, `${path.join(base, "x", "y", "b")}\n`, "control needle: chdir resolves to x/y/b")
  assert.equal(await adapter.realPath(path.join(base, "a", "link")), path.join(base, "x", "y", "target"), "control needle: the adapter resolves a symlink")
  assert.equal(await adapter.realPath(spelled), path.join(base, "x", "y", "b"), "the adapter collapses '..' before resolving the symlink")
  assert.equal(await adapter.realPath(path.join(base, "absent")), null, "an absent path resolves")
  return "a/link/../b -> x/y/b"
})

// ---- RETIRED cases (structural re-fix, SPEC 5.3): each removed with its reason ----
// The code they pinned (HOME bound, depth cap, binder qualification scan, HOME-shape
// guard) no longer exists. The reasons are machine-checked: R0 asserts the register
// lists exactly these ids, so a case can never disappear silently.
const RETIRED = {
  "j7": "HOME is no longer an input of root resolution (SPEC 5.3.1); HOME independence is proven by root_resolution.test.mjs T5 over every table row",
  "j7b": "same as j7 (HOME bound removed)",
  "j7c": "same as j7 (HOME bound removed; the real-path HOME compare no longer exists)",
  "j9a": "the 16-level depth cap is removed (Pi has none); R22/R23 pin uncapped anchors 19 and 40 levels up",
  "j9b": "same as j9a: the depth cap it pinned is removed (R22/R23)",
  "j9c": "same as j9a: the depth cap it pinned is removed (R22/R23)",
  "j11a": "the fixture is a canon checkout WITHOUT its own .git inside a git tree, which the contract classifies as vendored (declared limit, SPEC 5.3.4); realistic variants with a real clone are R10-R13",
  "j13": "HOME bound removed; unnormalised spellings are out of scope (one guard, O2 and j16a)",
  "j15": "HOME bound removed (a binding at the anchor is decided by ownership, R03/R24/R25)",
  "j16b": "unnormalised spellings: since G3 (2026-12-08) the cwd is resolved by realpath(3) before the walk (k14, k15); detectNormalizePath (j16a) remains for ceiling entries and the root of an unresolved cwd (k13)",
  "j17": "replaced by R11/R12 (dotfiles repository at the home folder, real canon clones)",
  "j18a": "the binder qualification scan is removed; ownership (vendored or registered) replaces it",
  "j18b": "same as j18a: the binder qualification scan is removed",
  "j21": "HOME bound removed; HOME independence is proven by T5",
  "j23": "HOME bound removed; replaced by T5 (7 HOME values x every table row)",
  "j24": "the return statements it enumerated no longer exist; the table rows cover every branch of the new resolver",
}
await record("R0/retired-register: every retired case has a written reason and none is still present", async () => {
  const self = fs.readFileSync(fileURLToPath(import.meta.url), "utf8")
  for (const [id, why] of Object.entries(RETIRED)) {
    assert.ok(typeof why === "string" && why.length > 20, `${id}: reason missing`)
    assert.ok(!self.includes(`await record("${id}/`), `${id} is retired but still present`)
  }
  return `${Object.keys(RETIRED).length} retired with reasons`
})

const failed = results.filter((r) => !r.ok)
const skipped = results.filter((r) => r.ok && r.skip)
console.log(`\n${results.length - failed.length - skipped.length} passed, ${skipped.length} skipped, ${failed.length} failed (${results.length} total)`)
process.exit(failed.length === 0 ? 0 : 1)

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
import crypto from "node:crypto"
import { EventEmitter } from "node:events"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { PassThrough } from "node:stream"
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
  const factory = new Function(`${region}\nreturn { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, DETECT_ANCHOR_MIN, ${["detectBoundHead", "detectGitEnv", "detectGitRepo", "detectSubmodulePathMap", "detectConfigEntries", "detectGitOutcome", "detectStageScan", "detectStageRecord"].map(opt).join(", ")} }`)
  return factory()
}

// The SHIPPED io adapter (constitutionIo, outside the detection region), cut from the shipped
// source and type-stripped by node, as k15 does. Every row's git runs through it (review r7:
// the suites' own spawnSync mirror of the adapter hid adapter defects, R7-3/R7-4), so a row
// proves the shipped seam end to end. A node without module.stripTypeScriptTypes cannot load
// it: the suite then stops BLIND (exit 2), never falls back to a mirror.
async function loadShippedIo() {
  const mod = await import("node:module")
  if (typeof mod.stripTypeScriptTypes !== "function") {
    console.log("FAIL setup/shipped-adapter :: BLIND: this node has no module.stripTypeScriptTypes, so the shipped io adapter cannot be loaded")
    process.exit(2)
  }
  const src = fs.readFileSync(SHIPPED, "utf8")
  const s = src.indexOf("function constitutionIo(): DetectionIO {")
  assert.ok(s >= 0, "constitutionIo not found in the shipped source")
  const e = src.indexOf("\n}\n", s)
  assert.ok(e > s, "end of constitutionIo not found")
  const body = mod.stripTypeScriptTypes(src.slice(s, e + 3))
  SHIPPED_IO_BODY = body
  return new Function("execFile", "spawn", "readFileSync", "realpathSync", "statSync", `${body}\nreturn constitutionIo()`)(execFile, spawn, fs.readFileSync, fs.realpathSync, fs.statSync)
}
let SHIPPED_IO = null
let SHIPPED_IO_BODY = null
// The same shipped adapter body with another `spawn` (k24f): an observing wrapper around the
// real spawn, or a unit-class child double (§11.4.289(C)(1)) that proves how the adapter ends
// a run, nothing about git.
const shippedIoWithSpawn = (sp) => new Function("execFile", "spawn", "readFileSync", "realpathSync", "statSync", `${SHIPPED_IO_BODY}\nreturn constitutionIo()`)(execFile, sp, fs.readFileSync, fs.realpathSync, fs.statSync)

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
    // git runs through the SHIPPED adapter (loadShippedIo above), with every argument the
    // region passes. The shipped region builds argv and env itself (detectGit /
    // detectGitEnv). One test seam: GIT_TEST_ASSUME_DIFFERENT_OWNER stands in for a
    // repository owned by another user (the suite cannot chown), so it is passed through the
    // shipped scrub. F2: GIT_CEILING_DIRECTORIES is pinned at suite level (above) and
    // survives the scrub, so git never discovers a repository above the sandbox.
    runGit: (argv, env, ...rest) => {
      const e = { ...env }
      if (process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER !== undefined) e.GIT_TEST_ASSUME_DIFFERENT_OWNER = process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER
      return SHIPPED_IO.runGit(argv, e, ...rest)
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

// The adapter contract (review r7 R7-3/R7-4, SPEC 5.3.3): io.runGit(argv, env, onStdout)
// never rejects; it resolves with the FACTS of one run (spawnError, code, signal, timedOut,
// stdoutStream, readError, stderr) and hands stdout to onStdout in pieces, never returning
// it. RUN_OK is a clean exit 0. fakeRun answers with chosen facts and stdout: a unit-class
// double (§11.4.289(C)(1)) that proves how the region READS facts, nothing about git.
const RUN_OK = Object.freeze({ spawnError: null, code: 0, signal: null, timedOut: false, stdoutStream: true, readError: false, stderr: "" })
function fakeRun(facts, stdout = "") {
  return async (argv, env, onStdout) => {
    if (stdout !== "" && typeof onStdout === "function") onStdout(stdout)
    return { ...facts }
  }
}
// A PATH on which no `git` exists: the shipped adapter's spawn then really fails with ENOENT
// (a real "git cannot be started", not an injected null).
function noGitPath() {
  const d = path.join(TMP_BASE, "no-git-on-path")
  fs.mkdirSync(d, { recursive: true })
  return d
}
function noGitIo(base) {
  return { ...base, runGit: (argv, env, ...rest) => base.runGit(argv, { ...env, PATH: noGitPath() }, ...rest) }
}
// A git index (version 2) with the entries in the GIVEN order (review r7 R7-2: git reads an
// unsorted index; only fsck refuses it). rows: [octal mode, hex object name, path], stage 0.
function writeIndexV2(A, rows) {
  const parts = []
  const head = Buffer.alloc(12)
  head.write("DIRC", 0, "latin1")
  head.writeUInt32BE(2, 4)
  head.writeUInt32BE(rows.length, 8)
  parts.push(head)
  for (const [mode, sha, p] of rows) {
    const pb = Buffer.from(p, "utf8")
    const fixed = Buffer.alloc(62)
    fixed.writeUInt32BE(Number.parseInt(mode, 8), 24)
    Buffer.from(sha, "hex").copy(fixed, 40)
    fixed.writeUInt16BE(Math.min(pb.length, 0xfff), 60)
    parts.push(fixed, pb, Buffer.alloc(8 - ((62 + pb.length) % 8)))
  }
  const body = Buffer.concat(parts)
  fs.writeFileSync(path.join(A, ".git", "index"), Buffer.concat([body, crypto.createHash("sha1").update(body).digest()]))
}
// A spawn made exactly as the adapter makes it, to show (control needle) what node itself
// reports under the current resource limit.
function rawSpawnProbe() {
  return new Promise((resolve) => {
    let child
    try {
      child = spawn("true", [], { stdio: ["ignore", "pipe", "pipe"] })
    } catch (e) {
      return resolve({ threw: e?.code ?? String(e) })
    }
    const stdout = child.stdout === undefined ? "undefined" : child.stdout === null ? "null" : "stream"
    child.on("error", (e) => resolve({ stdout, error: e.code }))
    child.on("close", (code) => resolve({ stdout, error: null, code }))
  })
}
// One line protocol for the k24d probe child: print `msg`, wait for the line `expect`.
function probeLines() {
  let buf = ""
  const lines = []
  const waiters = []
  process.stdin.setEncoding("utf8")
  process.stdin.on("data", (s) => {
    buf += s
    for (let i = buf.indexOf("\n"); i >= 0; i = buf.indexOf("\n")) {
      lines.push(buf.slice(0, i))
      buf = buf.slice(i + 1)
    }
    while (waiters.length > 0 && lines.length > 0) waiters.shift()(lines.shift())
  })
  return (msg) =>
    new Promise((resolve) => {
      process.stdout.write(`${msg}\n`)
      if (lines.length > 0) resolve(lines.shift())
      else waiters.push(resolve)
    })
}
// k24c / k24d probe child: build shape L (a vendored legacy binding), read the control
// state, then run the detection again with the slot query made under the real limit.
async function runProbe(kind) {
  const base = fs.mkdtempSync(path.join(TMP_BASE, `probe-${kind}-`))
  const A = path.join(base, "L")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  writeTriad(path.join(A, "constitution"))
  commitAll(A)
  const out = { kind, A, asked: 0 }
  out.control = (await detectConstitution(A, io)).state
  await new Promise((r) => fs.stat("/", r)) // the libuv thread pool exists before any limit
  const ask = kind === "eagain" ? probeLines() : null
  const inj = {
    ...io,
    runGit: async (argv, env, ...rest) => {
      if (!argv.includes("ls-files")) return io.runGit(argv, env, ...rest)
      out.asked += 1
      const fds = []
      try {
        if (kind === "emfile") {
          try {
            for (;;) fds.push(fs.openSync("/dev/null", "r"))
          } catch (e) {
            out.under = e.code
          }
          fs.closeSync(fds.pop())
          fs.closeSync(fds.pop())
        } else {
          out.lowered = await ask(`LOWER ${process.pid}`)
        }
        out.raw = await rawSpawnProbe()
        const r = await io.runGit(argv, env, ...rest)
        out.facts = r
        return r
      } catch (e) {
        out.facts = { rejected: String(e?.message ?? e) }
        throw e
      } finally {
        for (const fd of fds) fs.closeSync(fd)
        if (ask !== null) out.raised = await ask("RAISE")
      }
    },
  }
  try {
    out.state = (await detectConstitution(A, inj)).state
  } catch (e) {
    out.state = `REJECTED: ${e?.message ?? e}`
  }
  process.stdout.write(`RESULT ${JSON.stringify(out)}\n`)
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

const { detectConstitution, constitutionSummary, constitutionDiagnosisLine, findDetectRoot, detectNormalizePath, detectBoundHead, detectGitEnv, detectGitRepo, detectSubmodulePathMap, detectGitOutcome, detectStageScan, detectStageRecord } = loadPredicate()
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
SHIPPED_IO = await loadShippedIo()

// Probe children (review r7 R7-3/R7-4): a resource limit set on a whole test process would
// starve the suite, so k24c (EMFILE) and k24d (EAGAIN) run this file again as a child that
// builds ONE shape, runs the detection under the real limit and prints one RESULT line.
if (process.env.PI_CONSTITUTION_PROBE) {
  await runProbe(process.env.PI_CONSTITUTION_PROBE)
  process.exit(0)
}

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
  // git really cannot be started: no `git` on the PATH the shipped adapter spawns with
  // (review r7: a real ENOENT through the shipped seam, not an injected null).
  const nogit = spawnSync("git", ["version"], { env: { ...process.env, PATH: noGitPath() } })
  assert.equal(nogit.error?.code, "ENOENT", "control needle: git cannot be started on that PATH")
  const brokenIo = noGitIo(io)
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
  const empty = { ...noGitIo(io), fileExists: async () => false, realPath: async (p) => (p.split("/").includes(".git") ? null : detectNormalizePath(p)) }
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
const emptyWorld = { ...noGitIo(io), fileExists: async () => false }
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
  // unit-class (fakeRun, §11.4.289(C)(1)): every fact that is not a clean exit 0 voids the
  // answer, whatever stdout was delivered with it
  const fake = (facts, out) => ({ ...io, runGit: fakeRun(facts, out) })
  const H = `${head}\n`
  const table = [
    ["git unavailable", { ...RUN_OK, spawnError: "ENOENT", code: null, stdoutStream: false }, ""],
    ["no process slot", { ...RUN_OK, spawnError: "EAGAIN", code: null }, H],
    ["killed", { ...RUN_OK, code: null, signal: "SIGKILL" }, H],
    ["timed out", { ...RUN_OK, code: null, signal: "SIGKILL", timedOut: true }, H],
    ["timed out with exit 0", { ...RUN_OK, timedOut: true }, H],
    ["read error", { ...RUN_OK, readError: true }, H],
    ["no stdout stream", { ...RUN_OK, stdoutStream: false }, H],
    ["exit 1", { ...RUN_OK, code: 1 }, H],
    ["garbage", RUN_OK, "not-a-sha\n"],
    ["two lines", RUN_OK, `${head}\n${head}\n`],
    ["no newline", RUN_OK, head],
    ["short", RUN_OK, `${head.slice(0, 12)}\n`],
  ]
  for (const [label, facts, out] of table) assert.equal(await bound(real, fake(facts, out)), null, `${label}: read as a HEAD`)
  assert.equal(await bound(real, { ...io, runGit: async () => { throw new Error("k1 reject") } }), null, "a rejected run was read as a HEAD")
  assert.equal(await bound(real, fake(RUN_OK, H)), head, "control needle: a well-formed answer is read")
  return `real=${head.slice(0, 12)} forged-refused unborn tree strict-read(${table.length + 1})`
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

// k21b (review r7 R7-5, rows S1/S1b): the DECLARED transient false missing (SPEC 5.3.3,
//     divergence `sparse-directory-not-expanded`). A vendored binding outside a sparse-index
//     cone, its tree object PRESENT and its files on disk: the index holds deep/ as one
//     unexpanded sparse directory, so the slot question counts it as a slot and the binding
//     reads missing, although git (after expanding the index) owns it. Once git expands the
//     directory (git status), the same binding binds. This row pins that the declared false
//     missing is real, safe in direction, and transient.
await record("k21b/sparse-dir-tree-present: a vendored binding under an unexpanded sparse directory reads missing until git expands it (R7-5, declared)", async () => {
  const A = path.join(tmp, "k21b")
  fs.mkdirSync(path.join(A, "keep"), { recursive: true })
  gitInit(A)
  const b = path.join(A, "deep", "constitution")
  writeTriad(b)
  fs.writeFileSync(path.join(A, "keep", "f"), "k\n")
  commitAll(A)
  execFileSync("git", ["-C", A, "sparse-checkout", "init", "--cone", "--sparse-index"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "sparse-checkout", "set", "keep"], { stdio: "ignore" })
  const sd = gitOut(A, ["ls-files", "--sparse", "--stage"]).split("\n").find((l) => l.endsWith("\tdeep/"))
  assert.ok(sd && /^040000 /.test(sd), `control needle: the sparse index holds deep/ as one tree entry (${sd})`)
  const cat = spawnSync("git", ["-C", A, "cat-file", "-t", sd.split(/\s+/)[1]], { encoding: "utf8" })
  assert.equal(cat.stdout, "tree\n", "control needle: the sparse directory's tree object is present")
  writeTriad(b)
  const d = await detectConstitution(path.join(A, "deep"), io)
  assert.equal(d.state, "missing", `the declared false missing did not occur (got ${d.state}); update SPEC 5.3.3 if git's answer changed`)
  execFileSync("git", ["-C", A, "status", "--porcelain"], { stdio: "ignore" })
  const after = gitOut(A, ["ls-files", "--sparse", "--stage"]).split("\n").find((l) => l.endsWith("\tdeep/"))
  assert.equal(after, undefined, "control needle: git status expanded deep/")
  const d2 = await detectConstitution(path.join(A, "deep"), io)
  assert.equal(d2.state, `legacy:${b}`, `after git expanded the directory the vendored binding must bind (got ${d2.state})`)
  return "unexpanded sparse dir: missing (declared); after git status: legacy"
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
  // unit-class answers (fakeRun) in the adapter's contract: facts + stdout pieces
  const H2 = [
    ["H2 ended by a signal", { ...RUN_OK, code: null, signal: "SIGKILL" }, ""],
    ["H2c no exit code and no signal", { ...RUN_OK, code: null }, ""],
    ["H3 git cannot be started", { ...RUN_OK, code: null, spawnError: "ENOENT", stdoutStream: false }, ""],
    ["H2b timed out after a partial record", { ...RUN_OK, code: null, signal: "SIGKILL", timedOut: true }, "160000 111"],
    ["H5 a whole answer without its final NUL", RUN_OK, "160000 1111111111111111111111111111111111111111 0\tconstitution"],
    ["H6 no file descriptor (EMFILE)", { ...RUN_OK, code: null, spawnError: "EMFILE", stdoutStream: false }, ""],
    ["H7 a read error after a clean answer", { ...RUN_OK, readError: true }, "100644 e69de29bb2d1d6434b8b29ae775ad8c2e48c5391 0\tconstitution/AGENTS.md\0"],
  ]
  for (const [id, facts, out] of H2) {
    const answer = fakeRun(facts, out)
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
      const inj = { ...io, runGit: async (argv, env, ...rest) => (argv.includes("ls-files") ? (asked++, answer(argv, env, ...rest)) : io.runGit(argv, env, ...rest)) }
      const d = await detectConstitution(b, inj)
      assert.ok(asked > 0, `control needle: the slot query was asked (${id})`)
      assert.equal(d.state, "missing", `${id}: an unanswered slot query bound the binding (${link ? "real slot" : "plain"}, got ${d.state})`)
    }
  }
  got.push(...H2.map(([id]) => id.split(" ")[0]))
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

// k23 (review r6 TI-A; r7 R7-3): the SHIPPED adapter's runGit (constitutionIo, outside the
//     detection region), run on the real git. Its contract since review r7: it never
//     rejects, resolves with the FACTS of the run and hands stdout to the caller in pieces,
//     at any size (the adapter keeps no stdout; the region bounds what it keeps). A git error
//     keeps its exit code; UTF-8 split across pieces decodes intact; a sink that throws is a
//     read error, never a rejection.
await record("k23/adapter-stream: the shipped adapter hands stdout over whole and in pieces at any size, and keeps exit codes", async () => {
  const run = async (argv, env) => {
    const chunks = []
    const r = await SHIPPED_IO.runGit(argv, env, (s) => chunks.push(s))
    return { r, out: chunks.join(""), n: chunks.length }
  }
  const env = { ...process.env }
  const A = path.join(tmp, "k23")
  fs.mkdirSync(A, { recursive: true })
  gitInit(A)
  r6IndexRows(A, r6Big("small", 100))
  const ls = ["-C", A, "ls-files", "--stage", "-z"]
  const full = spawnSync("git", ls, { encoding: "utf8" }).stdout
  assert.ok(full.length > 4096 && full.length < 1 << 20, `control needle: a mid-size answer (${full.length} bytes)`)
  const a = await run(ls, env)
  assert.deepEqual([a.r?.spawnError, a.r?.code, a.r?.signal, a.r?.timedOut, a.r?.stdoutStream, a.r?.readError], [null, 0, null, false, true, false], `facts of a clean run (${JSON.stringify(a.r)})`)
  assert.equal(a.out, full, "a mid-size answer reaches the caller whole")
  const e = await run(["-C", A, "ls-files", "--no-such-option"], env)
  assert.ok(Number.isInteger(e.r?.code) && e.r.code !== 0 && e.r.signal === null && /no-such-option|unknown option/.test(e.r.stderr), `a git error keeps its exit code and stderr (${JSON.stringify(e.r)})`)
  r6IndexRows(A, r6Big("big", 20000))
  const bigFull = spawnSync("git", ls, { encoding: "utf8", maxBuffer: 1 << 30 }).stdout
  assert.ok(bigFull.length > 1 << 20, `control needle: the large answer is over 1 MiB (${bigFull.length})`)
  const b = await run(ls, env)
  assert.equal(b.r?.code, 0, `a large answer exits 0 (${JSON.stringify(b.r)})`)
  assert.ok(b.n > 1, `control needle: the large answer came in pieces (${b.n})`)
  assert.equal(b.out, bigFull, "an answer over 1 MiB reaches the caller whole (no buffer limit, no truncation)")
  const U = path.join(tmp, "k23-utf8")
  fs.mkdirSync(U, { recursive: true })
  gitInit(U)
  r6IndexRows(U, Array.from({ length: 3000 }, (_, i) => `100644 ${R6_BLOB} 0\tdir/日本語-é-${String(i).padStart(5, "0")}-😀.txt`))
  const uFull = spawnSync("git", ["-C", U, "ls-files", "--stage", "-z"], { encoding: "utf8", maxBuffer: 1 << 30 }).stdout
  assert.ok(uFull.includes("😀") && uFull.length > 65536, "control needle: a multi-byte answer larger than one pipe read")
  const u = await run(["-C", U, "ls-files", "--stage", "-z"], env)
  assert.equal(u.out, uFull, "multi-byte paths decode intact across pieces")
  assert.ok(!u.out.includes("�"), "a replacement character appeared")
  let calls = 0
  const t = await SHIPPED_IO.runGit(ls, env, () => {
    calls += 1
    throw new Error("k23 sink")
  }).then((r) => r, (err) => ({ rejected: String(err?.message ?? err) }))
  assert.equal(t.rejected, undefined, `a throwing sink rejected the run (${t.rejected})`)
  assert.equal(t.readError, true, `a throwing sink is a read error (${JSON.stringify(t)})`)
  assert.ok(calls >= 1, "control needle: the sink was called")
  const da = await detectConstitution(path.join(tmp, "k20a"), io)
  assert.equal(da.state, `legacy:${path.join(tmp, "k20a", "constitution")}`, `k20(a) (got ${da.state})`)
  const dc = await detectConstitution(path.join(tmp, "k20c"), io)
  assert.equal(dc.state, "missing", `k20(c) (got ${dc.state})`)
  return `mid ${full.length} B whole; large ${bigFull.length} B in ${b.n} pieces whole; utf8 intact; exit code kept; throwing sink = read error; k20 a/c end to end`
})

// ---- k24: the class "an adapter outcome other than a clean exit" (review r7 R7-3, R7-4) ----
// Members, enumerated from node's spawn and the kernel (control-needled per row below):
//   success | non-zero exit | ended by a signal (after a whole answer, before any output) |
//   timeout (git hangs) | stdout held open after git exits (a child keeps the pipe) |
//   git not found (ENOENT) | git not executable (EACCES) | spawn throws (invalid argument) |
//   no file descriptor (EMFILE, real `ulimit -n`, k24c) | no process slot (EAGAIN, real
//   RLIMIT_NPROC, k24d) | no file in the system table (ENFILE: unit-class only, k24e; a real
//   one would exhaust the host's file table, §12) | child.stdout undefined (EMFILE/ENFILE) |
//   a sink that throws (read error, k23) | an answer that is not text git would print (k25b) |
//   a piece that is not text at all (k25b scanner, k12 text sink) | an injected adapter that
//   rejects, throws or resolves no facts (unit-class, k12 and k24e; the shipped one never does).
// Every member, on every query that can bind (the vendored slot query, the submodule
// gitlink query), must read missing; success must still bind.
function k24Which(cmd) {
  const r = spawnSync("bash", ["-c", `command -v ${cmd}`], { encoding: "utf8" })
  const p = r.stdout.trim()
  assert.ok(p.startsWith("/"), `control needle: ${cmd} resolves to an absolute path (${p})`)
  return p
}
function k24KillOurSleep(pidfile, sig = "SIGKILL") {
  let pid = Number.NaN
  try {
    pid = Number.parseInt(fs.readFileSync(pidfile, "utf8"), 10)
  } catch {
    return "no pidfile"
  }
  if (!Number.isInteger(pid) || pid <= 1) return `bad pid ${pid}`
  let cmd = ""
  let uid = ""
  try {
    cmd = fs.readFileSync(`/proc/${pid}/cmdline`, "utf8")
    uid = (/^Uid:\s+(\d+)/m.exec(fs.readFileSync(`/proc/${pid}/status`, "utf8")) || [])[1]
  } catch {
    return "gone"
  }
  if (!/sleep\0(30|31)\0$/.test(cmd) || uid !== String(process.getuid())) return `not ours: ${JSON.stringify(cmd)} uid=${uid}`
  try {
    process.kill(pid, sig)
    return "killed"
  } catch (err) {
    return `kill failed ${err.code}`
  }
}
function k24Shapes() {
  const L = path.join(tmp, "k24-L")
  fs.mkdirSync(L, { recursive: true })
  gitInit(L)
  writeTriad(path.join(L, "constitution"))
  commitAll(L)
  const S = path.join(tmp, "k24-S")
  fs.mkdirSync(S, { recursive: true })
  gitInit(S)
  commitAll(S)
  r6Gitlink(S, "constitution")
  r6Map(S, "constitution")
  writeTriad(path.join(S, "constitution"))
  assert.equal(r6GitSlot(S, "constitution"), true, "control needle: git says slot (S)")
  const M = registeredLayout(path.join(tmp, "k24-M"), "p", Buffer.from("p/constitution"))
  assert.equal(M.mapped, true, "control needle: git maps the registered path (M)")
  return [
    ["L", L, `legacy:${L}/constitution`],
    ["S", S, "missing"],
    ["M", M.dir, `legacy:${M.b}`],
  ]
}
const k24Settle = (p) => p.then((d) => d.state, (err) => `REJECTED: ${err?.message ?? err}`)

await record("k24/adapter-outcomes-e2e: every way the slot or gitlink query can fail reads missing, end to end through the shipped adapter (R7-3/R7-4)", async () => {
  const REALGIT = k24Which("git")
  const SLEEP = k24Which("sleep")
  const W = path.join(tmp, "k24-wrap")
  const mark = path.join(tmp, "k24-MARK")
  const wrap = (name, body, mode = 0o755) => {
    const d = path.join(W, name)
    fs.mkdirSync(d, { recursive: true })
    fs.writeFileSync(path.join(d, "git"), `#!/bin/bash\n${body}\n`, { mode })
    return d
  }
  const eacces = wrap("eacces", `exec "${REALGIT}" "$@"`, 0o644)
  const faults = [
    ["non-zero exit", { PATH: wrap("nonzero", `echo nonzero >> "${mark}"\nexec "${REALGIT}" --no-such-global-option-k24 "$@"`) }],
    ["signal after a whole answer", { PATH: wrap("sigafter", `echo sigafter >> "${mark}"\n"${REALGIT}" "$@"\nkill -KILL $$`) }],
    ["signal before any output", { PATH: wrap("sigbefore", `echo sigbefore >> "${mark}"\nkill -TERM $$`) }],
    ["git not found (ENOENT)", { PATH: noGitPath() }],
    ["git not executable (EACCES)", { PATH: eacces }],
    ["spawn throws (NUL in the environment)", { K24_NUL: "a\0b" }],
  ]
  // control needles: each fault is real, measured without the detection
  assert.equal(spawnSync("git", ["version"], { env: { ...process.env, PATH: noGitPath() } }).error?.code, "ENOENT", "control needle: ENOENT")
  assert.equal(spawnSync("git", ["version"], { env: { ...process.env, PATH: eacces } }).error?.code, "EACCES", "control needle: EACCES")
  assert.throws(() => spawnSync("git", ["version"], { env: { ...process.env, K24_NUL: "a\0b" } }), { code: "ERR_INVALID_ARG_VALUE" }, "control needle: the spawn throws")
  const shapes = k24Shapes()
  const faultIo = (extra) => ({ ...io, runGit: (argv, env, ...rest) => (argv.includes("ls-files") ? io.runGit(argv, { ...env, ...extra }, ...rest) : io.runGit(argv, env, ...rest)) })
  const bad = []
  let cells = 0
  for (const [sid, dir, want] of shapes) {
    const got = await k24Settle(detectConstitution(dir, io))
    cells += 1
    if (got !== want) bad.push(`${sid}/success: ${got}`)
    for (const [fid, extra] of faults) {
      const g = await k24Settle(detectConstitution(dir, faultIo(extra)))
      cells += 1
      if (g !== "missing") bad.push(`${sid}/${fid}: ${g}`)
    }
  }
  const fired = fs.existsSync(mark) ? fs.readFileSync(mark, "utf8") : ""
  for (const w of ["nonzero", "sigafter", "sigbefore"]) assert.ok(fired.includes(w), `control needle: the ${w} wrapper ran`)
  // a hanging git (shape L): the adapter must end it on time; HEAD-NOTIMEOUT would hang here
  const pidfile = path.join(tmp, "k24-hang.pid")
  // review walkup3 r1 F3: TERM is ignored (an ignored signal survives exec), so only KILL ends it
  const hang = { PATH: wrap("hang", `trap '' TERM\necho $$ > "${pidfile}"\nexec "${SLEEP}" 30`) }
  const t0 = Date.now()
  let to
  const raced = await Promise.race([k24Settle(detectConstitution(shapes[0][1], faultIo(hang))), new Promise((r) => { to = setTimeout(() => r("HUNG"), 20_000) })])
  clearTimeout(to)
  const ms = Date.now() - t0
  assert.ok(fs.existsSync(pidfile), "control needle: the hanging wrapper ran")
  const hangLeft = k24KillOurSleep(pidfile) // no stray sleep outlives the row ("gone" when the adapter ended it)
  if (raced === "HUNG") bad.push(`L/timeout: HUNG after ${ms} ms (${hangLeft})`)
  else if (raced !== "missing") bad.push(`L/timeout: ${raced}`)
  cells += 1
  assert.deepEqual(bad, [], `outcomes that did not read missing (or success that did not bind): ${bad.join(" | ")}`)
  return `${cells} cells (3 shapes x success + 6 faults, + timeout ${ms} ms)`
})

await record("k24b/adapter-facts: the shipped adapter resolves with the facts of every run, never rejects, and ends a hung run on time", async () => {
  const SLEEP = k24Which("sleep")
  const W = path.join(tmp, "k24b-wrap")
  const wrap = (name, body) => {
    const d = path.join(W, name)
    fs.mkdirSync(d, { recursive: true })
    fs.writeFileSync(path.join(d, "git"), `#!/bin/bash\n${body}\n`, { mode: 0o755 })
    return d
  }
  const timed = async (argv, env, limit) => {
    const t0 = Date.now()
    let to
    const r = await Promise.race([
      SHIPPED_IO.runGit(argv, env, () => {}).then((x) => x, (err) => ({ rejected: String(err?.message ?? err) })),
      new Promise((res) => { to = setTimeout(() => res({ hung: true }), limit) }),
    ])
    clearTimeout(to)
    return { r, ms: Date.now() - t0 }
  }
  const env = { ...process.env }
  const facts = (r) => JSON.stringify(r)
  const ok = await timed(["version"], env, 15_000)
  assert.deepEqual([ok.r.spawnError, ok.r.code, ok.r.signal, ok.r.timedOut, ok.r.stdoutStream, ok.r.readError], [null, 0, null, false, true, false], `success (${facts(ok.r)})`)
  const nz = await timed(["--no-such-global-option-k24b"], env, 15_000)
  assert.ok(Number.isInteger(nz.r.code) && nz.r.code !== 0 && nz.r.spawnError === null && nz.r.signal === null, `non-zero exit (${facts(nz.r)})`)
  const sg = await timed(["version"], { ...env, PATH: wrap("sig", "kill -TERM $$") }, 15_000)
  assert.deepEqual([sg.r.code, sg.r.signal, sg.r.timedOut], [null, "SIGTERM", false], `signal (${facts(sg.r)})`)
  // review walkup3 r1 F3: the hung git ignores TERM (an ignored signal survives exec), so
  // only SIGKILL ends it: an adapter that sent TERM leaves it running and the cleanup below
  // finds it alive. Control needle: the same wrapper, run directly, outlives a real TERM.
  const hangBody = (pf) => `trap '' TERM\necho $$ > "${pf}"\nexec "${SLEEP}" 30`
  const hangDir = wrap("hang", hangBody(path.join(tmp, "k24b-hang.pid")))
  {
    const ctlPid = path.join(tmp, "k24b-termctl.pid")
    const ctl = spawn("bash", [path.join(wrap("termctl", hangBody(ctlPid)), "git")], { stdio: "ignore" })
    const t0 = Date.now()
    while (!fs.existsSync(ctlPid) || fs.readFileSync(ctlPid, "utf8").trim() === "") {
      assert.ok(Date.now() - t0 < 60_000, "control needle: the TERM-ignoring wrapper wrote its pid")
      await new Promise((r) => setTimeout(r, 50))
    }
    let cmd = ""
    for (const t1 = Date.now(); !/sleep\0/.test(cmd) && Date.now() - t1 < 60_000; await new Promise((r) => setTimeout(r, 50))) {
      try { cmd = fs.readFileSync(`/proc/${fs.readFileSync(ctlPid, "utf8").trim()}/cmdline`, "utf8") } catch { cmd = "" }
    }
    assert.equal(k24KillOurSleep(ctlPid, "SIGTERM"), "killed", "control needle: TERM was sent to our sleep")
    await new Promise((r) => setTimeout(r, 500))
    assert.equal(ctl.exitCode, null, "control needle: the wrapper ignored TERM (it still runs)")
    assert.equal(k24KillOurSleep(ctlPid), "killed", "control needle: KILL ends the TERM-ignoring wrapper")
  }
  const hangPid = path.join(tmp, "k24b-hang.pid")
  const hg = await timed(["version"], { ...env, PATH: hangDir }, 15_000)
  const hgClean = k24KillOurSleep(hangPid)
  assert.equal(hg.r.timedOut, true, `a hanging git is timed out (${facts(hg.r)}, ${hg.ms} ms, cleanup ${hgClean})`)
  assert.ok(hg.ms >= 4500 && hg.ms <= 7000, `the timeout is about 5 s (${hg.ms} ms)`)
  assert.equal(hgClean, "gone", `the adapter ended the hanging git (cleanup found it ${hgClean})`)
  const heldPid = path.join(tmp, "k24b-held.pid")
  const hd = await timed(["version"], { ...env, PATH: wrap("held", `"${SLEEP}" 31 &\necho $! > "${heldPid}"\nexit 0`) }, 15_000)
  const hdClean = k24KillOurSleep(heldPid)
  assert.ok(hd.r.hung !== true && hd.ms <= 7000, `stdout held open by a child of git: the run resolves on time (${hd.ms} ms, ${facts(hd.r)}, cleanup ${hdClean})`)
  assert.equal(hd.r.timedOut, true, `an answer whose pipe never closed is incomplete (${facts(hd.r)})`)
  const ne = await timed(["version"], { ...env, PATH: noGitPath() }, 15_000)
  assert.deepEqual([ne.r.spawnError, ne.r.code, ne.r.stdoutStream], ["ENOENT", null, false], `ENOENT (${facts(ne.r)})`)
  const eaDir = path.join(W, "eacces")
  fs.mkdirSync(eaDir, { recursive: true })
  fs.writeFileSync(path.join(eaDir, "git"), "#!/bin/bash\n", { mode: 0o644 })
  const ea = await timed(["version"], { ...env, PATH: eaDir }, 15_000)
  assert.deepEqual([ea.r.spawnError, ea.r.code], ["EACCES", null], `EACCES (${facts(ea.r)})`)
  const th = await timed(["version"], { ...env, K24B_NUL: "a\0b" }, 15_000)
  assert.equal(th.r.rejected, undefined, `a spawn that throws rejected the run (${th.r.rejected})`)
  assert.deepEqual([th.r.spawnError, th.r.code], ["ERR_INVALID_ARG_VALUE", null], `spawn throws (${facts(th.r)})`)
  return `success, exit ${nz.r.code}, SIGTERM, timeout ${hg.ms} ms, held pipe ${hd.ms} ms, ENOENT, EACCES, throw`
})

// k24f (review walkup3 r1 F4, F6): how the adapter ENDS a run. (a) A git that does not emit
//     'exit' after the kill (for example a git in uninterruptible sleep on a hung network or
//     FUSE file system) cannot be built on this host, so the adapter's own spawn seam is given
//     a unit-class child double (§11.4.289(C)(1)) that never exits and records the signal it
//     is sent: the run must still resolve, by the 1 s grace after the 5 s limit, timed out,
//     with SIGKILL sent once and both pipes released. (b) The real held pipe (a child of git
//     keeps stdout open after git exited), on the real git spawn wrapped only to OBSERVE the
//     ChildProcess the adapter made: when the run resolves its stdout and stderr are destroyed.
await record("k24f/adapter-stop: a killed git that never exits still resolves by the grace, SIGKILL is the signal, and the pipes are released (F4/F6)", async () => {
  const LIMIT = 60_000 // hang detector only: the run must resolve long before it
  const race = async (p) => {
    const t0 = Date.now()
    let to
    const r = await Promise.race([p.then((x) => x, (err) => ({ rejected: String(err?.message ?? err) })), new Promise((res) => { to = setTimeout(() => res({ hung: true }), LIMIT) })])
    clearTimeout(to)
    return { r, ms: Date.now() - t0 }
  }
  // (a) the child double: a pid above 1 that names no process (its kill only records)
  const sent = []
  let made = null
  const neverExits = () => {
    const c = new EventEmitter()
    c.pid = 2147480000
    c.exitCode = null
    c.signalCode = null
    c.stdout = new PassThrough()
    c.stderr = new PassThrough()
    c.kill = (sig) => { sent.push(sig); return true }
    made = c
    return c
  }
  const a = await race(shippedIoWithSpawn(neverExits).runGit(["version"], { ...process.env }, () => {}))
  assert.ok(made !== null, "control needle: the adapter spawned through the seam")
  assert.notEqual(a.r.hung, true, `a killed child that never exits hung the run past ${LIMIT} ms (no grace)`)
  assert.equal(a.r.rejected, undefined, `the run rejected (${a.r.rejected})`)
  assert.equal(a.r.timedOut, true, `the run is timed out (${JSON.stringify(a.r)})`)
  assert.deepEqual(sent, ["SIGKILL"], `the signal sent to the hung git (${JSON.stringify(sent)})`)
  assert.ok(a.ms >= 5_900, `the run waited for the grace after the kill (${a.ms} ms; a stop that does not wait resolves at about 5 s)`)
  assert.equal(made.stdout.destroyed && made.stderr.destroyed, true, `the pipes of the child double were released (stdout ${made.stdout.destroyed}, stderr ${made.stderr.destroyed})`)
  // (b) the real held pipe, observed
  const SLEEP = k24Which("sleep")
  const d = path.join(tmp, "k24f-wrap", "held")
  fs.mkdirSync(d, { recursive: true })
  const heldPid = path.join(tmp, "k24f-held.pid")
  fs.writeFileSync(path.join(d, "git"), `#!/bin/bash\n"${SLEEP}" 31 &\necho $! > "${heldPid}"\nexit 0\n`, { mode: 0o755 })
  const kids = []
  const observe = (...args) => {
    const c = spawn(...args)
    kids.push(c)
    return c
  }
  const b = await race(shippedIoWithSpawn(observe).runGit(["version"], { ...process.env, PATH: d }, () => {}))
  const beforeClean = kids.length === 1 ? [kids[0].stdout.destroyed, kids[0].stderr.destroyed] : null
  const bClean = k24KillOurSleep(heldPid)
  assert.equal(kids.length, 1, "control needle: the adapter spawned one git through the observer")
  assert.notEqual(b.r.hung, true, `the held pipe hung the run (${bClean})`)
  assert.equal(b.r.timedOut, true, `an answer whose pipe never closed is incomplete (${JSON.stringify(b.r)})`)
  assert.equal(kids[0].exitCode, 0, "control needle: git (the wrapper) itself exited 0")
  assert.equal(bClean, "killed", "control needle: the child of git still held the pipe when the run resolved")
  assert.deepEqual(beforeClean, [true, true], `the held pipes were not released when the run resolved (stdout, stderr destroyed: ${JSON.stringify(beforeClean)})`)
  return `never-exits: ${a.ms} ms, ${sent.join(",")}, pipes released; held pipe: ${b.ms} ms, pipes released`
})

// k24c / k24d: real resource limits, in a probe child (this file again, PI_CONSTITUTION_PROBE),
// detached in its own process group. The child prints one RESULT line.
function k24ProbeChild(kind, shellPrefix) {
  const self = fileURLToPath(import.meta.url)
  const env = { ...process.env, PI_CONSTITUTION_PROBE: kind, PI_CONSTITUTION_TEST_TMP: TMP_BASE }
  const [cmd, args] = shellPrefix ? ["bash", ["-c", `${shellPrefix} && exec "$0" "$@"`, process.execPath, self]] : [process.execPath, [self]]
  return spawn(cmd, args, { env, stdio: ["pipe", "pipe", "pipe"], detached: true })
}
function k24Collect(child, limitMs, onLine) {
  return new Promise((resolve) => {
    let buf = ""
    let err = ""
    let result = null
    let done = false
    let chain = Promise.resolve()
    const finish = (x) => {
      if (done) return
      done = true
      clearTimeout(to)
      resolve(x)
    }
    const to = setTimeout(() => {
      if (typeof child.pid === "number" && child.pid > 1 && child.exitCode === null && child.signalCode === null) child.kill("SIGKILL")
      finish({ hung: true, err })
    }, limitMs)
    child.stderr.setEncoding("utf8")
    child.stderr.on("data", (s) => { err += s })
    child.stdout.setEncoding("utf8")
    child.stdout.on("data", (s) => {
      buf += s
      for (let i = buf.indexOf("\n"); i >= 0; i = buf.indexOf("\n")) {
        const line = buf.slice(0, i)
        buf = buf.slice(i + 1)
        if (line.startsWith("RESULT ")) result = JSON.parse(line.slice(7))
        else if (onLine) chain = chain.then(() => onLine(line))
      }
    })
    child.on("error", (e) => finish({ spawnError: e.code, err }))
    child.on("close", (code, signal) => chain.then(() => finish({ result, code, signal, err })))
  })
}

await record("k24c/emfile-real: under a real file-descriptor limit (ulimit -n) the slot query reads missing and never rejects (R7-3)", async () => {
  const child = k24ProbeChild("emfile", "ulimit -n 256")
  const got = await k24Collect(child, 120_000)
  assert.ok(got.result !== null && got.result !== undefined, `the probe child printed no result (${JSON.stringify({ code: got.code, signal: got.signal, hung: got.hung, err: String(got.err).slice(0, 400) })})`)
  const r = got.result
  assert.equal(r.control, `legacy:${r.A}/constitution`, `control needle: without the limit the binding binds (${r.control})`)
  assert.equal(r.under, "EMFILE", `control needle: the descriptor table was filled to EMFILE (${r.under})`)
  assert.deepEqual([r.raw?.stdout, r.raw?.error], ["undefined", "EMFILE"], `control needle: node's own spawn under the limit (${JSON.stringify(r.raw)})`)
  assert.ok(r.asked >= 1, "control needle: the slot query was asked under the limit")
  assert.equal(r.state, "missing", `under EMFILE the detection gave ${r.state} (facts ${JSON.stringify(r.facts)})`)
  assert.deepEqual([r.facts?.spawnError, r.facts?.stdoutStream], ["EMFILE", false], `the adapter's facts under EMFILE (${JSON.stringify(r.facts)})`)
  return `control=${r.control.replace(r.A, "A")} raw=${JSON.stringify(r.raw)} state=${r.state}`
})

await record("k24d/eagain-real: under a real process limit (RLIMIT_NPROC=1, prlimit) the slot query reads missing and never rejects (R7-3)", async () => {
  const PRLIMIT = k24Which("prlimit")
  const child = k24ProbeChild("eagain", null)
  const log = []
  let orig = null
  const onLine = async (line) => {
    const m = /^LOWER (\d+)$/.exec(line)
    if (m) {
      const pid = Number(m[1])
      if (pid !== child.pid || !(pid > 1)) {
        log.push(`pid mismatch ${pid} vs ${child.pid}`)
        child.stdin.write("REFUSED\n")
        return
      }
      const lim = fs.readFileSync(`/proc/${pid}/limits`, "utf8").split("\n").find((l) => l.startsWith("Max processes"))
      orig = lim.trim().split(/\s{2,}/)[1]
      const r = spawnSync(PRLIMIT, ["--pid", String(pid), "--nproc=1:"], { encoding: "utf8" })
      log.push(`lowered status=${r.status} orig=${orig}`)
      child.stdin.write(r.status === 0 ? "LOWERED\n" : `NOT-LOWERED ${r.status}\n`)
      return
    }
    if (line === "RAISE") {
      const r = orig === null ? { status: -1 } : spawnSync(PRLIMIT, ["--pid", String(child.pid), `--nproc=${orig}:`], { encoding: "utf8" })
      log.push(`raised status=${r.status}`)
      child.stdin.write(r.status === 0 ? "RAISED\n" : "NOT-RAISED\n")
    }
  }
  const got = await k24Collect(child, 120_000, onLine)
  assert.ok(got.result !== null && got.result !== undefined, `the probe child printed no result (${JSON.stringify({ code: got.code, signal: got.signal, hung: got.hung, log, err: String(got.err).slice(0, 400) })})`)
  const r = got.result
  assert.equal(r.control, `legacy:${r.A}/constitution`, `control needle: without the limit the binding binds (${r.control})`)
  assert.deepEqual([r.lowered, r.raised], ["LOWERED", "RAISED"], `control needle: the limit was lowered and restored (${log.join("; ")})`)
  assert.equal(r.raw?.error, "EAGAIN", `control needle: node's own spawn under the limit fails with EAGAIN (${JSON.stringify(r.raw)})`)
  assert.equal(r.state, "missing", `under EAGAIN the detection gave ${r.state} (facts ${JSON.stringify(r.facts)})`)
  assert.equal(r.facts?.spawnError, "EAGAIN", `the adapter's facts under EAGAIN (${JSON.stringify(r.facts)})`)
  return `control=${r.control.replace(r.A, "A")} raw=${JSON.stringify(r.raw)} state=${r.state} (${log.join("; ")})`
})

// k24e (unit-class, §11.4.289(C)(1)): the ONE mapping function, detectGitOutcome, over every
//     member of the class, and every non-clean outcome injected on the real queries of the
//     k24 shapes with git's real answer still delivered (the facts, not the text, decide).
await record("k24e/outcome-mapping: detectGitOutcome maps every adapter outcome to exactly one kind; every non-clean outcome reads missing (unit-class)", async () => {
  const outcome = need(detectGitOutcome, "detectGitOutcome")
  const off = { ...RUN_OK, code: null, stdoutStream: false }
  const table = [
    ["null", null, "unanswered"],
    ["undefined", undefined, "unanswered"],
    ["a string", "0", "unanswered"],
    ["a number", 0, "unanswered"],
    ["clean exit 0", RUN_OK, "exit", 0],
    ["exit 1", { ...RUN_OK, code: 1 }, "exit", 1],
    ["exit 129 with stderr", { ...RUN_OK, code: 129, stderr: "usage" }, "exit", 129],
    ["ENOENT", { ...off, spawnError: "ENOENT" }, "unavailable"],
    ["EACCES", { ...off, spawnError: "EACCES" }, "unavailable"],
    ["ENOENT with exit 0 (spawn error decides)", { ...RUN_OK, spawnError: "ENOENT" }, "unavailable"],
    ["EAGAIN", { ...off, spawnError: "EAGAIN" }, "unanswered"],
    ["EMFILE", { ...off, spawnError: "EMFILE" }, "unanswered"],
    ["ENFILE", { ...off, spawnError: "ENFILE" }, "unanswered"],
    ["ESPAWN", { ...off, spawnError: "ESPAWN" }, "unanswered"],
    ["ERR_INVALID_ARG_VALUE", { ...off, spawnError: "ERR_INVALID_ARG_VALUE" }, "unanswered"],
    ["timed out", { ...RUN_OK, code: null, signal: "SIGKILL", timedOut: true }, "unanswered"],
    ["timed out with exit 0", { ...RUN_OK, timedOut: true }, "unanswered"],
    ["signal", { ...RUN_OK, code: null, signal: "SIGTERM" }, "unanswered"],
    ["signal with exit 0", { ...RUN_OK, signal: "SIGKILL" }, "unanswered"],
    ["code null", { ...RUN_OK, code: null }, "unanswered"],
    ["code -1", { ...RUN_OK, code: -1 }, "unanswered"],
    ["code 1.5", { ...RUN_OK, code: 1.5 }, "unanswered"],
    ["code '0'", { ...RUN_OK, code: "0" }, "unanswered"],
    ["no stdout stream", { ...RUN_OK, stdoutStream: false }, "unanswered"],
    ["read error", { ...RUN_OK, readError: true }, "unanswered"],
    ["fields missing", { code: 0 }, "unanswered"],
    // review walkup3 r1 F2: the fifth field, absent, is not clean either
    ["spawnError missing", { ...RUN_OK, spawnError: undefined }, "unanswered"],
    ["timedOut missing", { ...RUN_OK, timedOut: undefined }, "unanswered"],
    ["signal missing", { ...RUN_OK, signal: undefined }, "unanswered"],
    ["stdoutStream 1", { ...RUN_OK, stdoutStream: 1 }, "unanswered"],
    ["readError missing", { ...RUN_OK, readError: undefined }, "unanswered"],
  ]
  for (const [label, run, kind, code] of table) {
    const o = outcome(run)
    assert.equal(o?.kind, kind, `${label}: ${JSON.stringify(o)}`)
    if (kind === "exit") assert.equal(o.code, code, `${label}: code`)
  }
  assert.equal(outcome({ ...RUN_OK, stderr: 7 }).stderr, "", "a non-text stderr reads as empty")
  // every non-clean outcome on the real queries of the k24 shapes (built by k24)
  const shapes = [["L", path.join(tmp, "k24-L")], ["S", path.join(tmp, "k24-S")], ["M", path.join(tmp, "k24-M", "p")]]
  for (const [, d] of shapes) assert.ok(fs.existsSync(d), `control needle: the k24 shape ${d} exists`)
  const overrides = [
    ["ENFILE", { spawnError: "ENFILE", code: null, stdoutStream: false }],
    ["EMFILE", { spawnError: "EMFILE", code: null, stdoutStream: false }],
    ["EAGAIN", { spawnError: "EAGAIN", code: null }],
    ["ESPAWN", { spawnError: "ESPAWN", code: null }],
    ["timed out", { timedOut: true }],
    ["signal", { signal: "SIGKILL", code: null }],
    ["code null", { code: null }],
    ["read error", { readError: true }],
    ["no stdout stream", { stdoutStream: false }],
    ["exit 1", { code: 1 }],
  ]
  const bad = []
  for (const [sid, d] of shapes) {
    for (const [oid, over] of overrides) {
      let asked = 0
      const inj = {
        ...io,
        runGit: async (argv, env, ...rest) => {
          const r = await io.runGit(argv, env, ...rest)
          if (!argv.includes("ls-files")) return r
          asked += 1
          return { ...r, ...over }
        },
      }
      const g = await k24Settle(detectConstitution(d, inj))
      if (asked === 0) bad.push(`${sid}/${oid}: query not asked`)
      else if (g !== "missing") bad.push(`${sid}/${oid}: ${g}`)
    }
  }
  // the adapter itself fails on the query (rejects, throws, resolves no facts): detectGit
  // maps that to unanswered too, never to a clean, empty exit 0 (which reads "no slot")
  const failing = [
    ["the adapter rejects", async () => { throw new Error("k24e reject") }],
    ["the adapter throws synchronously", () => { throw new Error("k24e throw") }],
    ["the adapter resolves null", async () => null],
  ]
  for (const [sid, d] of shapes) {
    for (const [fid, f] of failing) {
      let asked = 0
      const inj = {
        ...io,
        runGit: (argv, env, ...rest) => {
          if (!argv.includes("ls-files")) return io.runGit(argv, env, ...rest)
          asked += 1
          return f()
        },
      }
      const g = await k24Settle(detectConstitution(d, inj))
      if (asked === 0) bad.push(`${sid}/${fid}: query not asked`)
      else if (g !== "missing") bad.push(`${sid}/${fid}: ${g}`)
    }
  }
  assert.deepEqual(bad, [], bad.join(" | "))
  return `${table.length} outcomes mapped; ${shapes.length * (overrides.length + failing.length)} injected outcomes read missing`
})

// k25 (review r7 R7-1 / R7-2): the record path is everything after the FIRST tab, and the
//     answer is read whole, in any order. Real repositories; git's own answer (control
//     needle: `git add --dry-run` says "is in submodule") on every row.
await record("k25/slot-order-and-tab: an unsorted index, duplicate entries and a TAB in a binder name are read as git reads them (R7-1/R7-2)", async () => {
  const LINK = "1111111111111111111111111111111111111111"
  const below = Array.from({ length: 1000 }, (_, i) => ["100644", R6_BLOB, `submodules/constitution/f${String(i).padStart(5, "0")}-padding-to-a-realistic-length.txt`])
  const triadRows = ["constitution_index.yaml", "Constitution.md", "CLAUDE.md", "AGENTS.md"].map((f) => ["100644", R6_BLOB, `submodules/constitution/${f}`])
  const mk = (id, rows) => {
    const A = path.join(tmp, `k25-${id}`)
    fs.mkdirSync(A, { recursive: true })
    gitInit(A)
    execFileSync("git", ["-C", A, "hash-object", "-w", "--stdin"], { input: "", stdio: ["pipe", "ignore", "ignore"] })
    writeIndexV2(A, rows)
    writeTriad(path.join(A, "submodules", "constitution"))
    return A
  }
  const rows = [
    ["U0 unsorted, no gitlink", [["100644", R6_BLOB, "zz.txt"], ...triadRows, ["100644", R6_BLOB, "README.md"], ...below.slice(0, 50).reverse()], false],
    ["U1 unsorted: the gitlink after 1000 entries below it", [...below, ["160000", LINK, "submodules/constitution"]], true],
    ["U2 sorted control: the gitlink first", [["160000", LINK, "submodules/constitution"], ...below], true],
    ["U3 1200 duplicate entries at the slot, then the gitlink", [...Array.from({ length: 1200 }, () => ["100644", R6_BLOB, "submodules/constitution"]), ["160000", LINK, "submodules/constitution"]], true],
    ["U4 unsorted: the holder gitlink after entries below it", [...below, ["160000", LINK, "submodules"]], true],
    // git ls-files narrows a pathspec that holds a '/' by a binary search of the index, which
    // assumes it is sorted: here the search lands past the gitlink and git prints NOTHING,
    // exit 0 (measured, git 2.53.0); `git add` scans every entry and says slot
    ["U5 unsorted: the gitlink, then an entry that sorts before it", [["160000", LINK, "submodules/constitution"], ["100644", R6_BLOB, "a"]], true],
  ]
  const got = []
  const bad = []
  for (const [id, r, slot] of rows) {
    const A = mk(id.split(" ")[0], r)
    const ls = spawnSync("git", ["-C", A, "ls-files", "--stage", "-z"], { encoding: "utf8", maxBuffer: 1 << 30 })
    assert.equal(ls.status, 0, `control needle: git reads the index (${id}): ${ls.stderr}`)
    assert.equal(ls.stdout.split("\0").length - 1, r.length, `control needle: git lists every entry in index order (${id})`)
    assert.equal(r6GitSlot(A, "submodules/constitution"), slot, `control needle: git ${slot ? "says slot" : "says no slot"} (${id})`)
    if (id.startsWith("U5")) {
      const narrowed = spawnSync("git", ["-C", A, "ls-files", "--stage", "-z", "--", ":(literal)submodules/constitution"], { encoding: "utf8" })
      assert.deepEqual([narrowed.status, narrowed.stdout], [0, ""], `control needle: git's narrowed ls-files omits the gitlink on this index (${id}): ${JSON.stringify([narrowed.status, narrowed.stdout, narrowed.stderr])}`)
    }
    const d = await k24Settle(detectConstitution(A, io))
    const want = slot ? "missing" : `submodule:${A}/submodules/constitution`
    if (d !== want) bad.push(`${id}: got ${d.replace(A, "A")}`)
    got.push(id.split(" ")[0])
  }
  // TAB in a binder name (the record path is everything after the FIRST tab)
  const tabRows = [
    ["C11 binder 'a<TAB>b', uninitialised slot at the binding", "a\tb", "a\tb/constitution", true],
    ["C12 binder 'a<TAB>b' is itself an uninitialised slot", "a\tb", "a\tb", true],
    ["C13 binder 'a<TAB>b', vendored (control)", "a\tb", null, false],
    ["C14 binder 'c/x<TAB>c', uninitialised slot at the binding", "c/x\tc", "c/x\tc/constitution", true],
  ]
  for (const [id, binder, link, slot] of tabRows) {
    const A = path.join(tmp, `k25-${id.split(" ")[0]}`)
    fs.mkdirSync(path.join(A, binder, "src"), { recursive: true })
    gitInit(A)
    writeTriad(path.join(A, binder, "constitution"))
    if (link !== null) r6Gitlink(A, link)
    else {
      fs.writeFileSync(path.join(A, binder, "src", "f"), "x\n")
      commitAll(A)
    }
    assert.equal(r6GitSlot(A, `${binder}/constitution`), slot, `control needle: git ${slot ? "says slot" : "says no slot"} (${id})`)
    const d = await k24Settle(detectConstitution(path.join(A, binder, "src"), io))
    const want = slot ? "missing" : `legacy:${A}/${binder}/constitution`
    if (d !== want) bad.push(`${id}: got ${JSON.stringify(d.replace(A, "A"))}`)
    got.push(id.split(" ")[0])
  }
  assert.deepEqual(bad, [], `rows that did not read as git reads them: ${bad.join(" | ")}`)
  return got.join(" ")
})

// k25b (unit-class): the record scanner. It keeps at most `cap` characters of a record (the
//     longest path it compares, plus the fixed fields) whatever the answer's size, reads the
//     same result at every split of the answer, and refuses (bad) what git would not print.
await record("k25b/stage-scan: the record scanner reads any answer in constant memory, at any split, and refuses what it cannot read (unit-class)", async () => {
  const scan = need(detectStageScan, "detectStageScan")
  const parse = need(detectStageRecord, "detectStageRecord")
  const SHA = "1".repeat(40)
  const SHA256 = "2".repeat(64)
  const rec = (mode, p, stage = "0", sha = SHA) => `${mode} ${sha} ${stage}\t${p}\0`
  const feed = (scope, want, pieces) => {
    const s = scan(scope, want)
    for (const p of pieces) s.write(p)
    return s.end()
  }
  const pieces = (text, size) => Array.from({ length: Math.ceil(text.length / size) }, (_, i) => text.slice(i * size, (i + 1) * size))
  // the record parser: the path is everything after the FIRST tab
  assert.deepEqual(parse(`160000 ${SHA} 0\ta\tb`), { mode: "160000", object: SHA, stage: "0", path: "a\tb" }, "first tab")
  assert.equal(parse(`160000 ${SHA256} 3\tx`)?.path, "x", "an object name of 64 hex digits")
  for (const [label, text] of [["stage 4", `160000 ${SHA} 4\tx`], ["mode digit 8", `100648 ${SHA} 0\tx`], ["mode of 7 digits", `1600000 ${SHA} 0\tx`], ["object of 39 digits", `160000 ${SHA.slice(1)} 0\tx`], ["object of 41 digits", `160000 ${SHA}1 0\tx`], ["no tab", `160000 ${SHA} 0 x`], ["empty path", `160000 ${SHA} 0\t`], ["upper-case object", `160000 ${SHA.toUpperCase().replace(/1/g, "A")} 0\tx`]]) {
    assert.equal(parse(text), null, `${label} parsed`)
  }
  const want = ["submodules", "submodules/", "submodules/constitution", "submodules/constitution/"]
  const answer = rec("100644", "submodules/constitution/AGENTS.md") + rec("160000", "submodules/constitution") + rec("100644", "submodules/x") + rec("040000", "submodules/", "0")
  const whole = feed("submodules", want, [answer])
  assert.equal(whole.bad, false, "a clean answer is not bad")
  assert.deepEqual([...(whole.seen.get("submodules/constitution") ?? [])], ["160000"], "the gitlink at a wanted path is seen")
  assert.deepEqual([...(whole.seen.get("submodules/") ?? [])], ["040000"], "the sparse directory at a wanted path is seen")
  assert.equal(whole.seen.has("submodules/x"), false, "a path that is not wanted is not kept")
  for (let i = 0; i <= answer.length; i += 1) {
    const r = feed("submodules", want, [answer.slice(0, i), answer.slice(i)])
    assert.equal(r.bad, false, `split at ${i}: bad`)
    assert.deepEqual([...(r.seen.get("submodules/constitution") ?? [])], ["160000"], `split at ${i}: gitlink lost`)
  }
  const ones = feed("submodules", want, answer.split(""))
  assert.deepEqual([...(ones.seen.get("submodules/constitution") ?? [])], ["160000"], "one character at a time")
  assert.equal(feed("submodules", want, []).bad, false, "an empty answer is not bad")
  assert.equal(feed("submodules", want, []).seen.size, 0, "an empty answer sees nothing")
  for (const [label, text] of [
    ["out of scope", rec("100644", "other/x")],
    ["a name merely starting with the scope", rec("100644", "submodulesX/y")],
    ["a malformed record", "160000 xyz 0\tsubmodules/constitution\0"],
    ["stage 4", rec("160000", "submodules/constitution", "4")],
    ["a trailing piece without its NUL", rec("100644", "submodules/a") + rec("160000", "submodules/constitution").slice(0, -1)],
    ["an empty record", "\0"],
  ]) {
    assert.equal(feed("submodules", want, [text]).bad, true, `${label}: not bad`)
  }
  // a piece that is not text: the shipped adapter decodes git's stdout as UTF-8, so anything
  // else handed to the scanner is not git's answer and is refused (it is never skipped)
  for (const [label, ps] of [
    ["a Buffer piece holding a gitlink record", [Buffer.from(rec("160000", "submodules/constitution"))]],
    ["a Buffer piece after a clean record", [rec("100644", "submodules/a"), Buffer.from(rec("100644", "submodules/b"))]],
    ["a number piece", [7]],
    ["a null piece", [null]],
  ]) {
    assert.equal(feed("submodules", want, ps).bad, true, `${label}: not bad`)
  }
  assert.equal(feed("submodules", want, [rec("100644", "submodules")]).bad, false, "the scope itself is in scope")
  // constant memory: an 8 MiB record and a million records, in 64 KiB pieces
  const huge = rec("100644", `submodules/${"x".repeat(8 << 20)}`) + rec("160000", "submodules/constitution")
  const h = feed("submodules", want, pieces(huge, 65536))
  assert.equal(h.bad, false, "an 8 MiB record in scope is not bad")
  assert.ok(h.peak <= h.cap && h.cap < 4096, `an 8 MiB record kept at most cap characters (peak ${h.peak}, cap ${h.cap})`)
  assert.deepEqual([...(h.seen.get("submodules/constitution") ?? [])], ["160000"], "the gitlink after an 8 MiB record is seen")
  const parts = []
  for (let i = 0; i < 1_000_000; i += 1) {
    if (i === 500_000) parts.push(rec("160000", "submodules/constitution"))
    parts.push(rec("100644", `submodules/big/f${String(i).padStart(7, "0")}-padding-to-a-realistic-length.txt`))
  }
  const million = parts.join("")
  const t0 = Date.now()
  const m = feed("submodules", want, pieces(million, 65536))
  const ms = Date.now() - t0
  assert.equal(m.bad, false, "a million clean records are not bad")
  assert.ok(m.peak <= m.cap, `a million records kept at most cap characters (peak ${m.peak}, cap ${m.cap})`)
  assert.deepEqual([...(m.seen.get("submodules/constitution") ?? [])], ["160000"], "the gitlink in the middle of a million records is seen")
  // review walkup3 r1 F1: the kept-characters bound at its exact edge, for a 64-digit
  // (SHA-256) object name. The fixed part of a record is 74 characters, so a record whose
  // path is the longest wanted path fills exactly cap and must be recorded; a record one
  // character longer, cut to cap, reads as that same wanted path and must NOT be recorded
  // (git printed a longer path). Every row also at every split point.
  for (const [label, text, recorded] of [
    ["a sparse directory filling cap exactly", rec("040000", "ab/", "0", SHA256), true],
    ["a gitlink one character past cap", rec("160000", "ab/x", "0", SHA256), false],
  ]) {
    for (let i = 0; i <= text.length; i += 1) {
      const r = feed("ab", ["ab/"], [text.slice(0, i), text.slice(i)])
      // control needle, independent of the code under test: the record against the 74 + 3 bound
      assert.equal(text.length - 1 - (74 + "ab/".length), recorded ? 0 : 1, `control needle (${label}): the record's length against 74 + longest`)
      // behaviour first, so a wrong bound is caught by what it records, not only by its value
      assert.equal(r.bad, false, `${label}, split at ${i}: bad`)
      assert.deepEqual([...(r.seen.get("ab/") ?? [])], recorded ? [text.slice(0, 6)] : [], `${label}, split at ${i}: recorded ${JSON.stringify([...(r.seen.get("ab/") ?? [])])}`)
      assert.equal(r.cap, 74 + "ab/".length, `${label}: cap is the 74-character fixed part plus the longest wanted path (${r.cap})`)
    }
  }
  // a multi-byte wanted path, split at every point of the string
  const mbWant = ["d", "d/", "d/é😀/constitution"]
  const mb = rec("100644", "d/é😀/constitution/AGENTS.md") + rec("160000", "d/é😀/constitution")
  for (let i = 0; i <= mb.length; i += 1) {
    const r = feed("d", mbWant, [mb.slice(0, i), mb.slice(i)])
    assert.deepEqual([...(r.seen.get("d/é😀/constitution") ?? [])], ["160000"], `multi-byte split at ${i}`)
  }
  return `parser 10 cases; ${answer.length + 1} splits; 8 MiB record peak ${h.peak}/${h.cap}; 1,000,000 records in ${ms} ms peak ${m.peak}`
})

// k26 (review walkup3 r1 F1, F5): repositories whose object format is SHA-256. A record's
//     fixed part is then 74 characters, not 50, so the scanner's kept-characters bound (74 +
//     the longest wanted path) is reached by real answers only here; with SHA-1 records alone a
//     bound of 50 + longest is never reached and passed every suite (reviewer mutant RM1).
//     Real repositories; git's own answer is the oracle on every row (`git add --dry-run`
//     says "is in submodule" for a slot; exit 0 for no slot). The slot question (vendored
//     binding): slot and no-slot rows for a long and a short binder, the version-4 / split
//     index, a gitlink BELOW the binding (git: no slot; a record that the kept bound cuts to
//     a wanted path must not count), and the exact edge: a sparse directory at the binding's
//     own path, whose record fills the bound exactly. The gitlink question (a binding that is
//     its own repository): a registered submodule at both layouts binds, an unregistered
//     nested repository does not; F5: a binder holding `*` or `[n]` next to a decoy gitlink the
//     glob would also match still binds (the gitlink pathspec is literal).
const K26_OID = "3".repeat(64)
function k26Repo(id, fmt) {
  const A = path.join(tmp, id)
  fs.mkdirSync(A, { recursive: true })
  execFileSync("git", ["-C", A, "init", "-q", `--object-format=${fmt}`], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "config", "user.email", "t@t"], { stdio: "ignore" })
  execFileSync("git", ["-C", A, "config", "user.name", "t"], { stdio: "ignore" })
  fs.writeFileSync(path.join(A, "README"), "x\n")
  commitAll(A)
  assert.equal(gitOut(A, ["rev-parse", "--show-object-format"]), fmt, `control needle: ${id} is a ${fmt} repository`)
  return A
}
// git's answer for the binding <rel>/Constitution.md: "slot", "noslot", or what else git said
function k26Oracle(A, rel) {
  const r = spawnSync("git", ["-C", A, "add", "--dry-run", "--ignore-missing", "--", `:(literal)${rel}/Constitution.md`], { encoding: "utf8" })
  if (r.status === 128 && /is in submodule '/.test(r.stderr)) return "slot"
  if (r.status === 0) return "noslot"
  return `other(${r.status})`
}
// the 160000 records the index holds at exactly `rel` (literal), as git prints them
const k26Gitlinks = (A, rel) => gitOut(A, ["ls-files", "--stage", "--", `:(literal)${rel}`]).split("\n").filter((l) => /^160000 /.test(l))
function k26Submodule(id, fmt, rel, decoy) {
  const C = k26Repo(`${id}-src`, fmt)
  writeTriad(C)
  commitAll(C)
  const A = k26Repo(id, fmt)
  execFileSync("git", ["-C", A, "-c", "protocol.file.allow=always", "submodule", "add", "-q", C, rel], { stdio: "ignore" })
  commitAll(A)
  if (decoy) execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${fmt === "sha256" ? K26_OID : "3".repeat(40)},${decoy}`], { stdio: "ignore" })
  return A
}
await record("k26/sha256-and-literal: SHA-256 repositories at the scanner's kept-characters bound, and glob binders next to a decoy gitlink, read as git reads them (F1/F5)", async () => {
  const bad = []
  let rows = 0
  const LONG = "vendor/aaaaaaaaaaaa"
  const SHORT = "v"
  // --- the slot question (vendored binding), SHA-256 ---
  for (const [bn, binder] of [["long", LONG], ["short", SHORT]]) {
    for (const kind of ["vendored", "holder-gitlink", "gitlink-at-binding", "vendored-v4-split", "holder-gitlink-v4-split", "gitlink-below"]) {
      const id = `k26-s-${bn}-${kind}`
      const A = k26Repo(id, "sha256")
      const B = path.join(A, ...binder.split("/"))
      const rel = `${binder}/constitution`
      writeTriad(path.join(B, "constitution"))
      if (kind.startsWith("vendored") || kind === "gitlink-below") commitAll(A)
      if (kind.startsWith("holder-gitlink")) execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${K26_OID},${binder}`], { stdio: "ignore" })
      if (kind === "gitlink-at-binding") execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${K26_OID},${rel}`], { stdio: "ignore" })
      if (kind === "gitlink-below") execFileSync("git", ["-C", A, "update-index", "--add", "--cacheinfo", `160000,${K26_OID},${rel}/sub`], { stdio: "ignore" })
      if (kind.endsWith("v4-split")) {
        execFileSync("git", ["-C", A, "update-index", "--index-version", "4"], { stdio: "ignore" })
        execFileSync("git", ["-C", A, "update-index", "--split-index"], { stdio: "ignore" })
        assert.notEqual(gitOut(A, ["rev-parse", "--shared-index-path"]), "", `control needle: ${id} has a split index`)
      }
      const designed = kind.startsWith("vendored") || kind === "gitlink-below" ? "noslot" : "slot"
      const oracle = k26Oracle(A, rel)
      assert.equal(oracle, designed, `control needle: git's answer for ${id}`)
      const want = oracle === "slot" ? "missing" : `legacy:${B}/constitution`
      const got = (await detectConstitution(B, io)).state
      rows += 1
      if (got !== want) bad.push(`${id}: git ${oracle}, got ${got}`)
    }
  }
  // --- the exact edge: a sparse directory at the binding's own path, SHA-256 ---
  {
    const A = k26Repo("k26-edge", "sha256")
    const B = path.join(A, "vendor", "x")
    const rel = "vendor/x/constitution"
    writeTriad(path.join(B, "constitution"))
    fs.mkdirSync(path.join(B, "keep"), { recursive: true })
    fs.writeFileSync(path.join(B, "keep", "f"), "k\n")
    commitAll(A)
    execFileSync("git", ["-C", A, "sparse-checkout", "init", "--cone", "--sparse-index"], { stdio: "ignore" })
    execFileSync("git", ["-C", A, "sparse-checkout", "set", "vendor/x/keep"], { stdio: "ignore" })
    const sd = gitOut(A, ["ls-files", "--sparse", "--stage"]).split("\n").find((l) => l.endsWith(`\t${rel}/`))
    assert.ok(sd && /^040000 [0-9a-f]{64} 0\t/.test(sd), `control needle: the sparse index holds ${rel}/ as one SHA-256 tree entry (${sd})`)
    // the edge: the record fills the scanner's bound for this question exactly
    const segs = rel.split("/")
    const wantKeys = segs.flatMap((_, i) => [segs.slice(0, i + 1).join("/"), `${segs.slice(0, i + 1).join("/")}/`])
    // the bound computed here, not read from the code under test: 74 + the longest wanted path
    const cap = 74 + Math.max(segs[0].length + 1, ...wantKeys.map((k) => k.length))
    assert.equal(sd.length, cap, `control needle: the sparse-directory record is exactly 74 + longest characters long (${sd.length} vs ${cap})`)
    writeTriad(path.join(B, "constitution"))
    removeObject(A, sd.split(/\s+/)[1])
    const d = await detectConstitution(B, io)
    const add = spawnSync("git", ["-C", A, "add", "--dry-run", "--ignore-missing", "--", `:(literal)${rel}/Constitution.md`], { encoding: "utf8" })
    assert.notEqual(add.status, 0, "control needle: git itself cannot answer for the binding (its tree is gone)")
    rows += 1
    if (d.state !== "missing") bad.push(`edge sparse directory at the binding (record = cap): got ${d.state}`)
  }
  // --- the gitlink question (the binding is its own repository), SHA-256 ---
  for (const [id, rel, cwdRel, wantKind] of [
    ["k26-g-submodules", "submodules/constitution", "", "submodule"],
    ["k26-g-legacy-long", `${LONG}/constitution`, LONG, "legacy"],
  ]) {
    const A = k26Submodule(id, "sha256", rel)
    const links = k26Gitlinks(A, rel)
    assert.ok(links.length === 1 && /^160000 [0-9a-f]{64} 0\t/.test(links[0]), `control needle: ${id} holds one SHA-256 gitlink at ${rel} (${links})`)
    assert.equal(k26Oracle(A, rel), "slot", `control needle: git says slot for ${id}`)
    const cwd = cwdRel === "" ? A : path.join(A, ...cwdRel.split("/"))
    const want = `${wantKind}:${path.join(A, ...rel.split("/"))}`
    const got = (await detectConstitution(cwd, io)).state
    rows += 1
    if (got !== want) bad.push(`${id}: got ${got}, want ${want}`)
  }
  {
    // no-gitlink control: the nested repository is mapped in .gitmodules but its gitlink is
    // not in the index (git answers the gitlink question with nothing): not owned
    const A = k26Submodule("k26-g-nolink", "sha256", "submodules/constitution")
    execFileSync("git", ["-C", A, "rm", "-q", "--cached", "--", "submodules/constitution"], { stdio: "ignore" })
    assert.deepEqual(k26Gitlinks(A, "submodules/constitution"), [], "control needle: no gitlink at the path")
    if (!/\.path submodules\/constitution$/m.test(spawnSync("git", ["-C", A, "config", "-f", ".gitmodules", "--get-regexp", "path"], { encoding: "utf8" }).stdout)) r6Map(A, "submodules/constitution")
    assert.match(spawnSync("git", ["-C", A, "config", "-f", ".gitmodules", "--get-regexp", "path"], { encoding: "utf8" }).stdout, /\.path submodules\/constitution$/m, "control needle: the path is mapped in .gitmodules")
    assert.ok(fs.existsSync(path.join(A, "submodules", "constitution", ".git")), "control needle: the nested repository is there")
    const got = (await detectConstitution(A, io)).state
    rows += 1
    if (got !== "missing") bad.push(`k26-g-nolink: got ${got}`)
  }
  // --- F5: a glob binder next to a decoy gitlink the glob would also match (SHA-1) ---
  for (const [id, binder, decoy] of [
    ["k26-d-star", "ve*ndor/x", "vexyndor/x/constitution"],
    ["k26-d-brack", "ve[n]dor/x", "vendor/x/constitution"],
  ]) {
    const rel = `${binder}/constitution`
    const A = k26Submodule(id, "sha1", rel, decoy)
    assert.equal(k26Gitlinks(A, rel).length, 1, `control needle: ${id} holds one gitlink at the literal path`)
    const globbed = gitOut(A, ["ls-files", "--stage", "--", rel]).split("\n").filter((l) => /^160000 /.test(l))
    assert.equal(globbed.length, 2, `control needle: without :(literal) the pathspec also matches the decoy (${globbed})`)
    const B = path.join(A, ...binder.split("/"))
    const got = (await detectConstitution(B, io)).state
    rows += 1
    if (got !== `legacy:${B}/constitution`) bad.push(`${id}: got ${got}`)
  }
  assert.deepEqual(bad, [], bad.join(" | "))
  return `${rows} rows (SHA-256 slot 12 + edge 1, gitlink 3; decoy 2)`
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
  // unit-class (fakeRun): the facts of the run decide first, then git's answer
  const fake = (facts, out = "") => ({ ...io, runGit: fakeRun(facts, out) })
  const none = "fatal: not a git repository (or any of the parent directories): .git\n"
  const off = { ...RUN_OK, code: null, stdoutStream: false }
  const table = [
    ["git unavailable (ENOENT)", fake({ ...off, spawnError: "ENOENT" }), null],
    ["git not executable (EACCES)", fake({ ...off, spawnError: "EACCES" }), null],
    ["no process slot (EAGAIN)", fake({ ...off, spawnError: "EAGAIN" }), "refused"],
    ["no file descriptor (EMFILE)", fake({ ...off, spawnError: "EMFILE" }), "refused"],
    ["spawn threw", fake({ ...off, spawnError: "ERR_INVALID_ARG_VALUE" }), "refused"],
    ["killed", fake({ ...RUN_OK, code: null, signal: "SIGKILL" }, "/top\n/top/.git\n"), "refused"],
    ["timed out", fake({ ...RUN_OK, code: null, signal: "SIGKILL", timedOut: true }, "/top\n/top/.git\n"), "refused"],
    ["read error", fake({ ...RUN_OK, readError: true }, "/top\n/top/.git\n"), "refused"],
    ["rejected", { ...io, runGit: async () => { throw new Error("k12 reject") } }, "refused"],
    ["null (contract violation)", { ...io, runGit: async () => null }, "refused"],
    ["answer over the text cap", fake(RUN_OK, `/${"t".repeat(1 << 20)}\n/top/.git\n`), "refused"],
    // a piece that is not text is not git's answer (the shipped adapter decodes UTF-8)
    ["a well-formed answer handed over as a Buffer", fake(RUN_OK, Buffer.from("/top\n/top/.git\n")), "refused"],
    ["text, then a piece that is not text", { ...io, runGit: async (argv, env, onStdout) => { onStdout("/top\n"); onStdout(Buffer.from("/top/.git\n")); return { ...RUN_OK } } }, "refused"],
    ["no repository", fake({ ...RUN_OK, code: 128, stderr: none }), "none"],
    ["no repository, but killed", fake({ ...RUN_OK, code: null, signal: "SIGKILL", stderr: none }), "refused"],
    ["refused gitfile", fake({ ...RUN_OK, code: 128, stderr: "fatal: not a git repository: /x\n" }), "refused"],
    ["bare", fake({ ...RUN_OK, code: 128, stderr: "fatal: cannot use bare repository '/x'\n" }), "refused"],
    ["one line", fake(RUN_OK, "/top\n"), "refused"],
    ["no final newline", fake(RUN_OK, "/top\n/top/.git"), "refused"],
    ["empty top", fake(RUN_OK, "\n/top/.git\n"), "refused"],
    ["empty git dir", fake(RUN_OK, "/top\n\n"), "refused"],
    ["three lines", fake(RUN_OK, "/top\n/top/.git\n/x\n"), "refused"],
  ]
  for (const [label, fio, want] of table) assert.deepEqual(await gr("/any", fio), want, label)
  assert.deepEqual(await gr("/any", fake(RUN_OK, "/top\n/top/.git\n")), { top: "/top", gitDir: "/top/.git" }, "control needle: a well-formed answer is read")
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

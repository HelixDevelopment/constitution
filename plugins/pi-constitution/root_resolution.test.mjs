#!/usr/bin/env node
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh,
//   recognised by scripts/validation/git_env_class_census.py): an exported GIT_DIR can
//   never redirect this suite's `git init` into a foreign repository. GIT_CONFIG* too.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// Root resolution contract test (SPEC.md section 5.3).
//
// Every row of root_resolution_table.mjs is judged three ways:
//   1. ORACLE SELF-CHECK: git itself (rev-parse --show-toplevel under
//      GIT_CEILING_DIRECTORIES, and `git config -f .gitmodules`) decides the anchor and
//      the registration; composed by the contract, the result must equal the hand
//      expectation. A disagreement means the table or the contract is wrong.
//   2. SHIPPED: the detection region extracted verbatim from pi-constitution.ts must
//      give the hand expectation (state and root).
//   3. HOME INVARIANCE: the shipped result is identical under every HOME value
//      (unset, "", "/", "/nonexistent", the sandbox home, the row base, the cwd's
//      parent). HOME is not an input of the contract.
// The suite is hermetic: HOME, TMPDIR and GIT_CEILING_DIRECTORIES are pinned to the
// sandbox before any fixture exists; a meta row re-runs the suite with the parent HOME
// unset, empty, and with TMPDIR inside a git repository, and requires identical rows.
// Run: node plugins/pi-constitution/root_resolution.test.mjs
import assert from "node:assert/strict"
import { execFile, execFileSync, spawn, spawnSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = process.env.PI_CONSTITUTION_SRC || path.join(HERE, "pi-constitution.ts")
const IS_CHILD = process.env.PI_CONSTITUTION_TEST_CHILD === "1"

// ---- hermetic environment (T3): pin before any fixture ---------------------------
const TMP_BASE = fs.realpathSync(fs.mkdtempSync(path.join(process.env.PI_CONSTITUTION_TEST_TMP || os.tmpdir(), "pi-constitution-rootres-")))
const SANDBOX_HOME = path.join(TMP_BASE, "home")
fs.mkdirSync(SANDBOX_HOME)
fs.mkdirSync(path.join(TMP_BASE, "tmp"))
process.env.HOME = SANDBOX_HOME
process.env.TMPDIR = path.join(TMP_BASE, "tmp")
process.env.GIT_CEILING_DIRECTORIES = path.dirname(TMP_BASE)
process.on("exit", () => {
  try {
    // restore permissions of any chmod-000 fixture so the sandbox can be removed
    for (const f of chmodded) fs.chmodSync(f, 0o644)
    // §11.4.287(C)(3): delete only the sandbox this test created (a mkdtemp child named for it)
    if (path.basename(TMP_BASE).startsWith("pi-constitution-rootres-")) fs.rmSync(TMP_BASE, { recursive: true, force: true })
  } catch {}
})
const chmodded = []

const { ROWS } = await import("./root_resolution_table.mjs")

// ---- shipped predicate (extracted verbatim) ---------------------------------------
const BEGIN = "// >>> pi-constitution:detection BEGIN"
const END = "// <<< pi-constitution:detection END"
function loadPredicate() {
  const source = fs.readFileSync(SHIPPED, "utf8")
  const s = source.indexOf(BEGIN)
  const e = source.indexOf(END)
  assert.ok(s >= 0 && e > s, `detection markers missing from ${SHIPPED}`)
  const region = source.slice(s + BEGIN.length, e)
  assert.ok(region.length > 1500, `extracted region suspiciously small: ${region.length}`)
  for (const needle of ["function findDetectRoot", "function detectConstitution", '"missing"']) assert.ok(region.includes(needle), `control needle missing: ${needle}`)
  return new Function(`${region}\nreturn { detectConstitution, findDetectRoot }`)()
}

// The SHIPPED io adapter (constitutionIo, outside the detection region), cut from the shipped
// source and type-stripped by node, as detect.test.mjs does (review r7 R7-3/R7-4: a suite's own
// spawnSync mirror of the adapter hid adapter defects). Every row's git runs through it. A
// node without module.stripTypeScriptTypes cannot load it: the suite stops BLIND (exit 2).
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
  return new Function("execFile", "spawn", "readFileSync", "realpathSync", "statSync", `${body}\nreturn constitutionIo()`)(execFile, spawn, fs.readFileSync, fs.realpathSync, fs.statSync)
}
const SHIPPED_IO = await loadShippedIo()

function realIo() {
  return {
    fileExists: async (p) => { try { return fs.statSync(p).isFile() } catch { return false } },
    // git runs through the SHIPPED adapter (loadShippedIo above). One test seam:
    // GIT_TEST_ASSUME_DIFFERENT_OWNER stands in for a repository owned by another user (the
    // suite cannot chown), so it is passed through the shipped scrub.
    runGit: (argv, env, ...rest) => {
      const e = { ...env }
      if (process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER !== undefined) e.GIT_TEST_ASSUME_DIFFERENT_OWNER = process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER
      return SHIPPED_IO.runGit(argv, e, ...rest)
    },
    environ: async () => ({ ...process.env }),
    countMatchedLines: async (p, needle) => {
      try { return fs.readFileSync(p, "utf8").split("\n").filter((l) => l.includes(needle)).length } catch { return 0 }
    },
    readText: async (p) => { try { return fs.readFileSync(p, "utf8") } catch { return null } },
    // realpath(3), as the shipped adapter (detect.test.mjs k15): `..` after a symlink is taken on the target
    realPath: async (p) => { try { return fs.realpathSync.native(p) } catch { return null } },
    envValue: async (name) => process.env[name],
  }
}

// withEnv: set (or delete, value === undefined) variables for the duration of fn;
// a variable that was unset is restored as unset, never as the string "undefined".
async function withEnv(vars, fn) {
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

// ---- oracle: root_resolution_oracle.mjs (git decides anchor, registration and ownership) ----
const { oracle, gitEnv, oracleInSubmoduleSlot } = await import("./root_resolution_oracle.mjs")
const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]
const exists = (p) => { try { fs.lstatSync(p); return true } catch { return false } }

// ---- runner -----------------------------------------------------------------------
const results = []
async function record(name, fn) {
  try {
    const note = await fn()
    const skip = typeof note === "string" && note.startsWith("SKIP")
    results.push({ name, ok: true, skip })
    console.log(`${skip ? "SKIP" : "PASS"} ${name}${note ? ` :: ${note}` : ""}`)
  } catch (err) {
    results.push({ name, ok: false })
    console.log(`FAIL ${name} :: ${err.message ?? err}`)
  }
}

const { detectConstitution, findDetectRoot } = loadPredicate()
const io = realIo()
const W = path.join(TMP_BASE, "w")
fs.mkdirSync(W)

// control needle (§11.4.273): no .git between the fixtures and the ceiling, so a row
// can never borrow an anchor from the machine the suite runs on.
await record("C0/control: no .git entry between the sandbox and the ceiling", async () => {
  for (let d = W; d !== path.dirname(TMP_BASE); d = path.dirname(d)) assert.ok(!exists(path.join(d, ".git")), `unexpected .git at ${d}`)
  return `ceiling=${process.env.GIT_CEILING_DIRECTORIES}`
})

const stateOf = (kind, root) => (kind === "submodule" ? `submodule:${root}/submodules/constitution` : kind === "legacy" ? `legacy:${root}/constitution` : kind)
const built = []
for (const row of ROWS) {
  const B = path.join(W, row.id)
  fs.mkdirSync(B)
  const { cwd, env = {} } = row.build(B)
  if (fs.existsSync(path.join(B, ".gitmodules")) && (fs.statSync(path.join(B, ".gitmodules")).mode & 0o777) === 0) chmodded.push(path.join(B, ".gitmodules"))
  const expRoot = path.join(B, row.expect.root)
  built.push({ row, B, cwd, env, expRoot, expState: stateOf(row.expect.kind, expRoot) })
}

for (const t of built) {
  const { row, cwd, env, expRoot, expState } = t
  await record(`${row.id}/oracle: ${row.why}`, async () =>
    withEnv(env, async () => {
      const o = oracle(cwd)
      if (row.oracle === "git-refuses") {
        assert.ok(o.refused, `row declares git-refuses but git decided: ${JSON.stringify(o)}`)
        return `git refuses (${o.refused.split("\n")[0]}); expectation from the Pi rule: ${row.refuses}`
      }
      assert.ok(!o.refused, `git refused: ${o.refused}`)
      if (row.divergence) {
        // A declared SAFE divergence (SPEC 5.3.3): git says bound, the contract says
        // missing. Only that direction may ever be declared; a false bound never is.
        assert.equal(row.expect.kind, "missing", "a declared divergence must be a false missing, never a false bound")
        // git's result is either a bound one, or missing at ANOTHER root (the Pi anchor is not
        // git's anchor: class pi-anchor-not-git-anchor). Never the same result: that is no divergence.
        assert.ok(row.divergence.kind !== "missing" || row.divergence.root !== row.expect.root, "a declared divergence must differ from the expectation")
        assert.equal(o.root, path.join(t.B, row.divergence.root), `oracle root ${o.root} != declared ${row.divergence.root}`)
        assert.equal(o.kind, row.divergence.kind, `oracle kind ${o.kind} != declared ${row.divergence.kind}`)
        return `SAFE-DIVERGENCE ${row.divergence.class}: git ${o.kind}@${path.relative(t.B, o.root) || "."}, contract missing`
      }
      assert.equal(o.root, expRoot, `oracle root ${o.root} != table ${expRoot}`)
      assert.equal(o.kind, row.expect.kind, `oracle kind ${o.kind} != table ${row.expect.kind}`)
      return `${o.kind}@${path.relative(t.B, o.root) || "."}`
    }),
  )
  await record(`${row.id}/shipped: ${row.why}`, async () =>
    withEnv(env, async () => {
      const d = await detectConstitution(cwd, io)
      assert.equal(d.root, expRoot, `root ${d.root} != ${expRoot}`)
      assert.equal(d.state, expState, `state ${d.state} != ${expState}`)
      assert.equal(await findDetectRoot(cwd, io), expRoot, "findDetectRoot disagrees with detectConstitution.root")
      return `${row.expect.kind}@${row.expect.root}`
    }),
  )
}

// F1 without an anchor (git cannot decide containment here: with no repository it sees
// no work tree at all, so this case is judged against the hand expectation only).
await record("F1b/no-anchor: a constitution/ symlink to an outside directory is not owned; a real vendored copy is", async () => {
  const B = path.join(W, "F1b")
  writeTriadLocal(path.join(W, "F1b-ext"))
  fs.mkdirSync(B)
  fs.symlinkSync(path.join(W, "F1b-ext"), path.join(B, "constitution"))
  const d = await detectConstitution(B, io)
  assert.equal(d.state, "missing", `symlinked outside binding counted: ${d.state}`)
  const C = path.join(W, "F1b-real")
  writeTriadLocal(path.join(C, "constitution"))
  const e = await detectConstitution(C, io)
  assert.equal(e.state, `legacy:${C}/constitution`, `real vendored copy lost: ${e.state}`)
  return "symlink -> missing, real copy -> legacy"
})
function writeTriadLocal(dir) {
  fs.mkdirSync(dir, { recursive: true })
  for (const f of TRIAD) fs.writeFileSync(path.join(dir, f), `# ${f}\n`)
}

// T5: HOME invariance. HOME is not an input: every row gives the same result under
// every HOME value, including HOME values that sit between the cwd and the root.
await record("T5/home-invariance: every row identical under 7 HOME values", async () => {
  let n = 0
  for (const t of built) {
    const homes = [undefined, "", "/", "/nonexistent-home-for-test", SANDBOX_HOME, t.B, path.dirname(t.cwd)]
    for (const h of homes) {
      const got = await withEnv({ ...t.env, HOME: h }, async () => {
        const d = await detectConstitution(t.cwd, io)
        return `${d.state}|${d.root}`
      })
      assert.equal(got, `${t.expState}|${t.expRoot}`, `${t.row.id} under HOME=${JSON.stringify(h)}: ${got}`)
      n++
    }
  }
  return `${n} (row x HOME) evaluations identical`
})

// Out-of-scope inputs (one defensive guard each, SPEC 5.3.1): never a throw.
await record("O1/out-of-scope: non-string, relative and Symbol cwd return without a walk and without throwing", async () => {
  for (const v of [undefined, null, 0, 42, true, {}, [], () => 1, 10n, Symbol("s")]) {
    assert.equal(await findDetectRoot(v, io), v)
    const d = await detectConstitution(v, io)
    assert.equal(d.state, "missing", `cwd ${String(v)}`)
  }
  for (const v of ["", "relative/dir", "./x"]) {
    assert.equal(await findDetectRoot(v, io), v)
    assert.equal((await detectConstitution(v, io)).state, "missing")
  }
  // Non-strings whose [0] IS "/" (own mutant C14 survived without these): the typeof guard, not
  // the leading-slash check, must reject them; findDetectRoot returns them unchanged, never walks.
  for (const v of [["/"], { 0: "/", length: 1 }, new String("/")]) {
    assert.equal(await findDetectRoot(v, io), v, "non-string with [0] === '/' must be returned unchanged")
  }
  return "10 non-string kinds + 3 non-absolute strings + 3 non-strings indexing as '/'"
})

// G3 (operator decision 2026-12-08): the cwd is resolved by realpath(3), which also removes //, .
// and ..; with no symlink on the path the result equals the lexical normalisation asserted here.
await record("O2/out-of-scope: an unnormalised absolute cwd is normalised before the walk (realpath, G3)", async () => {
  const t = built.find((x) => x.row.id === "R04")
  const messy = `${t.cwd}//./../a/`
  assert.equal(await findDetectRoot(messy, io), t.expRoot)
  const u = built.find((x) => x.row.id === "R19")
  assert.equal(await findDetectRoot(`${u.cwd}/./`, io), u.cwd, "no-anchor fallback must return the NORMALISED cwd")
  return "R04 and R19 cwd with //, ., .., trailing /"
})

// TI-C (review r6/r7): the oracle's slot question has a closed answer set. git's `add --dry-run`
// says "is in submodule '<slot>'" (true), or adds, ignores or skips the path (false); every other
// answer (an index git cannot read, a repository git refuses, git not started) is no answer, and
// the oracle must throw instead of reading it as "no slot" (that read is a false owned).
await record("O3/oracle-slot-closed: the oracle's slot question reads git's answer or throws, never a default (TI-C)", async () => {
  const LINK = "0123456789abcdef0123456789abcdef01234567"
  const g = (dir, args) => execFileSync("git", ["-C", dir, ...args], { stdio: ["ignore", "pipe", "pipe"], env: gitEnv() })
  const repo = (name) => { const d = path.join(W, "O3", name); fs.mkdirSync(d, { recursive: true }); g(d, ["init", "-q"]); return d }
  const file = (d, rel) => { fs.mkdirSync(path.join(d, rel), { recursive: true }); fs.writeFileSync(path.join(d, rel, "Constitution.md"), "x\n") }
  const cases = []
  // slot answers (true)
  let d = repo("at"); g(d, ["update-index", "--add", "--cacheinfo", `160000,${LINK},constitution`]); cases.push(["gitlink at the binding", d, "constitution", true])
  d = repo("above"); g(d, ["update-index", "--add", "--cacheinfo", `160000,${LINK},a`]); cases.push(["gitlink above the binding", d, "a/constitution", true])
  d = repo("ignored-slot"); g(d, ["update-index", "--add", "--cacheinfo", `160000,${LINK},constitution`]); fs.writeFileSync(path.join(d, ".gitignore"), "constitution\n"); cases.push(["gitlink at an ignored path", d, "constitution", true])
  // no-slot answers (false)
  d = repo("new"); file(d, "constitution"); cases.push(["untracked file", d, "constitution", false])
  d = repo("tracked"); file(d, "constitution"); g(d, ["add", "constitution/Constitution.md"]); cases.push(["tracked file", d, "constitution", false])
  d = repo("absent"); cases.push(["file absent (no slot)", d, "constitution", false])
  d = repo("ignored"); file(d, "constitution"); fs.writeFileSync(path.join(d, ".gitignore"), "constitution\n"); cases.push(["ignored file", d, "constitution", false])
  d = repo("sparse"); file(d, "constitution"); file(d, "keep"); g(d, ["add", "."]); g(d, ["-c", "user.name=t", "-c", "user.email=t@t.invalid", "commit", "-qm", "i"]); g(d, ["sparse-checkout", "set", "keep"]); file(d, "constitution")
  cases.push(["file outside the sparse-checkout cone", d, "constitution", false])
  // a sparse INDEX: the directory outside the cone is one `040000 ... deep/` entry, and git prints
  // advice lines ("hint: The sparse index is expanding ...") before its answer (probe_hint.txt)
  d = repo("sparse-index"); file(d, "deep/constitution"); file(d, "keep"); g(d, ["add", "."]); g(d, ["-c", "user.name=t", "-c", "user.email=t@t.invalid", "commit", "-qm", "i"]); g(d, ["sparse-checkout", "init", "--cone", "--sparse-index"]); g(d, ["sparse-checkout", "set", "keep"])
  assert.ok(/^040000 [0-9a-f]+ 0\tdeep\/$/m.test(g(d, ["ls-files", "--sparse", "--stage"]).toString()), "control needle: the sparse index holds deep/ as one tree entry")
  file(d, "deep/constitution")
  cases.push(["file outside a sparse-index cone (advice lines first)", d, "deep/constitution", false])
  // no answer (throws)
  d = repo("corrupt"); file(d, "constitution"); g(d, ["add", "constitution/Constitution.md"]); fs.writeFileSync(path.join(d, ".git", "index"), "garbage"); cases.push(["index git cannot read", d, "constitution", "throw"])
  const nr = path.join(W, "O3", "norepo"); fs.mkdirSync(nr, { recursive: true }); file(nr, "constitution")
  const out = []
  for (const [label, dir, rel, want] of cases) {
    let got
    try { got = oracleInSubmoduleSlot(dir, rel) } catch { got = "throw" }
    out.push(`${label}=${got}`)
    assert.equal(got, want, `${label}: oracle read ${got}, git's answer is ${want}`)
  }
  // a repository git refuses (dubious ownership seam) and a directory with no repository: no answer
  for (const [label, dir, env] of [["dubious ownership", path.join(W, "O3", "tracked"), { GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" }], ["no repository", nr, {}]]) {
    const got = await withEnv(env, async () => { try { return oracleInSubmoduleSlot(dir, "constitution") } catch { return "throw" } })
    out.push(`${label}=${got}`)
    assert.equal(got, "throw", `${label}: oracle read ${got}, git gave no answer`)
  }
  // Gate-logic row (unit-class, §11.4.289(C)(2)): an exit 1 OUTSIDE the two closed messages must
  // throw, never read as "no slot". No real git answer of that shape is known (probed with git
  // 2.53.0: an unreadable directory exits 0, an unreadable file 128, a path beyond a symlink 128),
  // so a PATH wrapper stands in for the one `add` call; every other git call runs the real git.
  const realGit = execFileSync("sh", ["-c", "command -v git"], { encoding: "utf8", env: gitEnv() }).trim()
  assert.ok(realGit.startsWith("/"), `control needle: the real git resolves to an absolute path (${realGit})`)
  const wdir = path.join(W, "O3", "wrap")
  const mark = path.join(wdir, "ran")
  fs.mkdirSync(wdir, { recursive: true })
  fs.writeFileSync(path.join(wdir, "git"), `#!/bin/sh\nfor a in "$@"; do if [ "$a" = add ]; then : > "${mark}"; echo "error: an answer outside the closed set" >&2; exit 1; fi; done\nexec "${realGit}" "$@"\n`, { mode: 0o755 })
  const other = await withEnv({ PATH: `${wdir}:${process.env.PATH}` }, async () => { try { return oracleInSubmoduleSlot(path.join(W, "O3", "tracked"), "constitution") } catch { return "throw" } })
  assert.ok(fs.existsSync(mark), "control needle: the wrapper answered the add call")
  out.push(`exit 1 outside the closed set=${other}`)
  assert.equal(other, "throw", `exit 1 outside the closed set: oracle read ${other}, git gave no answer it knows`)
  return out.join(", ")
})

// T3 meta: the suite result does not depend on the parent environment.
if (!IS_CHILD) {
  await record("T3/hermetic: identical rows under parent HOME unset, HOME empty, TMPDIR inside a git repo", async () => {
    const gitParent = path.join(TMP_BASE, "parent-repo")
    fs.mkdirSync(path.join(gitParent, "t"), { recursive: true })
    execFileSync("git", ["init", "-q", gitParent], { stdio: "ignore", env: gitEnv() })
    const mine = results.map((r) => `${r.ok ? (r.skip ? "SKIP" : "PASS") : "FAIL"} ${r.name}`).filter((l) => !l.includes(" T3/"))
    const base = { ...process.env, PI_CONSTITUTION_TEST_CHILD: "1", PI_CONSTITUTION_SRC: SHIPPED }
    delete base.PI_CONSTITUTION_TEST_TMP
    const variants = [
      ["HOME unset", (() => { const e = { ...base }; delete e.HOME; return e })()],
      ["HOME empty", { ...base, HOME: "" }],
      ["TMPDIR in git repo", { ...base, TMPDIR: path.join(gitParent, "t"), PI_CONSTITUTION_TEST_TMP: path.join(gitParent, "t") }],
    ]
    for (const [label, env] of variants) {
      const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url)], { env, encoding: "utf8" })
      const lines = (r.stdout || "").split("\n").filter((l) => /^(PASS|SKIP|FAIL) /.test(l)).map((l) => l.replace(/ :: .*$/, ""))
      assert.equal(r.status, 0, `${label}: child exit ${r.status}\n${(r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL")).join("\n")}`)
      assert.deepEqual(lines, mine.map((l) => l.replace(/ :: .*$/, "")), `${label}: child rows differ`)
    }
    return `${variants.length} child runs, ${mine.length} rows each, identical`
  })
}

const passed = results.filter((r) => r.ok && !r.skip).length
const skipped = results.filter((r) => r.skip).length
const failed = results.filter((r) => !r.ok).length
console.log(`\n${passed} passed, ${skipped} skipped, ${failed} failed (${results.length} total)`)
if (results.length < ROWS.length * 2) {
  console.log("FAIL control: fewer results than rows (instrument blind)")
  process.exit(1)
}
process.exit(failed === 0 ? 0 : 1)

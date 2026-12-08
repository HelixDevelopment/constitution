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
import { execFileSync, spawnSync } from "node:child_process"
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
    fs.rmSync(TMP_BASE, { recursive: true, force: true })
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

function realIo() {
  return {
    fileExists: async (p) => { try { return fs.statSync(p).isFile() } catch { return false } },
    pathExists: async (p) => { try { fs.lstatSync(p); return true } catch { return false } },
    gitToplevel: async (root) => {
      const r = spawnSync("git", ["-C", root, "rev-parse", "--show-toplevel"], { encoding: "utf8", env: { ...process.env, GIT_CONFIG_NOSYSTEM: "1" } })
      const out = (r.stdout || "").trim()
      return r.status === 0 && out !== "" ? out : null
    },
    samePath: async (a, b) => {
      const real = (p) => { try { return fs.realpathSync(p) } catch { return p } }
      return real(a) === real(b)
    },
    countMatchedLines: async (p, needle) => {
      try { return fs.readFileSync(p, "utf8").split("\n").filter((l) => l.includes(needle)).length } catch { return 0 }
    },
    readText: async (p) => { try { return fs.readFileSync(p, "utf8") } catch { return null } },
    realPath: async (p) => { try { return fs.realpathSync(p) } catch { return null } },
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

// ---- oracle (git decides anchor, registration and whether a binding is its own repository; fs decides triad presence) ----
const TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]
const hasTriad = (d) => TRIAD.every((f) => { try { return fs.statSync(path.join(d, f)).isFile() } catch { return false } })
const exists = (p) => { try { fs.lstatSync(p); return true } catch { return false } }
function gitEnv() { return { ...process.env, GIT_CONFIG_NOSYSTEM: "1" } }
function oracleAnchor(cwd) {
  const r = spawnSync("git", ["rev-parse", "--show-toplevel"], { cwd, encoding: "utf8", env: gitEnv() })
  if (r.status === 0) return { anchor: r.stdout.trim() }
  if (/not a git repository \(or any/.test(r.stderr || "")) return { anchor: null }
  return { refused: (r.stderr || "").trim() }
}
function oracleRegistered(G, rel) {
  const r = spawnSync("git", ["config", "-f", path.join(G, ".gitmodules"), "--null", "--get-regexp", "^submodule\\..*\\.path$"], { encoding: "utf8", env: gitEnv() })
  if (r.status !== 0) return false
  for (const rec of (r.stdout || "").split("\0")) {
    const nl = rec.indexOf("\n")
    if (nl < 0) continue
    if (rec.slice(nl + 1).replace(/\/+$/, "") === rel) return true
  }
  return false
}
// Ownership without re-implementing the shipped rule (F3, review r1): git itself says
// whether a binding directory is a repository of its own. `git rev-parse
// --show-toplevel` run INSIDE the binding (git resolves the physical cwd, so a symlink
// is followed) answers one of:
//   - the binding itself                      -> a nested repository: owned only when
//                                                git config of G/.gitmodules registers it;
//   - G                                       -> part of G's work tree: owned (vendored);
//   - anything else, or no repository at all  -> not in G's work tree: not owned.
// With no anchor G, a binding is owned only when git finds no repository from it.
// Honest limits: a dangling .git FILE at the binding makes git refuse with
// "not a git repository: <gitdir>"; that answer is read as "a nested repository" (no row
// builds it); the `submodules` exemption and the layout order in oracleOwnedKind are
// contract rules git does not decide and stay hand-written here.
function gitTop(dir) {
  const r = spawnSync("git", ["rev-parse", "--show-toplevel"], { cwd: dir, encoding: "utf8", env: gitEnv() })
  if (r.status === 0) return { top: r.stdout.trim() }
  if (/not a git repository \(or any/.test(r.stderr || "")) return { top: null }
  return { nested: true }
}
function oracleOwned(binding, G) {
  const t = gitTop(binding)
  const own = t.nested === true || t.top === fs.realpathSync(binding)
  if (G === null) return !own && t.top === null
  if (own) return oracleRegistered(G, path.relative(G, binding))
  return t.top === G
}

function oracleOwnedKind(P, G) {
  for (const [rel, kind] of [["submodules/constitution", "submodule"], ["constitution", "legacy"]]) {
    if (kind === "legacy" && path.basename(P) === "submodules") continue
    const b = path.join(P, rel)
    if (hasTriad(b) && oracleOwned(b, G)) return kind
  }
  return null
}
function oracle(cwd) {
  const a = oracleAnchor(cwd)
  if (a.refused) return { refused: a.refused }
  const G = a.anchor
  if (G !== null) {
    for (let p = cwd; ; p = path.dirname(p)) {
      const k = oracleOwnedKind(p, G)
      if (k) return { kind: k, root: p }
      if (p === G) break
    }
  }
  const root = G === null ? cwd : G
  const k = oracleOwnedKind(root, G)
  if (k) return { kind: k, root }
  const rawBinding = hasTriad(path.join(root, "submodules/constitution")) || hasTriad(path.join(root, "constitution"))
  const corpus = exists(path.join(root, "constitution_index.yaml"))
  if (hasTriad(root) && G === root && corpus && !rawBinding) return { kind: "self", root }
  return { kind: "missing", root }
}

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

await record("O2/out-of-scope: an unnormalised absolute cwd is normalised lexically before the walk", async () => {
  const t = built.find((x) => x.row.id === "R04")
  const messy = `${t.cwd}//./../a/`
  assert.equal(await findDetectRoot(messy, io), t.expRoot)
  const u = built.find((x) => x.row.id === "R19")
  assert.equal(await findDetectRoot(`${u.cwd}/./`, io), u.cwd, "no-anchor fallback must return the NORMALISED cwd")
  return "R04 and R19 cwd with //, ., .., trailing /"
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

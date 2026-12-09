#!/usr/bin/env node
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh,
//   recognised by scripts/validation/git_env_class_census.py). GIT_CONFIG* too.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// DIFFERENTIAL test of the root resolution contract (SPEC.md section 5.3.3) against git
// itself (review r2 round 3; widened in review r3 round 4, structural: the class "the
// code's idea of which repository holds a path, and of what that repository registers,
// differs from git's facts"). Three generated corpora, each with a seeded fuzz part:
//   A1. CONFIG LEXER: .gitmodules texts; the submodule.*.path values the shipped config
//       reader (detectConfigEntries) yields must EQUAL, in order and byte for byte, the
//       values `git config -f <file> --get-regexp` returns, and the shipped reader must
//       reject exactly the files git rejects.
//   A2. REGISTRATION SEMANTICS: .gitmodules texts in a repository whose index holds a
//       gitlink at every candidate path; for each candidate the shipped map
//       (detectSubmodulePathMap) must map it exactly when git's submodule code does
//       (`git submodule--helper status -- :(literal)<path>` exits 0).
//   B.  LAYOUTS: filesystem layouts (anchor x binder x layout x binding kind x wrapper);
//       the shipped detectConstitution must equal the git oracle
//       (root_resolution_oracle.mjs). Every layout is also resolved from a RELATIVE cwd,
//       which must report missing with the root unchanged (SPEC 5.3.1, review r3 F6).
// Every disagreement is classified:
//   FALSE-BOUND / FALSE-REGISTRATION / FALSE-MAPPED : the shipped code binds (or maps)
//       where git does not. ALWAYS a failure: the class this test closes.
//   FALSE-MISSING : the shipped code says missing (or not mapped) where git binds (maps).
//       A failure unless the case is in a DECLARED safe class of SPEC 5.3.3 (DECLARED).
//   REJECT-MISMATCH / OTHER : any other disagreement. Always a failure.
// A layout git REFUSES to decide (it will not use a .git it meets, an implicit bare
// repository, dubious ownership) must be reported missing by the shipped code.
// Run: node plugins/pi-constitution/root_resolution_differential.test.mjs
import assert from "node:assert/strict"
import { execFile, spawn, spawnSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = process.env.PI_CONSTITUTION_SRC || path.join(HERE, "pi-constitution.ts")

// ---- hermetic environment: pin before any fixture ---------------------------------
const TMP_BASE = fs.realpathSync(fs.mkdtempSync(path.join(process.env.PI_CONSTITUTION_TEST_TMP || os.tmpdir(), "pi-constitution-diff-")))
fs.mkdirSync(path.join(TMP_BASE, "home"))
fs.mkdirSync(path.join(TMP_BASE, "tmp"))
process.env.HOME = path.join(TMP_BASE, "home")
process.env.TMPDIR = path.join(TMP_BASE, "tmp")
process.env.GIT_CEILING_DIRECTORIES = path.dirname(TMP_BASE)
// §11.4.287(C)(3): delete only the sandbox this test created (a mkdtemp child named for it)
process.on("exit", () => { if (path.basename(TMP_BASE).startsWith("pi-constitution-diff-")) try { fs.rmSync(TMP_BASE, { recursive: true, force: true }) } catch {} })

const { gitConfigPaths, oracle, oracleMapped } = await import("./root_resolution_oracle.mjs")
const { writeTriad, repo, bare, checkout, register, gitlinkOnly, fixtureGit, INVALID_GIT } = await import("./root_resolution_table.mjs")

// Declared SAFE classes (SPEC 5.3.3): the shipped code says missing where git binds or maps.
const DECLARED = {
  "pi-anchor-not-git-anchor": "the anchor is Pi's (nearest .git entry of any content); where that entry is one git skips (an empty or HEAD-less .git directory, a .git symlink to a non-repository), Pi's anchor is no git repository root and nothing below it is owned",
  "no-anchor-containment": "with no anchor git sees no work tree; the contract owns a vendored binding only inside its binder directory",
  "stricter-accepted-values": "the shipped reader accepts fewer shallow / fetchRecurseSubmodules spellings than git (no hex, octal, sign or k/m/g unit integers); a file using one registers nothing",
}

// ---- shipped predicate (extracted verbatim) ---------------------------------------
const BEGIN = "// >>> pi-constitution:detection BEGIN"
const END = "// <<< pi-constitution:detection END"
const source = fs.readFileSync(SHIPPED, "utf8")
const region = source.slice(source.indexOf(BEGIN) + BEGIN.length, source.indexOf(END))
assert.ok(source.indexOf(BEGIN) >= 0 && region.length > 1500, `detection region missing from ${SHIPPED}`)
assert.ok(region.includes("function detectConstitution"), "control needle missing: function detectConstitution")
// The config reader and the registration map are looked up by name; when the shipped
// region lacks one, every case that needs it FAILs as ABSENT (so a RED run is counted).
const NEW_API = ["detectConfigEntries", "detectSubmodulePathMap"]
const { detectConstitution, detectConfigEntries, detectSubmodulePathMap } = new Function(`${region}\nreturn { detectConstitution, ${NEW_API.map((n) => `${n}: typeof ${n} === "function" ? ${n} : null`).join(", ")} }`)()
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
const io = {
  fileExists: async (p) => { try { return fs.statSync(p).isFile() } catch { return false } },
  countMatchedLines: async () => 0,
  readText: async (p) => { try { return fs.readFileSync(p, "utf8") } catch { return null } },
  // realpath(3), as the shipped adapter (detect.test.mjs k15): `..` after a symlink is taken on the target
  realPath: async (p) => { try { return fs.realpathSync.native(p) } catch { return null } },
  envValue: async (name) => process.env[name],
  // git runs through the SHIPPED adapter (loadShippedIo above). GIT_TEST_ASSUME_DIFFERENT_OWNER
  // is the test seam that stands in for a repository owned by another user (the suite cannot
  // chown); the shipped environment scrub drops every GIT_* variable but the discovery ones,
  // so it is put back.
  runGit: (argv, env, ...rest) => {
    const e = { ...env }
    if (process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER !== undefined) e.GIT_TEST_ASSUME_DIFFERENT_OWNER = process.env.GIT_TEST_ASSUME_DIFFERENT_OWNER
    return SHIPPED_IO.runGit(argv, e, ...rest)
  },
  environ: async () => ({ ...process.env }),
}

let failed = 0
const fail = (line) => { failed++; console.log(`FAIL ${line}`) }

// Seeded xorshift32: the fuzz parts are deterministic (same seed, same corpus, same verdicts).
function xorshift(seed) {
  let x = seed >>> 0 || 1
  return () => { x ^= x << 13; x >>>= 0; x ^= x >>> 17; x ^= x << 5; x >>>= 0; return x }
}
const rnd = xorshift(0x5eed2026)
const pick = (arr) => arr[rnd() % arr.length]

// ---- A1. config lexer differential -------------------------------------------------
const HEADERS = ['[submodule "c"]', "[submodule.c]", '[SubModule "c"]', "[submodule]", '[ submodule "c"]', '[submodule "c" ]', '[submodule  "c"]', '[submodule\t"c"]', '[submodule "c\\"q"]', '[submodule "c"', '[submodule"c"]', '[sub module "c"]', "[]", "[core]", '[submodule "c"] # x', "[SUBMODULE.C]", "[submodule.]", '[ "c"]', '[submodule "a\\\\b"]', '[submodule "x]"]', "[submodule.a.b]", '[submodule "c"]path = V']
// round 4 atoms (NUL, control and non-ASCII characters, ./ and - values, dotted-form syntax
// error): crossed with a few partners only, so the run time stays bounded
const HEADERS4 = ['[submodule "c\0x"]', '[submodule "a.path\0x"]', "[submodule.a_b]", '[submodule "a/.."]', '[submodule ""]', '[submodule "c\x1f"]', '[submodule "\u00a0c"]', '[submodule\v"c"]', '[submodule\f"c"]']
const KEYLINES = ["\tpath = V", "path=V", "\tPATH = V", "\tPath\t=\tV", "  path = V  ", "\tpath V", "\tpa th = V", "\tpath", "\tpath = V # c", "\tpath = V ; c", "\t-path = V", "\tpath-x = V", "\t1path = V", "\tpath\\\n= V", "\tpath =V\\", "\t#path = V"]
const KEYLINES4 = ["\tpa\0th = V", "\tpath\v= V", "\vpath = V", "\fpath = V", "\u00a0path = V", "\tpath =\vV", "\tpath = V\v"]
const VALUES = ["constitution", '"constitution"', '"consti"tution', '"constitution"x', '"constitution" x', '"constitution" ; c', '"constitution', "consti\\\ntution", "constitution\\", "constitution/", "const\\tution", "cons\\qtitution", '"con;st"', 'con"st"itution', "a  b", "a\t\tb", '"a  b"', '\\"constitution\\"', '"x\\"y"', "constitution\r", "", '""', "con#st", '"#"', "a\\\\b", "nl\\nx", "bs\\bx", '"in\\\nside"']
const VALUES4 = ["\x1fconstitution", "\vconstitution", "\fconstitution", "./constitution", "-constitution", "\u00a0constitution", "consti\0tution", "constitution\0", "\0", "a/../constitution", "constitution\v", "con stitution", '"\0"']
const EXTRAS = ["", "\turl = x\n", "!!garbage\n", "# comment\n", "[core]\n\tbare = false\n", "path = top\n"]
const texts = []
for (const h of HEADERS) for (const v of VALUES) texts.push(`${h.replace("V", v)}${h.includes("V") ? "" : `\n\tpath = ${v}`}\n`)
for (const k of KEYLINES) for (const v of VALUES) texts.push(`[submodule "c"]\n${k.replace("V", v)}\n`)
for (const h of HEADERS) for (const k of KEYLINES) texts.push(`${h.replace("V", "constitution")}\n${k.replace("V", "constitution")}\n`)
for (const e of EXTRAS) for (const v of VALUES) for (const crlf of [false, true]) for (const bom of [false, true]) {
  let t = `${bom ? "﻿" : ""}${e}[submodule "c"]\n\tpath = ${v}\n${e}`
  if (crlf) t = t.replace(/\n/g, "\r\n")
  texts.push(t)
}
for (const h of HEADERS4) for (const v of ["constitution", '"constitution"', "a  b"]) texts.push(`${h}\n\tpath = ${v}\n`)
for (const k of KEYLINES4) for (const v of ["constitution", '"constitution"', "a  b", "x;y"]) texts.push(`[submodule "c"]\n${k.replace("V", v)}\n`)
for (const v of VALUES4) for (const pre of ['[submodule "c"]\n\tpath = ', '[submodule.c]\n\tpath=', '[submodule "c"]\n\tPath\t=\t', '[submodule "c"]\n\tpath = "', "\uFEFF[submodule \"c\"]\r\n\tpath = "]) texts.push(`${pre}${v}${pre.endsWith('"') ? '"' : ""}\n`)
// Poison composition (round 3, class "a rejection git applies to the whole file"): each
// construct shares its file with a VALID registration, before and after it.
const VALID = '[submodule "ok"]\n\tpath = other/constitution\n'
const POISON = [
  ...[...HEADERS, ...HEADERS4].map((h) => h.replace("V", "constitution")),
  ...[...KEYLINES, ...KEYLINES4].map((k) => `[submodule "c"]\n${k.replace("V", "constitution")}`),
  ...[...VALUES, ...VALUES4].map((v) => `[submodule "c"]\n\tpath = ${v}`),
]
for (const p of POISON) {
  texts.push(`${p}\n${VALID}`)
  texts.push(`${VALID}${p}\n`)
}
// Seeded fuzz: random line mixes of the atoms above and raw noise characters.
const NOISE = ["\0", "\v", "\f", "\x1f", "\u00a0", "\\", '"', "\r", "\n", "[", "]", "=", ";", "#", ".", " ", "\t", "-", "/", "a", "Z", "0"]
function fuzzA1() {
  let t = rnd() % 4 !== 0 ? '[submodule "c"]\n' : ""
  for (let i = 1 + (rnd() % 4); i > 0; i--) {
    const r = rnd() % 20
    const val = () => (rnd() % 2 ? pick(VALUES) : pick(VALUES4))
    if (r < 10) t += `\tpath = ${val()}`
    else if (r < 13) t += pick([...KEYLINES, ...KEYLINES4]).replace("V", val())
    else if (r < 15) t += pick([...HEADERS, ...HEADERS4]).replace("V", val())
    else if (r < 17) t += "\turl = x"
    else for (let k = 1 + (rnd() % 6); k > 0; k--) t += pick(NOISE)
    if (rnd() % 8 !== 0) t += "\n"
  }
  return t
}
const A1_FUZZ = 500
const fuzzTexts = Array.from({ length: A1_FUZZ }, fuzzA1)

const PATH_KEY = /^submodule\.[\s\S]*\.path$/
const seqEq = (a, b) => a.length === b.length && a.every((v, i) => v === b[i])
const pf = path.join(TMP_BASE, "parser.gitmodules")
function judgeA1(label, t, stat) {
  stat.cases++
  fs.writeFileSync(pf, t)
  const g = gitConfigPaths(pf)
  const gitRejected = g.status !== 0 && g.status !== 1
  if (gitRejected) stat.gitRejected++
  else if (g.values.length > 0) stat.valued++
  if (detectConfigEntries === null) { fail(`${label}/ABSENT detectConfigEntries is not in the shipped region :: ${JSON.stringify(t)}`); return }
  const entries = detectConfigEntries(t)
  if ((entries === null) !== gitRejected) { fail(`${label}/REJECT-MISMATCH ${JSON.stringify(t)} :: shipped ${entries === null ? "rejects" : "accepts"}, git rc ${g.status}`); return }
  const shipVals = entries === null ? [] : entries.filter((e) => PATH_KEY.test(e.key) && e.value !== null).map((e) => e.value)
  if (seqEq(shipVals, g.values)) { stat.agree++; return }
  const extra = shipVals.some((v) => !g.values.includes(v))
  fail(`${label}/${extra ? "FALSE-REGISTRATION" : "FALSE-MISSING"} ${JSON.stringify(t)} :: shipped ${JSON.stringify(shipVals)} git ${JSON.stringify(g.values)} (rc ${g.status})`)
}
const a1 = { cases: 0, agree: 0, gitRejected: 0, valued: 0 }
for (const t of texts) judgeA1("A1", t, a1)
const a1f = { cases: 0, agree: 0, gitRejected: 0, valued: 0 }
for (const t of fuzzTexts) judgeA1("A1F", t, a1f)
console.log(`A1/lexer: ${a1.cases} generated cases, ${a1.agree} agree (git rejected ${a1.gitRejected}, valued ${a1.valued}); fuzz ${a1f.cases} cases, ${a1f.agree} agree (git rejected ${a1f.gitRejected}, valued ${a1f.valued})`)
// control needles (§11.4.273): each corpus must see both outcomes
assert.ok(a1.gitRejected > 100 && a1.valued > 100, `A1 corpus blind: rejected ${a1.gitRejected}, valued ${a1.valued} of ${a1.cases}`)
assert.ok(a1f.gitRejected > 100 && a1f.valued > 100, `A1 fuzz blind: rejected ${a1f.gitRejected}, valued ${a1f.valued} of ${a1f.cases}`)

// ---- A2. registration semantics differential ---------------------------------------
const GA = path.join(TMP_BASE, "a2")
repo(GA)
const CANDS = ["constitution", "other", "a/b"]
for (const p of CANDS) gitlinkOnly(GA, p)
const NV = null // a valueless key ("\tkey" with no "=")
const at = (s, stricter = false) => ({ s, stricter })
const A2_NAMES = ["c", "d", "C", "a/b", "x.y", "a..b", ".", "-n", "n m", "\u00a0c", "../evil", "a/..", "a\\..\\b", "..", "", "c\0x", "a.path\0x"]
const A2_ITEMS = {
  path: [at("constitution"), at("other"), at("a/b"), at("constitution/"), at("./constitution"), at("-constitution"), at("\vconstitution"), at(""), at(NV), at("consti\0tution"), at("constitution\0x"), at("a//b"), at("/constitution")],
  url: [at("x"), at(NV), at("-x"), at("")],
  branch: [at("main"), at(NV), at("")],
  ignore: [at("all"), at("none"), at("zz"), at(NV)],
  update: [at("none"), at("checkout"), at("rebase"), at("merge"), at("Checkout"), at("zz"), at(""), at("!cmd"), at(NV)],
  shallow: [at("true"), at("No"), at("ON"), at("1"), at("0"), at("999999999"), at(""), at(NV), at("zz"), at("1 2"), at("08"), at("2147483648"), at("0x1", true), at("1k", true), at("+1", true), at("-1", true), at("007", true), at("1234567890", true)],
  fetchRecurseSubmodules: [at("true"), at("off"), at("on-demand"), at("On-Demand"), at("zz"), at("1"), at(NV), at(""), at("0x1", true), at("-2", true)],
  foo: [at("bar"), at(NV)],
}
const header = (n) => `[submodule "${n.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"]\n`
const line = (k, a) => (a.s === NV ? `\t${k}\n` : `\t${k} = ${a.s}\n`)
const a2texts = [] // [text, stricter]
for (const n of A2_NAMES) a2texts.push([`${header(n)}\tpath = constitution\n\turl = x\n`, false])
for (const [k, atoms] of Object.entries(A2_ITEMS)) for (const a of atoms) {
  if (k === "path") { a2texts.push([`${header("c")}\turl = x\n${line(k, a)}`, a.stricter]); continue }
  a2texts.push([`${header("c")}\tpath = constitution\n\turl = x\n${line(k, a)}`, a.stricter])
  a2texts.push([`${header("c")}\tpath = constitution\n\turl = x\n${header("d")}${line(k, a)}`, a.stricter]) // a value anywhere
  a2texts.push([`${header("c")}\tpath = constitution\n\turl = x\n${header("../e")}${line(k, a)}`, false]) // under an ignored name
}
for (const t of [
  `${header("c")}\tpath = constitution\n\tpath = other\n`, `${header("c")}\tpath = other\n\tpath = constitution\n`,
  `${header("a")}\tpath = constitution\n${header("b")}\tpath = constitution\n\tpath = other\n`, `${header("a")}\tpath = constitution\n${header("b")}\tpath = other\n\tpath = constitution\n`,
  `${header("a")}\tpath = constitution\n${header("b")}\tpath = constitution\n${header("a")}\tpath = other\n`,
  `${header("c")}\tpath = constitution\n\tpath = -x\n`, `${header("a.path\0x")}\tupdate = constitution\n`, `${header("a.path\0x")}\turl = other\n${header("b")}\tpath = constitution\n`,
  `[submodule.c]\n\tpath = constitution\n`, `[submodule.C]\n\tpath = constitution\n`, `[submodule.x.y]\n\tpath = a/b\n`, `${header("c")}\tPath = constitution\n`,
]) a2texts.push([t, false])
function fuzzA2() {
  let t = ""
  let stricter = false
  for (let s = 1 + (rnd() % 3); s > 0; s--) {
    t += header(rnd() % 3 === 0 ? pick(A2_NAMES) : pick(["c", "d", "e"]))
    for (let l = 1 + (rnd() % 4); l > 0; l--) {
      const k = rnd() % 3 === 0 ? pick(Object.keys(A2_ITEMS)) : "path"
      const a = pick(A2_ITEMS[k])
      if (a.stricter) stricter = true
      t += line(k, a)
    }
  }
  return [t, stricter]
}
const A2_FUZZ = 250
const a2fuzz = Array.from({ length: A2_FUZZ }, fuzzA2)
function judgeA2(label, t, stricter, stat) {
  stat.cases++
  fs.writeFileSync(path.join(GA, ".gitmodules"), t)
  if (detectSubmodulePathMap === null) { fail(`${label}/ABSENT detectSubmodulePathMap is not in the shipped region :: ${JSON.stringify(t)}`); return }
  const map = detectSubmodulePathMap(t)
  for (const p of CANDS) {
    stat.checks++
    const g = oracleMapped(GA, p)
    if (g) stat.mapped++
    const s = map !== null && map.has(p)
    if (s === g) { stat.agree++; continue }
    if (s) { fail(`${label}/FALSE-MAPPED ${p} ${JSON.stringify(t)}`); continue }
    if (map === null && stricter) { stat.declared++; console.log(`SAFE ${label} ${p} :: stricter-accepted-values :: ${JSON.stringify(t)}`); continue }
    fail(`${label}/FALSE-MISSING ${p} ${JSON.stringify(t)} (shipped map ${map === null ? "null" : JSON.stringify([...map.keys()])})`)
  }
}
const a2 = { cases: 0, checks: 0, agree: 0, mapped: 0, declared: 0 }
for (const [t, s] of a2texts) judgeA2("A2", t, s, a2)
const a2f = { cases: 0, checks: 0, agree: 0, mapped: 0, declared: 0 }
for (const [t, s] of a2fuzz) judgeA2("A2F", t, s, a2f)
console.log(`A2/semantics: ${a2.cases} generated texts, ${a2.checks} path checks, ${a2.agree} agree, git maps ${a2.mapped}, declared safe ${a2.declared}; fuzz ${a2f.cases} texts, ${a2f.checks} checks, ${a2f.agree} agree, git maps ${a2f.mapped}, declared safe ${a2f.declared}`)
if (detectSubmodulePathMap !== null) {
  assert.ok(a2.mapped > 30 && a2.checks - a2.mapped > 30, `A2 corpus blind: git maps ${a2.mapped}/${a2.checks}`)
  assert.ok(a2f.mapped > 30 && a2f.checks - a2f.mapped > 30, `A2 fuzz blind: git maps ${a2f.mapped}/${a2f.checks}`)
}

// ---- B. layout differential --------------------------------------------------------
const W = path.join(TMP_BASE, "w")
fs.mkdirSync(W)
const lexists = (p) => { try { fs.lstatSync(p); return true } catch { return false } }
const realOrNull = (p) => { try { return fs.realpathSync(p) } catch { return null } }
const FORMS = Object.keys(INVALID_GIT)
// review r5: tab-gitlink (NEW-B, p1: a gitlink only at "<rel>/x<TAB><rel>"), uninit-slot and
// gitlink-below (NEW-C, p9: a gitlink at the binding with nothing checked out, or below it),
// gitfile-to-anchor / dotgit-symlink-to-anchor (NEW-C: the binding's .git names the anchor's
// own git directory; only under an absorbed anchor, see ABSORBED_KINDS).
const KINDS = ["vendored", "own-registered", "own-registered-nogitlink", "own-registered-badname", "own-registered-nulname", "own-unregistered", "own-bare", "own-core-worktree", "sym-inside", "sym-outside", "sym-gitdir", "sym-bare", "sym-registered", "sym-unregistered-repo", "sym-registered-lexical", "triad-dir-member", "self-canon", "tab-gitlink", "uninit-slot", "gitlink-below"]
const NEEDS_REPO = new Set(["own-registered", "own-registered-nogitlink", "own-registered-badname", "own-registered-nulname", "own-core-worktree", "sym-gitdir", "sym-registered", "sym-registered-lexical", "tab-gitlink", "uninit-slot", "gitlink-below", "gitfile-to-anchor", "dotgit-symlink-to-anchor"])
// kinds that write a gitlink at or below the binding: git cannot hold one inside another
// gitlink, so they never go below a registered or uninitialised submodules/ slot
const GITLINK_KINDS = new Set(["tab-gitlink", "uninit-slot", "gitlink-below", "gitfile-to-anchor", "dotgit-symlink-to-anchor"])
// absorbed anchor (review r5 NEW-C): the anchor's .git is a gitfile to a git directory whose
// core.worktree names the anchor, as `git submodule absorbgitdirs` leaves a checkout. The
// checkout() helper writes into <anchor>/.git/modules, so only these kinds are built there.
const ABSORBED_KINDS = ["vendored", "tab-gitlink", "uninit-slot", "gitlink-below", "gitfile-to-anchor", "dotgit-symlink-to-anchor"]
const ABSORBED_ONLY = new Set(["gitfile-to-anchor", "dotgit-symlink-to-anchor"])
const isRepoAnchor = (a) => a === "repo" || a === "absorbed"
// cwd-* wrappers spell the cwd through a symlink (G3, operator decision 2026-12-08: the walk
// starts at the physical cwd): an alias of the anchor, a link from a directory outside any
// repository, and `..` after a link (taken on the link's target, as chdir takes it).
// submodules-uninit (review r5 NEW-C, p9b): submodules/ is a gitlink + mapping with nothing
// checked out (D9 with the holder not initialised).
const CORE_WRAPPERS = ["none", "submodules-repo", "submodules-registered", "submodules-uninit", "submodules-bare", "ceiling-at-anchor", "cwd-via-anchor-symlink", "cwd-link-from-outside", "cwd-dotdot-after-link", "binder-symlink", "binder-bare", "dubious", "env-gitdir"]
const POSITIONS = ["binding", "cwd", "binder", "submodules"]

function buildLayout(B, { anchor, nested, layout, kind, wrapper }) {
  const scratch = `${B}-s`
  fs.mkdirSync(scratch, { recursive: true })
  if (anchor === "repo") repo(B)
  else fs.mkdirSync(B, { recursive: true })
  if (anchor === "absorbed") {
    fixtureGit(["init", "-q", "--separate-git-dir", `${B}-gd`, B])
    fixtureGit(["--git-dir", `${B}-gd`, "config", "core.worktree", B])
  }
  const binderRel = nested ? "app" : ""
  if (wrapper === "binder-symlink") { fs.mkdirSync(path.join(B, "realapp")); fs.symlinkSync("realapp", path.join(B, "app")) }
  if (wrapper === "binder-bare") bare(path.join(B, "app"))
  const binder = path.join(B, binderRel)
  fs.mkdirSync(path.join(binder, "src"), { recursive: true })
  const rel = layout === "submodule" ? "submodules/constitution" : "constitution"
  const fromB = path.join(binderRel, rel)
  // git keeps index paths physical: a binder reached through a symlink registers its target
  const physFromB = path.join(wrapper === "binder-symlink" ? "realapp" : binderRel, rel)
  const binding = path.join(B, fromB)
  if (wrapper === "submodules-repo") repo(path.join(binder, "submodules"))
  if (wrapper === "submodules-bare") bare(path.join(binder, "submodules"))
  const regs = []
  if (wrapper === "submodules-registered") { checkout(B, path.join(binderRel, "submodules"), "wrap"); regs.push(path.join(binderRel, "submodules")) }
  if (wrapper === "submodules-uninit") { gitlinkOnly(B, path.join(binderRel, "submodules")); regs.push(path.join(binderRel, "submodules")) }
  fs.mkdirSync(path.dirname(binding), { recursive: true })
  const target = (dir) => fs.symlinkSync(dir, binding)
  // git cannot hold a gitlink inside another gitlink: below a registered submodules/ slot
  const gitlink = wrapper !== "submodules-registered" && wrapper !== "submodules-uninit"
  const anchorGitDir = () => fixtureGit(["-C", B, "rev-parse", "--absolute-git-dir"]).trim()
  switch (kind) {
    case "vendored": writeTriad(binding, { index: false }); break
    case "own-registered": checkout(B, physFromB, "own", { gitlink }); writeTriad(binding, { index: false }); regs.push(physFromB); break
    case "own-registered-nogitlink": checkout(B, physFromB, "own", { gitlink: false }); writeTriad(binding, { index: false }); regs.push(physFromB); break
    case "own-registered-badname": checkout(B, physFromB, "own", { gitlink }); writeTriad(binding, { index: false }); regs.push({ raw: `[submodule "a/../own"]\n\tpath = ${physFromB}\n\turl = x\n` }); break
    case "own-registered-nulname": checkout(B, physFromB, "own", { gitlink }); writeTriad(binding, { index: false }); regs.push({ raw: `[submodule "own\0x"]\n\tpath = ${physFromB}\n\turl = x\n` }); break
    case "own-unregistered": repo(binding); writeTriad(binding, { index: false }); break
    case "own-bare": bare(binding); writeTriad(binding, { index: false }); break
    case "own-core-worktree": checkout(B, physFromB, "own", { gitlink }); writeTriad(binding, { index: false }); regs.push(physFromB); break
    case "sym-inside": writeTriad(path.join(B, "shared/canon"), { index: false }); target(path.join(B, "shared/canon")); break
    case "sym-outside": writeTriad(`${B}-ext`, { index: false }); target(`${B}-ext`); break
    case "sym-gitdir": writeTriad(path.join(B, ".git/canon-copy"), { index: false }); target(path.join(B, ".git/canon-copy")); break
    case "sym-bare": bare(path.join(B, "mirror.git")); writeTriad(path.join(B, "mirror.git/canon"), { index: false }); target(path.join(B, "mirror.git/canon")); break
    case "sym-registered": checkout(B, "vendor/canon", "vc"); writeTriad(path.join(B, "vendor/canon"), { index: false }); regs.push("vendor/canon"); target(path.join(B, "vendor/canon")); break
    case "sym-unregistered-repo": repo(path.join(B, "vendor/canon")); writeTriad(path.join(B, "vendor/canon"), { index: false }); target(path.join(B, "vendor/canon")); break
    case "sym-registered-lexical": checkout(B, "vendor/canon", "vc"); writeTriad(path.join(B, "vendor/canon"), { index: false }); regs.push(fromB); target(path.join(B, "vendor/canon")); break
    case "triad-dir-member": fs.mkdirSync(path.join(binding, "CLAUDE.md"), { recursive: true }); fs.writeFileSync(path.join(binding, "Constitution.md"), "x\n"); fs.writeFileSync(path.join(binding, "AGENTS.md"), "x\n"); break
    case "self-canon": writeTriad(B, { index: true }); break
    case "tab-gitlink": repo(binding); writeTriad(binding, { index: false }); gitlinkOnly(B, `${physFromB}/x\t${physFromB}`); regs.push({ raw: `[submodule "c"]\n\tpath = ${physFromB}\n\turl = x\n[submodule "d"]\n\tpath = "${physFromB}/x\\t${physFromB}"\n\turl = y\n` }); break
    case "uninit-slot": writeTriad(binding, { index: false }); gitlinkOnly(B, physFromB); regs.push(physFromB); break
    case "gitlink-below": writeTriad(binding, { index: false }); gitlinkOnly(B, path.join(physFromB, "inner")); regs.push(path.join(physFromB, "inner")); break
    case "gitfile-to-anchor": writeTriad(binding, { index: false }); fs.writeFileSync(path.join(binding, ".git"), `gitdir: ${anchorGitDir()}\n`); gitlinkOnly(B, physFromB); regs.push(physFromB); break
    case "dotgit-symlink-to-anchor": writeTriad(binding, { index: false }); fs.symlinkSync(anchorGitDir(), path.join(binding, ".git")); gitlinkOnly(B, physFromB); regs.push(physFromB); break
  }
  if (regs.length > 0) register(B, regs)
  if (kind === "own-core-worktree") fixtureGit(["-C", binding, "config", "core.worktree", B])
  const m = /^(binding|cwd|binder|submodules)-invalid-(.+)$/.exec(wrapper)
  if (m) {
    const spot = m[1] === "binding" ? realOrNull(binding) : m[1] === "cwd" ? path.join(binder, "src") : m[1] === "binder" ? binder : path.join(binder, "submodules")
    if (spot === null || lexists(path.join(spot, ".git"))) return null // the form cannot be placed there: no such case
    INVALID_GIT[m[2]].make(spot, scratch)
  }
  if (anchor.startsWith("invalid-")) INVALID_GIT[anchor.slice(8)].make(B, scratch)
  const env = {}
  if (wrapper === "ceiling-at-anchor") env.GIT_CEILING_DIRECTORIES = B
  if (wrapper === "dubious") env.GIT_TEST_ASSUME_DIFFERENT_OWNER = "1"
  if (wrapper === "env-gitdir") { repo(`${B}-other`); Object.assign(env, { GIT_DIR: `${B}-other/.git`, GIT_WORK_TREE: `${B}-other`, GIT_INDEX_FILE: `${B}-other/.git/index` }) }
  let cwd = anchor === "none" ? binder : path.join(binder, "src")
  if (wrapper === "cwd-via-anchor-symlink") { fs.symlinkSync(B, `${B}-alias`); cwd = path.join(`${B}-alias`, path.relative(B, cwd)) }
  if (wrapper === "cwd-link-from-outside") { fs.mkdirSync(`${B}-out`); fs.symlinkSync(cwd, `${B}-out/in`); cwd = `${B}-out/in` }
  if (wrapper === "cwd-dotdot-after-link") { fs.mkdirSync(path.join(cwd, "deep")); fs.mkdirSync(`${B}-out`); fs.symlinkSync(path.join(cwd, "deep"), `${B}-out/dl`); cwd = `${B}-out/dl/..` }
  return { cwd, env }
}

function declaredClass(c) {
  const skips = (form) => INVALID_GIT[form].git === "skips" && form !== "danglingSymlink" // Pi does not count a dangling symlink either
  const m = /^(cwd|binder)-invalid-(.+)$/.exec(c.wrapper)
  if (m && skips(m[2])) return "pi-anchor-not-git-anchor"
  if (c.anchor.startsWith("invalid-") && skips(c.anchor.slice(8))) return "pi-anchor-not-git-anchor"
  if (c.anchor === "none" && c.kind === "sym-outside") return "no-anchor-containment"
  return null
}

// The case list. Full products where they are small; seeded draws of (nested, layout)
// where a full product would multiply the run time (each case builds real repositories).
const cases = []
const fits = (c) => {
  if (!isRepoAnchor(c.anchor) && NEEDS_REPO.has(c.kind)) return false
  if (c.anchor === "absorbed" && (!ABSORBED_KINDS.includes(c.kind) || c.wrapper !== "none")) return false
  if (c.anchor !== "absorbed" && ABSORBED_ONLY.has(c.kind)) return false
  if (GITLINK_KINDS.has(c.kind) && (c.wrapper === "submodules-registered" || c.wrapper === "submodules-uninit")) return false
  if (c.layout === "legacy" && /^submodules-/.test(c.wrapper)) return false
  if (!c.nested && /^binder-/.test(c.wrapper)) return false
  if (c.kind === "self-canon" && (c.layout === "submodule" || /^(submodules|binding)-/.test(c.wrapper))) return false
  return true
}
const draw = (c) => { for (let i = 0; i < 16; i++) { const d = { ...c, nested: rnd() % 2 === 1, layout: rnd() % 2 ? "submodule" : "legacy" }; if (fits(d)) return d } return null }
// core: every kind with every structural wrapper (wrapper none: every nested x layout)
for (const kind of KINDS) for (const wrapper of CORE_WRAPPERS) {
  if (wrapper === "none") { for (const nested of [false, true]) for (const layout of ["submodule", "legacy"]) cases.push({ anchor: "repo", nested, layout, kind, wrapper }) }
  else { const d = draw({ anchor: "repo", kind, wrapper }); if (d) cases.push(d) }
}
// invalid .git forms at the binding, the cwd, the binder and the submodules/ directory
for (const kind of ["vendored", "own-registered", "own-unregistered", "sym-inside", "self-canon"]) for (const pos of POSITIONS) for (const form of FORMS) {
  const d = draw({ anchor: "repo", kind, wrapper: `${pos}-invalid-${form}` })
  if (d) cases.push(d)
}
// absorbed anchor (review r5 NEW-C): every absorbed kind, every nested x layout
for (const kind of ABSORBED_KINDS) for (const nested of [false, true]) for (const layout of ["submodule", "legacy"]) cases.push({ anchor: "absorbed", nested, layout, kind, wrapper: "none" })
// no anchor repository: none, or an invalid .git at the anchor position (git skips or refuses it)
for (const anchor of ["none", ...FORMS.map((f) => `invalid-${f}`)]) for (const kind of ["vendored", "own-unregistered", "own-bare", "sym-inside", "sym-outside", "triad-dir-member", "self-canon"]) for (const layout of ["submodule", "legacy"]) {
  const c = { anchor, nested: false, layout, kind, wrapper: "none" }
  if (fits(c)) cases.push(c)
}

const lstat = { cases: 0, agree: 0, declared: {}, bound: 0, refused: 0, relative: 0, viaLink: 0, viaLinkBound: 0, r5: {}, r5Bound: 0 }
let n = 0
for (const c of cases) {
  if (!fits(c)) continue
  const id = `${c.anchor}-${c.nested ? "app" : "top"}-${c.layout}-${c.kind}-${c.wrapper}`
  const B = path.join(W, `L${++n}`)
  const built = buildLayout(B, c)
  if (built === null) continue
  const { cwd, env } = built
  const saved = {}
  for (const k of Object.keys(env)) { saved[k] = process.env[k]; process.env[k] = env[k] }
  let o, d, dRel
  const relCwd = path.relative(process.cwd(), cwd)
  try {
    o = oracle(cwd)
    d = await detectConstitution(cwd, io)
    dRel = await detectConstitution(relCwd, io)
  } finally {
    for (const k of Object.keys(env)) { if (saved[k] === undefined) delete process.env[k]; else process.env[k] = saved[k] }
  }
  lstat.cases++
  // review r5 axes: count the executed cases per new kind / wrapper / anchor (blindness check below)
  for (const k of [GITLINK_KINDS.has(c.kind) ? c.kind : null, c.wrapper === "submodules-uninit" ? c.wrapper : null, c.anchor === "absorbed" ? c.anchor : null]) if (k) lstat.r5[k] = (lstat.r5[k] || 0) + 1
  // relative cwd (out of scope, SPEC 5.3.1): never resolved against the process cwd
  lstat.relative++
  if (dRel.state !== "missing" || dRel.root !== relCwd) fail(`B/RELATIVE-CWD ${id} :: ${relCwd} -> ${dRel.state} @ ${dRel.root}`)
  const shippedKind = d.state === "missing" ? "missing" : d.state === "self" ? "self" : d.state.split(":")[0]
  const tag = `${shippedKind}@${path.relative(B, d.root) || "."} vs git ${o.refused ? "refused" : `${o.kind}@${path.relative(B, o.root) || "."}`}`
  if (/^cwd-/.test(c.wrapper)) { lstat.viaLink++; if (!o.refused && o.kind !== "missing") lstat.viaLinkBound++ }
  if (o.refused) {
    lstat.refused++
    if (shippedKind !== "missing") fail(`B/FALSE-BOUND (git refuses) ${id} :: ${tag}: ${o.refused.split("\n")[0]}`)
    continue
  }
  if (o.kind !== "missing") { lstat.bound++; if (GITLINK_KINDS.has(c.kind) || c.wrapper === "submodules-uninit" || c.anchor === "absorbed") lstat.r5Bound++ }
  if (shippedKind === o.kind && d.root === o.root) { lstat.agree++; continue }
  if (shippedKind !== "missing") { fail(`B/FALSE-BOUND ${id} :: ${tag}`); continue }
  const cls = declaredClass(c)
  if (cls === null) { fail(`B/${o.kind === "missing" ? "OTHER" : "FALSE-MISSING (undeclared)"} ${id} :: ${tag}`); continue }
  lstat.declared[cls] = (lstat.declared[cls] || 0) + 1
  console.log(`SAFE ${id} :: ${cls} :: ${tag}`)
}
console.log(`B/review-r5 axes: ${JSON.stringify(lstat.r5)}, ${lstat.r5Bound} bound by git`)
console.log(`B/layouts: ${lstat.cases} cases (${cases.length} generated), ${lstat.agree} agree, ${lstat.bound} bound by git, ${lstat.refused} refused by git, ${lstat.viaLink} cwd spelled through a link (${lstat.viaLinkBound} bound by git), ${lstat.relative} relative-cwd checks, declared safe ${JSON.stringify(lstat.declared)}`)
assert.ok(lstat.bound > 50 && lstat.bound < lstat.cases - 50, `layout corpus blind: git binds ${lstat.bound}/${lstat.cases}`)
assert.ok(lstat.refused > 10 && lstat.refused < lstat.cases / 2, `layout corpus blind to refusals: git refused ${lstat.refused}/${lstat.cases}`)
assert.ok(lstat.viaLinkBound > 10 && lstat.viaLinkBound < lstat.viaLink, `G3 corpus blind: ${lstat.viaLinkBound}/${lstat.viaLink} link-spelled cwds bound by git`)
// review r5: every new axis really ran, and the new kinds are not all one-sided (gitlink-below
// binds, the slot and tab kinds do not)
for (const k of [...GITLINK_KINDS, "submodules-uninit", "absorbed"]) assert.ok((lstat.r5[k] || 0) >= 4, `review r5 axis ${k} blind: ${lstat.r5[k] || 0} cases`)
assert.ok(lstat.r5Bound > 4 && lstat.r5Bound < Object.values(lstat.r5).reduce((x, y) => x + y, 0) - 4, `review r5 axes one-sided: git binds ${lstat.r5Bound}`)
for (const k of Object.keys(lstat.declared)) assert.ok(DECLARED[k], `undeclared class ${k}`)

const total = a1.cases + a1f.cases + a2.cases + a2f.cases + lstat.cases
console.log(`\n${failed === 0 ? "PASS" : "FAIL"} differential: lexer ${a1.cases}+${a1f.cases} + semantics ${a2.cases}+${a2f.cases} + layouts ${lstat.cases} = ${total} cases, ${failed} failed`)
process.exit(failed === 0 ? 0 : 1)

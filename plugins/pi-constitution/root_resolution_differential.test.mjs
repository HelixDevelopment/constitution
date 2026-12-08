#!/usr/bin/env node
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh,
//   recognised by scripts/validation/git_env_class_census.py). GIT_CONFIG* too.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
// DIFFERENTIAL test of the root resolution contract (SPEC.md section 5.3.3 item 5)
// against git itself (review r2, structural round 3). Two generated corpora:
//   A. PARSER: generated .gitmodules texts; the shipped parser's path values must
//      equal the values `git config -f <file> --get-regexp` returns (git rejects the
//      whole file on a syntax error, so no value counts then).
//   B. LAYOUTS: generated filesystem layouts (anchor x binder x layout x binding kind x
//      wrapper); the shipped detectConstitution must equal the git oracle
//      (root_resolution_oracle.mjs).
// Every disagreement is classified:
//   FALSE-BOUND / FALSE-REGISTRATION : the shipped code binds where git says it is not
//                                      owned (or registers a value git does not read).
//                                      ALWAYS a failure: the class this test closes.
//   FALSE-MISSING                    : the shipped code says missing where git binds.
//                                      A failure unless the case is in a DECLARED safe
//                                      class of SPEC 5.3.3 (DECLARED below).
//   OTHER                            : any other disagreement. Always a failure.
// Run: node plugins/pi-constitution/root_resolution_differential.test.mjs
import assert from "node:assert/strict"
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

const { gitConfigPaths, oracle } = await import("./root_resolution_oracle.mjs")
const { writeTriad, repo, checkout, register } = await import("./root_resolution_table.mjs")

// Declared SAFE classes (SPEC 5.3.3): the shipped code says missing where git binds.
const DECLARED = {
  "empty-git-dir-is-a-holder": "an empty (or any) .git directory counts as a repository boundary; git skips a .git directory it does not recognise",
  "no-anchor-containment": "with no anchor git sees no work tree; the contract owns a vendored binding only inside its binder directory",
}

// ---- shipped predicate (extracted verbatim) ---------------------------------------
const BEGIN = "// >>> pi-constitution:detection BEGIN"
const END = "// <<< pi-constitution:detection END"
const source = fs.readFileSync(SHIPPED, "utf8")
const region = source.slice(source.indexOf(BEGIN) + BEGIN.length, source.indexOf(END))
assert.ok(source.indexOf(BEGIN) >= 0 && region.length > 1500, `detection region missing from ${SHIPPED}`)
for (const needle of ["function detectGitmodulesPaths", "function detectConstitution"]) assert.ok(region.includes(needle), `control needle missing: ${needle}`)
const { detectConstitution, detectGitmodulesPaths } = new Function(`${region}\nreturn { detectConstitution, detectGitmodulesPaths }`)()
const io = {
  fileExists: async (p) => { try { return fs.statSync(p).isFile() } catch { return false } },
  pathExists: async (p) => { try { fs.lstatSync(p); return true } catch { return false } },
  gitToplevel: async () => null,
  samePath: async (a, b) => a === b,
  countMatchedLines: async () => 0,
  readText: async (p) => { try { return fs.readFileSync(p, "utf8") } catch { return null } },
  realPath: async (p) => { try { return fs.realpathSync(p) } catch { return null } },
  envValue: async (name) => process.env[name],
}

let failed = 0
const fail = (line) => { failed++; console.log(`FAIL ${line}`) }

// ---- A. parser differential --------------------------------------------------------
const HEADERS = ['[submodule "c"]', "[submodule.c]", '[SubModule "c"]', "[submodule]", '[ submodule "c"]', '[submodule "c" ]', '[submodule  "c"]', '[submodule\t"c"]', '[submodule "c\\"q"]', '[submodule "c"', '[submodule"c"]', '[sub module "c"]', "[]", "[core]", '[submodule "c"] # x', "[SUBMODULE.C]", "[submodule.]", '[ "c"]', '[submodule "a\\\\b"]', '[submodule "x]"]', "[submodule.a.b]", '[submodule "c"]path = V']
const KEYLINES = ["\tpath = V", "path=V", "\tPATH = V", "\tPath\t=\tV", "  path = V  ", "\tpath V", "\tpa th = V", "\tpath", "\tpath = V # c", "\tpath = V ; c", "\t-path = V", "\tpath-x = V", "\t1path = V", "\tpath\\\n= V", "\tpath =V\\", "\t#path = V"]
const VALUES = ["constitution", '"constitution"', '"consti"tution', '"constitution"x', '"constitution" x', '"constitution" ; c', '"constitution', "consti\\\ntution", "constitution\\", "constitution/", "const\\tution", "cons\\qtitution", '"con;st"', 'con"st"itution', "a  b", "a\t\tb", '"a  b"', '\\"constitution\\"', '"x\\"y"', "constitution\r", "", '""', "con#st", '"#"', "a\\\\b", "nl\\nx", "bs\\bx", '"in\\\nside"']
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
// Poison composition (round 3, class "a rejection git applies to the whole file"): every
// construct above, alone, yields no submodule path whether or not it is rejected, so a
// relaxed rejection rule is invisible there (mutant PX14 survived run 1 this way). Here
// each construct shares its file with a VALID registration, before and after it: when
// git rejects the construct it reports nothing at all, and the shipped parser must too.
const VALID = '[submodule "ok"]\n\tpath = other/constitution\n'
const POISON = [
  ...HEADERS.map((h) => h.replace("V", "constitution")),
  ...KEYLINES.map((k) => `[submodule "c"]\n${k.replace("V", "constitution")}`),
  ...VALUES.map((v) => `[submodule "c"]\n\tpath = ${v}`),
]
for (const p of POISON) {
  texts.push(`${p}\n${VALID}`)
  texts.push(`${VALID}${p}\n`)
}
const strip = (v) => v.replace(/\/+$/, "")
const pf = path.join(TMP_BASE, "parser.gitmodules")
const pstat = { cases: 0, agree: 0, gitRejected: 0 }
for (const t of texts) {
  pstat.cases++
  fs.writeFileSync(pf, t)
  const g = gitConfigPaths(pf)
  if (g.status !== 0 && g.status !== 1) pstat.gitRejected++
  const gitVals = g.values.map(strip)
  const got = detectGitmodulesPaths(t)
  const shipVals = (Array.isArray(got) ? got : []).map(strip)
  const extra = shipVals.filter((v) => !gitVals.includes(v))
  const lost = gitVals.filter((v) => !shipVals.includes(v))
  if (extra.length === 0 && lost.length === 0) { pstat.agree++; continue }
  if (extra.length > 0) fail(`A/FALSE-REGISTRATION ${JSON.stringify(t)} :: shipped ${JSON.stringify(shipVals)} git ${JSON.stringify(gitVals)} (rc ${g.status})`)
  else fail(`A/FALSE-MISSING ${JSON.stringify(t)} :: shipped ${JSON.stringify(shipVals)} git ${JSON.stringify(gitVals)} (rc ${g.status})`)
}
console.log(`A/parser: ${pstat.cases} cases, ${pstat.agree} agree, ${pstat.cases - pstat.agree} disagree (git rejected ${pstat.gitRejected} files)`)
// control needle (§11.4.273): the instrument must see both outcomes
assert.ok(pstat.gitRejected > 50 && pstat.gitRejected < pstat.cases - 50, `parser corpus blind: git rejected ${pstat.gitRejected}/${pstat.cases}`)

// ---- B. layout differential --------------------------------------------------------
const W = path.join(TMP_BASE, "w")
fs.mkdirSync(W)
const KINDS = ["vendored", "own-registered", "own-unregistered", "sym-inside", "sym-outside", "sym-gitdir", "sym-registered", "sym-unregistered-repo", "sym-registered-lexical", "triad-dir-member"]
const WRAPPERS = ["none", "submodules-repo", "submodules-registered", "binding-dangling-git-symlink", "binding-empty-git-dir", "binder-dangling-git-symlink", "ceiling-at-anchor"]
const ANCHOR_ONLY = new Set(["own-registered", "sym-gitdir", "sym-registered", "sym-registered-lexical", "submodules-registered", "ceiling-at-anchor", "binder-dangling-git-symlink"])

function buildLayout(B, { anchored, nested, layout, kind, wrapper }) {
  if (anchored) repo(B)
  else fs.mkdirSync(B, { recursive: true })
  const binderRel = nested ? "app" : ""
  const binder = path.join(B, binderRel)
  fs.mkdirSync(path.join(binder, "src"), { recursive: true })
  const rel = layout === "submodule" ? "submodules/constitution" : "constitution"
  const fromB = path.join(binderRel, rel)
  const binding = path.join(B, fromB)
  if (wrapper === "submodules-repo") repo(path.join(binder, "submodules"))
  const regs = []
  if (wrapper === "submodules-registered") { checkout(B, path.join(binderRel, "submodules"), "wrap"); regs.push(path.join(binderRel, "submodules")) }
  fs.mkdirSync(path.dirname(binding), { recursive: true })
  const target = (dir) => fs.symlinkSync(dir, binding)
  switch (kind) {
    case "vendored": writeTriad(binding, { index: false }); break
    case "own-registered": checkout(B, fromB, "own"); writeTriad(binding, { index: false }); regs.push(fromB); break
    case "own-unregistered": repo(binding); writeTriad(binding, { index: false }); break
    case "sym-inside": writeTriad(path.join(B, "shared/canon"), { index: false }); target(path.join(B, "shared/canon")); break
    case "sym-outside": writeTriad(`${B}-ext`, { index: false }); target(`${B}-ext`); break
    case "sym-gitdir": writeTriad(path.join(B, ".git/canon-copy"), { index: false }); target(path.join(B, ".git/canon-copy")); break
    case "sym-registered": checkout(B, "vendor/canon", "vc"); writeTriad(path.join(B, "vendor/canon"), { index: false }); regs.push("vendor/canon"); target(path.join(B, "vendor/canon")); break
    case "sym-unregistered-repo": repo(path.join(B, "vendor/canon")); writeTriad(path.join(B, "vendor/canon"), { index: false }); target(path.join(B, "vendor/canon")); break
    case "sym-registered-lexical": checkout(B, "vendor/canon", "vc"); writeTriad(path.join(B, "vendor/canon"), { index: false }); regs.push(fromB); target(path.join(B, "vendor/canon")); break
    case "triad-dir-member": fs.mkdirSync(path.join(binding, "CLAUDE.md"), { recursive: true }); fs.writeFileSync(path.join(binding, "Constitution.md"), "x\n"); fs.writeFileSync(path.join(binding, "AGENTS.md"), "x\n"); break
  }
  if (regs.length > 0) register(B, regs)
  const real = (() => { try { return fs.realpathSync(binding) } catch { return null } })()
  if (wrapper === "binding-dangling-git-symlink" && real && !fs.existsSync(path.join(real, ".git"))) fs.symlinkSync("/nonexistent-git-for-test", path.join(real, ".git"))
  if (wrapper === "binding-empty-git-dir" && real && !fs.existsSync(path.join(real, ".git"))) fs.mkdirSync(path.join(real, ".git"))
  if (wrapper === "binder-dangling-git-symlink") fs.symlinkSync("/nonexistent-git-for-test", path.join(binder, ".git"))
  const env = wrapper === "ceiling-at-anchor" ? { GIT_CEILING_DIRECTORIES: B } : {}
  return { cwd: anchored ? path.join(binder, "src") : binder, env }
}

function declaredClass(c, o, d) {
  if (c.wrapper === "binding-empty-git-dir") return "empty-git-dir-is-a-holder"
  if (!c.anchored && c.kind === "sym-outside") return "no-anchor-containment"
  return null
}

const lstat = { cases: 0, agree: 0, declared: {}, bound: 0 }
let n = 0
for (const anchored of [true, false]) for (const nested of anchored ? [false, true] : [false]) for (const layout of ["submodule", "legacy"]) for (const kind of KINDS) for (const wrapper of WRAPPERS) {
  if (!anchored && (ANCHOR_ONLY.has(kind) || ANCHOR_ONLY.has(wrapper))) continue
  if (layout === "legacy" && wrapper.startsWith("submodules-")) continue
  if (!nested && wrapper === "binder-dangling-git-symlink") continue
  const c = { anchored, nested, layout, kind, wrapper }
  const id = `${anchored ? "G" : "noG"}-${nested ? "app" : "top"}-${layout}-${kind}-${wrapper}`
  const B = path.join(W, `L${++n}`)
  const { cwd, env } = buildLayout(B, c)
  const saved = process.env.GIT_CEILING_DIRECTORIES
  if (env.GIT_CEILING_DIRECTORIES) process.env.GIT_CEILING_DIRECTORIES = env.GIT_CEILING_DIRECTORIES
  let o, d
  try { o = oracle(cwd); d = await detectConstitution(cwd, io) } finally { process.env.GIT_CEILING_DIRECTORIES = saved }
  lstat.cases++
  if (o.refused) { fail(`B/${id} :: git refused (${o.refused.split("\n")[0]}); a generated layout must be decidable`); continue }
  const shippedKind = d.state === "missing" ? "missing" : d.state === "self" ? "self" : d.state.split(":")[0]
  if (o.kind !== "missing") lstat.bound++
  const tag = `${shippedKind}@${path.relative(B, d.root) || "."} vs git ${o.kind}@${path.relative(B, o.root) || "."}`
  if (shippedKind === o.kind && d.root === o.root) { lstat.agree++; continue }
  if (shippedKind !== "missing") { fail(`B/FALSE-BOUND ${id} :: ${tag}`); continue }
  if (o.kind === "missing") { fail(`B/OTHER ${id} :: ${tag}`); continue }
  const cls = declaredClass(c, o, d)
  if (cls === null) { fail(`B/FALSE-MISSING (undeclared) ${id} :: ${tag}`); continue }
  lstat.declared[cls] = (lstat.declared[cls] || 0) + 1
  console.log(`SAFE ${id} :: ${cls} :: ${tag}`)
}
console.log(`B/layouts: ${lstat.cases} cases, ${lstat.agree} agree, ${lstat.bound} bound by git, declared safe ${JSON.stringify(lstat.declared)}`)
assert.ok(lstat.bound > 20 && lstat.bound < lstat.cases - 20, `layout corpus blind: git binds ${lstat.bound}/${lstat.cases}`)
for (const k of Object.keys(lstat.declared)) assert.ok(DECLARED[k], `undeclared class ${k}`)

console.log(`\n${failed === 0 ? "PASS" : "FAIL"} differential: parser ${pstat.cases} + layouts ${lstat.cases} = ${pstat.cases + lstat.cases} cases, ${failed} failed`)
process.exit(failed === 0 ? 0 : 1)

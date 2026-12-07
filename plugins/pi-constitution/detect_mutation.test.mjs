#!/usr/bin/env node
// Paired §1.1 mutation check for detect.test.mjs (F12, review 2026-12-07).
// For each mutation: apply ONE exact-string edit (must match exactly once, else
// the run ABORTS so a mutation that failed to apply can never read as "killed"
// or "survived") to a COPY of the shipped pi-constitution.ts, run detect.test.mjs
// against it via PI_CONSTITUTION_SRC, and require a non-zero exit. A control run
// of the unmutated copy must be green first. Exit 0 only when every mutation is
// killed. Run: node plugins/pi-constitution/detect_mutation.test.mjs
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];
// ^ canonical scrub line (list = CL_GIT_SCRUB_VARS; recognised by scripts/validation/git_env_class_census.py):
//   nothing this harness spawns can be redirected into a foreign repository by an exported GIT_DIR etc.
for (const _ge_k of Object.keys(process.env)) if (/^GIT_CONFIG/.test(_ge_k)) delete process.env[_ge_k]
import { spawnSync } from "node:child_process"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = path.join(HERE, "pi-constitution.ts")
const TEST = path.join(HERE, "detect.test.mjs")
const src = fs.readFileSync(SHIPPED, "utf8")
const work = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), "pi-constitution-mut-"))
const emptyHome = path.join(work, "home")
fs.mkdirSync(emptyHome)
process.on("exit", () => fs.rmSync(work, { recursive: true, force: true }))

// Each mutation is [name, [[from, to], ...]]; every edit must match exactly once.
const L = "`${p}/${DETECT_LEGACY_REL}`"
const MUTATIONS = [
  ["M1 depth cap off-by-one (loop 15 not 16)", [["i < DETECT_WALKUP_MAX_DEPTH;", "i < DETECT_WALKUP_MAX_DEPTH - 1;"]]],
  ["M1b depth cap 16 -> 4", [["const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 4"]]],
  ["M1c depth cap 16 -> 17", [["const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 17"]]],
  ["M2 HOME guard removed", [["    if (await isHome(p)) return origin\n", ""]]],
  ["M2b HOME guard lexical only (no real-path compare)", [["d === home || (await io.samePath(d, home))", "d === home"]]],
  ["M3 root/boundary returns p instead of start", [['if (p === "" || p === "/") return origin', 'if (p === "" || p === "/") return p']]],
  ["M4 triad-stop rule removed", [["    if (await detectHasTriadAt(p, io)) return p\n", ""]]],
  ["M5 own-.git stop removed", [["    if (ownGit) return p\n", ""]]],
  ["M6 walk starts at PARENT of start", [["let p = start.length > 1 ? detectNormalizePath(start) : start", "let p = (start.length > 1 ? detectNormalizePath(start) : start).replace(/\\/[^/]*$/, \"\")"]]],
  ["M7 HOME not normalised", [["detectNormalizePath(process.env.HOME)", "process.env.HOME"]]],
  ["M8 depth-exhaustion fallback returns p, not start", [["  }\n  return origin\n}\n\nasync function detectConstitution", "  }\n  return p\n}\n\nasync function detectConstitution"]]],
  ["M9 walk-up disabled", [["for (let i = 0; i < DETECT_WALKUP_MAX_DEPTH; i++) {", "for (let i = 0; i < 1; i++) {"]]],
  ["M10 binding check removed (F1)", [["    if (binds) {", "    if (false) {"]]],
  ["M10c legacy binding ignored in walk", [["(!underSubmodulesDir && (await detectHasTriadAt(" + L + ", io)))", "false"]]],
  ["M11 non-string cwd guard removed (F7)", [['  if (typeof start !== "string" || start === "") return start\n', ""]]],
  ["M12 submodules/ dir counts as legacy binder (R2-1b)", [["const underSubmodulesDir = /\\/submodules$/.test(p)", "const underSubmodulesDir = false"]]],
  ["M13 binder without .git adopted outside a git work tree (R2-1a)", [["      if (i === 0 || ownGit) return p\n", "      return p\n"]]],
  ["M14 ancestor scan ignores HOME bound (R2-1a)", [["        if (await isHome(q)) break\n", ""]]],
  ["M15 .git FILE does not stop the walk (R2-4)", [["const ownGit = await io.pathExists(`${p}/.git`)", "const ownGit = (await io.pathExists(`${p}/.git`)) && !(await io.fileExists(`${p}/.git`))"]]],
  ["M16 .. segments not collapsed (R2-3)", [["let p = start.length > 1 ? detectNormalizePath(start) : start", 'let p = start.length > 1 ? start.replace(/\\/+$/, "") : start']]],
  ["M17 HOME guard moved after the binding check (R2-5)", [["    if (await isHome(p)) return origin\n", ""], ["    if (ownGit) return p\n", "    if (await isHome(p)) return origin\n    if (ownGit) return p\n"]]],
  // --- reviewer-authored mutations of round 3 (N1..N9) ---
  ["N1 binder scan counts a .git AT HOME (dotfiles HOME qualifies ~/Projects)", [["        if (await isHome(q)) break\n        if (await io.pathExists(`${q}/.git`)) return p\n", "        if (await io.pathExists(`${q}/.git`)) return p\n        if (await isHome(q)) break\n"]]],
  ["N2 binder scan starts at the binder itself (off-by-one)", [["      let q = p.replace(/\\/[^/]*$/, \"\")\n", "      let q = p\n"]]],
  ["N3 binder scan ignores the depth cap", [["for (let k = i + 1; k < DETECT_WALKUP_MAX_DEPTH && q", "for (let k = i + 1; k < 1000 && q"]]],
  ["N4 '..' dropped without popping (normaliser bug)", [['    if (seg === "..") out.pop()\n', '    if (seg === "..") continue\n']]],
  ["N5 start-dir exemption removed (non-git binder AT cwd needs a .git ancestor)", [["      if (i === 0 || ownGit) return p\n", "      if (ownGit) return p\n"]]],
  ["N6 start not normalised when it has no '..'", [["let p = start.length > 1 ? detectNormalizePath(start) : start\n", 'let p = start.length > 1 ? (start.includes("..") ? detectNormalizePath(start) : start) : start\n']]],
  ["N7 binder scan off-by-one: k <= cap", [["for (let k = i + 1; k < DETECT_WALKUP_MAX_DEPTH && q", "for (let k = i + 1; k <= DETECT_WALKUP_MAX_DEPTH && q"]]],
  ["N8 submodules/ suppression also drops the submodule-layout probe", [["      (await detectHasTriadAt(`${p}/${DETECT_SUBMODULE_REL}`, io)) ||\n", "      (!underSubmodulesDir && (await detectHasTriadAt(`${p}/${DETECT_SUBMODULE_REL}`, io))) ||\n"]]],
  // --- reviewer-authored mutations of round 4 (C8, C13, C14 verbatim) + the R4-1 guard class ---
  // (C5, `!!home &&` -> `!home ||` in isHome, has no edit target any more: with no usable HOME findDetectRoot
  //  returns before isHome exists, so C5 would be EQUIVALENT by construction. Its defect class is pinned by G1-G4.)
  ["C8 depth-exhaustion fallback returns the RAW start", [["  }\n  return origin\n}\n\nasync function detectConstitution", "  }\n  return start\n}\n\nasync function detectConstitution"]]],
  ["C13 submodules anchor dropped (a dir NAMED *submodules is not a binder)", [["/\\/submodules$/.test(p)", "/submodules$/.test(p)"]]],
  ["C14 non-string guard narrowed to null/undefined", [['typeof start !== "string" || start === ""', 'start == null || start === ""']]],
  ["G1 no-usable-HOME guard removed (R4-1)", [['  if (!home || home === "/" || home[0] !== "/") return origin\n', ""]]],
  ["G2 no-usable-HOME guard only checks unset/empty", [['if (!home || home === "/" || home[0] !== "/") return origin', 'if (!home) return origin']]],
  ["G3 no-usable-HOME guard forgets HOME=/", [['if (!home || home === "/" || home[0] !== "/") return origin', 'if (!home || home[0] !== "/") return origin']]],
  ["G4 no-usable-HOME guard forgets a relative HOME", [['if (!home || home === "/" || home[0] !== "/") return origin', 'if (!home || home === "/") return origin']]],
  // (Reordering the binding / .git / triad checks at the SAME directory is EQUIVALENT: all return p. Omitted on purpose.)
]

function run(srcPath) {
  const r = spawnSync(process.execPath, [TEST], {
    env: { ...process.env, HOME: emptyHome, PI_CONSTITUTION_SRC: srcPath, PI_CONSTITUTION_TEST_CHILD: "1" /* j12 re-runs the suite itself; skipped here so mutants are not "killed" by a recursive failure */, TMPDIR: work },
    encoding: "utf8",
  })
  const failed = (r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL ")).map((l) => l.split(" ")[1])
  return { status: r.status, failed, tally: ((r.stdout || "").match(/\d+ passed, \d+ skipped, \d+ failed/) || ["?"])[0] }
}

const ctl = path.join(work, "control.ts")
fs.writeFileSync(ctl, src)
const c = run(ctl)
console.log(`CONTROL (unmutated copy): exit=${c.status} ${c.tally} failed=[${c.failed}]`)
if (c.status !== 0) {
  console.log("ABORT: control run is not green")
  process.exit(2)
}
let survivors = 0
let total = 0
for (const [name, edits] of MUTATIONS) {
  total++
  let mutated = src
  for (const [from, to] of edits) {
    const n = mutated.split(from).length - 1
    if (n !== 1) {
      console.log(`ABORT: mutation "${name}" matched ${n} times (need exactly 1)`)
      process.exit(2)
    }
    mutated = mutated.replace(from, () => to)
  }
  const f = path.join(work, "mut.ts")
  fs.writeFileSync(f, mutated)
  const r = run(f)
  const killed = r.status !== 0 && r.failed.length > 0
  if (!killed) survivors++
  console.log(`${killed ? "KILLED  " : "SURVIVED"} ${name} :: exit=${r.status} ${r.tally} failed=[${r.failed}]`)
}

// ---- scrub section (I-3): mutants of the TEST FILE's own git-env scrub -------------
// j12 re-runs the suite with every repository-locating / GIT_CONFIG* variable exported
// at a victim repo; a mutant that stops scrubbing a name leaks it into the child, whose
// j12b then FAILs, so j12 FAILs. These runs are NOT skipped under
// PI_CONSTITUTION_TEST_CHILD (that skip only applies to the pi-constitution.ts mutants
// above). Each mutant lives in a sandbox canon (own root triad, index, .git) so the
// suite's self-detection cases still pass and only the scrub can make it fail.
const testSrc = fs.readFileSync(TEST, "utf8")
const canonLine = testSrc.split("\n").find((l) => l.startsWith("for (const _ge_v of ")) || ""
const listMatch = canonLine.match(/^for \(const _ge_v of "([^"]+)"/)
if (!listMatch) {
  console.log("ABORT: canonical scrub line not found in detect.test.mjs (instrument blind)")
  process.exit(2)
}
const scrubWords = listMatch[1].split(" ")
const cfgLine = testSrc.split("\n").find((l) => l.includes("/^GIT_CONFIG/.test(_ge_k)")) || ""
if (!cfgLine) {
  console.log("ABORT: GIT_CONFIG* scrub line not found in detect.test.mjs")
  process.exit(2)
}
function sandboxCanon(name, testText) {
  const root = path.join(work, "scrub", name)
  const dir = path.join(root, "plugins", "pi-constitution")
  fs.mkdirSync(dir, { recursive: true })
  for (const f of ["Constitution.md", "CLAUDE.md", "AGENTS.md"]) fs.writeFileSync(path.join(root, f), `# ${f}\n§11.4.35 anchor\n`)
  fs.writeFileSync(path.join(root, "constitution_index.yaml"), "schema_version: 1\n")
  fs.writeFileSync(path.join(dir, "pi-constitution.ts"), src)
  fs.writeFileSync(path.join(dir, "detect.test.mjs"), testText)
  spawnSync("git", ["-C", root, "init", "-q"], { env: process.env })
  return path.join(dir, "detect.test.mjs")
}
function runScrubVariant(name, testText) {
  const f = sandboxCanon(name, testText)
  const r = spawnSync(process.execPath, [f], { env: { ...process.env, HOME: emptyHome, TMPDIR: work }, encoding: "utf8" })
  const failed = (r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL ")).map((l) => l.split(" ")[1])
  return { status: r.status, failed }
}
const sc = runScrubVariant("control", testSrc)
console.log(`SCRUB CONTROL (unmutated test copy in a sandbox canon): exit=${sc.status} failed=[${sc.failed}]`)
if (sc.status !== 0) {
  console.log("ABORT: scrub control is not green")
  process.exit(2)
}
const SCRUB_MUTANTS = [
  ["S0 canonical scrub line removed", testSrc.replace(canonLine, "")],
  ["S0b GIT_CONFIG* scrub line removed", testSrc.replace(cfgLine, "")],
  ["S0c GIT_CONFIG* regex narrowed (keeps bare GIT_CONFIG)", testSrc.replace("/^GIT_CONFIG/.test(_ge_k)", "/^GIT_CONFIG_/.test(_ge_k)")],
  ...scrubWords.map((w) => [`S-${w} dropped from the scrub list`, testSrc.replace(canonLine, canonLine.replace(new RegExp(`(^|[ "])${w}(?=[ "])`), (mm, p1) => (p1 === " " ? "" : p1)).replace('"  ', '" ').replace("  ", " "))]),
]
for (const [name, text] of SCRUB_MUTANTS) {
  total++
  if (text === testSrc) {
    console.log(`ABORT: scrub mutation "${name}" did not apply`)
    process.exit(2)
  }
  const r = runScrubVariant(name.replace(/[^A-Za-z0-9]+/g, "_"), text)
  const killed = r.status !== 0 && r.failed.length > 0
  if (!killed) survivors++
  console.log(`${killed ? "KILLED  " : "SURVIVED"} ${name} :: exit=${r.status} failed=[${r.failed.filter((x, i, a) => a.indexOf(x) === i)}]`)
}

console.log(`\n${total - survivors}/${total} mutations killed`)
process.exit(survivors === 0 ? 0 : 1)

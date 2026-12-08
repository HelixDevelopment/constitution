#!/usr/bin/env node
// Paired §1.1 mutation check for the detection region (F12, review 2026-12-07; suites
// extended in structural round 3 of review r2).
// For each mutation: apply ONE exact-string edit (must match exactly once, else
// the run ABORTS so a mutation that failed to apply can never read as "killed"
// or "survived") to a COPY of the shipped pi-constitution.ts, run detect.test.mjs,
// root_resolution.test.mjs and root_resolution_differential.test.mjs against it via
// PI_CONSTITUTION_SRC, and require a non-zero exit from at least one. A control run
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
const TEST2 = path.join(HERE, "root_resolution.test.mjs")
const src = fs.readFileSync(SHIPPED, "utf8")
const work = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), "pi-constitution-mut-"))
const emptyHome = path.join(work, "home")
fs.mkdirSync(emptyHome)
// §11.4.287(C)(3): delete only the sandbox this harness created (a mkdtemp child named for it)
process.on("exit", () => { if (path.basename(work).startsWith("pi-constitution-mut-")) fs.rmSync(work, { recursive: true, force: true }) })

// Each mutation is [name, [[from, to], ...]]; every edit must match exactly once.
// Suites run in order (detect.test.mjs, root_resolution.test.mjs,
// root_resolution_differential.test.mjs) until one kills the mutant: exit non-zero with
// at least one FAIL line. A suite that hits the 120 s timeout records TIMEOUT/<code> as a
// FAIL line and its exit status is null (non-zero), so a mutant that hangs a suite counts
// as killed (the hang is the detected defect).
const MUTATIONS = [
  // --- retained from earlier rounds (edit target still exists, verbatim) ---
  ["N4 '..' dropped without popping (normaliser bug)", [['    if (seg === "..") out.pop()\n', '    if (seg === "..") continue\n']]],
  ["C14 non-string guard narrowed to null/undefined", [['typeof start !== "string" || start === ""', 'start == null || start === ""']]],
  ["O4 a directory named submodules counts as a legacy binder", [["  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n", ""]]],
  ["O5 the submodules rule also skips the submodule-layout probe", [["  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n", ""], ["async function detectOwnedBindingKind(dir, anchor, io) {\n", "async function detectOwnedBindingKind(dir, anchor, io) {\n  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n"]]],
  ["O7 binding walk continues above the anchor", [['    if (p === anchor || p === "/") return { root: anchor, anchor }', '    if (p === "/") return { root: anchor, anchor }']]],
  ["O11 D3: nothing binds -> root is the cwd, not the anchor", [['    if (p === anchor || p === "/") return { root: anchor, anchor }', '    if (p === anchor || p === "/") return { root: origin, anchor }']]],
  ["O12 D8: an unowned submodule-layout triad at the root still binds", [['  if (ownedKind === "submodule") {', '  if (submoduleTriad) {']]],
  ["O13 D8: an unowned legacy triad at the root still binds", [['  if (ownedKind === "legacy") {', '  if (legacyTriad) {']]],
  ["O15 String() guard removed from detectConstitution", [['detectResolve(typeof startDir === "string" ? startDir : String(startDir), io)', "detectResolve(startDir, io)"]]],
  ["O16 relative-cwd guard removed", [['typeof start !== "string" || start === "" || start[0] !== "/"', 'typeof start !== "string" || start === ""']]],
  ["O17 cwd not normalised", [["  const origin = detectNormalizePath(start)\n", "  const origin = start\n"]]],
  ["P4 binding kinds swapped (submodule reported as legacy)", [['io))) return "submodule"\n', 'io))) return "legacy"\n'], ['io))) return "legacy"\n  return null', 'io))) return "submodule"\n  return null']]],
  ["P5 resolver drops the anchor when a binding is found", [["    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor }\n", "    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor: null }\n"]]],
  ["P6 .gitmodules read from the wrong file name", [['detectJoin(anchor, ".gitmodules")', 'detectJoin(anchor, ".gitmodule")']]],
  ["P8 ceiling entries not normalised", [['.filter((e) => e.length > 0 && e[0] === "/").map(detectNormalizePath)', '.filter((e) => e.length > 0 && e[0] === "/")']]],
  ["P11 binding walk skips the cwd itself", [["  for (let p = origin; ; p = detectParent(p)) {\n    if ((await detectOwnedBindingKind", "  for (let p = detectParent(origin); ; p = detectParent(p)) {\n    if ((await detectOwnedBindingKind"]]],
  ["Q11 self veto uses ownedKind not raw triads", [["const bindsElsewhere = submoduleTriad || legacyTriad", "const bindsElsewhere = ownedKind !== null"]]],
  // --- re-expressed on the git-facts holder search (detectNearestHolder / detectHasGitEntry) ---
  ["O6' holder search does not examine its start (anchor search starts above the cwd)", [["  for (let d = start; ; d = detectParent(d)) {\n", "  for (let d = detectParent(start); ; d = detectParent(d)) {\n"]]],
  ["O8' a holder is only a .git DIRECTORY (a gitfile checkout holds nothing)", [["  return (await io.realPath(detectJoin(dir, \".git\"))) !== null\n", "  return (await io.realPath(detectJoin(dir, \".git\"))) !== null && !(await io.fileExists(detectJoin(dir, \".git\")))\n"]]],
  ["O9' GIT_CEILING_DIRECTORIES ignored by the holder search", [["    if (d !== start && ceilings.includes(d)) return null\n", ""]]],
  ["O10' a ceiling equal to the start is honoured", [["d !== start && ceilings.includes(d)", "ceilings.includes(d)"]]],
  ["O14' a HOME read reintroduced (holder search stops at HOME)", [["    if (await detectHasGitEntry(d, io)) return d\n", "    if (d === process.env.HOME) return null\n    if (await detectHasGitEntry(d, io)) return d\n"]]],
  ["Q19' ceiling exempted when it is the start's immediate parent", [["if (d !== start && ceilings.includes(d)) return null", "if (d !== start && ceilings.includes(d) && d !== detectParent(start)) return null"]]],
  ["V8 (r2, direction per Pi 1.8.0 source) the .git probe does not follow symlinks: a dangling .git symlink holds", [["  return (await io.realPath(detectJoin(dir, \".git\"))) !== null\n", "  return io.pathExists(detectJoin(dir, \".git\"))\n"]]],
  ["SF1 (r3) the self check's .git-entry fallback probes with lstat again: a dangling .git symlink makes a git root", [["      const dotGit = await detectHasGitEntry(root, io)\n", "      const dotGit = await io.pathExists(`${root}/.git`)\n"]]],
  // --- class mutants of the git-facts ownership rule (detectOwned) ---
  ["O1' an own repository is owned without registration", [["  return detectRegistered(realAnchor, below, io)\n", "  return true\n"]]],
  ["O2' a vendored copy (holder = anchor) is not owned", [["  if (holder === realAnchor) return true\n", "  if (holder === realAnchor) return false\n"]]],
  ["H1 another repository's content counts as owned (nearest holder not required to be the anchor)", [["  if (holder !== real) return false\n", "  if (holder !== real) return true\n"]]],
  ["H2 D9 flipped: content vendored in a REGISTERED submodule is owned (transitive)", [["  if (holder !== real) return false\n", "  if (holder !== real) return detectRegistered(realAnchor, detectBelow(holder, realAnchor) || \"\", io)\n"]]],
  ["H3 an own repository needs no anchor directly above it", [["  if ((await detectNearestHolder(detectParent(real), ceilings, io)) !== realAnchor) return false\n", ""]]],
  ["H4 a path inside a .git directory counts as work-tree content", [['below === null || below.split("/").includes(".git")', "below === null"]]],
  ["H5 registration read at the LEXICAL path, not the physical one", [["  return detectRegistered(realAnchor, below, io)\n", "  return detectRegistered(anchor, binding.slice(anchor === \"/\" ? 1 : anchor.length + 1), io)\n"]]],
  ["H6 ownership ignores GIT_CEILING_DIRECTORIES (the anchor search still honours it)", [["  const ceilings = detectCeilings(await io.envValue(\"GIT_CEILING_DIRECTORIES\"))\n", "  const ceilings = []\n"]]],
  ["H7 containment dropped: a binding whose physical path is the anchor itself counts", [['below === null || below.split("/").includes(".git")', 'below !== null && below.split("/").includes(".git")']]],
  ["F1b' ownership read from the LEXICAL binding path (symlink not resolved)", [["  const real = await io.realPath(binding)\n", "  const real = binding\n"]]],
  ["N1 no anchor: a binding inside a nested repository is owned", [["    return (await detectNearestHolder(real, ceilings, io)) === null\n", "    return true\n"]]],
  ["V1 (r2) no-anchor containment base = the binding's parent, not the binder", [["    const realBinder = await io.realPath(binding.slice(0, binding.length - rel.length - 1) || \"/\")\n", "    const realBinder = await io.realPath(detectParent(binding))\n"]]],
  ["V3 (r2) registration short-circuits the git facts (a registered symlink to outside is owned)", [["async function detectOwned(binding, anchor, io) {\n", "async function detectOwned(binding, anchor, io) {\n  if (anchor !== null && binding.indexOf(`${anchor}/`) === 0 && (await detectRegistered(anchor, binding.slice(anchor.length + 1), io))) return true\n"]]],
  ["V4 (r2) triad files probed with pathExists (a directory named CLAUDE.md counts)", [["    if (!(await io.fileExists(`${base}/${f}`))) return false\n", "    if (!(await io.pathExists(`${base}/${f}`))) return false\n"]]],
  ["V6 (r2) anchored containment base = the binder directory, not the anchor", [["  const realAnchor = await io.realPath(anchor)\n", "  const realAnchor = await io.realPath(binding.slice(0, binding.lastIndexOf(binding.endsWith(\"/submodules/constitution\") ? \"/submodules/constitution\" : \"/constitution\")) || \"/\")\n"]]],
  // --- registration compare ---
  ["P1' registered path matched by prefix", [['paths.some((v) => v.replace(/\\/+$/, "") === rel)', 'paths.some((v) => v !== "" && rel.startsWith(v))']]],
  ["P2' registered path matched case-insensitively", [['paths.some((v) => v.replace(/\\/+$/, "") === rel)', 'paths.some((v) => v.replace(/\\/+$/, "").toLowerCase() === rel.toLowerCase())']]],
  ["Q2' registered by suffix (endsWith)", [['paths.some((v) => v.replace(/\\/+$/, "") === rel)', 'paths.some((v) => v !== "" && rel.endsWith(v))']]],
  ["O23' trailing / not stripped", [['v.replace(/\\/+$/, "") === rel', "v === rel"]]],
  ["Q14' trailing-slash strip removes one / only", [['v.replace(/\\/+$/, "") === rel', 'v.replace(/\\/$/, "") === rel']]],
  ["O24' unreadable .gitmodules reads as registered", [["  return paths !== null && paths.some(", "  return paths === null || paths.some("]]],
  // --- the git config.c parser (detectGitmodulesPaths) ---
  ["PX1 an unterminated quote is accepted (whole-file rejection lost)", [["          if (quote) return null\n          break\n", "          break\n"]]],
  ["PX2 a bare [submodule] section registers (key submodule.path)", [["/^submodule\\.[\\s\\S]*\\.path$/", "/^submodule[\\s\\S]*path$/"]]],
  ["PX3 section names not lowercased", [["        section += c.toLowerCase()\n", "        section += c\n"]]],
  ["PX4 key names not lowercased", [["    let name = c.toLowerCase()\n", "    let name = c\n"]]],
  ["PX5 backslash-newline continuation rejected", [["          if (c === \"\\n\") continue\n          if (c === \"t\")", "          if (c === \"\\n\") return null\n          if (c === \"t\")"]]],
  ["PX6 an unknown escape is accepted", [["          else if (c !== \"\\\\\" && c !== '\"') return null\n", ""]]],
  ["PX7 (r2 V2) a closing double quote does not end the quoted part", [["          quote = !quote\n", "          quote = true\n"]]],
  ["PX8 a closing double quote ends the value (pre-r3 parser)", [["          quote = !quote\n          continue\n", "          if (quote) break\n          quote = true\n          continue\n"]]],
  ["PX9 only # starts a comment inside a value", [['        if (!quote && (c === ";" || c === "#")) {', '        if (!quote && c === "#") {']]],
  ["PX10 the UTF-8 BOM is not skipped", [["  let i = text.charCodeAt(0) === 0xfeff ? 1 : 0\n", "  let i = 0\n"]]],
  ["PX11 ']' need not follow the closing subsection quote", [["          if (next() !== \"]\") return null\n", "          next()\n"]]],
  ["PX12 whitespace inside an unquoted value collapsed to one space (pre-2.53 reading)", [["          if (value.length > 0) pending += c\n", "          if (value.length > 0 && pending === \"\") pending = \" \"\n"]]],
  ["PX13 a key may start with a digit or '-'", [["    if (!/^[A-Za-z]$/.test(c)) return null\n", "    if (!isKeyChar(c)) return null\n"]]],
  ["PX14 empty section [] accepted", [["      if (section === \"\") return null\n", ""]]],
  ["PX15 CRLF not folded to LF", [["    if (c === \"\\r\" && text[i] === \"\\n\") return text[i++]\n", ""]]],
]

// Retired mutants: their edit target was removed by a rewrite; each defect class is
// re-pinned by the mutant(s) named in the reason. Printed every run.
const RETIRED = {
  "M1/M1b/M1c/N3/N7": "the depth cap DETECT_WALKUP_MAX_DEPTH is gone (Pi has none); anchor-bounded walk is pinned by O6'/O7/P11",
  "M2/M2b/M7/M14/M17/N1/G1/G2/G3/G4": "all HOME logic is gone (resolution never reads HOME); a HOME read is pinned by O14' and the T5 invariance case",
  "M3/M8/C8": "the boundary/depth-exhaustion fallback is gone; the no-binding result is the anchor (D3), pinned by O11",
  "M4": "D2: a directory with its own triad no longer stops the walk; self-detection is decided at the root only",
  "M5/M13/M15/N5": "the own-.git stop and the binder-qualification scan are replaced by the git anchor; pinned by O6'/O8'",
  "M6/M9/M16/N6": "the old start expression is gone; normalisation and walk start are pinned by O17/N4/P11",
  "M10/M10c/N8/M12/C13": "the old binds/underSubmodulesDir expressions are gone; pinned by H1/O4/O5/P4",
  "M11": "the old non-string guard line is gone; pinned by C14/O15/O16",
  "N2": "the binder ancestor scan is gone; ownership is decided by git facts, pinned by O1'/P1'/H5",
  "O1/O2/O3/O8/O6/O9/O10/O14/Q19/P3/P10/Q13b/F1a/F1b (r3)": "detectVendoredInside, the pathExists(binding/.git) split and the lstat anchor probe are replaced by the git-facts holder rule (review r2 class); re-pinned by O1'/O2'/O6'/O8'/O9'/O10'/O14'/Q19'/H1..H7/F1b'/N1/V1/V3/V6/V8",
  "O18..O24/P1/P2/P7/P9/P12/Q2/Q3/Q4/Q14 (r3)": "the line-based .gitmodules parser is replaced by the git config.c parser; re-pinned by PX1..PX15, P1'/P2'/Q2'/O23'/Q14'/O24' and the generated parser differential (root_resolution_differential.test.mjs, corpus A, including its poison composition)",
}

// Equivalent by construction (not run; reason recorded so they are not mistaken for gaps):
const EQUIVALENT = {
  "drop the empty-entry or relative-entry ceiling filter": "an empty or relative entry can never equal an absolute directory, so filtering it changes nothing",
  "the typeof guards on realPath in detectOwned (real, realAnchor, realBinder)": "each path exists whenever it is reached (the binding holds the triad, the anchor and binder are ancestors of the cwd), so realpath cannot fail on a stable filesystem",
  "detectBelow's base === '/' branch": "differs only when the anchor or binder resolves to the filesystem root, which no sandboxed row can build",
  "reviewer Q6/Q8/Q16 (anchor '/' prefix, root never probed, detectParent of a top-level path)": "differ only for a .git entry at the filesystem root, which no sandboxed row can create (reviewer classification, not re-measured here)",
}

function runOne(testPath, srcPath) {
  const r = spawnSync(process.execPath, [testPath], {
    env: { ...process.env, HOME: emptyHome, PI_CONSTITUTION_SRC: srcPath, PI_CONSTITUTION_TEST_CHILD: "1" /* detect.test.mjs and root_resolution.test.mjs re-run themselves; skipped here so mutants are not "killed" by a recursive failure */, TMPDIR: work, PI_CONSTITUTION_TEST_TMP: work },
    encoding: "utf8",
    timeout: 120000,
  })
  const failed = (r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL ")).map((l) => l.split(" ")[1])
  if (r.error) failed.push(`TIMEOUT/${r.error.code}`)
  return { status: r.status, failed, tally: ((r.stdout || "").match(/\d+ passed, \d+ skipped, \d+ failed/) || ["?"])[0] }
}
const TEST3 = path.join(HERE, "root_resolution_differential.test.mjs")
// all: run every suite (control); otherwise stop at the first suite that kills.
function run(srcPath, all = false) {
  const tallies = []
  const failed = []
  let status = 0
  for (const [label, t] of [["detect", TEST], ["rootres", TEST2], ["diff", TEST3]]) {
    const r = runOne(t, srcPath)
    tallies.push(`${label} ${r.tally === "?" && t === TEST3 ? (r.status === 0 ? "green" : "red") : r.tally}`)
    failed.push(...r.failed)
    if (r.status !== 0 && status === 0) status = r.status === null ? 1 : r.status
    if (!all && r.status !== 0 && r.failed.length > 0) break
  }
  return { status, failed, tally: tallies.join(" | ") }
}

for (const [k, v] of Object.entries(RETIRED)) console.log(`RETIRED  ${k} :: ${v}`)
for (const [k, v] of Object.entries(EQUIVALENT)) console.log(`EQUIV    ${k} :: ${v}`)
const ctl = path.join(work, "control.ts")
fs.writeFileSync(ctl, src)
const c = run(ctl, true)
console.log(`CONTROL (unmutated copy): exit=${c.status} ${c.tally} failed=[${c.failed}]`)
if (c.status !== 0 || c.failed.length > 0) {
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

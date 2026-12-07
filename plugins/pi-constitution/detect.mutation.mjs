#!/usr/bin/env node
// Paired §1.1 mutation check for detect.test.mjs (F12, review 2026-12-07).
// For each mutation: apply ONE exact-string edit (must match exactly once, else
// the run ABORTS so a mutation that failed to apply can never read as "killed"
// or "survived") to a COPY of the shipped pi-constitution.ts, run detect.test.mjs
// against it via PI_CONSTITUTION_SRC, and require a non-zero exit. A control run
// of the unmutated copy must be green first. Exit 0 only when every mutation is
// killed. Run: node plugins/pi-constitution/detect.mutation.mjs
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
// R2-2 scrub block (one per file): repository-locating git variables and
// GIT_CONFIG* are removed so nothing can redirect git into a foreign repository,
// and the child suite runs get the scrubbed env.
for (const k of Object.keys(process.env)) {
  if (/^GIT_(DIR|WORK_TREE|INDEX_FILE|PREFIX|COMMON_DIR|OBJECT_DIRECTORY|ALTERNATE_OBJECT_DIRECTORIES|NAMESPACE|SHALLOW_FILE|GRAFT_FILE|REPLACE_REF_BASE|NO_REPLACE_OBJECTS|QUARANTINE_PATH|INTERNAL_SUPER_PREFIX)$/.test(k) || /^GIT_CONFIG/.test(k)) delete process.env[k]
}
const emptyHome = path.join(work, "home")
fs.mkdirSync(emptyHome)
process.on("exit", () => fs.rmSync(work, { recursive: true, force: true }))

// Each mutation is [name, [[from, to], ...]]; every edit must match exactly once.
const L = "`${p}/${DETECT_LEGACY_REL}`"
const MUTATIONS = [
  ["M1 depth cap off-by-one (loop 15 not 16)", [["i < DETECT_WALKUP_MAX_DEPTH;", "i < DETECT_WALKUP_MAX_DEPTH - 1;"]]],
  ["M1b depth cap 16 -> 4", [["const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 4"]]],
  ["M1c depth cap 16 -> 17", [["const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 17"]]],
  ["M2 HOME guard removed", [["    if (await isHome(p)) return start\n", ""]]],
  ["M2b HOME guard lexical only (no real-path compare)", [["d === home || (await io.samePath(d, home))", "d === home"]]],
  ["M3 root/boundary returns p instead of start", [['if (p === "" || p === "/") return start', 'if (p === "" || p === "/") return p']]],
  ["M4 triad-stop rule removed", [["    if (await detectHasTriadAt(p, io)) return p\n", ""]]],
  ["M5 own-.git stop removed", [["    if (ownGit) return p\n", ""]]],
  ["M6 walk starts at PARENT of start", [["let p = start.length > 1 ? detectNormalizePath(start) : start", "let p = (start.length > 1 ? detectNormalizePath(start) : start).replace(/\\/[^/]*$/, \"\")"]]],
  ["M7 HOME not normalised", [["detectNormalizePath(process.env.HOME)", "process.env.HOME"]]],
  ["M8 depth-exhaustion fallback returns p, not start", [["  }\n  return start\n}\n\nasync function detectConstitution", "  }\n  return p\n}\n\nasync function detectConstitution"]]],
  ["M9 walk-up disabled", [["for (let i = 0; i < DETECT_WALKUP_MAX_DEPTH; i++) {", "for (let i = 0; i < 1; i++) {"]]],
  ["M10 binding check removed (F1)", [["    if (binds) {", "    if (false) {"]]],
  ["M10c legacy binding ignored in walk", [["(!underSubmodulesDir && (await detectHasTriadAt(" + L + ", io)))", "false"]]],
  ["M11 non-string cwd guard removed (F7)", [['  if (typeof start !== "string" || start === "") return start\n', ""]]],
  ["M12 submodules/ dir counts as legacy binder (R2-1b)", [["const underSubmodulesDir = /\\/submodules$/.test(p)", "const underSubmodulesDir = false"]]],
  ["M13 binder without .git adopted outside a git work tree (R2-1a)", [["      if (i === 0 || ownGit) return p\n", "      return p\n"]]],
  ["M14 ancestor scan ignores HOME bound (R2-1a)", [["        if (await isHome(q)) break\n", ""]]],
  ["M15 .git FILE does not stop the walk (R2-4)", [["const ownGit = await io.pathExists(`${p}/.git`)", "const ownGit = (await io.pathExists(`${p}/.git`)) && !(await io.fileExists(`${p}/.git`))"]]],
  ["M16 .. segments not collapsed (R2-3)", [["let p = start.length > 1 ? detectNormalizePath(start) : start", 'let p = start.length > 1 ? start.replace(/\\/+$/, "") : start']]],
  ["M17 HOME guard moved after the binding check (R2-5)", [["    if (await isHome(p)) return start\n", ""], ["    if (ownGit) return p\n", "    if (await isHome(p)) return start\n    if (ownGit) return p\n"]]],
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
for (const [name, edits] of MUTATIONS) {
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
console.log(`\n${MUTATIONS.length - survivors}/${MUTATIONS.length} mutations killed`)
process.exit(survivors === 0 ? 0 : 1)

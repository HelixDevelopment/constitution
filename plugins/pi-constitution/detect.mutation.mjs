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
const emptyHome = path.join(work, "home")
fs.mkdirSync(emptyHome)
process.on("exit", () => fs.rmSync(work, { recursive: true, force: true }))

const MUTATIONS = [
  ["M1 depth cap off-by-one (loop 15 not 16)", "i < DETECT_WALKUP_MAX_DEPTH;", "i < DETECT_WALKUP_MAX_DEPTH - 1;"],
  ["M1b depth cap 16 -> 4", "const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 4"],
  ["M1c depth cap 16 -> 17", "const DETECT_WALKUP_MAX_DEPTH = 16", "const DETECT_WALKUP_MAX_DEPTH = 17"],
  ["M2 HOME guard removed", '    if (home && (p === home || (await io.samePath(p, home)))) return start\n', ""],
  ["M2b HOME guard lexical only (no real-path compare)", "(p === home || (await io.samePath(p, home)))", "(p === home)"],
  ["M3 root/boundary returns p instead of start", 'if (p === "" || p === "/") return start', 'if (p === "" || p === "/") return p'],
  ["M4 triad-stop rule removed", "    if (await detectHasTriadAt(p, io)) return p\n", ""],
  ["M5 .git-stop rule removed", "    if (await io.pathExists(`${p}/.git`)) return p\n", ""],
  ["M6 walk starts at PARENT of start", 'let p = start.length > 1 ? start.replace(/\\/+$/, "") : start', 'let p = (start.length > 1 ? start.replace(/\\/+$/, "") : start).replace(/\\/[^/]*$/, "")'],
  ["M7 HOME trailing-slash normalisation removed", 'process.env.HOME.replace(/\\/+$/, "") : null', "process.env.HOME : null"],
  ["M8 depth-exhaustion fallback returns p, not start", "  }\n  return start\n}\n\nasync function detectConstitution", "  }\n  return p\n}\n\nasync function detectConstitution"],
  ["M9 walk-up disabled", "for (let i = 0; i < DETECT_WALKUP_MAX_DEPTH; i++) {", "for (let i = 0; i < 1; i++) {"],
  ["M10 binding check removed (F1: .git stops first)", "    if ((await detectHasTriadAt(`${p}/${DETECT_SUBMODULE_REL}`, io)) || (await detectHasTriadAt(`${p}/${DETECT_LEGACY_REL}`, io))) return p\n", ""],
  // (M10b "binding check after the .git check at the SAME dir" is EQUIVALENT: both return p, so no test can kill it. Omitted on purpose.)
  ["M10c legacy binding ignored in walk", " || (await detectHasTriadAt(`${p}/${DETECT_LEGACY_REL}`, io))) return p", ") return p"],
  ["M11 non-string cwd guard removed (F7)", '  if (typeof start !== "string" || start === "") return start\n', ""],
]

function run(srcPath) {
  const r = spawnSync(process.execPath, [TEST], {
    env: { ...process.env, HOME: emptyHome, PI_CONSTITUTION_SRC: srcPath, TMPDIR: work },
    encoding: "utf8",
  })
  const failed = (r.stdout || "").split("\n").filter((l) => l.startsWith("FAIL ")).map((l) => l.split(" ")[1])
  return { status: r.status, failed, tally: ((r.stdout || "").match(/\d+\/\d+ passed/) || ["?"])[0] }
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
for (const [name, from, to] of MUTATIONS) {
  const n = src.split(from).length - 1
  if (n !== 1) {
    console.log(`ABORT: mutation "${name}" matched ${n} times (need exactly 1)`)
    process.exit(2)
  }
  const f = path.join(work, "mut.ts")
  fs.writeFileSync(f, src.replace(from, () => to))
  const r = run(f)
  const killed = r.status !== 0 && r.failed.length > 0
  if (!killed) survivors++
  console.log(`${killed ? "KILLED  " : "SURVIVED"} ${name} :: exit=${r.status} ${r.tally} failed=[${r.failed}]`)
}
console.log(`\n${MUTATIONS.length - survivors}/${MUTATIONS.length} mutations killed`)
process.exit(survivors === 0 ? 0 : 1)

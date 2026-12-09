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
// at least one FAIL line. A suite that hits the 300 s timeout records TIMEOUT/<code> as a
// FAIL line and its exit status is null (non-zero), so a mutant that hangs a suite counts
// as killed (the hang is the detected defect). The control run must finish all three
// suites inside the timeout or the run aborts, so a timeout never counts for the control.
const r = String.raw
const MUTATIONS = [
  // --- retained from earlier rounds (edit target still exists, verbatim) ---
  ["N4 '..' dropped without popping (normaliser bug)", [['    if (seg === "..") out.pop()\n', '    if (seg === "..") continue\n']]],
  ["C14 non-string guard narrowed to null/undefined", [['typeof start !== "string" || start === ""', 'start == null || start === ""']]],
  ["O4 a directory named submodules counts as a legacy binder", [["  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n", ""]]],
  ["O5 the submodules rule also skips the submodule-layout probe", [["  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n", ""], ["async function detectOwnedBindingKind(dir, anchor, io) {\n", "async function detectOwnedBindingKind(dir, anchor, io) {\n  if (dir.replace(/^.*\\//, \"\") === DETECT_SUBMODULES_DIR) return null\n"]]],
  ["O7 binding walk continues above the anchor", [["    if (p === anchor || detectParent(p) === p) return { root: anchor, anchor, origin }", "    if (detectParent(p) === p) return { root: anchor, anchor, origin }"]]],
  ["O11 D3: nothing binds -> root is the cwd, not the anchor", [["    if (p === anchor || detectParent(p) === p) return { root: anchor, anchor, origin }", "    if (p === anchor || detectParent(p) === p) return { root: origin, anchor, origin }"]]],
  ["O12 D8: an unowned submodule-layout triad at the root still binds", [['  if (ownedKind === "submodule") {', '  if (submoduleTriad) {']]],
  ["O13 D8: an unowned legacy triad at the root still binds", [['  if (ownedKind === "legacy") {', '  if (legacyTriad) {']]],
  ["O15 String() guard removed from detectConstitution", [['detectResolve(typeof startDir === "string" ? startDir : String(startDir), io)', "detectResolve(startDir, io)"]]],
  ["O16 relative-cwd guard removed", [['typeof start !== "string" || start === "" || start[0] !== "/"', 'typeof start !== "string" || start === ""']]],
  ["O17' the root of an unresolved cwd is not normalised", [['return { root: detectNormalizePath(start), anchor: null, origin: null, unresolved: true }', "return { root: start, anchor: null, origin: null, unresolved: true }"]]],
  ["P4 binding kinds swapped (submodule reported as legacy)", [['io))) return "submodule"\n', 'io))) return "legacy"\n'], ['io))) return "legacy"\n  return null', 'io))) return "submodule"\n  return null']]],
  ["P5 resolver drops the anchor when a binding is found", [["    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor, origin }\n", "    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor: null, origin }\n"]]],
  ["P6 .gitmodules read from the wrong file name", [['detectJoin(anchor, ".gitmodules")', 'detectJoin(anchor, ".gitmodule")']]],
  ["P8 ceiling entries not normalised", [['.filter((e) => e.length > 0 && e[0] === "/").map(detectNormalizePath)', '.filter((e) => e.length > 0 && e[0] === "/")']]],
  ["P11 binding walk skips the cwd itself", [["  for (let p = origin; ; p = detectParent(p)) {\n    if ((await detectOwnedBindingKind", "  for (let p = detectParent(origin); ; p = detectParent(p)) {\n    if ((await detectOwnedBindingKind"]]],
  ["Q11 self veto uses ownedKind not raw triads", [["const bindsElsewhere = submoduleTriad || legacyTriad", "const bindsElsewhere = ownedKind !== null"]]],
  ["R3-SELFSUB (reviewer r3) the self veto ignores a legacy-layout triad", [["const bindsElsewhere = submoduleTriad || legacyTriad", "const bindsElsewhere = submoduleTriad"]]],
  // --- the lexical anchor search (detectNearestHolder / detectHasGitEntry) ---
  ["O6' holder search does not examine its start (anchor search starts above the cwd)", [["  for (let d = start; ; d = detectParent(d)) {\n", "  for (let d = detectParent(start); ; d = detectParent(d)) {\n"]]],
  ["O8' a holder is only a .git DIRECTORY (a gitfile checkout holds nothing)", [["  return (await io.realPath(detectJoin(dir, \".git\"))) !== null\n", "  return (await io.realPath(detectJoin(dir, \".git\"))) !== null && !(await io.fileExists(detectJoin(dir, \".git\")))\n"]]],
  ["O9' GIT_CEILING_DIRECTORIES ignored by the holder search", [["    if (d !== start && ceilings.includes(d)) return null\n", ""]]],
  ["O10' a ceiling equal to the start is honoured", [["d !== start && ceilings.includes(d)", "ceilings.includes(d)"]]],
  ["O14' a HOME read reintroduced (holder search stops at HOME)", [["    if (await detectHasGitEntry(d, io)) return d\n", "    if (d === process.env.HOME) return null\n    if (await detectHasGitEntry(d, io)) return d\n"]]],
  ["Q19' ceiling exempted when it is the start's immediate parent", [["if (d !== start && ceilings.includes(d)) return null", "if (d !== start && ceilings.includes(d) && d !== detectParent(start)) return null"]]],
  ["R3-CEIL (reviewer r3) a ceiling directory is itself examined for .git", [["    if (d !== start && ceilings.includes(d)) return null\n    if (await detectHasGitEntry(d, io)) return d\n", "    if (await detectHasGitEntry(d, io)) return d\n    if (d !== start && ceilings.includes(d)) return null\n"]]],
  // --- G3 (operator decision 2026-12-08): the walk starts at the physical cwd ---
  ["G3-LEX the lexical walk restored (the cwd is not resolved)", [["  const origin = await io.realPath(start)\n", "  const origin = detectNormalizePath(start)\n"]]],
  ["G3-FALLBACK-LEX an unresolved cwd falls back to the lexical walk (the old R3-REALCWD form)", [["  const origin = await io.realPath(start)\n  if (typeof origin !== \"string\") return { root: detectNormalizePath(start), anchor: null, origin: null, unresolved: true }\n", "  const origin = (await io.realPath(start)) || detectNormalizePath(start)\n"]]],
  ["G3-NORM-FIRST '..' collapsed lexically before the cwd is resolved", [["  const origin = await io.realPath(start)\n", "  const origin = await io.realPath(detectNormalizePath(start))\n"]]],
  ["G3-UNRES-OFF the unresolved-cwd return of detectConstitution removed (probes run)", [["  if (resolved.unresolved === true) {", "  if (false) {"]]],
  ["G3-ADAPTER the shipped adapter's realPath collapses '..' before resolving (node's realpathSync)", [["        return realpathSync.native(path)\n", "        return realpathSync(path)\n"]]],
  ["V4' triad files probed with realPath (a directory named CLAUDE.md counts)", [["    if (!(await io.fileExists(`${base}/${f}`))) return false\n", "    if ((await io.realPath(`${base}/${f}`)) === null) return false\n"]]],
  // --- the git seam (round 4: git is asked; review r3 F1, G8, F6) ---
  ["SEAM-BARE safe.bareRepository=explicit dropped (a planted bare repository is used; r3 F1/N1)", [['"-c", "safe.bareRepository=explicit", ', ""]]],
  ["SEAM-FSM core.fsmonitor=false dropped (ls-files runs the config's hook)", [['"-c", "core.fsmonitor=false", ', ""]]],
  ["SEAM-ENV the environment is not scrubbed (r3 G8)", [["detectGitEnv(await io.environ())", "await io.environ()"]]],
  ["SEAM-ENV-ALL every GIT_* variable kept", [['    if (k.indexOf("GIT_") === 0 && !DETECT_GIT_ENV_KEEP.includes(k)) continue\n', ""]]],
  ["SEAM-ENV-CEIL GIT_CEILING_DIRECTORIES dropped from the keep list", [['const DETECT_GIT_ENV_KEEP = ["GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM"]', 'const DETECT_GIT_ENV_KEEP = ["GIT_DISCOVERY_ACROSS_FILESYSTEM"]']]],
  ["SEAM-LANGUAGE LANGUAGE kept", [['    if (k === "LANGUAGE") continue\n', ""]]],
  ["SEAM-LCALL LC_ALL not pinned", [['  out.LC_ALL = "C"\n', ""]]],
  ["ANS-NONE-REGEX any 'not a git repository' reads as no repository (a refused gitfile counts as none)", [[r`/not a git repository \(or any/.test(r.stderr || "")`, r`/not a git repository/.test(r.stderr || "")`]]],
  ["ANS-ALL-NONE every failure reads as no repository", [[r`  if (r.code !== 0) return /not a git repository \(or any/.test(r.stderr || "") ? "none" : "refused"`, `  if (r.code !== 0) return "none"`]]],
  ["ANS-STRICT the three-line answer check dropped", [['  if (lines.length !== 3 || lines[2] !== "" || lines[0] === "" || lines[1] === "") return "refused"\n', ""]]],
  ["HEAD-COMMIT HEAD read without ^{commit} (a tree counts)", [['"HEAD^{commit}"', '"HEAD"']]],
  ["HEAD-RE the HEAD answer read loosely", [[r`/^(?:[0-9a-f]{40}|[0-9a-f]{64})\n$/.test(r.stdout) ? r.stdout.slice(0, -1)`, r`/^[0-9a-f]+\n?$/.test(r.stdout) ? r.stdout.trim()`]]],
  ["HEAD-CODE a failing rev-parse is read", [["r !== null && r.code === 0 && /^", "r !== null && /^"]]],
  // --- git refusing the session cwd (k10) ---
  ["CWD-OFF git refusing the cwd is ignored", [['  if ((await detectGitRepo(resolved.origin, io)) === "refused") {', "  if (false) {"]]],
  ["CWD-AT-ROOT the refusal is asked at the root, not at the cwd", [['  if ((await detectGitRepo(resolved.origin, io)) === "refused") {', '  if ((await detectGitRepo(root, io)) === "refused") {']]],
  // --- a relative cwd (r3 F6) ---
  ["REL-OFF the out-of-scope early return removed", [['  if (root.length === 0 || root[0] !== "/") {', "  if (false) {"]]],
  ["D-O16 double: relative guard removed AND the loops end only at '/'", [['typeof start !== "string" || start === "" || start[0] !== "/"', 'typeof start !== "string" || start === ""'], ["    if (detectParent(d) === d) return null\n", '    if (d === "/") return null\n'], ["    if (p === anchor || detectParent(p) === p) return { root: anchor, anchor, origin }", '    if (p === anchor || p === "/") return { root: anchor, anchor, origin }']]],
  // --- the self check (git's three answers) ---
  ["SELF-ANY-REPO any repository makes a git root (git's root not compared with this root)", [["let isGitRoot = toplevel !== null && toplevel === root", "let isGitRoot = toplevel !== null"]]],
  ["SELF-NONE-FALLBACK 'no repository' takes the .git-entry fallback like an unavailable git", [["if (repo === null && (await detectHasGitEntry(root, io)))", 'if ((repo === null || repo === "none") && (await detectHasGitEntry(root, io)))']]],
  ["SELF-ANY-FALLBACK the fallback runs whenever git gives no root", [["if (repo === null && (await detectHasGitEntry(root, io)))", "if (!isGitRoot && (await detectHasGitEntry(root, io)))"]]],
  // --- ownership asked of git (detectOwned) ---
  ["OW-VEND-FALSE a vendored copy (git names the anchor) is not owned", [["  if (own.top === anchor) return own.gitDir === host.gitDir && !(await detectInGitlinkSlot(anchor, below, io))\n", "  if (own.top === anchor) return false\n"]]],
  ["OW-GITDIR the vendored git-directory compare dropped (a core.worktree repository owns)", [["  if (own.top === anchor) return own.gitDir === host.gitDir && !(await detectInGitlinkSlot(anchor, below, io))\n", "  if (own.top === anchor) return !(await detectInGitlinkSlot(anchor, below, io))\n"]]],
  ["OW-NESTED another repository's content is owned (git's root need not be the binding)", [["  if (own.top !== real) return false\n", "  if (own.top !== real) return true\n"]]],
  ["H2' D9 flipped: content of any repository below the anchor is owned (transitive)", [["  if (own.top !== real) return false\n", "  if (own.top !== real) return own.top.indexOf(`${anchor}/`) === 0\n"]]],
  ["OW-PARENT the repository between the binding and the anchor is not checked", [["  if (!detectIsRepo(par) || par.top !== anchor || par.gitDir !== host.gitDir) return false\n", ""]]],
  ["OW-PARENT-GITDIR the parent's git directory is not compared", [[" || par.gitDir !== host.gitDir) return false", ") return false"]]],
  ["OW-GITLINK no gitlink needed in the anchor's index (r3 F8)", [["  if (ls === null || ls.code !== 0 || !detectGitlinkPaths", "  if (false && detectGitlinkPaths"]]],
  ["OW-GITLINK-MODE any index entry at the path counts, not only a gitlink", [['e.indexOf("160000 ") === 0 && ', ""]]],
  ["OW-MAP no mapping needed (a gitlink alone registers)", [["  return map !== null && map.has(below)\n", "  return true\n"]]],
  ["OW-MAP-NULL an unreadable .gitmodules reads as registered", [["  return map !== null && map.has(below)\n", "  return map === null || map.has(below)\n"]]],
  ["P1' mapped path matched by prefix", [["  return map !== null && map.has(below)\n", '  return map !== null && [...map.keys()].some((k) => k !== "" && below.startsWith(k))\n']]],
  ["P2' mapped path matched case-insensitively", [["  return map !== null && map.has(below)\n", "  return map !== null && [...map.keys()].some((k) => k.toLowerCase() === below.toLowerCase())\n"]]],
  ["H4 a path inside a .git directory counts as work-tree content", [['below === null || below.split("/").includes(".git")', "below === null"]]],
  ["R3-GIT0 (reviewer r3) only the first path segment is tested for .git", [['below.split("/").includes(".git")', 'below.split("/")[0] === ".git"']]],
  ["H7 containment dropped: a binding whose physical path is the anchor itself counts", [['below === null || below.split("/").includes(".git")', 'below !== null && below.split("/").includes(".git")']]],
  ["F1b'' ownership read from the LEXICAL binding path (symlink not resolved)", [["  const real = await io.realPath(binding)\n", "  const real = binding\n"]]],
  ["NA-ANY no anchor: a binding inside a nested repository is owned", [['    return (await detectGitRepo(real, io)) === "none"\n', "    return true\n"]]],
  ["NA-REFUSED no anchor: a .git git refuses counts as no repository", [['    return (await detectGitRepo(real, io)) === "none"\n', "    return !detectIsRepo(await detectGitRepo(real, io))\n"]]],
  ["V1 (r2) no-anchor containment base = the binding's parent, not the binder", [["    const binder = binding.slice(0, binding.length - rel.length - 1) || \"/\"\n", "    const binder = detectParent(binding)\n"]]],
  ["R3-NOCONT (reviewer r3) no anchor: binder containment dropped", [["    if (detectBelow(real, binder) === null) return false\n", ""]]],
  ["V6 (r2) anchored containment base = the binder directory, not the anchor", [["  const below = detectBelow(real, anchor)\n", "  const below = detectBelow(real, binding.slice(0, binding.lastIndexOf(binding.endsWith(\"/submodules/constitution\") ? \"/submodules/constitution\" : \"/constitution\")) || \"/\")\n"]]],
  // --- registration: the submodule-config.c port (detectSubmodulePathMap) ---
  ["REG-FFFD the U+FFFD guard removed (an invalid byte decodes to a matching path)", [[r` || text.indexOf("\uFFFD") >= 0`, ""]]],
  ["REG-EMPTYNAME an empty submodule name registers", [[r`if (name === "" || name.split(/[/\\]/).includes("..")) continue`, r`if (name.split(/[/\\]/).includes("..")) continue`]]],
  ["REG-DOTDOT a '..' name component registers", [[r`if (name === "" || name.split(/[/\\]/).includes("..")) continue`, `if (name === "") continue`]]],
  ["REG-BACKSLASH a backslash does not separate name components", [[r`name.split(/[/\\]/)`, `name.split("/")`]]],
  ["REG-LASTWINS an earlier path of the same name stays mapped", [["      if (pathOf.has(name)) map.delete(pathOf.get(name))\n", ""]]],
  ["REG-QUIRK moving a name removes its old path only while that path still maps the name", [["      if (pathOf.has(name)) map.delete(pathOf.get(name))\n", "      if (pathOf.has(name) && map.get(pathOf.get(name)) === name) map.delete(pathOf.get(name))\n"]]],
  ["REG-DASH a path starting with '-' registers", [['      if (value[0] === "-") continue\n', ""]]],
  ["REG-PATH-VALUELESS a valueless path is skipped instead of failing the read", [['    if (item === "path") {\n      if (value === null) return null\n', '    if (item === "path") {\n      if (value === null) continue\n']]],
  ["REG-URL-VALUELESS a valueless url/branch/ignore does not fail the read", [['    } else if (item === "url" || item === "branch" || item === "ignore") {\n      if (value === null) return null\n', '    } else if (item === "url" || item === "branch" || item === "ignore") {\n']]],
  ["REG-UPDATE any update value accepted", [['if (value === null || !["none", "checkout", "rebase", "merge"].includes(value)) return null', "if (value === null) return null"]]],
  ["REG-SHALLOW any shallow value accepted", [["      if (!parses(value)) return null\n", ""]]],
  ["REG-FETCHREC any fetchRecurseSubmodules value accepted", [['      if (!parses(value) && value !== "on-demand") return null\n', ""]]],
  ["REG-NAME-FIRSTDOT the item is split at the first dot (a dotted name is cut)", [['    const dot = key.lastIndexOf(".")\n', '    const dot = key.indexOf(".", 10)\n']]],
  ["R3-DOT' (reviewer r3) a mapped value './x' matches x", [["      map.set(value, name)\n", r`      map.set(value.replace(/^(\.\/)+/, ""), name)` + "\n"]]],
  ["REG-TRAILSLASH a trailing '/' is stripped from a mapped path", [["      map.set(value, name)\n", r`      map.set(value.replace(/\/+$/, ""), name)` + "\n"]]],
  // --- the git config.c parser (detectConfigEntries) ---
  ["PX1 an unterminated quote is accepted (whole-file rejection lost)", [["          if (quote) return null\n          break\n", "          break\n"]]],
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
  ["R3-CR (reviewer r3) a bare CR is read as a line end", [[r`    if (c === "\r" && text[i] === "\n") return text[i++]` + "\n", r`    if (c === "\r") { if (text[i] === "\n") i++; return "\n" }` + "\n"]]],
  ["R3-US (reviewer r3) '_' accepted as a section/key character", [["const isKeyChar = (c) => /^[A-Za-z0-9-]$/.test(c)", "const isKeyChar = (c) => /^[A-Za-z0-9_-]$/.test(c)"]]],
  ["R3-VT (reviewer r3) isspace includes \\v and \\f", [[r`const isSpace = (c) => c === " " || c === "\t" || c === "\n" || c === "\r"`, r`const isSpace = (c) => c === " " || c === "\t" || c === "\n" || c === "\r" || c === "\v" || c === "\f"`]]],
  ["R3-QHASH (reviewer r3) '#' or ';' inside double quotes starts a comment", [[`if (!quote && (c === ";" || c === "#")) {`, `if (c === ";" || c === "#") {`]]],
  ["R3-SUBESC (reviewer r3) a backslash in a subsection name is kept literally", [[r`            if (c === "\\") {` + "\n" + `              c = next()\n` + r`              if (c === "\n") return null` + "\n            }\n            section += c\n", "            section += c\n"]]],
  ["R3-BS (reviewer r3) the \\b escape decodes to a literal 'b'", [[r`else if (c === "b") c = "\b"`, `else if (c === "b") c = "b"`]]],
  ["R3-CMT' (reviewer r3) the comment flag is not reset at a line end", [["      if (eof) return entries\n      comment = false\n", "      if (eof) return entries\n"]]],
  ["R3-LEAD (reviewer r3) leading whitespace of a value is kept", [["          if (value.length > 0) pending += c\n", "          pending += c\n"]]],
  ["R3-TRAIL (reviewer r3) trailing whitespace of a value is kept", [["          if (quote) return null\n          break\n", "          if (quote) return null\n          value += pending\n          break\n"]]],
  ["REG-NUL-CUT keys and values are not cut at a NUL (r3 F3/N3)", [[r`const cut = (s) => (s.indexOf("\0") < 0 ? s : s.slice(0, s.indexOf("\0")))`, "const cut = (s) => s"]]],
  // --- review r5 (NEW-A, NEW-B, NEW-C, NEW-E; reviewer mutants RV1/RV3/RV4/RV8/RV11) ---
  ["R5-LAZY-OFF GIT_NO_LAZY_FETCH not pinned (a promisor remote's configured command runs; NEW-A, p5/p6)", [['  out.GIT_NO_LAZY_FETCH = "1"\n', ""]]],
  ["R5-LAZY-ZERO GIT_NO_LAZY_FETCH pinned to 0", [['out.GIT_NO_LAZY_FETCH = "1"', 'out.GIT_NO_LAZY_FETCH = "0"']]],
  ["R5-LASTTAB an index entry's path is read after its LAST tab (NEW-B)", [[r`    const tab = e.indexOf("\t")` + "\n", r`    const tab = e.lastIndexOf("\t")` + "\n"]]],
  ["RV1 (reviewer r5) the submodule branch accepts a gitlink whose entry holds TAB+path anywhere", [["!detectGitlinkPaths(ls.stdout).includes(below)", r`!ls.stdout.split("\0").some((e) => e.indexOf("160000 ") === 0 && e.indexOf(` + "`\\t${below}`" + r`) >= 0)`]]],
  ["R5-SUFFIX the submodule branch restored to the round-4 suffix test (endsWith TAB+path)", [["!detectGitlinkPaths(ls.stdout).includes(below)", r`!ls.stdout.split("\0").some((e) => e.indexOf("160000 ") === 0 && e.endsWith(` + "`\\t${below}`" + r`))`]]],
  ["RV11 (reviewer r5) '160000 ' accepted at any position of an index entry", [['e.indexOf("160000 ") === 0 && tab', 'e.indexOf("160000 ") >= 0 && tab']]],
  ["R5-SLOT-OFF the gitlink-slot check removed from the vendored branch (NEW-C, p9/p9b)", [[" && !(await detectInGitlinkSlot(anchor, below, io))", ""]]],
  ["R5-SLOT-SELF only the binding's own path is checked, not its parents", [['  const slots = segs.map((_, i) => segs.slice(0, i + 1).join("/"))\n', "  const slots = [below]\n"]]],
  ["R5-SLOT-PARENTS only the parents are checked, not the binding's own path", [['segs.map((_, i) => segs.slice(0, i + 1).join("/"))', 'segs.slice(0, -1).map((_, i) => segs.slice(0, i + 1).join("/"))']]],
  ["R5-SLOT-FAILOPEN an index git cannot read counts as no slot", [["  if (r === null || r.code !== 0) return true\n", "  if (r === null || r.code !== 0) return false\n"]]],
  ["R5-SLOT-PREFIX' a gitlink below a slot path counts as the slot (r6: the slot's own entries are filtered first)", [["const at = recs.filter((e) => pathOf(e) === slot || pathOf(e) === `${slot}/`)", "const at = recs.filter((e) => pathOf(e).startsWith(slot))"]]],
  ["R5-SLOT-ANY' any gitlink in the answer counts as a slot", [[r`detectGitlinkPaths(at.join("\0")).some((p) => p === slot)`, r`detectGitlinkPaths(recs.join("\0")).length > 0`]]],
  ["RV3 (reviewer r5) the parent is asked about the spelled binding, not the physical one (NEW-E, p11)", [["detectGitRepo(detectParent(real), io)", "detectGitRepo(detectParent(binding), io)"]]],
  ["RV4 (reviewer r5) a quoted subsection name is lowercased (p8)", [["            }\n            section += c\n          }\n", "            }\n            section += c.toLowerCase()\n          }\n"]]],
  ["RV8 (reviewer r5) the canonical-corpus threshold 500 lowered to 1 (p12)", [["const DETECT_ANCHOR_MIN = 500", "const DETECT_ANCHOR_MIN = 1"]]],
  // --- review r6 (NEW-F, NEW-G, NEW-H, TI-A): reviewer mutants adopted (R6-*), own mutants (R7-*) ---
  // R6-LITERAL is the reviewer's edit re-anchored: the slot pathspec is now built per slot
  // (`:(literal)${slot}`), not by slots.map; the edit (drop the `:(literal)` magic) is the same.
  ["R6-LITERAL (reviewer r6, H1) the slot query drops :(literal) (pathspec magic applies to the slot path)", [["`:(literal)${slot}`", "slot"]]],
  ["R6-SLOT-CODENULL-OPEN (reviewer r6, H2) a killed/timed-out/overflowed answer (code null) counts as no slot", [["if (r === null || r.code !== 0) return true", "if (r === null || (r.code !== 0 && r.code !== null)) return true\n  if (r.code === null) return false"]]],
  ["R6-SLOT-NULL-OPEN (reviewer r6, H3) a git that cannot be started (null answer) counts as no slot", [["if (r === null || r.code !== 0) return true", "if (r === null) return false\n  if (r.code !== 0) return true"]]],
  ["R6-STAGE0 (reviewer r6, H4) only stage-0 index entries count as gitlinks", [['if (e.indexOf("160000 ") === 0 && tab >= 0) out.push(e.slice(tab + 1))', 'if (e.indexOf("160000 ") === 0 && tab >= 0 && e[tab - 1] === "0") out.push(e.slice(tab + 1))']]],
  ["R6-ADAPTER-BUF (reviewer r6, TI-A) the shipped adapter's maxBuffer lowered from 1 MiB to 1 KiB", [["maxBuffer: 1 << 20", "maxBuffer: 1 << 10"]]],
  ["R7-SINGLE-QUERY the slot paths asked in one whole (unbounded) query again (NEW-F)", [["  for (const slot of slots) if (await detectSlotHeld(anchor, slot, io)) return true\n  return false\n", "  const r = await detectGit(anchor, [\"ls-files\", \"--stage\", \"-z\", \"--full-name\", \"--\", ...slots.map((p) => `:(literal)${p}`)], io)\n  if (r === null || r.code !== 0) return true\n  return detectGitlinkPaths(r.stdout).some((p) => slots.includes(p))\n"]]],
  ["R7-NO-HEAD the slot answer is read whole (no head bound; NEW-F)", [["], io, DETECT_SLOT_HEAD)", "], io)"]]],
  ["R7-STOPPED-SLOT every stopped read counts as a slot (NEW-F)", [["if (r !== null && r.stopped === true) return detectSlotEntries(r.stdout, slot, true)", "if (r !== null && r.stopped === true) return true"]]],
  ["R7-STOPPED-OPEN a stopped read that decided nothing counts as no slot (H2b)", [["return stopped && at.length === recs.length", "return false"]]],
  ["R7-TAIL-OPEN a whole answer without its final NUL is read as whole records (H5)", [['if (recs.pop() !== "" && !stopped) return true', "recs.pop()"]]],
  ["R7-SPARSE-OFF the slot query drops --sparse (a sparse directory is expanded; NEW-G)", [['"ls-files", "--sparse", "--stage"', '"ls-files", "--stage"']]],
  ["R7-SPARSE-CFG-OFF sparse.expectFilesOutsideOfPatterns not set (files on disk expand the index; NEW-G)", [['"-c", "sparse.expectFilesOutsideOfPatterns=true", "ls-files"', '"ls-files"']]],
  ["R7-SPARSE-DIR-OFF a sparse directory at a slot path is not a slot (NEW-G)", [['  if (at.some((e) => e.indexOf("040000 ") === 0)) return true\n', ""]]],
  ["R7-SPARSE-ANY any sparse directory in the answer is a slot (a sparse sibling below the slot; k21 precision)", [["const at = recs.filter((e) => pathOf(e) === slot || pathOf(e) === `${slot}/`)\n", "const at = recs.filter((e) => pathOf(e) === slot || pathOf(e) === `${slot}/` || e.indexOf(\"040000 \") === 0)\n"]]],
  ["R7-ADAPTER-UNCUT the adapter's stopped read returns more than head bytes", [["stdout: Buffer.concat(out).subarray(0, head).toString(\"utf8\")", "stdout: Buffer.concat(out).toString(\"utf8\")"]]],
  ["R7-ADAPTER-STOP-ZERO the adapter reports a stopped read as exit 0", [["finish({ code: null, stopped: true,", "finish({ code: 0, stopped: true,"]]],
  ["R7-ADAPTER-NOSTOP the adapter reads past head and returns the whole answer", [["      if (outLen > head) {\n        stopped = true\n        child.kill(\"SIGKILL\")\n      }\n", ""]]],
]

// Retired mutants: their edit target was removed by a rewrite; each defect class is
// re-pinned by the mutant(s) named in the reason. Printed every run.
const RETIRED = {
  "M1/M1b/M1c/N3/N7": "the depth cap DETECT_WALKUP_MAX_DEPTH is gone (Pi has none); anchor-bounded walk is pinned by O6'/O7/P11",
  "M2/M2b/M7/M14/M17/N1/G1/G2/G3/G4": "all HOME logic is gone (resolution never reads HOME); a HOME read is pinned by O14' and the T5 invariance case",
  "M3/M8/C8": "the boundary/depth-exhaustion fallback is gone; the no-binding result is the anchor (D3), pinned by O11",
  "M4": "D2: a directory with its own triad no longer stops the walk; self-detection is decided at the root only",
  "M5/M13/M15/N5": "the own-.git stop and the binder-qualification scan are replaced by the git anchor; pinned by O6'/O8'",
  "M6/M9/M16/N6": "the old start expression is gone; the walk start is pinned by G3-LEX/G3-NORM-FIRST/P11, normalisation by N4 (j16a) and O17'",
  "M10/M10c/N8/M12/C13": "the old binds/underSubmodulesDir expressions are gone; pinned by H1/O4/O5/P4",
  "M11": "the old non-string guard line is gone; pinned by C14/O15/O16",
  "N2": "the binder ancestor scan is gone; ownership is decided by git facts, pinned by O1'/P1'/H5",
  "O1/O2/O3/O8/O6/O9/O10/O14/Q19/P3/P10/Q13b/F1a/F1b (r3)": "detectVendoredInside, the pathExists(binding/.git) split and the lstat anchor probe are replaced by the git-facts holder rule (review r2 class); re-pinned by O1'/O2'/O6'/O8'/O9'/O10'/O14'/Q19'/H1..H7/F1b'/N1/V1/V3/V6/V8",
  "O18..O24/P1/P2/P7/P9/P12/Q2/Q3/Q4/Q14 (r3)": "the line-based .gitmodules parser is replaced by the git config.c parser; re-pinned by PX1..PX15, P1'/P2'/Q2'/O23'/Q14'/O24' and the generated parser differential (root_resolution_differential.test.mjs, corpus A, including its poison composition)",
  "O1'/O2'/H1/H2/H3/H5/H6/F1b'/N1(r3)/V3 (r4)": "round 4 replaces (not layers) the holder rule: detectOwned no longer re-derives the holder from .git entries (detectNearestHolder from the binding, detectRegistered); it ASKS git at the binding, its parent and the anchor, reads the anchor's index (ls-files) and ports git's submodule-config. Re-pinned by OW-VEND-FALSE/OW-GITDIR/OW-NESTED/H2'/OW-PARENT/OW-GITLINK/OW-MAP/OW-MAP-NULL/P1'/P2'/F1b''/NA-ANY/NA-REFUSED",
  "O17/R3-REALCWD (r4, G3)": "G3 decided (operator, 2026-12-08): the cwd is resolved by realpath(3) before the walk, so the lexical normalisation step on the walk's path is gone (O17's target) and the physical walk R3-REALCWD proposed is now the code. The opposite mutants are G3-LEX, G3-FALLBACK-LEX and G3-NORM-FIRST; the root of an unresolved cwd is pinned by O17'",
  "R3-LEXANCH'/OW-HOST-LEX (r4, G3)": "G3: the walk starts at the physical cwd and the anchor is a prefix of it, so the anchor is a physical path and detectOwned compares git's answers with the anchor itself (realAnchor is gone). A lexical anchor no longer exists to be compared with; the F14 rows SA1/SA2 now pin the physical root, OW-VEND-FALSE/OW-GITDIR/OW-PARENT pin the compares",
  "V8/SF1 (r4)": "the io adapter has no lstat probe (pathExists) any more: a mutant calling it dies on a TypeError, which proves nothing. The .git-entry probe that remains (detectHasGitEntry, realPath based) is pinned by O8'/O14'/R3-CEIL, the self fallback by SELF-NONE-FALLBACK/SELF-ANY-FALLBACK",
  "V4 (r4)": "the adapter has no pathExists; re-expressed as V4' (realPath also resolves a directory named CLAUDE.md)",
  "Q2'/O23'/Q14'/O24'/PX2 (r4)": "the paths.some(...) compare and the submodule.*.path key regex are replaced by the submodule-config.c port (a map lookup of git's own path values); re-pinned by P1'/P2' (map form), OW-MAP-NULL, R3-DOT', REG-TRAILSLASH, REG-NAME-FIRSTDOT, REG-EMPTYNAME and the A2 semantics differential",
  "R5-SLOT-PREFIX/R5-SLOT-ANY (r6)": "the single slot query over every slot path (its .some((p) => slots.includes(p)) compare) is replaced by one bounded query per slot path (review r6 NEW-F); the same two defect classes are re-expressed on the per-slot record filter as R5-SLOT-PREFIX' and R5-SLOT-ANY'",
  "R3-EMPTYSUB/R3-HOLD (reviewer r3, r4)": "targets removed: git SKIPS an empty submodule name (measured), so the rule is now the inverse, pinned by REG-EMPTYNAME; the holder compare is gone (ownership asks git), pinned by OW-NESTED/H2'",
}

// Equivalent by construction (not run; reason recorded so they are not mistaken for gaps):
const EQUIVALENT = {
  "drop the empty-entry or relative-entry ceiling filter (reviewer R3-CEILREL)": "an empty or relative entry can never equal an absolute directory, so filtering it changes nothing",
  "the typeof guard on realPath(binding) in detectOwned": "the binding exists whenever it is reached (detectHasTriadAt found the triad through it first), so realpath cannot fail on a stable filesystem",
  "detectBelow's base === '/' branch": "differs only when the anchor or binder resolves to the filesystem root, which no sandboxed row can build",
  "reviewer Q6/Q8/Q16 (anchor '/' prefix, root never probed, detectParent of a top-level path)": "differ only for a .git entry at the filesystem root, which no sandboxed row can create (reviewer classification, not re-measured here)",
  "drop host.top !== anchor in detectOwned (keep detectIsRepo(host))": "a git directory has one work tree once GIT_DIR/GIT_WORK_TREE are scrubbed: the vendored branch needs own.top === anchor with own.gitDir === host.gitDir and the submodule branch par.top === anchor with par.gitDir === host.gitDir, so host.top is the anchor whenever either can answer true; the compare stays as an early exit (its former LEXICAL form OW-HOST-LEX is retired by G3: the anchor is physical)",
  "the loops ending at '/' instead of detectParent(p) === p, with the O16 guard kept": "every path that reaches the loops is absolute after the guard, and for an absolute path detectParent(p) === p exactly when p is '/'; the double mutant D-O16 (guard removed too) is run and must die",
  "the self check's own 'refused' handling (a refusal at the root reads as not self)": "since k10 a refusal at the cwd returns first, and the root is the anchor or a binding root on the cwd's path to the anchor, where git's discovery meets the same .git; SELF-ANY-REPO and SELF-*-FALLBACK pin the rest of the self check",
}

function runOne(testPath, srcPath) {
  const r = spawnSync(process.execPath, [testPath], {
    env: { ...process.env, HOME: emptyHome, PI_CONSTITUTION_SRC: srcPath, PI_CONSTITUTION_TEST_CHILD: "1" /* detect.test.mjs and root_resolution.test.mjs re-run themselves; skipped here so mutants are not "killed" by a recursive failure */, TMPDIR: work, PI_CONSTITUTION_TEST_TMP: work },
    encoding: "utf8",
    timeout: 300000,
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
// above). Each mutant lives in a sandbox canon (own root triad, index, scripts/, .git) so the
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
  // j1 runs in <canon>/scripts: it must exist, or git refuses the cwd and j1 is not self (k13).
  fs.mkdirSync(path.join(root, "scripts"))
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

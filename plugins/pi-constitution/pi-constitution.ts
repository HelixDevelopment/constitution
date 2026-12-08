// pi-constitution — Pi extension binding the Helix Constitution governance layer.
//
// Wires the Constitution submodule (Constitution.md / CLAUDE.md / AGENTS.md) into
// Pi so every agent session starts with governance context and any
// Constitution-relevant operation is validated against the §11.4 mandate set.
//
// Uses only the documented Pi ExtensionAPI:
// - ctx.cwd (string property, not pi.cwd())
// - ctx.ui.setStatus / ctx.ui.confirm for status + peer gating
// - pi.registerTool for the pi-constitution:doctor custom tool
// - pi.exec for shell commands
// - pi.sendMessage for session messages
// - pi.on("session_start") / pi.on("tool_call") lifecycle hooks
//
// Failures are reported via validated data (ctx.ui.setStatus + sendMessage),
// not model prose (best-practices-pi-extension rule 2).

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"
import { Type } from "@sinclair/typebox"
import { isToolCallEventType } from "@earendil-works/pi-coding-agent"
import { lstatSync, readFileSync, realpathSync, statSync } from "node:fs"

const PLUGIN_NAME = "pi-constitution"
const PLUGIN_VERSION = "1.1.0"

// Constitution submodule location relative to the consuming project root.
const CONSTITUTION_SUBMODULE = "submodules/constitution"

// Governance files that must exist inside the Constitution submodule.
const GOVERNANCE_FILES = ["Constitution.md", "CLAUDE.md", "AGENTS.md"] as const

// Mandate sections the plugin enforces presence/awareness of.
const MANDATE_SECTIONS = ["§11.4.26", "§11.4.28", "§11.4.31", "§11.4.32"] as const

// --- Typed schemas (boundary validation) -------------------------------------

// triage-error catalog codes we emit (deterministic codes per rule 5).
type ConstitutionTriageCode =
  | "constitution_submodule_missing"
  | "constitution_governance_file_missing"
  | "constitution_mandate_section_missing"
  | "constitution_pointer_stale"

// pi-constitution:doctor tool parameters.
const DoctorParams = Type.Object({
  detail: Type.Optional(Type.Boolean()),
})

// --- Constitution self-detection ---------------------------------------------
// >>> pi-constitution:detection BEGIN
// Pure, dependency-free detection predicate written as plain JS on purpose: this
// plugin has no build step, and plugins/pi-constitution/detect.test.mjs extracts
// this region verbatim and drives it with a real-filesystem io adapter, so the
// shipped logic is exercised by a test rather than a re-implementation.
//
// Why self-detection exists: when the working project *is* the Constitution, the
// repository root is the canonical root and there is no `submodules/constitution`
// — canon §11.4.28(C) forbids an owned hub/engine from nesting the constitution.
// Demanding the nested submodule there is a false alarm.
const DETECT_CANONICAL_TRIAD = ["Constitution.md", "CLAUDE.md", "AGENTS.md"]
const DETECT_CANON_INDEX = "constitution_index.yaml"
const DETECT_SUBMODULE_REL = "submodules/constitution"
const DETECT_LEGACY_REL = "constitution"
// Canonical-corpus corroboration: the canon file is ~2.28 MB with ~2_950
// anchor-bearing lines; a consuming project's own Constitution.md copy is one to
// two orders of magnitude smaller (measured in this fleet: 2.4 KB / 42 KB /
// 60 KB, 3 / 62 / 176 anchor-bearing lines). This measures "this root holds the
// full canonical anchor corpus", not a filename guess.
const DETECT_ANCHOR_NEEDLE = "§11.4."
const DETECT_ANCHOR_MIN = 500

const DETECT_SUBMODULES_DIR = "submodules"

// Does `base` hold the full canonical triad?
async function detectHasTriadAt(base, io) {
  for (const f of DETECT_CANONICAL_TRIAD) {
    if (!(await io.fileExists(`${base}/${f}`))) return false
  }
  return true
}

// Lexically collapse `.`, `..` and repeated/trailing slashes of an ABSOLUTE path
// (no filesystem access, symlinks untouched). Non-absolute input is returned as is.
function detectNormalizePath(p) {
  if (p.length === 0 || p[0] !== "/") return p
  const out = []
  for (const seg of p.split("/")) {
    if (seg === "" || seg === ".") continue
    if (seg === "..") out.pop()
    else out.push(seg)
  }
  return "/" + out.join("/")
}

function detectParent(p) {
  const up = p.replace(/\/[^/]*$/, "")
  return up === "" ? "/" : up
}

function detectJoin(dir, rel) {
  return dir === "/" ? `/${rel}` : `${dir}/${rel}`
}

// GIT_CEILING_DIRECTORIES as git reads it: colon-separated; only absolute entries
// count (normalised lexically; git also resolves symlinks of entries, which is
// declared out of scope in SPEC 5.3.1).
function detectCeilings(raw) {
  if (typeof raw !== "string" || raw === "") return []
  return raw.split(":").filter((e) => e.length > 0 && e[0] === "/").map(detectNormalizePath)
}

// Does `dir` hold a .git entry? Pi 1.8.0 findGitRepoRoot parity (existsSync, which
// FOLLOWS symlinks; dist/core/package-manager.js:293-305): a .git directory or file of
// any content counts, a dangling .git symlink does not (git skips it too).
async function detectHasGitEntry(dir, io) {
  return (await io.realPath(detectJoin(dir, ".git"))) !== null
}

// The nearest ancestor-or-self of `start` holding a .git entry. A ceiling directory
// that is a PROPER ancestor of `start` is never examined and ends the search (git
// discovery). null when there is none.
async function detectNearestHolder(start, ceilings, io) {
  for (let d = start; ; d = detectParent(d)) {
    if (d !== start && ceilings.includes(d)) return null
    if (await detectHasGitEntry(d, io)) return d
    if (d === "/") return null
  }
}

// Root resolution contract: plugins/pi-constitution/SPEC.md section 5.3.
// The git anchor is the nearest holder of `origin` (SPEC 5.3.3 item 2). No HOME bound
// and no depth cap: Pi has neither. Returns null when there is no anchor.
async function detectGitAnchor(origin, io) {
  return detectNearestHolder(origin, detectCeilings(await io.envValue("GIT_CEILING_DIRECTORIES")), io)
}

// git's config parser, for the one question asked here: the values of every key
// matching ^submodule\..*\.path$ in a .gitmodules text, as `git config -f <file>
// --get-regexp` reports them. Mirrors git config.c (config_parse, get_base_var,
// get_extended_base_var, get_value, parse_value; git 2.53.0 keeps the whitespace
// characters inside an unquoted value verbatim and drops leading and trailing ones): a
// UTF-8 BOM is skipped, CRLF reads as LF, isspace is space/tab/LF/CR, a section is [name] (letters, digits, '-', '.',
// lowercased) or [name "sub"] with the ']' right after the closing quote, a key starts
// with a letter and holds letters, digits and '-', a value mixes quoted and unquoted
// parts, the only escapes are \n \t \b \\ \" and backslash-newline, and '#' or ';'
// outside quotes starts a comment. ANY syntax error makes git reject the WHOLE file:
// the result is then null (nothing is registered). `include` is not followed (git does
// not follow it for -f either).
function detectGitmodulesPaths(text) {
  if (typeof text !== "string") return null
  let i = text.charCodeAt(0) === 0xfeff ? 1 : 0
  let eof = false
  const next = () => {
    if (i >= text.length) {
      eof = true
      return "\n"
    }
    const c = text[i++]
    if (c === "\r" && text[i] === "\n") return text[i++]
    return c
  }
  const isSpace = (c) => c === " " || c === "\t" || c === "\n" || c === "\r"
  const isKeyChar = (c) => /^[A-Za-z0-9-]$/.test(c)
  const paths = []
  let section = ""
  let comment = false
  for (;;) {
    let c = next()
    if (c === "\n") {
      if (eof) return paths
      comment = false
      continue
    }
    if (comment || isSpace(c)) continue
    if (c === "#" || c === ";") {
      comment = true
      continue
    }
    if (c === "[") {
      section = ""
      for (;;) {
        c = next()
        if (eof) return null
        if (c === "]") break
        if (isSpace(c)) {
          do {
            if (c === "\n") return null
            c = next()
          } while (isSpace(c))
          if (c !== '"') return null
          section += "."
          for (;;) {
            c = next()
            if (c === "\n") return null
            if (c === '"') break
            if (c === "\\") {
              c = next()
              if (c === "\n") return null
            }
            section += c
          }
          if (next() !== "]") return null
          break
        }
        if (!isKeyChar(c) && c !== ".") return null
        section += c.toLowerCase()
      }
      if (section === "") return null
      continue
    }
    if (!/^[A-Za-z]$/.test(c)) return null
    let name = c.toLowerCase()
    for (;;) {
      c = next()
      if (eof || !isKeyChar(c)) break
      name += c.toLowerCase()
    }
    while (c === " " || c === "\t") c = next()
    let value = null
    if (c !== "\n") {
      if (c !== "=") return null
      value = ""
      let quote = false
      let inComment = false
      let pending = ""
      for (;;) {
        c = next()
        if (c === "\n") {
          if (quote) return null
          break
        }
        if (inComment) continue
        if (isSpace(c) && !quote) {
          if (value.length > 0) pending += c
          continue
        }
        if (!quote && (c === ";" || c === "#")) {
          inComment = true
          continue
        }
        value += pending
        pending = ""
        if (c === "\\") {
          c = next()
          if (c === "\n") continue
          if (c === "t") c = "\t"
          else if (c === "b") c = "\b"
          else if (c === "n") c = "\n"
          else if (c !== "\\" && c !== '"') return null
          value += c
          continue
        }
        if (c === '"') {
          quote = !quote
          continue
        }
        value += c
      }
    }
    const key = section === "" ? name : `${section}.${name}`
    if (value !== null && /^submodule\.[\s\S]*\.path$/.test(key)) paths.push(value)
  }
}

// Is `rel` (relative to the anchor) registered in the anchor's .gitmodules? An
// unreadable, absent or (for git) invalid file means "not registered".
async function detectRegistered(anchor, rel, io) {
  const paths = detectGitmodulesPaths(await io.readText(detectJoin(anchor, ".gitmodules")))
  return paths !== null && paths.some((v) => v.replace(/\/+$/, "") === rel)
}

// `real` strictly below `base` (both physical)? The path below it, else null.
function detectBelow(real, base) {
  if (base === "/") return real === "/" ? null : real.slice(1)
  return real.indexOf(`${base}/`) === 0 ? real.slice(base.length + 1) : null
}

// SPEC 5.3.3 item 5: ownership is decided by git's facts about the binding's PHYSICAL
// path (symlinks resolved), never by its spelling (review r2 class: "a binding whose
// ownership differs from what git itself says is wrongly reported bound"). Let H be the
// nearest .git holder of that path (ceilings honoured, as git does):
//   vendored  : H is the anchor and no directory between them is named .git (git never
//               treats the inside of a .git directory as work-tree content);
//   submodule : H is the binding itself, the nearest holder ABOVE it is the anchor, and
//               the anchor's .gitmodules (git's parser) registers its physical path.
// Anything else is not owned: another repository holds it (a nested clone, or a
// registered submodule that vendors a copy: D9), it lies outside the work tree, or an
// input is unresolvable (fail toward missing). With no anchor there is no work tree:
// owned only when the binding lies inside its binder directory with no holder at all.
async function detectOwned(binding, anchor, io) {
  const ceilings = detectCeilings(await io.envValue("GIT_CEILING_DIRECTORIES"))
  const real = await io.realPath(binding)
  if (typeof real !== "string") return false
  if (anchor === null) {
    const rel = binding.endsWith(`/${DETECT_SUBMODULE_REL}`) ? DETECT_SUBMODULE_REL : DETECT_LEGACY_REL
    const realBinder = await io.realPath(binding.slice(0, binding.length - rel.length - 1) || "/")
    if (typeof realBinder !== "string" || detectBelow(real, realBinder) === null) return false
    return (await detectNearestHolder(real, ceilings, io)) === null
  }
  const realAnchor = await io.realPath(anchor)
  if (typeof realAnchor !== "string") return false
  const below = detectBelow(real, realAnchor)
  if (below === null || below.split("/").includes(".git")) return false
  const holder = await detectNearestHolder(real, ceilings, io)
  if (holder === realAnchor) return true
  if (holder !== real) return false
  if ((await detectNearestHolder(detectParent(real), ceilings, io)) !== realAnchor) return false
  return detectRegistered(realAnchor, below, io)
}

// Which owned binding layout does `dir` hold? "submodule" | "legacy" | null.
// A directory named exactly `submodules` is never a LEGACY binder:
// X/submodules/constitution is the submodule-layout binding of X.
async function detectOwnedBindingKind(dir, anchor, io) {
  if ((await detectHasTriadAt(detectJoin(dir, DETECT_SUBMODULE_REL), io)) && (await detectOwned(detectJoin(dir, DETECT_SUBMODULE_REL), anchor, io))) return "submodule"
  if (dir.replace(/^.*\//, "") === DETECT_SUBMODULES_DIR) return null
  if ((await detectHasTriadAt(detectJoin(dir, DETECT_LEGACY_REL), io)) && (await detectOwned(detectJoin(dir, DETECT_LEGACY_REL), anchor, io))) return "legacy"
  return null
}

// { root, anchor }: SPEC 5.3.3. A non-string or non-absolute start is returned
// unchanged with no walk (out of scope, one defensive guard).
// Decisions (SPEC 5.3.4), each DEFAULT, adjustable:
//   D2  a directory holding its own triad does not stop the walk (only an owned binding does);
//   D3  when nothing binds, the root is the git anchor;
//   D4  superproject hop (continue above a submodule checkout's anchor): NOT implemented, owed, UNCONFIRMED;
//   D5  a non-git project with the cwd in a subdirectory reports missing (no anchor, root = cwd);
//   D7  GIT_CEILING_DIRECTORIES is honoured;
//   D8  at the root, an unowned binding (unregistered clone) does not count (behaviour change from 1.0.0).
//   D9  a binding vendored inside a REGISTERED submodule is not owned by the anchor (transitive
//       ownership: default pending operator decision; the safe side is missing).
async function detectResolve(start, io) {
  if (typeof start !== "string" || start === "" || start[0] !== "/") return { root: start, anchor: null }
  const origin = detectNormalizePath(start)
  const anchor = await detectGitAnchor(origin, io)
  if (anchor === null) return { root: origin, anchor }
  for (let p = origin; ; p = detectParent(p)) {
    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor }
    if (p === anchor || p === "/") return { root: anchor, anchor }
  }
}

async function findDetectRoot(start, io) {
  return (await detectResolve(start, io)).root
}

async function detectConstitution(startDir, io) {
  // Out of scope (SPEC 5.3.1): a non-string cwd never throws; String() also
  // converts a Symbol, which a template literal would not.
  const resolved = await detectResolve(typeof startDir === "string" ? startDir : String(startDir), io)
  const root = resolved.root
  const submodulePath = `${root}/${DETECT_SUBMODULE_REL}`
  const legacyPath = `${root}/${DETECT_LEGACY_REL}`
  const hasTriad = (base) => detectHasTriadAt(base, io)

  const rootTriad = await hasTriad(root)
  const submoduleTriad = await hasTriad(submodulePath)
  const legacyTriad = await hasTriad(legacyPath)
  const ownedKind = await detectOwnedBindingKind(root, resolved.anchor, io)
  const evidence = { rootTriad, submoduleTriad, legacyTriad, anchor: resolved.anchor, ownedKind }

  const result = {
    root,
    expectedSubmodule: submodulePath,
    legacyPath,
    // Closed set: "self" | "submodule:<path>" | "legacy:<path>" | "missing"
    // NOTE: keep this a plain literal. The detection predicate is extracted and
    // evaluated as plain JavaScript by plugins/pi-constitution/detect.test.mjs,
    // so TypeScript-only casts (`as string`) break that harness.
    state: "missing",
    path: null,
    evidence,
  }

  // A root that binds the constitution somewhere else is a CONSUMER, never the
  // canonical root. Decisive veto: dozens of consuming projects legitimately
  // carry their own root Constitution.md/CLAUDE.md/AGENTS.md (canon §11.4.35),
  // so the triad alone does not prove "this IS the canon".
  const bindsElsewhere = submoduleTriad || legacyTriad

  if (rootTriad) {
    const toplevel = await io.gitToplevel(root)
    let isGitRoot = toplevel != null && (await io.samePath(toplevel, root))
    let gitRootSource = isGitRoot ? "git-toplevel" : "none"
    // STRUCTURAL FALLBACK (hardening, 2026-12-03). The `git` probe is an
    // external subprocess: it can be unavailable, denied by a permission gate,
    // or return a differently-normalised (symlinked) path. Relying on it alone
    // made the self case collapse to "missing" and prompted the operator with
    // a false "Constitution submodule missing" confirm INSIDE the canon
    // itself. A `.git` entry at the root (directory, or a file for a work
    // tree / submodule checkout) proves this directory IS a work tree root
    // without any subprocess. The triad plus a canonical corpus already
    // distinguish the canon from a consumer.
    if (!isGitRoot) {
      const dotGit = await io.pathExists(`${root}/.git`)
      if (dotGit) {
        isGitRoot = true
        gitRootSource = ".git-entry"
      }
    }
    const anchorCount = await io.countMatchedLines(`${root}/Constitution.md`, DETECT_ANCHOR_NEEDLE)
    const hasIndex = await io.fileExists(`${root}/${DETECT_CANON_INDEX}`)
    const canonicalCorpus = hasIndex || anchorCount >= DETECT_ANCHOR_MIN
    Object.assign(evidence, { toplevel, isGitRoot, gitRootSource, anchorCount, hasIndex, canonicalCorpus, bindsElsewhere })
    if (!bindsElsewhere && isGitRoot && canonicalCorpus) {
      result.state = "self"
      result.path = root
      return result
    }
  }

  // A binding counts only when the anchor repository owns it (SPEC 5.3.3 item 5).
  if (ownedKind === "submodule") {
    result.state = `submodule:${submodulePath}`
    result.path = submodulePath
    return result
  }
  if (ownedKind === "legacy") {
    result.state = `legacy:${legacyPath}`
    result.path = legacyPath
    return result
  }
  return result
}

// One greppable line per state (closed set: self | submodule:<path> |
// legacy:<path> | missing) so a future check can assert on it.
function constitutionDiagnosisLine(d) {
  return `pi-constitution: state=${d.state} path=${d.path ?? d.expectedSubmodule}`
}

// Calm, non-alarming human wording. The `missing` wording is byte-identical to
// the historical text, so nothing downstream that greps for it changes.
function constitutionSummary(d) {
  if (d.state === "self") return `Constitution: self (canonical root at ${d.path})`
  if (d.state.indexOf("submodule:") === 0) return `Constitution: bound at ${d.path} (submodule layout)`
  if (d.state.indexOf("legacy:") === 0) return `Constitution: bound at ${d.path} (legacy layout)`
  return `Constitution submodule not found at ${d.expectedSubmodule}. Run: git submodule update --init ${DETECT_SUBMODULE_REL}`
}
// <<< pi-constitution:detection END

type DetectionIO = {
  fileExists: (path: string) => Promise<boolean>
  pathExists: (path: string) => Promise<boolean>
  gitToplevel: (root: string) => Promise<string | null>
  samePath: (a: string, b: string) => Promise<boolean>
  countMatchedLines: (path: string, needle: string) => Promise<number>
  readText: (path: string) => Promise<string | null>
  realPath: (path: string) => Promise<string | null>
  envValue: (name: string) => Promise<string | undefined>
}

type ConstitutionDetection = {
  root: string
  expectedSubmodule: string
  legacyPath: string
  state: string
  path: string | null
  evidence: Record<string, unknown>
}

function constitutionIo(pi: ExtensionAPI): DetectionIO {
  // File probes use node:fs directly, NOT `pi.exec("test"|"grep"|"readlink")`.
  // Why (production defect 2026-12-03): every probe was a subprocess that can be
  // denied by a permission gate, be rate-limited or simply fail under load; a
  // failed probe made `rootTriad` false, so the canon reported "missing" and the
  // operator was prompted "Proceed anyway (risking governance drift)?" INSIDE the
  // canon itself. Filesystem facts must not depend on a spawnable process.
  const realOrSelf = (p: string) => {
    try {
      return realpathSync(p)
    } catch {
      return p
    }
  }
  return {
    fileExists: async (path: string) => {
      try {
        return statSync(path).isFile()
      } catch {
        return false
      }
    },
    pathExists: async (path: string) => {
      try {
        lstatSync(path)
        return true
      } catch {
        return false
      }
    },
    gitToplevel: async (root: string) => {
      const r = await runCommand(pi, "git", ["-C", root, "rev-parse", "--show-toplevel"])
      const top = r.stdout.trim()
      return r.code === 0 && top !== "" ? top : null
    },
    samePath: async (a: string, b: string) => realOrSelf(a) === realOrSelf(b),
    countMatchedLines: async (path: string, needle: string) => {
      let text: string
      try {
        text = readFileSync(path, "utf8")
      } catch {
        return 0
      }
      let n = 0
      for (const line of text.split("\n")) if (line.includes(needle)) n += 1
      return n
    },
    readText: async (path: string) => {
      try {
        return readFileSync(path, "utf8")
      } catch {
        return null
      }
    },
    realPath: async (path: string) => {
      try {
        return realpathSync(path)
      } catch {
        return null
      }
    },
    // Root resolution reads GIT_CEILING_DIRECTORIES only (SPEC 5.3.1).
    envValue: async (name: string) => process.env[name],
  }
}

// --- Helpers -----------------------------------------------------------------

async function readFileSafe(pi: ExtensionAPI, path: string): Promise<string | null> {
  try {
    const result = await pi.exec("cat", [path], { timeout: 5_000 })
    if (result.code === 0) return result.stdout
    return null
  } catch {
    return null
  }
}

async function runCommand(
  pi: ExtensionAPI,
  cmd: string,
  args: string[],
  timeout = 10_000
): Promise<{ code: number; stdout: string; stderr: string }> {
  const result = await pi.exec(cmd, args, { timeout })
  return { code: result.code, stdout: result.stdout, stderr: result.stderr }
}

// --- Audit: validate the Constitution binding and governance files -----------

interface GovernanceFileInfo {
  present: boolean
  path: string
}

interface MandateSectionInfo {
  present: boolean
  foundIn: string[]
}

interface AuditResult {
  constitutionState: string
  constitutionPath: string | null
  expectedSubmodule: string
  diagnosis: string
  submodulePresent: boolean
  constitutionBound: boolean
  submoduleHead: string | null
  governanceFiles: Record<string, GovernanceFileInfo>
  mandateSections: Record<string, MandateSectionInfo>
  verified: string[]
  errors: { code: ConstitutionTriageCode; message: string }[]
}

function emptyMandates(): Record<string, MandateSectionInfo> {
  return Object.fromEntries(MANDATE_SECTIONS.map((s) => [s, { present: false, foundIn: [] }]))
}

async function auditConstitution(
  pi: ExtensionAPI,
  ctx: { cwd: string }
): Promise<AuditResult> {
  const errors: { code: ConstitutionTriageCode; message: string }[] = []
  const verified: string[] = []
  const detection = await detectConstitution(ctx.cwd, constitutionIo(pi))
  const diagnosis = constitutionDiagnosisLine(detection)
  const base = {
    constitutionState: detection.state,
    constitutionPath: detection.path,
    expectedSubmodule: detection.expectedSubmodule,
    diagnosis,
  }

  // 1. Binding. `self` (this project IS the canon), a bound submodule/legacy
  //    directory, or missing — the one genuine failure, unchanged wording.
  if (detection.state === "missing") {
    errors.push({
      code: "constitution_submodule_missing",
      message: `Constitution submodule not found at ${detection.expectedSubmodule}. Run: git submodule update --init ${CONSTITUTION_SUBMODULE}`,
    })
    return {
      ...base,
      submodulePresent: false,
      constitutionBound: false,
      submoduleHead: null,
      governanceFiles: {},
      mandateSections: emptyMandates(),
      verified,
      errors,
    }
  }

  const cPath = detection.path as string
  const isSelf = detection.state === "self"
  if (isSelf) verified.push(`Constitution self-detected: canonical root at ${cPath}`)
  else if (detection.state.indexOf("submodule:") === 0) verified.push(`Constitution submodule present at ${cPath}`)
  else verified.push(`Constitution legacy layout present at ${cPath}`)

  // 2. Bound HEAD.
  const headResult = await runCommand(pi, "git", ["-C", cPath, "rev-parse", "HEAD"])
  const submoduleHead = headResult.code === 0 ? headResult.stdout.trim() : null
  if (submoduleHead) verified.push(`Constitution HEAD: ${submoduleHead.slice(0, 12)}`)

  // 3. Governance files presence + mandate section awareness.
  const governanceFiles: Record<string, GovernanceFileInfo> = {}
  const mandateSections = emptyMandates()

  for (const file of GOVERNANCE_FILES) {
    const filePath = `${cPath}/${file}`
    const content = await readFileSafe(pi, filePath)
    const present = content !== null
    governanceFiles[file] = { present, path: filePath }
    if (present) {
      verified.push(`Governance file present: ${file}`)
      for (const section of MANDATE_SECTIONS) {
        const info = mandateSections[section]
        if (content.includes(section)) {
          info.present = true
          info.foundIn.push(file)
        }
      }
    } else {
      errors.push({
        code: "constitution_governance_file_missing",
        message: `Governance file missing: ${filePath}`,
      })
    }
  }

  // 4. Mandate section coverage report.
  for (const section of MANDATE_SECTIONS) {
    const info = mandateSections[section]
    if (info.present) verified.push(`Mandate section referenced: ${section} (in ${info.foundIn.join(", ")})`)
    else {
      errors.push({
        code: "constitution_mandate_section_missing",
        message: `Mandate section ${section} not found in any governance file`,
      })
    }
  }

  return {
    ...base,
    submodulePresent: detection.state.indexOf("submodule:") === 0,
    constitutionBound: true,
    submoduleHead,
    governanceFiles,
    mandateSections,
    verified,
    errors,
  }
}

function constitutionStatusText(result: AuditResult): string {
  const head = result.submoduleHead?.slice(0, 12) ?? "?"
  if (result.constitutionState === "self") return `Constitution: self (${head})`
  if (result.constitutionBound) return `Constitution bound (${head})`
  return `Constitution: ${result.errors.length} issue(s)`
}

function formatAudit(result: AuditResult, detection?: ConstitutionDetection): string {
  const lines: string[] = []
  lines.push(`## pi-constitution audit`)
  lines.push(`- ${result.diagnosis}`)
  lines.push(`- ${constitutionSummary({ state: result.constitutionState, path: result.constitutionPath, expectedSubmodule: result.expectedSubmodule })}`)
  if (detection) {
    const ev = detection.evidence
    lines.push(
      `- Evidence: root-triad=${ev.rootTriad} git-root=${ev.isGitRoot ?? "n/a"} anchor-lines=${ev.anchorCount ?? "n/a"} index=${ev.hasIndex ?? "n/a"} legacy=${ev.legacyTriad}`
    )
  }
  if (result.submoduleHead) lines.push(`- HEAD: ${result.submoduleHead.slice(0, 12)}`)
  for (const [file, info] of Object.entries(result.governanceFiles)) {
    lines.push(`- Governance ${file}: ${info.present ? "present" : "MISSING"}`)
  }
  for (const [section, info] of Object.entries(result.mandateSections)) {
    lines.push(`- Mandate ${section}: ${info.present ? `present (${info.foundIn.join(", ")})` : "MISSING"}`)
  }
  if (result.errors.length > 0) {
    lines.push("")
    lines.push(`### Errors (${result.errors.length})`)
    for (const err of result.errors) {
      lines.push(`- [${err.code}] ${err.message}`)
    }
  } else if (result.constitutionState === "self") {
    lines.push("")
    lines.push("Constitution governance is healthy (canonical root, no nested submodule required).")
  } else {
    lines.push("")
    lines.push("Constitution governance is healthy.")
  }
  return lines.join("\n")
}

// --- Extension entrypoint ----------------------------------------------------

export default async function (pi: ExtensionAPI): Promise<void> {
  // --- session_start: validate Constitution binding presence -----------------
  pi.on("session_start", async (_event, ctx) => {
    const detection = await detectConstitution(ctx.cwd, constitutionIo(pi))
    const result = await auditConstitution(pi, ctx)

    // Shame-compatible status from validated data (rule 2).
    ctx.ui.setStatus("constitution", constitutionStatusText(result))

    // Report result as a session message so it's visible in the transcript.
    pi.sendMessage({
      customType: "pi-constitution.audit",
      content: formatAudit(result, detection),
      display: true,
      details: {
        plugin: PLUGIN_NAME,
        version: PLUGIN_VERSION,
        state: result.constitutionState,
        diagnosis: result.diagnosis,
        errorCount: result.errors.length,
        verifiedCount: result.verified.length,
      },
    })

    // Surface each failure as a deterministic triage code.
    for (const err of result.errors) {
      pi.sendMessage({
        customType: "pi-constitution.triage",
        content: `Constitution triage: ${err.code} — ${err.message}`,
        display: true,
        details: {
          code: err.code,
          layer: "extension",
          cause: err.message,
          nextCommand: `pi-constitution-doctor`,
        },
      })
    }
  })

  // --- tool_call: guard Constitution-relevant operations ---------------------
  pi.on("tool_call", async (event, ctx) => {
    if (!isToolCallEventType("bash", event)) return

    const cmd = event.input.command
    if (typeof cmd !== "string" || cmd.trim() === "") return

    // Only intercept commands that reference the Constitution submodule or
    // governance files.
    if (
      !cmd.includes(CONSTITUTION_SUBMODULE) &&
      !cmd.includes("Constitution.md") &&
      !cmd.includes("CLAUDE.md") &&
      !cmd.includes("AGENTS.md") &&
      !cmd.includes("pi-constitution")
    ) {
      return
    }

    // A missing nested submodule is only a real defect when this project is a
    // CONSUMER. `self` = the repo root IS the canonical root (canon §11.4.28(C)
    // forbids a nested constitution there); a `submodule:`/`legacy:` binding is
    // present. Neither case may warn or prompt.
    const detection = await detectConstitution(ctx.cwd, constitutionIo(pi))
    if (detection.state === "self" || detection.path !== null) return

    // Peer-gate: ask the user whether to proceed or abort.
    const cPath = detection.expectedSubmodule
    const proceed = await ctx.ui.confirm(
      "Constitution submodule missing",
      `Constitution submodule not present at ${cPath}.\n\nCommand: ${cmd}\n\nProceed anyway (risking governance drift)?`,
      { blockedKind: "permission" }
    )
    if (!proceed) {
      return { block: true, reason: `Constitution submodule missing at ${cPath}; bind it first (git submodule update --init ${CONSTITUTION_SUBMODULE})` }
    }
  })

  // --- Custom tool: pi-constitution:doctor ----------------------------------
  pi.registerTool({
    name: "pi-constitution-doctor",
    label: "Constitution Doctor",
    description: "Run a full Constitution governance audit: binding state (self/submodule/legacy/missing), governance files, mandate sections.",
    parameters: DoctorParams,
    execute: async (_toolCallId, _params, _signal, _onUpdate, ctx) => {
      const detection = await detectConstitution(ctx.cwd, constitutionIo(pi))
      const result = await auditConstitution(pi, ctx)
      return {
        isError: result.errors.length > 0,
        content: [{ type: "text", text: formatAudit(result, detection) }],
        structuredContent: {
          plugin: PLUGIN_NAME,
          version: PLUGIN_VERSION,
          state: result.constitutionState,
          diagnosis: result.diagnosis,
          detection,
          submodulePresent: result.submodulePresent,
          constitutionBound: result.constitutionBound,
          submoduleHead: result.submoduleHead,
          errorCount: result.errors.length,
          verifiedCount: result.verified.length,
          errors: result.errors,
          governanceFiles: result.governanceFiles,
          mandateSections: result.mandateSections,
          verified: result.verified,
        },
      }
    },
  })
}

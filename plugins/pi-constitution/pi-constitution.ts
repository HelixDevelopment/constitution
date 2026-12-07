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

const DETECT_WALKUP_MAX_DEPTH = 16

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

// Resolve the project root from an arbitrary cwd (BUG 1, 2026-12-07). Walking up
// from cwd (after lexical normalisation), the walk stops at the FIRST directory
// (self included) that is any of: a project root holding a `.git` entry (file or
// directory); a directory holding the canonical triad itself; or a directory
// that BINDS the constitution (`submodules/constitution`, or `constitution/`
// holding the triad). A binder counts only when it is the start dir, holds its
// own `.git`, or has a `.git` in an ancestor strictly below $HOME within the
// 16-level cap: this keeps a monorepo package that binds its own constitution
// (found before the outer `.git`) while a plain parent folder that merely holds
// a canon checkout (e.g. ~/Projects) is NOT adopted as this project's binding.
// A `submodules/` directory is never itself a binder via its `constitution/`
// child (that child is the submodule of the project above it). The order of the
// three stop rules within ONE directory cannot change the result (all return
// that directory); across directories the nearest one wins. Lexical walk only
// (no symlink resolution), so a symlinked path never escapes to its link
// target's parents. Bounded by depth (the start dir plus 15 ancestors), never
// checks or crosses $HOME (compared lexically AND by real path) or "/", and
// falls back to the (normalised) START dir when nothing is found. A non-string or empty
// start is returned unchanged. With no usable $HOME (unset, empty, "/", relative) there
// is NO walk-up at all: the start dir is the root.
async function findDetectRoot(start, io) {
  if (typeof start !== "string" || start === "") return start
  const home = typeof process !== "undefined" && process.env && process.env.HOME ? detectNormalizePath(process.env.HOME) : null
  // `origin` is the normalised start; every fallback returns it (never the raw
  // string), so a trailing "/" or "//" never leaks into the reported root.
  let p = start.length > 1 ? detectNormalizePath(start) : start
  const origin = p
  // R4-1: without a usable HOME (unset, empty, "/", relative, or one that
  // normalises to "/") the HOME bound cannot be enforced, so a dotfiles .git at the
  // real home would make ~/Projects look like a binder. No walk-up then: the start
  // directory is the root (conservative-safe; missing unless it holds the layout itself).
  if (!home || home === "/" || home[0] !== "/") return origin
  const isHome = async (d) => d === home || (await io.samePath(d, home))
  for (let i = 0; i < DETECT_WALKUP_MAX_DEPTH; i++) {
    if (p === "" || p === "/") return origin
    if (await isHome(p)) return origin
    const ownGit = await io.pathExists(`${p}/.git`)
    const underSubmodulesDir = /\/submodules$/.test(p)
    const binds =
      (await detectHasTriadAt(`${p}/${DETECT_SUBMODULE_REL}`, io)) ||
      (!underSubmodulesDir && (await detectHasTriadAt(`${p}/${DETECT_LEGACY_REL}`, io)))
    if (binds) {
      if (i === 0 || ownGit) return p
      // A binder without its own .git counts only inside a git work tree.
      let q = p.replace(/\/[^/]*$/, "")
      for (let k = i + 1; k < DETECT_WALKUP_MAX_DEPTH && q !== "" && q !== "/"; k++) {
        if (await isHome(q)) break
        if (await io.pathExists(`${q}/.git`)) return p
        q = q.replace(/\/[^/]*$/, "")
      }
    }
    if (ownGit) return p
    if (await detectHasTriadAt(p, io)) return p
    const up = p.replace(/\/[^/]*$/, "")
    if (up === p) return origin
    p = up
  }
  return origin
}

async function detectConstitution(startDir, io) {
  const root = await findDetectRoot(startDir, io)
  const submodulePath = `${root}/${DETECT_SUBMODULE_REL}`
  const legacyPath = `${root}/${DETECT_LEGACY_REL}`
  const hasTriad = (base) => detectHasTriadAt(base, io)

  const rootTriad = await hasTriad(root)
  const submoduleTriad = await hasTriad(submodulePath)
  const legacyTriad = await hasTriad(legacyPath)
  const evidence = { rootTriad, submoduleTriad, legacyTriad }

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

  if (submoduleTriad) {
    result.state = `submodule:${submodulePath}`
    result.path = submodulePath
    return result
  }
  if (legacyTriad) {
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

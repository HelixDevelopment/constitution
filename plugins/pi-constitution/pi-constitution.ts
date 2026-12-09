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
// - pi.exec for shell commands (reading governance files)
// - pi.sendMessage for session messages
// - pi.on("session_start") / pi.on("tool_call") lifecycle hooks
// Outside that API, by design: node:fs for the detection probes and
// node:child_process execFile for git (detection and the bound HEAD), because the
// detection region sets git's whole environment, which pi.exec cannot.
//
// Failures are reported via validated data (ctx.ui.setStatus + sendMessage),
// not model prose (best-practices-pi-extension rule 2).

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"
import { Type } from "@sinclair/typebox"
import { isToolCallEventType } from "@earendil-works/pi-coding-agent"
import { execFile, spawn } from "node:child_process"
import { readFileSync, realpathSync, statSync } from "node:fs"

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
// discovery). null when there is none. The loop ends where the parent of a path is the
// path itself, so it is bounded for any input, not only for an absolute one.
async function detectNearestHolder(start, ceilings, io) {
  for (let d = start; ; d = detectParent(d)) {
    if (d !== start && ceilings.includes(d)) return null
    if (await detectHasGitEntry(d, io)) return d
    if (detectParent(d) === d) return null
  }
}

// Root resolution contract: plugins/pi-constitution/SPEC.md section 5.3.
// The git anchor is the nearest holder of `origin` (SPEC 5.3.3 item 2). No HOME bound
// and no depth cap: Pi has neither. Returns null when there is no anchor.
async function detectGitAnchor(origin, io) {
  return detectNearestHolder(origin, detectCeilings(await io.envValue("GIT_CEILING_DIRECTORIES")), io)
}

// ---- git, asked directly (review r3 class: "the code's idea of which repository holds
// a path, and of what that repository registers, differs from git's facts") ----------
// Which repository holds a path is ASKED of git, not re-derived from .git entries: a
// bare repository planted in a work tree, an empty or invalid .git, a .git that git
// refuses, core.worktree, dubious ownership and exported GIT_* variables all change
// git's answer in ways a .git-entry scan cannot see. The environment git runs with keeps
// the two discovery inputs of the contract (SPEC 5.3.1) and drops every other GIT_*
// variable (GIT_DIR, GIT_WORK_TREE, GIT_CONFIG_* and the rest would redirect discovery);
// LC_ALL=C (and no LANGUAGE) pins the message the "no repository" test below reads.
// GIT_NO_LAZY_FETCH=1 (review r5 NEW-A): on a partial clone, an object that
// `rev-parse HEAD^{commit}` reads, or a tree `ls-files` needs to expand a sparse index,
// would otherwise be fetched from the promisor remote, and that fetch runs the command
// the repository's config names (remote.<name>.uploadpack and the like). git 2.44 and
// later honour the variable; an older git ignores it (SPEC 5.3.3, known limits).
const DETECT_GIT_ENV_KEEP = ["GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM"]
function detectGitEnv(env) {
  const out = {}
  for (const k of Object.keys(env || {})) {
    if (k.indexOf("GIT_") === 0 && !DETECT_GIT_ENV_KEEP.includes(k)) continue
    if (k === "LANGUAGE") continue
    out[k] = env[k]
  }
  out.LC_ALL = "C"
  out.GIT_NO_LAZY_FETCH = "1"
  return out
}

// Run git in `dir`. safe.bareRepository=explicit: a bare repository planted inside a work
// tree is never used (review r3 F1); core.fsmonitor=false: `git ls-files` would otherwise
// run the hook command the repository's config names. io.runGit returns null when git
// cannot be started, else { code, stdout, stderr } (code null: killed, timed out or a
// whole answer over the adapter's buffer). With `head` (bytes), the adapter reads at most
// that much of the answer: when git prints more it stops reading, ends git and returns
// { code: null, stopped: true, stdout } with exactly the first `head` bytes (review r6
// NEW-F: a stopped read is the answer's beginning, never an unanswered question).
async function detectGit(dir, args, io, head) {
  const argv = ["-c", "safe.bareRepository=explicit", "-c", "core.fsmonitor=false", "-C", dir, ...args]
  const env = detectGitEnv(await io.environ())
  return head === undefined ? io.runGit(argv, env) : io.runGit(argv, env, head)
}

// git's answer for `dir`, closed set: null (git unavailable) | "none" (git finds no
// repository) | "refused" (git found one and will not use it: a dangling or invalid
// gitfile, a bare repository, dubious ownership, a .git directory itself, an unreadable
// answer) | { top, gitDir } (physical work-tree root and absolute git directory).
async function detectGitRepo(dir, io) {
  const r = await detectGit(dir, ["rev-parse", "--show-toplevel", "--absolute-git-dir"], io)
  if (r === null) return null
  if (r.code !== 0) return /not a git repository \(or any/.test(r.stderr || "") ? "none" : "refused"
  const lines = r.stdout.split("\n")
  if (lines.length !== 3 || lines[2] !== "" || lines[0] === "" || lines[1] === "") return "refused"
  return { top: lines[0], gitDir: lines[1] }
}

function detectIsRepo(r) {
  return r !== null && typeof r === "object"
}

// The commit HEAD names in `dir`, as git resolves it through the same seam (no planted
// bare repository, no exported GIT_DIR): one full object name, else null (unborn HEAD,
// HEAD naming a non-commit, git refusing or unavailable, an unreadable answer).
async function detectBoundHead(dir, io) {
  const r = await detectGit(dir, ["rev-parse", "--verify", "--quiet", "HEAD^{commit}"], io)
  return r !== null && r.code === 0 && /^(?:[0-9a-f]{40}|[0-9a-f]{64})\n$/.test(r.stdout) ? r.stdout.slice(0, -1) : null
}

// git's config parser, for a .gitmodules text: every key=value entry in file order, as
// `git config -f <file> --list` would read it ({ key, value }, value null for a key with
// no '='). Mirrors git config.c (config_parse, get_base_var, get_extended_base_var,
// get_value, parse_value; git 2.53.0 keeps the whitespace characters inside an unquoted
// value verbatim and drops leading and trailing ones): a UTF-8 BOM is skipped, CRLF reads
// as LF, isspace is space/tab/LF/CR, a section is [name] (letters, digits, '-', '.',
// lowercased) or [name "sub"] with the ']' right after the closing quote, a key starts
// with a letter and holds letters, digits and '-', a value mixes quoted and unquoted
// parts, the only escapes are \n \t \b \\ \" and backslash-newline, and '#' or ';'
// outside quotes starts a comment. git hands keys and values on as C strings, so both are
// cut at the first NUL (measured: [submodule "a.path\0x"] update = p maps path p). ANY
// syntax error makes git reject the WHOLE file: the result is then null. `include` is not
// followed (git does not follow it for .gitmodules either).
function detectConfigEntries(text) {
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
  const cut = (s) => (s.indexOf("\0") < 0 ? s : s.slice(0, s.indexOf("\0")))
  const entries = []
  let section = ""
  let comment = false
  for (;;) {
    let c = next()
    if (c === "\n") {
      if (eof) return entries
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
    entries.push({ key: cut(section === "" ? name : `${section}.${name}`), value: value === null ? null : cut(value) })
  }
}

// git's submodule code (submodule-config.c parse_config, git 2.53.0, reading the work-tree
// .gitmodules with overwrite on) for the one question asked here: which PATHS map to a
// submodule. Map path -> name, or null when git would fail the whole read (and so maps
// nothing). Ported rules: an entry is submodule.<name>.<item> with a non-empty name; a
// name with a ".." component ('/' or '\' separated) is skipped (check_submodule_name);
// the last path of a name wins and moving a name removes the mapping of its OLD path even
// when another name took that path since (cache_remove_path removes by path); a path
// starting with '-' is ignored; a valueless path, url, branch, ignore or update fails the
// read, so does an update other than none/checkout/rebase/merge (case-sensitive; '!cmd'
// dies) and a shallow or fetchRecurseSubmodules value git cannot parse. Stricter than git
// on purpose (declared, SPEC 5.3.4 "stricter-accepted-values"): numbers are accepted only
// as plain decimals of up to nine digits, so git's 0x1, 1k, +1 read as a failed read here
// (the safe side: nothing registered). A text holding U+FFFD is not read at all: Node
// decodes an invalid UTF-8 byte to U+FFFD, so the decoded path may name a different
// directory than the bytes git compares (safe side: nothing registered).
function detectSubmodulePathMap(text) {
  if (typeof text !== "string" || text.indexOf("\uFFFD") >= 0) return null
  const entries = detectConfigEntries(text)
  if (entries === null) return null
  const BOOL = /^(?:true|yes|on|false|no|off)$/i
  const INT = /^(?:0|[1-9][0-9]{0,8})$/
  const parses = (v) => v === null || v === "" || BOOL.test(v) || INT.test(v)
  const pathOf = new Map()
  const map = new Map()
  for (const { key, value } of entries) {
    if (key.indexOf("submodule.") !== 0) continue
    const dot = key.lastIndexOf(".")
    if (dot <= 9) continue
    const name = key.slice(10, dot)
    const item = key.slice(dot + 1)
    if (name === "" || name.split(/[/\\]/).includes("..")) continue
    if (item === "path") {
      if (value === null) return null
      if (value[0] === "-") continue
      if (pathOf.has(name)) map.delete(pathOf.get(name))
      pathOf.set(name, value)
      map.set(value, name)
    } else if (item === "url" || item === "branch" || item === "ignore") {
      if (value === null) return null
    } else if (item === "update") {
      if (value === null || !["none", "checkout", "rebase", "merge"].includes(value)) return null
    } else if (item === "shallow") {
      if (!parses(value)) return null
    } else if (item === "fetchrecursesubmodules") {
      if (!parses(value) && value !== "on-demand") return null
    }
  }
  return map
}

// `real` strictly below `base` (both physical)? The path below it, else null.
function detectBelow(real, base) {
  if (base === "/") return real === "/" ? null : real.slice(1)
  return real.indexOf(`${base}/`) === 0 ? real.slice(base.length + 1) : null
}

// SPEC 5.3.3 item 5: ownership is ASKED of git about the binding's PHYSICAL path
// (symlinks resolved), never derived from its spelling or from .git entries. The anchor
// and the binder are physical already: they lie on the path of the physical cwd (G3,
// detectResolve), and every prefix of a physical path is physical. Only the binding,
// which may itself be a symlink, is resolved here. Hand rules
// first (git's own rules, which git does not report): the binding is work-tree content
// STRICTLY below the anchor, with no directory named .git on the way (git never treats
// the inside of a .git directory as work-tree content). Then git, run in the anchor,
// must name the anchor as its work-tree root (H, git directory Hg), and git, run in the
// binding, must answer with a repository R:
//   vendored  : R's root is the anchor and R's git directory is Hg (the same top with
//               another git directory is a repository whose core.worktree points at
//               the anchor: not owned), and the anchor's index holds no gitlink at the
//               binding's path or at a directory between the anchor and the binding
//               (detectInGitlinkSlot: git treats such a path as a submodule slot);
//   submodule : R's root is the binding itself, git run in the binding's PARENT names the
//               anchor with Hg (no repository in between), the anchor's index holds a
//               gitlink (mode 160000) at exactly the binding's path (detectGitlinkPaths),
//               and git's submodule code maps that path (detectSubmodulePathMap of the
//               work-tree .gitmodules).
// Anything else is not owned: another repository holds it (a nested clone, or a
// registered submodule that vendors a copy: D9), git says "no repository" or refuses, or
// git is unavailable (fail toward missing). With no anchor there is no work tree: owned
// only when the binding lies inside its binder directory and git finds no repository.

// The paths of the gitlinks (mode 160000) in `git ls-files --stage -z` output. An entry
// is "<mode> <object> <stage>\t<path>" and only the path can hold a TAB, so the path is
// everything after the FIRST tab (review r5 NEW-B: a suffix test let a gitlink at
// "constitution/x\tconstitution" count as a gitlink at "constitution").
function detectGitlinkPaths(stdout) {
  const out = []
  for (const e of stdout.split("\0")) {
    const tab = e.indexOf("\t")
    if (e.indexOf("160000 ") === 0 && tab >= 0) out.push(e.slice(tab + 1))
  }
  return out
}

// Review r5 NEW-C: git treats a path at or below a gitlink of the anchor's index as a
// submodule slot ("is in submodule"), whether the submodule is checked out or not. With
// nothing checked out there, git run in the binding still names the anchor, so the
// vendored test also asks the index: a gitlink at the binding's path or at a directory
// between the anchor and the binding (an uninitialised holder: D9) means the files are
// not the anchor's content (a pathspec below the slot alone is not enough: git does not
// check its parents then). An answer git cannot give counts as a slot (fail toward
// missing).
// Review r6 NEW-F: one question per slot path, read bounded (DETECT_SLOT_HEAD). Every
// entry `ls-files` prints for `:(literal)<slot>` is the slot itself or lies below it, and
// the index is sorted, so the slot's own entries (a gitlink, its unmerged stages 1..3, or
// a sparse directory `<slot>/`) come before every entry below it. Reading only the
// beginning of the answer therefore decides the slot, however many files lie below it.
// Review r6 NEW-G: --sparse with sparse.expectFilesOutsideOfPatterns=true keeps a sparse
// directory as one `040000 ... <dir>/` entry instead of expanding it (expanding needs the
// tree object; with the tree absent git printed nothing and exited 0). A sparse
// directory at a slot path covers the binding: git cannot say what is inside it, so it
// counts as a slot. git older than 2.35 rejects --sparse: that is a non-zero exit, so
// every vendored binding reads missing there (SPEC 5.3.3, known limits).
const DETECT_SLOT_HEAD = 1 << 16
async function detectInGitlinkSlot(anchor, below, io) {
  const segs = below.split("/")
  const slots = segs.map((_, i) => segs.slice(0, i + 1).join("/"))
  for (const slot of slots) if (await detectSlotHeld(anchor, slot, io)) return true
  return false
}

// Is `slot` (a path below the anchor) a gitlink, an unmerged gitlink or a sparse
// directory in the anchor's index? true also when the question has no answer.
async function detectSlotHeld(anchor, slot, io) {
  const r = await detectGit(anchor, ["-c", "sparse.expectFilesOutsideOfPatterns=true", "ls-files", "--sparse", "--stage", "-z", "--full-name", "--", `:(literal)${slot}`], io, DETECT_SLOT_HEAD)
  if (r !== null && r.stopped === true) return detectSlotEntries(r.stdout, slot, true)
  if (r === null || r.code !== 0) return true
  return detectSlotEntries(r.stdout, slot, false)
}

// Decide a slot from `ls-files --sparse --stage -z` records. Only whole records count:
// the text after the last NUL is empty for a whole answer and a cut record for a stopped
// read (a whole answer that does not end in NUL is unreadable: a slot). In a stopped
// read the slot is decided "not held" only once a record below the slot has been read,
// because the slot's own entries sort before it; otherwise the read stopped too early to
// tell (a slot).
function detectSlotEntries(stdout, slot, stopped) {
  const recs = stdout.split("\0")
  if (recs.pop() !== "" && !stopped) return true
  const pathOf = (e) => e.slice(e.indexOf("\t") + 1)
  const at = recs.filter((e) => pathOf(e) === slot || pathOf(e) === `${slot}/`)
  if (detectGitlinkPaths(at.join("\0")).some((p) => p === slot)) return true
  if (at.some((e) => e.indexOf("040000 ") === 0)) return true
  return stopped && at.length === recs.length
}

async function detectOwned(binding, anchor, io) {
  const real = await io.realPath(binding)
  if (typeof real !== "string") return false
  if (anchor === null) {
    const rel = binding.endsWith(`/${DETECT_SUBMODULE_REL}`) ? DETECT_SUBMODULE_REL : DETECT_LEGACY_REL
    const binder = binding.slice(0, binding.length - rel.length - 1) || "/"
    if (detectBelow(real, binder) === null) return false
    return (await detectGitRepo(real, io)) === "none"
  }
  const below = detectBelow(real, anchor)
  if (below === null || below.split("/").includes(".git")) return false
  const host = await detectGitRepo(anchor, io)
  if (!detectIsRepo(host) || host.top !== anchor) return false
  const own = await detectGitRepo(real, io)
  if (!detectIsRepo(own)) return false
  if (own.top === anchor) return own.gitDir === host.gitDir && !(await detectInGitlinkSlot(anchor, below, io))
  if (own.top !== real) return false
  const par = await detectGitRepo(detectParent(real), io)
  if (!detectIsRepo(par) || par.top !== anchor || par.gitDir !== host.gitDir) return false
  const ls = await detectGit(anchor, ["ls-files", "--stage", "-z", "--full-name", "--", `:(literal)${below}`], io)
  if (ls === null || ls.code !== 0 || !detectGitlinkPaths(ls.stdout).includes(below)) return false
  const map = detectSubmodulePathMap(await io.readText(detectJoin(anchor, ".gitmodules")))
  return map !== null && map.has(below)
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

// { root, anchor, origin }: SPEC 5.3.3. A non-string or non-absolute start is returned
// unchanged with no walk (out of scope, one defensive guard). The walk starts at the
// PHYSICAL cwd (G3): the start as realpath(3) resolves it, symlinks and `..` in order, the
// directory chdir and git resolve it to. A start that does not resolve (absent, a dangling
// symlink, a loop, no search permission) names no directory: { unresolved: true }, no walk,
// and the root is the start normalised for the report.
// Decisions (SPEC 5.3.4), each DEFAULT, adjustable:
//   D2  a directory holding its own triad does not stop the walk (only an owned binding does);
//   D3  when nothing binds, the root is the git anchor;
//   D4  superproject hop (continue above a submodule checkout's anchor): NOT implemented, owed, UNCONFIRMED;
//   D5  a non-git project with the cwd in a subdirectory reports missing (no anchor, root = cwd);
//   D7  GIT_CEILING_DIRECTORIES is honoured;
//   D8  at the root, an unowned binding (unregistered clone) does not count (behaviour change from 1.0.0).
//   D9  a binding vendored inside a REGISTERED submodule is not owned by the anchor (transitive
//       ownership; operator decision 2026-12-08: keep the safe side, missing).
//   G3  the walk starts at the physical cwd (operator decision 2026-12-08).
async function detectResolve(start, io) {
  if (typeof start !== "string" || start === "" || start[0] !== "/") return { root: start, anchor: null, origin: null }
  const origin = await io.realPath(start)
  if (typeof origin !== "string") return { root: detectNormalizePath(start), anchor: null, origin: null, unresolved: true }
  const anchor = await detectGitAnchor(origin, io)
  if (anchor === null) return { root: origin, anchor, origin }
  for (let p = origin; ; p = detectParent(p)) {
    if ((await detectOwnedBindingKind(p, anchor, io)) !== null) return { root: p, anchor, origin }
    if (p === anchor || detectParent(p) === p) return { root: anchor, anchor, origin }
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

  // A non-absolute root (a relative, empty or non-string cwd) is out of scope: missing,
  // with NO probe at all. A relative path would be resolved against the process's own
  // cwd, which is not the session's (review r3 F6).
  if (root.length === 0 || root[0] !== "/") {
    const evidence = { rootTriad: false, submoduleTriad: false, legacyTriad: false, anchor: null, ownedKind: null, outOfScope: true }
    return { root, expectedSubmodule: submodulePath, legacyPath, state: "missing", path: null, evidence }
  }

  // A cwd that does not resolve names no directory (G3, SPEC 5.3.3 item 1): missing, with
  // no probe at all.
  if (resolved.unresolved === true) {
    const evidence = { rootTriad: false, submoduleTriad: false, legacyTriad: false, anchor: null, ownedKind: null, cwdUnresolved: true }
    return { root, expectedSubmodule: submodulePath, legacyPath, state: "missing", path: null, evidence }
  }

  const rootTriad = await hasTriad(root)
  const submoduleTriad = await hasTriad(submodulePath)
  const legacyTriad = await hasTriad(legacyPath)

  // git, run in the session cwd itself, must not refuse it (round 4). The walk passes a
  // directory with no .git entry, so a bare repository between the cwd and the anchor, or
  // a cwd inside a .git directory, leaves the anchor intact while git gives the cwd no work
  // tree at all; a cwd that is a regular file is no directory git can run in. Nothing is
  // bound and nothing is self then. "No repository" (an empty or invalid .git that git
  // skips) and an unavailable git do not change the result here.
  if ((await detectGitRepo(resolved.origin, io)) === "refused") {
    const evidence = { rootTriad, submoduleTriad, legacyTriad, anchor: resolved.anchor, ownedKind: null, cwdRefused: true }
    return { root, expectedSubmodule: submodulePath, legacyPath, state: "missing", path: null, evidence }
  }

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
    // git's three answers are read apart (round 4): a repository whose work-tree root is
    // this root (a physical path, G3) is a git root; "no repository" (an empty or invalid
    // .git git skips) and a refusal (dubious ownership, an invalid gitfile) are NOT,
    // whatever .git entry sits here.
    const repo = await detectGitRepo(root, io)
    const toplevel = detectIsRepo(repo) ? repo.top : null
    let isGitRoot = toplevel !== null && toplevel === root
    let gitRootSource = isGitRoot ? "git-toplevel" : "none"
    // STRUCTURAL FALLBACK (hardening, 2026-12-03), now only for git UNAVAILABLE (it
    // cannot be started: missing, denied by a permission gate). Relying on the probe
    // alone made the self case collapse to "missing" and prompted the operator with a
    // false "Constitution submodule missing" confirm INSIDE the canon itself. A `.git`
    // entry at the root (SPEC 5.3.3 item 2: a dangling .git symlink is none) then stands
    // in for git; the triad plus a canonical corpus distinguish the canon from a consumer.
    if (repo === null && (await detectHasGitEntry(root, io))) {
      isGitRoot = true
      gitRootSource = ".git-entry"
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

type GitRun = { code: number | null; stdout: string; stderr: string; stopped?: true }

type DetectionIO = {
  fileExists: (path: string) => Promise<boolean>
  countMatchedLines: (path: string, needle: string) => Promise<number>
  readText: (path: string) => Promise<string | null>
  realPath: (path: string) => Promise<string | null>
  envValue: (name: string) => Promise<string | undefined>
  runGit: (argv: string[], env: Record<string, string | undefined>, head?: number) => Promise<GitRun | null>
  environ: () => Promise<Record<string, string | undefined>>
}

type ConstitutionDetection = {
  root: string
  expectedSubmodule: string
  legacyPath: string
  state: string
  path: string | null
  evidence: Record<string, unknown>
}

function constitutionIo(): DetectionIO {
  // The bounded (head) read of runGit. Byte-exact: stdout is collected as Buffers and cut
  // at `head` bytes before decoding, so a stopped answer is exactly the beginning git
  // printed; stderr is kept to `head` bytes as well.
  function constitutionGitHead(argv: string[], env: Record<string, string | undefined>, head: number, resolve: (r: GitRun | null) => void) {
    let done = false
    const finish = (r: GitRun | null) => {
      if (done) return
      done = true
      clearTimeout(timer)
      resolve(r)
    }
    const out: Buffer[] = []
    const err: Buffer[] = []
    let outLen = 0
    let errLen = 0
    let stopped = false
    let timedOut = false
    const child = spawn("git", argv, { env, stdio: ["ignore", "pipe", "pipe"], windowsHide: true })
    const timer = setTimeout(() => {
      timedOut = true
      child.kill("SIGKILL")
    }, 5_000)
    child.on("error", (e: NodeJS.ErrnoException) => {
      if (e.code === "ENOENT" || e.code === "EACCES") return finish(null)
      finish({ code: null, stdout: "", stderr: "" })
    })
    child.stdout.on("data", (b: Buffer) => {
      if (stopped) return
      out.push(b)
      outLen += b.length
      if (outLen > head) {
        stopped = true
        child.kill("SIGKILL")
      }
    })
    child.stderr.on("data", (b: Buffer) => {
      if (errLen < head) err.push(b)
      errLen += b.length
    })
    child.on("close", (code: number | null, signal: string | null) => {
      const stderr = Buffer.concat(err).subarray(0, head).toString("utf8")
      if (stopped && !timedOut) return finish({ code: null, stopped: true, stdout: Buffer.concat(out).subarray(0, head).toString("utf8"), stderr })
      if (timedOut || signal !== null || code === null) return finish({ code: null, stdout: "", stderr: "" })
      finish({ code, stdout: Buffer.concat(out).toString("utf8"), stderr })
    })
  }

  // File probes use node:fs directly, NOT `pi.exec("test"|"grep"|"readlink")`.
  // Why (production defect 2026-12-03): every probe was a subprocess that can be
  // denied by a permission gate, be rate-limited or simply fail under load; a
  // failed probe made `rootTriad` false, so the canon reported "missing" and the
  // operator was prompted "Proceed anyway (risking governance drift)?" INSIDE the
  // canon itself. Filesystem facts must not depend on a spawnable process.
  // git itself runs through node:child_process execFile, not pi.exec: the detection
  // region sets git's whole environment (detectGitEnv drops GIT_DIR, GIT_WORK_TREE,
  // GIT_CONFIG_* and the rest), which pi.exec cannot do.
  return {
    fileExists: async (path: string) => {
      try {
        return statSync(path).isFile()
      } catch {
        return false
      }
    },
    // null: git cannot be started (not installed, not executable); { code: null }: killed,
    // timed out or the output overflowed; otherwise git's exit code and output.
    // With `head`: stdout is read up to `head` bytes; when git prints more, reading stops,
    // git is ended (SIGKILL to that one child) and the first `head` bytes come back as
    // { code: null, stopped: true }. A timeout or a signal from elsewhere stays { code: null }.
    runGit: (argv: string[], env: Record<string, string | undefined>, head?: number) =>
      new Promise<GitRun | null>((resolve) => {
        if (head !== undefined) return constitutionGitHead(argv, env, head, resolve)
        execFile("git", argv, { env, timeout: 5_000, maxBuffer: 1 << 20, encoding: "utf8", windowsHide: true }, (err, stdout, stderr) => {
          if (err === null) return resolve({ code: 0, stdout, stderr })
          const e = err as { code?: unknown; killed?: boolean; signal?: unknown }
          if (e.code === "ENOENT" || e.code === "EACCES") return resolve(null)
          if (typeof e.code === "number" && !e.killed && !e.signal) return resolve({ code: e.code, stdout, stderr })
          resolve({ code: null, stdout: "", stderr: "" })
        })
      }),
    environ: async () => ({ ...process.env }),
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
    // realpath(3): symlinks and `..` are taken in order, as chdir and git resolve a path.
    // realpathSync without .native collapses `..` lexically first, so <link>/.. would name
    // the link's own parent instead of its target's (detect.test.mjs k15).
    realPath: async (path: string) => {
      try {
        return realpathSync.native(path)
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
  const dio = constitutionIo()
  const detection = await detectConstitution(ctx.cwd, dio)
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

  // 2. Bound HEAD, through the detection region's git seam (review r3 F1: a plain
  //    `git -C <binding> rev-parse HEAD` reports the HEAD of a bare repository planted at
  //    the binding, and inherits an exported GIT_DIR).
  const submoduleHead = await detectBoundHead(cPath, dio)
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
    const detection = await detectConstitution(ctx.cwd, constitutionIo())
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
    const detection = await detectConstitution(ctx.cwd, constitutionIo())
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
      const detection = await detectConstitution(ctx.cwd, constitutionIo())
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

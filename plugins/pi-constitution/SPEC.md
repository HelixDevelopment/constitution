# pi-constitution — Technical Specification

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-11-26 |
| Last modified | 2026-12-09T00:00:00Z |
| Status | active |

## Table of contents

- [1. Extension identity](#1-extension-identity)
- [2. ExtensionAPI surface used](#2-extensionapi-surface-used)
  - [Not used (deliberately)](#not-used-deliberately)
- [3. Types](#3-types)
  - [3.1 Triase codes](#31-triase-codes)
  - [3.2 Collaboration packets](#32-collaboration-packets)
  - [3.3 Audit result](#33-audit-result)
  - [3.4 Custom tool: `pi-constitution-doctor`](#34-custom-tool-pi-constitution-doctor)
- [4. Event contracts](#4-event-contracts)
  - [4.1 `session_start`](#41-session_start)
  - [4.2 `tool_call` (bash)](#42-tool_call-bash)
- [5. Behavior specification](#5-behavior-specification)
  - [5.1 session_start flow](#51-session_start-flow)
  - [5.2 tool_call guard flow](#52-tool_call-guard-flow)
  - [5.3 Root resolution contract](#53-root-resolution-contract)
- [6. Error handling & triage codes](#6-error-handling-triage-codes)
- [7. Security & trust boundary](#7-security-trust-boundary)
- [8. Performance characteristics](#8-performance-characteristics)
- [9. Compliance with best-practices-pi-extension](#9-compliance-with-best-practices-pi-extension)

**Version:** 1.1.0 (unreleased, not tagged) · **Schema:** `pi.extension.v1` · **Status:** active

This document is the authoritative technical specification for the `pi-constitution`
Pi extension. It defines types, schemas, event contracts, tool definitions, and
behavioral rules precisely enough that a second implementation could be built
from it alone.

---

## 1. Extension identity

| Field | Value |
| --- | --- |
| Name | `pi-constitution` |
| Version | `1.1.0` (unreleased, not tagged; matches `plugin.json`) |
| Schema | `pi.extension.v1` |
| Entry point | `pi-constitution.ts` |
| Factory type | `ExtensionFactory = (pi: ExtensionAPI) => void \| Promise<void>` |
| Lifecycle hooks | `session_start`, `tool_call` |
| Custom tools | `pi-constitution-doctor` |

---

## 2. ExtensionAPI surface used

Only the documented Pi `ExtensionAPI` (release 1.6.1) is used. No private or
removed APIs.

| API member | Kind | Use |
| --- | --- | --- |
| `pi.on("session_start", handler)` | event | Audit Constitution binding at session start |
| `pi.on("tool_call", handler)` | event | Peer-gate Constitution-relevant bash commands |
| `pi.registerTool(def)` | registration | Register `pi-constitution-doctor` |
| `pi.exec(cmd, args, opts)` | execution | Run `cat` to read the governance files |
| `pi.sendMessage(msg)` | messaging | Emit audit + triage custom messages to transcript |
| `ctx.cwd` | property | Current working directory (string, not a function) |
| `ctx.ui.confirm(title, message, opts)` | UI | Peer-gate confirmation dialog |
| `ctx.ui.setStatus(key, text)` | UI | Shame-compatible status line |

Outside the ExtensionAPI, by design: the detection region (5.3) probes files with
`node:fs` and runs git with `node:child_process` `execFile`, because it sets git's
whole environment (5.3.3, "How git is asked"), which `pi.exec` cannot. Nothing in
the extension runs `test -d`.

### Not used (deliberately)

- `pi.cwd()` — does not exist; `ctx.cwd` is the string property
- `pi.status`, `pi.triageError`, `pi.ask`, `pi.reply`, `pi.on("custom_tool")` —
  not part of the ExtensionAPI; replaced by `ctx.ui.*` + `pi.sendMessage` +
  `pi.registerTool`

- Custom tool names containing `:` — providers reject them; use dashes only

---

## 3. Types

### 3.1 Triase codes

```ts
type ConstitutionTriageCode =
  | "constitution_submodule_missing"
  | "constitution_governance_file_missing"
  | "constitution_mandate_section_missing"
  | "constitution_pointer_stale"
```text

### 3.2 Collaboration packets

```ts
interface ConstitutionCollabQuestion {
  schema: "pi-constitution.collab_question.v1"
  question_id: string                          // e.g. "constitution-1795649681982"
  triage: {
    code: ConstitutionTriageCode
    layer: "extension"
    cause: string                              // human-readable cause
  }
  question: string                             // rendered to user
  required_response_schema: "pi-constitution.collab_answer.v1"
  allowed_answers: ["SUFFICIENT", "NEEDS_FIX"]
}

interface ConstitutionCollabAnswer {
  schema: "pi-constitution.collab_answer.v1"
  question_id: string                          // must match question.question_id
  answer: "SUFFICIENT" | "NEEDS_FIX"
  reason: string                               // user's justification
}
```text

**Validation rules:**

- `answer.question_id` must equal `question.question_id`
- `answer.answer` must be one of `question.allowed_answers`
- `answer.schema` must equal `question.required_response_schema`
- A valid answer with a wrong `question_id` or widened `allowed_answers` is invalid data, not dissent

### 3.3 Audit result

```ts
interface GovernanceFileInfo {
  present: boolean
  path: string
}

interface MandateSectionInfo {
  present: boolean
  foundIn: string[]   // file names where the section was found
}

interface AuditResult {
  submodulePresent: boolean
  submoduleHead: string | null        // full SHA
  governanceFiles: Record<string, GovernanceFileInfo>
  mandateSections: Record<string, MandateSectionInfo>
  verified: string[]                   // human-readable passing checks
  errors: {
    code: ConstitutionTriageCode
    message: string
  }[]
}
```text

### 3.4 Custom tool: `pi-constitution-doctor`

```ts
const DoctorParams = Type.Object({
  detail: Type.Optional(Type.Boolean())
})
type DoctorParams = Static<typeof DoctorParams>

// Tool definition (TypeBox schema + execute)
registerTool({
  name: "pi-constitution-doctor"
  label: "Constitution Doctor"
  description: "Full Constitution governance audit"
  parameters: DoctorParams
  execute: (toolCallId, params, signal, onUpdate, ctx) => AgentToolResult
})
```text

**Result shape:**
```ts
{
  isError: boolean,                          // true when errors.length > 0
  content: [{ type: "text", text: string }], // formatted audit report
  structuredContent: {
    plugin: string
    version: string
    submodulePresent: boolean
    submoduleHead: string | null
    errorCount: number
    verifiedCount: number
    errors: AuditResult["errors"]
    governanceFiles: AuditResult["governanceFiles"]
    mandateSections: AuditResult["mandateSections"]
    verified: AuditResult["verified"]
  }
}
```text

---

## 4. Event contracts

### 4.1 `session_start`

**Input:** `SessionStartEvent = { type: "session_start", reason: "startup" \| "reload" \| "new" \| "resume" \| "fork" }`

**Context:** `ExtensionContext` with `cwd: string`, `ui: ExtensionUIContext`

**Side effects:**
1. `ctx.ui.setStatus("constitution", <status-text>)` — shame-compatible status
2. `pi.sendMessage({ customType: "pi-constitution.audit", content, display: true, details })`
3. `pi.sendMessage({ customType: "pi-constitution.triage", content, display: true, details })` per error

**Status text:**

- Healthy: `"Constitution bound (<short-sha>)"`
- Unhealthy: `"Constitution: <N> issue(s)"`

### 4.2 `tool_call` (bash)

**Input:** `BashToolCallEvent` narrowed via `isToolCallEventType("bash", event)`

**Interception condition:** `command` string contains any of:

- `submodules/constitution`
- `Constitution.md`
- `CLAUDE.md`
- `AGENTS.md`
- `pi-constitution`

**Guard logic:**
1. Detect the constitution state from `<root>`, resolved from `ctx.cwd` by the root resolution contract (see 5.3)
2. If the state is `missing` (neither `self`, nor a bound `submodules/constitution`, nor a legacy `constitution/`) → `ctx.ui.confirm("Constitution submodule missing", ...)` with `blockedKind: "permission"`; any other state allows without a prompt
3. If user declines → return `{ block: true, reason: "..." }`
4. If user accepts or submodule present → return `undefined` (allow)

---

## 5. Behavior specification

### 5.1 session_start flow

```text
START
  │
  ▼
root = findDetectRoot(ctx.cwd)   # ownership-anchored walk-up, see 5.3 Root resolution contract
state = detect(root)   # self | submodule:<path> | legacy:<path> | missing ; cPath = detection.path
  │
  ▼
state(root) == missing ──YES──► record constitution_submodule_missing ──► RETURN (partial audit)
  │ NO
  ▼
git rev-parse --verify --quiet HEAD^{commit} in detection.path (5.3.3 git seam) ──► record submoduleHead
  │
  ▼
for each file in [Constitution.md, CLAUDE.md, AGENTS.md]:
  cat file ──FAIL──► record constitution_governance_file_missing
  └─SUCCESS──► scan for mandate sections [§11.4.26, §11.4.28, §11.4.31, §11.4.32]
                 ──MISSING──► record constitution_mandate_section_missing
  │
  ▼
ctx.ui.setStatus("constitution", <healthy\|unhealthy>)
pi.sendMessage(audit)
pi.sendMessage(triage) per error
END
```text

### 5.2 tool_call guard flow

```text
START
  │
  ▼
isToolCallEventType("bash", event)? ──NO──► RETURN (undefined)
  │ YES
  ▼
command matches constitution patterns? ──NO──► RETURN (undefined)
  │ YES
  ▼
detectConstitution(ctx.cwd) is self, or reports a bound path ──YES──► RETURN (undefined)
  │ NO
  ▼
ctx.ui.confirm(...) ──accept──► RETURN (undefined)
          │
          ▼ decline
    RETURN { block: true, reason }
END
```text

### 5.3 Root resolution contract

This section is the single source for how `ctx.cwd` becomes the project root that
detection reads. The README, TROUBLESHOOTING and CHANGELOG link here and do not
restate it. The executable form is the decision table in
`root_resolution_table.mjs`, checked by `root_resolution.test.mjs` against an
independent oracle (git itself, `root_resolution_oracle.mjs`) and against the
shipped predicate. `root_resolution_differential.test.mjs` generates further
cases (`.gitmodules` texts and filesystem layouts) and compares each one with
git; a case where the shipped code reports a binding that git does not own is a
failure.

#### 5.3.1 Threat boundary (declared before implementation; changed only by operator decision)

| Kind | Members |
| --- | --- |
| In scope | `ctx.cwd` as Pi 1.8.0 produces it: an absolute, normalised, existing directory (the physical `process.cwd()`, or a resumed session's header path after `path.resolve`); an absolute cwd spelled through a symlink or with `.`, `..`, `//` or a trailing `/` (resolved by realpath(3) before the walk: decision G3); an absolute cwd that does not resolve (state `missing`, item 1); any real filesystem layout under that path's ancestors; a `.git` entry of any kind (directory, file, symlink, empty, invalid, bare repository); the `.gitmodules` file of the anchor repository and the anchor's index; the environment variables `GIT_CEILING_DIRECTORIES` and `GIT_DISCOVERY_ACROSS_FILESYSTEM`; every other `GIT_*` variable (dropped before git runs) |
| Out of scope (one defensive guard, no class table) | a non-string cwd, a relative cwd, Windows paths, a case-insensitive filesystem (a `.GIT` entry on macOS), `$HOME` as an input of the contract's own logic (git, run by it, still reads its global configuration: see the known limits), a filesystem that changes during the call, `include` directives in `.gitmodules`, symlinked entries of `GIT_CEILING_DIRECTORIES` in the anchor search (compared lexically; git compares them after resolving symlinks) |
| Safety property | the walk never adopts a binding the anchor repository does not own, and a binding at the resolved root counts only when it is owned. A false bound is worse than a false `missing`: every disagreement with git that remains is a false `missing` |

Note on a cwd spelled through a symlink (review r2 G3, decided 2026-12-08: operator
decision relayed by the conductor, recorded as decision G3 in 5.3.4). The cwd is
resolved with realpath(3) before the walk, so the walk, the anchor and the root are
physical paths, as git's own discovery is after `-C` (the oracle uses `pwd -P`). The
case `j6c` that gave a false bound on the lexical walk (cwd `A/link/x`, where
`link -> <repository B>/sub`, `A` binds a canon and `B` binds nothing) now resolves to
`B/sub/x` and reports `missing` at root `B`. `..` after a symlink names the parent of
the link's target, not of the link (test `k14`, row `G3b`). Declared divergence from
Pi: Pi's own skill walk (5.3.2) runs on `path.resolve(...)`, which does not resolve
symlinks, so for a symlinked spelling Pi's anchor and this contract's anchor can
differ; this contract follows the physical path. Whether `options.cwd` or a resumed
session header can deliver a symlinked spelling to Pi stays UNCONFIRMED. Tests `j6`,
`j6b`, `j6c`, `k13`, `k14` and `k15`, rows `SA1`, `SA2` and `G3a`..`G3d`, and the
differential layout wrappers `cwd-link-from-outside` and `cwd-dotdot-after-link` pin
it.

Note on a filesystem that changes during the call: this covers the race of review
r2 G7, where the binding symlink is flipped between the two `realPath` calls.
Anyone who can flip it can also vendor a canon directly, so the race gives no
escalation. Recorded, no action.

#### 5.3.2 Ground truth: Pi 1.8.0 (read-only source facts)

Paths are relative to `node_modules/@earendil-works/pi-coding-agent/dist/` of Pi 1.8.0.

| Fact | Source |
| --- | --- |
| `ctx.cwd` is the runner cwd, which is `path.resolve(options.cwd ?? sessionManager.getCwd() ?? process.cwd())` | `core/extensions/runner.js:645-647`, `core/sdk.js:70`, `utils/paths.js:124-127` |
| project `.agents/skills` are collected from cwd up to the nearest ancestor holding `.git` (file or directory), or to `/` when there is none; no HOME bound, no depth cap | `core/package-manager.js:293-322` |
| `findGitRepoRoot` tests `existsSync(join(dir, ".git"))`, which follows symlinks: a `.git` directory, or a `.git` file of any content, counts; a dangling `.git` symlink does not. It does not read `GIT_CEILING_DIRECTORIES` and does not stop at a filesystem boundary | `core/package-manager.js:293-305`, read from the npm tarball `@earendil-works/pi-coding-agent-1.8.0.tgz` (integrity `sha512-0ZsEDc+/Gl/ag6TNpPGecIWfC0DGsaVJonAT/8erGfBbSBwd8y/MQHZ+27uKT6SdWRsNjORQgcOz+dBILLep5g==`) |
| project `.pi/` resources are read at `<cwd>/.pi` only; there is no walk-up for them | `core/package-manager.js:764`, `:2192-2227` |

#### 5.3.3 Contract

1. A non-string or relative cwd is out of scope: it is returned unchanged with no walk and no probe, and the state is `missing` (a relative path would be resolved against the process's own cwd, which is not the session's: review r3 F6). An absolute cwd is resolved by realpath(3) (decision G3): symlinks are resolved and `.`, `..` and `//` are removed physically, so `x/link/..` is the parent of the link's target. A cwd that realpath cannot resolve (it does not exist, a dangling symlink, a symlink loop, no search permission) gives state `missing` with evidence `cwdUnresolved: true`, with no walk, no git process and no triad probe; the reported root is the lexical normalisation of the spelling (test `k13`, row `G3d`). Every directory the walk visits, the anchor and the root are prefixes of the physical cwd, so they are physical paths too.
2. A directory holds a `.git` entry when `<dir>/.git` exists with symlinks followed, as Pi's `existsSync` tests it (5.3.2): a `.git` directory or a `.git` file of any content counts, a dangling `.git` symlink does not. The nearest holder of a path is its nearest ancestor-or-self holding a `.git` entry. A directory listed in `GIT_CEILING_DIRECTORIES` that is a proper ancestor of the start is never examined and ends the search, as in git. The anchor `G` is the nearest holder of the physical cwd: it is Pi's anchor rule (found without running git) applied to the physical path. With no `G` there is no walk: the root is the cwd.
3. From the cwd up to `G` inclusive, the first directory `P` that owns a binding is the root. `P` owns a binding when `P/submodules/constitution` or `P/constitution` holds the full canonical triad (three regular files) and that binding is owned in the sense of item 5. A directory named exactly `submodules` is never a legacy binder: `X/submodules/constitution` is the submodule-layout binding of `X` (a `submodules/submodules/constitution` binding of a directory named `submodules` still counts). Directories above `G` are never considered.
4. If nothing owns a binding, the root is `G` (DEFAULT, adjustable: decision D3).
5. Ownership is ASKED of git about the binding's physical path `R` (symlinks resolved), never derived from its spelling or from `.git` entries. An unresolvable `R` is not owned.
   - With an anchor, two hand rules come first (they are git's own rules, which git does not report): `R` lies strictly below `G` (a physical path, item 1), and no path segment between them is named `.git` (git never treats the inside of a `.git` directory as work-tree content). Then git, run in `G`, must answer with a repository whose work-tree root is `G` (its git directory is `Hg`), and git, run in `R`, must answer with a repository `X`. The binding is owned in exactly two cases:
     - vendored: `X`'s work-tree root is `G` and `X`'s git directory is `Hg` (the same root with another git directory is a repository whose `core.worktree` points at the anchor: not owned, row `CW`; rows `CW2` and `CW3` hold no gitlink at its path, so only the git directory tells it apart), and the anchor's index holds no gitlink at the path of `R` relative to `G` or at any directory between `G` and `R`. git treats a path at or below a gitlink as a submodule slot ("is in submodule") whether or not the submodule is checked out; with nothing checked out there, git run in `R` still names `G`, so the index is asked too (review r5 NEW-C: rows `SLOT1`..`SLOT7`, and `ABS1`, `ABS2` for an anchor whose git directory sets `core.worktree`). Only an exact path counts as a slot: a gitlink below the binding is not one (rows `SLOT7`, `TAB3`). An index git cannot read counts as a slot (fail toward `missing`: test `k18`). The slot paths are the path of `R` relative to `G` and every directory between `G` and `R`. The index is asked ONE question, at the TOP slot path (the first path segment of `R` relative to `G`), and its whole answer is read (review r7 R7-2): `ls-files --sparse --stage -z --full-name -- :(literal)<top>`. The top slot path holds no `/`, so git tests every index entry against it instead of narrowing the index by a binary search; that search assumes a sorted index, and git reads an index that is not sorted (only `git fsck` refuses one): with a `/` in the pathspec, an unsorted index made git print nothing and exit 0 where `git add --dry-run` said "is in submodule" (test `k25`, row U5). Every slot path is the top slot path or lies below it, so this one answer holds the entries of every slot path. Nothing is assumed about the order of the answer: its records are read in any order, in pieces of any size, in constant memory, and the read is bounded only by the adapter's 5 s time limit, with no byte cap and no stopped read (test `k20`: 20,000 tracked entries under the binding, a 20,000-entry sibling, and the real canon vendored as a plain directory all bind, and a real uninitialised slot next to a 20,000-entry sibling reads `missing`; test `k25`, rows U0..U5: an unsorted index, 1,200 duplicate entries at the slot path, a gitlink after 1,000 entries below it, a holder gitlink after entries below it; test `k25b`: every split of an answer). Each record is read by ONE parser (mode, object name, stage, path), and the path is everything after the record's FIRST tab, as only the path can hold a tab (review r7 R7-1: test `k25`, rows C11..C14, a binder directory whose name holds a tab). For each slot path the read keeps only the set of modes recorded there, in any stage. A gitlink (mode `160000`, any stage: an unmerged gitlink in stages 1 to 3 is a slot, test `k22`, H4) or a sparse directory (mode `040000`, recorded as `<slot path>/`) at any slot path makes the binding a slot. Any answer that is not a whole, clean exit 0 counts as a slot (fail toward `missing`): every outcome other than `exit` (the outcome mapping under "How git is asked"), a non-zero exit, a record that does not parse, a record whose path is not the top slot path or below it, an empty record, a last record without its terminating NUL, or a piece that is not text (tests `k18`, `k22`, `k24`, `k24b`..`k24f`, `k25b`). The read keeps at most 74 characters of a record (the fixed part with a 64-digit SHA-256 object name) plus the longest path it compares; a SHA-1 record's fixed part is 50, so only SHA-256 records reach that bound, and test `k26` reads real SHA-256 repositories against git (slot and no-slot rows for a long and a short binder, a version-4 / split index, a gitlink below the binding, and a sparse directory at the binding's own path whose record fills the bound exactly; `k25b` pins the same edge at every split point; review walkup3 r1 F1). The question is asked with `-c sparse.expectFilesOutsideOfPatterns=true`, so a sparse-index directory stays one `040000 ... <dir>/` entry instead of being expanded. A sparse directory at a slot path counts as a slot because the question does not expand it, so the entries inside it are never read (review r7 R7-5). With its tree object absent git cannot expand it either (review r6 NEW-G, test `k21`: a plain `ls-files` printed nothing and exited 0, and `git add --dry-run` cannot answer). With its tree object present git can: then a vendored binding inside it reads `missing` although git owns it, a declared false `missing` that lasts until git expands the directory, for example on `git status` (divergence `sparse-directory-not-expanded` below; review r7 rows S1, S1b; test `k21b`). A sparse directory beside the slot path that does not cover the binding changes nothing (test `k21`, control);
     - submodule: `X`'s work-tree root is `R` itself; git, run in the parent directory of `R`, names `G` with `Hg` (no repository lies between the binding and the anchor; a repository in the parent whose `core.worktree` points at the anchor names `G` with another git directory: not owned, row `CWP`); the anchor's index holds a gitlink (mode `160000`) at the path of `R` relative to `G` (row `F8`; an index entry of any other mode at that path is not a gitlink, rows `GLM1` and `GLM2`; only the mode field makes a gitlink, row `GLM3`; an entry's path is everything after its first tab and is compared exactly, so a gitlink at `constitution/x<TAB>constitution` is no gitlink at `constitution`: review r5 NEW-B, rows `TAB1`, `TAB2`; the index is asked `ls-files --stage -z --full-name -- :(literal)<path>` and the whole answer is read by the same parser and the same record read as the slot question, and any answer that is not a whole, clean exit 0 holds no gitlink, so the binding is not owned; this pathspec can hold a `/`, so on an index that is not sorted git can leave the gitlink out of its answer, which gives a false `missing` only); and git's submodule configuration, read from `G/.gitmodules` as described below, maps exactly that path (a mapped prefix, a mapped parent directory or the path in another case maps nothing: rows `PFX1`, `PFX2`, `CASE1`).
   - Anything else is not owned: another repository holds the binding (a nested clone, a clone reached through a symlink, an embedded bare repository, a binding vendored inside a registered submodule: decision D9; the parent asked is the parent of the physical `R`, so a binding symlinked into a nested repository is not owned: row `PHY1`), git answers "no repository" or refuses, git cannot be started, the binding lies outside the work tree or inside a `.git` directory, or its registration is absent, unreadable or rejected. Registration alone never makes a binding owned.
   - With no anchor there is no work tree: the binding is owned only when `R` lies strictly below its binder directory (a prefix of the physical cwd, item 1) and git, run in `R`, answers "no repository".
6. git, run in the physical cwd, must not refuse it. When it refuses (a bare repository between the cwd and the anchor, a cwd inside a `.git` directory, a repository git distrusts, an invalid gitfile on the way, a cwd that is a regular file: test `k13`), the state is `missing` with evidence `cwdRefused: true`, whatever the walk found: the walk passes a directory with no `.git` entry, so the anchor survives while git gives the cwd no work tree at all. A "no repository" answer (an anchor git skips: divergence `pi-anchor-not-git-anchor`) and an unavailable git do not change the result here. A cwd that does not exist is handled by item 1 before git runs.
7. At the root, a binding is reported only when it is owned in the sense of item 5. `self` needs the root triad, a canonical corpus (the root holds `constitution_index.yaml`, or its `Constitution.md` has at least 500 lines holding `§11.4.`: test `k19`), no binding triad at the root, and a git root: git, run in the root, answers with a repository whose work-tree root is the root's physical path. "No repository" (an empty or invalid `.git` git skips) and a refusal (dubious ownership, an invalid gitfile) are not a git root, whatever `.git` entry sits there. Only when git cannot be started does a `.git` entry at the root (item 2) stand in for it.

How git is asked (the git seam of the detection region). Every git process runs as
`git -c safe.bareRepository=explicit -c core.fsmonitor=false -C <dir> ...`: a bare
repository planted inside a work tree is never used (review r3 F1), and `git ls-files`
cannot run a hook command the repository's configuration names. Its environment
keeps `GIT_CEILING_DIRECTORIES` and `GIT_DISCOVERY_ACROSS_FILESYSTEM` and drops every
other `GIT_*` variable (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_CONFIG_*` and the rest would
redirect discovery: review r2 G8), drops `LANGUAGE`, sets `LC_ALL=C`, and sets
`GIT_NO_LAZY_FETCH=1`: in a partial clone, git would otherwise fetch a missing object
(the HEAD commit, or a tree it needs to expand a sparse index for `ls-files`) from the
promisor remote, and that fetch runs the command the repository's configuration names
(`remote.<name>.uploadpack`; review r5 NEW-A, tests `k16` and `k17`).

The io adapter runs one git process per question and never rejects (review r7 R7-3,
R7-4). It resolves with the facts of the run: the error code when git could not be
started, the exit code, the signal, whether its 5 s time limit ended the run, whether
stdout was a stream that was read to its end, whether reading stdout or stderr failed
(or the caller's stdout consumer threw), and the first 64 KiB of stderr. It hands stdout
to the caller in UTF-8 pieces (a character split across two reads is joined) and keeps
none of it, so an answer of any size costs it constant memory. At the time limit it ends
git with SIGKILL sent to git's own pid only, while git still runs and only when that pid is
greater than 1 (§11.4.263), and resolves once git has exited, at most 1 s later; it also
resolves then when git has exited but a child of git still holds the stdout pipe open
(that child is not git and is not signalled; the run counts as timed out); when the run
resolves, git's stdout and stderr pipes are released. A git that does not emit `exit` after
the kill (for example in uninterruptible sleep on a hung network or FUSE file system) still
resolves by that 1 s grace: test `k24f` gives the adapter's spawn a child double that never
exits (unit-class, §11.4.289(C)(1); such a git cannot be built on the authoring host) and
observes the real held pipe; `k24b` runs a hung git that ignores SIGTERM, so only SIGKILL
ends it. ONE function
maps the facts of every run to exactly one outcome; a field that is missing or does not
hold its exact clean value is not clean (test `k24e` is its table; `k24b` pins the
adapter's facts):

| Facts of the run | Outcome |
| --- | --- |
| git could not be started: `ENOENT` or `EACCES` | unavailable |
| any other spawn error (`EAGAIN`, `EMFILE`, `ENFILE`, an invalid argument, a spawn that threw), a signal, the time limit, a read error, no stdout stream, an exit code that is not a non-negative integer, or the adapter rejecting or resolving with something that is not facts | unanswered |
| git exited by itself and its whole stdout was delivered | exit (code and stderr) |

Every question reads `unanswered` toward `missing`: the slot question counts it as a slot,
the gitlink question as no gitlink, the repository question below as refused, and the bound
HEAD as no HEAD. A whole text answer (`rev-parse`) is kept up to 1 MiB; a longer one, or a
piece that is not text, is unanswered. Test `k23` runs the shipped adapter on answers of
every size; test `k24` runs every way the slot and gitlink questions can fail end to end
through it; test `k24c` runs it under a real file-descriptor limit (`ulimit -n`, the spawn
fails with `EMFILE`) and test `k24d` under a real process limit (`RLIMIT_NPROC=1` set with
`prlimit`, the spawn fails with `EAGAIN`). `ENFILE` (the system-wide file table is full) is
covered by the mapping table only (unit-class, §11.4.289(C)): it cannot be produced on a
shared host without affecting every other process on it.

The answer of `git rev-parse --show-toplevel --absolute-git-dir` is read as a closed set:

| Answer | Meaning |
| --- | --- |
| git cannot be started (`unavailable`) | unavailable |
| non-zero exit with `not a git repository (or any` on stderr | no repository |
| any other non-zero exit, an `unanswered` run, or an output that is not exactly two non-empty lines | refused (an invalid or dangling gitfile, a bare repository, dubious ownership, a `.git` directory itself, an unreadable answer) |
| two non-empty lines | a repository: its physical work-tree root and its absolute git directory |

The bound HEAD of the audit (5.1) is asked through the same seam
(`rev-parse --verify --quiet HEAD^{commit}`), so a planted bare repository or an
exported `GIT_DIR` cannot forge it; only one full object name is accepted.

`.gitmodules` registration is read by a port of git 2.53.0's own code: its config
grammar (`config.c`) and its submodule configuration (`submodule-config.c`).
`root_resolution_differential.test.mjs` compares the port case by case with git:
corpus A1 compares the parsed `submodule.*.path` values with
`git config -f <file> --null --get-regexp '^submodule\..*\.path$'`, and corpus A2
compares the mapped paths with git's own submodule code (`oracleMapped`, which asks
`git submodule--helper`). The grammar:

- A UTF-8 BOM is skipped, CRLF reads as LF, and whitespace is space, tab, LF and CR only (`\v` and `\f` are part of a value: rows `VT`, `FF`).
- A section is `[name]` (letters, digits, `-` and `.`, lowercased; the deprecated dotted form `[submodule.name]` is read as git reads it) or `[name "sub"]` with the `]` right after the closing quote. An underscore anywhere in a section name is a syntax error (row `US`).
- A key starts with a letter and holds letters, digits and `-`.
- A value mixes double-quoted and unquoted parts, which concatenate. The only escapes are `\n`, `\t`, `\b`, `\\`, `\"` and backslash-newline (a continuation line). `#` or `;` outside quotes starts a comment. Leading and trailing whitespace is dropped and inner whitespace is kept verbatim.
- Keys and values are cut at the first NUL, as git hands them on as C strings (rows `N3`, `N3t`, `N3b`).
- Any syntax error anywhere in the file makes git reject the whole file, and then nothing is registered.
- An absent or unreadable `.gitmodules` means "not registered" (fail toward `missing`). `include` directives are not followed (git does not follow them for `.gitmodules`).

The submodule semantics (measured against git 2.53.0, rows in `root_resolution_table.mjs`):

- The name is the text between `submodule.` and the last `.` of the key. An empty name, or a name with a `..` component (split at `/` or `\`), is ignored (rows `F9a`..`F9e`).
- A path value is compared exactly with the binding's path relative to the anchor: `./constitution` and `constitution/` map nothing (row `DOT`; corpus A2). A path starting with `-` is ignored and does not undo an earlier path (row `DASH`).
- The last path of a name wins; when a name moves, its earlier path is removed from the map even when another name took that path over in between, as git's path cache does (rows `LW1`, `LW2`, `QK1`, `QK2`).
- A valueless `path`, `url`, `branch` or `ignore`, an `update` other than `none`, `checkout`, `rebase` or `merge` (case-sensitive), or a `shallow` or `fetchRecurseSubmodules` value git cannot parse, fails git's whole read: nothing is registered (rows `DIE1`..`DIE5`). An unknown `ignore` value is only a warning (row `IGN`).
- A text holding U+FFFD is not read at all (nothing registered): Node decodes an invalid UTF-8 byte to U+FFFD, so the decoded path could name another directory than the bytes git compares.

Declared safe divergences from git. Each gives only a false `missing`; the
differential test fails a case outside these classes, and it fails any case where
the shipped code reports a binding (or a mapped path) git does not.

| Class | What differs | Direction |
| --- | --- | --- |
| `pi-anchor-not-git-anchor` | the anchor is Pi's (item 2: the nearest `.git` entry of any content). Where that entry is one git skips (an empty or HEAD-less `.git` directory, a `.git` symlink to a non-repository), git, run in the anchor, names another work-tree root, so nothing below Pi's anchor is owned | false `missing` only (rows `N2d`, `N2e`) |
| `no-anchor-containment` | with no anchor git sees no work tree and says nothing about ownership; the contract owns a binding only when it lies inside its binder directory | false `missing` only (row `R76` shows the owned case) |
| `gitmodules-not-in-work-tree` | git reads `.gitmodules` from the index or `HEAD` when the work-tree file is absent; the contract reads the work-tree file only | false `missing` only (row `IDX`) |
| `stricter-accepted-values` | the port accepts fewer `shallow` / `fetchRecurseSubmodules` spellings than git (plain decimals of up to nine digits and the boolean words only; no hex, octal, sign or `k`/`m`/`g` unit); a file using one registers nothing | false `missing` only (corpus A2) |
| `sparse-directory-not-expanded` | the slot question keeps a sparse-index directory unexpanded and counts a sparse directory at a slot path as a slot without reading inside it. When the directory's tree object is present, git (which expands the index for `git add`) owns a vendored binding inside it, and the contract reads `missing` | false `missing` only, and transient: it ends when git expands the directory, for example on `git status` (review r7 rows S1, S1b; test `k21b`) |
| `slot-answer-timeout` | a slot answer that takes longer than the adapter's 5 s time limit counts as a slot; git, given the time, would answer | false `missing` only (known limits) |
| `gitlink-question-narrowed` | the gitlink question of the submodule case uses a pathspec that can hold a `/`, so on an index that is not sorted git can leave the gitlink out of its answer (shown for a pathspec with a `/` by test `k25`, row U5; not measured for this question, UNCONFIRMED); the contract then finds no gitlink | false `missing` only |

The class `empty-git-dir-is-a-holder` of round 3 is withdrawn: it claimed a false
`missing` only, and review r3 F2 refuted that (an empty `.git` at the anchor made a
`.gitmodules` git never reads register a clone). Row `R84` now pins the git answer: an
empty `.git` at a vendored binding is no repository, the binding is the anchor's work
tree, and it is owned. The three divergences of review r2 G6 agree with git (rows
`R67`, `R69`, `R85`).

Known limits (stated, not fixed):

- Measured against git 2.53.0 only. Other git versions are UNCONFIRMED, in particular older ones that collapse inner whitespace of an unquoted value (review r3 F7).
- git reads its system and global configuration (`$HOME/.gitconfig`, `$XDG_CONFIG_HOME/git/config`), so a user setting can change its answers, for example `safe.directory` for a repository git would otherwise distrust. The two settings that matter for safety are pinned on the command line (`safe.bareRepository`, `core.fsmonitor`); the tests pin HOME to an empty sandbox. The contract then agrees with the git the user configured.
- The A2 oracle asks `git submodule--helper`, an internal interface of git that may change between versions.
- Corpus B of the differential test samples layouts with a seeded generator; it is not exhaustive.
- A `.gitmodules` file that legitimately holds U+FFFD registers nothing (the price of the invalid-UTF-8 guard).
- A canon copy inside a repository git distrusts (dubious ownership) is not `self` (row `DUB2`): a false `missing` for the canon itself.
- A bind mount inside the work tree is followed like any directory by the anchor search (as Pi's walk does); git's discovery can stop at a filesystem boundary. This could not be measured on the authoring host (user namespaces are refused) and is UNCONFIRMED (review r2 G11).
- When git cannot be started, nothing below an anchor is owned and every binding reads `missing` (fail toward `missing`).
- Which git versions honour `GIT_NO_LAZY_FETCH` is UNCONFIRMED. Measured: git 2.53.0 and a git 2.43.0 build on the authoring host both honour it (review r6 DOC-1; whether that 2.43.0 build is a distribution or patched build is UNKNOWN). A git that ignores it can run the promisor remote's configured command when an object is missing in a partial clone.
- The slot question uses `ls-files --sparse` and `sparse.expectFilesOutsideOfPatterns`. Both are reported to appear in later git versions (`--sparse` around 2.35, the setting around 2.37); measured only on 2.53.0, so the floor is UNCONFIRMED. A git that rejects `--sparse` exits non-zero, so every vendored binding reads `missing` (fail toward `missing`). A git that accepts `--sparse` but ignores the setting expands a sparse directory when its files are on disk; with that directory's tree object absent it would print nothing and exit 0, so a binding inside it would bind (the review r6 NEW-G case; no natural path to a missing tree was found, row reproduced by deleting the object by hand).
- The slot question runs one git process per binding and reads its whole answer. An answer that takes longer than the adapter's 5 s time limit counts as a slot (`missing`, divergence `slot-answer-timeout`); the index size at which that happens is UNCONFIRMED. One data point, measured by review r7 on the parent of this change (not on this code): an index of 1,000,000 entries (about 120 MB) answered in about 2.2 s on a 16-core host at load about 40.
- The slot question reads paths as UTF-8. A path that is not valid UTF-8 decodes to U+FFFD on both sides of the comparison. Measured by the independent review walkup3 round 1 (2026-12-09, reviewer probe rows against `git add --dry-run`, git 2.53.0; not a suite row): an invalid byte in the top path segment of a gitlink next to a binder spelled with U+FFFD agreed with git; the same in the second segment read `missing` where git says no slot (a false `missing`, the safe direction); an invalid byte in the binder directory itself cannot be reached through a string cwd, so the binding reads `missing`. No false bound was found; other byte positions are UNCONFIRMED.
- Whether the adapter's SIGKILL reaches git when Node's `ChildProcess.kill` is called right after git exited is not covered by a run: Node signals through its own process handle, so the guard (pid greater than 1, not yet exited) is defence in depth (UNCONFIRMED by a run).
- An anchor index git cannot read (for example a corrupt index file) makes every vendored binding read `missing` (fail toward `missing`: test `k18`). Before review r5 the vendored case did not read the index.

#### 5.3.4 Decisions (DEFAULT, adjustable; an operator decision may change any of them)

| Id | Default | Reason |
| --- | --- | --- |
| D2 | a directory holding its own triad inside a binding repository does not stop the walk | consuming projects carry their own root triad (canon §11.4.35) |
| D3 | when nothing owns a binding, the reported root is the git anchor, not the cwd | matches git and Pi |
| D4 | a cwd inside an initialised hub-engine submodule resolves to that submodule (`missing`); no superproject hop | owed as a separate tracked item, UNCONFIRMED |
| D5 | a non-git project with a binding, cwd in a subdirectory, reports `missing` | Pi has no project notion without git either |
| D7 | `GIT_CEILING_DIRECTORIES` is honoured | gives tests a real boundary instead of HOME. Two divergences from git (review r5 NEW-D): the anchor search compares entries lexically (git also resolves symlinks in entries; SPEC 5.3.1), and a ceiling at or below the anchor (the anchor itself, or a directory between the anchor and a binding) makes git, run in the binding, answer "no repository", so that binding is not owned and reads `missing` although git, run in the anchor, lists it as work-tree content (row `R79`). Both give a false `missing` only, never a false binding |
| D8 | an unowned binding at the anchor itself (for example a clone with its own `.git` at `submodules/constitution` that is not in `.gitmodules`) reports `missing` | follows the safety property; this is a behaviour change from 1.0.0 |
| D9 | a binding vendored inside a nested repository, including a registered submodule of the anchor (for example `G/submodules` registered, holding a vendored `constitution/`), is not owned by the anchor: ownership is not followed through another repository | the safe side (`missing`); git, run in the binding, names the nested repository. Kept by operator decision 2026-12-08 (§11.4.66, relayed by the conductor). Pinned by row R64 and mutant H2'. The same holds when the registered holder is not checked out (an uninitialised slot: rows `SLOT5`, `SLOT6`, review r5 NEW-C) |
| G3 | the cwd is resolved by realpath(3) before the walk (a symlinked cwd is followed to its physical path); a cwd realpath cannot resolve reports `missing` with evidence `cwdUnresolved` | operator decision 2026-12-08 (§11.4.66, relayed by the conductor); review r2 G3. Declared divergence from Pi's lexical `path.resolve` (5.3.1 note). Pinned by tests `j6`, `j6b`, `j6c`, `k13`, `k14`, `k15`, rows `SA1`, `SA2`, `G3a`..`G3d` and mutants G3-LEX, G3-FALLBACK-LEX, G3-NORM-FIRST, G3-UNRES-OFF, G3-ADAPTER, O17' |

Decision record, structural round 4 (review r3, §11.4.276(E)(1)). Review r3 named one
class: "the code's idea of which repository holds a path, and of what that
repository registers, differs from git's facts". Its members (a bare repository that
forges HEAD, an empty or invalid `.git`, a NUL in a name, a registration with no
gitlink, `..` names, a symlinked anchor, `core.worktree`, dubious ownership, exported
`GIT_DIR`/`GIT_WORK_TREE`, and the measured `submodule-config.c` rules) all came from
re-deriving git's answer by scanning `.git` entries and matching `.gitmodules` lines.
Round 4 REPLACES that derivation rather than adding a rule per member: ownership is
asked of git through one seam (item 5, "How git is asked"), a cwd git refuses gives
`missing` (item 6), the `self` check reads git's three answers apart (item 7), and
registration is a port of `submodule-config.c` checked against git by corpus A2. What
stays derived by hand is stated: Pi's anchor (item 2, kept for Pi parity; where git
disagrees the divergence `pi-anchor-not-git-anchor` is a false `missing`), the two
hand rules of item 5, and the work-tree-only `.gitmodules` read. Every remaining
disagreement with git is a false `missing`.

Decision record, structural replacement after review r7 (§11.4.276(E)(2) and (E)(3); the
operator decision of 2026-12-09, relayed by the conductor, turns a NO-GO at the round limit
into a structural replacement item with a fresh 5-round budget). Review r7 named one class
that had returned in rounds 5, 6 and 7: "a false bound from the vendored-binding slot
query". Its members were the record parse (R7-1), the order of git's answer (R7-2), and the
adapter's failure outcomes (R7-3, R7-4). This round REPLACES the three places where each
member lived instead of adding a rule per member: ONE parser of an index record, ONE read of
the whole slot answer that assumes nothing about its order (asked at a pathspec git cannot
narrow by a binary search), and ONE function that maps the facts of every git run to an
outcome. The bounded first-64-KiB read of round 6, and its stopped-read branch, are removed.

Known limit: a vendored `constitution/` copy that is not really a binding (for
example a documentation snapshot) inside a repository still counts as owned.

---

## 6. Error handling & triage codes

| Code | When raised | Message template | Next command |
| --- | --- | --- | --- |
| `constitution_submodule_missing` | detection (5.3) reports `missing` | "Constitution submodule not found at {path}. Run: git submodule update --init submodules/constitution" | `pi-constitution-doctor` |
| `constitution_governance_file_missing` | `cat <file>` fails in submodule | "Governance file missing: {path}" | `pi-constitution-doctor` |
| `constitution_mandate_section_missing` | Section not found in any governance file | "Mandate section {section} not found in any governance file" | `pi-constitution-doctor` |
| `constitution_pointer_stale` | (reserved) submodule HEAD != parent pointer | "Constitution submodule pointer is stale; bump to upstream tip" | `git submodule update --remote submodules/constitution` |

All errors are reported as `pi-constitution.triage` custom messages with `details.code`, `details.layer: "extension"`, `details.cause`, and `details.nextCommand`.

---

## 7. Security & trust boundary

- **No code execution at install** — the extension is a single TypeScript file; Pi loads it as an extension, not as executable project code
- **No secrets in manifests** — `plugin.json` contains only name, version, description, paths
- **No network access** — all operations are local filesystem + git commands
- **Fail-open on tool errors** — if `pi.exec` throws, the extension catches and continues (never blocks unrelated Pi operation)
- **Peer gating cannot be silently bypassed** — `ctx.ui.confirm` is blocking; the tool result is `block: true` unless the user explicitly confirms

---

## 8. Performance characteristics

| Operation | Cost | Frequency |
| --- | --- | --- |
| root resolution and detection (5.3): one realpath(3) of the cwd, file probes plus several `git` processes (`rev-parse` per candidate binding and at the cwd, `ls-files` for a submodule binding) | not measured | Every session start, every guarded bash command, every doctor run |
| `git rev-parse --verify --quiet HEAD^{commit}` | not measured | Every session start |
| `cat` ×3 governance files | ~10ms (1.0.0 figure, not re-measured) | Every session start |
| Section scan (4 sections × 3 files) | ~1ms (1.0.0 figure, not re-measured) | Every session start |
| Total session_start overhead | not measured (the figures of 1.0.0 predate the git-based detection) | Every session start |

---

## 9. Compliance with best-practices-pi-extension

| Rule | Status | How satisfied |
| --- | --- | --- |
| Typed boundary first | ✅ | TypeBox schemas for doctor params; typed collab question/answer interfaces |
| Shame-compatible status | ✅ | `ctx.ui.setStatus` from validated `AuditResult`; `verified[]` list; local proof in transcript |
| Peer-gated bidirectional | ✅ | `collab_question.v1` / `collab_answer.v1` with `question_id` + `allowed_answers` validation |
| Owner bridge for terminal discovery | N/A | No terminal discovery needed |
| Route failures through triage-error | ✅ | Deterministic catalog codes; `next_command` in every triage message |
| Retained eval before done | ✅ | `pi-constitution-doctor` is a real, runnable verification path; adversarial case = missing submodule |

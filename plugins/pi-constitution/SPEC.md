# pi-constitution — Technical Specification

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-11-26 |
| Last modified | 2026-11-26T00:16:13Z |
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
| `pi.exec(cmd, args, opts)` | execution | Run `test -d`, `git rev-parse`, `cat` |
| `pi.sendMessage(msg)` | messaging | Emit audit + triage custom messages to transcript |
| `ctx.cwd` | property | Current working directory (string, not a function) |
| `ctx.ui.confirm(title, message, opts)` | UI | Peer-gate confirmation dialog |
| `ctx.ui.setStatus(key, text)` | UI | Shame-compatible status line |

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
git -C detection.path rev-parse HEAD ──► record submoduleHead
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
test -d submodules/constitution ──YES──► RETURN (undefined)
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
| In scope | `ctx.cwd` as Pi 1.8.0 produces it: an absolute, normalised, existing directory (the physical `process.cwd()`, or a resumed session's header path after `path.resolve`); any real filesystem layout under that path's ancestors; a `.git` entry (directory or file); the `.gitmodules` file of the anchor repository; the environment variable `GIT_CEILING_DIRECTORIES` |
| Out of scope (one defensive guard, no class table) | a non-string cwd, a relative cwd, an unnormalised spelling (`..`, `//`, trailing `/`), Windows paths, `$HOME` of any kind (HOME is not an input), a filesystem that changes during the call, `include` directives in `.gitmodules`, symlinked entries of `GIT_CEILING_DIRECTORIES` (compared lexically, git compares them after resolving symlinks), a cwd spelled through a symlink (see the note below this table), a `.gitmodules` `path` value with `./` or other non-canonical segments (compared exactly with the binding path, which can only give a false `missing`) |
| Safety property | the walk never adopts a binding the anchor repository does not own, and a binding at the resolved root counts only when it is owned. A false bound is worse than a false `missing` |

Note on a cwd spelled through a symlink (corrected in round 3, review r2 G3). The
earlier rationale ("can only give a false `missing`") was wrong. The walk uses the
spelling lexically, and that CAN give a false bound. Measured on the round-3 code:
cwd `A/link/x`, where `link -> <repository B>/sub`, `A` binds a canon and `B` binds
nothing, resolves to `legacy:A/constitution`; the physical cwd `B/sub/x` gives
`missing` (measured with a probe outside this repository, recorded in the round-3
review report). Pi's own `process.cwd()` is physical, but
`path.resolve` (5.3.2) does not resolve symlinks, so whether `options.cwd` or a
resumed session header can deliver a symlinked spelling is UNCONFIRMED. The case
stays out of scope only until an operator decision (§11.4.66) chooses between
resolving the cwd with `realPath` before the walk and keeping the lexical walk. That
decision is owed and has no tracked item id yet (UNFILED, §11.4.302(B)).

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

1. A non-string or relative cwd is returned unchanged (no walk); a string cwd is normalised lexically.
2. A directory holds a `.git` entry when `<dir>/.git` exists with symlinks followed, as Pi's `existsSync` tests it (5.3.2). A `.git` directory counts, and so does a `.git` file of any content (a `.git` file whose `gitdir:` target is gone still counts, as in Pi). A dangling `.git` symlink does not count (git skips it as well). The nearest holder of a path is its nearest ancestor-or-self holding a `.git` entry. A directory listed in `GIT_CEILING_DIRECTORIES` that is a proper ancestor of the start is never examined and ends the search, as in git. The git anchor `G` is the nearest holder of the cwd. With no `G` there is no walk: the root is the cwd.
3. From the cwd up to `G` inclusive, the first directory `P` that owns a binding is the root. `P` owns a binding when `P/submodules/constitution` or `P/constitution` holds the full canonical triad (three regular files) and that binding is owned in the sense of item 5. A directory named exactly `submodules` is never a legacy binder: `X/submodules/constitution` is the submodule-layout binding of `X` (a `submodules/submodules/constitution` binding of a directory named `submodules` still counts). Directories above `G` are never considered.
4. If nothing owns a binding, the root is `G` (DEFAULT, adjustable: decision D3).
5. Ownership is decided by git's facts about the binding's physical path `R` (symlinks resolved), never by its spelling. An unresolvable `R` is not owned. Let `H` be the nearest holder of `R` (item 2, ceilings honoured).
   - With an anchor: `R` must lie strictly below the physical path `G'` of `G`, with no path segment named `.git` between them (git never treats the inside of a `.git` directory as work-tree content). The binding is then owned in exactly two cases:
     - vendored: `H` is `G'`, so no repository lies between the binding and the anchor;
     - submodule: `H` is `R` itself (the binding holds its own `.git` entry), the nearest holder above `R` is `G'`, and `G'/.gitmodules`, read with git's parser (below), has a `submodule.<name>.path` value equal to the path of `R` relative to `G'` (a trailing `/` ignored).
   - Anything else is not owned: another repository holds the binding (an unregistered clone, a clone reached through a symlink, a binding vendored inside a nested or registered repository: decision D9), it lies outside the work tree or inside a `.git` directory, or its registration is absent, unreadable or rejected by git. Registration alone never makes a binding owned. A registered path whose binding has no `.git` of its own, or resolves outside `G`, is not owned (review r2 G4: the earlier "either ... or" wording read as if registration were enough).
   - With no anchor there is no work tree: the binding is owned only when `R` lies strictly below the physical path of its binder directory and has no holder at all.
   - At the root, a binding is reported only when it is owned in this sense. `self` is decided exactly as before (root triad, git root, canonical corpus, and no binding triad present at the root). The one change is that the structural `.git`-entry fallback of the git-root test uses item 2's definition of a `.git` entry (round 3: a dangling `.git` symlink made a non-git canon copy report `self` while git reported "not a git repository").

`.gitmodules` registration is read with git's own config grammar (git `config.c`). `detectGitmodulesPaths` mirrors it, and `root_resolution_differential.test.mjs` compares it case by case with `git config -f <file> --null --get-regexp '^submodule\..*\.path$'`. The grammar:

- A UTF-8 BOM is skipped, CRLF reads as LF, and whitespace is space, tab, LF and CR.
- A section is `[name]` (letters, digits, `-` and `.`, lowercased; the deprecated dotted form `[submodule.name]` is read as git reads it) or `[name "sub"]` with the `]` right after the closing quote.
- A key starts with a letter, holds letters, digits and `-`, and matches `^submodule\..*\.path$` with the section and key lowercased.
- A value mixes double-quoted and unquoted parts, which concatenate. The only escapes are `\n`, `\t`, `\b`, `\\`, `\"` and backslash-newline (a continuation line). `#` or `;` outside quotes starts a comment. Leading and trailing whitespace is dropped and inner whitespace is kept verbatim. This was measured against git 2.53.0 only, and other git versions are UNCONFIRMED.
- Any syntax error anywhere in the file makes git reject the whole file, and then nothing is registered.
- An absent or unreadable `.gitmodules` means "not registered" (fail toward `missing`). `include` directives are not followed (git does not follow them for `-f` either).

Declared safe divergences from git. Each gives only a false `missing`; the differential test fails a case outside these classes, and it fails any case where the shipped code reports a binding git does not.

| Class | What differs | Direction |
| --- | --- | --- |
| `empty-git-dir-is-a-holder` | an empty `.git` directory (or one git does not recognise) counts as a `.git` entry, as Pi's `existsSync` says it exists; git skips it during discovery. A binding or wrapper holding one reads as its own repository | false `missing` only (row R84) |
| `no-anchor-containment` | with no anchor git sees no work tree and says nothing about ownership; the contract owns a binding only when it lies inside its binder directory | false `missing` only (row R76 shows the owned case) |

The three safe divergences reported in review r2 G6 (the dotted section `[submodule.constitution]`, a continuation line, a dangling `.git` symlink inside a binding) now agree with git (rows R67, R69, R85) and are no longer divergences.

Known limits (stated, not fixed):

- A `.gitmodules` file is read as UTF-8 text, while git compares bytes. A value holding invalid UTF-8 can read differently. The differential corpus covers ASCII and valid UTF-8 only, and the direction of a difference is UNCONFIRMED.
- A bind mount inside the work tree is followed like any directory (as Pi's walk does). git's discovery can stop at a filesystem boundary (`GIT_DISCOVERY_ACROSS_FILESYSTEM`), so a bind-mounted canon may read as owned where git says it is not. This could not be measured on the authoring host (user namespaces are refused) and is UNCONFIRMED (review r2 G11).

#### 5.3.4 Decisions (DEFAULT, adjustable; an operator decision may change any of them)

| Id | Default | Reason |
| --- | --- | --- |
| D2 | a directory holding its own triad inside a binding repository does not stop the walk | consuming projects carry their own root triad (canon §11.4.35) |
| D3 | when nothing owns a binding, the reported root is the git anchor, not the cwd | matches git and Pi |
| D4 | a cwd inside an initialised hub-engine submodule resolves to that submodule (`missing`); no superproject hop | owed as a separate tracked item, UNCONFIRMED |
| D5 | a non-git project with a binding, cwd in a subdirectory, reports `missing` | Pi has no project notion without git either |
| D7 | `GIT_CEILING_DIRECTORIES` is honoured | same semantics as git; gives tests a real boundary instead of HOME |
| D8 | an unowned binding at the anchor itself (for example a clone with its own `.git` at `submodules/constitution` that is not in `.gitmodules`) reports `missing` | follows the safety property; this is a behaviour change from 1.0.0 |
| D9 | a binding vendored inside a nested repository, including a registered submodule of the anchor (for example `G/submodules` registered, holding a vendored `constitution/`), is not owned by the anchor: ownership is not followed through another repository | the safe side (`missing`); git's discovery from the binding stops at the nested repository. PENDING operator decision (§11.4.66): follow ownership through a registered submodule, or keep this default. Pinned by row R64 |

Known limit: a vendored `constitution/` copy that is not really a binding (for
example a documentation snapshot) inside a repository still counts as owned.

Known limit (pre-existing, not introduced by 1.1.0): the `self` check's git probe
(`git -C <root> rev-parse --show-toplevel`, run through `pi.exec`) inherits the
session's environment, so an exported `GIT_DIR` or `GIT_WORK_TREE` can change its
answer. Root resolution itself never runs git. When the probe disagrees, the
`.git`-entry fallback still marks a root holding a `.git` entry as a git root.
Whether a Pi session ever exports these variables is UNCONFIRMED. Measured again
on the round-3 code: `GIT_DIR=<foreign>/.git` exported over a non-git canon copy
gives `self` through the git probe (review r2 G8). Scrubbing these variables in
the probe is owed (§11.4.302); no tracked item id exists for it yet (UNFILED).

---

## 6. Error handling & triage codes

| Code | When raised | Message template | Next command |
| --- | --- | --- | --- |
| `constitution_submodule_missing` | `test -d submodules/constitution` fails | "Constitution submodule not found at {path}. Run: git submodule update --init submodules/constitution" | `pi-constitution-doctor` |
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
| `test -d submodules/constitution` | ~1ms | Every session start |
| `git rev-parse HEAD` | ~5ms | Every session start |
| `cat` ×3 governance files | ~10ms | Every session start |
| Section scan (4 sections × 3 files) | ~1ms | Every session start |
| Total session_start overhead | ~20ms | Every session start |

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

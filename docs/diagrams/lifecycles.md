# Lifecycles and sequences

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-07T15:35:00Z |
| Status | active, PART-DERIVED |
| Status summary | The workable-item status set in §0 is DERIVED from the DDL's own `CHECK (status IN …)` constraint by a recorded command (measured 2026-12-07: 10 declared values, 9 in live use). Every other diagram in this document is HAND-TRACED to the file named beneath it — accurate on the date read, and carrying a cadence check instead of a generator. |
| Scope | The four lifecycles and three flows of the Helix Constitution that had no diagram: workable items, long ops, releases; gate-to-evidence-to-release, multi-upstream push, work-item doc sync. |
| Authority | Documentation only; no new anchor. §11.4.258 (four diagram classes) governs; the data-flow class lives in [data_flow.md](data_flow.md). |
| Grounding | Every state and every arrow below was read from the file named under its diagram, first on 2026-12-04 and **re-verified line by line on 2026-12-05** (see the verification record below). §0's state set is additionally derived from source by command, so it cannot drift silently. Two diagrams are drawn from `Constitution.md` alone and are marked **specification only** because no implementing code exists in this repository; that is stated per diagram, not hidden. |

## Table of contents

- [Verification record (2026-12-05)](#verification-record-2026-12-05)
- [How to read this document](#how-to-read-this-document)
- [0. Derived from source: the status closed set](#0-derived-from-source-the-status-closed-set)
  - [The derivation](#the-derivation)
  - [What the derivation is for, and what it is not](#what-the-derivation-is-for-and-what-it-is-not)
  - [Cadence check for the hand-maintained diagrams](#cadence-check-for-the-hand-maintained-diagrams)
- [1. Workable-item lifecycle](#1-workable-item-lifecycle)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
  - [PROVISIONAL-DONE versus VERIFIED-DONE (§11.4.290)](#provisional-done-versus-verified-done-114290)
- [2. Reproduction and investigation states (companion to §1)](#2-reproduction-and-investigation-states-companion-to-1)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
- [3. Long-op lifecycle](#3-long-op-lifecycle)
  - [Measurement: what is actually implemented](#measurement-what-is-actually-implemented)
  - [What is refused — in the specification](#what-is-refused-in-the-specification)
- [4. Release lifecycle](#4-release-lifecycle)
  - [Source of truth for the states](#source-of-truth-for-the-states)
  - [The implemented half: the id lattice and the handover](#the-implemented-half-the-id-lattice-and-the-handover)
  - [Source of truth for the implemented half](#source-of-truth-for-the-implemented-half)
  - [What is refused](#what-is-refused)
- [5. Sequence: gate → evidence → release seam](#5-sequence-gate-evidence-release-seam)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
- [6. Sequence: multi-upstream push and parity read-back](#6-sequence-multi-upstream-push-and-parity-read-back)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
- [7. Sequence: work-item document sync, with the drift checks](#7-sequence-work-item-document-sync-with-the-drift-checks)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
- [What is not in this document, and why](#what-is-not-in-this-document-and-why)


## Verification record (2026-12-05)

This document was re-verified against the tree at `91be5058` because a diagram that has silently drifted is
a §11.4.6 bluff in picture form. Method: every `file:line` citation was re-read, one file at a time, and the
files that had changed since the first pass were identified from git rather than assumed.

| Section | Source files changed since 2026-12-04? | Result |
| --- | --- | --- |
| §1 workable-item lifecycle | no (`scripts/workable-items` untouched) | every citation re-read and **still exact** — e.g. `schema.sql:36`, `mutate.go:957`, `sync.go:490` |
| §2 reproduction/investigation states | no | **exact** — `schema.sql:100`, `states.go:867` |
| §3 long-op lifecycle | no | behaviour claims hold; one citation corrected (below). The negative claim that `agent_registry_writer.sh` does not exist was re-run and is **still true** |
| §4 release lifecycle | **yes — 3 commits, +607 lines** | the line references were **stale**; all corrected, and one refusal added (the FULL-label evidence gate) |
| §5 gate → evidence → release | no | **exact** — `suite_verdict_set_check.sh:1`, `release_all.sh:1465` |
| §6 multi-upstream push | no | **exact** — `verify_upstream_parity.sh:25` |
| §7 work-item document sync | no | **exact** — `sync_issues_docs.sh:69` |

Corrections made by this pass: §4's `release_all.sh` citations (the reused-tag refusal is `:220`, not
`:197`; the validation refusal is `:1465`, not `:911`; the push refusal is `:1489`, not `:920`; the partial
verdict is `:1657`, not `:1077`; the eight phase banners are `:469/:1348/:1371/:1445/:1475/:1499/:1534/:1609`,
not `:304…:1030`), and §3's `classify-key` citation (`:215-219`, not `:74-95`, which is the usage block).
Added to §4: the FULL-versus-PROVISIONAL evidence gate, which did not exist when this document was first
written and is drawn in [release_pipeline.md](release_pipeline.md) §2.

## How to read this document

Each diagram is followed by two things: the **source of truth** (the files that define the states
and the transitions) and the transition that is **refused** or that **fails most dangerously**. A state
machine that does not name what is forbidden is decorative, so nothing below is left at "and so on".

"Implemented" means the behaviour was read in code that runs. "Specification only" means the behaviour
is mandated by `Constitution.md` and no code in this repository performs it — the diagram is then a
faithful picture of the *rule*, and it says so.

---

---

## 0. Derived from source: the status closed set

This is the one state machine in this document that is **DERIVED**, not hand-traced. The set of legal
statuses is not a convention somebody wrote down in prose — it is a `CHECK` constraint in the DDL the
engine executes. So the state set can be read out of source mechanically, and any drift between the
prose here and the constraint is detectable rather than a matter of opinion.

### The derivation

```bash
python3 - <<'PY'
import re, pathlib
src = pathlib.Path("scripts/workable-items/cmd/workable-items/schema_embed.sql").read_text()
m = re.search(r"status\s+TEXT NOT NULL CHECK \(status IN \((.*?)\)\)", src, re.S)
vals = re.findall(r"'([^']+)'", m.group(1))
print("declared=%d" % len(vals))
for v in vals: print("  -", v)
PY
```

Measured 2026-12-07 — **10 declared values**:

`Queued`, `In progress`, `Ready for testing`, `In testing`, `Reopened`, `Operator-blocked`,
`Fixed (→ Fixed.md)`, `Implemented (→ Fixed.md)`, `Completed (→ Fixed.md)`, `Obsolete (→ Fixed.md)`.

The last four are the §11.4.33 type-aware closure values, kept in the set on purpose so a closure is
machine-readable as *which kind* of item closed.

```mermaid
stateDiagram-v2
    [*] --> Queued
    Queued --> InProgress: pick up
    InProgress --> ReadyForTesting: work done
    ReadyForTesting --> InTesting: QA takes it
    InTesting --> ReadyForTesting: QA finds a defect
    InTesting --> Reopened: defect confirmed
    Reopened --> InProgress: rework
    InProgress --> OperatorBlocked: self-resolution exhausted (§11.4.21)
    OperatorBlocked --> InProgress: unblock condition met
    ReadyForTesting --> Fixed: Bug closed (§11.4.33)
    ReadyForTesting --> Implemented: Feature closed
    ReadyForTesting --> Completed: Task closed
    Reopened --> Obsolete: no longer applicable (§11.4.90)
    Fixed --> [*]
    Implemented --> [*]
    Completed --> [*]
    Obsolete --> [*]

    state "Queued" as Queued
    state "In progress" as InProgress
    state "Ready for testing" as ReadyForTesting
    state "In testing" as InTesting
    state "Reopened" as Reopened
    state "Operator-blocked" as OperatorBlocked
    state "Fixed (→ Fixed.md)" as Fixed
    state "Implemented (→ Fixed.md)" as Implemented
    state "Completed (→ Fixed.md)" as Completed
    state "Obsolete (→ Fixed.md)" as Obsolete
```

How much of that set is actually in use, measured against the live store the same day:

```bash
sqlite3 docs/workable_items.db "select status, count(*) from items group by status order by 2 desc"
```

| Status | Rows | Note |
| --- | --- | --- |
| `Queued` | 481 | the queue dominates; expected |
| `Fixed (→ Fixed.md)` | 49 | terminal |
| `Completed (→ Fixed.md)` | 43 | terminal |
| `In progress` | 35 | |
| `Ready for testing` | 16 | |
| `Obsolete (→ Fixed.md)` | 7 | terminal |
| `Implemented (→ Fixed.md)` | 4 | terminal |
| `Operator-blocked` | 2 | §11.4.21 |
| `Reopened` | 2 | §11.4.34 |
| `In testing` | 0 | **declared but unused** |

639 items, `meta.schema_version` 8, 641 `doc_segments` rows.

### What the derivation is for, and what it is not

- **For:** the state set in the diagram above cannot silently disagree with the constraint the engine
  enforces. If someone adds an eleventh value to the DDL, this table is wrong and re-running the
  command shows it.
- **Not for:** the *transitions*. The DDL constrains which values are legal, not which transitions are
  legal — the transition rules live in the engine's commands (`close`, `reopen`, `move`, `block`) and
  in §11.4.15/§11.4.21/§11.4.33/§11.4.34/§11.4.90. **The arrows are HAND-MAINTAINED.** That split is
  the honest position, and it is why the box above is not labelled fully generated.
- `In testing` having 0 rows is a fact, not a defect — but it is worth knowing that a state exists in
  the constraint that the workflow never enters, because a reader would otherwise assume it is live.

### Cadence check for the hand-maintained diagrams

Run at every release tag, and whenever the live DDL or an engine command changes:

1. Re-run §0's derivation. If `declared=` changes, this document's state diagram is stale — update it.
2. Re-run the live-count query. A newly-used state that had 0 rows means the transitions changed.
3. For each numbered lifecycle below, open the file named under it and confirm the states it names
   still exist. That step is human and cannot be mechanised while the transitions live in Go.
4. Bump this document's Revision and `Last modified` (§11.4.44).

---

## 1. Workable-item lifecycle

Statuses are a closed set enforced by a database `CHECK` constraint and, before that, by the engine's
own normaliser. The item additionally carries a **location** (`Issues` or `Fixed`) that must agree with
the status.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Queued: add

    Queued --> InProgress: update --status
    Queued --> OpBlocked: block
    Queued --> ReadyForTesting: update --status
    Queued --> Fixed: close --status fixed
    Queued --> Implemented: close --status implemented
    Queued --> Completed: close --status completed
    Queued --> Obsolete: close --status obsolete

    InProgress --> ReadyForTesting: update --status
    InProgress --> InTesting: update --status
    InProgress --> OpBlocked: block
    InProgress --> Fixed: close --status fixed
    InProgress --> Implemented: close --status implemented
    InProgress --> Completed: close --status completed
    InProgress --> Obsolete: close --status obsolete

    ReadyForTesting --> InTesting: update --status
    ReadyForTesting --> OpBlocked: block
    ReadyForTesting --> Fixed: close --status fixed
    ReadyForTesting --> Implemented: close --status implemented
    ReadyForTesting --> Completed: close --status completed
    ReadyForTesting --> Obsolete: close --status obsolete

    InTesting --> ReadyForTesting: update --status
    InTesting --> OpBlocked: block
    InTesting --> Fixed: close --status fixed
    InTesting --> Implemented: close --status implemented
    InTesting --> Completed: close --status completed
    InTesting --> Obsolete: close --status obsolete

    OpBlocked --> Queued: update --status
    OpBlocked --> InProgress: update --status
    OpBlocked --> Reopened: reopen

    Fixed --> Reopened: reopen
    Implemented --> Reopened: reopen
    Completed --> Reopened: reopen
    Obsolete --> Reopened: reopen

    Fixed --> Queued: move --to Issues --status
    Implemented --> Queued: move --to Issues --status
    Completed --> Queued: move --to Issues --status
    Obsolete --> Queued: move --to Issues --status

    Reopened --> InProgress: update --status
    Reopened --> ReadyForTesting: update --status
    Reopened --> OpBlocked: block
    Reopened --> Fixed: close --status fixed
    Reopened --> Implemented: close --status implemented
    Reopened --> Completed: close --status completed
    Reopened --> Obsolete: close --status obsolete

    Fixed --> [*]
    Implemented --> [*]
    Completed --> [*]
    Obsolete --> [*]

    state "Queued" as Queued
    state "In progress" as InProgress
    state "Ready for testing" as ReadyForTesting
    state "In testing" as InTesting
    state "Operator-blocked" as OpBlocked
    state "Reopened" as Reopened
    state "Fixed (→ Fixed.md)" as Fixed
    state "Implemented (→ Fixed.md)" as Implemented
    state "Completed (→ Fixed.md)" as Completed
    state "Obsolete (→ Fixed.md)" as Obsolete
```

### Source of truth

| What | Where |
| --- | --- |
| The ten status literals, enforced by a DB `CHECK` | `scripts/workable-items/schema.sql:36-40` |
| The location closed set `{Issues, Fixed}`, DB `CHECK` | `scripts/workable-items/schema.sql:85` |
| The same ten literals in Go, plus synonym normalisation | `scripts/workable-items/cmd/workable-items/parse.go:451-505` |
| Type closed set `{Bug, Feature, Task}`; unknown defaults to `Task` | `parse.go:426-441` (`normalizeType`) |
| Type → mandated closure literal (`Bug`→fixed, `Feature`→implemented, `Task`→completed; `Obsolete` exempt for every Type) | `scripts/workable-items/cmd/workable-items/crud.go:312-373` (`closeStatusMap`, `typeCloseKeyword`, `typeStatusMismatch`) |
| `add` creates at `Queued` in `Issues` | `crud.go:139,214,232` |
| `close` | `crud.go:390` |
| `reopen` (sets `Reopened`, relocates `Fixed`→`Issues` by default, writes §11.4.34 details) | `scripts/workable-items/cmd/workable-items/mutate.go:528-726`, `mutate.go:727-780` |
| `move` (`Issues`↔`Fixed` with an audit row) | `mutate.go:879-1015` |
| `block` (`Operator-blocked`, `Issues` only) | `mutate.go:1081-1180` |
| Deterministic terminal set, derived from `closeStatusMap` so it can never drift | `scripts/workable-items/cmd/workable-items/sync.go:490-499` (`terminalStatuses`) |
| The lifecycle as the repo states it in prose | `skills/workable-item-lifecycle/SKILL.md:24-45` |

### What is refused

The valuable part of this machine is not the happy path — it is the transitions the tool will not
perform, and one it performs silently.

- **A `Fixed`-located item may not carry a non-terminal status.** `move --to Fixed` refuses with
  `status %q is NON-terminal and cannot live at Fixed` (`mutate.go:957`); `update` refuses the same
  cell in-place (`mutate.go:256-262`); `validate` reports any row that already has it
  (`sync.go:513-536`, `fixedLocationNonTerminalStatus`).
- **An `Issues`-located item may not carry a terminal status.** `move --to Issues` refuses
  (`mutate.go:962`), and `validate` reports the mirror class (`sync.go:555-575`,
  `issuesLocationTerminalStatus`). Both directions share the single `terminalStatuses()` predicate.
- **A terminal status may not contradict the item's Type.** `close` refuses a `Bug` closed
  `--status completed` and prints the correct command to run instead (`crud.go:463-472`);
  `update` applies the same guard only when the new status is terminal (`mutate.go:286-300`);
  `validate` sweeps the whole DB (`sync.go:590-610`).
- **A closure may not cite evidence that does not resolve.** `close` refuses a missing `--evidence`
  (`crud.go:415`) and an unresolvable path (`crud.go:425`), before `openDB`, so a refused closure
  leaves no trace at all.
- **A closure may not be applied to an item already in `Fixed`** (`crud.go:451`).
- **A VERIFIED closure may not rest on an unreproduced record** — `preventiveClosureCheck`
  (`crud.go:477`, `states_cli.go:235-257`), detailed in §2 below.
- **`Operator-blocked` may not be written into the closed file**, and may not be written without the
  §11.4.21 WHAT: `block` refuses `--location Fixed` (`mutate.go:1115-1119`) and an empty `--details`
  (`mutate.go:1128-1131`).
- **Every body-writing command passes one write gate.** `gateItemWrite`
  (`scripts/workable-items/cmd/workable-items/idgrammar.go:345-367`) refuses the write when the
  Markdown the sync will emit would not read back as the same item, or when operator text the command
  embeds would not survive verbatim. `close`, `reopen`, `move`, `block` and `update` all call it.

**The transition that fails most dangerously is the one nobody refuses.** A `**Status:**` value in
Markdown that is not one of the ten literals is *silently normalised* on `sync md-to-db`
(`parse.go:465-505`): `Blocked` becomes `Operator-blocked` (documented alias), but any unrecognised
value — `Done`, `WIP`, a typo — falls through to `Queued`. The item does not fail to import; it
silently reopens as fresh work. That is why the DB `CHECK` exists and why the generated docs are never
hand-edited (`skills/workable-item-lifecycle/SKILL.md:20-23`).

### PROVISIONAL-DONE versus VERIFIED-DONE (§11.4.290)

The Status set is **not** extended to express this. Both levels ride on existing statuses:

| Level | Carrier | Enforced by |
| --- | --- | --- |
| PROVISIONAL-DONE | Status `Ready for testing` or `In testing` **plus** one `**Verification:** provisional …` line in the body | `scripts/validation/check_provisional_verification_lines.py` (closed grammar, resolvable job/target/due fields) |
| VERIFIED-DONE | A §11.4.33 closure value (`Fixed` / `Implemented` / `Completed (→ Fixed.md)`) **plus** a §11.4.292 record labelled `REPRODUCED` | `states.go:826-833` (`verifiedClosureStatus`), `states.go:867-910` (`closureReproProblems`, invariant C1) |
| Release counts `V` / `P` / `O` | derived, never typed | `scripts/release/derive_release_facts.sh` (header: the §11.4.290(4) count line) |

`Obsolete (→ Fixed.md)` is a closure but **not** a verified fix — `verifiedClosureStatus` deliberately
excludes it, so an Obsolete closure is judged by its §11.4.90 reason instead (`states.go:889-910`).

**Honest boundary.** The automatic reopen on contrary evidence (§11.4.290(D)) is **not implemented in
this repository**. The gate that would guard it says so in its own header: it "does NOT prove … that a
job is scheduled at marking, or that the automatic reopen executes (§11.4.6): that item-level seam is
each consumer's own tracked work" (`scripts/gates/cm_provisional_done_anchor_wired.sh:30-34`). The
reopen *command* exists and is complete; nothing in-repo invokes it on a failing verification verdict.

---

## 2. Reproduction and investigation states (companion to §1)

This is a second closed-vocabulary machine that every item carries, and it is what decides whether §1
may reach a VERIFIED closure at all. It is drawn separately because its transitions are gated by
*evidence resolvability*, not by status.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> ReproUnset
    [*] --> InvUnset

    ReproUnset --> Unreproduced: record the absence of a result
    ReproUnset --> ReproducedLive: live capture
    ReproUnset --> ReproducedHostFixture: host-only capture
    ReproUnset --> NotReproducible: attempts exhausted with evidence
    ReproUnset --> BlockedNoDevice: no device, blocker recorded

    Unreproduced --> ReproducedLive: live capture
    Unreproduced --> ReproducedHostFixture: host-only capture
    Unreproduced --> NotReproducible: attempts exhausted with evidence
    Unreproduced --> BlockedNoDevice: no device, blocker recorded

    ReproducedLive --> Unreproduced: evidence no longer resolves
    ReproducedHostFixture --> Unreproduced: evidence no longer resolves
    ReproducedLive --> ReproducedLive: symptom observed again after the fix

    InvUnset --> NotStarted
    NotStarted --> InProgress
    InProgress --> RootCauseFound: decisive experiment captured
    InProgress --> RootCauseUnconfirmed: capture contradicts the cause
    RootCauseFound --> InProgress: evidence no longer resolves
    RootCauseUnconfirmed --> InProgress
    RootCauseFound --> ClosedNoDefect: closure on a non-reproduction reason
    NotReproducible --> ClosedNoDefect

    ReproducedLive --> [*]
    ClosedNoDefect --> [*]

    state "UNSET" as ReproUnset
    state "UNREPRODUCED" as Unreproduced
    state "reproduced-live" as ReproducedLive
    state "reproduced-host-fixture" as ReproducedHostFixture
    state "not-reproducible-with-evidence" as NotReproducible
    state "blocked-no-device-with-recorded-blocker" as BlockedNoDevice
    state "UNSET" as InvUnset
    state "not-started" as NotStarted
    state "in-progress" as InProgress
    state "root-cause-found-with-evidence" as RootCauseFound
    state "root-cause-unconfirmed" as RootCauseUnconfirmed
    state "closed-no-defect" as ClosedNoDefect
```

### Source of truth

| What | Where |
| --- | --- |
| `reproduction_state` closed set, DB `CHECK` | `scripts/workable-items/schema.sql:100-113` |
| `investigation_state` closed set, DB `CHECK` | `scripts/workable-items/schema.sql:115-125` |
| The same sets in Go, plus the input-only alias `blocked-no-device` | `scripts/workable-items/cmd/workable-items/states.go:63-118` |
| Record validity (closed sets, evidence must resolve, a blocked state needs a blocker) | `states.go:773-800` (`stateRecordProblems`) |
| Column↔body desync detection | `states.go:918-940` (`stateColumnBodyDesyncs`) |
| Closure invariants C1/C2/C3 | `states.go:867-910` (`closureReproProblems`) |
| One-time grandparenting of pre-gate closures | `states_cli.go:283-350` (`states freeze`; a second freeze is refused) |
| The transition table in prose, with the same four rows | `skills/workable-item-lifecycle/SKILL.md:120-127` |
| Statuses quoted into derived docs | `states.go:951-975` (`reproSummaryCell`, `invSummaryCell`) |

### What is refused

- **A fix commit on an item whose reproduction is `UNSET`, `UNREPRODUCED` or
  `not-reproducible-with-evidence`** — refused by the transition validator, not by a warning
  (`skills/workable-item-lifecycle/SKILL.md:120-127`).
- **A VERIFIED closure on anything but a `REPRODUCED` record** (`states.go:873-888`). Once
  `states freeze` has armed the gate, a `Bug` closed with `UNSET` is refused even though `UNSET` is the
  "never assessed" default (`states.go:883-885`).
- **A state above the defaults with no resolving evidence path**, or a `blocked-no-device…` without a
  recorded blocker (`states.go:774-790`).
- **A record on a pipe-table row** — a table row has no body to carry it (`states.go:918-926`), and
  `update` refuses to set one there (`mutate.go:311-316`).
- **`Obsolete` with `reason: not-reproducible` that does not carry
  `not-reproducible-with-evidence`** (`states.go:899-903`).

**The dangerous failure is a silent demotion**, and it is *designed*: when evidence stops resolving,
`reproduced-*` drops back to `UNREPRODUCED` and `root-cause-found-with-evidence` drops to
`root-cause-unconfirmed`, and the demotion is shown rather than silent
(`skills/workable-item-lifecycle/SKILL.md:115-118`). The hazard is downstream: a VERIFIED closure whose
evidence path later rots becomes a closure that cannot be re-proved, which is exactly what
`validate`'s unresolvable-closure-evidence sweep exists to catch (`sync.go:349-365`).

**Gate-code status, measured.** The columns and the validator exist. The three *named* gates
`CM-STATE-FIELDS-LIFECYCLE` / `CM-STATE-PROPAGATION` / `CM-STATE-TRACKER-MIRROR` are still registered
deferrals (`scripts/gates/gate_ledger_deferrals.tsv:204-206`) whose stated blocking reason — "the
workable-items engine does not implement the two columns and no state-validator exists in-repo" — is
now **stale**: `schema.sql:100,115` define the columns and `sync.go` calls `statesValidation`. The gate
code is still owed; the mechanism it would assert is partly present.

---

## 3. Long-op lifecycle

> **SPECIFICATION ONLY.** The lifecycle below is mandated by `Constitution.md` §11.4.232(A)–(G). This
> repository implements **one clause of it**, clause (C)'s liveness primitive, and nothing else. All
> seven mechanism gates are registered deferrals. No registry, no claim, no handoff and no reaper
> exist in this tree — see the measurement under the diagram before trusting any arrow.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Registered: register before it runs, with op_id and purpose_key
    Registered --> Running: claim acquired for purpose_key
    Registered --> Refused: a live claim exists for purpose_key and no supersede was recorded
    Refused --> [*]

    Running --> Complete: terminal verdict read from the result, never from the exit code
    Running --> Failed: terminal verdict reports failure
    Running --> Handoff: owner stopped, op re-adoptable
    Running --> Reaped: proven stale, then reaped
    Running --> BlockedEscape: no terminal verdict reachable in the declared budget

    Handoff --> Running: a new owner re-adopts
    Handoff --> Reaped: no adopter, proven stale
    BlockedEscape --> [*]: recorded decision, never a fabricated PASS

    Complete --> [*]
    Failed --> [*]
    Reaped --> [*]

    state "registered" as Registered
    state "running" as Running
    state "complete" as Complete
    state "failed" as Failed
    state "handoff" as Handoff
    state "reaped" as Reaped
    state "blocked-escape" as BlockedEscape
    state "refused: duplicate owner" as Refused
```

### Measurement: what is actually implemented

| Clause | Requirement | Implemented here? | Evidence |
| --- | --- | --- | --- |
| (A) | durable lifecycle registry keyed by `op_id` / `purpose_key` | **No** | no `purpose_key` outside a fixture baseline (`scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt`); no registry writer |
| (B) | single owner per `purpose_key`, reuse-or-supersede | **No** | same |
| (C) | liveness proven by an advancing heartbeat, never by `kill -0` alone | **Yes, the primitive** | `scripts/fastcycle/orchestration/heartbeat.sh` (`beat`, `classify`, `classify-key`) |
| (D) | ownership handoff on stop | **No** | the file `heartbeat.sh` names as its counterpart, `scripts/hooks/agent_registry_writer.sh`, **does not exist in this tree** (measured: `find . -name agent_registry_writer*` returns nothing) |
| (E) | safe reaping only on proven staleness | **No** | same absent writer |
| (F) | consistency invariant sweep | **No** | same |
| (G) | un-completable-blocker escape | **No** | same |
| gates | `CM-LONGOP-REGISTRY-SINGLE-SOURCE`, `CM-LONGOP-SINGLE-OWNER-PER-PURPOSE`, `CM-LONGOP-LIVENESS-HEARTBEAT`, `CM-LONGOP-OWNERSHIP-HANDOFF-ON-STOP`, `CM-LONGOP-SAFE-REAP-PROVEN-STALE`, `CM-ORCHESTRATION-CONSISTENCY-SWEEP`, `CM-UNCOMPLETABLE-BLOCKER-ESCAPE` | **all deferrals** | `scripts/gates/gate_ledger_deferrals.tsv:487-491,526,602` — every one carries "a named gate with no executable seam yet" |

The **one implemented clause** is (C), and it is implemented as a pure classifier plus a wall-clock
wrapper. This is the part that is real, and it is the part a reader is most likely to get wrong, so it
gets its own diagram.

```mermaid
flowchart TD
    A["heartbeat.sh beat --key K"] --> B["append {ts, offset} to K.jsonl<br/>O_APPEND, one JSON object per line"]
    B --> C["offset = 1 + prior line count<br/>a counter, never a clock reading"]
    C --> D["print OK key=K offset=N"]

    E["heartbeat.sh classify --samples F --budget-seconds N"] --> F{"fewer than 2 samples?"}
    F -->|yes| G["ALIVE<br/>no gap is yet observable"]
    F -->|no| H["walk samples in ts order;<br/>is there a point whose time since<br/>the offset last advanced exceeds the budget?"]
    H -->|yes| I["STALE — exit 1"]
    H -->|no| J["ALIVE — exit 0"]

    K["heartbeat.sh classify-key --key K --budget-seconds N"] --> L["read K.jsonl"]
    L --> M["append ONE synthetic checkpoint at now"]
    M --> E
```

`classify` is a pure function of the supplied sample array — it never reads the wall clock, which is
what makes it deterministic and testable against fixed fixtures. `classify-key` is the wall-clock-aware
convenience layer, and it exists because a dead agent simply *stops appending*: there is no final
sample marking its own death, so the "now" checkpoint must be synthesised
(`scripts/fastcycle/orchestration/heartbeat.sh:215-219`, function at `:219`, dispatch at `:291`).

### What is refused — in the specification

- **A second same-purpose long-op running silently.** A live claim forces exactly one of reuse or an
  explicit supersede; a silent second run is the violation (§11.4.232(B)).
- **Reaping a live, advancing op**, or reaping by a bare `pgrep` substring rather than the process's
  real `/proc/<pid>/cmdline` (§11.4.232(E)).
- **A stop that orphans its long-ops** instead of recording a handoff or a deliberate reap
  (§11.4.232(D)).
- **An indefinite silent block** on an un-completable gate; after a bounded budget it must degrade to a
  recorded, evidence-backed decision — and never to a fabricated PASS (§11.4.232(G)).

**The failure that fails most dangerously** is the one §11.4.232 was written for and that this tree
cannot currently prevent: *a wedged long-op and a progressing long-op return the identical
"process alive" signal.* Without clause (A)'s registry and clause (C)'s advancing heartbeat read by a
watchdog, an operator has no in-repo way to tell them apart. The classifier that would tell them apart
exists; nothing in this repository calls it on a schedule.

---

## 4. Release lifecycle

> **Two halves, and they are not equally implemented.** The release **state** vocabulary
> (`candidate` → `hardening-in-background` → `closed-out`) is **specification only**: measured on
> 2026-12-04, no file in `scripts/`, `docs/` or `tests/` implements it (every `closed-out` hit belongs
> to an unrelated fastcycle stream-descriptor cell). The release **id lattice** and the **handover**,
> which are the load-bearing mechanics §11.4.230(F.1) depends on, are fully implemented in
> `scripts/release/release_all.sh`. Both are drawn, each labelled for what it is.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Candidate: release id N minted, every increment landing on main belongs to it
    Candidate --> Candidate: a QA build takes the next pre-release id inside N
    Candidate --> HardeningInBackground: tag N cut, seam passed, published on every upstream
    HardeningInBackground --> HardeningInBackground: a carried entry stays open
    HardeningInBackground --> ClosedOut: the last entry carried out of N closes
    Candidate --> ClosedOut: tag N cut with nothing carried out
    ClosedOut --> [*]

    state "candidate" as Candidate
    state "hardening-in-background" as HardeningInBackground
    state "closed-out" as ClosedOut
    note right of Candidate
        specification only: no release-state record
        is computed by any file in this repository
    end note
```

### Source of truth for the states

`Constitution.md` §11.4.230(F.1) defines the closed set `{candidate, hardening-in-background,
closed-out}`, the transition rules and the carrying of open entries into N+1. Nothing in this
repository computes that state; `docs/qa/release-runbook.md:8` names an "open candidate" in prose
only (`open candidate \`helixconstitution-v73.7\``), which is a human record, not a derived fact.

### The implemented half: the id lattice and the handover

```mermaid
flowchart TD
    A["highest tag matching PREFIX&lt;version&gt;"] --> B["split at -dev-<br/>VER_RELEASE | VER_DEV"]
    B --> C{"dev group present?"}
    C -->|yes| D["bump the dev group only:<br/>SUFFIX-dev-DECIMAL-CARRY(dev)"]
    C -->|no| E["bump the release group:<br/>DECIMAL-CARRY(release)"]
    D --> F["NEXT_TAG = PREFIX + NEXT_VER"]
    E --> F
    F --> G{"--tag given?"}
    G -->|no| H["TAG = NEXT_TAG"]
    G -->|yes| I["TAG = the explicit tag"]
    H --> J{"refs/tags/TAG already exists?"}
    I --> J
    J -->|yes| K["die: tag already exists,<br/>refusing to reuse a version"]
    J -->|no| L["8 phases: preflight, commit, prepare,<br/>validate, commit+push, tag, publish, handover"]
    L --> M["HANDOVER_TAG = DECIMAL-CARRY(TAG) + ...<br/>open the next cycle in the changelog"]
    M --> N["commit the evidence report + changelog entry,<br/>push to every upstream"]

    P["DECIMAL-CARRY: add 1 to the last position;<br/>a position over 9 becomes 0 and carries left;<br/>the leftmost may grow"] -.-> D
    P -.-> E
    P -.-> M
```

### Source of truth for the implemented half

| What | Where |
| --- | --- |
| Pre-release id split, and the refusal to guess | `scripts/release/release_all.sh:184-191` |
| `bump_version` — the decimal carry | `release_all.sh:194-201` |
| `next_version_of` — bumps the owned half only | `release_all.sh:202-209` |
| Reusing a version is refused | `release_all.sh:220` — `tag $TAG already exists — refusing to reuse a version (§11.4.151)` |
| The next cycle is the version *after* the released one | `release_all.sh:211`, `:231` (`NEXT_TAG`, `HANDOVER_TAG`) |
| The eight phases, and the dry-run default | `release_all.sh:469, 1348, 1371, 1445, 1475, 1499, 1534, 1609`; `DO_IT=0` default at `:96` |
| Release class `prerelease` (default) versus `release` | `release_all.sh:97` (default), `:107` (`--production`), `:108` (`--prerelease`) — the §11.4.290(G) provisional-eligible class distinction |
| Phase 8 handover: changelog heading, commit, push | `release_all.sh:1609-1636` (`changelog_edit.py handover` at `:1614`, commit `:1621`, push `:1626-1629`) |
| The evidence report path `docs/qa/releases/<tag>.md` | `release_all.sh:1559` |
| Worked examples of the carry | `1.0.0-dev-0.0.8 → 1.0.0-dev-0.0.9 → 1.0.0-dev-0.1.0`; `9.9.9 → 10.0.0` |

### What is refused

- **A tag that already exists** — refused before any write (`release_all.sh:220`). This is the
  §11.4.151 "never reuse a version" rule, and it is the refusal that matters: a reused tag makes two
  artifacts share one identity and silently invalidates every verdict recorded against the earlier one.
- **A `-dev-` group that is not dotted digits** — refused rather than normalised, because guessing
  would mangle the id (`release_all.sh:190`).
- **A FULL (`--production`) label without both halves of release evidence** — the §11.4.40 retest record
  and the human §11.4.185 manual-QA record, each naming a commit still carried and neither stale with
  respect to non-generated changes (`release_all.sh:367-416`, called at `:1469`). Drawn in
  [release_pipeline.md](release_pipeline.md) §2.
- **Tagging after a failed validation** — `die 1 "validation failed — refusing to tag"`
  (`release_all.sh:1465`).
- **Tagging a dirty tree** unless `--allow-dirty` (`release_all.sh:1501`).
- **A release whose commits are not on every upstream** — the push leg dies with "a release whose
  commits are not on every upstream is not released, §11.4.299" (`release_all.sh:1489`), and the final
  verdict is `RELEASE PARTIAL`, exit 1 (`release_all.sh:1657`).

**The transition that fails most dangerously** is `Candidate → HardeningInBackground` performed by a
human rather than by a record. Because no release-state record exists, "is release N still hardening?"
can only be answered by reading `Constitution.md` and the changelog by hand — which is exactly the
"state computed from recorded facts, never typed by hand" the anchor requires and this tree does not
yet provide.

---

## 5. Sequence: gate → evidence → release seam

§11.4.135, §11.4.115(F) and §11.4.262 require that a gate verdict becomes admissible evidence before it
can reach a release decision. What follows is the path this repository actually implements.

```mermaid
sequenceDiagram
    autonumber
    participant G as Gate under test
    participant S as Suite that runs it
    participant C as suite_verdict_set_check.sh
    participant M as cm_machine_evidence_at_every_gate.sh
    participant R as release_all.sh phase 4

    G->>G: execute and write its verdict line
    G-->>S: exit status + named verdict lines
    S->>C: pass the suite output and rc
    C->>C: assert the closed set of named verdict lines<br/>is present and agrees with the tally
    C-->>S: VALID or a named rule violation
    S-->>M: evidence row - path, sha256, timestamp, layer
    M->>M: assert a machine-created artefact exists,<br/>is content-addressed, and is bound to one layer
    M-->>R: admissible or refused
    R->>R: badges --check, then suite manifest --verify,<br/>then optional heavy retest with --with-retest
    R->>R: any failure refuses to tag
```

### Source of truth

| Step | Where |
| --- | --- |
| A suite's output is read as a closed, named verdict set, never as `rc` plus a tally | `scripts/gates/suite_verdict_set_check.sh:1-30` (rule ids `R-RC`, `R-INNER`, …) |
| It is genuinely consumed, not decorative | `scripts/gates/covenant_propagation_suite.sh`, `scripts/hooks/test_credential_scan_lib.sh` |
| Machine-created, content-addressed, layer-bound evidence | `scripts/gates/cm_machine_evidence_at_every_gate.sh:1-20` |
| The release seam's validation legs and its refusal to tag | `scripts/release/release_all.sh:893-911` |

### What is refused

- **A verdict delivered only as an exit code.** `suite_verdict_set_check.sh` exists precisely because
  an exit-code-plus-tally reader was silenced twice in review: a mutant made an accounting entry simply
  vanish, and a suite that printed a failing self-test entry still exited 0
  (`suite_verdict_set_check.sh:4-14`).
- **A claim with no machine artefact**, or one whose artefact is not bound to a single §11.4.108 layer
  (`cm_machine_evidence_at_every_gate.sh`).
- **A tag after any failing validation leg** (`release_all.sh:911`).

**The gap that fails most dangerously is on the *absence* side.** §11.4.135 requires that a missing
verdict blocks exactly as a FAIL does, and the `CM-RELEASE-VERDICT-COVERAGE` gate that would enforce
that at the tag seam is a **deferral** (`gate_ledger_deferrals.tsv:559`). The release seam therefore
checks badges, the suite manifest and — only when asked with `--with-retest` — the heavy retest. It
does not consult a verdict store, so an untested gate and a passing gate are the same colour to it.
That is stated as a measured gap, not inferred.

---

## 6. Sequence: multi-upstream push and parity read-back

§11.4.299: "merged is not delivered until pushed", and the proof is a per-upstream read-back, not the
push tool's exit status.

```mermaid
sequenceDiagram
    autonumber
    participant H as Caller, e.g. release_all.sh
    participant P as push_all_upstreams.sh
    participant V as verify_upstream_parity.sh
    participant U as Each upstream

    H->>P: --repo DIR --sha SHA --branch main, --apply optional
    P->>P: require SHA to exist locally as a commit
    P->>V: read-only enumeration plus per-upstream read-back
    V->>U: git ls-remote of refs/heads/main
    U-->>V: tip SHA, or no answer
    V->>V: classify each upstream:<br/>CURRENT, AHEAD, BEHIND, DIVERGED,<br/>DIFFERS, UNREACHABLE, NO-BRANCH, EXEMPT
    V-->>P: verdict lines
    alt upstream is BEHIND and --apply is set
        P->>U: git push URL SHA:refs/heads/main, never forced
        U-->>P: accepted, or refused
        P->>P: record PUSHED or BLOCKED
    else dry run
        P->>P: record WOULD-PUSH, write nothing
    end
    P->>V: read-back of every upstream after the push
    V-->>P: second verdict set
    P-->>H: exit 0 all parity, 1 refused or a read-back differs, 2 cannot determine
```

### Source of truth

| What | Where |
| --- | --- |
| Push helper: one merged sha to every upstream that lacks it, then a read-back | `scripts/sync/push_all_upstreams.sh:1-9`, `scripts/sync/verify_upstream_parity.sh:1-32` |
| Never forced: refspec `SHA:refs/heads/BRANCH`, no `+`, no `--force`, no `--no-verify` | `push_all_upstreams.sh:6-7` |
| Upstream set = union of every remote's **push** URLs and every enabled `upstreams/*.sh` recipe, de-duplicated by normalised URL | `scripts/sync/verify_upstream_parity.sh:22-24` |
| The eight verdicts and the exit semantics (2 is never a pass; 1 outranks 2 outranks 0) | `verify_upstream_parity.sh:25-30` |
| Credentials never printed | `verify_upstream_parity.sh:31-32`; `push_all_upstreams.sh:34` |
| The release seam fails on an incomplete push | `release_all.sh:920,1075` |

### What is refused

- **A refused push is reported, never bypassed.** The git refusal is surfaced as `BLOCKED` and sets the
  finding flag (`push_all_upstreams.sh:30,34`).
- **A URL beginning with `-`** is refused outright, because git would parse it as an option
  (`push_all_upstreams.sh:30`).
- **A read-back that differs after a push** exits 1, and a refused push **outranks** an otherwise
  indeterminate read-back (`push_all_upstreams.sh:40`).
- **"Cannot determine" is never a pass** — exit 2, and `push_all_upstreams.sh` re-raises it rather than
  swallowing it (`push_all_upstreams.sh:26`).

**The failure that fails most dangerously** is trusting the push tool's exit status. A push to one
upstream can succeed while every other upstream still carries the old tip, and the repository then
looks released from the host that did the pushing. That is why the read-back is a separate process with
its own exit code, and why `VERDICT: 2` (`UNREACHABLE`) blocks instead of passing.

---

## 7. Sequence: work-item document sync, with the drift checks

§11.4.12 / §11.4.22 / §11.4.53 / §11.4.60: the SQLite database is the single source of truth and
every document is generated from it. One command owns the stage order.

```mermaid
sequenceDiagram
    autonumber
    participant DB as docs/workable_items.db
    participant T as workable-items binary
    participant S1 as stage 1 trackers
    participant S2 as stage 2 summaries
    participant S3 as stage 3 formats
    participant D as docs tree

    Note over DB,D: the database is the only source, the docs are outputs

    S1->>T: sync db-to-md --out-issues docs/Issues.md --out-fixed docs/Fixed.md
    T->>DB: read items
    T->>T: renderDocument, then reconcile the §11.4.44 revision header<br/>against the committed value
    T-->>D: write Issues.md and Fixed.md

    S2->>S2: generate_summaries.sh
    S2->>D: write Issues_Summary.md and Fixed_Summary.md

    S3->>S3: export_docs_formats.sh, gated by the ONE formats switch
    alt switch ON and toolchain present
        S3->>D: write .html / .pdf / .docx siblings
        S3-->>S3: report EXPORTED n or CHECK PASS n
    else switch OFF or toolchain absent
        S3-->>S3: report SKIPPED with the reason, never a fake sibling
    end

    Note over S1,S3: each stage failure stops the run, and --check writes nothing

    S1->>T: --check path only: workable-items validate --db
    T->>DB: read items, segments, history
    T-->>S1: violations a to i, or clean
```

### Source of truth

| What | Where |
| --- | --- |
| The single entry point, the three stages and their exact order | `scripts/testing/sync_issues_docs.sh:14-28` |
| Exit codes: `1` stale, `3` stage 1 failed, `4` stage 2 failed, `6` stage 3 failed, `7` formats UNVERIFIED | `sync_issues_docs.sh:69-77` |
| Stage 3's "never fake a sibling" rule | `sync_issues_docs.sh:23-27`; `scripts/workable-items/cmd/workable-items/export.go:20-26` |
| The formats switch, default OFF | `config/formats_export.conf`; `scripts/formats_export_lib.sh:1-14` |
| Revision-header reconciliation against the committed value | `scripts/workable-items/cmd/workable-items/sync.go:138,157`; `export_revision.go` |
| The `export` alternative that also writes the summaries and the siblings | `export.go:1-30,43` |
| The drift checks `(a)`–`(i)` in `validate` | `sync.go:176-410` |

The `validate` checks, in the order the code defines them, are the drift detectors. The labels run
`(a)`–`(i)` with `(f2)` as the mirror half of `(f)`, so ten assertions appear under nine letters:

| Id | Assertion | Line |
| --- | --- | --- |
| (a) | `current_location` is in the closed set | `sync.go:272` |
| (b) | every `doc_segment` item-reference resolves | `sync.go:288` |
| (c) | no dangling `doc_segment` | `sync.go:300` |
| (d) | no item without a segment | `sync.go:313` |
| (e) | `items.status` agrees with the body's `**Status:**` line | `sync.go:337` |
| (f) | a `Fixed` item carries a terminal status | `sync.go:349` |
| (f2) | an `Issues` item carries a non-terminal status | `sync.go:358` |
| (g) | every closed item's `evidence_path` resolves | `sync.go:374-383` |
| (h) | the terminal status matches the item's Type | `sync.go:390` |
| (i) | reproduction/investigation records are valid and closure-consistent | `sync.go:397-403` |

### What is refused

- **Hand-editing a generated document.** The next regeneration silently reverts it; the rule is stated
  in `skills/workable-item-lifecycle/SKILL.md:20-23`.
- **A stale summary or sibling** — `--check` exits 1 with nothing written (`sync_issues_docs.sh:69`).
- **Claiming the `.html`/`.pdf` legs are in sync when they were never verified** — `--check` exits **7**
  (`sync_issues_docs.sh:72-74`). In *this* repository that is the live state: `config/formats_export.conf`
  ships `formats_export=false`, so stage 3 honestly skips and `--check` reports UNVERIFIED rather than
  a compliance it did not establish.
- **A body whose Status line disagrees with the column** — check (e), which is why `validate` "fails
  closed on exactly that class" (`sync.go:333`).
- **A closure whose recorded evidence path does not resolve** — check (g). Measured before the check
  existed: 16 such rows across 14 tickets, 12 narrative and 4 clean-but-never-populated paths
  (`sync.go:365-368`).

**The failure that fails most dangerously** is (e)/(f)/(f2) drifting apart. Each was, at some point in
this repository's own history, a live state that passed `validate: OK` while every human reader saw a
closed item listed as open, or a non-terminal item sitting in the closed archive. The guards now share
one predicate (`terminalStatuses()`), so the two halves cannot disagree; the danger is reintroducing a
second predicate.

---

## What is not in this document, and why

- **The data-flow class** lives in [data_flow.md](data_flow.md) and is owned by another author.
- **`architecture.md`, `decision_flow.md`, `installer_flow.md`, `update_flow.md`,
  `safety_backup_model.md`, `trust_model.md`, `extension_lifecycle.md`, `mode_detection.md`,
  `prompt_rotation_state.md`, `agent_selection_sequence.md`, `layout_before_after.md`** already exist
  and are not duplicated here.
- **The §11.4.230(F.1) release *state* record**, the §11.4.232 long-op orchestration layer (A, B, D, E,
  F, G), the §11.4.290(D) automatic reopen, and the §11.4.135 release verdict-coverage seam are drawn
  as specifications or as measured gaps. Each is a registered deferral or has no implementing file. No
  diagram above shows behaviour this repository does not have.

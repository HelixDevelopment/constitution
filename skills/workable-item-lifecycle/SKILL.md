---
name: workable-item-lifecycle
description: Use when moving a tracked item through its lifecycle — starting work, marking it ready for testing, closing it, reopening it, marking it obsolete or operator-blocked — or when asked which Status/Type value is legal, how to close a Feature vs a Bug, why the Issues/Fixed docs must be regenerated rather than hand-edited, what a reopen must record, what belongs in a per-item testing diary, or whether an item may be counted as done (PROVISIONAL-DONE) before its verification has run.
version: 1.4.0

# --- HXC-159 F-13 superset fields (HelixCode builtin_skills REPL loader) ---

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-07-15 |
| Last modified | 2026-12-05T19:10:37Z |
| Status | active |

## Table of contents

- [Status — closed set (§11.4.15 / §11.4.21 / §11.4.90)](#status-closed-set-11415-11421-11490)
- [Type — closed set (§11.4.16)](#type-closed-set-11416)
- [Closure vocabulary is TYPE-AWARE (§11.4.33)](#closure-vocabulary-is-type-aware-11433)
- [Closure requires captured evidence — always (§11.4.123 / §11.4.108)](#closure-requires-captured-evidence-always-114123-114108)
- [Reproduce first: the `Reproduction:` record (§11.4.292)](#reproduce-first-the-reproduction-record-114292)
- [Reproduction and investigation states (§11.4.294)](#reproduction-and-investigation-states-114294)
- [Reopening (§11.4.34 / §11.4.55)](#reopening-11434-11455)
- [Provisional-done: optimistic done with background verification (§11.4.290)](#provisional-done-optimistic-done-with-background-verification-114290)
- [Operator-blocked is a LAST resort (§11.4.21)](#operator-blocked-is-a-last-resort-11421)
- [Obsolete needs a reason + a triple check (§11.4.90)](#obsolete-needs-a-reason-a-triple-check-11490)
- [Nothing may sit un-wired forever (§11.4.197)](#nothing-may-sit-un-wired-forever-114197)
- [Per-item testing diary (§11.4.149)](#per-item-testing-diary-114149)
- [Practical rules](#practical-rules)

# Optional fields consumed ONLY by helix_code's internal regex-triggered REPL

# completion-prompt loader (markdown_skills.go). Other Agent-Skills-format

# consumers ignore unknown YAML keys. Carried forward verbatim from the

# pre-superset builtin_skills copy — never invented (§11.4.6).

triggers:

  - "(?i)^how do i (?:properly )?(?:close|reopen|start|finish|block|obsolete)\\b.*\\b(?:workable )?item\\b.*$"
  - "(?i)^(?:what|which) (?:status|type)\\b.*\\b(?:workable )?items?\\b.*$"
  - "(?i)^(?:close|reopen|mark)\\b.*\\bworkable item\\b.*$"
requires_isolation: false
---

# Workable Item Lifecycle

The workable-items **SQLite DB is the single source of truth** (§11.4.93,
tracked in git per §11.4.95). Issues / Fixed / the summaries and their HTML /
PDF / DOCX siblings are **generated outputs** (§11.4.12 / §11.4.53 / §11.4.65 /
§11.4.106). **Never hand-edit a generated doc** — change the DB and regenerate,
or the next regeneration silently reverts your edit.

## Status — closed set (§11.4.15 / §11.4.21 / §11.4.90)

`Queued` · `In progress` · `Ready for testing` · `In testing` · `Reopened` ·
`Operator-blocked` · terminal closure · `Obsolete (→ Fixed.md)`

## Type — closed set (§11.4.16)

`Bug` · `Feature` · `Task`. No fourth value. `Task` is the lowest-stakes default
when genuinely ambiguous.

## Closure vocabulary is TYPE-AWARE (§11.4.33)

| Type | Closure Status |
| --- | --- |
| `Bug` | `Fixed (→ Fixed.md)` |
| `Feature` | `Implemented (→ Fixed.md)` |
| `Task` | `Completed (→ Fixed.md)` |

Closing a `Feature` as "Fixed", or a `Task` as "Implemented", is a §11.4.33
violation. All three are semantically equivalent ("closed, positive evidence
captured") but the literal must match the Type.

## Closure requires captured evidence — always (§11.4.123 / §11.4.108)

An item may be closed **only** with rock-solid captured proof (§11.4.5 /
§11.4.69 / §11.4.107). **Forbidden as proof:** metadata-only, configuration-only,
absence-of-error, and grep-without-runtime.

"Done" means the item's **runtime signature verifies on a clean deployment**
(§11.4.108) — source-committed ≠ artifact-contains-it ≠ active-on-clean-target ≠
works-for-the-user. Green at the source layer says nothing about the other three.

If you are unsure **how** to validate something, that is a research trigger, not
a licence to accept a weak PASS: do the deep research first (§11.4.123).

## Reproduce first: the `Reproduction:` record (§11.4.292)

Operator rule (2026-11-03, CRITICAL): every issue being fixed is **reproduced LIVE
first** (on the target where it was reported; for code that runs only on the host,
the real code on the host with the real input), before any cause hypothesis is acted
on and before any fix is written. The result is recorded on a `**Reproduction:**`
line in the item body. A new `Bug` starts with `**Reproduction:** none — UNREPRODUCED`.

| Result (closed set) | Item label | Fix may land | Can reach VERIFIED-DONE |
| --- | --- | --- | --- |
| `reproduced-live` | `REPRODUCED` | yes | yes |
| `reproduced-host-fixture` | `REPRODUCED` only on a `host-only` surface, else `UNREPRODUCED` | yes (PROVISIONAL-DONE only while `UNREPRODUCED`) | only on a `host-only` surface |
| `not-reproducible-with-evidence` | `UNREPRODUCED` | no fix against the unobserved symptom | no (closure only via Obsolete `not-reproducible`) |
| `blocked-no-device-with-recorded-blocker` | `UNREPRODUCED` | PROVISIONAL-DONE only | no |

```text
**Reproduction:** <result> — surface <live-target|host-only> — command <exact command> — red <evidence path> sha256 <hash> at <ISO timestamp> — ids <item, run, test> — build <build id / artifact fingerprint> — target <board serial | rig | service | fixture sha256> — signature <symptom signature>
```text

- **The fix is confirmed by a GREEN on the SAME command, the SAME target identity
  and the SAME symptom signature** (only the polarity flag flipped), appended to the
  same line as `— green <path> sha256 <hash> at <timestamp> — artifact <fixed fingerprint>`.
  Any other GREEN promotes nothing.

- **Blocked** (no device): the fix may land only as PROVISIONAL-DONE, labelled
  `UNREPRODUCED` everywhere (e.g. "PROVISIONAL-DONE, UNREPRODUCED"); its verification
  job starts with the live RED on the pre-fix artifact; its root-cause claim stays
  `UNCONFIRMED:`. The blocker record states WHAT / WHY / UNBLOCK CONDITION / WHO.

- **Not reproducible** needs the exact reported sequence, the reported build, the
  declared number of attempts and a **positive control needle** (the instrument reads
  the signature TRUE on a known-bad run); without the needle it is a blind instrument.

- **Root cause** is a FACT only after a decisive experiment (remove the cause: signature
  FALSE; restore it: TRUE). The fix ships with a deterministic LIVE coverage test with a
  control needle; a `host-substitute` test is allowed only when live is impossible and is
  labelled so.

**Boundary.** The workable-items engine in this repository does not yet validate the
`Reproduction:` line; the item-level gate is a registered deferral (OWED-GATE-174).

## Reproduction and investigation states (§11.4.294)

Operator rule (2026-11-03): every defect item (Type `Bug`, or any item whose closure
claims a defect removed) carries TWO tracker fields, and every derived document and the
external-tracker mirror QUOTE them from the parent item, never retype them. The database
is the source; the `**Reproduction:**` (§11.4.292) and `**Investigation:**` body lines
are the mirror and carry the details; a body line whose first token disagrees with its
field fails the validator. Default `UNSET` = never assessed (permanent for a non-defect
item); `UNREPRODUCED` = assessed, no capture exists.

| Field | Closed vocabulary |
| --- | --- |
| `reproduction_state` | `UNSET` · `UNREPRODUCED` · `reproduced-live` · `reproduced-host-fixture` · `not-reproducible-with-evidence` · `blocked-no-device-with-recorded-blocker` |
| `investigation_state` | `UNSET` · `not-started` · `in-progress` · `root-cause-found-with-evidence` · `root-cause-unconfirmed` · `closed-no-defect` |

One spelling of every state: the long `blocked-no-device-with-recorded-blocker` (the §11.4.292(B) spelling) is what is stored, rendered and quoted; the short
form is an alias that is read and never written (input alias only: `blocked-no-device`): a flag value or an import cell may carry it, the engine
normalises it before storage, and a `**Reproduction:**` body line that starts with it is a validator problem, not a state.

A state above the defaults needs a captured evidence path + sha256, written in the same
transaction; if the evidence stops resolving the state is demoted (`reproduced-*` to
`UNREPRODUCED`, `root-cause-found-with-evidence` to `root-cause-unconfirmed`) and the
demotion is shown, never silent. A state change is not a status change.

| Transition | `reproduction_state` | `investigation_state` |
| --- | --- | --- |
| fix commit; `Ready for testing` / `In testing` (PROVISIONAL-DONE) | `reproduced-live`, `reproduced-host-fixture` or `blocked-no-device-with-recorded-blocker` | `root-cause-found-with-evidence` (`root-cause-unconfirmed`, written `UNCONFIRMED:`, only with `blocked-no-device-with-recorded-blocker`) |
| PROVISIONAL-DONE to a closure value (VERIFIED-DONE) | `reproduced-live`, or `reproduced-host-fixture` on a `host-only` surface | `root-cause-found-with-evidence` |
| `Obsolete` with reason `not-reproducible` | `not-reproducible-with-evidence` | `closed-no-defect` |
| non-defect item | `UNSET`, permanently | `UNSET`, permanently |

`UNSET`, `UNREPRODUCED` and `not-reproducible-with-evidence` never carry a fix commit
(no fix against a symptom never observed); everything that is not `reproduced-live` /
`host-only` stays PROVISIONAL-DONE and is labelled `UNREPRODUCED`. **The symptom observed
again after the fix is the §11.4.290(D) contrary evidence:** reopen the item (§11.4.34),
set the reproduction back to `reproduced-live` and the investigation back to `in-progress`
(or `root-cause-unconfirmed` when the capture contradicts the earlier cause) in the same
transaction, and record `**Reproduction-Regress:**` and `**Investigation-Regress:**` lines.
Lost evidence demotes the state; it does not reopen the item.

```text
**Reproduction:** none — UNREPRODUCED

- Symptom signature: <the single machine-checkable predicate that reads TRUE while the defect is present>
- RED: <exact command, with its environment and the polarity flag at its RED value>
- RED evidence: <path> sha256 <hash> at <ISO-8601> (target <board serial | rig id | fixture sha256>)
- GREEN: <the same command with the polarity flag flipped, on the fixed artifact>
- Rig needed: <board / phone / rig, and whether it is attached now>
- Missing: <what is absent for the next state: a capture, a device, an artifact>
**Investigation:** not-started

- Root cause: <FACT chain with an evidence path per link | UNCONFIRMED: <hypothesis>>
- Decisive experiment: <cause removed: signature FALSE; cause restored: TRUE; evidence path>
- Open: <questions, each written UNCONFIRMED: until captured>
```text

A VERIFIED-DONE closure adds `**Closure-Record:**` (final reproduction with the same
command / target / signature, final investigation, live coverage test with determinism and
control needle). **Boundary.** The workable-items engine in this repository does not yet
implement the two columns or the transition validator; the item-level gates are the
registered deferrals OWED-GATE-177, OWED-GATE-178 and OWED-GATE-179.

## Reopening (§11.4.34 / §11.4.55)

A reopen is a **demotion from closed** and therefore requires positive evidence
captured under the conditions that re-exposed the defect (§11.4.7). Record:

- **By:** `AI` or `User`
- **On:** ISO date
- **Reason:** from the closed vocabulary — `test-failed` ·
  `manual-testing-detected` · `captured-evidence-contradicts` ·
  `end-user-report` · `cycle-re-discovered` · `design-reconsidered`

- **Evidence:** path to the captured artefact

Items with `reopens_count > 0` carry a per-item reopen history doc. A high
reopen count is the strongest empirical fragility signal — those cases get the
**deepest live-testing scrutiny, and they get it FIRST** (§11.4.189 / §11.4.132).

## Provisional-done: optimistic done with background verification (§11.4.290)

Operator rule (2026-10-27): mark things done and release ASAP, but validate and
verify against machine evidence **always, in parallel, in the background**; if
verification finds a problem, **reopen**; "until it is proved not done, consider
it done". This does not contradict "closure requires captured evidence" above —
the two govern different things:

| State | What it claims | Status literal it rides on | Counts as done for planning, roadmap, release scope | May be called verified / fixed / passing |
| --- | --- | --- | --- | --- |
| `PROVISIONAL-DONE` (alias `done-provisional`) | implemented AND wired, verification job scheduled, no verdict yet | `Ready for testing` or `In testing` **plus** a `**Verification:** provisional …` line | yes | **never** |
| `VERIFIED-DONE` | runtime signature verified on a clean target, class floor met, proof captured | the §11.4.33 closure value (`Fixed` / `Implemented` / `Completed (→ Fixed.md)`) | yes | yes |
| `REOPENED` | contrary evidence exists | `Reopened` + `**Reopened-Details:**` | no | no |

The Status closed set above is **not extended** — the tracker's schema rejects
(or silently demotes to `Queued`) any other literal, so the provisional state is
a `Verification:` line on an existing Status, never a new Status word.

**Marking an item PROVISIONAL-DONE.** Allowed only when the item is implemented
and wired (§11.4.197) **and** its background verification job is already
scheduled. Record both in the same commit / regeneration as the Status write:

```text
**Verification:** provisional — job <id> — checks <runtime signature> — layer <user-visible|runtime|artifact|source> — target <fingerprint> — artifact <fix fingerprint> — due <ISO timestamp>
```text

No scheduled job means the item stays `In progress`. A mitigation or a
state-only repair is not an implementation and is not PROVISIONAL-DONE either.
The line sits within eight non-blank lines of the item heading. A PROVISIONAL-DONE
item stays in the Issues file; it is **never** a row of the Fixed file.

**What reopens it, automatically.** A verification check of at least the declared
layer's evidence class that FAILs on an artifact whose fingerprint equals the fix's
artifact fingerprint, on the same target, from an instrument proven by its control
needle. The job's epilogue (or the next sweep within one development cycle) sets
`Reopened` and writes `**Reopened-Details:**` as in the section above (reason
normally `test-failed` or `captured-evidence-contradicts`, evidence = the job's
evidence path); the reopens count increments. The reopen is **never silent**: the
next changelog, roadmap, burndown and Issues documents show it by id, reason and
evidence path.

**What does NOT reopen it** (and is never grounds to verify either): a RED on a
pre-fix artifact (that is the §11.4.115 baseline, not contrary evidence); a check
on the wrong target or fingerprint; an instrument that is BLIND or errored; a check
of a lower evidence class than the layer's floor.

**Overdue.** A job that is overdue, never ran, or is BLIND past its due time neither
promotes nor demotes the item. It stays PROVISIONAL-DONE, is labelled
`verification OVERDUE`, is listed in every roadmap and release note, and goes to the
front of the re-run queue. Promotion to VERIFIED-DONE needs a PASS at or above the
floor class on the matching artifact and target, then the normal closure +
Issues→Fixed migration.

**Labelling and counts.** Report the two populations separately everywhere (Issues,
summaries, roadmap, burndown, changelog, status messages): write "V verified + P
provisional (O overdue)", never a bare "N done". A PROVISIONAL-DONE item is never in
a verified, fixed-and-verified, passing or green count.

**Releasing on provisional work.** Allowed for the release classes the project
declares provisional-eligible (default: dev and pre-release only). The changelog must
list, separately and in this order: VERIFIED (evidence path + sha256), PROVISIONAL
(pending job id, what it checks, target, layer, due time, the exact command or queue
entry that runs it), REOPENED since the previous release, OVERDUE. This does not
relax any seam that already refuses on a missing verdict for its registered guard
set (§11.4.115(F) / §11.4.135 / §11.4.236); those are relaxed only through the
explicit recorded override of §11.4.236(4) or a §11.4.271 waiver.

**Boundary.** This section describes the rule. The tracker field, the scheduler and
the auto-reopen executor are each consuming project's own tracked work; the
workable-items engine in this repository does not yet validate the `Verification:`
line.

## Operator-blocked is a LAST resort (§11.4.21)

Only after documenting exhaustion of every self-resolution path (available
CLI/API access, subagent delegation, existing tooling, a captured fallback,
external research). It must state **WHAT / WHY (each exhausted alternative) /
UNBLOCK CONDITION / WHO**. A fake `Operator-blocked` is a covenant violation at
the planning layer.

## Obsolete needs a reason + a triple check (§11.4.90)

Reasons: `superseded-by-design-change` · `superseded-by-later-mandate` ·
`feature-removed` · `duplicate-of` · `unsupported-topology` ·
`not-reproducible`. Removing an existing end-user capability additionally
requires **asking the operator first** (§11.4.122) — never a silent removal.

## Nothing may sit un-wired forever (§11.4.197)

Every started effort — research, spike, design doc, half-landed feature — reaches
a **terminal state**: fully COMPLETED *and wired* (integrated and used by
default, not parked behind a dead flag) **or** explicitly, evidence-backed
CLOSED. There is no third "sitting in the backlog un-wired" state.

## Per-item testing diary (§11.4.149)

Append-only, one entry per test event: date/time · tested-by · result ·
observations · action taken + why. **A PASS entry without an evidence path is
rejected by the schema** — that constraint is the anti-bluff mechanism, not
paperwork.

## Practical rules

- Update Status as work actually progresses — a stale Status is a lie the whole
  pipeline reads.

- Every status change flows **DB → regenerate docs**, in the same commit.
- Fix ⇒ a permanent regression guard (§11.4.135), authored RED on the broken
  artifact and flipped GREEN on the fixed one (§11.4.115).

- Scope (§11.4.293): work only on main-Roadmap items, inside the issue's codebase
  context. Every commit names its item with a `Roadmap-Item: <id>` trailer; every
  path outside that context gets an `Out-of-scope: <path> — <reason> — <justification>`
  trailer, reason exactly one of `fix-gate-or-test` · `generated-regeneration` ·
  `upstream-merge` · `operator-order`; anything else is split into its own item or
  reverted.

- Images (§11.4.293): a flashed image is compared test by test with the previously
  flashed image on the same board and harness; only `NO-WORSE-PROVEN` lets it be
  released or tagged as no worse (a baseline PASS that is INCONCLUSIVE, SKIPPED or
  absent is a regression).

- States (§11.4.294): a defect item carries `reproduction_state` and `investigation_state`
  (default `UNSET`); VERIFIED-DONE needs `reproduced-live` (or `reproduced-host-fixture` on a
  `host-only` surface) and `root-cause-found-with-evidence`; derived documents and the
  tracker mirror quote both from the parent item.

# P4 #1 — Guard-Custody Chain (BUILD)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T23:05:00Z |
| Status | active |

## Table of contents

- [1. What this work delivered, and what it explicitly does NOT claim](#1-what-this-work-delivered-and-what-it-explicitly-does-not-claim)
- [2. Measured starting state (§11.4.262 — machine-produced, needled)](#2-measured-starting-state-114262-machine-produced-needled)
  - [2.1 The done-claiming population](#21-the-done-claiming-population)
- [3. The three seams — what is built, what is owed](#3-the-three-seams-what-is-built-what-is-owed)
- [4. What was built](#4-what-was-built)
  - [4.1 The chain the gate enforces, link by link](#41-the-chain-the-gate-enforces-link-by-link)
  - [4.2 Why a sidecar store, and why a SET ratchet](#42-why-a-sidecar-store-and-why-a-set-ratchet)
  - [4.3 The ratchet's four mechanical fences](#43-the-ratchets-four-mechanical-fences)
- [5. Verification (§11.4.262 — machine-created evidence)](#5-verification-114262-machine-created-evidence)
  - [5.1 The paired §1.1 mutation test](#51-the-paired-11-mutation-test)
  - [5.2 The meta-test was itself mutated (a guard never seen failing is unvalidated)](#52-the-meta-test-was-itself-mutated-a-guard-never-seen-failing-is-unvalidated)
  - [5.3 Wiring proven end-to-end (not asserted)](#53-wiring-proven-end-to-end-not-asserted)
  - [5.4 Control needles (§11.4.201(6)(7)(b), §11.4.273)](#54-control-needles-11420167b-114273)
  - [5.5 §11.4.18 documentation debt did not grow](#55-11418-documentation-debt-did-not-grow)
- [6. Correction to a premise supplied with this task (reported, not silently repeated)](#6-correction-to-a-premise-supplied-with-this-task-reported-not-silently-repeated)
- [7. Owed work — stated as gaps, NOT as done](#7-owed-work-stated-as-gaps-not-as-done)
- [8. Honest boundary (§11.4.6)](#8-honest-boundary-1146)
- [9. Reproduce this report](#9-reproduce-this-report)

**Phase:** P4 BUILD
**Mission:** `docs/mission/v74/MISSION.md` (v74 Production-Readiness)
**Produced by:** P4 #1 guard-custody worker (subagent)
**Source of truth:** `docs/workable_items.db` (read-only in every measurement below)
**Repository:** `main` @ `ee17deea8741` + this worker's uncommitted changes

## 1. What this work delivered, and what it explicitly does NOT claim

**Delivered:** the §11.4.146(D3) status-custody chain as an executable mechanism —
a store, a full-table sweep gate, a one-time brownfield ratchet, a §1.1 paired
mutation test, and the wiring that makes the sweep run on a real build.

**NOT claimed:** none of the 65 pre-existing done-claiming items is now guarded.
The gate reports `complete=0` today, and that zero is the honest measurement, not
a failure of the mechanism. `§11.4.146(D3)(6)` / `§11.4.135(5)` require exactly
this: the pre-existing backlog is snapshotted once and made **visible and
monotone-decreasing**, not retroactively declared fixed. A worker that reported
"65 items now guarded" on the strength of a schema landing would be the
PASS-bluff this anchor exists to prevent.

## 2. Measured starting state (§11.4.262 — machine-produced, needled)

Every figure below came from a read-only query or from the gate itself. Nothing
was counted by reading Markdown.

| Fact | Measured | Instrument |
| --- | --- | --- |
| Total workable items | **616** | `SELECT COUNT(*) FROM items` |
| Done-claiming ("done/ready") items | **65** | the 5 declared statuses (§2.1) |
| … with a complete custody chain | **0** | `CUSTODY: complete=0` |
| … accepted into the ratchet baseline | **65** | `config/custody_ratchet.tsv` |
| Registered guards in the store | **0** | `NEEDLE: N3-store guards_registered=0` |
| Machine-written verdict pairs | **0** | `SELECT COUNT(*) FROM verdicts` |

### 2.1 The done-claiming population

| Status | Count | In the binding set? |
| --- | --- | --- |
| `Completed (→ Fixed.md)` | 24 | yes — terminal |
| `Fixed (→ Fixed.md)` | 22 | yes — terminal |
| `Ready for testing` | 16 | **yes** — ready-class (§11.4.226(4)) |
| `Implemented (→ Fixed.md)` | 3 | yes — terminal |
| `Obsolete (→ Fixed.md)` | 3 | **no** — closed-not-fixed (§11.4.90) |
| `Queued` / `In progress` / `Reopened` / `Operator-blocked` | 548 | no |

By type: 23 `Bug`, 3 `Feature`, 39 `Task` — which sets the §11.4.226 evidence
floors the sweep enforces (a `Bug` needs runtime-class evidence; a `Task`'s floor
is source).

`Ready for testing` **is** in the binding set on purpose. `§11.4.226(4)` measured
that a ready-class status functions as design-complete-but-UNVERIFIED and once
parked 42% of a done-claiming population — so a custody chain that skipped it
would re-open that exact hole.

## 3. The three seams — what is built, what is owed

`§11.4.146(D3)` names three seams. Only Seam B is built here.

| Seam | Requirement | State |
| --- | --- | --- |
| **A** | the tracker engine REFUSES a done/ready transition while the chain is incomplete | **NOT BUILT** — the Go engine (`scripts/workable-items/`) is untouched. `custody_sweep.py --seam a` reports `SEAM-A: UNWIRED` |
| **B** | the full-table sweep gate | **BUILT + WIRED + PROVEN** (§4) |
| **C** | the release seam blocks on verdict coverage of the candidate artifact | **NOT BUILT** — `§11.4.135(2)` territory; separate work |

Seam A being unwired is an **honest, reported gap**, not a silent one. A green
Seam-B sweep must never be read as "the engine refuses bad writes" — it does not
yet. `custody_sweep.py --seam a` exists precisely so that debt stays counted
(§11.4.227(A) discipline).

## 4. What was built

| Artifact | Path | Role |
| --- | --- | --- |
| Custody schema | `scripts/custody/custody_schema.sql` | `guard_registry`, `verdicts`, `v_custody_verdict_pair` — links 2–5 as DATA |
| Schema applier | `scripts/custody/apply_custody_schema.sh` | Idempotent create/upgrade + read-back verification |
| **The sweep (Seam B)** | `scripts/custody/custody_sweep.py` | The full-table gate |
| Gate wrapper | `scripts/gates/cm_status_custody_sweep.sh` | Gate-site entry (the §11.4.32 sweep runs gates as `bash <runner>`) |
| **§1.1 pair** | `scripts/custody/custody_sweep_mutation_test.sh` | 38 discriminators incl. the mandated golden-bad |
| Consumer DATA | `config/custody.conf` | This project's SSoT path, statuses, evidence floors |
| Ratchet baseline | `config/custody_ratchet.tsv` | 65 accepted ids, shrink-only |
| Permanent exits | `config/custody_ratchet_exited.tsv` | Empty; append-only |
| Adoption log | `config/custody_ratchet_adoptions.log` | One audited line |
| Wiring | `config/constitution_rules_sweep.tsv` | Row `CON-STATUS-CUSTODY-SWEEP` |
| Guides (§11.4.18) | `docs/scripts/custody_sweep.md` + 3 siblings | User guides |

### 4.1 The chain the gate enforces, link by link

| Link | Check | Finding class on failure |
| --- | --- | --- |
| L1 | status ∈ declared done/ready set | — (classification) |
| L2 | `guard_registry` row keyed by the **exact** stable id | `L2-NO-GUARD` |
| L3 | guard path exists **and** is executable | `L3-GUARD-NOT-EXECUTABLE` |
| L4 | RED exit ≠ 0 + GREEN exit = 0 on **distinct** fingerprints | `L4-NO-VALID-VERDICT-PAIR`, `L4-GREEN-ITERATIONS-BELOW-FLOOR` |
| L5 | pair's evidence class ≥ the item type's floor, both evidence files exist | `L5-EVIDENCE-CLASS-BELOW-FLOOR`, `L5-EVIDENCE-FILE-MISSING` |
| — | item is unguarded and not in the ratchet | `RATCHET-GROWTH` |
| — | item is in the ratchet but this row is uncommitted | `RATCHET-WIDENED-UNCOMMITTED` |
| — | item once held custody and lost it | `EXITED-RE-ENTRY` |

### 4.2 Why a sidecar store, and why a SET ratchet

- **Sidecar `docs/custody.db`**: the chain is evidence *about* items, not item
  attributes. It keeps the tracker engine's schema/migrations untouched
  (§11.4.93 stays the source of truth for items), keeps verdict writes from
  churning the tracked tracker binary, and lets any consumer point `custody_db`
  wherever it likes.
- **A set, not a count**: a count cannot distinguish "item A left, item B
  entered" from "nothing changed" — one swap keeps the count level while the
  disease spreads. `§11.4.135(5)` says "the live unguarded set must be a
  **subset** of the snapshot", so subset semantics is the only faithful form.

### 4.3 The ratchet's four mechanical fences

1. **Day-one green** — the pre-existing backlog is snapshotted once (audited in
   `custody_ratchet_adoptions.log`, requiring a stated `ratchet_adoption_reason`).
2. **No growth** — an unguarded item absent from the snapshot is
   `RATCHET-GROWTH`, a hard FAIL.
3. **No widening** — a snapshot row absent from the committed `HEAD` blob is
   `RATCHET-WIDENED-UNCOMMITTED`.
4. **No re-entry** — an item in the permanent-exit ledger that loses custody is
   `EXITED-RE-ENTRY`, a hard FAIL even though it is also ratcheted.

`--write-baseline` refuses any set that is not a strict subset (except the single
adoption run), so the tool seam cannot widen the fence; a hand-edit is a visible
review diff, which is the §11.4.227(A)-style boundary stated honestly.

## 5. Verification (§11.4.262 — machine-created evidence)

### 5.1 The paired §1.1 mutation test

```
META RESULT: pass=38 fail=0
META: ALL DISCRIMINATORS BEHAVED (§1.1 pair satisfied)
```

38 discriminators, each asserting an **exact exit code and the `VERDICT:` line**,
so a `SKIP` (3) can never be read as a `PASS` (0) and a `BLIND` (2) can never be
read as either. The mandated `§11.4.146(D3)(5)` fixture — *"a temporary SSoT
overlay holding a terminal item with NO custody chain; the meta-test RUNS the
sweep against it and requires FAIL"* — is `GOLDEN-BAD`; it **runs** the sweep, it
does not grep it.

### 5.2 The meta-test was itself mutated (a guard never seen failing is unvalidated)

| Mutant | Intent | Result |
| --- | --- | --- |
| **A** — `chain_status` always returns complete | "the gate asserts nothing" | **KILLED** (20 pass / 18 fail, exit 1) |
| **B** — `growth` always empty | "permissive ratchet accepts every new item" | **SURVIVED at first** (36/36) → **fixed → KILLED** (36/2) |
| restored | — | 38/38 GREEN |

**Mutant B is reported rather than quietly repaired.** It exposed a real defect:
`RATCHET-GROWTH` was a declared-but-never-emitted constant, so the ratchet
decision was not load-bearing — enforcement came only from the per-link findings,
and a ratchet that silently accepted every new unguarded item was invisible. The
fix emits the policy finding from the computed growth set and two assertions
(`CUSTODY-FINDING[RATCHET-GROWTH]` and `new=1`) now kill the mutant. This is
exactly the §11.4.115(F)(3) case: instrumentation never observed failing on the
genuine defect mints no confidence.

### 5.3 Wiring proven end-to-end (not asserted)

```
$ bash scripts/verify-all-constitution-rules.sh --only CON-STATUS-CUSTODY-SWEEP
CON-STATUS-CUSTODY-SWEEP           PASS   rc=0
SWEEP-RESULT|PASS|checks=1|pass=1|fail=0|blind=0|skip=0
```

The `WIRING` case additionally de-wires the row from a **copy** and requires the
predicate to flip to "unwired", because a wiring check that can only ever return
"wired" is the grep-only meta-assertion the anchor forbids.

### 5.4 Control needles (§11.4.201(6)(7)(b), §11.4.273)

The sweep emits three needles on every run, because a zero is not evidence until
the instrument is proven able to see:

```
NEEDLE: N1-rows item_rows=616 ok          # the SSoT read sees rows
NEEDLE: N2-classifier done_ready_statuses=5 ok  # the filter returns True then False
NEEDLE: N3-store guards_registered=0 ok   # the store is READABLE, and genuinely empty
```

N3 is the crucial one: 0 registered guards and an unreadable store are different
facts, and the sweep distinguishes them by an actual read — an unreadable store
is `BLIND` (2), never "0 guards, all clear".

### 5.5 §11.4.18 documentation debt did not grow

```
CM-SCRIPT-DOCS-RATCHET: SUMMARY current=19 baseline=19 delta=0 failures=0
CM-SCRIPT-DOCS-RATCHET: PASS — §11.4.18 debt holds at the checked-in ceiling
```

## 6. Correction to a premise supplied with this task (reported, not silently repeated)

The brief stated *"22 of the 65 done-claiming items have their id in no executable
file at all"*. Measured with a control-needled `git grep` over **tracked** files
(positive needle `CM-STATUS-CUSTODY-SWEEP` = 3 files; negative needle a
randomly-generated token = 0 files):

| Definition of "appears in" | Ids with no hit |
| --- | --- |
| any tracked file | **0** / 65 |
| `scripts/**` or `tests/**` (runnable code) | **23** / 65 |
| `scripts/gates/**` (named by an actual gate) | **58** / 65 |

So the premise **replicates at 23 rather than 22** under the "runnable code"
reading; the 1-item difference is a definition or snapshot delta I did **not**
reconcile by guessing (§11.4.6). The materially stronger figure is the last row:
**58 of 65** done-claiming items are named by no gate whatsoever — which is the
real shape of the gap this work addresses, and which the custody mechanism now
makes mechanically visible per item.

A needle lesson worth recording: my first "fabricated" negative control
(`ATM-99999999`) matched a pre-existing Go test sentinel
(`scripts/workable-items/cmd/workable-items/t103_review_remediation_test.go:115`).
A needle assumed absent was present; the measurement was refused and re-run with
a randomly generated token. That is §11.4.273(f) — an empty result is not a
finding until the instrument is proven able to see *and* the needle is proven
absent.

## 7. Owed work — stated as gaps, NOT as done

These are **not yet registered as workable items in `docs/workable_items.db`**.
Registering them is the recommended next step (they would land as `Task`/`Bug`
items via the project's own engine, respecting intake rules the parent owns).
They are enumerated here in full so nothing is lost (§11.4.197 intent), and this
section states plainly that they are untracked rather than pretending otherwise.

| # | Owed work | Anchor | Why it matters |
| --- | --- | --- | --- |
| W1 | **Seam A** — make the engine refuse a done/ready transition while the chain is incomplete | §11.4.146(D3)(2) | Without it a raw write is only caught at the *next* sweep |
| W2 | **Seam C** — release seam blocks on verdict coverage of the candidate fingerprint | §11.4.146(D3)(4), §11.4.135(2) | The tag path still never consults custody |
| W3 | **Guard the 65** — one registered guard + RED/GREEN pair + class-matched evidence per item, ratcheting the snapshot down | §11.4.146(D3)(1) | The whole point; 65 items of work |
| W4 | Wire the sweep into the **commit/pre-build** seam as well as the §11.4.32 pull sweep | §11.4.146(D3)(3) | Today it runs on the constitution-pull sweep |
| W5 | A `--seam a`/`--seam c` marker contract so the debt is machine-visible, not just printed | §11.4.227(A) | Keeps W1/W2 counted |
| W6 | Guard-harness that WRITES verdict rows (`written_by='harness'`) so no human hand-authors a verdict | §11.4.115(F)(1) | The schema forbids the label; nothing yet produces it |

## 8. Honest boundary (§11.4.6)

- The binding proves that **no status outruns its evidence** and that a reported
  defect cannot silently return **under the guard's conditions**. It does **not**
  prove any feature bug-free (§11.4.186 family dedup still applies).
- A miscalibrated oracle still passes L4/L5 — goldens are necessary, not
  sufficient (§11.4.107(10)).
- `written_by='harness'` prevents a row legally declaring itself hand-authored;
  it does **not** prove a harness wrote it. Forgery resistance stays with
  §11.4.115(F) fingerprint re-verification and §11.4.268, layered.
- The ratchet is mechanically monotone at the **tool** seam; a committed hand-edit
  that widens the snapshot is a reviewed diff, not a mechanical refusal.
- `complete=0` is the accurate state today. A later revision of this document must
  only lower the ratchet count when items genuinely earn custody.

## 9. Reproduce this report

```bash
# the gate
bash scripts/gates/cm_status_custody_sweep.sh

# the §1.1 pair
bash scripts/custody/custody_sweep_mutation_test.sh

# the wiring, through the real §11.4.32 sweep
bash scripts/verify-all-constitution-rules.sh --only CON-STATUS-CUSTODY-SWEEP

# the owed Seam A, reported not assumed
python3 scripts/custody/custody_sweep.py --config config/custody.conf --seam a
```

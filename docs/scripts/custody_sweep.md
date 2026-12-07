# custody_sweep.py

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T19:31:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The second closure shape — `closure_kind`](#the-second-closure-shape-closure_kind)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Output shape](#output-shape)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **§11.4.146(D3) Seam B** gate: a **full-table** status-custody sweep.

`§11.4.146(D3)` binds a done-claiming status write to a four-link machine chain
and names three seams. This script is Seam B — the build-time sweep that
re-checks **every** done/ready item in the tracker single-source-of-truth, so a
status written around the sanctioned path (a raw SQLite write, a legacy DB
predating the enforcement) is caught at the next sweep rather than never. It is a
full-table sweep and not a diff check on purpose: the failure it exists to catch
produces no diff to scope to.

The five links, evaluated per item:

| Link | Requirement | Anchor |
| --- | --- | --- |
| L1 | status ∈ the consumer-declared `done_ready_statuses` | §11.4.146(D3) |
| L2 | a `guard_registry` row keyed by the item's **exact** stable id | §11.4.146(D3)(1) |
| L3 | that guard's `guard_path` exists **and** is executable | §11.4.146(D3)(1) |
| L4 | a valid RED+GREEN pair: RED exit ≠ 0, GREEN exit = 0, **distinct** fingerprints | §11.4.115(F)(2) |
| L5 | the pair's evidence class meets the item's defect-layer floor, and both evidence files exist | §11.4.226(1)(2) |

### The second closure shape — `closure_kind`

Not every done-claiming item changed executable behaviour. An item whose whole
content was prose (a README cell, an FAQ line, a documented known limit) or
bookkeeping (a ledger row, a tracker field) has **no executable subject**, so
forcing an executable guard onto it forces the author to write a script that
greps the prose just written — a text tautology, i.e. the bluff class the whole
chain exists to remove. The `evidence_closures` table carries that case, with
`closure_kind` from the **closed** set `{behaviour, evidence-only}`.

A `behaviour` record is a **declaration only**: it satisfies nothing and the
five links above still decide. An `evidence-only` record is a real alternative
closure, admitted only when **all** of these hold:

| Link | Requirement |
| --- | --- |
| L1' | the **admissible** kind, re-derived by the sweep, is `evidence-only` |
| L2' | `reason_code` ∈ `evidence_only_reason_codes` (the consumer's closed set) |
| L3' | `justification` ≥ `evidence_only_min_justification` |
| L4' | the evidence artifact exists, hashes to `evidence_sha256`, is a non-executable surface, and is **not degenerate** (≥ `evidence_only_min_evidence_bytes` bytes and carrying non-whitespace content) |
| L5' | `subject_paths` **equals** the path set re-read from `git show <commit_ref>`, that commit names the item id (§11.4.293(A)), **some ref contains** that commit, and every path in it is non-executable-class |

**Why a behaviour item cannot use it — structurally, not by policy.** The
admissible kind is *not* read from the record. The sweep derives it from data
the closing author does not control in that row:

- `Bug` and `Feature` derive `behaviour` unconditionally — §11.4.16 defines both
  as executable-behaviour claims;
- a Type whose declared `evidence_floor.<Type>` is above `source` derives
  `behaviour` — a consumer that says a closure owes artifact- or runtime-class
  evidence has said a zero-class closure cannot close it;
- any item holding a `guard_registry` row derives `behaviour` — a registered
  executable guard **is** proof of an executable subject;
- only an **exact-membership** `Task` with no guard can derive `evidence-only`,
  and L5' then makes a prose-only commit the proof: a commit that names the item
  *and* touches an executable path is refused.

**What the exact membership closed (adversarial round, 2026-12-06).** Deriving
from "not a `Bug` and not a `Feature`" handed the cheapest closure shape to
every **misspelling** of `Bug`: `bug`, ` bug`, `Bug `, `BUG` and the empty cell
all passed as clean evidence-only closures on a consumer whose tracker carries
no `Type` CHECK (the shape this suite's own fixture models). An unclassified
Type now takes the conservative default of §11.4.201(4) — never the cheapest
oracle. Three further holes from the same round are closed and each is pinned
by a mutant that restores it:

- a **0-byte** evidence artifact (or the literal `n/a`) digest-matched forever
  and closed a done-claim — L4' now enforces non-degeneracy;
- a **dangling** `commit_ref` (an amended-away or never-delivered commit) was
  accepted as a change record — L5' now requires containment by some ref (any
  ref, not `HEAD`, so a sweep on an older branch is not a false refusal);
- a **CI workflow / build file** counted as prose because its extension was in
  the consumer's non-executable set — a `.github/workflows/*.yml` change now
  classifies executable-class by PATH, whatever its extension.

A contradicted declaration is a hard `EVK-KIND-REFUSED` finding whether or not
the item also holds a chain — a wrong record is a wrong record.

**Reported separately, never folded in.** An evidence-only closure counts in
`evidence_only=`, never in `complete=`, and emits a
`CUSTODY-INFO[EVIDENCE-ONLY]:` line. A reader can therefore always tell a
chain-guarded item from a prose-closed one.

## Prerequisites

- `python3` (stdlib only: `sqlite3`, `argparse`, `subprocess`, `json`, `pathlib`).
- A custody store created by `apply_custody_schema.sh` (the `guard_registry` +
  `verdicts` tables and the `v_custody_verdict_pair` view).
- A consumer configuration file (see `config/custody.conf` and
  `--print-example-config`).

## Usage examples

```bash
# The gate path (what the §11.4.32 sweep runs)
bash scripts/gates/cm_status_custody_sweep.sh

# Direct engine invocation, explicit config and root
python3 scripts/custody/custody_sweep.py \
    --config config/custody.conf --root .

# One-time brownfield adoption (writes the ratchet; requires ratchet_adoption_reason)
python3 scripts/custody/custody_sweep.py --config config/custody.conf --write-baseline

# Shrink the ratchet after items earn custody (refuses any growth)
python3 scripts/custody/custody_sweep.py --config config/custody.conf --write-baseline

# Report whether Seam A (engine write-time refusal) is wired — never assumed
python3 scripts/custody/custody_sweep.py --config config/custody.conf --seam a

# A documented example configuration
python3 scripts/custody/custody_sweep.py --print-example-config
```

## Edge cases

- **Zero items in the SSoT** → `BLIND` (exit 2). An empty tracker is
  *empty-or-blind*, never "nothing to guard" (§11.4.201(6)).
- **Custody store absent or unreadable** → `BLIND`. A store that cannot be read
  is not a store with zero guards.
- **Declared ratchet file absent** → `BLIND`, unless the run is the one-time
  adoption (`--write-baseline` against no snapshot and no committed version).
- **Zero registered guards** → legitimate, and reported as
  `NEEDLE: N3-store guards_registered=0 ok`, not as an error.
- **An out-of-set `evidence_floor.*` value** → `BLIND` (config error). It is
  never silently replaced by the default.
- **No `--config` and no `CUSTODY_CONFIG`** → `SKIP` (exit 3). Custody
  enforcement is simply not adopted for that consumer; a SKIP is never a PASS.
- **`--write-baseline` with new unguarded items** → `FAIL`. The ratchet only
  shrinks (§11.4.135(5)).
- **An item listed in the permanent-exit ledger and unguarded again** → `FAIL`,
  even if the snapshot also lists it. Custody, once held and lost, is never
  re-adopted as debt.
- **An evidence-only closure on a `Bug`, a `Feature`, a mis-typed/unclassified
  Type, a Type whose declared floor is above `source`, or an item holding a guard
  row** → `FAIL` (`EVK-KIND-REFUSED`). The shape is not available to a
  behaviour item, whatever the record says.
- **An evidence-only closure whose evidence file is gone or has changed** →
  `FAIL`. The digest is re-checked every run, so replacing the file silently
  invalidates the closure.
- **An evidence-only closure whose evidence artifact is degenerate** (0 bytes,
  whitespace only, or below `evidence_only_min_evidence_bytes` — the literal
  `n/a` is the canonical case) → `FAIL`. A digest match proves only that the
  file did not change; it does not prove the file says anything (§11.4.38).
- **An evidence-only closure whose `commit_ref` is contained by no ref** (a
  dangling, amended-away or never-delivered commit) → `FAIL`. The change record
  must have reached the history the sweep judges. Containment by ANY ref counts,
  so a legitimate sweep on a branch cut before the work landed is not refused.
- **An evidence-only closure whose subject touches a CI workflow, build file or
  hook wiring** (`.github/workflows/*`, `.gitlab-ci.yml`, `Makefile`, `justfile`,
  `Dockerfile`, `.pre-commit-config.yaml`, …) → `FAIL`. Those files exist to run
  commands, so no extension makes them a non-executable surface.
- **An evidence-only closure whose declared `subject_paths` omit a path the
  commit really touched** → `FAIL`. The commit is re-read; a hidden executable
  path is caught here.
- **An evidence-only closure with `evidence_only_reason_codes` undeclared** →
  `BLIND` (config error). The closed set is consumer DATA and is never guessed.
- **An out-of-set `closure_kind`, a sub-floor justification, a non-hex digest or
  an empty `commit_ref`** → refused **by the schema itself** (§11.4.241): the
  illegal states are unrepresentable, not merely checked.
- **A custody store predating `evidence_closures`** → the table is absent, which
  is genuinely zero closures (a declaration cannot exist without a place to
  store it); the sweep runs normally rather than going `BLIND`.

## Internal behaviour

1. **Needles first.** N2 (the done/ready classifier) is exercised against a
   synthetic done row and a synthetic not-done row *before any store read*. N1
   (row visibility) and N3 (store visibility) follow. A null is never evidence
   until the instrument is proven able to see (§11.4.201(7)(b), §11.4.273).
2. **Read-only.** Both databases are opened with `mode=ro`. The one and only
   mutation is `--write-baseline`, which rewrites the ratchet
   write-temp-then-rename (atomic) and appends one line to the adoption log.
3. **Set semantics for the ratchet.** The snapshot is a *set* of item ids, not a
   count, because a count cannot distinguish "item A left, item B entered" from
   "nothing changed" — a single swap would keep the count level while the
   disease spread.
4. **Anti-widening.** The snapshot may not gain rows versus its committed
   version: rows present in the working file but absent from the `HEAD` blob are
   `RATCHET-WIDENED-UNCOMMITTED` findings.
5. **Policy and links are separate findings.** `RATCHET-GROWTH` says *this item
   was never admitted to the backlog*; the L2–L5 findings say *what is missing*.
   Both are emitted so neither can mask the other. (Measured: emitting only the
   link findings let a permissive-ratchet mutant survive.)
6. **Multi-guard items.** An item with several registered guards is complete
   when **at least one** guard holds the whole chain; a broken extra guard
   neither rescues nor condemns a good one.
7. **Closure kind is derived, then compared.** Each done/ready item's
   `closure_kind` record (if any) is checked against a derivation from the
   item's Type and the presence of a guard row; a mismatch is a
   `EVK-KIND-REFUSED` / `EVK-KIND-UNKNOWN` record finding, reported before the
   per-item link findings because it explains why the item is in the chain path
   at all. Record findings are never ratchet-excused — old debt does not make a
   wrong record acceptable.
8. **Record fields are re-verified against reality.** The evidence digest, the
   commit's existence, its changed-path set and each path's executable class are
   all re-read (§11.4.200: a record's own fields are not proof of themselves).

### Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | `PASS` | Every done/ready item holds a complete chain, or is ratcheted |
| 1 | `FAIL` | At least one finding |
| 2 | `BLIND` | The instrument could not see |
| 3 | `SKIP` | Custody enforcement not adopted |

Callers MUST parse the `VERDICT:` line and MUST NOT infer a verdict from the exit
code alone.

## Output shape

```
NEEDLE: N1-rows item_rows=<n> ok
NEEDLE: N2-classifier done_ready_statuses=<n> ok
NEEDLE: N3-store guards_registered=<n> ok
CUSTODY-INFO[EVIDENCE-ONLY]: <id> reason=<code> commit=<ref> evidence=<path> — …
CUSTODY-INFO[RATCHETED]: <id> accepted brownfield debt (<reason>)
CUSTODY-INFO[SHRINKABLE]: <id> is now resolved (chain or evidence-only closure) — …
CUSTODY-FINDING[<CLASS>]: <item> <detail>
CUSTODY: done=<n> complete=<n> evidence_only=<n> incomplete=<n> ratchet=<n> new=<n>
VERDICT: PASS|FAIL|BLIND|SKIP
```

`complete` and `evidence_only` are **separate on purpose**: an evidence-only
closure never inflates `complete`, so a prose-closed item can never be read as
chain-guarded.

Finding classes: `L1-STATUS-UNCLASSIFIED`, `L2-NO-GUARD`,
`L3-GUARD-NOT-EXECUTABLE`, `L4-NO-VALID-VERDICT-PAIR`,
`L4-GREEN-ITERATIONS-BELOW-FLOOR`, `L5-EVIDENCE-CLASS-BELOW-FLOOR`,
`L5-EVIDENCE-FILE-MISSING`, `L5-EVIDENCE-CLASS-UNKNOWN`, `RATCHET-GROWTH`,
`RATCHET-WIDENED-UNCOMMITTED`, `EXITED-RE-ENTRY`, `EVK-KIND-UNKNOWN`,
`EVK-KIND-REFUSED`, `EVK-CLOSURE-INCOMPLETE`.

## Related scripts

- `scripts/gates/cm_status_custody_sweep.sh` — the gate-site wrapper the
  §11.4.32 sweep executes (it runs every `gate` row as `bash <runner>`).
- `scripts/custody/custody_schema.sql` — the store this script reads.
- `scripts/custody/apply_custody_schema.sh` — creates/upgrades that store.
- `scripts/custody/custody_sweep_mutation_test.sh` — the §1.1 pair proving this
  gate can fail.
- `config/custody.conf` — this repository's consumer DATA.

## Last verified

2026-12-06 (re-run at 19:2xZ after the evidence-class derivation landed) —
`custody_sweep_mutation_test.sh` **105 pass / 4 fail**. The stable, expected failures
are the PRE-EXISTING `REAL-TREE` pair: the live tracker genuinely fails this gate, so
`REAL-TREE` and `REAL-TREE emits its machine-readable CUSTODY counts` both require a
PASS the tree cannot give — measured on the same tree by
`bash scripts/gates/cm_status_custody_sweep.sh`:
`CUSTODY: done=104 complete=22 evidence_only=0 incomplete=82 ratchet=52 new=30`
(exit 1). The other two failures on that run — `PAIR-EVIDENCE-UNBOUND names the unbound
capture` and `PAIR-BINDING-GOLDEN-FALSE` — are a LIVE finding, not an expected-failure
allowance: the `L5-EVIDENCE-UNBOUND` binding check did not fire on its fixture, so it is
recorded here as open and must be re-run before this block is quoted as a clean bill.
The evidence-class derivation discriminators that this change added are GREEN, including
the engine-level mutants that disable the derivation and make both dodge fixtures PASS.

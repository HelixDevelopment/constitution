# custody_schema.sql

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T18:52:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The `closure_kind` axis](#the-closure_kind-axis)
  - [Why a sidecar database, not tables in the tracker SSoT](#why-a-sidecar-database-not-tables-in-the-tracker-ssot)
  - [Illegal states are unrepresentable, not merely checked](#illegal-states-are-unrepresentable-not-merely-checked)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **§11.4.146(D3) status-custody chain, as DATA**. This schema carries the four
links a done-claiming status requires before it is allowed to stand:

```
item status ∈ done/ready
  ⇒ a guard_registry row keyed by the item's EXACT stable id
  ⇒ an executable registered guard
  ⇒ the §11.4.115(F) machine-written RED+GREEN verdict pair
  ⇒ evidence whose CLASS meets the item's defect-layer floor (§11.4.226)
```

It is the schema **only** — project-agnostic (§11.4.28(B)). No item id, guard
path or project literal appears here; the consumer supplies its SSoT path, status
sets, evidence floors and ratchet files as DATA through `config/custody.conf`
(§11.4.35).

### The `closure_kind` axis

Not every done-claiming item changed executable behaviour. An item whose whole
content was prose (a README cell, an FAQ line, a documented known limit) or
bookkeeping (a ledger row, a tracker field) has **no executable subject**, so a
five-link chain cannot express it: link 2 is `NOT NULL` and link 3 re-checks
executability. `evidence_closures` is that missing shape, with `closure_kind`
from the closed set `{behaviour, evidence-only}`:

| kind | meaning | what satisfies the sweep |
| --- | --- | --- |
| `behaviour` | the item changed executable behaviour | the five-link chain, unchanged — the record is a **declaration only** |
| `evidence-only` | the item changed no executable surface | the closure record itself, but only after the sweep re-verifies every field |

**The dodge is closed structurally, not by policy.** `closure_kind` is a
declaration the sweep never trusts: it re-derives the *admissible* kind from the
item's `Type` in the tracker SSoT, from the consumer's declared
`evidence_floor.<Type>`, and from whether a guard row exists — none of which the
closing author controls from inside the closure row. So a `Bug` or a `Feature`
(§11.4.16 defines both as executable-behaviour claims), a Type whose declared
floor is above `source`, or any item holding a `guard_registry` row (a registered
executable guard *is* proof of an executable subject), can never hold an
admissible `evidence-only` closure. The eligible Type test is **exact
membership** of `{Task}`, never "not a Bug and not a Feature": an empty, padded,
mis-cased or foreign Type is UNCLASSIFIED and takes the conservative default of
§11.4.201(4) rather than the cheapest closure shape. For the one remaining shape
— a `Task` with no guard — the declared `subject_paths` must **equal** the path
set re-read from `git show <commit_ref>`, every path in it must be
non-executable-class (a CI workflow or build file is executable by PATH whatever
its extension), and some ref must **contain** that commit (a dangling commit was
never delivered). The escape therefore requires forging a git history, not
ticking a box, and a contradicted declaration is a hard `EVK-KIND-REFUSED`
finding rather than a silently ignored one.

Which checks live in SQL and which in the sweep is deliberate: `closure_kind` is
a universal closed set (§11.4.17), so it is a `CHECK` here and an out-of-set
value is **unrepresentable**. `reason_code` is consumer DATA (§11.4.35), so the
schema can only require non-emptiness — membership is enforced by the sweep
against `config/custody.conf`, and an undeclared set with a live closure is a
CONFIG ERROR (fails closed, never an assumed set).

### Why a sidecar database, not tables in the tracker SSoT

The chain is **separate evidence about** the items, not item attributes. Keeping
it out of `docs/workable_items.db` means:

1. the tracker engine's own schema and migrations are untouched — it stays the
   single source of truth for **items** (§11.4.93);
2. verdict writes, which happen on every guard run, do not churn the tracked
   tracker binary;
3. a consumer may point `custody_db` at any store it likes without a tracker
   migration.

The join across the two stores is done by `custody_sweep.py` on the item's exact
stable id.

### Illegal states are unrepresentable, not merely checked

The `CHECK` constraints are the *type-system / API-shape* rungs of §11.4.241, not
documentation. A verdict row **cannot** be stored with an empty fingerprint, an
out-of-set evidence class, an empty evidence path, zero iterations, a writer
label other than `harness`, or a `RED` that exited 0. `v_custody_verdict_pair` is
the API shape: a *valid pair* is defined once, in SQL, so no caller can invent a
weaker one.

## Prerequisites

- `sqlite3` (≥ 3.24 for the view and the `IF NOT EXISTS` forms used).

## Usage examples

```bash
# Apply directly (idempotent)
sqlite3 docs/custody.db < scripts/custody/custody_schema.sql

# Preferred: apply with a verified read-back
bash scripts/custody/apply_custody_schema.sh docs/custody.db
```

Registering a chain (illustrative; the consumer's guard harness performs these):

```sql
INSERT INTO guard_registry(guard_id, item_id, guard_path, feature_class)
VALUES ('G-ATM-001', 'ATM-001', 'guards/atm_001.sh', 'runtime');

-- RED on the PRE-fix artifact, exit != 0
INSERT INTO verdicts(guard_id, item_id, polarity, exit_code,
                     artifact_fingerprint, evidence_class, evidence_path, iterations)
VALUES ('G-ATM-001', 'ATM-001', 'RED', 1, 'fp-pre-fix', 'runtime',
        'qa-results/atm_001/red.log', 1);

-- GREEN on the fixed artifact, exit 0, DIFFERENT fingerprint, >= 3 iterations
INSERT INTO verdicts(guard_id, item_id, polarity, exit_code,
                     artifact_fingerprint, evidence_class, evidence_path, iterations)
VALUES ('G-ATM-001', 'ATM-001', 'GREEN', 0, 'fp-post-fix', 'runtime',
        'qa-results/atm_001/green.log', 3);
```

## Edge cases

- **Re-applying** — every statement is `IF NOT EXISTS`; a second run changes
  nothing.
- **A verdict pair on the SAME fingerprint** — legal to *store*, but
  `v_custody_verdict_pair` yields no row, so the sweep reports
  `L4-NO-VALID-VERDICT-PAIR`. The pair rule is the anti-"fix was never deployed"
  guard (§11.4.115(F)(2)).
- **A `RED` with exit 0** — rejected by the row-level `CHECK`; a "reproduction"
  that never failed is blind (§11.4.1).
- **A guard belonging to several guards for one item** — allowed; the sweep
  requires **at least one** complete chain.
- **An out-of-set `evidence_class`** — rejected at insert, so a wrong-layer
  oracle cannot be stored (§11.4.226(3)).
- **An out-of-set `closure_kind`, a sub-floor `justification`, a non-hex
  `evidence_sha256`, an empty `commit_ref`, `subject_paths` or `item_id`** —
  each rejected at insert (§11.4.241 rung 1). A non-conforming writer cannot
  store the illegal state at all.
- **A store predating `evidence_closures`** — `IF NOT EXISTS` creates the table
  and the `custody_meta` version is lifted `1 → 2` in place, so the applier's
  read-back can distinguish a current store from a stale one.
- **A store predating `verdicts.evidence_sha256`** — the column is part of the schema
  (nullable: rows recorded before it existed carry NULL). `CREATE TABLE IF NOT EXISTS`
  cannot add a column, so `apply_custody_schema.sh` adds it with an idempotent
  `ALTER TABLE` when absent; without it the recorder's insert would fail on an old store.

## Internal behaviour

| Object | Role |
| --- | --- |
| `guard_registry` | Link 2 — exact-id registration (indexed on `item_id`) |
| `verdicts` | Links 3–4 — machine-written verdicts with class + fingerprint + iterations |
| `v_custody_verdict_pair` | The **oracle seam**: a valid RED+GREEN pair, weakest-link evidence class, on distinct fingerprints |
| `evidence_closures` | The `closure_kind` axis — one record per item; `behaviour` is a declaration, `evidence-only` is a real alternative closure the sweep re-verifies |
| `custody_meta` | Applied schema version (`2`), so an old store is detectable and is not silently accepted |

The view's `pair_evidence_class` is the pair's **weakest** link: a runtime-class
GREEN cannot rescue a source-class RED.

### Honest boundary (§11.4.6)

`written_by = 'harness'` is enforced as the only legal value. That prevents a row
from legally declaring itself hand-authored; it does **not** prove a harness
wrote it. Provenance against forgery stays with §11.4.115(F) fingerprint
re-verification and §11.4.268 tamper evidence — layered, not eliminated.

For an `evidence-only` closure the same boundary applies: the sweep proves the
evidence file still hashes to the recorded digest, that the artifact is
non-degenerate, and that the recorded commit touched only non-executable paths
and is contained by a ref. It does **not** prove that commit is the only one the
item's work landed in — splitting a real fix into an undeclared executable
commit is forgery that only review and §11.4.268 tamper evidence can catch. What
the mechanism removes is the **silent** escape: a plain declaration with nothing
re-verified behind it.

## Related scripts

- `scripts/custody/apply_custody_schema.sh` — the idempotent applier.
- `scripts/custody/custody_sweep.py` — the gate that reads this store.
- `docs/scripts/custody_sweep.md`, `docs/scripts/apply_custody_schema.md`.

## Last verified

2026-12-06 — a fresh store applies as `tables=4 views=1 version=2` and re-applies
byte-identically; a simulated v1 store (table dropped, version `1`) upgrades in
place to `tables=4 version=2`. `v_custody_verdict_pair` yields a row for a
distinct-fingerprint pair and none for a same-fingerprint pair (fixture
`L4-SAME-FINGERPRINT`). Every `evidence_closures` CHECK is exercised by the
refusal fixtures `EVK-SCHEMA-CHECK` in `custody_sweep_mutation_test.sh`.

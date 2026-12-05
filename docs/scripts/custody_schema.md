# custody_schema.sql
**Revision:** 1
**Last modified:** 2026-12-05T22:50:00Z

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

## Internal behaviour

| Object | Role |
| --- | --- |
| `guard_registry` | Link 2 — exact-id registration (indexed on `item_id`) |
| `verdicts` | Links 3–4 — machine-written verdicts with class + fingerprint + iterations |
| `v_custody_verdict_pair` | The **oracle seam**: a valid RED+GREEN pair, weakest-link evidence class, on distinct fingerprints |
| `custody_meta` | Applied schema version, so an old store is detectable |

The view's `pair_evidence_class` is the pair's **weakest** link: a runtime-class
GREEN cannot rescue a source-class RED.

### Honest boundary (§11.4.6)

`written_by = 'harness'` is enforced as the only legal value. That prevents a row
from legally declaring itself hand-authored; it does **not** prove a harness
wrote it. Provenance against forgery stays with §11.4.115(F) fingerprint
re-verification and §11.4.268 tamper evidence — layered, not eliminated.

## Related scripts

- `scripts/custody/apply_custody_schema.sh` — the idempotent applier.
- `scripts/custody/custody_sweep.py` — the gate that reads this store.
- `docs/scripts/custody_sweep.md`, `docs/scripts/apply_custody_schema.md`.

## Last verified

2026-12-05 — applied to `docs/custody.db`; `tables=3 views=1 version=1`;
`v_custody_verdict_pair` proven to yield a row for a distinct-fingerprint pair and
no row for a same-fingerprint pair (fixture `L4-SAME-FINGERPRINT`).

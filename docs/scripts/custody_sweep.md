# custody_sweep.py
**Revision:** 1
**Last modified:** 2026-12-05T22:50:00Z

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

### Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | `PASS` | Every done/ready item holds a complete chain, or is ratcheted |
| 1 | `FAIL` | At least one finding |
| 2 | `BLIND` | The instrument could not see |
| 3 | `SKIP` | Custody enforcement not adopted |

Callers MUST parse the `VERDICT:` line and MUST NOT infer a verdict from the exit
code alone.

## Related scripts

- `scripts/gates/cm_status_custody_sweep.sh` — the gate-site wrapper the
  §11.4.32 sweep executes (it runs every `gate` row as `bash <runner>`).
- `scripts/custody/custody_schema.sql` — the store this script reads.
- `scripts/custody/apply_custody_schema.sh` — creates/upgrades that store.
- `scripts/custody/custody_sweep_mutation_test.sh` — the §1.1 pair proving this
  gate can fail.
- `config/custody.conf` — this repository's consumer DATA.

## Last verified

2026-12-05 — `custody_sweep_mutation_test.sh` 38/38 GREEN; the real tree reports
`done=65 complete=0 incomplete=65 ratchet=65 new=0`; two independently authored
mutants both killed.

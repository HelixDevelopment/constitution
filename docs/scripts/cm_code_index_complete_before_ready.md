# cm_code_index_complete_before_ready.sh — CM-CODE-INDEX-COMPLETE-BEFORE-READY gate

**Revision:** 1
**Last modified:** 2026-12-07T15:23:40Z

| Field | Value |
| --- | --- |
| Gate | `CM-CODE-INDEX-COMPLETE-BEFORE-READY` (constitution §11.4.275(C)) |
| Script | `scripts/gates/cm_code_index_complete_before_ready.sh` |
| Paired §1.1 mutation test | `scripts/gates/cm_code_index_complete_before_ready_mutation_test.sh` |
| Deferral retired | `OWED-GATE-097` |
| Last verified | 2026-12-07 |

## Overview

Asserts that a code index is **complete before it is called ready**. §11.4.275(C): an index is ready
only when its pending work is zero, its state reports complete, its file count is within the consumer
tolerance of the accepted expected count, and its required schema indexes exist — "calling a partial
index ready is a §11.4 PASS-bluff".

The failure mode is silent: a half-built index still answers every query, with fewer or wrong
results, and nothing errors. The only signal is the index's own internal accounting, which is what
this gate reads.

## Design: delegate, never re-implement

The completeness contract is **already implemented** by the sanctioned helper
`codegraph_safe_helper.py verify` — the same code path the writer uses to accept its own runs. This
gate **invokes** that path instead of re-deriving its arithmetic, so the gate and the writer cannot
drift apart (§11.4.74, §11.4.224(A)). The gate adds the one condition the helper does not check —
§11.4.275(C)'s "required schema indexes exist" — read directly from the index's own schema.

## Prerequisites

- `bash`, `python3` (stdlib `sqlite3`).
- The sanctioned helper (default `<repo>/scripts/codegraph/codegraph_safe_helper.py`).
- An index at `<root>/.codegraph/codegraph.db`. Absent ⇒ `SKIP` (3), never a pass.

## Usage examples

```bash
# this repository
./scripts/gates/cm_code_index_complete_before_ready.sh

# with an accepted expected file count and a tolerance (§11.4.35 consumer DATA)
./scripts/gates/cm_code_index_complete_before_ready.sh --expected 530000 --tolerance-pct 2

# machine-readable
./scripts/gates/cm_code_index_complete_before_ready.sh --json

# prove the gate is load-bearing
bash scripts/gates/cm_code_index_complete_before_ready_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND / config error · `3` SKIP (no index in scope).

## What it asserts

| Check | Condition | Evidence class |
| --- | --- | --- |
| `needle` | a known-present table (`files`) is found and a fabricated table is not | instrument validation |
| `delegated` | `codegraph_safe_helper.py verify` exits 0 — state complete, files non-zero, pending zero, accounting agrees, count within tolerance | runtime (the helper's own measurement) |
| `evaluated` | the contract emitted at least one `VERIFY … PASS` line | instrument validation |
| `schema` | `idx_unresolved_status` on `unresolved_refs(status)` exists; `files` has a primary/unique key | source (index schema) |

Every failing `VERIFY <name> FAIL …` line is quoted verbatim, so a FAIL is diagnosable without
re-running anything (§11.4.201(5)).

## Edge cases

- **No `.codegraph/codegraph.db`** → `SKIP` (3). Latent per §11.4.96; absence is not evidence the
  index was complete.
- **Corrupt / unreadable index** → `BLIND` (2), never a pass. The needle step refuses first.
- **Helper missing** → `BLIND` (2). The gate will not re-implement the contract to work around it.
- **Contract emits no `VERIFY` line** → `BLIND` (2). A silent instrument is not a clean index.
- **`--expected` omitted** → the count-vs-expected assertion is simply not part of the contract run;
  the other conditions still decide.

## Internal behaviour

1. Refuses if the root or the helper is unusable (BLIND, not a pass).
2. Opens the index `mode=ro`, enumerates `sqlite_master`, and validates its own instrument with a
   positive and a negative needle (§11.4.201(6)–(7), §11.4.273).
3. Runs `codegraph_safe_helper.py verify <root> [--expected N --tolerance-pct P]` — the real
   invocation path — and passes its `VERIFY …` lines through.
4. Requires at least one evaluated PASS, so a silent run can never read as clean.
5. Reads the required indexes from the schema.
6. Emits a single `VERDICT:` line and, with `--json`, one JSON document.

Read-only throughout: the database is never written and no server is started.

## Related scripts

- `scripts/codegraph/codegraph_safe_helper.py` — the delegated completeness contract (`verify`).
- `scripts/codegraph/codegraph_safe.sh` — the only sanctioned writer; gates its own runs on the same
  contract.
- `scripts/gates/cm_codegraph_bulk_by_backlog.sh` — sibling gate; the same `idx_unresolved_status`
  index it requires is what makes the bounded pending-backlog probe possible.
- `scripts/gates/cm_codegraph_single_writer.sh` — the one-writer discipline for the same index.

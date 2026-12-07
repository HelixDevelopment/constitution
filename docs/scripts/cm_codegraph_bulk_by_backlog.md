# cm_codegraph_bulk_by_backlog.sh — CM-CODEGRAPH-BULK-BY-BACKLOG gate

**Revision:** 1
**Last modified:** 2026-12-07T15:23:40Z

| Field | Value |
| --- | --- |
| Gate | `CM-CODEGRAPH-BULK-BY-BACKLOG` (constitution §11.4.275(G), §11.4.80(5)) |
| Script | `scripts/gates/cm_codegraph_bulk_by_backlog.sh` |
| Paired §1.1 mutation test | `scripts/gates/cm_codegraph_bulk_by_backlog_mutation_test.sh` |
| Deferral retired | `OWED-GATE-104` |
| Last verified | 2026-12-07 |

## Overview

Asserts that the CodeGraph launcher classifies a `sync` as **BULK by its pending backlog** — never by
a stored-row count — and takes the conservative supervised path whenever the backlog cannot be proven
small.

§11.4.275 forensic FACT 5 / §11.4.80(5): the recorded incident was a launcher that classified `sync`
by *rows already stored* instead of pending backlog, and therefore ran a bulk job of tens of millions
of references on the stock runner, foreground and unsupervised. The trap is asymmetric and silent — a
database that is already large looks "done" by stored rows while a huge unresolved-reference backlog
is still owed, so the wrong classification picks the unsafe path exactly when the bulk window is most
dangerous (the FK-cascade full-scan hazard).

## Prerequisites

- `bash`, `python3` (stdlib `sqlite3`).
- `<root>/scripts/codegraph/codegraph_safe.sh` (the launcher) and
  `<root>/scripts/codegraph/codegraph_safe_helper.py` (the decision point).
- Absent launcher ⇒ `SKIP` (3), never a pass.

## Usage examples

```bash
# this repository, using the launcher's own default threshold
./scripts/gates/cm_codegraph_bulk_by_backlog.sh

# a small threshold keeps fixture databases tiny and the run fast
./scripts/gates/cm_codegraph_bulk_by_backlog.sh --threshold 5

# prove the gate is load-bearing
bash scripts/gates/cm_codegraph_bulk_by_backlog_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND / config error · `3` SKIP (no CodeGraph launcher).

## What it asserts — and the evidence class of each part (§11.4.226)

`B1`–`B3` are **runtime class**: they execute the launcher's own decision point
(`codegraph_safe_helper.py pending`) against fixture databases and read its exit code. `B4` is
**source class**: a static guard on the launcher's wiring, because the classification cannot be
driven end-to-end without a real CodeGraph distribution and a multi-hour index run. The verdict
composes both and states which is which.

| Check | Condition | Class |
| --- | --- | --- |
| `B1` stored-volume-independence | 5,000 stored rows + **zero** pending ⇒ `BELOW` | runtime |
| `B2` threshold-inclusive | pending == N ⇒ `AT_OR_ABOVE`; pending == N−1 ⇒ `BELOW` | runtime |
| `B3` unknown-not-small | without `idx_unresolved_status` ⇒ `UNKNOWN` (3), never a small verdict | runtime |
| `B4` launcher-wiring | the **sole** `BULK=0` sits on the probe's `0)`/BELOW branch; the probe is invoked as `"$HELPER" pending "$P" --threshold …` | source |

B1 is the decisive direction: it proves stored volume does not drive the decision.

## Edge cases

- **No launcher** → `SKIP` (3). Latent per §11.4.96.
- **Helper missing** → `BLIND` (2); the gate will not re-implement the decision point.
- **Probe returns `UNKNOWN` on a valid fixture** → `BLIND` (2), because no neighbouring result is
  then interpretable.
- **Classification region not locatable** → `FAIL` naming `region-not-found`. The gate will not
  silently pass a launcher whose documented classification shape it cannot verify.
- **`dbinfo` present in the region** is *not* a failure. `dbinfo` answers "is there a readable
  populated DB at all?" and its failing branch is the conservative BULK one. Treating its mere
  presence as the defect would be a §11.4.201(1) false-positive refusal; the invariant is instead
  that incremental is reachable only from the probe's BELOW branch.

## Internal behaviour

1. Builds fixture databases in a `mktemp -d` (removed on exit) — the real index is never opened.
2. Runs the real `pending` sub-command against each fixture and classifies the result.
3. Validates its own instrument with a negative control needle before trusting a clean reading.
4. Statically parses the launcher's `BULK=1` … `if [ "$BULK" -eq 0 ]` region and asserts the single
   incremental path.
5. Emits `BULK_CLASS <check> PASS|FAIL|SKIP …` lines and one `VERDICT:` line.

The launcher is **read, never executed**: running it requires the real distribution and a live index.

## Related scripts

- `scripts/codegraph/codegraph_safe.sh` — the only sanctioned writer; the classification this gate guards.
- `scripts/codegraph/codegraph_safe_helper.py` — the `pending` decision point executed here.
- `scripts/codegraph/fk_cascade_probe.py` — the FK-cascade hazard probe that makes "bulk on stock" unsafe.
- `scripts/gates/cm_code_index_complete_before_ready.sh` — sibling gate; it requires the same
  `idx_unresolved_status` index this probe needs to answer at bounded cost.

# cm_correlation_id_threaded_across_boundaries.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Inventory format](#inventory-format)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Control needles (§11.4.201(6)/(7)(b))](#control-needles-11420167b)
- [Related scripts](#related-scripts)
- [Declared NOT-CHECKED gap (§11.4.6)](#declared-not-checked-gap-1146)
- [Last verified](#last-verified)

## Overview
The `CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES` gate for **§11.4.260(B)(2)**
(observability extension, 2026-08-20). The anchor requires that a declared request or trace
id is emitted by every signal a surface produces **and survives every async hop** — queue,
worker, scheduled sweep — with a hop that drops it FAILing the change, because *"I make sure
the correlation ID survives the queue … or I lose the thread exactly where the hard bugs
live"*.

The signal topology is **consumer DATA** (§11.4.28 / §11.4.35). This project-agnostic
repository ships no running services, so it cannot invent one; the gate reads a
consumer-declared inventory and decides, for every declared surface, whether each declared
async hop is declared to carry the id.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | an inventory exists at its declared path (default `config/observability_signals.tsv`); absent ⇒ SKIP, never PASS |
| `C2` | structural | every row is well formed: 5 TAB fields, non-empty surface / signal / correlation-id field / hop |
| `C3` | semantic | every declared surface names a correlation-id **field** (an empty field means no id is emitted at all) |
| `C4` | semantic | **no** hop may declare `survives=no` — an id-dropping hop is the defect the anchor forbids |

## Inventory format
```
# surface<TAB>signal<TAB>correlation_id_field<TAB>hop<TAB>survives
api-gateway	request-log	trace_id	queue	yes
api-gateway	request-log	trace_id	worker	yes
api-gateway	request-log	trace_id	scheduled-sweep	yes
batch-job	job-log	trace_id	na	na
```
`survives` is a **closed set**: `yes` | `no` | `na`. `na` is legal only for a surface with no
async hop, and says so explicitly. Comments (`#`) and blank lines are inert.

## Prerequisites
- `bash`, `awk`, `mktemp`.
- A consumer-declared inventory. Without one the gate SKIPs (exit 3) with its reason
  printed — it never invents a topology and never PASSes on absence.

## Usage examples

```bash
# judge this repository (no inventory declared here: expect exit 3, SKIP)
scripts/gates/cm_correlation_id_threaded_across_boundaries.sh

# judge a consumer project
scripts/gates/cm_correlation_id_threaded_across_boundaries.sh --root /path/to/project

# a non-default inventory path (§11.4.35 consumer DATA)
scripts/gates/cm_correlation_id_threaded_across_boundaries.sh \
    --inventory config/otel_signals.tsv
```

Paired §1.1 mutation test:

```bash
scripts/gates/cm_correlation_id_threaded_across_boundaries_mutation_test.sh
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every declared async hop carries the declared correlation id |
| `1` | FAIL — a malformed row, a surface emitting no id, or a hop declaring `survives=no` |
| `2` | BLIND — a control needle could not be certified; no claim is made |
| `3` | SKIP — no inventory declared, or the inventory declares zero rows |
| `64` | usage error |

**Both SKIP paths are load-bearing.** The paired mutants `GM2_absent_inventory_pass_not_skip`
and `GM5_zero_rows_pass_not_skip` turn each SKIP into a PASS, and each makes its case fail —
which is the proof that absence is never silently reported as success.

## Edge cases
- **No inventory** → SKIP (exit 3), printing that the topology is consumer DATA. It does
  **not** FAIL: a project with no services is not violating §11.4.260(B)(2), it simply has
  no declared surface to referee.
- **Header-only inventory** → SKIP (exit 3): nothing is claimed, so nothing is confirmed.
- **A row documenting a known dropping hop (`survives=no`)** → FAIL. The inventory is the
  declaration; recording the defect is not the same as fixing it.
- **A blank correlation-id field** → FAIL, one layer earlier than a dropped hop: the surface
  emits no id at all.
- **4-field row (missing `survives`)** → FAIL as malformed; a missing verdict is never read
  as `yes`.

## Internal behaviour
One awk program (`judge_inventory`) emits `<lineno>\t<reason>` per data row with an empty
reason for a valid row, and exits 3 when the file declares no data row at all. The caller
formats the PASS/FAIL summary, so a single instrument backs both the control needle and the
real verdict — the needle therefore certifies *the same* code path that judges production
input, not a parallel re-implementation.

## Control needles (§11.4.201(6)/(7)(b))
Before any verdict the same reader runs on a synthetic valid 3-hop inventory (must be seen,
and must report zero defects) and on two defect carriers that must be rejected:
- a hop declaring `survives=no`;
- a row with a **blank** correlation-id field.

A needle that fails ⇒ BLIND (exit 2).

## Related scripts
- `cm_crash_free_release_gate.sh` — sibling §11.4.260(B)(2) gate for the crash-free release signal.
- `cm_cutting_edge_posture_always_on.sh` — sibling §11.4.260 gate over the readiness invariants.
- `cm_production_readiness_tracker_present.sh` — the tracker whose observability invariant this gate serves.

## Declared NOT-CHECKED gap (§11.4.6)
This gate proves the **declared** topology threads the id at every **declared** hop. It does
not prove the declaration matches the running system: an undeclared surface, or a queue that
drops the id in practise while the inventory says `yes`, is a §11.4.226 evidence-class matter
and is not caught here. It emits and reads no signal itself.

## Last verified
2026-12-08 — on this repository exit 3 (SKIP, no inventory declared); on a scratch root with
a valid inventory exit 0, with `survives=no` exit 1, with a blank id field exit 1; paired
mutation suite `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID`.

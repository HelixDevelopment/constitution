# backstop_freshness.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:57:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`backstop_freshness.py` is the §11.4.226 **guard-freshness queue**: it emits the re-run queue of guards whose
verdicts are missing or stale for the *current* artifact fingerprint, ordered **most-reopened-first**
(§11.4.189 — the empirically most fragile set gets the deepest scrutiny first), then **stalest-first** as a
tie-break only.

It reuses SOL-09 (`docs/research/quality/solutions/SOL-09_detection_pressure.md`, and its POC
`poc/sol09_detection_pressure/pressure_queue.sh`) rather than inventing a scheduler. The POC's own core loop
`sort -t$'\t' -k1,1nr -k2,2nr` is literally "reopens descending, age descending" — the same sort tuple this
file applies.

Plan.md T-C10; tasks.md T077; FR-006, FR-022, SC-003. Guard: `tests/test_backstop_red.sh` (T060).

## Prerequisites

- `python3`, a guard/verdict registry and a topology map (which guards are even applicable on this host).

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/backstop_freshness.py \
  --registry guards.json --topology topology.json --out queue.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The queue was produced — **including an empty queue**, which is a real answer. |
| `2` | Usage/config error: unreadable or malformed registry/topology input. |
| `4` | `BLIND` — the registry is empty or unreadable, so "nothing needs re-running" cannot be claimed. |

Exit `4` is the load-bearing row: **an empty registry is BLIND, never "all fresh"** (§11.4.201(6)). A scheduler
that answers "nothing stale" from a registry it could not read has replaced detection pressure with silence.

## Internal behaviour

- **Topology-absent guards are enumerated, never queued.** They are a false-pressure source (§11.4.201(1)): a
  guard whose target hardware is not attached cannot be stale, and queueing it forever would make the queue's
  length meaningless. The output carries them in `topology_exempt` so they are visible rather than dropped.
- **The freshness contract is implicit per guard**, not configured per guard: a guard is fresh when it holds a
  verdict on the *current* fingerprint. Nothing needs to declare a staleness budget for the default rule to
  work.
- **Ordering is a tuple, tie-break and all**: `(-reopens_count, staleness_key)`. Two guards with equal reopen
  counts are ordered by staleness; two with equal everything are left in registry order, deterministically.
- **Determinism is a separate axis**: `exit 0 always` framing applies to the queue-production axis only — a
  determinism mismatch is reported in the document, not by changing this exit contract.

## Edge cases

- **A guard never executed** has no fingerprint at all and is queued first among its reopen-count peers.
- **A guard whose recorded fingerprint is from a different artifact** is stale, not fresh — the queue is per
  current artifact.
- **A registry with duplicate gate ids** is a usage error rather than a duplicated queue entry.
- **Every guard topology-absent** produces an empty queue with a full `topology_exempt` list — read both.

## Related scripts

- `backstop_run.py` — runs the queue's work in full (no cache, no affected narrowing).
- `backstop_compare.py` — the drift check after both lanes have run.
- `scripts/fastcycle/gates/flake_ledger.py` — the other reason a guard's verdicts must not be trusted blindly.

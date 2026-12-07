# host_report.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Subcommands](#subcommands)
- [Exit codes](#exit-codes)
  - [The `attribute` BLIND rule](#the-attribute-blind-rule)
- [A measurement trap worth knowing](#a-measurement-trap-worth-knowing)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`host_report.py` is the fastcycle **host-safety and resource-attribution tool**. It does five related jobs:

1. **attribute** — measure where disk and time actually go on the host (T-F01/T-F02);
2. **cleanup** — propose right-sizing gated behind a *verified backup* plus *operator confirmation*
   (T-F03); never a unilateral delete;
3. **limits** — prove that no `§12.6` / `§12.12` / `§11.4.58` / `§12.7` host-safety limit is weakened by
   a speed-up (T-F04);
4. **limits-diff** — compare two `limits` recordings to show whether a limit moved;
5. **floor** — monitor free space against the largest floor in use, and *propose* (never apply) a CodeGraph
   WAL-checkpoint policy (T-F05).

The reason `cleanup` needs a backup marker **and** a confirmation file is that a resource tool which can
free disk is also a tool which can destroy the thing you needed. The gate is not ceremony: without both
inputs the run is a dry-run plan.

## Prerequisites

- `python3`.
- On this host: the measurement tooling the checks rely on (`df`, `du`, and `btrfs` for exclusive-bytes
  measurements).
- For `cleanup --apply`: a **verified** backup marker (`--backup-marker`) and an operator confirmation
  document (`--confirmation`).
- No credentials are required.
- Environment: `lib/host_guard.sh`'s `FC_GUARD_*` overrides apply to the limit checks it invokes.

## Usage examples

```bash
# where did the disk and the time go?
python3 scripts/fastcycle/host/host_report.py attribute \
  --config fastcycle.yaml --out attribution.json

# record the host-safety limits in force BEFORE a speed-up
python3 scripts/fastcycle/host/host_report.py limits \
  --speedup t-a01 --phase before --out limits-before.json

# ... and AFTER, then diff
python3 scripts/fastcycle/host/host_report.py limits \
  --speedup t-a01 --phase after --out limits-after.json
python3 scripts/fastcycle/host/host_report.py limits-diff \
  --before limits-before.json --after limits-after.json

# free-space floor check
python3 scripts/fastcycle/host/host_report.py floor \
  --config fastcycle.yaml --out floor.json

# right-sizing: dry-run plan first (no --apply), then apply with both gates satisfied
python3 scripts/fastcycle/host/host_report.py cleanup \
  --target /path/to/cache --backup-marker backup-marker.json \
  --confirmation confirm.json --out action.json
```

## Subcommands

| Subcommand | Purpose | Contract status |
| --- | --- | --- |
| `attribute` | Disk/time attribution. | Listed in the contract's Invocations. |
| `cleanup` | Backed-up, confirmed right-sizing. | Listed. |
| `limits` | Record host-safety limits for a phase. | Listed. |
| `limits-diff` | Compare two `limits` documents. | Listed. |
| `floor` | Free-space floor monitoring. | **Not** in the contract's Invocations block — its interface is fixed by plan task T-F05's own text until the contract is amended. |

## Exit codes

Per subcommand, from the contract's "Exit codes" line:

| Subcommand | `0` | `1` | `3` | `4` |
| --- | --- | --- | --- | --- |
| `attribute` | Measured cleanly | — | Needle failed (no result file) | BLIND — a measurement command failed for ≥1 row |
| `cleanup` | Executed / dry-run plan produced | Refused | — | — |
| `limits` | All four checks enforced | Any not enforced | — | — |
| `limits-diff` | Identical (no limit weakened) | Weakened (named) | — | — |
| `floor` | Margin sufficient | Alert: would breach the largest floor | — | — |

Usage/config errors are `2` for every subcommand (C-001).

### The `attribute` BLIND rule

When a measurement command fails for at least one row, that row is **`UNMEASURED`** — never coerced to `0`
— and the whole run signals **BLIND (`4`)** rather than a false clean `0`. A zero and a failed measurement
are the same quiet reading, and this is where that distinction is enforced.

## A measurement trap worth knowing

`btrfs filesystem du -s` invoked immediately after writing a file, **with no `sync`**, reports
`Total = Exclusive = 0` for a genuinely unshared file, because the delayed-allocation extents are not yet
committed. That result is indistinguishable from a real reflinked-copy result.

This was found and closed while building the T141 needle (§11.4.201(7)). If you extend the exclusive-bytes
measurement, `sync` first and keep a control that distinguishes "genuinely zero" from "not yet written".

## Edge cases

- **`cleanup --apply` without a backup marker or confirmation.** Refused (`1`). The two gates are separate
  on purpose: a backup that exists and an operator who agreed are different facts.
- **`cleanup` without `--apply`.** Produces a plan and exits `0` — a dry run is a legitimate success here,
  unlike in `migrate.sh`.
- **A measurement command missing.** That row is `UNMEASURED`, the run is BLIND (`4`).
- **A limit the speed-up would weaken.** `limits-diff` names it and exits `1`; the speed-up is not
  acceptable.
- **Free space already below the floor.** `floor` alerts (`1`) rather than proceeding.
- **Needle failure.** `3` with no result file — a report built on a broken instrument is not written at
  all.

## Internal behaviour

1. Dispatches on the subcommand; usage errors exit `2`.
2. `attribute`: runs each measurement, marking any failure `UNMEASURED`; if any failed, exits `4`. Runs the
   control needle first (`3` on failure, no file written).
3. `cleanup`: validates the backup marker and the confirmation document, plans the right-sizing, and only
   `--apply` performs it.
4. `limits`: records the `§12.6` / `§12.12` / `§11.4.58` / `§12.7` limits in force for the given phase.
5. `limits-diff`: compares two recordings and names any weakened limit.
6. `floor`: compares free space against the largest floor in use and emits a proposal, never an action.
7. Writes `--out` and exits per the table.

## Related scripts

**Uses** `scripts/fastcycle/lib/host_guard.sh` (the parallel-clamp / thread-headroom guard).

Contract: `specs/004-fast-dev-cycles/contracts/host-resource-attribution.md`; plan tasks T-F01..T-F05.

Anchors: §12.6 (memory ceiling), §12.12 (thread headroom), §11.4.58 (parallel-agent cap), §12.7,
§11.4.201(7) (measurement instrument), §11.4.225 (quota/throttle accounting).

See also `docs/scripts/host_guard.sh.md`, `docs/scripts/fc_common.py.md` and
`docs/scripts/host_report.py.md`'s sibling monitoring tools.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/host/host_report.py').read())"` →
exit `0`. `python3 scripts/fastcycle/host/host_report.py` with no subcommand exits `2` with a usage
message.

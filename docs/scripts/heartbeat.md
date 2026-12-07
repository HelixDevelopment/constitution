# heartbeat.sh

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
- [Exit codes](#exit-codes)
- [The classification rule](#the-classification-rule)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`heartbeat.sh` **classifies** a stream of heartbeat samples: is this long-running operation still making
progress, or is it hung?

It exists because "the process is alive" is not progress. A wedged operation and a healthy one both show
a live PID, and a stale log and a slow one both show a non-growing file — the same quiet reading
(§11.4.201(6)). The fix is a **monotonically advancing progress offset**: a long op must emit heartbeats
whose offset keeps increasing, and liveness is then a question about the *delta over a window*, not about
whether a process exists.

`heartbeat.sh` is the **emit + classify** half of that rule (§11.4.232(C)). The stale-lock **reaping**
half — `scripts/hooks/agent_registry_writer.sh --reap` — **consumes this file's `classify` verdict** rather
than re-implementing the liveness rule. That separation is deliberate: two implementations of "is it
stale" would eventually disagree, and the one that reaps would be the wrong one.

**There is no contract file for this tool.** `contracts/common-conventions.md` lists
`$FC/orchestration/heartbeat.sh` among the tools with no contract in that directory, so the wire-format
decisions in this file's own header are **defined here and binding-if-adopted** — never re-decided without
an explicit note.

## Prerequisites

- `bash` (the shebang is `#!/bin/bash`).
- A samples document (JSON) containing the heartbeat series to classify.
- No environment variables are read.

## Usage examples

```bash
# classify a sample series against a no-progress budget
bash scripts/fastcycle/orchestration/heartbeat.sh classify \
  --samples heartbeat-samples.json --budget-seconds 300

# a tighter budget for a fast-moving operation
bash scripts/fastcycle/orchestration/heartbeat.sh classify \
  --samples heartbeat-samples.json --budget-seconds 60
```

This is the exact invocation the protecting test's "real after check" uses, so it is the interface other
callers should treat as the contract.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The classification completed (a verdict was produced). |
| `2` | Usage error — a missing/unreadable `--samples`, a missing or invalid `--budget-seconds`, or an unknown subcommand. |

`die_usage()` prints `heartbeat.sh: <reason>` on stderr and exits `2`.

## The classification rule

The only confirmed subcommand is `classify`. It takes the sample series and a no-progress budget, and
decides whether the offset advanced within the budget window:

- an offset that **advances** within `--budget-seconds` means the operation is alive and progressing;
- an offset that is **flat** across the window means it is hung, regardless of whether the producing
  process still exists.

A stale heartbeat and a hung operation are the same reading; that is the point.

## Edge cases

- **A single sample.** Cannot demonstrate advance; the window is what carries the signal, so one sample is
  not evidence of progress.
- **A non-monotonic offset.** A decreasing progress offset is not progress — offsets are required to be
  monotonically advancing, so a regression is a defect signal, not a wrap-around.
- **Exactly at the budget boundary.** The budget is a no-progress bound; the delta over the window is what
  is compared, so the boundary is decided by the declared budget rather than by wall-clock intuition.
- **An empty series.** No evidence either way; do not read it as "healthy".
- **`--budget-seconds` absent or non-numeric.** Usage error (`2`), never a defaulted guess.

**UNCONFIRMED:** the header describes this file as the "emit + classify half", but the dispatcher exposes
only `classify`. Whether emission is performed by another entry point in this file (or entirely by
`agent_registry_writer.sh`) was not established while writing this guide; treat only `classify` as the
documented interface.

## Internal behaviour

1. Dispatches on the subcommand (`classify`); anything else falls through to usage (`2`).
2. Validates `--samples` is readable and `--budget-seconds` is a valid non-negative budget.
3. Parses the sample series and measures the progress-offset delta across the window.
4. Emits the classification and exits `0`.

## Related scripts

**Consumed by** `scripts/hooks/agent_registry_writer.sh` in its `--reap` mode (T132), which uses this
tool's `classify` verdict to decide stale-lock reaping instead of re-deriving the liveness rule.

**Guarded by** `scripts/fastcycle/tests/test_heartbeat_liveness_red.sh` (T124); its Section 3 "real after
check" invokes `heartbeat.sh classify --samples <fixture.json> --budget-seconds <N>`.

Related anchors: §11.4.232(C) (liveness must be proven, never inferred from process-alive), §11.4.180
(reap only on proven staleness), §11.4.201(6) (a quiet zero is not evidence).

See also `docs/scripts/completion_probe.sh.md` (the sibling probe that establishes what "complete" means
for a dispatch) and `docs/scripts/fc_common.py.md` (process-group reaping for the stop path).

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/orchestration/heartbeat.sh` → exit `0`. `bash
scripts/fastcycle/orchestration/heartbeat.sh` with no arguments exits `2` with a usage message on stderr
(`die_usage`).

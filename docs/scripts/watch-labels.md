# watch-labels — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:08:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why it polls `seq` instead of watching files](#why-it-polls-seq-instead-of-watching-files)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/render/watch-labels.sh` (76 lines).
Tests: `scripts/label-sync/render/tests/test_render.sh`.

## Overview

The live operator view of every label-sync entity. It polls the `seq` file and, on change, clears and
redraws a compact table grouped by alias with one row per entity: id, kind, state, label,
`[stale]` where applicable.

## Prerequisites

- `bash`, `jq`, a readable label state dir.
- A terminal (it redraws in place).

## Usage

```sh
watch-labels.sh [--once] [--interval-ms N] [--iterations N]
```

`--once` prints one snapshot and exits — the form to use in a test or a pipe.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | ran to completion (or one snapshot printed) |

## Why it polls `seq` instead of watching files

The `seq` counter is the single monotonic change signal shared with the bus. Watching individual
files would need to know every filename pattern, and would miss a deletion. One counter, one read,
redraw only when it moves — that is also why the poll is cheap enough to leave running.

## Edge cases

- **`[stale]` is shown, never hidden.** An entity with expired heartbeats is the most important row
  on the screen: it is how a crashed shell or an abandoned subagent becomes visible. Filtering stale
  rows out produces a view that always looks healthy.
- `--interval-ms` and `--iterations` exist so a test can drive a deterministic number of redraws;
  production should leave them at defaults.
- Redrawing must not scroll the terminal: the clear-and-rewrite is bounded to the table height, so a
  shrinking entity set does not leave debris behind.

## Internal behaviour

Loop: read `seq` → if unchanged, sleep for the interval → if changed, clear the region, read all
entities, group by alias, render rows, remember the new `seq`.

## Related scripts

- [`tmux-status`](tmux-status.md) — the single-label status-line form.
- [`shell-hook`](shell-hook.md) — writes the entities and heartbeats this renders.
- [`label-sync-session-end`](label-sync-session-end.md) — why `done` rows linger.

## Last verified date

2026-12-05 — the whole file (76 lines) header and usage read at this revision. Not executed.

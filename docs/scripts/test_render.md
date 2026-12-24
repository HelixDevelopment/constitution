# test_render — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T03:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What it pins that a naive suite misses](#what-it-pins-that-a-naive-suite-misses)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/render/tests/test_render.sh` (693 lines).
Tests under test: the label-sync **renderers** — statusline, title, shell integration, labelrun,
`tmux-status`, `watch-labels`.

## Overview

The hermetic suite for every rendering surface. Two properties are stated in the header and both
matter:

1. **Written FIRST (TDD, §11.4.224): it is RED until the renderers exist.** The suite is not a
   description of what the code does; it is the specification the code had to satisfy.
2. **Anti-bluff: every assertion is on a captured output or a state delta**, never on "the script
   exited 0". A renderer's whole product is its output, so a suite that does not assert the output
   asserts nothing.

## Prerequisites

- `bash`, `jq`, a temp state dir the suite seeds.
- The renderers as siblings.

## Usage

```sh
bash scripts/label-sync/render/tests/test_render.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every assertion held |
| `1` | at least one output/state assertion failed |

## What it pins that a naive suite misses

- **A renderer that prints nothing must print nothing** — not an empty line, not `unknown`. The
  tmux/status-line consumers render stdout verbatim, so a stray character is a visible defect in the
  operator's terminal.
- **Stale state renders as `[stale]`** rather than being omitted: the row is the evidence.
- **The prompt path stays cheap.** The cost model is asserted (bounded invocations), because the
  failure mode of a statusline hook is latency, not incorrectness. The statusline latency budget is
  asserted twice since CON-668 (CON-661 D16): **A4** bounds the renderer's own CHILD CPU per invocation
  (load-independent, always judged) and **A4b** bounds the user-facing WALL latency at the same 100 ms
  budget but only on a non-saturated host, skipping with the closed reason code `hardware_not_present`
  and the measured load/average otherwise. Measured here at load ~22: 32 ms CPU and 55 ms wall per
  invocation against a bare `bash -c true` spawn of 4 ms CPU / 11 ms wall — the renderer's own cost is
  stable, the rest of a loaded host's wall time is scheduling delay, and a wall-clock pass/fail over it
  was a non-determinism (§11.4.50) that read host load as a regression.
- **The command text is never captured.** A case asserts the recorded entity carries argv0 only —
  the security property of the whole shell integration lives here, at the level of the state delta.

## Edge cases

- Fixtures seed entities directly (files under a temp `LABEL_SYNC_DIR`) rather than by running the
  bus, so the suite needs no daemon and cannot flake on one.
- Colour/fancy output is disabled under test; asserting escape sequences makes a suite that breaks on
  every theme change.
- Timing-sensitive assertions use `--iterations`/`--once` rather than sleeps.
- A latency budget is never judged against a noise-dominated measurement: A4b's precondition is a
  separate testable seam (`a4_precondition.sh`, proved both ways by `prove_a4_precondition.sh`), so the
  skip's un-skip condition is verified rather than assumed.

## Internal behaviour

Seed a temp state → run one renderer per case capturing stdout/stderr/status → compare against the
declared expectation → assert the state delta where the renderer was supposed to write → count
PASS/FAIL.

## Related scripts

- [`shell-hook`](shell-hook.md), [`shell-integration.bash`](shell-integration.bash.md),
  [`tmux-status`](tmux-status.md), [`watch-labels`](watch-labels.md) — the renderers under test.
- [`prove_hook_mutations`](prove_hook_mutations.md) — the paired mutation proof for the hooks stream.

## Last verified date

2026-12-05 — header, the TDD claim and the output-or-delta rule read at this revision. Not executed.

## Amendment 2026-12-24 (B6, PR 126)

The test now exports `TERM=xterm-256color`. With no TERM (`env -i`, the full-suite runner) bash supplies `TERM=dumb`, and `title.sh` then writes nothing, which failed every title case (B1, B2, B5, B6, C2, C4, G4, G7). B4/B4b still set `TERM=dumb` per command.

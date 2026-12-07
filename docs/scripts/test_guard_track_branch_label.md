# test_guard_track_branch_label — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:43:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_track_branch_label.sh` (186 lines).
Tests under test: [`guard-track-branch-label`](guard-track-branch-label.md).

## Overview

The hermetic suite for the §11.4.182 dispatch-label guard. It proves four things (header lines 5-11),
and the second one is the reason the suite exists:

1. **BLOCKS** unlabeled / malformed agent dispatches (`exit 2`).
2. **BLOCKS a format-valid label whose ALIAS disagrees with the LIVE alias** — the
   stale-`claude4`-while-live-`claude3` defect this fix closes. A label can be well-formed and still
   be a lie; format validation alone cannot catch it.
3. **ALLOWS** a label whose alias matches the live alias (`exit 0`).
4. (with the sibling suite) the agent-**type** check behaviour lives in
   [`test_guard_agent_type_label`](test_guard_agent_type_label.md).

## Prerequisites

- `bash`, `jq`.
- A live-alias source the guard can read. The suite seeds it; in a real session it is the label bus.

## Usage

```sh
bash scripts/hooks/test_guard_track_branch_label.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed |

## Edge cases

- **All three label forms must be accepted** — 3-field legacy, 4-field with model, 5-field with
  effort. A suite that only tests the newest form will happily let a migration regression block
  every in-flight dispatcher.
- **An honest `?` must never be a block cause**, for track, alias, model or effort. The case that
  matters is the one asserting `?` is allowed; without it the natural "tighten the regex" change
  turns "I don't know my model" into a refusal, which teaches agents to invent a value.
- The live-alias check must allow a **matching** alias, including when the live alias itself cannot
  be resolved — unresolvable is not a mismatch.

## Internal behaviour

For each case: construct a dispatch payload with a `description` (and optionally `subagent`), seed
the live alias, invoke the guard with the JSON on stdin, compare the status. Cases are partitioned
into block-expected and allow-expected groups and counted separately.

## Related scripts

- [`guard-track-branch-label`](guard-track-branch-label.md) — the guard under test.
- [`test_guard_agent_type_label`](test_guard_agent_type_label.md) — the agent-type half.
- [`test_guard_work_track_binding`](test_guard_work_track_binding.md) — the file-placement guard's
  suite, which consumes the same labels.
- [`test_label_sync_hooks`](test_label_sync_hooks.md) — the label producers' suite.

## Last verified date

2026-12-05 — header, proven properties and edge cases read at this revision. Not executed.

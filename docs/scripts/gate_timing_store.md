# Gate timing store and hang-class guard

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Record format](#record-format)
- [Verdicts and exit codes](#verdicts-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview

`scripts/verify-all-constitution-rules.sh` (the §11.4.32 sweep) records one JSON line per executed check in an append-only store, and runs every check under a bounded timeout with output captured to a file. `scripts/gates/gate_timing_report.sh` reads the store. Roadmap item: `CON-PENDING-GATE-TIMING-STORE`.

## Usage

```
bash scripts/verify-all-constitution-rules.sh [--timeout SECS] [--timing-store FILE|off]
bash scripts/gates/gate_timing_report.sh [--store FILE] [--top N]
```

Default store: `<root>/.gate_timing/gate_timing.jsonl` (gitignored). `--timing-store off` disables it explicitly. Report lines: `REPORT|records|malformed|store`, `SLOWEST|rank|check_id|max_ms|mean_ms|runs|worst_verdict`, `TIER|tier|records|total_ms`, `VERDICTS|...`.

## Record format

`{"ts","check_id","kind","runner","tier","verdict","rc","wall_ms","timeout_s","head"}`. `tier` is the `tier` column of `config/full_suite_manifest.tsv` for the runner (else its paired test), else `untiered`; most gate runners have no manifest row, so most records read `untiered` today (honest, not guessed).

## Verdicts and exit codes

A check that exceeds `--timeout` gets the verdict `TIMEOUT` (exit status 124 from `timeout(1)`, or 137 when the grace period of 5 s was needed and the budget really elapsed). The sweep result is then `FAIL` (exit 1); `TIMEOUT` is never `PASS`. `SWEEP-RESULT` gains `|timeout=N|store_fail=N`. A store that cannot be written at start, or a record that cannot be appended, makes the sweep `BLIND` (exit 2) unless a `FAIL` already decided it. The report exits 2 for an absent, unreadable or empty store.

## Edge cases

- Checks run with stdin `/dev/null` and stdout/stderr redirected to a file. A background grandchild that inherits the output no longer holds the sweep open (footgun I7 of `docs/guides/shell_instrument_footguns.md`); it keeps running until it ends by itself and is not reaped.
- `timeout(1)` is the only signaller (it signals its own group). The sweep adds no `kill`, `pkill` or `pgrep`.
- The `cm_agent_type_label` hang (`docs/findings/agent_type_label_gate_hang.md`): the current tree has no watchdog subshell in that gate or its children (census: no `sleep`, `kill` or `timeout` in them), and one run on 2026-12-19 finished PASS in 127 s wall. The owning substitution of the old hang was never identified, so no edit was made to that gate; a recurrence now ends as `TIMEOUT` instead of blocking.

## Related scripts

`scripts/lib/gate_timing_store.sh`, `scripts/gates/gate_timing_report.py`, tests `tests/constitution/test_gate_timing_store.sh` and `tests/constitution/test_gate_timing_store_mutation.sh` (mutants: `tests/constitution/mutants/gate_timing/*.patch`), `docs/scripts/verify-all-constitution-rules.md`.

## Honest boundary

The store measures wall time of the sweep's own invocation of each check, on one host; it is not a CPU profile and proves nothing about gate correctness. Wall times include host load. A per-check timeout bounds the sweep, not the whole `full_suite` runner (not changed here).

# `scripts/gates/gate_timing_report.sh` (and `.py`)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview

A read-only report over the JSONL timing store the sweep (`scripts/verify-all-constitution-rules.sh`) writes. It lists the slowest N checks and the totals per tier and per verdict. It is a report, not a gate: it is declared in `config/constitution_rules_sweep_unregistered.tsv` and is not part of the sweep.

## Usage

```
bash scripts/gates/gate_timing_report.sh [--store FILE] [--top N]
```

Without `--store` the per-user default store for this repository is used (the same path the sweep writes). `--top` defaults to 20.

## Output

`REPORT|records=N|store=FILE`, then `SLOWEST|rank|check_id|max_ms|mean_ms|runs|worst_verdict`, `TIER|tier|records|total_ms`, `VERDICTS|PASS=n|FAIL=n|TIMEOUT=n|...`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | report printed from a fully valid store |
| 2 | BLIND: store absent, unreadable, undecodable, empty, or ANY record line malformed (`BAD|line=N|reason` lines name them; nothing is ranked) |
| 4 | usage error |

## Edge cases

- A truncated or merged line (a writer killed mid-record) is BLIND, never silently dropped: a dropped record could be a TIMEOUT.
- A `verdict` outside `TIMEOUT`/`FAIL`/`BLIND`/`SKIP`/`PASS` is reported as malformed (exit 2), never ranked. Invalid UTF-8, `null` or non-string `verdict`/`tier`/`check_id`, a boolean or negative `wall_ms`, and a scalar JSON line are all reported as malformed, never a traceback.
- No default store directory (no `HOME`, no `XDG_STATE_HOME`) with no `--store` is BLIND.

## Related scripts

`scripts/lib/gate_timing_store.sh`, `scripts/verify-all-constitution-rules.sh`, `docs/scripts/gate_timing_store.md`, `tests/constitution/test_gate_timing_store.sh`.

## Honest boundary

It reports what the sweep recorded on one host; durations include host load and say nothing about gate correctness. A repaired store (malformed lines removed) is the operator's decision; the report never edits the store.

# verdict_cache_adapter.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T15:00:07Z |
| Status | draft; independent review owed (section 11.4.142) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/full_suite/verdict_cache_adapter.py` is loaded by `run_full_suite.py` when `--cache shadow` or `--cache verify` is given. It computes
a per-unit input-hash key (via `scripts/fastcycle/gates/verdict_cache.py`), records would-hit / would-miss beside the fresh result in an
append-only hash-chained store, and never supplies a result. Full guide: `docs/guides/full_suite_verdict_cache_adapter.md`.

## Prerequisites

`python3` (stdlib only). It is not run directly; the engine loads it by path.

## Usage examples

```
bash scripts/run_full_suite.sh --cache shadow --out /path/out
bash scripts/run_full_suite.sh --cache verify --cache-dir /path/cache --out /path/out
python3 -I tests/test_verdict_cache_adapter.py
```

## Exit codes

The module has none of its own. `--cache verify` makes the engine exit 1 on a disagreement, a tampered store or an adapter error; `shadow`
never changes the engine's exit status; `--cache use` or an unknown mode exits 2.

## Edge cases

Unknown inputs, an unresolvable tool, an unreadable map or a tampered store are always a miss. A fault inside the adapter is recorded
(`adapter_error`) and never raised in shadow mode.

## Related scripts

`scripts/fastcycle/gates/verdict_cache.py`, `scripts/fastcycle/gates/io_trace.sh`, `scripts/full_suite/run_full_suite.py`.

## Last verified

2026-12-24: `tests/test_verdict_cache_adapter.py` 35 tests OK; `tests/test_run_full_suite_cache_adapter.sh` 13 checks OK; `tests/test_verdict_cache_adapter_mutation.sh` 16 mutants killed (see the PR body).

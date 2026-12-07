# gate_runner_order.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:01:00Z |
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

`gate_runner_order.py` is the **default ("verdicts") mode of `gate_runner.sh`**: it orders gates by
fail-fast history cost and then runs them sequentially, writing a `verdicts/v1` document.

The point of the ordering is wall-clock, not tidiness: gates that historically fail (and fail early) run
first, so a batch that is going to be rejected is rejected in seconds instead of after the whole suite. The
ordering is derived from a recorded history log, never from a hardcoded list.

It is **not a standalone CLI contract**: it is invoked only by `gates/gate_runner.sh`'s default mode, the same
split the family already uses for `gates/io_trace.sh` → `gates/lib/io_trace_parse.py`.

Plan.md T-C04; tasks.md T070; contract `affected-set-and-verdict-cache.md` AS-013. Guard:
`tests/test_gate_order_red.sh` (T054).

## Prerequisites

- `python3`, `--config` (YAML with `gate_sites` and optional `history_log`), `--affected`, `--out`.
- **Paths in `--config` are relative to the config file's own directory**, not the project root — deliberately
  simpler than `config/fastcycle/fastcycle.yaml`, whose `paths:` are project-root-relative. The RED fixture's
  `config.yaml` is the binding contract here, and its header says so.

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/gate_runner_order.py \
  --config config.yaml --affected affected.json \
  --out verdicts.json --order history-cost
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every selected gate PASS. |
| `1` | At least one gate FAIL — a finding. |
| `2` | Usage/config error: a missing config file/key, an unreadable config, or an affected set whose members are empty (`2` is this tool's own precondition, never a silent "no gates to run"). |
| `4` | `BLIND` — the gate set could not be resolved, so no honest verdict over the change exists. |

`2` on an **empty affected set** is the row worth remembering: "no gates were selected" and "every gate
passed" must never share an exit code, or a broken selection looks like a clean change.

## Internal behaviour

- **`history_log` is optional and its absence is not an error.** Without it, ordering falls back to config
  order — the run still happens, just without the fail-fast benefit. Reading a missing history as "no gates"
  would be the failure mode to avoid, and it is avoided.
- **Ordering is by recorded history cost**, so it is a function of the log, not of the current run's timing.
  Two runs over the same log produce the same order, which is what makes the ordering auditable.
- **`--no-cache` still writes verdicts**, so a cache-bypass run and a cached run produce comparable documents.
- The loader **refuses** a config with an empty `gate_sites` map rather than running zero gates successfully
  (the `2` row above).

## Edge cases

- **A gate id in `--affected` with no `gate_sites` entry** is a config error: the change names a gate that
  cannot be resolved.
- **A `history_log` with no rows for a gate** puts that gate in the unresolved-cost group; it is not dropped.
- **A relative `history_log`** resolves against the config file's directory, consistently with `gate_sites`.
- **Running it directly instead of via `gate_runner.sh`** works, but the shell wrapper's own argument handling
  is then bypassed — the documented entry point is the wrapper.

## Related scripts

- `scripts/fastcycle/gates/gate_runner.sh` — the entry point that selects this mode.
- `gate_runner_shard.py` — the `--mode shard` counterpart for bounded parallel execution.
- `scripts/fastcycle/gates/verdict_cache.py` — the cache a `--no-cache` run bypasses.

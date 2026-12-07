# io_trace_build_map.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:05:00Z |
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

`io_trace_build_map.py` builds and refreshes the persisted **gate → inputs map** that `gates/io_trace.sh
build-map` writes, which the affected-set and cache layers then use to decide what a change can possibly
affect.

It is invoked only by `io_trace.sh`; see that file's header for the full CLI contract and design rationale.

The history of this file is the reason it is worth a guide: `io_trace.sh build-map` called
`python3 $HERE/lib/io_trace_build_map.py …` for a long time **and this module did not exist**. Every
`build-map` invocation died immediately with `python3: can't open file …: [Errno 2] No such file or directory`,
`rc=2`, reproduced live before the fix (§11.4.199) — while the task record described it as "a genuine,
functional implementation". That description was false; the file is the missing implementation.

Plan.md T-C02; tasks.md T066.

## Prerequisites

- `python3`, a gate corpus to trace, `strace`, and a writable map file.

## Usage examples

```bash
sh scripts/fastcycle/gates/io_trace.sh build-map --config config.yaml --out map.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The map was built or refreshed. |
| `2` | Usage/config error — and this is also what the historical missing-file failure produced, which is why an `rc=2` here was once invisible. |
| `4` | `BLIND` — tracing could not produce an input set for a gate, so the map would be incomplete. |

An incomplete map is dangerous in a specific way: a gate missing from the map is a gate the affected-set
analysis will skip, so a "successful" partial build silently narrows every future run.

## Internal behaviour

- **The map is persisted, not recomputed per run.** Tracing is expensive, so `build-map` produces a reusable
  artifact; that is also why a stale map is a real failure mode and why the refresh path matters.
- **It records what each gate actually opened**, one run per gate, so the map reflects observed behaviour rather
  than a declared `reads` list. A gate that reads a file conditionally still gets the read recorded when it
  happens.
- **The observation is only as good as the run.** A gate whose input-reading branch is not exercised on the
  traced invocation contributes nothing for that path — the map is a lower bound on inputs, never an upper
  bound.

## Edge cases

- **A gate that traces with no observed inputs** is recorded as an empty set, which makes it look unaffected by
  everything. That is the riskiest possible map entry and the reason a reviewer must look at empty entries.
- **A gate that fails during tracing** still yields the reads it performed before failing.
- **A gate needing a device absent on this host** cannot be traced; treat its entry as absent rather than empty.
- **Re-running `build-map` over an existing map** refreshes rather than merges — the map is a snapshot of one
  build.

## Related scripts

- `scripts/fastcycle/gates/io_trace.sh` — the entry point; `build-map`, `trace` and the map's consumers.
- `io_trace_parse.py` — turns the raw `strace` log into the reads/writes sets this map persists.
- `gate_runner_shard.py` — consumes per-gate `reads`/`writes` for dependency-aware sharding.

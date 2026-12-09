# heap_probe.cjs

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`scripts/codegraph/heap_probe.cjs` is a small Node.js module that `codegraph_safe.sh` preloads into
the CodeGraph bulk indexer (through `NODE_OPTIONS --require`). It records the PEAK used heap of the
indexer's main isolate. `codegraph_safe.sh` writes that value, together with the measured peak RSS
(`VmHWM`), into the run ledger `.codegraph/index_runs/mem_ledger.tsv`. The memory model then derives
`need_heap` and `native = peak RSS - peak main heap` from the ledger for the next run, instead of a
fixed number.

It is not meant to be run by hand.

## Prerequisites

- Node.js (any version that supports `--require` and `worker_threads`).
- The environment variable `CG_SAFE_HEAP_PROBE_OUT` set to the output path. When it is unset the
  probe does nothing.

## Usage examples

`codegraph_safe.sh` sets this up for a bulk run. The equivalent by hand, for a test:

```sh
out="$(mktemp -d)/heap.json"
CG_SAFE_HEAP_PROBE_OUT="$out" node --require ./scripts/codegraph/heap_probe.cjs -e 'let a=[];for(let i=0;i<1e6;i++)a.push(i)'
cat "$out"   # {"peak_heap_used_kb": N, "samples": M}
```

## Edge cases

- `CG_SAFE_HEAP_PROBE_OUT` unset: no output, no timer.
- Worker threads: skipped. Their memory is part of the process RSS, which `codegraph_safe.sh`
  measures separately.
- SIGTERM / SIGINT: the probe writes its file, then, when it is the only listener for that signal,
  restores the default action and re-raises the signal, so the process still ends by that signal
  (test U85).
- A write error is ignored. The probe never throws into the indexer.
- Exit by SIGKILL (for example a kernel OOM kill): no final write. The last write is at most one
  second old.

## Internal behaviour

The probe samples `process.memoryUsage().heapUsed` once a second and at exit. It keeps the
maximum and writes `{"peak_heap_used_kb": N, "samples": M}` with write-temp-then-rename
(`<out>.tmp<pid>`, then `rename`). The timer is unref'd, so it never keeps the indexer alive.

## Related scripts

- [codegraph_safe](codegraph_safe.md) — preloads the probe and reads its output (tests U84, U85).

## Last verified date

2026-12-09 (tests U84 and U85 of `scripts/codegraph/tests/test_unit_safe.sh`).

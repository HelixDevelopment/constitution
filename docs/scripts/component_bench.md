# scripts/bench — retrieval benchmark component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/bench/` holds `retrieval_bench.py`, which measures three code-retrieval routes on a repository for a
fixed set of questions: (a) `rg` plus one full read of the best hit, (b) one `codegraph query --json` call,
(c) one `lumen search --summary` call. For each question and route it records tool calls, bytes returned,
estimated tokens (bytes divided by 4, a documented heuristic and never a tokenizer count) and whether the
known-gold answer was found. It produces the evidence behind the tiered retrieval policy
([policy](../guides/TIERED_CODE_RETRIEVAL_POLICY.md), §11.4.78 / §11.4.275).

## Entry points

| File | Role |
| --- | --- |
| `retrieval_bench.py` | the benchmark ([guide](retrieval_bench.md)) |

## Usage

```bash
python3 scripts/bench/retrieval_bench.py --project DIR --golden FILE --out DIR [--n 3] \
    [--lumen-project DIR] [--lumen-timeout S] [--codegraph-bin PATH] [--lumen-bin PATH] [--no-read]
```

`--n` is the number of determinism repeats (§11.4.50): every repeat must give an identical canonical result
set or the run fails with exit 1. `--lumen-project` is separate because a Lumen index is keyed to the
absolute root it was built for.

## Inputs and outputs

- Input: a golden JSON file, one object per question, with `id`, `kind` (`structural` or `semantic`), `class`,
  `q` (what Lumen receives), `grep` (the regex route (a) uses), `cg` (the terms CodeGraph receives) and `gold`
  (paths). All three query forms are declared before any route runs.
- Output under `--out`: `results.tsv` (sorted, no timestamps), `summary.txt`, `canonical.sha256` (hash of the
  stable projection), and `raw/<id>.<route>.out` / `.meta` with the exact bytes and the per-call figures.

## Tests

`tests/bench/test_retrieval_benchmark.sh` (benchmarking test type, heavy tier in the full-suite manifest) runs
the script against the in-tree golden documents. `tests/bench/test_retrieval_bench_run_pgid_guard.py` covers
the process-group handling, and `tests/bench/test_benchmarking_mutations.sh` holds paired mutations.

## Honest limits

- The canonical hash covers only id, kind, class, route, verdict and calls. Bytes and estimated tokens are
  reported per repeat but excluded from the hash, because the routes measure a live tree whose files change
  during a run (the script's own header records the measured drift).
- Routes (b) and (c) need a CodeGraph and a Lumen index for the real project root; a missing `rg` or CodeGraph binary
  is not reported as a separate state: `run()` returns rc -2 ("missing binary") and that route's verdict is
  `ERROR`. Only an empty Lumen binary path (or a Lumen timeout) gives `BLOCKED`.
- Each route runs in its own process group and the group is killed on timeout (the script's own header names
  the pipe-hang footgun this avoids).
- Route (a)'s read leg is capped at `--read-cap` bytes (default 65536), so "one full read" is truncated at
  that size and the record says whether it was.
- It measures this repository's questions; it does not prove the policy right for another repository.

## Related guides

- [retrieval_bench](retrieval_bench.md), [cm_code_retrieval_policy](cm_code_retrieval_policy.md)
- [Script guides index](README.md)

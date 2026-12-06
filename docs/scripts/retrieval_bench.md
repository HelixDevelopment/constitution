# retrieval_bench.py — measured three-route comparison

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Golden input format](#golden-input-format)
- [Edge cases](#edge-cases)
- [Outputs](#outputs)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Produces the evidence that justifies (or refutes) the tiered retrieval policy: for a fixed set of
representative questions it records **tool calls, bytes returned, estimated tokens and whether the
known gold answer was found** for the three routes an agent can take.

| Route | Command it runs | What an agent would have done |
|---|---|---|
| `grep` | `rg -n --no-heading -m 40 -j 1 --sort path -e <pattern> .` then ONE read of the top-ranked hit (capped) | Tier 3 fallback |
| `codegraph` | `codegraph query <terms> --json --limit 10` | Tier 1 (`codegraph_search`) |
| `lumen` | `lumen search -n 5 --summary -p <project> <question>` | Tier 2 (`semantic_search`) |

Bytes are what the tool **returns** — what the agent's context actually pays for. Estimated tokens
are `bytes/4`, a documented heuristic, never a tokenizer count (§11.4.207 honest boundary).

## Prerequisites

`python3`, `rg`, the `codegraph` binary, and (for Tier 2) a `lumen` binary plus an indexed project
with a reachable embedding backend. A missing or blocked route is recorded `BLOCKED`/`ERROR` with the
reason — never silently dropped.

## Usage

```bash
python3 scripts/bench/retrieval_bench.py \
  --project . \
  --golden docs/qa/codegraph_lumen_2026-12-05/golden_questions.json \
  --out /tmp/bench --n 3 --lumen-timeout 25
```text
Options: `--lumen-project DIR` (the root Lumen actually indexed, when it differs from `--project`),
`--read-cap BYTES` (default 65 536), `--no-read`, `--codegraph-bin`, `--lumen-bin`.

## Golden input format

```json
{ "id": "S1", "kind": "structural", "class": "py",
  "q": "<question sent to Lumen>",
  "grep": "<one regex a developer would type>",
  "cg": "<symbol terms for CodeGraph>",
  "gold": ["path/to/expected/file"] }
```text
All three route inputs are declared by the question's author **before** any route runs, so no route
gets a better prompt than another (§11.4.6).

## Edge cases

* **Non-determinism is a failure, not noise.** The bench runs `--n` repeats and hashes the canonical
  result set (timing excluded). Divergent repeats exit `1`: the numbers are then *not evidence*
  (§11.4.50). Determinism required two fixes found by this very measurement: `rg` must run
  `-j 1 --sort path` (parallel traversal changes which file is "top-ranked" between runs), and the
  read leg is capped so one accidental documentation hit cannot dominate.
* **An empty result is not "absent".** `EMPTY` is its own verdict; it is never counted as a gold
  miss without a control (§11.4.273).
* **Lumen's freshness pass is part of the cost** — `lumen search` may incrementally index the target
  (this is documented behaviour, not a bug), so on a changed corpus its latency is dominated by the
  embedder, not by the query.

## Outputs

```text
<out>/results.tsv        id, kind, class, route, verdict, calls, bytes, est_tokens, note (sorted, no timestamps)
<out>/summary.txt        determinism verdict + per-route aggregates + per-cell wall seconds
<out>/canonical.sha256   the determinism evidence
<out>/raw/<id>.<route>.out    the exact bytes the route returned
<out>/raw/<id>.<route>.meta   calls / bytes / secs / verdict / note
```text
## Related scripts

* `scripts/gates/cm_code_retrieval_policy.sh` — asserts the routes are actually registered and serving.
* `scripts/lumen/lumen_verify.sh` — recall verification against golden queries.
* `docs/qa/codegraph_lumen_2026-12-05/` — the run this script was written for, with its results.

## Last verified

2026-12-05 — on this repository, 7 questions × 3 routes × 3 repeats; determinism IDENTICAL after the
`rg` ordering + read-cap fixes; Lumen recorded `BLOCKED` with the measured embedder latency
(20–30 s/request at load average 29).

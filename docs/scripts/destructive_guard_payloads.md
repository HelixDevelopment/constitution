# destructive_guard_payloads.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The shared payload runner of the destructive-path custody guards (CON-373, CON-674, CON-675). It runs the deployed `guard-destructive-paths.py` as a real python3 process, feeds it PreToolUse hook JSON on stdin and prints one PASS/FAIL line per case. Every payload is data assembled from fragments and travels only over stdin, never through a shell (§11.4.287(D)).

Layer (§11.4.226(1)): support library of `Bug` guards recorded at `runtime` class.

## Prerequisites

- `python3` (3.9+).

## Usage examples

```bash
python3 -I scripts/custody/guards/lib/destructive_guard_payloads.py --guard scripts/hooks/guard-destructive-paths.py --item 373
```

## Edge cases

- Unknown item → exit 2.
- The guard answers a benign payload with neither 0 nor 2 → exit 2 (instrument unusable).

## Internal behaviour

1. Run a benign payload to prove the guard answers.
2. For each case build the command from fragments, wrap it in hook JSON, run the guard with `cwd=/`, compare the exit status.
3. Print `SUMMARY pass= fail=`.

## Related scripts

- `scripts/custody/guards/con373_destructive_guard_sh_s_stdin_live.sh`, `con674_*`, `con675_*` — the wrappers.
- `scripts/hooks/guard-destructive-paths.py` — the subject.

## Last verified

2027-01-01 — six to eight cases per item pass on the fixed guard and fail on the pre-fix blob as recorded in each wrapper's guide.

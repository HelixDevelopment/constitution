# test_verdict_cache_mutation_reuse_r2_key_coverage_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

T085 US2 round-2 remediation regression for **B-R2-1** (BLOCKING, 2026-09-30), covering both
`gates/verdict_cache.py` and `gates/mutation_reuse.py`.

The finding: round 1's `verify_observed_inputs_integrity()` (the I1 fix) intercepts **before** each tool's own
`compute_key()` sha256-based comparison ever runs. So the existing fixtures (`vc_one_byte_flip`,
`mr_one_input_changed`, `mr_gate_isolation`) all model a **stale-envelope** scenario — the envelope's declared
sha256 does not match the real file on disk — which I1 catches and short-circuits to MISS on its own,
regardless of whether `compute_key()` differentiates by sha256 at all. The round-2 reviewer proved the gap by
mutation: removing `sha256` from `inputs_part` in `compute_key()` in **both** files left every existing suite's
output unchanged.

This file closes exactly that coverage gap.

## Prerequisites

- `sh`, `python3`, both tools (`gates/verdict_cache.py`, `gates/mutation_reuse.py`), and a writable scratch
  corpus this file constructs and mutates itself.
- `sha256_of FILE` is a small helper used to build envelopes whose declared hash truthfully matches content.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_verdict_cache_mutation_reuse_r2_key_coverage_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held (`exit 0` after the `FAIL` test). |
| `1` | Any check failed. |

No `2`, `77` or `4`. Every check is a REAL invocation of the real tools (§11.4.199); the scratch corpus is
removed by `trap … EXIT INT TERM`.

## Internal behaviour

Two scenarios, constructed so that I1 cannot be the thing that catches them:

1. **Honest re-trace (the new case).** A real scratch input file's content genuinely changes between `put` and
   `get`, and the get-time envelope's declared sha256 is updated to **truthfully** match the new content — so
   I1's own check PASSES and never intercepts. The result must still be a genuine MISS, which proves
   `compute_key()` itself (not merely I1) is what makes a stale PASS unreachable.
2. **Complementary negative control.** I1 is **not** disabled by the fix: a genuinely STALE envelope (declared
   sha256 does not match the real file) is still caught and reported as MISS via I1, independent of the key.

That pairing is the point: case 1 would be trivially satisfiable by breaking I1, and case 2 forbids exactly
that. Neither case alone is a proof.

## Edge cases

- The scenario covers content change only. A change to file **metadata** that leaves content identical is out of
  scope for a content-addressed key by design.
- Both tools are exercised by the same scenario shape; a fix applied to only one of them fails here, which is
  why the file names both tools in its own title.
- The scratch corpus is built fresh each run, so a stale `.tmp` from a killed run cannot leak in — but a killed
  run also leaves no evidence behind, making the failure harder to diagnose after the fact.

## Related scripts

- `test_verdict_cache_red.sh` — the T051 RED baseline with the 9 fixture scenarios and the DEC-07 key formula.
- `test_flake_ledger_red.sh` — contract-binds the "never cached while FLAKY" half of the cache's meaning.
- `test_review_record_evidence_hash_r5_regression.sh` — the analogous "the guard below the guard" coverage-gap
  fix in the review_record family.

# bb_ref_bisect.py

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

`bb_ref_bisect.py` is the **reference bisector** for T056's `batch_bisect` RED fixtures. It is explicitly
**not** `gates/batch_bisect.py` (the T-C06 implementation, which did not exist when this file was written).
It is a standalone, from-scratch reference whose only job is to prove the fixtures under
`fixtures/batch_bisect/` are **non-vacuous** before any claim is made about what the real tool should do with
them — the same role `dec07_key_ref.py` plays for T051.

The reason it is written first is anti-reverse-engineering: authored before the real implementation exists,
it cannot have been derived from it (§11.4.240 producer ≠ verifier).

## Prerequisites

- `python3`, `shutil`, `subprocess`.
- A `batch.json` describing the batch, a base tree directory, a directory of per-change patch files, and an
  executable gate script.
- The gate script must be runnable in a disposable tree; the reference treats its exit status as the verdict.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/bb_ref_bisect.py \
  batch.json base_tree/ patches/ gate.sh
```

Output is a single JSON object on stdout:

```json
{"batch_verdict": "PASS", "per_change": {"c1": "PASS", "c2": "FAIL"}, "culprits": ["c2"]}
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A reference result was computed and printed as JSON (line 89 `return 0`). |
| `2` | Malformed input / usage (line 60 `return 2`). |

Exit `0` here does **not** mean the batch passed — it means the *computation ran*. The verdict lives in the
JSON. A caller that conflates the two would read a FAILing batch as a success; this is the same trap
`dec15_flake_ref.py` documents ("a REFERENCE COMPUTATION, not a pass/fail judgement"). Codes `1`, `3` and `4`
from the C-001 table are never emitted.

## Internal behaviour

- **Deliberately the simplest correct algorithm: exhaustive single-change isolation, not a real log(n)
  bisection search.** The header is explicit that "correctness of the REPORTED per-change verdicts is what
  this reference exists to prove, not search efficiency" — so nobody should benchmark the real tool against
  this file's cost.
- **Step 1** builds a disposable tree from `base_tree_dir`, applies **every** change in the batch (copying
  each change's patch file over `base_tree/<target_file>` in the copy), and runs `gate.sh` for
  `batch_verdict`.
- **Step 2** short-circuits: if the batch verdict is PASS, every change is PASS and `culprits` is empty.
- **Step 3** applies each change **individually** in a **fresh** disposable tree and runs `gate.sh` per
  change; `culprits` is every change whose individual verdict is FAIL. Freshness matters — reusing a tree
  would let a previous change's patch survive into the next measurement.
- **Patches are file copies, not `git apply`**, which keeps the reference dependent only on the filesystem
  and `subprocess`.

## Edge cases

- **An interaction defect** (only fails when two changes are combined) shows up as `batch_verdict: FAIL` with
  `culprits: []` — no individual change is guilty. That is a genuine property of the algorithm, not a bug,
  and a real tool must be judged against it deliberately.
- **A gate that is flaky** makes both measurements unstable; the reference does nothing to stabilise it
  (`§11.4.50`-style repetition is out of scope here).
- **Not covered:** bisection over commits, timeouts, or resource limits — none of the real tool's
  operational concerns are modelled.
- **UNCONFIRMED:** the exact `batch.json` schema is not restated in the header; it is defined by the fixtures
  under `fixtures/batch_bisect/`.

## Related scripts

- `dec07_key_ref.py` — the same reference-implementation pattern for T051's cache-key formula.
- `dec15_flake_ref.py`, `dec17_drift_ref.py` — sibling references for DEC-15 and DEC-17.
- `shard_ref.py` — the sharding reference for the affected-set family.
- `scripts/fastcycle/gates/batch_bisect.py` — the absent real tool (T-C06) these fixtures were authored for.

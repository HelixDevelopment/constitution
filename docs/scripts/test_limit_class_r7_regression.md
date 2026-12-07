# test_limit_class_r7_regression.sh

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

T140 Round 7 review regression guard for `scripts/fastcycle/orchestration/limit_class.py`. Three findings,
each proved twice: a real-tool check on the **fixed** tool, plus a guard-viability check that the
**checked-in pinned pre-R7 copy** genuinely reproduces the pre-fix defect.

| Finding | Defect |
| --- | --- |
| `R7-I1` | mixed-type `alias` values (`"a"` and `1` in one `aliases` list) raised an **uncaught `TypeError`** from `write_class_doc_atomic`'s `json.dumps(..., sort_keys=True)` — `assignment_alias_counts`'s dict keys become mutually incomparable once mixed-typed |
| `R7-I2` | duplicate or type-colliding `alias` values failed **OPEN, never crashed**: `{alias: 0 for alias in eligible}` silently collapses duplicate/colliding dict keys, so round-robin assignments meant for **two distinct eligible slots both land on one real alias** — `max_assigned_count` can exceed `cap_per_alias`, exactly the "concentrate blast radius" outcome DEC-22 exists to prevent |
| `M3` | `derive_placement`'s `for i in range(live_agents):` has **no upper bound** — `live_agents = 10**12` (a genuine non-negative integer) does not crash and does not refuse: it **HANGS** |

The `R7-I2` case is the one to read twice. It is a *silent* wrong answer, not a crash: the tool reports
success while concentrating work onto fewer aliases than declared.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py` and `fc_common.py`.
- The pinned pre-R7-fix copy extracted from this submodule's own HEAD commit
  `898051ce1347221de06b3d0b2c27b005c8f61e42` — the exact commit immediately before the Round 7 fix landed.
- A `timeout`-style bound is advisable: the `M3` case is a hang by construction.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_r7_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R7 …: ALL CHECKS PASS ===`. |
| `1` | Failures above — `see 'NOT ok' lines`. |

Clean `0`/`1` via an explicit `if [ "$fail" -eq 0 ]` branch. The fuzz probe additionally **asserts a
property about the tool's own code space**: `rc` must always be in `{0, 1, 2}` and `rc=1` must only ever
occur together with a verdict/output file having **genuinely been written**. A `1` without a document is
therefore a failure of this suite, not an acceptable refusal — that is the check that keeps
`EXIT_PLACE_REFUSED` meaningful.

## Internal behaviour

- `R7-I1`'s fix is two-layered on purpose: `_validate_placement_fixture_shape` (introduced for `R7-I2`)
  closes the **currently reachable** path to the crash at its source, *and* the write site's own `except`
  clause is widened to `fc_common.SAFE_EXCEPTIONS` as defence in depth. Reading only the second half would
  suggest the validation is optional.
- The malformed-input fuzz probe generates adversarial `place --fixture` documents and asserts three
  properties per document: no traceback ever appears on stderr, `rc` is always in `{0,1,2}`, and `rc=1`
  implies a real output file.
- The pinned pre-R7 copy is a **post-R6 snapshot** that already imports `fc_common` through the same
  `_LIB_DIR`-relative `sys.path`, which is why it can be checked in (unlike R6's pre-`fc_common` copy that is
  run directly from its path). The file documents this asymmetry rather than hiding it.
- House style is described as mirroring `test_limit_class_r6_regression.sh`: control needle first, then
  real tool, then pinned copy.

## Edge cases

- **`M3` hangs, it does not fail.** A harness without a timeout will sit on that case; the defect is an
  unbounded loop over a value the validator accepts, so the fix is a bound, not a type check.
- **`R7-I2` fails open.** No non-zero exit exists to detect it — only `max_assigned_count > cap_per_alias`
  reveals it, which is what the suite asserts.
- **Duplicate vs type-colliding aliases** are the same bug (dict-key collapse) reached by two routes; both
  are covered.
- **Not covered.** `classify`'s own alias handling — this round's findings are `place`-side.

## Related scripts

- `docs/scripts/limit_class.md` — the tool under test.
- `docs/scripts/test_limit_class_r6_regression.md` — the immediately preceding round; same control-needle /
  real-tool / pinned-copy structure, different pinned artefact.
- `docs/scripts/test_limit_class_r8_regression.md` — Round 8, which switches to a **live** mutation instead
  of a checked-in pinned copy.
- `docs/scripts/fc_common.md` — `SAFE_EXCEPTIONS`.

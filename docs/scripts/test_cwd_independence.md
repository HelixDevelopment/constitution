# `test_cwd_independence.py` — the tests must not depend on the cwd

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [The six checks, and what each is for](#the-six-checks-and-what-each-is-for)
- [Inputs](#inputs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_cwd_independence.py` proves the thing that `_paths.py` claims: the anchors tests
behave identically from the canon root, from a consumer-shaped root and from an unrelated directory. It runs
the REAL test scripts as subprocesses — no doubles — because the defect it guards lived in how the tests were
INVOKED, not in what they asserted.

## Caller contract

```
python3 scripts/anchors/tests/test_cwd_independence.py      # no arguments, no options
```

## The six checks, and what each is for

- `test_canon_root_and_unrelated_cwd` — the same result from the canon root and from an unrelated directory.
- `test_consumer_shaped_root` — a consumer-shaped root that vendors the canon as a `constitution/` submodule.
- `test_hostile_cwd_names` — directories whose names contain spaces and shell metacharacters.
- `test_deleted_cwd_chaos` — the cwd is removed under the running process; a location-independent test either
  runs or fails for an honest reason.
- `test_determinism_idempotency_performance` — three runs produce byte-identical results (§11.4.50) and the
  repository state is unchanged (no writes, idempotent).
- `test_mutation_cwd_relative_source_is_caught` — the paired mutation: a cwd-relative source path must be
  CAUGHT, so the fix cannot silently regress into the old behaviour.

## Inputs

The real canon, the real test scripts and the real generator.

## Side-effects

Creates and removes temporary directories and directories with deliberately awkward names. It asserts the
repository's own git state is unchanged, which is itself part of the test.

## Exit codes

`0` all checks passed, `1` at least one failed.

## BLIND vs PASS

The mutation case is what keeps this honest: five passing cases without it would not show that the fix is
load-bearing. The determinism case would also pass trivially if the run were cached, which is why it compares
three FRESH subprocess runs.

## Related documents

`docs/scripts/_paths.md`, `docs/scripts/run_all.md`, `Constitution.md` §11.4.50.

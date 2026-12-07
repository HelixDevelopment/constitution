# run_verification — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why a missing submodule is a failure, not a skip](#why-a-missing-submodule-is-a-failure-not-a-skip)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/run_verification.sh` (192 lines).
Tests: `scripts/validation/meta_test_verification.sh` (the paired-mutation proof) and
`test_meta_test_verification_r1_regression.sh`.

## Overview

The deterministic validation & verification harness. It runs **every submodule** under
`constitution/submodules/` that provides V&V capabilities, and it is the concrete implementation of two
constitutional requirements named in its own header: §11.4.2 (recorded-evidence requirement) and §1.1
(mutation-paired gates — a gate with no paired mutation is a bluff gate).

## Prerequisites

- `bash`, plus whatever each submodule's own runner needs.
- `constitution/submodules/` populated (submodules initialised).

## Usage

```sh
bash scripts/validation/run_verification.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every discovered V&V submodule reported success |
| non-zero | at least one failed, or the harness could not run one |

`set -uo pipefail` is in force, so an unset variable or a failing pipeline stage is caught rather than
silently treated as success. The script does **not** use `set -e`: it must run every submodule and
report the aggregate, not stop at the first failure.

## Why a missing submodule is a failure, not a skip

The harness's product is "the V&V capabilities ran". A submodule that is absent because the tree was
never initialised produces **zero failures** and would read as a green run. The paired meta-test
therefore mutates exactly that condition: a missing required submodule must make the harness FAIL, and
a gate that is blind to it is the bluff the meta-test exists to detect.

## Edge cases

- A submodule that provides no V&V capability is not an error; it is simply not discovered. The
  discovery criterion is what keeps the harness from failing on every unrelated dependency.
- The harness runs the real submodule runners — it does not re-implement their checks. A wrapper that
  re-implemented a check would diverge from the submodule and report a different verdict than the
  submodule's own CI.
- Output is the evidence. §11.4.2 requires a *recorded* PASS, so a run whose log is discarded proves
  nothing; the meta-test and the release engine both consume the summary line.

## Internal behaviour

Resolve the constitution root and the submodules dir → discover V&V-capable submodules → run each
runner with a bounded scope → aggregate results → print a summary line → exit with the aggregate.

## Related scripts

- [`meta_test_verification`](meta_test_verification.md) — the §1.1 paired mutation proving this
  harvest is not a bluff.
- [`test_meta_test_verification_r1_regression`](test_meta_test_verification_r1_regression.md) — the
  regression guard for the meta-test itself.
- [`git_env_class_census`](git_env_class_census.md) — the sibling census that keeps the runners from
  writing into the wrong repository.

## Last verified date

2026-12-05 — header requirements, the shell options and the exit semantics read at this revision. Not
executed.

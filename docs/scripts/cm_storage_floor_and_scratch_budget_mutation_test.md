# cm_storage_floor_and_scratch_budget_mutation_test.sh — the §1.1 proof that a stub returning 0 cannot pass, and eight reviewer mutants the previous gate let through

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:08:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The stub case — the structural one](#the-stub-case-the-structural-one)
  - [`M1`..`M8` — the reviewers' mutants, all of which survived the previous gate](#m1m8-the-reviewers-mutants-all-of-which-survived-the-previous-gate)
  - [`M-B1`..`M-B6` — regressions the fixes could silently reintroduce](#m-b1m-b6-regressions-the-fixes-could-silently-reintroduce)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_storage_floor_and_scratch_budget.sh`
(`CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET`, §12.9). The gate asserts the disk floor and scratch budget
actually refuse.

### The stub case — the structural one

The test replaces the mechanism with a **stub that always returns 0**. A presence-only gate would still
pass on that stub: the tree has the file, it parses, the §12.9 text is there — while enforcing nothing at
all (§11.4.108 layer 3). This is the clearest in-tree demonstration of *source present ≠ runtime working*.

### `M1`..`M8` — the reviewers' mutants, all of which survived the previous gate

The header records the provenance plainly: these eight are the mutations an independent adversarial
review wrote against the **previous** gate (review 2026-12-04), and **all eight SURVIVED** it. Each is now
applied to a copy of the real library and must be killed by one of the gate's behavioural probes.

| Id | Mutation |
| --- | --- |
| `M1` | `storage_preflight` → `return 0` (the documented seam enforces nothing) |
| `M2` | `storage_check_no_clone` `CANDIDATE` branch → `return OK` |
| `M3` | `_storage_is_clone_root` stops seeing a `.git` **directory** (a full clone) |
| `M4` | a violation reported as code `2` instead of the documented `1` |
| `M5` | the library's own documented `if ! clones=$(...)` pre-flight bug re-introduced |
| `M6` | the `STORAGE_FLOOR_PCT` floor collapses to `0` (percentage enforcement gone) |
| `M7` | "treat `3` as satisfied" in `check_floor` / `check_budget` — §12.9's **own mandated** mutation |
| `M8` | delete the pre-write floor check inside `preflight` |

`M4` is subtle: the violation is still detected, but reported under a code the caller does not treat as a
refusal. A suite that reads only "non-zero" or only the documented code passes one and fails the other.

### `M-B1`..`M-B6` — regressions the fixes could silently reintroduce

- `M-B1` the gate stops **pinning** the documented consumer env (an ambient `STORAGE_SCRATCH_SCAN_DEPTH`
  re-defines the fixture) — the ambient-env case must flip to a false FAIL;
- `M-B2` `storage_check_no_clone` folds "the scan could not complete" (`3`) into "clean" (`0`);
- `M-B3` `storage_dir_bytes` accepts a **partial** `du` (stdout only, exit status discarded);
- `M-B6` the canon block-start count swallows grep's exit `2`, turning "could not read" into
  "duplicated".

`M-B6` is the cleanest instance in the repository of the shell-instrument footgun this suite keeps
hitting: an unreadable file and a duplicated block become the same finding.

## Prerequisites

`bash`, the library `scripts/lib/storage_budget.sh`, the gate, and a writable `${TMPDIR:-/tmp}`. Anchors
are matched **verbatim** (no escape interpretation), so a UTF-8 anchor cannot be silently mangled — use
`$'...'` where a real newline is needed and `\\` for a literal backslash. **A missing anchor fails the
case, never passes it.**

## Usage examples

```bash
bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh
bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `FAIL=0` in `total: PASS=<n> FAIL=<n> SKIP=<n>` |
| `1` | a case failed — `[ "$FAIL" -eq 0 ] \|\| exit 1` |
| `-` | **no environment/BLIND code**; SKIP is a counted line, not an exit status |

## What a FAIL means, and the top three causes

1. **The stub case passed** — the gate is presence-only and the whole §12.9 guard is inert while reading
   green. Nothing else in the file matters until this is fixed.
2. **`M6` or `M7` survived** — "treat `3` as satisfied" or a zero floor means the percentage check cannot
   refuse, so a full disk is only discovered by the failure it causes.
3. **`M-B6` survived** — an unreadable canon is reported as a duplication. Every anchor verdict that run
   is meaningless.

## Related scripts

- `scripts/gates/cm_storage_floor_and_scratch_budget.sh` — the gate.
- `scripts/lib/storage_budget.sh` — the library, and the seam the stub case replaces.
- `scripts/gates/cm_script_docs_ratchet_mutation_test.sh` — the other `0/1`-only pair with a swallow-exit-code fixture.
- `Constitution.md` §1.1, §12.9, §11.4.108, §11.4.201(6).

## Last verified

2026-12-05T05:08:00Z — read directly from
`scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh` (lines 1–45 and the tail). Not executed here.

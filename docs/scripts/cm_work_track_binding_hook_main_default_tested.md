# cm_work_track_binding_hook_main_default_tested.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the condition is](#what-the-condition-is)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
The `CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED` gate for the **§11.4.191 amendment** relayed in **§11.4.288**
(OWED-GATE-154). §11.4.288 makes `main` the default home of every logic group; the amendment records the
interim precedence: `scripts/hooks/guard-work-track-binding.sh` still compares the current branch with the
recorded `destination`, so the commit path needs the documented `# guardrails:allow <reason>` escape and the
dispatch path (which has no escape) is relabelled. This gate proves the hook's own **test** covers both halves
of that reading:

- **(a)** a commit of a group-owned file on `main` is **ALLOWED** (§11.4.288's default), expected exit `0`;
- **(b)** a commit of that same file on an unrecorded vehicle is still **BLOCKED** (§11.4.191's mis-placement
  rule survives the main-default), expected exit `2`.

Dropping (a) is exactly the mutation that "restores the old comparison"; dropping (b) would let the
mis-placement rule rot silently.

## What the condition is
`scripts/hooks/guard-work-track-binding.sh` and its test `scripts/hooks/test_guard_work_track_binding.sh` must
exist, be **tracked** and be non-empty. The test must contain at least one `assert` call, and among its
`assert "<label>" <expected-rc> …` calls:

- a label matching `staged on main.*allowed|ALLOWED` must carry expected rc **0**;
- a label matching `staged on main.*BLOCKED|blocked|refus|REFUS` must carry expected rc **2**.

## Prerequisites
`bash`, `git`, `mktemp`. Run inside the repository (or pass `--root`).

## Usage examples
```bash
bash scripts/gates/cm_work_track_binding_hook_main_default_tested.sh
bash scripts/gates/cm_work_track_binding_hook_main_default_tested.sh --root /path/to/project --verbose
```

## Edge cases
| Case | Result |
| --- | --- |
| hook absent | FAIL `reason=ABSENT` |
| hook or test present but untracked | FAIL `reason=UNTRACKED` |
| zero-length hook or test | FAIL `reason=EMPTY` |
| test has no `assert` call at all | FAIL `reason=NO-ASSERTIONS` |
| (a) missing, or asserting rc 2 | FAIL `assertion=MAIN-COMMIT-ALLOWED` |
| (b) missing, or not asserting rc 2 | FAIL `assertion=NON-CANONICAL-VEHICLE-BLOCKED` |
| no test file exists for the hook | SKIP (exit 3), never a PASS |
| not a git work-tree | BLIND (exit 2), no verdict line |
| assert parser blind or over-matching | BLIND (exit 2) via the control needles |

## Internal behaviour
One `awk` assert-parser is used for the real test file **and** the needles. The needles require the parser to
read a planted `assert "<label>" 0 …` and to match nothing for a label known to be absent — so "no such
assertion" can never be produced by a blind parser (§11.4.201(7)(b), §11.4.273). Each required assertion is
then checked **with its polarity**: presence with the wrong expected exit code is a FAIL, not a pass.

## Honest boundary (§11.4.6)
Proves the two assertions **exist with the right polarity** in the tracked test. It does **not** execute the
test, so it does not prove they pass against the live hook — that remains the test's own run in the pre-build
sweep, and §11.4.115(F) keeps verdicts machine-written at execution time. Assertion presence is the contract
OWED-GATE-154 registered; execution is not restated here.

## Related
- `Constitution.md` §11.4.191 (amendment, OWED-GATE-154), §11.4.288, §11.4.201, §11.4.273
- `scripts/gates/cm_work_track_binding_hook_main_default_tested_mutation_test.sh` — paired §1.1 mutation test (9 sub-cases)
- `scripts/hooks/test_guard_work_track_binding.sh` — the test whose assertions this gate reads
- `config/constitution_rules_sweep.tsv` — §11.4.32 sweep row

## Last verified
2026-12-07 — live tree `PASS` (both assertions present with the right polarity); paired mutation test `PASS`
9 sub-cases, including the decisive "main-default ALLOW assertion removed" mutation, the inverted-polarity
mutation, an untracked test, the honest SKIP and the BLIND path.

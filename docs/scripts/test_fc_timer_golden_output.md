# test_fc_timer_golden_output.sh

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

T015 golden-output test: the **`fc_timer` wiring must not change any `pre_build_verification.sh` verdict**
(spec `004-fast-dev-cycles`; `plan.md` "Rule for every A-task" + T-A01; `tasks.md` T015).

The rule it enforces, quoted from `plan.md`: *"Each A-task that touches a gate or the commit path ships a
golden-output test: the verdict set (or commit result) with the instrumentation equals the verdict set without
it, byte for byte after stripping timing columns."*

The history matters, because earlier versions of this file said something false. As of T048 round-3 finding
`R3-I6` (2026-09-30), T028 (`fc_timer.sh`) and T029 (its wiring into `pre_build_verification.sh`) **are
landed**; the stale claim that they were not ("a true before/after comparison is IMPOSSIBLE today") was
corrected against `tasks.md`'s live checkbox state (§11.4.199). A genuine "with timers" run is now possible.

**Round 21 (`R20-I1`, §11.4.250) removed the noise-floor / registry-accounting cascade entirely** — the
multiset classifier, the known-flaky-gate registry's verdict-line exclusion and the exit-code noise floor. That
tower existed to work around two genuinely flaky gates; both were fixed at their source instead, so explaining
away differences is gone and the comparison is a strict 3-rule one.

This file is the **subject** of six sibling regression guards; each pins a specific review finding against this
file, and each is documented separately.

## Prerequisites

- `bash`, `git`, `python3`.
- A validated triplet on disk, or a real pre-build log: `FC_TIMER_GOLDEN_TRIPLET` (a manifest path) takes
  precedence; otherwise `FC_TIMER_GOLDEN_EVIDENCE_DIR` (default
  `qa-results/fastcycle/us1/red/T015`) is scanned for `*.triplet` candidates, then for `FC_TIMER_GOLDEN_LOG` /
  `prebuild_full_run_*.log`.
- `FC_TIMER_GOLDEN_MAX_WINDOW_S` (default `3600`) — a **positive integer** or the run aborts.
- A consumer project, checked with `fc_require_consumer` when a triplet is auto-discovered.

## Usage examples

```bash
# explicit triplet
FC_TIMER_GOLDEN_TRIPLET=qa-results/.../run.triplet bash scripts/fastcycle/tests/test_fc_timer_golden_output.sh

# a wider tolerance for a slow machine
FC_TIMER_GOLDEN_MAX_WINDOW_S=7200 bash scripts/fastcycle/tests/test_fc_timer_golden_output.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion held; `SUMMARY: N pass / 0 fail / M skip of T assertions`. |
| `1` | At least one assertion failed (the final line is `[ "$FAIL" = 0 ]`). |
| `2` | FATAL usage/config: `FC_TIMER_GOLDEN_MAX_WINDOW_S` not a positive integer, `FC_TIMER_GOLDEN_TRIPLET` naming a nonexistent file, or no real pre-build evidence log found. |
| `130` / `143` | Interrupted: the suite installs `trap ... INT` / `trap ... TERM` that run `cleanup` and re-exit. |

**`2` here is FATAL config, not C-001 row 2's plain usage error** — it is emitted by the *subject* test, and no
result document is written either way, so the distinction is cosmetic only. Notably there is **no `3` and no
`4`**: this file cannot report "the measurement is unsound" or "BLIND" as its own verdict — an untrustworthy
triplet becomes a **SKIP** (counted in the summary, not a failure) and an invalid one clears the baseline.

## Internal behaviour

Three things are **always** verified for real, independent of whether a usable triplet exists:

- **(a)** the **real verdict set**, captured from an actual `pre_build_verification.sh` run, is checked for any
  timing-looking noise that a stripping step would need to remove (§11.4.6 "check, never assume"). The recorded
  finding is **none found**. A fallback log's timer state is not verified and is labelled so (`R6-I3`): the
  baseline is called "without timers" **only** when it is a validated triplet's `FC0a`.
- **(b)** the verdict-set **extraction mechanism** is deterministic: extracting twice from the **same** real
  captured log produces byte-identical output (the C-003 determinism spirit).
- **(c)** the **comparison + stripping** logic is self-validated on synthetic fixtures mimicking the real line
  shape: a golden-good pair differing **only** by a synthetic trailing timing suffix must compare equal after
  stripping, and a golden-bad pair whose **actual** verdict differs (not just its timing) must be caught.

The round-21 section (d) is a **strict 3-rule** comparison over `FC0a` / `FC0b` / `FC1`: verdict sets equal,
exit codes equal, and the twin noise floor clean. There is no rule that explains a difference away — a
disagreement between the twins is a SKIP, never a PASS.

`VERDICT_RE` is the base extraction regex and the origin of `R14-I2`: the original pattern never matched the
~640-per-run `<GATE-ID>: ... OK` / `... FAIL[:]` direct-ERRORS-increment lines, nor `log_warn()`'s real
`WARNING:` text (the old `WARN:` literal never occurs in the shipped script), so both shapes were silently
excluded from an "IDENTICAL" claim.

## Edge cases

- **No triplet** is an honest SKIP with exit `0`, not a failure and not a comparison. A green here can mean
  "nothing was compared" — read the `skip` count in the summary, not just the exit code.
- `MAX_WINDOW_S` is a **same-run-window** guard, not a freshness guard: it refuses to pair logs captured far
  apart. Round 5's defect was pairing a without-timers and a with-timers log **182,792 s (~2.1 days) apart** and
  calling the noise floor "SAME-WINDOW" without measuring anything.
- A non-integer `MAX_WINDOW_S` is fatal (`2`), never silently defaulted — the round-5 guard asserts exactly that.
- The auto-discovery path still exists for the fallback log, but it pairs nothing and never claims a
  with/without comparison from it.
- This file is the *subject* of six guards: `r5`, `r7`, `r8`, `r10`, `r14`, `r1restart`, `r22`. A change here
  that no guard covers is the shape round 22 found — a rule with no dedicated test, whose four reviewer
  mutations all survived the whole battery.

## Related scripts

- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — produces the validated triplet every comparison needs.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the stand-in pre-build the guards drive.
- `test_fc_timer_golden_output_r5_regression.sh`, `_r7_`, `_r8_`, `_r10_`, `_r14_`, `_r1restart_`, `_r22_` —
  the per-round guards for THIS file.
- `scripts/fastcycle/cycle/fc_timer.sh` — the instrumentation whose verdict-neutrality is the subject.
- `scripts/pre_build_verification.sh` — the verdict producer.

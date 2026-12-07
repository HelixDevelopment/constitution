# test_fc_timer_prebuild_mutations.sh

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

Paired §1.1 mutation runner for `test_fc_timer_prebuild_red.sh` (T048 restart round-1, `R1-B1` instance 1). It is
the *proof half* of that RED test: the RED test asserts a property of `pre_build_verification.sh`'s `fc_timer`
wiring, and this file proves the assertion can actually fail.

Each mutant is a **COPY** of `pre_build_verification.sh` placed in a **shadow tree** where every other path is a
symlink into this checkout — so the mutant's own `ANDROID_ROOT` resolves exactly as the real file's does — and is
run through the **UNMODIFIED** test with `FC_TIMER_RED_PREBUILD=<mutant>`. The test must exit non-zero with a
`FAIL` line **naming the expected assertion**.

| Mutant | Origin | Mutation |
| --- | --- | --- |
| `MD` | reviewer, verbatim | every `_fc_section_boundary` call deleted → no rows |
| `MDo` | fixer | `log_section` times every section under ONE constant id → the TSV no longer follows the run's own banner order |

`MDo` is the interesting one: it produces a TSV with the **right number of rows**, so a row-count assertion alone
would pass it. What catches it is the ordered-section-code comparison against the run's own stdout.

## Prerequisites

- A **consumer** layout: the mutated input is a consumer-root script
  (`device/rockchip/rk3588/tests/pre_build_verification.sh`). On canon alone the whole test is an **honest SKIP
  naming that effective path** (`exit 77`, `reason=topology_unsupported`), while a missing canon test file stays
  the FATAL below.
- `bash`, `git`, `mktemp`.
- `FC_TIMER_RED_BOUND_S` (default `60`) bounds each live run.
- Runtime **~3–4 minutes** (control + 2 mutants, one bounded pre-build run each). Background it.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_prebuild_mutations.sh

# a tighter bound while iterating on the mutation itself
FC_TIMER_RED_BOUND_S=30 bash scripts/fastcycle/tests/test_fc_timer_prebuild_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All mutants **killed for the right reason**; prints `=== PREBUILD TIMER MUTATIONS: ALL KILLED ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of survivors**. |
| `2` | FATAL: `pre_build_verification.sh` or the RED test file missing, or `mktemp -d` failed. |
| `77` | **SKIP** (`reason=topology_unsupported`) from `fc_require_consumer` — the mutated input is absent on a canon-only checkout. |
| `130` / `143` | Interrupted (`trap ... INT` / `TERM` inside the RED test it drives). |

Two deviations from C-001 are visible here and both are deliberate: `2` is used for a **missing input** (C-001 row
2 does cover "config error", so this one is compatible), and **`77` is outside the C-001 code set entirely** — it is
this repo's `topology_unsupported` SKIP convention, chosen so a SKIP can never be read as a PASS. The
`exit "$fail"` count collides with `2`/`3` as in the rest of this family.

## Internal behaviour

- The shadow tree is `mktemp`-based; the pre-build copy writes its TSV under the test's own private
  `CAPTURE_TRIPLET_TSV_ROOT`. **Nothing in the checkout is modified** — the mutation exists only in the copy.
- A **control** runs first: the unmutated copy must also FAIL through the shadow path, and if it does not, the
  runner prints `NOT ok control` and exits `1`. That control is what distinguishes "the shadow tree is
  representative" from "every mutant fails for shadow-tree reasons".
- **Part 2 (archived evidence) is disabled for mutants.** An archived run cannot see a source mutation; only
  Part 1's live bounded run can catch one. Disabling it is not an optimisation — leaving it on would let a mutant
  pass on archived evidence that predates the mutation.
- Every anchor in the file is **literal source text, never expanded here** (`# shellcheck disable=SC2016`), so a
  `sed`/`grep` anchor cannot be silently interpolated into something else.

## Edge cases

- Each mutant costs one **bounded live pre-build run**; the `FC_TIMER_RED_BOUND_S` bound is what keeps the whole
  sweep to ~3–4 minutes. Too short a bound and the section under test may not have run at all, in which case a
  mutant "survives" for a reason that has nothing to do with the mutation.
- On a canon-only checkout this file exits `77`, not `0`. A CI gate that treats non-zero as failure must special-case
  `77` and read the `reason=` code — otherwise every canon-only run reports a failure that is in fact a SKIP.
- The shadow tree is built by symlinking everything except the mutated file. A file that the pre-build reads via a
  **resolved real path** (rather than the symlinked one) is read from the real checkout, not the shadow — so a
  mutation of such a file would be invisible. The two mutants here mutate the entry script itself, which is copied.
- The runner proves the two named mutants are killed. It does not enumerate the mutant space, so a surviving mutation
  elsewhere in the wiring is not covered by this file.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh` — the test under mutation; this file is its paired §1.1
  proof.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — supplies `fc_require_consumer` and the `exit 77` SKIP.
- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the verdict-neutrality test for the same wiring.
- `device/rockchip/rk3588/tests/pre_build_verification.sh` — the consumer script being mutated (consumer-side).

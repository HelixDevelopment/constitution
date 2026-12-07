# test_fc_timer_prebuild_red.sh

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

T015/T029 test: `fc_timer` wiring into `pre_build_verification.sh` (spec `004-fast-dev-cycles`; `plan.md` T-A01;
`spec.md` FR-001, SC-001; `tasks.md` T015, T028, T029). It proves that `pre_build_verification.sh` writes **ONE
`fc_timer` row per section that RAN**, by reading a run's TSV and **that same run's own stdout** — never two
artifacts picked by two independent sorts.

The pre-fix revision did exactly the forbidden thing (T048 restart round-1, finding `R1-B1` instance 1): it compared
the lexically-last `prebuild_full_run_*.log` from one run against the lexically-last
`qa-results/fastcycle/*/prebuild_sections.tsv` from **another** run — a `zz_t015_final_confirm_*` copy always won
that sort — so "row count == banner count" compared two unrelated runs. The log's own run actually had **183 rows vs
188 banners** and would have FAILED. No newer run could ever be examined, `FC_TIMER_RED_FULL_RUN=1` was ignored
whenever any log existed, and the reviewer's mutation `MD` (every `_fc_section_boundary` call deleted) left it
**GREEN** because no assertion ever executed the wiring.

The fix: every run is bound by a **pinned run id**.

## Prerequisites

- A consumer layout with `device/rockchip/rk3588/tests/pre_build_verification.sh`; on canon alone the file SKIPs.
- `bash`, `git`, `mktemp`, `sha256sum`.
- For Part 2 by default: the `FC1` member of the newest `mode=real` `capture_fc_timer_triplet.sh` manifest. Without
  one, Part 2 is an **honest SKIP** — never a substitute file.
- `FC_TIMER_RED_BOUND_S` (default `90`) for Part 1; `FC_TIMER_RED_FULL_RUN=1` for a full-depth run now
  (**~17–24 min**); `FC_TIMER_RED_PREBUILD` to redirect the script under test (used by the mutation runner).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh

# depth on demand, in the background
FC_TIMER_RED_FULL_RUN=1 bash scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh &

# the mutation runner points this at a shadow copy
FC_TIMER_RED_PREBUILD=/tmp/shadow/pre_build_verification.sh \
  bash scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion held; `SUMMARY: N pass / 0 fail / M skip of T assertions`. |
| `1` | At least one assertion failed (final line `[ "$FAIL" = 0 ]`). |
| `2` | FATAL: `pre_build_verification.sh` not found at `$PRE_BUILD`, `FC_TIMER_RED_BOUND_S` not a positive integer, or `mktemp` failure. |
| `77` | **SKIP** — consumer-project input absent (`reason=topology_unsupported`). |
| `130` / `143` | Interrupted (`trap ... INT` / `TERM` run `cleanup` first). |

There is **no `3` and no `4`**: this test cannot report "the measurement is unsound" or BLIND as its own verdict.
An unverifiable Part 2 becomes a **SKIP** counted in the summary, which is the honest C-001-equivalent for a
harness. `2` is emitted for a missing input as well as for a bad bound — both are "config" by C-001 row 2, so this
one is compatible.

## Internal behaviour

**Part 1 — LIVE bounded run (default, always).** Runs the real `pre_build_verification.sh` for
`FC_TIMER_RED_BOUND_S` seconds with `FC_TIMER_RUN_ID` pinned and a private `CAPTURE_TRIPLET_TSV_ROOT`, then asserts:

- the TSV exists **at the pinned path** `<tsv_root>/<run id>/prebuild_sections.tsv`;
- at least 1 row;
- every row's `run_id` column equals the pinned id;
- the **ordered** section codes of the TSV rows equal the **first N section banners** of *this* run's stdout;
- `rows == banners` **or** `banners - 1` — the section running when the bound expired never closed, because
  `pre_build` has no exit flush. That tolerance is **recorded, not hidden**: the off-by-one is documented as the
  bound's own artifact rather than absorbed into a looser assertion.

This is the part that catches a source regression, and specifically mutation `MD`.

**Part 2 — FULL-depth evidence (when available).** Either `FC_TIMER_RED_FULL_RUN=1` (runs the whole suite now,
~17–24 min, same pinning as Part 1) or, by default, the `FC1` member of the newest `mode=real`
`capture_fc_timer_triplet.sh` manifest — whose log and TSV are **bound by the manifest itself**: the log's
`sha256` is re-verified and every row's `run_id` must equal `<run>:<prefix>:FC1`. Asserts `rows == banners`
**exactly**, the ordered codes match, the control-needle section has a row, and the **section-time-sum is within
2% of the span**.

The 2% figure is a real threshold, not a placeholder: it is the tolerance within which summed per-section durations
are considered to account for the run's wall-clock span.

## Edge cases

- The `banners - 1` tolerance in Part 1 exists because the bound `kill`s the run mid-section. A suite that ran to
  completion would need to satisfy the exact equality, which only Part 2 asserts.
- `FC_TIMER_RED_FULL_RUN=1` is honoured **before** any archived log is considered — the pre-fix bug was that an
  existing log silently shadowed the flag.
- Part 2's "newest" manifest selection is by capture order, but its evidence is bound by content (`sha256` +
  per-row `run_id`), so a stale manifest cannot masquerade as fresh.
- The 2% time-sum tolerance is a **proportional** bound: on a very short run the absolute slack is tiny, and a
  single section that reports a rounded duration can exceed it. The recorded failure mode is a legitimate
  measurement limit, not a product defect.
- On canon-only checkouts this exits `77`, not `0`; a gate must read the `reason=` code.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_prebuild_mutations.sh` — the paired §1.1 runner proving this test's
  assertions can fail (`MD`, `MDo`).
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — produces the manifest Part 2 consumes.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the `exit 77` SKIP helper.
- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — verdict-neutrality for the same wiring.
- `device/rockchip/rk3588/tests/pre_build_verification.sh` — the script under test (consumer-side).

# test_fc_timer_golden_output_r14_regression.sh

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

T048 round-14 independent review finding `R14-I2` regression guard for `test_fc_timer_golden_output.sh`
(round-15 remediation). At 182 lines it is the second-smallest guard in the family, and it closes a finding that
had been **silently present since the beginning**: the verdict regex did not match most of the real verdict lines.

`R14-I2` (Important, **pre-existing**, surfaced by that review): `VERDICT_RE` never matched the ~640-per-real-run
`<GATE-ID>: ... OK` / `... FAIL[:]` **direct-ERRORS-increment** lines, nor the real `WARNING:` text `log_warn()`
prints — the old pattern's `WARN:` literal **never occurs in the shipped script**. So `FR-002` / `T-A01`'s "the
verdict set is IDENTICAL" claim silently excluded both shapes from the comparison. The shape of that defect is
worth naming: the regex was not wrong about the lines it saw, it was blind to ~640 lines per run and no assertion
covered the blindness.

The fix (round 15): `VERDICT_RE` now also matches the real OK/FAIL-style shape (word-bounded, `"... " + OK/FAIL`)
and `"WARNING:"`. `VERDICT_RE` is the **base verdict-line extraction regex**, used by every check in the golden
test — it is not an explain-away layer, so it is **not** part of the §11.4.250 heuristic tower round 21 removes,
and this coverage stays load-bearing and is kept.

`R14-I1`'s own finding — the "registered gate's recorded line genuinely differs" exit-code `elif` and its
`Failed:-N`-delta accounting — **was** removed with the registry-accounting cascade in round 21. This file's
`ADV1` / `ADV1-ctl` / `ADV2` / `M-I1-delta` cases tested only that mechanism and were removed in the same commit.
The header cites the removal and points at `git log -- scripts/fastcycle/tests/
test_fc_timer_golden_output_r14_regression.sh` for anyone auditing it, rather than leaving a gap unexplained.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` and `lib/golden_triplet_fixture.sh`.
- No arguments, no environment configuration.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r14_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== T048 ROUND-14 FINDINGS REGRESSION GUARD (R14-I2): ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks**. |

Family-wide deviation: the status is a count, so `2` and `3` collide with C-001's usage and self-test rows. Only
zero/non-zero carries meaning, and the printed banner is the authoritative verdict.

## Internal behaviour

- The cases build a triplet whose member logs contain the **two shapes the old regex missed**: a
  `<GATE-ID>: ... OK` line and a `... FAIL` direct-ERRORS-increment line, plus a `WARNING:` log line. The golden
  test's extraction must include them, so a genuine flip in one of those lines is caught.
- The negative polarity is the load-bearing half: a fixture where one of those lines **flips** `OK` → `FAIL` between
  members must now produce a **FAIL** from the golden test. On the pre-`R14-I2` regex the same fixture passes,
  because the flipped line was never in the extracted set — that is exactly the case this file adds.
- Extraction is proved **deterministic** by extracting twice from the same captured log and comparing byte-for-byte
  (the C-003 determinism spirit the golden test itself asserts for its own mechanism).
- The `control needle` helper requires each mutation anchor to be found exactly once, so a mutation that silently
  failed to apply cannot be read as "the mutant survived".

## Edge cases

- Adding alternations to `VERDICT_RE` widens what counts as a verdict line, which makes the comparison **stricter**
  and can surface pre-existing one-line differences that were previously invisible. A newly red golden run after
  this fix is therefore not necessarily a new defect — it may be the first honest measurement of an old one. That is
  the intended trade, and it is the reason `R14-I2` was rated Important rather than Minor.
- The `WARNING:` half of the fix only matters if `log_warn()` output is considered part of a "verdict set"; this
  file asserts the shipped behaviour, and the choice is recorded there rather than argued here.
- Whether *other* real line shapes remain unmatched is **`UNCONFIRMED:`** — `R14-I2` was itself a pre-existing
  blindness found by a review, not by an assertion, so the completeness of `VERDICT_RE` is a review obligation, not
  a proved property.
- Non-zero exit is a count; no `SKIP` counter exists.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard; `VERDICT_RE` lives there.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r10_regression.sh` — the preceding guard.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r22_regression.sh` — the next guard, which found that the
  round-21 3-rule comparison had no dedicated test at all.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh`, `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the
  harness and stand-in pre-build.
- `scripts/pre_build_verification.sh` — the shipped script whose real verdict lines `VERDICT_RE` must match.

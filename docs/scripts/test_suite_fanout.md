# mechanical/tests/test_suite_fanout.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases it asserts](#cases-it-asserts)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/mechanical/suite_fanout.sh`. Its load-bearing cases are the ones where a fan-out
**lies**: a suite that could not be measured must not be tabulated as a pass, and a baseline comparison must notice a
suite that **vanished** as well as one whose numbers moved.

11 test cases, 27 assertions.

## Prerequisites
- `bash`, `timeout`, `scripts/mechanical/tests/lib/assert.sh`.
- A writable temp area: the suite builds its own miniature suites (green, failing, unparseable, slow) and its own
  baseline TSVs.

## Usage examples
```bash
bash scripts/mechanical/tests/test_suite_fanout.sh
bash scripts/mechanical/tests/run_all.sh
```

No arguments.

## Cases it asserts
- An all-green fan-out exits `0` and **tabulates each suite**.
- The results file written by `--out` is **machine-readable** and carries the counts (four TSV columns).
- A failing suite is a **FINDING** (exit `1`), not an instrument failure.
- An unmeasurable suite **cannot run** (exit `2`) and is **never counted as a pass**.
- A timed-out suite cannot run (exit `2`) and is **not** classified as "failing".
- A baseline with nothing moved reports **no deltas**, exit `0`.
- A moved count is reported as `CHANGED` and is a finding.
- A baselined suite that was **not run** is reported `MISSING`, not silently dropped.
- A suite **absent from the baseline** is reported `NEW`.
- `--suites-from` reads a list file and **ignores `#` comments**.
- Argument validation is `CANNOT_RUN`.

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `27 passed, 0 failed` → exit `0`; any failure → exit `1` with a `Failures:`
block.

## Edge cases
- **`MISSING` is the case most implementations omit.** A baseline comparison that only walks the *current* suite list
  reports "no deltas" when a suite silently stopped being run — the cheapest way to make a comparison look clean.
  This suite asserts the `MISSING` row explicitly.
- **`NEW` and `MISSING` are different facts from `CHANGED`, and all three are exit `1`.** A caller that treats any
  delta as a regression gets the same answer for "a suite was added" as for "a suite broke"; the per-row label is what
  distinguishes them.
- **An unmeasurable suite and a timed-out suite are both exit `2`, and neither is "failing".** Merging them into the
  failing count would let a broken instrument look like a red suite, which is the opposite of the tool's purpose.
- **Fixture suites are miniature and hermetic**, so the assertions do not depend on any real project's harness or on
  wall-clock luck. The timeout case uses a deliberately slow fixture, so the suite takes a few seconds longer than the
  others.
- Counted by the §11.4.18 rubric under the guide name `test_suite_fanout`.

## Internal behaviour
1. Sources `lib/assert.sh`.
2. Per case, writes a `mktemp -d` tree with one or more tiny suites that print a chosen summary shape, plus a baseline
   TSV where the case needs one.
3. Drives the real tool with `assert_rc <expected> bash "$TOOL" --tree … --out … --baseline …` and asserts the
   verdict/delta words against `LAST_OUT`.
4. Reads the `--out` TSV back and asserts its column shape.
5. `summary` provides the exit status.

## Related scripts
- `scripts/mechanical/suite_fanout.sh` — the tool (see `docs/scripts/suite_fanout.md`).
- `scripts/mechanical/lib/mech_common.sh` — `mech_parse_summary`, `mech_strip_ansi`.
- `scripts/mechanical/tests/lib/assert.sh`, `scripts/mechanical/tests/run_all.sh`.
- `Constitution.md` §11.4.201, §11.4.274.

## Last verified
2026-12-05T09:00:00Z — `27 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh` (`test_suite_fanout.sh rc=0 27 passed 0 failed`).

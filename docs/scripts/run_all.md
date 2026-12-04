# mechanical/tests/run_all.sh
**Revision:** 1
**Last modified:** 2026-12-05T09:00:00Z

## Overview
Runs every `scripts/mechanical/tests/test_*.sh` suite, prints one line per suite, and aggregates the counts into a
combined summary **in the same shape the mechanical tools parse**. Exit `0` only when every suite reported zero
failures; exit `1` if any suite failed; exit `2` if a suite could not be measured at all.

### Shared basename — a second, unrelated `run_all.sh`
`docs/scripts/` guides are keyed by **basename**, so this page covers both `run_all.sh` files in the repository.
The second one is `scripts/anchors/tests/run_all.sh`, which is a different tool with different semantics:

| | `scripts/mechanical/tests/run_all.sh` | `scripts/anchors/tests/run_all.sh` |
|---|---|---|
| Suites matched | `test_*.sh` | `test_*.py` **and** `test_*.sh` |
| Runner | `bash <suite>` | `python3` for `.py`, `bash` for `.sh` |
| Output | one table line per suite + `ALL SUITES:` summary | `=== <name> ===` per suite + `ran N test file(s)` |
| Summary shape | parseable by `mech_parse_summary` | not parseable — a plain count line |
| Zero suites matched | (loop simply does not run; see below) | **exit 2**, `FATAL: zero test files matched — the harness is blind, this is NOT a pass` |
| Exit on failure | `1` | `1` |
| Aggregates counts | yes (`TOTAL_P`/`TOTAL_F`) | no — it only tracks pass/fail per file |

Both refuse to let a blind run look like a pass; they express it differently. The anchors side detects it as
"zero test files matched"; the mechanical side detects it through the parse step, because a suite that produced no
parseable summary is `UNMEASURED` and forces exit `2`.

## Prerequisites
- `bash`, `mktemp`, and the seven suite files beside this script.
- `scripts/mechanical/lib/mech_common.sh`, which it sources for `mech_parse_summary` and the exit vocabulary.

## Usage examples
```bash
# the whole mechanical library
bash scripts/mechanical/tests/run_all.sh

# the anchors test harness (different tool, same basename)
bash scripts/anchors/tests/run_all.sh
```

Neither takes arguments.

## Exit codes
| Code | Meaning |
|---|---|
| `0` | every suite produced a parseable summary and **zero** total failures |
| `1` | at least one suite failed (the combined summary prints `<f> failed, <p> passed`) |
| `2` | **instrument failure** — a suite produced no parseable summary, so at least one suite could not be measured |

## Edge cases
- **A suite with no parseable summary is `UNMEASURED`, not a pass.** The line reads
  `test_x.sh rc=<n> UNMEASURED (log: …)` and the run ends with
  `INSTRUMENT FAILURE: a suite produced no parseable summary`. This is the whole point of the tool: a suite that
  crashed before printing a summary must not contribute zero failures to the total.
- **Logs are written to a `mktemp -d` directory and removed on the success path only.** An `UNMEASURED` run keeps
  them and prints the directory, so the failure is diagnosable. Do not rely on the logs existing after a green run.
- **On a failing suite the runner re-prints that suite's `Failures:` block** (`sed -n '/^Failures:/,$p'`), so the
  detail appears inline without opening the log.
- **Aggregation is by summary line, not by suite exit code.** A suite that exits non-zero while printing
  `0 failed` would be tabulated from its printed counts; `rc=` is printed beside the counts precisely so the
  discrepancy is visible to a reader.
- **The `anchors` sibling treats an empty suite set as a hard failure.** If every `test_*` file were renamed, that
  harness exits `2` rather than reporting success — the `BLIND`-vs-`PASS` distinction in the smallest possible form.

## Internal behaviour
Mechanical side:
1. `source ../lib/mech_common.sh`.
2. For each `test_*.sh`: `bash <suite> > <log> 2>&1`, capturing `rc`.
3. `mech_parse_summary <log>` → `<passed> <failed>`, accumulated into totals; unparseable → `UNMEASURED=1`.
4. Print the per-suite line; on failures, print the suite's `Failures:` block.
5. `UNMEASURED` → print the log directory and `exit 2`; otherwise print `ALL SUITES: <p> passed, 0 failed` and exit
   `0`, or `ALL SUITES: <f> failed, <p> passed` and exit `1`.

Anchors side:
1. For each `test_*.py` and `test_*.sh`, print `=== <basename> ===` and run it with the matching interpreter.
2. Any non-zero suite sets `fail=1` and prints `FAIL: <basename>`.
3. `ran == 0` → `exit 2`. Otherwise print `ran N test file(s)` and `exit $fail`.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — the parser and the exit vocabulary.
- `scripts/mechanical/tests/lib/assert.sh` — the assertion helpers every mechanical suite sources.
- `scripts/mechanical/suite_fanout.sh` — a superset for arbitrary suites, with baseline deltas.
- `scripts/anchors/tests/run_all.sh` — the same-basename sibling documented above.
- `Constitution.md` §11.4.201, §11.4.273.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/mechanical/tests/run_all.sh` → exit `0`:

```text
test_anchor_census.sh            rc=0     34 passed    0 failed
test_await_condition.sh          rc=0     26 passed    0 failed
test_census_query.sh             rc=0     31 passed    0 failed
test_mech_common.sh              rc=0     17 passed    0 failed
test_mutation_harness.sh         rc=0     40 passed    0 failed
test_residue_scan.sh             rc=0     39 passed    0 failed
test_suite_fanout.sh             rc=0     27 passed    0 failed

ALL SUITES: 214 passed, 0 failed
```

`bash scripts/anchors/tests/run_all.sh` was **not** executed in this pass — **UNCONFIRMED** for the anchors side; its
contract above is read from its source.

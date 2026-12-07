# mechanical/suite_fanout.sh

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
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Runs N named test suites, tabulates exit code and pass/fail counts, and — optionally — reports only the **deltas**
against a previously written results file. It replaces the fixed recipe "run these six suites and tell me what
changed", which was being done a tool call at a time with the comparison step (the one that actually matters) done
from memory of a previous transcript.

It does **not** decide whether a delta is acceptable, whether a newly-failing suite is a regression or a corrected
expectation, or whether the baseline itself was right (§11.4.274(d)). It prints what moved. The reader decides what
it means.

## Prerequisites
- `bash`, `awk`/`sed` for summary parsing, `timeout`.
- A tree the suites live in; suite paths are relative to `--tree`.
- For `--baseline`, a file previously written by `--out` (TSV: `suite <TAB> rc <TAB> passed <TAB> failed`).

## Usage examples
```bash
# two suites, absolute-from-tree paths, write the run for a future comparison
bash scripts/mechanical/suite_fanout.sh --tree . --out /tmp/fanout.tsv \
  scripts/mechanical/tests/test_await_condition.sh \
  scripts/mechanical/tests/test_mech_common.sh

# the NEXT run: compare against the file above; only rows that moved are printed
bash scripts/mechanical/suite_fanout.sh --tree . --baseline /tmp/fanout.tsv \
  scripts/mechanical/tests/test_await_condition.sh \
  scripts/mechanical/tests/test_mech_common.sh

# a suite list carried as data, with credentials stripped from every run
bash scripts/mechanical/suite_fanout.sh --tree . --suites-from /tmp/suites.txt \
  --unset API_TOKEN --timeout 900
```

Flags: `--tree DIR`, positional `SUITE_REL...` **or** `--suites-from FILE` (one path per line, `#` comments),
`--baseline FILE`, `--out FILE`, `--timeout SECS` (default `600`, per suite), `--unset VAR`… (repeatable).

## Output
A per-suite table, then `suites=<n> failing=<n>`, then either `no deltas` or only the rows whose numbers moved.
The full table is always written to `--out` when given, so nothing is lost by the delta filter.

Measured example (2026-12-05):
```text
SUITE                                                         RC  PASSED  FAILED
scripts/mechanical/tests/test_await_condition.sh               0      26       0
scripts/mechanical/tests/test_mech_common.sh                   0      17       0

suites=2 failing=0
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | every suite ran and — with a baseline — nothing moved; without one, every suite reported zero failures |
| `1` | a finding: a suite failed, a count moved against the baseline, or a baselined suite was **not run** |
| `2` | **could not run** — no suites given, tree missing, a suite file missing, a suite timed out, or a suite's output could not be parsed |

An unparseable or timed-out suite is an instrument failure and is **never** counted as a pass.

## Edge cases
- **A suite that could not be measured must not be tabulated as a pass.** That is the load-bearing case: a suite
  whose summary cannot be parsed is exit `2` for the whole fan-out, not a zero.
- **A suite that vanished from the run is a finding.** Comparing against a baseline notices a baselined suite that
  was **not run** exactly as it notices one whose numbers moved — a silently dropped suite is otherwise the easiest
  way to make a comparison look clean.
- **The summary field order flips between success and failure** (`58 passed, 0 failed` vs `3 failed, 55 passed`).
  Counts are located by their own label, never by position; `lib/mech_common.sh` owns that parse.
- **Suite paths are relative to `--tree`, not to the caller's cwd.** Running with `--tree .` and a path that starts
  with `scripts/` is the natural form; running with `--tree scripts/mechanical` means `tests/test_…sh`.
- **Timeouts are per suite, not for the whole fan-out.** `--timeout 900` on six suites permits up to 90 minutes
  wall-clock in the worst case.
- **`--unset` is applied to every suite run**, which is the supported way to keep a suite away from a live service.

## Internal behaviour
1. Resolves the suite list from positional arguments or `--suites-from`.
2. For each suite: `bash <tree>/<suite>` under `timeout`, capturing the log.
3. Strips ANSI and parses `<passed> <failed>` with the order-independent parser.
4. Accumulates `rc`, `passed`, `failed` per suite and writes the TSV to `--out` when given.
5. When `--baseline` is given, diffs the two tables by suite name across all four columns; any difference — a
   changed count, a changed rc, an added suite, or a suite present in the baseline but absent now — is a delta and
   therefore exit `1`.
6. Prints `suites=`/`failing=` and the delta rows. It renders no verdict about acceptability.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — `mech_strip_ansi`, `mech_parse_summary`, the exit vocabulary.
- `scripts/mechanical/mutation_harness.sh` — one suite under one edit; this tool is many suites, no edit.
- `scripts/mechanical/tests/test_suite_fanout.sh` — 27 assertions.
- `scripts/mechanical/tests/run_all.sh` — the aggregate runner for the mechanical library itself.
- `Constitution.md` §11.4.201, §11.4.274 — the anchors.

## Last verified
2026-12-05T09:00:00Z — run live with two suites: exit `0`, table as shown above, `suites=2 failing=0`, and
`/tmp/fanout.tsv` written with the documented four columns. `test_suite_fanout.sh` → `27 passed 0 failed`.

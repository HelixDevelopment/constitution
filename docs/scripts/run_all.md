# `run_all.sh` — the test harnesses (three scripts, one name)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [`scripts/anchors/tests/run_all.sh`](#scriptsanchorstestsrun_allsh)
- [`scripts/fastcycle/tests/run_all.sh`](#scriptsfastcycletestsrun_allsh)
- [`scripts/mechanical/tests/run_all.sh`](#scriptsmechanicaltestsrun_allsh)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

Three different harnesses carry this basename, and the §11.4.18 ratchet matches a script to its guide by
**basename**, so this one guide is credited with all three. It documents all three rather than pretending to
cover one:

| Script | Suite it runs | Zero-match behaviour |
| --- | --- | --- |
| `scripts/anchors/tests/run_all.sh` | the anchors suite (`test_*.py` and `test_*.sh`) | exit `2` |
| `scripts/fastcycle/tests/run_all.sh` | the fastcycle suite (`test_*.sh`) | exit `1` |
| `scripts/mechanical/tests/run_all.sh` | the mechanical-tools suites (`test_*.sh`) | exit `2` |

All three exist because a suite of standalone scripts needs something to iterate it, and all three refuse to
treat an empty match as a pass. They differ in the details below, which is why one guide describing "the
harness" would be wrong.

## `scripts/anchors/tests/run_all.sh`

```
bash scripts/anchors/tests/run_all.sh      # no arguments, no options
```

Runs every `test_*.py` (under `python3`) and `test_*.sh` (under `bash`) beside it, from any cwd — each test
resolves the canon from its own location through `_paths.py`. Prints a `=== <name> ===` banner per file, a
`FAIL: <name>` line per failure, then `ran N test file(s)`.

**Exit:** `0` all passed; `1` at least one failed; `2` **zero** test files matched. `set -uo pipefail` is
deliberate — the harness keeps going after a failure so one red file does not hide the rest, while still
taking a non-zero status seriously.

## `scripts/fastcycle/tests/run_all.sh`

```
sh scripts/fastcycle/tests/run_all.sh [tests_dir]     # default: this script's directory
```

POSIX `sh`, one optional positional argument. It is by far the most careful of the three:

- Each test runs under the interpreter its own shebang names (`bash` / `sh`, default `sh`), under
  `timeout -k` with a per-test bound.
- `FASTCYCLE_TEST_TIMEOUT` (default 240) sets the default bound and must be a positive integer of at most six
  digits — GNU `timeout 0` DISABLES the bound, so a bad value exits `2` rather than running unbounded.
- A test file may carry ONE header line `# fastcycle-timeout-s: N` in its first 10 lines to override its own
  bound. A line that starts `#` + optional spaces + `fastcycle-timeout-s` but does not match that exact shape,
  or a second such line, is MALFORMED: the harness names the file and exits `2` BEFORE running anything,
  because a bound that silently fails to apply would read as a load-dependent false failure.
- A HUP/INT/TERM to the runner sends TERM to the running test's `timeout` (which forwards to the test's whole
  group and KILLs after 2 s), waits up to 3 s, then KILLs the group and exits `2`. It works even when the
  signal lands between the fork of the test and the shell recording its pid, and no group id ≤ 1 is ever
  signalled (§11.4.263).
- Recursion is capped by `FASTCYCLE_RUN_ALL_DEPTH` (max 2), because a test in this suite invokes the harness
  again with temporary directories.

**Exit:** `0` all passed; `1` any failure or zero tests matched (refusing to pass vacuously); `77` no failure
but at least one member exited `77` — an honest SKIP, printed as `SKIP` and counted on its own line, neither a
PASS nor a FAIL (§11.4.3 / §11.4.69); `2` a usage or config error, or a signal received while running.

## `scripts/mechanical/tests/run_all.sh`

```
bash scripts/mechanical/tests/run_all.sh     # no arguments, no options
```

Runs each `test_*.sh` beside it, capturing its log, and AGGREGATES the per-suite counts through
`mech_parse_summary` from `../lib/mech_common.sh` — this harness reports totals, not just a per-file verdict.
Prints one line per suite (`rc=… <p> passed <f> failed`) and the failing tail of any suite with failures.

**Exit:** `0` every suite reported zero failures; `1` at least one suite failed; `2` a suite produced no
parseable summary at all. That third case is the important one: `UNMEASURED` means the instrument could not
read the result, and it prints `INSTRUMENT FAILURE` with the log directory instead of counting the suite as
clean.

## BLIND vs PASS

This is the whole point of all three, and each expresses it differently: anchors exits `2` on an empty glob
(the harness itself is blind); fastcycle exits `1` on an empty glob and reserves `77` for a member's honest
SKIP so a skip is never silently counted as a pass; mechanical exits `2` when a suite's summary cannot be
parsed, so an unreadable result is never read as success. None of the three can report a clean run while
blind.

## Related documents

`docs/scripts/_paths.md`, `docs/scripts/check_deps.md`, `docs/scripts/test_anchor_lib.md`,
`docs/scripts/test_cwd_independence.md`, `Constitution.md` §11.4.201(6), §11.4.263, §11.4.3, §11.4.69.

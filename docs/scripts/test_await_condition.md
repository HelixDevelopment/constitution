# mechanical/tests/test_await_condition.sh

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
The test suite for `scripts/mechanical/await_condition.sh`. Its organising principle is stated in its own header:
the one property worth testing hardest is that a **TIMEOUT can never be read as success** — it has its own exit code
(`3`), its own outcome word, and a test that asserts both. Everything else about a poll loop is uninteresting; that
part is where waiting silently becomes "it finished".

11 test cases, 26 assertions.

## Prerequisites
- `bash`, `sleep`, `scripts/mechanical/tests/lib/assert.sh`.
- The suite spawns short-lived real processes (it does not stub `--pid-gone`), so it needs a working process table and
  takes a few seconds of wall-clock for the cases that genuinely wait.

## Usage examples
```bash
bash scripts/mechanical/tests/test_await_condition.sh        # 26 assertions
bash scripts/mechanical/tests/run_all.sh                     # the whole library
bash scripts/mechanical/suite_fanout.sh --tree . \
  scripts/mechanical/tests/test_await_condition.sh           # with a baseline delta
```

No arguments, no environment configuration.

## Cases it asserts
- A condition that already holds is `SATISFIED`, exit `0`.
- A condition that never holds is `TIMEOUT` with its **own** exit code (`3`) — asserted not to be `0` and not to be
  `1`.
- A condition that becomes true **during** the wait is `SATISFIED` (the re-evaluation-after-the-ceiling path).
- `--pid-gone` observes a process ending, and never signals it.
- `--pid-gone` on a live long process **times out** rather than claiming success.
- `--log-contains` matches a pattern in a growing log, and `TIMEOUT`s when the line never arrives.
- `--log-contains` on a **missing file** waits, then `TIMEOUT`s — it neither crashes nor passes.
- `--timeout 0` evaluates once without waiting.
- The outcome line reports elapsed time and poll count.
- Argument validation is `CANNOT_RUN` (exit `2`), **distinct** from `TIMEOUT` (exit `3`).

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `summary`:
`26 passed, 0 failed` → exit `0`; any failure → `N failed, M passed`, exit `1`, plus a `Failures:` block.

## Edge cases
- **The missing-log-file case is the one most likely to surprise a reader of the tool's docs.** The suite asserts the
  tool waits and then `TIMEOUT`s rather than refusing immediately, so a caller relying on "missing log = instant exit
  2" would be wrong about *this* path. Read the assertion list, not an assumption.
- **The `--pid-gone` cases use real processes.** Do not run this suite inside an environment without a usable process
  table (a severely restricted container), where every PID is invisible and "gone" is trivially true.
- **`TIMEOUT` at exit `3` is asserted as a code, not as text**, so the assertion survives output-wording changes;
  the outcome-word assertion is a separate, additional check.
- Counted by the §11.4.18 ratchet under the guide name `test_await_condition`.

## Internal behaviour
1. Sources `lib/assert.sh`; `HERE` from `BASH_SOURCE`.
2. Each case opens with `it "<name>"`, drives the real tool via `assert_rc <expected-code> bash …`, and asserts the
   outcome word against `LAST_OUT`.
3. Ends with `summary`, whose exit status is the suite's.

## Related scripts
- `scripts/mechanical/await_condition.sh` — the tool (see `docs/scripts/await_condition.md`).
- `scripts/mechanical/lib/mech_common.sh` — `MECH_EXIT_TIMEOUT=3`.
- `scripts/mechanical/tests/lib/assert.sh`, `scripts/mechanical/tests/run_all.sh`.
- `Constitution.md` §11.4.201, §11.4.232(C).

## Last verified
2026-12-05T09:00:00Z — `26 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh` (`test_await_condition.sh rc=0 26 passed 0 failed`).

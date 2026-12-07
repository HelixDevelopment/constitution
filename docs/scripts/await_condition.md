# mechanical/await_condition.sh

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
Waits until a condition holds, with a hard ceiling, and reports **which** outcome the wait ended on. Three condition
kinds are supported: a shell command, a PID that must be gone, and a log file that must match a pattern.

The one property that matters: **a timeout must not be able to read as success.** A wait that exits `0` both when
the condition held and when the clock ran out turns "the build never finished" into "the build finished" — silently,
at exactly the moment a human stops watching. So satisfaction and expiry have different exit codes (`0` vs `3`) and
different printed outcome words, and neither is inferred: the condition is re-evaluated one final time after the
ceiling before `TIMEOUT` is declared.

## Prerequisites
- `bash`, `grep` (for `--log-contains`).
- `--pid-gone PID` observes a PID; it never signals anything. A PID you did not launch may not be yours
  (§11.4.174), so the tool is read-only by construction.

## Usage examples
```bash
# wait for a build process to disappear, at most 10 minutes
bash scripts/mechanical/await_condition.sh --pid-gone 48213 --timeout 600 --label build

# wait for a log's terminal line
bash scripts/mechanical/await_condition.sh \
  --log-contains /tmp/pre-build.log --pattern '^RESULT: (PASS|FAIL)' --timeout 1800

# a command condition, evaluated once (no waiting at all)
bash scripts/mechanical/await_condition.sh --until 'test -f /tmp/ready' --timeout 0 --quiet
```

Flags: `--until 'SHELL COMMAND'` (evaluated with `bash -c`; exit 0 means satisfied), `--pid-gone PID...`,
`--log-contains FILE` + `--pattern ERE`, `--timeout SECS` (default `300`; **`0` means evaluate once and do not
wait**), `--interval SECS` (default `5`), `--label NAME` (default `condition`), `--quiet`.

Exactly one condition kind may be given. Giving none, or two conflicting ones, is exit `2`.

## Output
Exactly one outcome line on stdout:

```text
AWAIT <label>: SATISFIED after <n>s (polls=<k>)
AWAIT <label>: TIMEOUT after <n>s (polls=<k>) — condition never held
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `SATISFIED` — the condition held |
| `3` | `TIMEOUT` — the ceiling expired with the condition still false |
| `2` | **could not run** — no condition given, conflicting conditions, non-integer/timeout values, or a `--log-contains` file that does not exist and therefore cannot be waited on |

`3` is reserved for expiry precisely so it can never be mistaken for `0` (success) or `1` (a substantive finding).

## Edge cases
- **`--timeout 0` is the "do not wait" mode**, not "wait forever". Measured 2026-12-05:
  `--until 'true' --timeout 0 --quiet` → exit `0`, `AWAIT condition: SATISFIED after 0s (polls=1)`;
  `--until 'false' --timeout 0 --quiet` → exit `3`,
  `AWAIT condition: TIMEOUT after 0s (polls=1) — condition never held`.
- **`--log-contains` on a file that does not yet exist is exit 2**, not a wait. The tool will not poll for a file
  it was told to read: create the log first (a `</dev/null >log` touch), then wait on it.
- **A satisfied condition says nothing about success.** The tool reports that the process *exited*, not that it
  exited well; that a log line *appeared*, not that it says what you hoped. Reading success out of `SATISFIED` is
  the §11.4.274(d) boundary violation this tool refuses to commit.
- **`--pid-gone` on a PID that was never running** reports `SATISFIED` immediately — the condition ("not
  running") is true. If you need "was running and then went away", assert the running state yourself first.

## Internal behaviour
- The condition is evaluated once before the first sleep (so `--timeout 0` is exactly one poll).
- Each poll sleeps `--interval`; elapsed time is measured against `--timeout`; `--quiet` suppresses the per-poll
  progress line but never the final outcome line.
- After the ceiling, the condition is re-evaluated a final time. Only if that final evaluation is still false is
  `TIMEOUT` declared — closing the race where the condition becomes true in the last interval.
- `polls=<k>` is reported so a reader can tell a fast condition from one that squeaked in at the ceiling.
- It renders no verdict about the waited-for thing (§11.4.274(d)); it reports the condition's truth value.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — `MECH_EXIT_TIMEOUT=3` and the shared vocabulary.
- `scripts/mechanical/tests/test_await_condition.sh` — 26 assertions; the timeout-is-not-success case is tested
  hardest.
- `scripts/mechanical/README.md` § "await_condition.sh".
- `Constitution.md` §11.4.201, §11.4.232(C), §11.4.274 — the anchors.

## Last verified
2026-12-05T09:00:00Z — both directions run live:
`--until 'true' --timeout 0 --quiet` → exit `0` with `SATISFIED`; `--until 'false' --timeout 0 --quiet` → exit `3`
with `TIMEOUT`. `bash scripts/mechanical/tests/run_all.sh` reports
`test_await_condition.sh rc=0 26 passed 0 failed`.

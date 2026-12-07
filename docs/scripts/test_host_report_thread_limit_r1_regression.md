# test_host_report_thread_limit_r1_regression.sh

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

CON-147 review finding **F2-1** regression guard for `_read_ulimit_threads()` in
`scripts/fastcycle/host/host_report.py` — the read that `probe_thread_headroom()` and
`host_report.py limits` depend on.

The defect it pins: the soft `RLIMIT_NPROC` was read with `sh -c "ulimit -u"` **only**. On a host whose
`/bin/sh` is `dash`, `ulimit -u` does not exist, so the thread headroom was **always reported
"unmeasured"** — a permanently degraded budget on exactly the hosts that use dash. The fix reads the
kernel's own record, `/proc/self/limits`, the same way `lib/host_guard.sh` already did, with
`sh -c "ulimit -u"` demoted to a fallback.

## Prerequisites

- `sh` (the suite runs under `/bin/sh`; `bash` also works).
- `python3`.
- The REAL `host_report.py`, imported by path.
- Nothing else — the header states `Inputs: none. Uses a temp dir; never this project's repo state.`

## Usage examples

```bash
sh scripts/fastcycle/tests/test_host_report_thread_limit_r1_regression.sh
bash scripts/fastcycle/tests/test_host_report_thread_limit_r1_regression.sh
```

Exit status is documented in the script's own `Usage:` line: **exit 0 when every check passes, 1
otherwise**, with the summary as the last line.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every fixture axis and every mutant kill held — `=== host_report thread limit regression guard (CON-147 F2-1): pass=N fail=0 ===`. |
| `1` | `mktemp` failed, or any check or mutant failed. |

No `2`/`3`/`4`. Note the deliberate exit `2` inside the shim: the PATH `sh` shim that impersonates dash
prints `sh: 1: ulimit: Illegal option -u` on stderr and exits **`2`** — that `2` is the *fixture's*, not a
verdict code, and a reader grepping for `exit 2` in this file should not read it as the suite's own
contract.

## Internal behaviour

- A PATH shim `sh` that rejects `ulimit -u` exactly the way dash does makes the dash case reproducible on
  every host; real dash is also exercised when it is installed.
- `FC_GUARD_PROC_LIMITS` fixtures pin soft ≠ hard values so the "which column" axis is decidable.
- The fixture axes are enumerated in the header, and the reason matters (CON-147 review round 2, finding
  R2-F2-A — *a fixture on which a partial implementation gives the same answer as the correct one proves
  nothing*):

| Axis | Values exercised |
| --- | --- |
| Whose limits | this process (lowered with `setrlimit` to a value pid 1 does not have) vs pid 1 |
| Which column | soft `4242` / hard `99999` |
| Which source wins | the file before `ulimit -u`; `FC_GUARD_ULIMIT_U` before both |
| Degenerate files | missing, unreadable, no `Max processes` line, `unlimited` |

- Paired mutations are applied to a **copy** of the tool, each required to fail at least the functional
  check named for it: `RVH9_unlimited_as_zero`, `RVH10_bash_explicit` (swapping `sh` for `bash`, which
  would hide the dash case), `RVH11_space_only_sep`.

## Edge cases

- **A recorded EQUIVALENT mutant, not a survivor.** `RVH12` (`return out.strip() if out else None`,
  ignoring the exit status) is explicitly documented as *equivalent*, not a survivor to kill: when
  `ulimit -u` fails under dash its message goes to stderr and stdout is empty, so the result is `None`
  either way. This is the kind of honesty a mutant list usually lacks — do not "fix" it into a kill.
- **`setrlimit` in the test process.** The "this process" fixture lowers the running process's own limit,
  so the assertion compares against pid 1 rather than against a constant; a host whose pid 1 shares the
  same value would weaken that axis.
- **Unmeasured is a value, not an error.** Several fixtures expect `unmeasured` and must not raise; a
  `TypeError` from a missing guard is exactly what the sibling r2 suite catches.
- **Not covered.** The `per_job` arithmetic downstream of the read — see
  `test_host_report_probe_thread_headroom_r2_regression.sh`.

## Related scripts

- `docs/scripts/host_report.md` — the tool and `_read_ulimit_threads()`.
- `docs/scripts/test_host_report_probe_thread_headroom_r2_regression.md` — CON-161, the *arithmetic* half;
  each covers the other's blind spot.
- `docs/scripts/host_guard.md` — the same `/proc/self/limits` read this fix aligned with.
- `docs/scripts/test_host_limits_red.md` — end-to-end `limits` assertions.

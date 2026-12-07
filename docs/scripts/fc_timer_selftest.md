# fc_timer_selftest.sh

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

`fc_timer_selftest.sh` is the standalone self-test for `timing/fc_timer.sh` (spec 004-fast-dev-cycles,
plan.md T-A01/T-A02, tasks.md T028). It proves the library's **own** behaviour in isolation — independent of
whether `pre_build_verification.sh` or `commit_all.sh` have been wired to it yet, which are separate later
tasks (T029/T030). Nothing here is mocked or hand-simulated: every assertion runs real `fc_timer.sh` code,
either sourced in-process or through a real `bash -c` / `bash <file>` subprocess.

The header states an explicit producer≠verifier boundary (§11.4.240): this is the **implementer's own**
self-test for the library it ships alongside. It is *not* a substitute for the separately authored,
read-only RED tests `test_fc_timer_prebuild_red.sh` and `test_fc_timer_golden_output.sh`.

## Prerequisites

- `bash` (`set -u` only; strict `set -euo pipefail` compatibility is itself one of the tested scenarios).
- `fc_timer.sh` beside this file, resolvable as `$HERE/fc_timer.sh`, or overridable via
  `FC_TIMER_SELFTEST_LIB` (the hook the mutation runner uses to point it at a mutant copy).
- `mktemp -d`. `shellcheck` is optional and only exercised if genuinely present on `PATH`.

## Usage examples

```bash
bash scripts/fastcycle/timing/fc_timer_selftest.sh
```

```bash
# run this same self-test against a mutated copy of the library (used by the mutation runner)
FC_TIMER_SELFTEST_LIB=/tmp/mutant/fc_timer.sh bash scripts/fastcycle/timing/fc_timer_selftest.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion passed (printed as `PASS[n]`). |
| `1` | At least one `FAIL[n]` was recorded. `SKIP[n]` lines do **not** cause `1`. |
| `2` | `fc_timer.sh` was not found — the self-test could not even be attempted. |
| `130` / `143` | Killed by `SIGINT` / `SIGTERM`: the trap cleans up, resets its own trap, then re-raises the signal so the process genuinely **dies by the signal** rather than exiting an `exit 128+N` look-alike (round-5 F-F class). |

Codes `3` and `4` are not emitted, so this suite is narrower than the C-001 table; a caller cannot
distinguish "BLIND" from "failed" here.

## Internal behaviour

- **Group 0 is a control needle.** Before trusting any assertion, it proves the instrument itself (the
  sourcing plus subprocess scripting mechanism) works, starting with `bash -n` parse cleanliness of the
  library.
- **Group 1 runs in-process** by sourcing `fc_timer.sh` under `set -u`; **Group 1b** (T048 round-1
  R1-I1/R1-I5/R1-m4) runs the checks added for that restart round.
- **Group 2 spawns real, isolated subprocesses** because some scenarios need their own process: `FC_TIMING`
  toggling, strict `set -euo pipefail` compatibility, direct-execution refusal, and missing-`FC_TIMER_TSV`
  fail-closed behaviour.
- **Expected root is derived independently of the library** — `git -C "$CANON" rev-parse
  --show-superproject-working-tree` first, then `--show-toplevel`, then `$CANON`. An expectation computed by
  the code under test proves nothing (§11.4.240). `CON-583`: the pre-fix arithmetic resolved four levels up
  to the *parent* of the repository (measured on this host as `/home/milosvasic/Projects`, not a git
  repository), so the library's default root was not a checkout at all and the fingerprint degraded to
  `UNKNOWN`.
- Counters `N`, `FAIL` and `SKIPPED` are reported through `chk` / `skip` helpers so a skip is visible
  rather than silently green.

## Edge cases

- **`SKIP[n]` is not a pass.** A run can exit `0` while reporting skips; the count is in the output but not
  in the exit status, so a caller that only reads the exit code cannot tell a fully-exercised run from a
  partly-skipped one.
- **`shellcheck` absent** means Group 3 does not run; the suite does not fail for a missing optional tool.
- **The vendored-canon shape is covered:** when the canon is a submodule or copy inside another work tree,
  the expected root is the superproject, otherwise the canon itself.
- **UNCONFIRMED:** the self-test does not assert anything about a consuming project's wiring of the timer;
  that absence is deliberate (T029/T030) and is the reason this file cannot be used as a wiring gate.

## Related scripts

- `fc_timer_selftest_mutations.sh` — the paired §1.1 mutation runner that proves this self-test catches real
  defects; the two are one mechanism seen from both sides.
- `fc_timer.sh` — the library under test.
- `test_fc_timer_prebuild_red.sh`, `test_fc_timer_golden_output.sh` — the separate, read-only RED tests this
  file does not replace.

# test_tmp_run_dir.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [API surface](#api-surface)
  - [Suites](#suites)
  - [Exit codes](#exit-codes)
  - [Output](#output)
- [Sharp edges — these look like bugs and are not](#sharp-edges-these-look-like-bugs-and-are-not)
  - [Known gap (reported, not worked around)](#known-gap-reported-not-worked-around)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a test harness. It is executed, never `source`d.** Mode `rw-rw-r--`.

`scripts/lib/test_tmp_run_dir.sh` is the test suite for `scripts/lib/tmp_run_dir.sh`, the helper that
gives a run its own scratch directory under `TMPDIR` and guarantees that directory is removed whatever
way the run ends — normal exit, `SIGTERM`, `SIGINT`, `SIGHUP`, or a failure.

That guarantee is what makes it worth a suite this size. A leaked run directory fills the wrong disk
(§12.9), and a helper that traps a signal but does not re-raise it turns a clean `SIGTERM` shutdown
into a process that reports success. This suite covers both halves, and then pairs every fix with a
**mutation** that must be caught.

Every case runs a **real child `bash`** that sources the helper under a sandbox `TMPDIR` created here
with `mktemp -d` and removed with a guarded `safe_rm_rf` at the end. No doubles, no fakes.

## Prerequisites

- `bash` >= 4, `python3`, `mktemp`, `find`, `safe_rm_rf` (sourced from `scripts/lib/safe_rm.sh`
  next to this file, used for the suite's own cleanup).
- `scripts/lib/tmp_run_dir.sh` next to this file, or another copy via
  `TMP_RUN_DIR_LIB_UNDER_TEST`.
- The machine must be able to deliver real signals to real child processes (a normal host is fine).

## Usage examples

```bash
# full suite — 77 assertions, ~5m42s. This is the slow one.
bash scripts/lib/test_tmp_run_dir.sh
# → "RESULT: test_tmp_run_dir pass=77 fail=0", exit 0

# fast subset while iterating (8 assertions, ~31s)
TMP_RUN_DIR_TEST_ONLY=basic bash scripts/lib/test_tmp_run_dir.sh

# RED proof: run the behaviour suites against another copy of the library
TMP_RUN_DIR_LIB_UNDER_TEST=/path/to/other/tmp_run_dir.sh bash scripts/lib/test_tmp_run_dir.sh

# restrict the S suite to two groups
TMP_RUN_DIR_TEST_ONLY=S TMP_RUN_DIR_S_GROUPS="S3 S5" bash scripts/lib/test_tmp_run_dir.sh

# what a gate does — use the exit status
bash scripts/lib/test_tmp_run_dir.sh >/dev/null 2>&1; echo "rc=$?"    # → rc=0
```

## API surface

This tool takes **no positional arguments**. Its behaviour is controlled entirely by environment
variables.

| Variable | Values | Meaning |
| --- | --- | --- |
| `TMP_RUN_DIR_LIB_UNDER_TEST` | path | Run the behaviour suites against another copy of the library instead of the one next to this script. This is the RED-proof knob: point it at a broken copy and the suite must FAIL. |
| `TMP_RUN_DIR_TEST_ONLY` | comma list of `basic`, `F1`, `N`, `S`, `mut`, `mutS` | Run only those parts. Empty/unset means all. |
| `TMP_RUN_DIR_S_GROUPS` | space-separated group names, e.g. `"S3 S5"`, or `all` | Restrict the `S` suite to those groups. Default `all`. |

### Suites

| Part | Covers |
| --- | --- |
| `basic` | Normal exit leaves nothing; `SIGTERM`/`SIGINT`/`SIGHUP` remove the run dir and exit 143/130/129; `SIGKILL` leaves exactly ONE directory (the documented limit); `TMPDIR` is restored after cleanup; init is idempotent; a control needle proves the same body *without* the helper really does leak. |
| `F1` | The signal handler must clean up **and then re-raise** the signal — never swallow it. |
| `N` | The remaining naming/normalisation cases. |
| `S` | The numbered behaviour groups (`S1`…`S7`), run per group so `TMP_RUN_DIR_S_GROUPS` can select. |
| `mut` | Paired mutations of the non-`S` fixes: each fix, disabled in a scratch copy of the library, MUST be caught. |
| `mutS` | Paired mutations of the `S` fixes, likewise. |

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every assertion passed (`fail=0`). |
| 1 | At least one assertion failed. |

### Output

`PASS <name>` / `FAIL <name>` per assertion, then
`RESULT: test_tmp_run_dir pass=<n> fail=<n>`. Mutation failures read
`PASS mutation <name> is caught: the mutated copy tripped <n> assertion(s) (want >= <k>)` — for a
mutation "the suite fails" is the success condition, and the line avoids the word fail so the full-suite
judge (`scripts/full_suite/run_full_suite.py`) does not read it as a failing counter.

## Sharp edges — these look like bugs and are not

- **This suite sends REAL signals to REAL processes.** It `kill -TERM`s, `-INT`s and `-HUP`s its own
  children and asserts the exit status (`143`, `130`, `129`). Running it under a supervisor that
  intercepts or masks those signals will produce failures that are the environment's, not the
  library's.
- **`SIGINT` needs a `python3` dance, and that is not incidental.** A background job of a
  *non-interactive* `bash` starts with `SIGINT` **ignored**, and an ignored signal cannot be trapped.
  So the suite re-execs the child through `python3` with `signal.SIGINT` set to `SIG_DFL` before
  `execvp`-ing `bash`. Without that, the `SIGINT` case would "pass" while testing nothing — the
  handler would never run.
- **`SIGKILL` leaving one directory is the documented limit, not a bug.** `SIGKILL` cannot be trapped,
  so exactly one directory survives. The assertion is that it is **one**, not one per `mktemp`: nested
  `$(...)` subshells must not each leave their own.
- **A control needle is a first-class case here.** Case 6 runs the *same body* **without** the helper
  and asserts the directories really are left behind. Without it, "nothing was left" could mean the
  helper worked or that the test never created anything (§11.4.273).
- **The suite is SLOW — about 5m42s for the full run.** It is deliberately real-invocation and
  signal-timing based, so there are waits everywhere. Use `TMP_RUN_DIR_TEST_ONLY=basic` (31s) while
  iterating and reserve the full run for a gate. Putting the full suite in a tight loop will dominate
  a cycle's wall-clock.
- **Sub-second polling loops are timing-sensitive.** The cases wait up to ~5s for a `ready` marker
  file before signalling. On a heavily loaded host a case can fail for timing reasons; re-run before
  concluding the library regressed.

### Known gap (reported, not worked around)

- **No in-source documentation block.** §11.4.18 requires the
  `Purpose / Usage / Inputs / Outputs / Side-effects / Dependencies / Cross-references` banner set.
  This file's header states the environment knobs and the sandbox rule, but not the mandated field
  banners, so `CM-SCRIPT-DOCS-RATCHET` counts it in `missing_insource`.

## Internal behaviour

- **Mutations are applied to a scratch COPY of the library, never to the tree.** `mutpy` writes a
  patched copy into a temp directory, runs only the named suite group against it via
  `TMP_RUN_DIR_LIB_UNDER_TEST`, and asserts the group reports **at least one** failure. A mutant that
  survives proves the corresponding suite is decorative, so the expected-failure count is a hard
  assertion rather than a printed note.
- **A mutation is described as a `sed`-style substitution pair** (old text → new text) against the
  library source, so the mutation and the assertion that catches it live on the same line. That is
  why the mutation cases read as one dense line each — it keeps the cause and the detection together.
- **`s_suite` returns the FAIL count as its exit status**, which is how `mutpy` decides whether a
  mutant was caught. The `S` suite groups exist specifically so a mutation can target a single group
  instead of the whole suite, keeping the mutation pass to seconds per mutant.
- **Each case gets its own sandbox subdirectory** (`fresh` → `mktemp -d "$SB/case.XXXXXX"`), and
  `left` counts entries at depth 1. That is how "nothing left behind" is measured — a count on the
  case's own directory, not a global search.
- **The suite's own cleanup is `safe_rm_rf`, guarded** (`. "${SB:?}"`), so a bug in this suite cannot
  become the incident `safe_rm.sh` exists to prevent.

## Related scripts

- `scripts/lib/tmp_run_dir.sh` — the library under test (`tmp_run_dir_init`).
- `scripts/lib/safe_rm.sh` — the suite's own guarded cleanup.
- `scripts/lib/test_safe_rm.sh` — the sibling suite for `safe_rm.sh`.
- `scripts/lib/test_user_bus_env.sh` — the other lib-under-test-by-argument sibling.
- Gate: `CM-SCRIPT-DOCS-RATCHET` polices the documentation debt on this file.

## Last verified

2026-12-05 — on `fc992286`:

- `bash scripts/lib/test_tmp_run_dir.sh` → `RESULT: test_tmp_run_dir pass=77 fail=0`, exit **0**,
  5m42s.
- `TMP_RUN_DIR_TEST_ONLY=basic bash scripts/lib/test_tmp_run_dir.sh` → `pass=8 fail=0`, exit **0**,
  31s.
- The `mutS` mutations `S5-silent-failed-reraise`, `S6-relative-tmpdir-not-normalised`,
  `S6-restore-caller-TMPDIR-before-removal` and `S7-no-double-source-guard` each reported
  `is caught: <n> assertion(s) fail`, with `n >= 1`.

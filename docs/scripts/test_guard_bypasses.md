# test_guard_bypasses — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:21:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Case classes](#case-classes)
- [How the performance cases are bounded](#how-the-performance-cases-are-bounded)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Three decisions a future editor must not undo (CON-674)](#three-decisions-a-future-editor-must-not-undo-con-674)
- [How the cleanup was proven behaviour-preserving](#how-the-cleanup-was-proven-behaviour-preserving)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_bypasses.py` (1860 lines).
Tests under test: [`guard-destructive-paths`](guard-destructive-paths.md).

## Overview

The review-round bypass suite for the §11.4.287 destructive-path guard. Its cases come from the
independent review findings (B1, B2, I1-I4, M2, M7) and from every later round's measured bypasses.

Two construction rules in the docstring are load-bearing (lines 4-8):

- **Test data is built in Python** and fed to the guard on stdin as JSON: no shell, no heredoc,
  nothing in the file can execute a payload. A shell-quoted payload is itself a command, and a
  mis-quoted one can run.
- **Trigger tokens are assembled from fragments** so this file's own text is inert if a hook ever
  scans it.

The file also opens by clearing the caller's repository-locating git variables (`GIT_DIR`,
`GIT_WORK_TREE`, …) so the suite is git-env-hermetic; `scripts/validation/git_env_class_census.py`
checks that same list.

## Prerequisites

- `python3`; the guard as a sibling file.
- The guard's own test-only switches must be **off** to prove real behaviour; a suite that turns a
  rule off and then asserts the rule cannot fire proves nothing (the removed `GUARD_R7_UV_OFF`
  survey switch is the recorded lesson).

## Usage

```sh
python3 scripts/hooks/test_guard_bypasses.py
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched its documented expectation |
| `1` | at least one case disagreed |

## Case classes

- **Each review-round class** — escapes in the command word or target, the analysis-budget rule,
  `git clean`, `dd`, raw block devices, arithmetic text that is not code, quotes nested inside
  `${…}`, payload `cwd`, word splitting, environment prefixes, `OLDPWD`, `~-`, symlink cases.
- **The still-succeeding bypasses.** Some cases assert the bypass *continues to work* (a helper
  script the text scan cannot follow). That is the coverage claim, measured: deleting such a case
  would convert a stated limit into an implied guarantee, which is the bluff the honest-boundary
  section forbids.
- **Reviewer mutants** — the round-N reviewer's mutations are recorded as killed or equivalent, so
  the suite carries its own proof that the guard is not decoration.

## How the performance cases are bounded

The `perf:` cases (a 1000-heredoc line, 8000 chained function definitions, 200 KB payloads, a
20000-deep nested substitution, and the budget-exhausted variants) exist to catch a complexity
regression in the guard, not to benchmark the host. Since CON-668 (CON-661 D16) `timed_check` asserts the
**CHILD CPU time** against the same per-case budget it always used (6 s / 8 s), plus a separate generous
wall-clock hang bound (`max(30 s, 6 x budget)`).

Measured on a 16-core host at load ~25-30: the 8000-chained-functions case costs a stable
4.59-4.74 s of child CPU (3 % spread over 4 runs) while its WALL time spread 6.82-8.20 s. The old
wall-clock bound therefore reported that load spike as a complexity regression — a false-positive refusal
(§11.4.201(1)) and a §11.4.50 non-determinism. CPU time is what the case actually claims, so the budget
is exactly as strict on an idle host (where wall is CPU plus ~0.1 s of interpreter startup) and no longer
fires on a busy one; a genuine regression multiplies CPU by orders of magnitude, never by 1.3x. A real
hang is still caught, because it is unbounded in CPU as well as in wall time.

## Edge cases

- A payload that is not JSON at all is deliberately allowed by the guard (Claude Code always sends
  JSON, so it is not a reachable tool call). A case asserting a *block* for non-JSON input would
  contradict the guard's documented §11.4.201(1) reasoning.
- Expectation drift is the failure mode to watch: when a guard fix legitimately changes an outcome,
  the case's expectation must be updated **with a citation**, not silently relaxed.

## Internal behaviour

Build payload dicts → serialise to JSON → run the guard as a subprocess with the payload on stdin →
compare `returncode` against the case's expected status → print per-case lines → aggregate.

## Three decisions a future editor must not undo (CON-674)

1. **The git-env scrub stays a top-level one-liner over a `.split()` list.**
   `scripts/validation/git_env_class_census.py` recognises HERMETIC only in that exact shape.
   Measured 2026-12-05: rewriting it as a list literal, or splitting the body onto its own line,
   makes the census report this file `UNSCRUBBED` — so the line carries a reasoned
   `# noqa: SIM905` and is deliberately not reformatted. This is why the file is not
   `SIM905`-clean while every other rule is.

2. **Every `subprocess.run` here passes `check=False` explicitly.** The suite asserts on
   `p.returncode` / `p.stderr` itself and turns a mismatch into a counted `FAIL` line. `check=True`
   would raise instead, converting a clean per-case failure report into a traceback and hiding
   every case after it.

3. **A guard that cannot be imported aborts the run with a message.** The suite imports the guard
   (`SYSTEM_DIRS`, `HOME_CHILDREN`, `fallback_scan`, `main`) as well as executing it, so an
   unresolvable `spec_from_file_location` means no assertion here could be trusted. It exits
   non-zero naming the path rather than skipping the import-dependent cases, because a skip would
   turn "the guard is missing" into a clean run — the fail-open shape the suite exists to catch.

## How the cleanup was proven behaviour-preserving

CON-674 rewrote 1,089 `%`-formatting sites and 19 `subprocess.run` calls. Rather than trusting the
fixers, every payload string the suite hands the guard was intercepted (`subprocess.run` wrapper),
SHA-256'd with `mktemp` paths normalised, and compared before vs after: **2,429 payloads, 0
differences**, with `pass=2429 fail=0` and `G5 table-driven cases: 1146` identical on both sides.
Re-run that comparison after any future bulk edit of this file.

## Related scripts

- [`test_guard_destructive_paths`](test_guard_destructive_paths.md) — the shell suite for the same
  guard, including the incident replay.
- [`spelling_battery_report`](spelling_battery_report.md) — reads this file's spelling list with
  `ast` and re-runs it independently.
- [`test_guard_nul_regression`](test_guard_nul_regression.md) — the NUL-byte regression.

## Last verified date

2026-12-05 — docstring, construction rules and case classes read at this revision. Suite executed:
`pass=2429 fail=0`, `G5 table-driven cases: 1146`, exit 0; payload-to-payload identity verified
against the pre-CON-674 revision (2,429 payloads, 0 differences).

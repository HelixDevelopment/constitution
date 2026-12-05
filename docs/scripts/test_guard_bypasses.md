# test_guard_bypasses — guide

**Revision:** 1
**Last modified:** 2026-12-05T07:38:00Z

Source: `constitution/scripts/hooks/test_guard_bypasses.py` (1802 lines).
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

## Edge cases

- A payload that is not JSON at all is deliberately allowed by the guard (Claude Code always sends
  JSON, so it is not a reachable tool call). A case asserting a *block* for non-JSON input would
  contradict the guard's documented §11.4.201(1) reasoning.
- Expectation drift is the failure mode to watch: when a guard fix legitimately changes an outcome,
  the case's expectation must be updated **with a citation**, not silently relaxed.

## Internal behaviour

Build payload dicts → serialise to JSON → run the guard as a subprocess with the payload on stdin →
compare `returncode` against the case's expected status → print per-case lines → aggregate.

## Related scripts

- [`test_guard_destructive_paths`](test_guard_destructive_paths.md) — the shell suite for the same
  guard, including the incident replay.
- [`spelling_battery_report`](spelling_battery_report.md) — reads this file's spelling list with
  `ast` and re-runs it independently.
- [`test_guard_nul_regression`](test_guard_nul_regression.md) — the NUL-byte regression.

## Last verified date

2026-12-05 — docstring, construction rules and case classes read at this revision. Not executed.

# test_guard_destructive_paths — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_destructive_paths.sh` (164 lines).
Tests under test: [`guard-destructive-paths`](guard-destructive-paths.md).

## Overview

The shell-side suite for the §11.4.287 guard. Its conventions are stated at the top and copied from
`test_guard_forbidden_commands.sh` (lines 2-4):

1. **golden-TRUE** — must BLOCK.
2. **golden-FALSE-CARRIER** — mentions a trigger but must ALLOW.
3. **escape-hatch cases** — the audited `# guardrails:allow <reason>` marker, and where it must not
   apply.
4. **an exact replay of the 2026-10-23 incident script** — `W="$2"; export HOME="$W/home";
   rm -rf "$HOME"` run with no arguments.

## Prerequisites

- `bash`; the guard path overridable via `GUARD=` (the suite computes `GUARD="${GUARD:-$HERE/guard-destructive-paths.py}"`).
- Nothing outside the repository: the cases feed JSON on stdin.

## Usage

```sh
bash scripts/hooks/test_guard_destructive_paths.sh            # default guard
GUARD=/path/to/guard.py bash …                               # test another build
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | `FAIL=0` — every case matched |
| `1` | at least one case disagreed |

The suite tracks `PASS`/`FAIL` counters and prints one line per case, so a failure names its case
rather than only a total.

## Edge cases

- **Trigger tokens are assembled from fragments** (`RM="r""m"; RF="-r""f"; HM="/ho""me"`), so this
  file's own command line cannot trip a live hook while the suite runs. Copy that trick into any new
  fixture; a literal `rm -rf /home` in a test file is a fixture a guard has to allow.
- The incident replay exists so the forensic anchor stays executable. If the guard ever stops
  blocking the incident shape, this case — not a prose claim — is the detractor.
- The git-environment variables are unset at the top so a caller's `GIT_DIR` cannot change which
  repository the payload's `cwd` resolves against.

## Internal behaviour

Each case builds a PreToolUse JSON payload → pipes it to the guard → compares the observed status
against the expected one → increments `PASS`/`FAIL`.

## Related scripts

- [`test_guard_bypasses`](test_guard_bypasses.md) — the Python payload suite.
- [`test_guard_nul_regression`](test_guard_nul_regression.md) — NUL byte handling.
- [`spelling_battery_report`](spelling_battery_report.md) — option-spelling totals.
- [`guard-destructive-paths`](guard-destructive-paths.md) — the guard.

## Last verified date

2026-12-05 — header conventions, fragment trick and the incident case read at this revision. Not
executed.

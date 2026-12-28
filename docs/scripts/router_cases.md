# tests/context/router_cases.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-27T23:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Class-wise behaviour cases of the router, run as separate processes. The command classifier is tested by classes of shape (newlines and shell keywords, wrappers with options, absolute verb paths, git and gh global options, shell -c bodies, substitutions, ssh, eval and xargs, credential and governance files), not by single strings. It also covers the fail-closed path on decoded payloads, 20 malformed-table cases with `--check-data`, odd payload shapes, the id cap, the budget, the catalog hash, declaration and log hygiene (no raw text, mode 0600, salted hash) and time bounds on hostile inputs. Risky words are built from parts, so the file holds no literal destructive command.

Round 3 adds: reviewer-mutant targets (truncated command, internal error exit 2, substitutions, credential and release rows, low confidence, nesting depth), apostrophe-in-double-quote cases, per-command masking, shells fed by pipes, the ordinary-command rate (under 10 percent), hostile-input time bounds and the parallel-first-run salt race.

## Prerequisites
`python3` (standard library only).

## Usage examples
```bash
ROUTER=scripts/context/router.py ROUTER_ROOT=. python3 -I tests/context/router_cases.py
```

## Output and exit codes
One `ok` or `FAIL` line per case and a final `N passed, M failed`; exit 0 only when no case failed.

## Edge cases
Uses a mktemp directory and a fake HOME for the router; the directory is removed at the end. A timing case allows 2.5 s (1 s for the `>` runs) of CPU time of the router process per hostile input; CPU time is read with `resource.getrusage`, so a loaded host cannot fail it by wall-clock delay.

## Internal behaviour
Called by `tests/context/test_router.sh`; its mutants are the reviewer's twelve (R1 to R12) and the new ones in `test_router_mutation.sh`.

## Related scripts
[router](router.md), [test_router](test_router.md), [router_unseen](router_unseen.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.

Round 4 adds section 9 (H1 to H8): the echo/printf exemption only for a whole-call plain print, pipes into shells and runners, comments and `$'...'`, gate-file writes versus known readers, one case-insensitive credential boundary on the healthy path and with the catalog unreadable, the cut-scan block, differing inputs for the surviving reviewer mutants, the linear-time bound for `>` runs and the constant `should_complete: false`; plus the `--check-data` boundary-equality case.

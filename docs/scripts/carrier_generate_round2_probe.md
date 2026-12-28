# tests/context/carrier_generate_round2_probe.py (WP5b structural fix, round 2)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Probe set of the round-2 review findings of `scripts/context/carrier_generate.py`, run by `tests/context/test_carrier_generate.sh` (check C55). It prints one line per check, `ok   NAME` or `FAIL NAME | detail`. It covers: an operator note in a thin root (refused, `--accept-root-change`, the never-pruned `-replaced` copies, a stale generated root, no recorded root), SIGINT, SIGTERM and SIGHUP right after the exchange, a second edit before the undo, a failing undo, signals held back in the window, the fallback when `renameat2` answers ENOSYS, EINVAL or EOPNOTSUPP, `RENAME_NOREPLACE` for an absent target, fsync before rename, containment, free space, damaged journal copies, another tree's journal, rollback mode, SIGTERM during a rollback, retention of 3 per kind, the truthful message and the swap/undo callbacks, and the fsync of the git directory before the first rename.

## Prerequisites

`python3`, `git`, and two scratch trees (full and core) prepared by the calling test.

## Usage examples

```bash
python3 -I tests/context/carrier_generate_round2_probe.py scripts/context/carrier_generate.py FULL_TREE CORE_TREE WORKDIR
```

## Exit codes

0 when the probe ran to its end (the verdicts are in its output lines), non-zero on a crash.

## Edge cases

Run only on throwaway trees; it forks children that exit with `os._exit`.

## Related scripts

`tests/context/test_carrier_generate.sh`, `tests/context/test_carrier_generate_mutation.sh`, `tests/context/carrier_fuzz_runner.py`.

## Last verified

2026-12-28: 0 FAIL lines inside `tests/context/test_carrier_generate.sh` (251 passed, 0 failed).

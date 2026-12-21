# `scripts/sweep_base_cache.sh`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Key and validation](#key-and-validation)
- [Exit codes](#exit-codes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)

## Overview

Reviewers and landers each re-ran the default section 11.4.32 sweep (about 21 minutes) on `main`, the BASE, to diff it
against the branch. The base verdict set of one commit does not change, so it is computed once per commit and replayed.
The BRANCH sweep is never cached. Item 4 of the 2026-12-21 cycle-time analysis; Roadmap item CON-PENDING-CYCLE-TIME.

## Usage

```
bash scripts/sweep_base_cache.sh run    [--root DIR] [--cache-dir DIR] [--max-age-hours N] [--json-out FILE] [-- SWEEP-ARGS]
bash scripts/sweep_base_cache.sh lookup [--root DIR] [--cache-dir DIR] [--max-age-hours N] [--json-out FILE]
```

- `run` replays a valid fresh entry (`SWEEP-BASE-CACHE|HIT`) or runs the sweep, stores the result and reports it.
- `lookup` never runs the sweep; a miss or a stale entry is exit 3.
- The cache lives under `${XDG_CACHE_HOME:-$HOME/.cache}/helix-constitution/sweep_base` (outside the repository, so
  nothing to track or ignore); a cache directory inside the swept repository is refused.
- Typical reviewer use: run it on a clean checkout of `main`, then sweep the branch normally and diff the two verdict
  sets (the `--json-out` artifact is the sweep's own `constitution.rules_sweep.v1` JSON).

## Key and validation

Key = full commit id + a host id (hash of the hostname, because SKIP verdicts depend on topology) + a suffix when extra
sweep arguments were given. Every read re-checks the stored sha256, the schema, `head == commit[:12]`, the result
(only PASS, FAIL, PARTIAL-SKIP are stored; a BLIND sweep is never cached) and that the counts match the checks array.
A failed check is BLIND (exit 2): the entry is not used and not overwritten. An entry older than the maximum age (default
168 hours) is STALE and is recomputed. A tree that is not exactly the commit (uncommitted or untracked files) is BLIND.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS (replayed or computed) |
| 1 | FAIL |
| 4 | PARTIAL-SKIP |
| 2 | BLIND (dirty tree, invalid entry, bad usage, sweep produced no valid artifact) |
| 3 | `lookup` miss or stale |

## Honest boundary

The cache proves that the stored verdicts are the ones the sweep wrote for that commit on this host; it does not prove
the sweep correct. A hit on a commit whose gate scripts were later found wrong still replays the old verdicts: bump
`--max-age-hours` down or delete the entry. The self-test (`tests/test_sweep_base_cache.sh`) replaces the sweep with a
stub, so it is a gate-logic unit test (section 11.4.289(C)(2)), not evidence about the real sweep.

## Related scripts

- [`verify-all-constitution-rules.sh`](verify-all-constitution-rules.md) - the sweep whose JSON artifact is cached.

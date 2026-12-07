# cm_multitrack_bind_on_start.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:31:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it checks](#what-it-checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-BIND-ON-START` for **§11.4.187(4)** / **§11.4.196(F)**.

The ruler wires itself out of the box ("cwd-hook install, config validation, reconciliation"), and the
`conductor:` alias is NEVER bound into a track worktree — the resolver returns nothing for it so the
conductor always runs from the main checkout. Two files carry that contract and BOTH halves are checked:
`multitrack_cwd_hook.sh` (install entry `--install`, PATH target `.local/bin`, registry write) and
`multitrack_resolve_worktree.sh` (the `conductor` exclusion). A hook nothing installs is the
configured-≠-in-use state; a resolver without the exclusion silently displaces the conductor.

## Prerequisites
bash, POSIX `grep`. Read-only.

## Usage
```
scripts/gates/cm_multitrack_bind_on_start.sh [--engine-dir <dir>] [--quiet]
```

## What it checks
Four tokens across two files, each file needle-proven through the same read path before any absence is
reported; per-FILE needles, because a needle in file A proves nothing about the read path of file B.

## Edge cases
- Either file missing, or either needle invisible → **BLIND (exit 2)**.
- A benign edit to one file still PASSes (both are read independently).

## Internal behaviour
Per-file needle, then four `required_in` checks, then `VERDICT:`. No side-effects.

## Honest boundary
It proves the binding surface and conductor exclusion are EXPRESSED, not that a given host has the symlink
installed — demanding that would fail on a fresh clone (the §11.4.201(1) false-positive refusal). The
install itself is the consumer's bootstrap step.

## Related scripts
- `scripts/gates/cm_multitrack_bind_on_start_mutation_test.sh` — §1.1 pair (8 cases).
- `scripts/multitrack/multitrack_cwd_hook.sh`, `scripts/multitrack/multitrack_resolve_worktree.sh`.

## Last verified
2026-12-06T21:31:49Z — gate PASS, mutation test 8/8 PASS.

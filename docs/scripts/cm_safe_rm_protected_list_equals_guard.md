# cm_safe_rm_protected_list_equals_guard.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD` makes mechanical the check §11.4.287 states in one
sentence: "The guard's built-in home-children set is aligned with `protected_paths.list` by a
test". Two protected-path sources ship on purpose — the last-line helper `scripts/lib/safe_rm.sh`
reads `scripts/lib/protected_paths.list`, the PreToolUse guard
`scripts/hooks/guard-destructive-paths.py` carries its own hardcoded set — but independence without
an ALIGNMENT assertion decays into two truths: an entry added to the list only is refused by the
helper and allowed by the guard, which is exactly the incident shape §11.4.287 exists to stop,
reached through the preventive layer.

## Prerequisites
`bash`, `python3`, `mktemp`; `scripts/lib/protected_paths.list` and
`scripts/hooks/guard-destructive-paths.py` present in the measured tree.

## Usage
```bash
bash scripts/gates/cm_safe_rm_protected_list_equals_guard.sh [--repo DIR] [--list FILE] [--guard FILE] [--quiet]
```
Exit `0` PASS (every `~/` child, `~/` prefix and absolute entry of the list is protected by the
guard), `1` FAIL (each uncovered or malformed entry printed as `FAIL: ...`), `2` BLIND.

## What it does NOT check
It does not prove the guard BLOCKS an entry at run time — that behavioural half is
`scripts/hooks/test_guard_bypasses.py`, which the list's own header names. It also cannot see a
path protected by neither source: absence in both is invisible to a static containment check, and
the gate says so instead of implying completeness.

## Edge cases
* A malformed list line (not `/abs`, not a single `~/` component) FAILs: `safe_rm` fails closed
  on it and the guard never receives it, so it is a silent hole.
* A `~/` prefix entry is matched against the guard's prefix tuple, not its literal set.
* Absolute entries are asserted by CONTAINMENT (the guard may protect more), never by equality.
* A renamed `HOME_CHILDREN` declaration is BLIND, not PASS: unmeasurable is not clean.
* The control needle appends `~/__cm_needle_unprotected_child__`; if the comparator does not
  flag it, the gate refuses to report a zero (§11.4.201(6)).

## Internal behaviour
One embedded Python comparator, shared by the real run and the needle. The measured tree is
read-only; the needle writes a single throwaway list under `$(mktemp -d)` and removes only that
file plus its parent directory (guarded, never an unset expansion — §11.4.287).

## Related
`scripts/lib/safe_rm.sh`, `scripts/hooks/guard-destructive-paths.py`,
`scripts/hooks/test_guard_bypasses.py`. Paired suite:
`cm_safe_rm_protected_list_equals_guard_mutation_test.sh`.

## Last verified
2026-12-08 — `PASS` on this tree (10 `~/` children, 1 prefix, 23 absolute entries; guard 28
children / 1 prefix; 0 drift; needle PASS); paired suite 10/10.

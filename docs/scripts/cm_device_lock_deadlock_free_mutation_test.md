# cm_device_lock_deadlock_free_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Paired gate | `CM-DEVICE-LOCK-DEADLOCK-FREE` (`scripts/gates/cm_device_lock_deadlock_free.sh`) |
| Anchor | §1.1 (paired mutation), §11.4.176(B), §11.4.119 |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Internals](#internals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Proves the gate is real: substitutes defective locks through `MT_DEVICELOCK_BIN`: one that takes the free member of a refused set, one that blocks before refusing, one whose leases never expire, and one that cannot take any lease (BLIND). Every case changes the CONDITION the anchor states, never an
artefact the gate merely reads, and the gate's own source is never edited.

## Usage

```bash
bash scripts/gates/cm_device_lock_deadlock_free_mutation_test.sh
```

Output is one `PASS:`/`FAIL:` line per case and a final `SUMMARY pass=N fail=M`; exit `0` when every
case holds, `1` otherwise, `2` on an environment error.

## Internals

Each case builds its subject in a `mktemp -d` scratch directory (or substitutes a defective tool
through the gate's documented override variable), runs the gate against it, and asserts the exact
exit code. The scratch directory is removed on exit; the repository is never modified.

## Related scripts

- `scripts/gates/cm_device_lock_deadlock_free.sh` — the gate under test
- `docs/scripts/cm_device_lock_deadlock_free.md` — its guide

## Last verified

2026-12-06 — `SUMMARY` with zero failures on this tree.

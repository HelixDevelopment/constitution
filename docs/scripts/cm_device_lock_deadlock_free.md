# cm_device_lock_deadlock_free.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Gate | `CM-DEVICE-LOCK-DEADLOCK-FREE` |
| Anchor | §11.4.176(B), §11.4.119 |
| Script | `scripts/gates/cm_device_lock_deadlock_free.sh` |
| Paired test | `scripts/gates/cm_device_lock_deadlock_free_mutation_test.sh` |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it actually checks](#what-it-actually-checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation test (§1.1)](#paired-mutation-test-11)
- [Related scripts](#related-scripts)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Last verified](#last-verified)


## Overview

the device lock breaks all four Coffman conditions on a synthetic two-device pool: a control-needle lease, all-or-nothing acquisition (a refused set takes nothing), a bounded non-blocking refusal, and TTL reaping that lets another track reclaim an expired lease.

## Prerequisites

- bash 4+, plus the tools named in the script's header (`grep`, `awk`; `python3` or `sqlite3` where
  the subject needs strict parsing or a tracker join).
- A repository checkout; all paths are resolved inside `--root` (default: the repository this script
  lives in).

## Usage

```bash
bash scripts/gates/cm_device_lock_deadlock_free.sh [--root DIR] [--quiet]
bash scripts/gates/cm_device_lock_deadlock_free_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage. A BLIND verdict is never a pass.

## What it actually checks

drives the REAL lock (`scripts/multitrack/multitrack_device_lock.sh`) with its own `MT_CONFIG` pool and `MT_LOCK_DIR` state, so the repository registry is never touched.

## Edge cases

a lock that cannot read its own pool is BLIND; a contended set refused with a code other than 3 is BLIND; the wall-clock bound is `--timeout` (default 5 s).

## Internal behaviour

The gate names its subject, control-needles it before any verdict (§11.4.273, §11.4.201(6)), and
reports each check on its own line before the single `VERDICT:` line. It is read-only: nothing in
the repository is written.

## Paired mutation test (§1.1)

substitutes defective locks through `MT_DEVICELOCK_BIN`: one that takes the free member of a refused set, one that blocks before refusing, one whose leases never expire, and one that cannot take any lease (BLIND).

## Related scripts

- `scripts/gates/gate_ledger.sh` and `scripts/gates/gate_ledger_deferrals.tsv` — the §11.4.227(A)
  ledger this gate was registered in before it landed.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs this gate and its pair.

## Honest boundary (§11.4.6)

The gate proves refusal, non-blocking and TTL semantics with SEQUENTIAL callers on a synthetic pool; it does not replay two processes in one flock window and proves no real board's capabilities.

## Last verified

2026-12-06 — gate PASS on this tree, paired mutation test `SUMMARY pass=… fail=0`.

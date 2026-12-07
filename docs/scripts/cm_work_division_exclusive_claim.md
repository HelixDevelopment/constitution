# cm_work_division_exclusive_claim.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Gate | `CM-WORK-DIVISION-EXCLUSIVE-CLAIM` |
| Anchor | §11.4.176(A), §11.4.58 L3, §11.4.119 |
| Script | `scripts/gates/cm_work_division_exclusive_claim.sh` |
| Paired test | `scripts/gates/cm_work_division_exclusive_claim_mutation_test.sh` |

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

the exactly-once claim registry admits one claimant per workable item, a same-track re-claim is idempotent, a second track is refused with EBUSY (3), and the registry state agrees (one snapshot row, a CLAIM for the holder, a DENY for the loser).

## Prerequisites

- bash 4+, plus the tools named in the script's header (`grep`, `awk`; `python3` or `sqlite3` where
  the subject needs strict parsing or a tracker join).
- A repository checkout; all paths are resolved inside `--root` (default: the repository this script
  lives in).

## Usage

```bash
bash scripts/gates/cm_work_division_exclusive_claim.sh [--root DIR] [--quiet]
bash scripts/gates/cm_work_division_exclusive_claim_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage. A BLIND verdict is never a pass.

## What it actually checks

runs the REAL registry (`scripts/multitrack/multitrack_claim.sh`) in a private `MT_WS_STATE`: a control-needle claim, an idempotent re-claim, a refused second claimant, and the snapshot/event-log agreement.

## Edge cases

a registry that answers nothing is BLIND; a refusal with a code other than 3 is BLIND because the refusal cannot be attributed; a lost race between two processes is the registry's own flock and is covered by its unit tests, not here.

## Internal behaviour

The gate names its subject, control-needles it before any verdict (§11.4.273, §11.4.201(6)), and
reports each check on its own line before the single `VERDICT:` line. It is read-only: nothing in
the repository is written.

## Paired mutation test (§1.1)

substitutes defective registries through `MT_CLAIM_BIN`: one that admits a second claimant, one that refuses the holder's own re-claim, one that writes the holder row twice, and one where no claim ever succeeds (which must be BLIND, not PASS).

## Related scripts

- `scripts/gates/gate_ledger.sh` and `scripts/gates/gate_ledger_deferrals.tsv` — the §11.4.227(A)
  ledger this gate was registered in before it landed.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs this gate and its pair.

## Honest boundary (§11.4.6)

The gate proves the refusal for ONE item in a FRESH registry; it does not replay a concurrent race and does not prove any production claim was fair.

## Last verified

2026-12-06 — gate PASS on this tree, paired mutation test `SUMMARY pass=… fail=0`.

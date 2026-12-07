# cm_claim_reality_ledger_complete.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Gate | `CM-CLAIM-REALITY-LEDGER-COMPLETE` |
| Anchor | §11.4.266, §11.4.212 |
| Script | `scripts/gates/cm_claim_reality_ledger_complete.sh` |
| Paired test | `scripts/gates/cm_claim_reality_ledger_complete_mutation_test.sh` |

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

every capability advertised on the declared advertised surface (the README badge row, minus `config/static_badges.list`) resolves to exactly one `docs/CLAIM_REALITY_LEDGER.md` row, each row carries a bluff type from the closed seven-member vocabulary, a severity from {critical,major,minor} and a challenge that resolves in the repository (or `none` plus a tracked item), and no row is an orphan.

## Prerequisites

- bash 4+, plus the tools named in the script's header (`grep`, `awk`; `python3` or `sqlite3` where
  the subject needs strict parsing or a tracker join).
- A repository checkout; all paths are resolved inside `--root` (default: the repository this script
  lives in).

## Usage

```bash
bash scripts/gates/cm_claim_reality_ledger_complete.sh [--root DIR] [--quiet]
bash scripts/gates/cm_claim_reality_ledger_complete_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage. A BLIND verdict is never a pass.

## What it actually checks

reads README.md, the static-badge exclusions and the ledger; both the advertised set and the row set are control-needled before any verdict.

## Edge cases

a ledger `none` challenge without a tracked item is a defect; an absolute challenge path is a defect; a capability with two rows is a defect.

## Internal behaviour

The gate names its subject, control-needles it before any verdict (§11.4.273, §11.4.201(6)), and
reports each check on its own line before the single `VERDICT:` line. It is read-only: nothing in
the repository is written.

## Paired mutation test (§1.1)

builds scratch roots that drop a row, add an orphan row, invent a bluff type, or point a challenge at a path that does not exist, plus a root with no ledger at all.

## Related scripts

- `scripts/gates/gate_ledger.sh` and `scripts/gates/gate_ledger_deferrals.tsv` — the §11.4.227(A)
  ledger this gate was registered in before it landed.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs this gate and its pair.

## Honest boundary (§11.4.6)

The gate proves the ledger is COMPLETE and well-typed; it does not run the named challenges and does not supply the §11.4.266(D) fresh candidate-fingerprinted PASS verdict (no verdict store exists yet).

## Last verified

2026-12-06 — gate PASS on this tree, paired mutation test `SUMMARY pass=… fail=0`.

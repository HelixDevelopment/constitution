# cm_discovery_channel_record_complete.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Gate | `CM-DISCOVERY-CHANNEL-RECORD-COMPLETE` |
| Anchor | §11.4.238(C)/(E), §11.4.240 |
| Script | `scripts/gates/cm_discovery_channel_record_complete.sh` |
| Paired test | `scripts/gates/cm_discovery_channel_record_complete_mutation_test.sh` |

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

every record in `docs/requests/discovery_channel.jsonl` carries a discovery channel from the closed five-member set, a non-empty `should_have_been_caught_by` (or `none` with a written justification from `justification`/`caught_by_none_reason`/`why_none`/`none_justification`), and an `authored_by` that differs from `produced_by`.

## Prerequisites

- bash 4+, plus the tools named in the script's header (`grep`, `awk`; `python3` or `sqlite3` where
  the subject needs strict parsing or a tracker join).
- A repository checkout; all paths are resolved inside `--root` (default: the repository this script
  lives in).

## Usage

```bash
bash scripts/gates/cm_discovery_channel_record_complete.sh [--root DIR] [--quiet]
bash scripts/gates/cm_discovery_channel_record_complete_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage. A BLIND verdict is never a pass.

## What it actually checks

strict JSON parses every line (a malformed line is a defect, never skipped), counts `none` records separately so a narrowing of "escape" stays visible, and checks producer≠recorder per §11.4.240.

## Edge cases

an empty or unparsable store is BLIND; a record with `event` other than `defect` is ignored.

## Internal behaviour

The gate names its subject, control-needles it before any verdict (§11.4.273, §11.4.201(6)), and
reports each check on its own line before the single `VERDICT:` line. It is read-only: nothing in
the repository is written.

## Paired mutation test (§1.1)

writes scratch stores with an invented channel, a missing caught-by, a `none` with no justification, a producer recording its own escape, and an empty store (BLIND); one case proves a justified `none` PASSes, so the disclosed-gap path is not refused.

## Related scripts

- `scripts/gates/gate_ledger.sh` and `scripts/gates/gate_ledger_deferrals.tsv` — the §11.4.227(A)
  ledger this gate was registered in before it landed.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs this gate and its pair.

## Honest boundary (§11.4.6)

The gate proves every RECORDED defect carries the schema; it cannot see a defect that was never recorded and does not verify the truth of the named seam.

## Last verified

2026-12-06 — gate PASS on this tree, paired mutation test `SUMMARY pass=… fail=0`.

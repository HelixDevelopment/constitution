# gate_audit.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:48:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`gate_audit.py` answers two questions about the gate fleet that a plain count cannot: **can a gate actually
fail?** (`transfer-proof`) and **is this gate vacuous, duplicated, or mentioned exactly once?** (`classify`,
`audit`).

`transfer-proof` implements CS-005: before a gate may be removed from a configuration, apply the removed
gate's paired mutation and run the surviving gate. A `MutationTransferRecord` is written **only if the
survivor FAILs** — because a survivor that passes the mutation never had that coverage. A gate whose
`can_fail` is not `PROVEN` for the survivor, or whose removed side has `paired_mutation = NONE`, is refused.

This is the mechanical answer to the repo's most expensive defect class: a gate that reports PASS because it
cannot report anything else.

Contract: `contracts/catch-set-comparison-harness.md` CS-005, plus plan.md T-C08. Guards:
`tests/test_catchset_compare_red.sh` (T050, `transfer-proof`) and `tests/test_gate_audit_red.sh` (T058,
`classify` / `audit`).

## Prerequisites

- `python3`, a config, a gate id, and either the legacy cfg-based resolution or `--gates-dir`.
- For `audit`: a gate manifest/corpus in the `catchset_compare.py` shape.

## Usage examples

```bash
# prove that removing G-042 loses no coverage because G-107 covers it
python3 scripts/fastcycle/gates/gate_audit.py transfer-proof \
  --config fastcycle.yaml --gate G-042 --into G-107 --out record.json

# classify + audit the fleet
python3 scripts/fastcycle/gates/gate_audit.py classify --config fastcycle.yaml --out class.json
python3 scripts/fastcycle/gates/gate_audit.py audit --config fastcycle.yaml --corpus corpus.json --out audit.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Accepted / clean: `transfer-proof` PROVEN, or `audit` with `refused_count == 0`. |
| `1` | A finding — `transfer-proof` refused, or `audit` with `refused_count > 0`. **Nothing is written to `--out` on a refusal.** |
| `2` | Usage/config error. |
| `4` | `BLIND` — a required input could not be read. |

The "no `--out` on refusal" rule is deliberate (CS-005): a refusal that still wrote a record would leave a
`MutationTransferRecord` on disk for a removal that was never proven, and a later run that finds the file
would accept it.

## Internal behaviour

- **Two gate-resolution modes, chosen by `--gates-dir`.** Omitted: the legacy cfg-based resolution maps
  `--gate`/`--into` to script paths through the config (T050's contract, unchanged). Present: gates are
  resolved from the directory, and mutation discovery comes from the directory layout instead of the config.
- **Gate invocation uses the house convention** `sh gate.sh <target>` → exit `0` PASS / `1` FAIL (matching
  the toy gates and the real fleet), reaped through the shared `fc_common.run_gate_reaped()` primitive so a
  gate cannot hang the audit.
- **A PASS where a FAIL was required is the refusal condition.** The logic reads backwards from intuition:
  the survivor *should* fail the mutation, and a clean pass is the evidence that its coverage is gone.
- `audit` reports `refused_count`, and the exit is derived from it — so a fleet with one vacuous gate cannot
  exit `0` by averaging.

## Edge cases

- **`--into` omitted** — the removal is judged without naming a survivor; a removal with no proven survivor
  is refused.
- **A gate whose script is present but not executable** is a usage/config error, not a vacuous gate.
- **A mutation the survivor fails for an unrelated reason** still counts as PROVEN — the tool proves the
  survivor can fail on that mutation, not that it fails for the intended reason. That residual ambiguity is
  the honest limit of an automated proof, and a reviewer owns it.
- **`audit` with an empty manifest** yields a trivially clean result; empty input is not a clean fleet.

## Related scripts

- `catchset_compare.py` — consumes the `MutationTransferRecord` this tool issues.
- `batch_bisect.py` — same gate-invocation convention and reaping primitive.
- `flake_ledger.py` — the other gate-fleet hygiene tool.

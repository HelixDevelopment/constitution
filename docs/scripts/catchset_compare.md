# catchset_compare.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:44:00Z |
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

`catchset_compare.py` proves, **per seeded defect**, that an accelerated gate configuration catches
everything the current configuration catches — `catch-set(new) ⊇ catch-set(old)` — and refuses to accept a
gate *removed* from the new manifest unless a recorded `MutationTransferRecord` proves its coverage moved
somewhere else (cooperating with `gate_audit.py`'s `transfer-proof`, CS-005).

This is the harness that makes "we sped up the gates" a claim with evidence instead of an assertion. A
speed-up that silently drops a defect class is indistinguishable from a good one until the defect ships.

Contract: `contracts/catch-set-comparison-harness.md`. Plan.md T-C00, T-H01; tasks.md T064. Guard:
`tests/test_catchset_compare_red.sh` (T050).

## Prerequisites

- `python3`, two gate manifests (`--old`, `--new`), one `--corpus` of seeded defects, a `--config` naming
  `transfer_records_dir`, a `--workdir` (a disposable tree is built there) and `--out`.

## Usage examples

```bash
python3 scripts/fastcycle/gates/catchset_compare.py compare \
  --config fastcycle.yaml --corpus corpus.json \
  --old old-manifest.json --new new-manifest.json \
  --workdir work/ --out compare.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The superset holds: no unproven removal/change, and no per-defect `old=CAUGHT / new=MISSED` row. |
| `1` | A finding — superset violated; every violation is named. Also used for a `--determinism-check` mismatch. |
| `2` | Usage/config error: missing/unparseable config, corpus or manifest. |
| `3` | Self-test / control-needle failure. |
| `4` | `BLIND` — a required input could not be read. |

`1` is a **finding**, not a tool fault: the comparison ran and the answer was "you lost coverage". The
document still gets written, because the violation list is the entire point.

## Internal behaviour

The pre-remediation `compare` was a bare gate-ID-set diff, and it accepted five separate lies. Each is now
closed, and each explains why the current behaviour looks as it does:

- it accepted `--corpus` on JSON-parse alone (an empty `{}` was accepted and never consulted again) — now the
  corpus is **structurally validated** with a non-empty union;
- it never implemented CS-001/CS-002/CS-003/CS-006/CS-007 — now it executes per-defect;
- it hard-coded `old_missed` / `assertion_changes` to `[]` — now they are computed;
- it reported `caught_old`/`caught_new` as raw gate **counts** rather than caught-defect counts;
- it accepted a `MutationTransferRecord` on **file existence alone**, never reading its `can_fail_status`.

The reproduced failure that forced the fix (§11.4.199): the same gate id retained across OLD and NEW, NEW's
script body gutted to unconditional `exit 0`, an empty `{}` corpus — the old code printed `superset=true
rc=0 assertion_changes=[]`. A gutted gate passed the "superset" check because nothing ever ran a defect
against it.

Two further behaviours: retained ids get a **content-hash diff** (CS-004/CS-006), so a gate that keeps its id
but changes its body is itself a change requiring proof; and manifests may declare `base_tree` / `seed_defects`
to drive real per-defect execution, which is what turns the comparison from a set-algebra exercise into a
measurement.

## Edge cases

- **A manifest with no `seed_defects`** falls back to set + hash comparison only — a weaker proof, and the
  output says so rather than implying defect-level coverage was measured.
- **A removed gate with a transfer record whose `can_fail_status` is not PROVEN** is refused (`1`).
- **A retained gate whose body changed but whose behaviour did not** still triggers the content-hash path,
  because the tool cannot and must not guess semantic equivalence.
- **An empty `--corpus` object** is a usage error now, not a pass.

## Related scripts

- `gate_audit.py` — the `transfer-proof` half; issues the record this tool consumes.
- `batch_bisect.py` — same `1`-on-finding convention, same disposable-tree execution model.
- `flake_ledger.py` — the other gate-configuration tool: which gates may be excluded and why.

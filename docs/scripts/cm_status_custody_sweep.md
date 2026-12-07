# cm_status_custody_sweep.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T18:03:11Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes (mapped by the §11.4.32 sweep set)](#exit-codes-mapped-by-the-11432-sweep-set)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **gate-site wrapper** for **CM-STATUS-CUSTODY-SWEEP** — the §11.4.146(D3)
Seam B full-table status-custody sweep.

It exists for exactly one reason. The §11.4.32 sweep set
(`scripts/verify-all-constitution-rules.sh`) executes **every** `gate` row as
`bash <runner>` — never by trusting a shebang or an exec bit. A `.py` runner
would be fed to bash and die on syntax, so the declared row points at this file,
which invokes the Python engine properly.

The wrapper carries no logic of its own beyond argument forwarding and an honest
`BLIND` when `python3` is unavailable. A gate that silently PASSes because its
interpreter is missing is the §11.4.201(6) false-null in gate clothing.

## Prerequisites

- `bash`, `python3`.
- `scripts/custody/custody_sweep.py` (the engine) and `config/custody.conf`
  (the consumer DATA).

## Usage examples

```bash
# The gate path — what the §11.4.32 sweep runs
bash scripts/gates/cm_status_custody_sweep.sh

# Explicit config / root
bash scripts/gates/cm_status_custody_sweep.sh --config config/custody.conf --root .

# Any engine argument is forwarded unchanged
bash scripts/gates/cm_status_custody_sweep.sh --write-baseline
bash scripts/gates/cm_status_custody_sweep.sh --seam a
```

## Edge cases

- **`python3` missing** → `VERDICT: BLIND`, exit 2. Never exit 0.
- **Engine missing** → `VERDICT: BLIND`, exit 2.
- **No config anywhere** → the engine returns `VERDICT: SKIP`, exit 3.
- **Defaults are injected only when the caller omitted them**, so the gate path
  and an explicit operator invocation are the same instrument with the same
  verdict.
- **`CUSTODY_CONFIG`** overrides the default config path.

## Internal behaviour

1. Resolve the repository root from the wrapper's own location.
2. Refuse (`BLIND`) when `python3` or the engine is absent.
3. Scan `"$@"` for `--config` / `--root`; inject `--root <repo>` and
   `--config <CUSTODY_CONFIG or config/custody.conf>` only when absent.
4. `exec python3 <engine> <injected defaults> "$@"` — one process, no wrapper
   state, and the engine's `VERDICT:` / `CUSTODY:` lines pass through verbatim.
   The counts line is
   `CUSTODY: done=… complete=… evidence_only=… incomplete=… ratchet=… new=…`;
   `complete` and `evidence_only` are separate on purpose, so an item closed on
   evidence rather than on an executable guard is never read as chain-guarded.

### Exit codes (mapped by the §11.4.32 sweep set)

| Code | Verdict |
| --- | --- |
| 0 | `PASS` |
| 1 | `FAIL` |
| 2 | `BLIND` (also: python3 or engine absent) |
| 3 | `SKIP` |

## Related scripts

- `scripts/custody/custody_sweep.py` — the engine (all the logic lives there).
- `scripts/custody/custody_sweep_mutation_test.sh` — the §1.1 pair, declared in
  the same sweep row as this gate.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 declaration naming this
  file as the `CON-STATUS-CUSTODY-SWEEP` runner.
- `docs/scripts/custody_sweep.md` — the engine's own guide.

## Last verified

2026-12-05 — `bash scripts/verify-all-constitution-rules.sh --only
CON-STATUS-CUSTODY-SWEEP` → `SWEEP-RESULT|PASS|checks=1|pass=1|fail=0|blind=0|skip=0`.

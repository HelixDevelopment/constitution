# cm_first_refusal_observed.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:01:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **FR-022** under **§11.4.115(F)**: a gate token newly bound to a seam contributes **no PASS** to any suite
result until the first-refusal registry `gate_first_refusal.tsv` carries a row for it whose evidence path resolves
to a **non-empty recorded RED run**.

The anchor's reasoning, restated: a gate never observed refusing might be structurally incapable of refusing, and
its PASS is then indistinguishable from a tautology. Counting that PASS is a §11.4 PASS-bluff at the
instrumentation layer.

## Prerequisites
- `bash`, `grep`, `awk`, `mktemp`.
- `scripts/gates/gate_first_refusal.tsv` — the registry (override with `--registry`). The expected columns include
  the gate token, an evidence path, and the paired-mutation path the row claims produced the RED.
- A **token set supplied by the caller** (`--token` and/or `--tokens-file`). The gate refuses an empty set rather
  than reporting a vacuous PASS over zero tokens — the consuming project supplies its newly-bound set per
  §11.4.35.
- Evidence files must exist relative to `--repo-root` (default: the parent of `--root`).
- Read-only; fixtures live under `mktemp -d`.

## Usage examples
```bash
# check one newly bound token
bash scripts/gates/cm_first_refusal_observed.sh --token CM-FOO

# check a whole batch, terse
bash scripts/gates/cm_first_refusal_observed.sh --tokens-file /tmp/newly-bound.txt --quiet

# combine an explicit token with a file, and point at an alternate registry/repo root
bash scripts/gates/cm_first_refusal_observed.sh --token CM-BAR \
  --tokens-file /tmp/newly-bound.txt \
  --registry scripts/gates/gate_first_refusal.tsv \
  --repo-root /path/to/consumer-project \
  --quiet

# golden-TRUE / golden-FALSE self-validation of this gate
bash scripts/gates/cm_first_refusal_observed.sh --selftest

# print the header
bash scripts/gates/cm_first_refusal_observed.sh -h
```
Flags: `--token` (repeatable), `--tokens-file`, `--registry`, `--root`, `--repo-root`, `--quiet`, `--selftest`,
`-h|--help`. In a tokens file, `#` comments and blank lines are ignored.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every supplied token has an observed first refusal — their PASSes count. |
| `1` | At least one token has not been observed refusing — its PASS does not count. |
| `2` | BLIND / configuration error — unreadable registry, empty token set, or a bad argument. |

## Edge cases
Refusal conditions, each of which names itself in the output:
- `NO-ROW` — the token has no row in the registry at all.
- `EVIDENCE-EMPTY` — the evidence field is missing, blank, or the explicit `PENDING-FIRST-REFUSAL` sentinel.
- `EVIDENCE-ABSENT` — the evidence path does not resolve to a file.
- `EVIDENCE-ZERO` — the evidence file resolves but is zero bytes.
- `MUTATION-ABSENT` — the cited paired-mutation path does not resolve, so the row's own provenance is unverifiable.

Additional behaviour:
- **An absent observation is never upgraded** into "unobserved but acceptable" (§11.4.201(6): a quiet zero is not
  evidence; §11.4.6: no guessing).
- **An unreadable registry is BLIND (exit `2`)**, never an empty registry that silently refuses or silently passes
  (§11.4.252 fail-closed).
- **An empty token set is BLIND (exit `2`)**, never a vacuous PASS.
- **`--selftest` deliberately probes the PENDING sentinel** even when a real file of that name resolves, so a row
  cannot be satisfied by creating the file it points at without recording an actual RED.
- **Honest boundary (§11.4.6):** this gate proves a first-refusal record EXISTS, RESOLVES and is NON-EMPTY — exactly
  the FR-022 contract. It does **not** and cannot verify that the cited file genuinely transcribes a RED run;
  authenticity of the evidence belongs to the task that RUNS the mutation and records the row. Nor does it prove a
  gate is well calibrated — oracle strength stays §1.1 / §11.4.107(10) territory.

## Internal behaviour
1. Parses the token set from `--token` values and `--tokens-file`; empty is BLIND.
2. Resolves the registry from `--registry` else `<root>/scripts/gates/gate_first_refusal.tsv`; unreadable is BLIND.
3. For each token: locates its row, then checks the evidence field is not blank/PENDING, the path resolves against
   `--repo-root`, the file is non-zero bytes, and the cited paired-mutation path resolves.
4. Emits one refusal reason per failing token (or an accept line, suppressed by `--quiet`), then the verdict.
5. `--selftest` runs the §11.4.107(10) golden-TRUE / golden-FALSE set — plus the negative control that two
   evidenced tokens BOTH accept, which proves the gate does not refuse indiscriminately — and exits.

## Paired mutation
`scripts/gates/cm_first_refusal_observed_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It removes the evidence-resolution branch and blanks the sentinel handling in a scratch copy and
requires this gate to stop refusing `EVIDENCE-ABSENT` / `EVIDENCE-ZERO`, i.e. to lose the ability to catch the
paperwork case. `--selftest` additionally self-validates the golden set in-process.

## Related scripts
- `scripts/gates/gate_first_refusal.tsv` — the first-refusal registry.
- `scripts/gates/cm_mechanism_observed_refusing.sh` — the registry-level (E3) sibling of this per-token check.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — establishes which gates are BOUND to a seam in the
  first place; this gate answers the next question.
- `scripts/gates/cm_gate_ledger_ratchet.sh` — answers whether a named gate is implemented at all.
- `Constitution.md` §11.4.115, §11.4.201, §11.4.252 — the anchors.

## Last verified
2026-12-04T19:01:20Z — `bash scripts/gates/cm_first_refusal_observed.sh --selftest` → exit `0`, final line:

```text
✅ CM-FIRST-REFUSAL-OBSERVED: SELFCHECK PASS — golden-TRUE accepts; blank/PENDING/absent/zero-byte evidence and absent mutation and absent row all REFUSE (the PENDING sentinel refuses even when a real file of that name resolves); two evidenced tokens both accept (no indiscriminate refusal); unreadable registry and empty token set are BLIND
```

The token-bearing (non-selftest) form was not run against a real registry in this checkout, because the registry
lists consumer-owned tokens; its contract is documented above from the in-source header. **UNCONFIRMED** for a real
token batch.

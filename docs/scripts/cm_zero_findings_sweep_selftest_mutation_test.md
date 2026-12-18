# cm_zero_findings_sweep_selftest_mutation_test — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |
| Anchor | §11.4.115(F) / CONST-035 / §1.1 |
| Script | `scripts/gates/cm_zero_findings_sweep_selftest_mutation_test.sh` |

## Overview

The §1.1 paired mutation test of `cm_zero_findings_sweep_selftest.sh`. It exists because the §11.4.32 sweep row for that gate carried no paired test, so the CONST-035 audit reported it and nothing showed the gate could fail.

## Checks

- golden-good: a sweep whose `--selftest` exits 0 with a verdict word gives exit 0
- golden-bad: a sweep whose `--selftest` exits 1 gives exit 1
- an absent sweep gives exit 2 (BLIND), a syntactically broken sweep gives exit 1 with the syntax reason
- a sweep that exits 0 and prints nothing gives exit 2 (silence is not success)
- an unknown argument gives exit 2
- the real sweep passes its own selftest through the gate
- four gate mutants (selftest-rc check, silence check, absent-sweep check, syntax check dropped) must each change at least one observed result

## Edge cases

The stand-in sweeps are gate-logic fixtures (§11.4.289(C)(2)); they prove the gate decides correctly, not that the real sweep is right. The real tree is never written.

## Verdict contract

Exit 0 when every case and every mutant kill behaved, 1 otherwise.

## Usage

```
bash scripts/gates/cm_zero_findings_sweep_selftest_mutation_test.sh
```

## Prerequisites

bash, sed, cmp, mktemp, timeout. No network.

## Related

- Gate: `scripts/gates/cm_zero_findings_sweep_selftest.sh`
- Registry row: `config/constitution_rules_sweep.tsv`

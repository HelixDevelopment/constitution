# scripts/gates/cm_decision_layer_rule_delivered_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-29 |
| Last modified | 2026-12-29T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Paired §1.1 test of `CM-DECISION-LAYER-RULE-DELIVERED`: real data PASS; a core without the rule, a removed router pin and a removed path class FAIL; a missing core, router or control needle is BLIND; seventeen wrapper mutants must each be killed (two further no-op control mutants must survive).

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_decision_layer_rule_delivered_mutation_test.sh
```

## Output and exit codes
One `ok`/`FAIL` line per case, one `KILLED`/`SURVIVED` line per mutant, then a count line; exit 0 only when every case passes.

## Edge cases
The two control mutants (no-op edits) must survive; any other survivor is a failure. Writes only inside a `mktemp -d` directory with a fake HOME.

## Internal behaviour
Scratch roots are copies of `config/context`, the generated layer files and `scripts/context/*.py`.

## Related scripts
[cm_decision_layer_rule_delivered](cm_decision_layer_rule_delivered.md).

## Last verified
2026-12-29: 8 passed/killed, 0 failed (one direct run).

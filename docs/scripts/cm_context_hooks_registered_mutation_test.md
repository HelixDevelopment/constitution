# scripts/gates/cm_context_hooks_registered_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-29 |
| Last modified | 2026-12-29T14:00:00Z |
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
Paired §1.1 test of `CM-CONTEXT-HOOKS-REGISTERED` and of the installer's backup. 35 mutants in sandbox git copies: M1 drop one hook, M2 add `onFailure: block`, M3 wrong command path, M4 track a second file under `.claude/`, M5 mutate the ignore rule, M6 installer that overwrites the local file without a backup, M7 env mode row changed to `progressive`, M8 `disableAllHooks` added, M9 nested ignore un-anchored, R1-R10 the ten mutants of the round-1 review (undo, prepare, merge-proof and ignore faults), N1-N4/N6 eight round-2 mutants that run the whole installer suite on a mutated copy (internal crash rc 2, lock wait 300 s, incomplete last row accepted, staged-change refusal off, manifest name check off, context hooks copied, `--check` blind to a mode override, dual notice claims a block), the unmutated copy must pass first; O1-O5 own (gate equality off, undo post-prepare-edit check off, wrapper dual mask removed, table mask removed, nested probes removed, P1 strip_ctx drops operator hooks again, P1 strip filter off, P4 non-object local file accepted). The baseline gate and the baseline installer backup must pass first; a mutant identical to the original is reported as survived.

## Prerequisites
`bash`, `python3`, `git`.

## Usage examples
```bash
bash scripts/gates/cm_context_hooks_registered_mutation_test.sh
```

## Output and exit codes
`killed` / `SURVIVED` per mutant and `N killed, M survived`. Exit 0 only when none survived.

## Edge cases
Scratch under `CTX_WP10_SCRATCH` (default `/mnt/DATA1TB/claude-tmp-work/wp10`, else `TMPDIR`), removed on exit; a fake `HOME` is used.

## Internal behaviour
Settings mutants are JSON edits; M6 cuts the backup block out of a copy of the engine and checks that no byte-identical backup exists.

## Related scripts
[cm_context_hooks_registered](cm_context_hooks_registered.md), [install_context_hooks](install_context_hooks.md).

## Last verified
2026-12-29: 35 killed, 0 survived (round-4 review run).

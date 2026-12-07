# cm antimess level triggered loop mutation test — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T23:30:00Z |
| Status | active |
| Anchor | §11.4.233(B) |
| Script | `scripts/gates/cm_antimess_level_triggered_loop_mutation_test.sh` |

## Table of contents

- [Overview](#overview)
- [Sub-cases](#sub-cases)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts the §11.4.233 anti-mess control plane is LEVEL-TRIGGERED rather than edge-triggered: one declared sweep registry (`config/constitution_rules_sweep.tsv`) holds the check set, one runner (`scripts/verify-all-constitution-rules.sh`) executes it, and the runner is invoked from BOTH trigger classes — a standing cadence seam outside `scripts/gates/` and an in-repo pipeline seam under `scripts/lib/`. The two classes must resolve to DIFFERENT seams; one seam that both pulls and pipelines is one trigger, and one trigger is exactly the shape the clause rejects.

Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION in a
disposable scratch tree (§11.4.84). D43: the mutation changes the DATA the gate reads
— a registry row, a disposition, a sub-fact, a choice, a reconciler's git call —
never decoration, and never the ledger the gate consults.
## Sub-cases

The mutation list is in the script header and prints one `MUTATION-TEST:` line
per case plus a `MUTATION-TEST-SUMMARY: pass=N fail=M` line. A golden-GOOD case
precedes every mutation so a gate that fails everything cannot pass the harness.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_antimess_level_triggered_loop_mutation_test.sh [--root <project-root>]
```

`--root` exists so the §1.1 paired mutation test can point the gate at a scratch
tree; the default is the repository this file lives in.

## Prerequisites

`bash` 4+ with `grep`, `sed`, `awk`. Read-only: the gate writes nothing, runs no
`git` command and mutates no state.

## Related

- §11.4.233(B) — the clause;
- §11.4.233(A) — the catalogue the loop diffs;
- §11.4.32 — the sweep registry and its runner;
- §11.4.201(7)(b) / §11.4.273 — the control needle;
- §11.4.251 — one registry, never a fork;
- §11.4.96 — latent binding (the SKIP path).
- `scripts/gates/cm_antimess_level_triggered_loop_mutation_test.sh` — the §1.1 paired test.

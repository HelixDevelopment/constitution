# cm_action_prefix_system — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:40:00Z |
| Status | active |
| Anchor | §11.4.140 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Asserts that the §11.4.140 action-prefix system is real: `actions/registry.yaml` declares at least one action in its `actions:` section, every action block carries `version`, `namespaces`, `summary` and `expansion` (an incomplete row cannot expand deterministically), names are unique, the expansion engine exists and parses, and a live seam references that engine.

The verdict contract is the same in every branch: **0** PASS, **1** FAIL, **2**
BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3**
SKIP (the subject is genuinely absent — latent binding per §11.4.96, never PASS).
A control needle is consulted before any PASS or any empty-derived verdict, so a
blind instrument reports blindness rather than a clean zero (§11.4.201(7)(b),
§11.4.273).

## Prerequisites

- `bash` 4+ with `grep`, `sed`, `awk`.
- Read-only: the gate writes nothing and executes none of the commands it
  inspects.
- No network, no credentials, no database.

## Usage examples

```bash
# the default: judge the gate's own repository
bash scripts/gates/cm_action_prefix_system.sh

# judge another checkout
bash scripts/gates/cm_action_prefix_system.sh --root /path/to/project

# the paired §1.1 mutation test (proves the gate can FAIL)
bash scripts/gates/cm_action_prefix_system_mutation_test.sh
```

The gate reads only the `actions:` section — a sibling `subsystems:` name-only list is deliberately NOT counted, which is the measured false-positive its first version produced.

## Edge cases

- A duplicate action name FAILs: two rows under one name shadow each other silently.
- An engine nothing invokes FAILs (§11.4.196(F)); an engine that does not parse FAILs (§11.4.67).
- A registry with no `actions:` key BLINDs the gate, because the reader is not seeing the structure it claims to judge.

## Internal behaviour

A single `awk` pass walks the list-of-mappings shape: a new block starts at `- name:`, keys are collected at the next indentation level, and the block is emitted on the next start or at EOF. Completeness, duplicates and the block count are all derived from that one pass.

## Related scripts

- `actions/registry.yaml` — the single source of truth for the action set.
- `scripts/hooks/action_prefix_expand.sh` — the expansion engine whose invocation the gate requires.

- `scripts/gates/cm_action_prefix_system_mutation_test.sh` — the paired §1.1 mutation test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the
  gate together with its pair.

## Last verified

2026-12-07 — gate PASS against `main` of this repository; the paired mutation
test reports every sub-case GREEN.

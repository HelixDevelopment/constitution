# scripts/gates/cm_carrier_script_classes_mutation_test.sh — paired mutation test (WP5a follow-up F7)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T18:44:53Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §1.1 paired mutation test for `scripts/gates/cm_carrier_script_classes.sh`. It builds a four-script git work tree under `mktemp` and runs the gate on a correct classification (golden-good, must PASS), on a correct one with a decoy (an `only-names-path` script that greps its own output for a carrier name, must PASS), and on twelve mutations: a missing row, a stale row, `UNCLASSIFIED`, a class outside the closed set, a wrong WP5b verdict, an evidence line that names no carrier, an `only-names-path` script that copies a carrier, a duplicate row, an absent data file (BLIND), a tree that is not a git work tree (BLIND), a census that cannot find its needle file (BLIND), and a row with seven fields.

## Prerequisites

`bash`, `git`, `mktemp`. It sets `HOME` to a directory under its own temp tree.

## Usage examples

```bash
bash scripts/gates/cm_carrier_script_classes_mutation_test.sh
```

## Exit codes

`0` every case came out as expected; `1` a case did not; `2` setup failed.

## Edge cases

Each case prints one line. The temp tree is removed on exit through a `${W:?}`-guarded path.

## Related scripts

`scripts/gates/cm_carrier_script_classes.sh`.

## Last verified

2026-12-25T18:44:53Z: 14 of 14 cases (evidence under `docs/qa/ctx_wp5b_f7/`).

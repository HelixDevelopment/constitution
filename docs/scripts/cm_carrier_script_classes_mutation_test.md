# scripts/gates/cm_carrier_script_classes_mutation_test.sh — paired mutation test (WP5a follow-up F7)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T21:41:55Z |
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

The §1.1 paired mutation test for `scripts/gates/cm_carrier_script_classes.sh`. It builds a nine-file git work tree (readers, a writer, a generator, a namer, a helper user, a tests/ file, a skills/ file, a docs/ decoy and a reader that names no carrier but its list) under `mktemp` and runs the gate on a correct classification (golden-good, must PASS), on correct ones that hold decoys (golden-FALSE: `find -name`, a quoted grep pattern; `--list-adapt` on a good table), and on thirty mutations (each must FAIL or go BLIND as stated). Round 2 adds: a grep or head read in an `only-names-path` file, a writer or generator marked `none`, each of the four control needles (fabricated path, `cm_anchor_block_integrity.sh`, `progressive/validate_structure.py`, `render-governance-twins.sh`), a bare-word `carrier_body` claimed as `adapted-wp5a`, a real reader relabelled `test-fixture` or `consumer`, a code file and a bare-name list outside the six directories with no row, and `--list-adapt` on a defective table.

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

2026-12-25T21:41:55Z: 33 of 33 cases (G1 to G3, M1 to M30; evidence under `docs/qa/ctx_wp5b_f7/`). The eight gate mutants of the round-2 review are each killed by at least one case.
# `scripts/gates/cm_wizard_ui_block_consistent.sh` — CM-WIZARD-UI-BLOCK-CONSISTENT

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Pre-build gate refusing a tree in which `scripts/setup.sh`'s inline copy of the
output convention has drifted from the canonical `scripts/lib/wizard_ui.sh`
(CON-651). It delegates to the one tool that owns the comparison
(`sync_wizard_ui_block.sh --check`) rather than re-deriving a second diff.

## Prerequisites

`bash` >= 4.2.

## Usage examples

```bash
bash scripts/gates/cm_wizard_ui_block_consistent.sh
bash scripts/gates/cm_wizard_ui_block_consistent.sh --root DIR
```

## Edge cases

* `0` PASS — the copies are identical.
* `1` FAIL — a target carries a different block; the fix command is printed.
* `2` BLIND — the checker or the canonical library cannot be read. **Never a pass**:
  an instrument that cannot decide must not report success.

## Internal behaviour

Read-only. Runs the checker with `--check` and maps its three-way result onto the
gate vocabulary.

## Related scripts

* `scripts/lib/sync_wizard_ui_block.sh` (the checker)
* `scripts/gates/cm_wizard_ui_block_consistent_mutation_test.sh` (paired §1.1)

## Last verified

2026-12-05 — gate PASS; paired mutation test 5/5 mutants killed.

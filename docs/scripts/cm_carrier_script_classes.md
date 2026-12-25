# scripts/gates/cm_carrier_script_classes.sh — CM-CARRIER-SCRIPT-CLASSES (WP5a follow-up F7)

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

Checks that every tracked file under `scripts/` that names a governance carrier (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) by literal name has exactly one row in `config/context/carrier_script_classes.tsv`. A row has a closed class (`reads-carrier-text`, `writes-carrier`, `generator`, `only-names-path`, `test-fixture`), a target (`canonical-root`, `consumer`, `fixture`, `none`), a WP5b verdict (`adapt`, `adapted-wp5a`, `none`) and an evidence line that names a carrier. The WP5b verdict is derived, not typed: a script that reads, writes or generates the root carriers is `adapted-wp5a` if it already uses `carrier_body` and `adapt` if not; every other row is `none`. `UNCLASSIFIED` fails. The `adapt` rows are the scripts WP5b must change before a root carrier body can be a pointer; `--list-adapt` prints them.

## Prerequisites

`bash`, `awk`, `git`, `grep`, `mktemp`. The root must be a git work tree (the census is `git ls-files`).

## Usage examples

```bash
bash scripts/gates/cm_carrier_script_classes.sh
bash scripts/gates/cm_carrier_script_classes.sh --list-adapt
bash scripts/gates/cm_carrier_script_classes.sh --root /path/to/tree --tsv /path/to/classes.tsv
```

## Exit codes

`0` PASS; `1` FAIL (a missing, stale, duplicate, malformed or UNCLASSIFIED row, a derived verdict that disagrees, an evidence line that names no carrier, or an `only-names-path` script with a code line that copies, cats, seds, hashes, compares or opens a carrier); `2` BLIND (no data file, not a git work tree, empty census, or a control needle failed: a known carrier-naming file was not found, or a fabricated path was); `64` usage.

## Edge cases

The census is a literal-name grep over `scripts/`. It does not cover `tests/`, `skills/`, `plugins/`, `.pi/` or `templates/`, and it does not see a script that reaches a carrier only through a config list (for example `config/anchor_block_carriers.tsv`) or through `carrier_body` without naming it. The floor check only looks at `.sh` and `.py` rows. Classes of `only-names-path` and `test-fixture` rows were assigned from the naming lines, not from a full read of each file; the floor check catches a code line that reads a carrier, not every way a script might.

## Related scripts

`scripts/gates/cm_carrier_script_classes_mutation_test.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/gates/cm_thin_carrier_delivery.sh`.

## Last verified

2026-12-25T18:44:53Z: gate PASS on the real tree (226 files), mutation test 14 of 14 cases (evidence under `docs/qa/ctx_wp5b_f7/`).

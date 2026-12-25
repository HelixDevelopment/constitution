# scripts/gates/cm_carrier_script_classes.sh — CM-CARRIER-SCRIPT-CLASSES (WP5a follow-up F7)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T19:18:21Z |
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

Checks that every tracked file under `scripts/`, `tests/`, `skills/`, `plugins/`, `.pi/` or `templates/` that names a governance carrier (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) by literal name, or reaches carriers through a carrier list (`carrier_forms`, `anchor_block_carriers`, `canonical_mirror_lockstep`, `carriers/full`, `carrier_body`, `agent_carriers`), has exactly one row in `config/context/carrier_script_classes.tsv`. A row has a closed class (`reads-carrier-text`, `writes-carrier`, `generator`, `only-names-path`, `test-fixture`), a target (`canonical-root`, `consumer`, `fixture`, `none`), a WP5b verdict (`adapt`, `adapted-wp5a`, `none`) and an evidence line that names a carrier or a carrier list. The WP5b verdict is derived, not typed: a file that reads, writes or generates the root carriers (the carriers of this repository, also when a consumer sees them as its constitution submodule) is `adapted-wp5a` if it already uses `carrier_body` and `adapt` if not; every other row is `none`. `UNCLASSIFIED` fails. The `adapt` rows are the scripts WP5b must change before a root carrier body can be a pointer; `--list-adapt` prints them.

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

The census is a grep over the tracked files of six directories for a literal carrier name or one of the carrier-list words above. Not covered: a file that reaches a carrier only by calling an already-classified library (for example `scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`); the library row stands for its callers, and the roughly 25 such callers found were not given rows. Other config lists (`config/covenant_propagation_exclusions.tsv`, `config/delivery.conf`) hold path globs or shared file names, not a carrier list, and are not read as one. Files outside the six directories (for example `docs/`) are ignored. The floor check only looks at `.sh` and `.py` rows. Classes of `only-names-path` and `test-fixture` rows were assigned from the naming lines plus a search for copies of the real root carriers, not from a full read of each file; the floor check catches a code line that reads a carrier, not every way a file might. A `tests/` file that copies the real root carriers into a sandbox is classed `reads-carrier-text` (the copy is a read) even where it is not shown that the sandbox consumer reads their text. `docs/qa/ctx_wp5b_f7/thin_carrier_red_runs.tsv` holds the runs on a scratch copy with thin carriers.

## Related scripts

`scripts/gates/cm_carrier_script_classes_mutation_test.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/gates/cm_thin_carrier_delivery.sh`.

## Last verified

2026-12-25T19:18:21Z: gate PASS on the real tree (305 files), mutation test 18 of 18 cases, and 5 of the `adapt` rows turned RED on a scratch copy with thin carriers (evidence under `docs/qa/ctx_wp5b_f7/`).

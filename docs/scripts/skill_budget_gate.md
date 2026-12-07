# skill_budget_gate.sh — CM-SKILL-SURFACE-BUDGET

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:00:00Z |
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

The gate that makes an expensive skill surface break **loudly** instead of silently. The per-turn cost
of the available-skills list depends on two things the project does not control: how many skills are
active, and whether the platform renders them **name-only** or **name + description**. Measured on this
host (2026-09-07, claude 2.1.263) over a 955-skill pool: name-only ~29 KB (~7.3K tokens/turn),
name+description ~423 KB (~106K tokens/turn).

So the gate budgets **both render modes**. That is the whole design: a project can be safe today and one
upstream release away from catastrophe, and a gate that only checked the current mode would certify a
surface that blows up under the eager render.

## Prerequisites

`bash` and the sibling `skill_activation_lib.sh` (sourced). A project root, defaulting to `$PWD`.

## Usage examples

```bash
bash scripts/skill_activation/skill_budget_gate.sh
bash scripts/skill_activation/skill_budget_gate.sh /path/to/project
HELIX_SKILL_BUDGET_NAME_BYTES=2048 HELIX_SKILL_BUDGET_DESC_BYTES=16384 \
  bash scripts/skill_activation/skill_budget_gate.sh
```

Exit `0` PASS · `1` FAIL with an explicit reason. Never silent.

## Edge cases

**Both limits are project instantiation data.** `HELIX_SKILL_BUDGET_NAME_BYTES` (default 4096) and
`HELIX_SKILL_BUDGET_DESC_BYTES` (default 24576) exist so a consumer sets its own budget rather than
inheriting a number that happens to suit this host.

**The description budget is deliberately larger and still much smaller than the cliff.** 24 KB is
roughly the point at which a description-eager render stops being cheap; it is not a target to fill.

**Failing on the eager estimate is not a false positive.** The measured cliff is exactly the case this
gate exists to catch, so a projection over budget fails even when the current name-only surface is
small.

**An empty active set passes.** A project with nothing active has nothing to budget; the gate reports
the measured bytes so the number is visible rather than merely tolerated.

## Internal behaviour

The script sources the library, resolves the project root, takes the active directory
(`sa_active_dir`), and measures the render surface in both modes — the name list, and the name list plus
each skill's `description` front-matter field. Each measured total is compared against its limit; a
breach prints the mode, the measured bytes and the limit before exiting `1`.

## Related scripts

`skill_activation_lib.sh` (the paths and catalogue it measures) · `skill_activate.sh` (the CLI that
changes the active set) · `test_skill_activation.sh` (proves the gate can fail).

## Last verified

2026-11-04.

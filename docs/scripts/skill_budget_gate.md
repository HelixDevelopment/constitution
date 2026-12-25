# skill_budget_gate.sh — CM-SKILL-SURFACE-BUDGET

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T21:29:34Z |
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

Exit `0` PASS · `1` FAIL (a budget is exceeded, with the reason) · `2` BLIND (see below). Never silent. The report names
the root it used, the entries found, the active skills, the entries that are not active, both render sizes, and
what it does not count.

## Edge cases

**Both limits are project instantiation data.** `HELIX_SKILL_BUDGET_NAME_BYTES` (default 4096) and
`HELIX_SKILL_BUDGET_DESC_BYTES` (default 24576) exist so a consumer sets its own budget rather than
inheriting a number that happens to suit this host.

**The description budget is deliberately larger and still much smaller than the cliff.** 24 KB is
roughly the point at which a description-eager render stops being cheap; it is not a target to fill.

**Failing on the eager estimate is not a false positive.** The measured cliff is exactly the case this
gate exists to catch, so a projection over budget fails even when the current name-only surface is
small.

**BLIND (exit 2), WP7.** Before, a root with no `.claude/skills` printed 0 skills and PASS, the same output as a project
with a minimal core. Now exit 2 when the root is not a directory, `.claude/skills` is missing, is not a directory or
cannot be read, a skill subdirectory cannot be searched, a `SKILL.md` exists but cannot be read (the count would be too low silently), or
a limit variable is not a non-negative integer (the gate cannot compare against it). Before it counts, the gate
runs its own counter on a scratch directory holding two linked skills, one of them with a folded block-scalar description, and on an empty directory, and checks the exact
byte totals as well as the count (name-only 15 B, name+description 38 B; empty 0 B); a counter that fails is BLIND. The named wrapper [cm_skill_surface_budget](cm_skill_surface_budget.md) turns an absent
directory into SKIP (3), never PASS.

**What is not counted.** Only the entries of `<root>/.claude/skills`. Plugin skills, user-scope skills
(`~/.claude/skills`) and built-in skills are listed by a real session and are not counted; the gate prints that
line every time. The number of plugin skills is not known to the gate: the session list in the evidence directory
(`docs/qa/ctx_wp7/README.md`) states what was and was not compared.

**Units and description forms.** Sizes are BYTES (the counter runs with `LC_ALL=C`; 10 Cyrillic letters are 20 B whatever the caller's locale).
A `description:` given as a YAML block scalar (`>`, `>-`, `|`, `|-`) is measured from its indented lines (folded: joined with one space; literal: joined with newlines; a final newline is not counted). A plain
multi-line (continued) scalar and quoted scalars are not parsed: the raw first line is measured, quotes included. Two of this repository's own skills use the block form.

**An empty active set passes** when the directory is readable. A project with nothing active has nothing to budget; the gate reports
the measured bytes so the number is visible rather than merely tolerated.

## Internal behaviour

The script sources the library, resolves the project root, takes the active directory
(`sa_active_dir`), and measures the render surface in both modes — the name list, and the name list plus
each skill's `description` front-matter field. Each measured total is compared against its limit; a
breach prints the mode, the measured bytes and the limit before exiting `1`.

## Related scripts

[cm_skill_surface_budget](cm_skill_surface_budget.md) (the named gate site) · [test_skill_budget_gate](test_skill_budget_gate.md) · [test_skill_budget_gate_mutation](test_skill_budget_gate_mutation.md) · `skill_activation_lib.sh` (the paths and catalogue it measures) · `skill_activate.sh` (the CLI that
changes the active set) · `test_skill_activation.sh` (proves the gate can fail).

## Last verified

2026-11-04. 2026-12-24: BLIND exit, control needle and entry report added (WP7). Round 2 (review of PR #140): non-numeric limit, unsearchable subdirectory and block-scalar descriptions handled, exact-byte and boundary tests, byte units; counts are in docs/qa/ctx_wp7/README.md.

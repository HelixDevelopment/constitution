# cm_opendesign_ui_system_mutation_test.sh — the §1.1 proof for BOTH §11.4.162 gates at once

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for two gates: `cm_opendesign_ui_system.sh` (`CM-OPENDESIGN-UI-SYSTEM`) and
`cm_covenant_114_162_propagation.sh` (`CM-COVENANT-114-162-PROPAGATION`), both under §11.4.162.

It plants one violation per gate and requires each to FAIL, then requires each to PASS on a clean
fixture:

| Gate | Planted violation | Required |
| --- | --- | --- |
| `CM-COVENANT-114-162-PROPAGATION` | a carrier (`CLAUDE.md`) **missing** the `11.4.162` literal | FAIL |
| `CM-OPENDESIGN-UI-SYSTEM` | a theme source with a **hardcoded hex** and **no token file**, plus a **light-only** (no dark) variant | FAIL |

The pair only passes when **both** gates FAIL-on-mutation AND PASS-on-clean. Testing them together is
deliberate: §11.4.162's design-token mandate has a propagation half (the anchor reaches every carrier)
and a mechanism half (the tokens are actually used, in both themes). A pair that tested only one would
leave the other free to be decoration.

The hardcoded-hex + no-token-file fixture is the exact §11.4.162 failure: a palette that exists in code
but not in the token source, so it cannot be themed. The light-only variant is the second: §11.4.162
requires both themes, and a UI that only defines one is a partial implementation presented as complete.

## Prerequisites

`bash` and the two sibling gate scripts. Both are driven through environment variables, not hardcoded
paths (§11.4.28). Creates and removes a temp fixture dir under `$TMPDIR` (trap-cleaned). No network, no
commit, no mutation of the real tree.

## Usage examples

```bash
bash scripts/gates/cm_opendesign_ui_system_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `✅ META PASS — both §11.4.162 gates FAIL-on-mutation AND PASS-on-clean` |
| `1` | `❌ META FAIL — a §11.4.162 gate is a bluff (did not FAIL on mutation OR failed clean)` |
| `2` | environment error — a gate script is missing |

House convention including `2`. The clean fixture also exercises the **SKIP-vs-PASS** boundary
(§11.4.3): a project with no theme at all is SKIP, not PASS, and not a violation.

## What a FAIL means, and the top three causes

1. **The UI-system gate passed the light-only fixture** — a missing dark theme is accepted, so every
   OpenDesign consumer can ship a single-theme UI while the gate reports compliance.
2. **The UI-system gate passed the hardcoded-hex fixture** — colours in code with no token source. That
   is the whole §11.4.162 defect: unthemeable UI that reviews as styled.
3. **The propagation gate passed a carrier missing `11.4.162`** — the anchor reaches only some carriers,
   which is the §11.4.227(B) class this family exists to close.

## Related scripts

- `scripts/gates/cm_opendesign_ui_system.sh`, `scripts/gates/cm_covenant_114_162_propagation.sh` — the two gates.
- `scripts/gates/cm_covenant_114_162_propagation_mutation_test.sh` — the family-shared mutation harness for the propagation half alone.
- `Constitution.md` §1.1, §11.4.162, §11.4.216, §11.4.3, §11.4.227(B).

## Last verified

2026-12-05T04:50:00Z — read directly from `scripts/gates/cm_opendesign_ui_system_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.

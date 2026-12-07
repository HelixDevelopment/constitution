# cm_decisions_override_valid_mutation_test.sh — the §1.1 proof that a hand-weakened decision override is refused

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:37:00Z |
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

The paired mutation for `cm_decisions_override_valid.sh` (`CM-DECISIONS-OVERRIDE-VALID`). The gate
asserts that the project's decisions-override file, and the managed block the wizard writes into
it, is one the wizard itself produced or validated — not a hand-edited weakening. The defect it
closes is an operator (or an agent) quietly lowering a decision threshold by editing the file the
gate reads.

The baseline establishes the gate's own four outcomes, and the test asserts each by name:

| Baseline case | Gate rc |
| --- | --- |
| golden-good project | `0` PASS |
| weakening project | `1` FAIL |
| hand-edited project | `1` FAIL |
| no override file | `3` SKIP |
| stale managed block with no file | `1` FAIL |

Then each mutant copies the **real wizard** (`constitution_decisions.sh`) into a `mktemp` dir,
breaks one rule, and the gate — pointed at the mutant through `DECISIONS_CLI` — must not pass a
bad project.

## Prerequisites

`bash`, `mktemp`, the real wizard `scripts/decisions/constitution_decisions.sh`, and the gate. The
real wizard is never modified: each mutant is a copy, and the gate is re-pointed at it with
`DECISIONS_CLI=...`.

## Usage examples

```bash
bash scripts/gates/cm_decisions_override_valid_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutant killed and every baseline case correct |
| `1` | otherwise |
| `-` | **no environment/BLIND code** |

**Finding — two vocabularies in one script.** This test's *own* contract is `0`/`1`, but the gate
it drives uses `0`/`1`/`3`, where `3` is SKIP (no override file). The gate's `3` is correct and
deliberate — it matches `cm_codegraph_mcp_health.sh` and `cm_helix_deps_manifest_present.sh` — but
a consumer that assumes the house `2` for BLIND will read a SKIP as a failure. Reported to the
conductor as a documentation hazard, not a defect.

## What a FAIL means, and the top three causes

1. **A weakening mutant survived** — the gate is validating the file's *shape* rather than whether
   the wizard produced it. Every threshold the file carries is then advisory.
2. **The "no file" baseline returned something other than `3`** — SKIP collapsed into PASS or FAIL.
   Either reads a legitimate not-configured project as healthy or as broken.
3. **A mutant survived only because `DECISIONS_CLI` did not take effect** — the gate fell back to
   the real wizard. Check the `??` line the harness prints; a mutant that never ran is a
   false-negative pass of the *test*.

## Related scripts

- `scripts/gates/cm_decisions_override_valid.sh` — the gate.
- `scripts/gates/cm_decisions_wizard_safety_mutation_test.sh` — the sibling pair for the wizard's own safety rules.
- `scripts/decisions/constitution_decisions.sh` — the wizard.
- `Constitution.md` §1.1, §11.4.285, §11.4.284.

## Last verified

2026-12-05T03:37:00Z — read directly from
`scripts/gates/cm_decisions_override_valid_mutation_test.sh` (lines 1–8 and the `want`/`killed` helpers). Not executed here.

# cm_feature_directive_mutation_test.sh — the §1.1 proof for the FEATURE directive, including its decoupling and delegation invariants

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:47:00Z |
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

The paired mutation for `cm_feature_directive.sh` (`CM-FEATURE-DIRECTIVE`, §11.4.213). The gate
asserts the `FEATURE` reporting directive is registered, expands at runtime, schedules rather than
executes, delegates to the shared `report_item.sh`, appends to the durable feature queue, and carries
no consumer project literal.

Eight mutations plus a control. Every mutation is applied to a **copy** in a temp dir and the gate is
pointed at the copies via `--lib`, `--registry` and `--engine`, so the real tree is never mutated —
§11.4.84 quiescence by construction, with no in-place edit and no trap-restore race.

| Case | Mutation | Section that must FAIL |
| --- | --- | --- |
| `CTRL` | pristine copies | PASS (baseline) |
| `M1` | registry with the `FEATURE` action row removed | PRESENCE |
| `M2` | `single_colon_registered_only` flipped to false (a prose `feature: ...` would then be questioned) | PRESENCE |
| `M3` | the `single_colon` branch stripped from the python parse path | FUNCTIONAL — `FEATURE:` stops expanding |
| `M4` | a hardcoded track checkout path injected into the engine | DECOUPLING |
| `M5` | the engine's delegation to `report_item.sh` replaced with a stub | DELEGATION — reimplementation risk |
| `M6` | the engine's `feature_queue.md` append removed | QUEUE — a scheduled request could be dropped |
| `M7` | the "EXECUTED LATER" scheduling-not-synchronous framing stripped from the expansion | SCHEDULING-NOT-SYNCHRONOUS |
| `M8` | a syntax-error line appended to the engine | ENGINE parseability (`bash -n` **and** `sh -n`) |

`M5`/`M6` are the two that protect the operator's actual request. `M5` catches a second, divergent
tracker-push implementation — the §11.4.213 anti-bluff requirement that the directive invoke the
*same* `report_item.sh` engine — and `M6` catches a directive that claims to schedule a research
item and then loses it, which §11.4.197 forbids.

## Prerequisites

`bash`, `sh`, `sed`, `python3`, and the sibling gate. Creates and removes a temp fixture dir under
`$TMPDIR` (trap-cleaned on `EXIT`). No network, no commit, no mutation of the real lib / registry /
engine.

## Usage examples

```bash
bash scripts/gates/cm_feature_directive_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutation made the named section FAIL and `CTRL` PASSed |
| non-zero (`RC`) | `FAIL (gate is a BLUFF for >=1 mutation)` |
| `-` | **no explicit environment/BLIND code beyond `RC`** |

The verdict is printed as `cm_feature_directive_mutation_test: FAIL (gate is a BLUFF for >=1
mutation)` to stderr and the process exits `"$RC"`. **Finding:** because the env-error path shares
`RC` with the bluff path, a missing `python3` reads as "the gate is a bluff". Reported to the
conductor.

## What a FAIL means, and the top three causes

1. **`M5` or `M6` passed** — the directive reimplements the tracker push, or loses the queue append.
   Either means a scheduled `FEATURE` request can be dropped or double-tracked.
2. **`M4` passed** — a project literal is inside the engine, so §11.4.28 decoupling is broken and the
   engine stops being reusable by another consumer.
3. **`M2`/`M3` passed** — the single-colon form stops being registered-action-only, and every
   sentence shaped like `feature: ...` becomes a question (§11.4.202(1)).

## Related scripts

- `scripts/gates/cm_feature_directive.sh` — the gate.
- `scripts/reporting/report_item.sh` — the shared item-creation engine the directive must delegate to.
- `docs/scripts/cm_feature_directive.md` — the gate's own guide.
- `Constitution.md` §1.1, §11.4.213, §11.4.202, §11.4.197, §11.4.84.

## Last verified

2026-12-05T03:47:00Z — read directly from `scripts/gates/cm_feature_directive_mutation_test.sh`
(lines 1–45 and the tail). Not executed here.

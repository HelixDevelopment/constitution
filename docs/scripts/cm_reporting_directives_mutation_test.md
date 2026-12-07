# cm_reporting_directives_mutation_test.sh — the §1.1 proof for BUG / ISSUE / TASK, including that prose must NOT be questioned

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:59:00Z |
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

The paired mutation for `cm_reporting_directives.sh` (`CM-REPORTING-DIRECTIVES`, §11.4.202). The gate
asserts the reporting-directive system: the three actions are registered, they expand at runtime, the
**single-colon form is registered-action-only** (so ordinary prose is a no-op, not a question), the sync
engine does not fake a tracker push, and the engine carries no project literal.

Every mutation is applied to a **copy** in a temp dir and the gate is pointed at the copies via
`--lib`/`--registry`/`--engine`, so the real tree is never mutated — §11.4.84 quiescence **by
construction**: no in-place edit, no trap-restore race, no risk of residue being committed.

| Case | Mutation | Section that must FAIL |
| --- | --- | --- |
| `CTRL` | pristine copies | PASS (baseline — without it every FAIL below is meaningless) |
| `M1` | the `BUG` action row removed from the registry | PRESENCE |
| `M2` | `single_colon_registered_only` flipped to false | PRESENCE — prose `bug: …` would then be questioned |
| `M3` | the `single_colon` branch stripped from the python parse path | FUNCTIONAL — `BUG:` stops expanding |
| `M4` | the registered-only **NO-OP** branch removed from the lib | FUNCTIONAL — `NOTE:` starts ASKing |
| `M5` | the engine's honest-skip reasons replaced by an unconditional tracker PASS | NO-FAKED-PUSH |
| `M6` | a project literal injected into the engine | DECOUPLING |

`M4` is the subtle one and the reason this pair matters. §11.4.202(1) makes the single-colon form
**registered-action-only** precisely so that `TODO:`, `WARNING:` and `FIXME:` in ordinary prose are
no-ops. Removing the NO-OP branch turns every such sentence into a clarifying question — a behaviour
change that no marker-presence check would notice.

`M5` is the anti-bluff core: a missing tracker client must be reported as an honest skip with a
machine-readable reason, never as a PASS.

## Prerequisites

`bash`, `sh`, `sed`, `python3`, and the sibling gate. Creates and removes a temp fixture dir under
`$TMPDIR` (trap-cleaned). No network, no commit, no mutation of the real lib / registry / engine.

## Usage examples

```bash
bash scripts/gates/cm_reporting_directives_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutation made its named section FAIL and `CTRL` PASSed |
| non-zero (`RC`) | `cm_reporting_directives_mutation_test: FAIL (gate is a BLUFF for >=1 mutation)` on stderr |
| `-` | **no distinct environment code** — an env failure shares `RC` with the bluff verdict |

**Finding — same shape as `cm_feature_directive_mutation_test.sh`:** a missing `python3` reads as "the
gate is a bluff". Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`M4` survived** — ordinary prose like `TODO:` becomes a question. That is a session-wide behaviour
   regression caused by a one-line deletion in a parser.
2. **`M5` survived** — the engine fakes a tracker push. §11.4.202(4) forbids exactly this, and a PASS
   recorded without a real exit-0 push is an integration-layer bluff.
3. **`M6` survived** — a project literal in the engine, so §11.4.202(5) decoupling is broken and the
   engine cannot be inherited by reference.

## Related scripts

- `scripts/gates/cm_reporting_directives.sh` — the gate.
- `scripts/reporting/report_item.sh` — the shared item-creation engine (§11.4.202(5)).
- `scripts/gates/cm_feature_directive_mutation_test.sh` — the sibling for the `FEATURE` directive, same shape.
- `Constitution.md` §1.1, §11.4.202, §11.4.140, §11.4.84.

## Last verified

2026-12-05T04:59:00Z — read directly from `scripts/gates/cm_reporting_directives_mutation_test.sh`
(lines 1–30 and the tail). Not executed here.

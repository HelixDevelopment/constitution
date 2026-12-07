# cm_guard_class_p_not_overridable_mutation_test.sh — the §1.1 proof that class P cannot be waived

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:13:00Z |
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

The paired mutation for `cm_guard_class_p_not_overridable.sh`. That gate asserts one sentence from
§11.4.287: a **class P** finding — a destructive command aimed at a protected path — is **never**
overridable, and the audited `# guardrails:allow <reason>` marker does not downgrade it.

Three behavioural mutations, each applied to an **out-of-repo copy** of the guard (the tracked file is
never edited, and its checksum is asserted unchanged):

| Id | Mutation | Required |
| --- | --- | --- |
| `M1` | honour the allow marker for class P | gate MUST FAIL |
| `M2` | never block anything | gate MUST FAIL |
| `M3` | block class H even **with** the marker | gate MUST FAIL |

The three are chosen to close three different gaming channels. `M1` is the obvious one. `M2` catches a
gate that has been neutered into always allowing. `M3` is the one that matters most for correctness:
it kills a gate that only checks class P — because such a gate would leave class H (overridable)
permanently blocked, and an over-refusing guard is worked around until it is deleted
(§11.4.201(1)).

## Prerequisites

`bash`, `sha256sum`, the guard `scripts/hooks/guard-destructive-paths.py` (or the guard entry the
gate names), and the gate. The mutation copies live under a temp dir outside the repo.

## Usage examples

```bash
bash scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-GUARD-CLASS-P-NOT-OVERRIDABLE is a genuine (non-bluff) gate` |
| `1` | a mutation survived, or the tracked guard changed during the run |
| `-` | **no environment/BLIND code** |

The verdict is the shell status of `[ "$fail" -eq 0 ]`, so the last line is
`mutation test: ok=<n> fail=<n>`. Note the tracked-guard checksum is part of the same `fail` counter:
a working-tree violation and a surviving mutant are reported identically.

## What a FAIL means, and the top three causes

1. **`M1` survived** — the allow marker downgrades class P. This is the single most serious possible
   defect in the §11.4.287 surface: a recursive delete of a home directory becomes waivable by
   writing a comment.
2. **`M3` survived** — the guard blocks class H even with a valid marker, so every legitimate
   overridable case is refused and operators will reach for `--no-verify`-class workarounds.
3. **`tracked guard changed`** — a mutation wrote in place. That is a working-tree violation under
   §11.4.84, not a test result, and it invalidates the run.

## Related scripts

- `scripts/gates/cm_guard_class_p_not_overridable.sh` — the gate.
- `scripts/hooks/guard-destructive-paths.py`, `scripts/lib/safe_rm.sh` — the guard and the runtime helper.
- `docs/scripts/cm_guard_class_p_not_overridable.md` — the gate's own guide.
- `Constitution.md` §11.4.287, §1.1, §11.4.201(1), §11.4.84.

## Last verified

2026-12-05T04:13:00Z — read directly from
`scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh` (lines 1–9 and the tail). Not
executed here.

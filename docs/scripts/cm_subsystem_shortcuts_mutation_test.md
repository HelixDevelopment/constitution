# cm_subsystem_shortcuts_mutation_test.sh — the §1.1 proof that the shortcut lookup is not a grep-only bluff

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:10:00Z |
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

The paired mutation for `cm_subsystem_shortcuts.sh` (`CM-SUBSYSTEM-SHORTCUTS`, the §11.4.140
sub-system-shortcut extension). The gate asserts sub-system shortcuts are registered, wired into the
prompt expander, honour the grammar, and actually resolve at run time.

Each mutation is applied to a **copy** of the real lib/registry in a temp dir, and the gate is pointed at
the copies via `--lib`/`--registry` — the real tree is never mutated (§11.4.84 quiescence **by
construction**: no in-place edit, no trap-restore race).

| Case | Mutation | Section that must FAIL |
| --- | --- | --- |
| `CTRL` | pristine copies | PASS (baseline) |
| `M1` | the `subsystems:` block stripped from the registry | PRESENCE |
| `M2` | the `apx_lookup_subsystem` **call** renamed away inside `apx_expand_prompt` | WIRING, plus FUNCTIONAL catalogue/discovery |
| `M3` | a **lowercase alias** injected into the registry | GRAMMAR-HONOUR |
| `M4` | `apx_lookup_subsystem()` neutered to `return 1` **while the WIRING call stays present** | FUNCTIONAL |

`M4` is the case that makes this suite meaningful and the header says so: with the call still present and
the function returning nothing, a grep-only gate would report WIRING PASS. Only a runtime check catches
it — the §11.4.108 layer-2-versus-layer-3 distinction, tested directly.

`M2` and `M3` cover the two other failure shapes: a registered subsystem that is never consulted, and an
alias that violates the declared grammar (which matters because the grammar is what keeps shortcut
expansion from swallowing ordinary prose).

## Prerequisites

`bash`, `sh`, `sed`, `awk`, and the sibling gate. Parses clean under `bash -n` **and** `sh -n`
(§11.4.67). Creates and removes a temp fixture dir under `$TMPDIR` (trap-cleaned). No network, no commit,
no mutation of the real lib/registry.

## Usage examples

```bash
bash scripts/gates/cm_subsystem_shortcuts_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved as required (`✅`) |
| `1` | `❌ META FAIL: CM-SUBSYSTEM-SHORTCUTS failed the §1.1 discriminator` |
| `-` | **no environment/BLIND code** — a missing `sed` or an unwritable temp root reads as a case failure |

## What a FAIL means, and the top three causes

1. **`M4` survived** — the gate is grep-only. The lookup function can be a stub returning nothing and the
   gate still reports WIRING PASS, which is the §11.4.108 source-present/runtime-broken gap.
2. **`M1` or `M2` survived** — a registry with no `subsystems:` block, or an expander that never calls the
   lookup, is accepted. Shortcuts then appear documented and do nothing.
3. **`M3` survived** — a lowercase alias is accepted, so the grammar that keeps expansion from firing on
   prose is unenforced (compare `CM-REPORTING-DIRECTIVES`'s single-colon rule).

## Related scripts

- `scripts/gates/cm_subsystem_shortcuts.sh` — the gate.
- `scripts/gates/cm_reporting_directives_mutation_test.sh`, `cm_feature_directive_mutation_test.sh` — the neighbouring §11.4.140 registry pairs.
- `scripts/action_prefix_lib.sh`, `scripts/action_prefix.sh` — the lib and registry that are copied and mutated.
- `Constitution.md` §1.1, §11.4.140, §11.4.108, §11.4.84.

## Last verified

2026-12-05T05:10:00Z — read directly from `scripts/gates/cm_subsystem_shortcuts_mutation_test.sh`
(lines 1–32 and the tail). Not executed here.

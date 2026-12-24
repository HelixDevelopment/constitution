# test_multitrack_native_first_fallback.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T03:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What each mode proves](#what-each-mode-proves)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.196 / §11.4.111 / §11.4.115 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_native_first_fallback.sh`

## Overview

Proves that `_next_available_alias` in
[`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) selects a
**native** alias whenever ANY non-cooled native exists — regardless of roster file
order — and drops to a provider only when every native is cooled or excluded.

The load-bearing invariant is the **class partition** (`for class in native
provider`), not roster position. A reordered config must not be able to promote a
provider over a healthy native.

## Prerequisites

- POSIX `sh`, `bash`, `sed`, `awk`, `mkdir`, `date`.
- Fully hermetic: isolated `MT_ALIAS_DIR` per scenario, a temp tracks-only config,
  injected `MT_ALIAS_ROSTER`. No live registry, no rebind side effect, no network.

## How to run

```text
RED_MODE=1 sh test_multitrack_native_first_fallback.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_native_first_fallback.sh   # GREEN
```

## What each mode proves

- **RED (`1`)** — runs the native-first scenario against a MUTATED copy whose class
  order is flipped to `provider native` (the exact pre-fix defect) and asserts a
  PROVIDER wins while a native is healthy. A RED that fails to reproduce is a FAIL.
- **GREEN (`0`)** — asserts a native wins on the real orchestrator; asserts the
  provider-fallback scenario (all natives cooled + the limiter excluded) resolves
  to the first provider; and re-runs the §1.1 mutation self-check so the GREEN run
  itself proves the guard catches the negation.

## Exit codes and evidence

| Code | Meaning |
| --- | --- |
| `0` | the selected role's assertions hold |
| `1` | a FAIL |
| `2` | harness setup error |

Evidence (exit codes + captured orchestrator output per scenario) under
`qa-results/multitrack_native_first_resume/<UTC>/`.

## Edge cases and failure modes

- **The roster is injected, so this proves SELECTION, not live quota.** Real
  per-subscription limit behaviour needs live tokens (an operator-scheduled
  acceptance window) and is deliberately out of scope.
- The mutation marker `>>MT_ALIAS_MUT_NATIVE_FIRST` must survive refactors of the
  orchestrator, or the RED leg silently degrades into a no-op mutation — which
  would make the RED assertion vacuously true.
- Deterministic (§11.4.50); no live registry or rebind side effect is created.

## Related scripts

- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) —
  `_next_available_alias`.
- [`test_multitrack_alias_priority_limits.sh`](test_multitrack_alias_priority_limits.md)
  — the limit-class / promote-on-recovery half.

## Last verified

2026-12-04 — the RED/GREEN split, the mutation marker name and the exit codes
re-read from the working tree.

## Amendment 2026-12-24 (B6, PR 126)

The test exports `MT_ALLOW_NATIVE_CLAUDE_ALIASES=1` for its own runs. Operator decision D20 makes the orchestrator drop claude1..claude5 from every roster, an injected `MT_ALIAS_ROSTER` included, unless that variable is exactly `1`; the test is hermetic (synthetic roster, isolated alias dir) and touches no real alias. Note: the default `RED_MODE=1` passes with and without this fix; only `RED_MODE=0` (what the ruler suite runs) exercises it.

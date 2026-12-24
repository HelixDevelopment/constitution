# test_multitrack_alias_priority_limits.sh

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
- [What RED vs GREEN each prove](#what-red-vs-green-each-prove)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.196 / §11.4.115 / §11.4.50 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_alias_priority_limits.sh`

## Overview

Proves three §11.4.196 behaviours of
[`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) at once:

1. **native-first priority rank** — a native alias outranks every provider;
2. **per-alias reason-CLASS limit tracking** — `session`, `weekly` and
   `subscription` limits carry materially different operational-again windows, and
   the class is recorded, never assumed;
3. **auto-rebind on recovery** — `promote` returns a track to a recovered
   higher-priority native.

## Prerequisites

- POSIX `sh` plus `bash` (the orchestrator's shebang), `sed`, `awk`, `date`,
  `mktemp`, `diff`.
- Fully hermetic: an isolated `MT_ALIAS_DIR` per scenario, a temp tracks-only
  config, and an injected `MT_ALIAS_ROSTER`. No live registry, no network, no
  device, no real account.

## How to run

```text
RED_MODE=1 sh test_multitrack_alias_priority_limits.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_alias_priority_limits.sh   # GREEN
```

Default `RED_MODE=1`.

## What RED vs GREEN each prove

- **RED (`1`)** — runs the promote-on-recovery scenario against a MUTATED copy of
  the orchestrator whose `_alias_rank` native/provider bases are swapped. It
  asserts `promote` does **not** return the track to the recovered native, i.e.
  the defect is genuinely present. A RED that fails to reproduce is itself a FAIL:
  a blind test is worse than no test.
- **GREEN (`0`)** — runs the same scenarios against the real orchestrator,
  asserts the correct behaviour, and re-runs the §1.1 mutation self-check so the
  GREEN run proves the guard catches its own negation.

## Exit codes and evidence

- Exit `0` iff the FAIL count is 0. There is no "partial pass" verdict.
- Captured evidence lands in
  `qa-results/multitrack_alias_priority_limits/<UTC>/`.
- Determinism (§11.4.50): the battery runs three times and the normalised results
  must be byte-identical.

## Edge cases and failure modes

- The test injects the limit CLASS and the `until` epoch; it does not prove that a
  real 429 produces that class. Live quota behaviour needs real tokens and is out
  of scope here.
- The mutation is applied to a **copy**, never to the working tree. If you find
  the orchestrator modified after a run, that is a harness bug, not a feature.
- `RED_MODE` set to anything other than `0`/`1` is not validated by this script —
  anything not `0` behaves as RED.

## Related scripts

- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) —
  `mark-limited`, `mark-operational`, `promote`, `_alias_rank`.
- [`test_multitrack_native_first_fallback.sh`](test_multitrack_native_first_fallback.md)
  — the alias-SELECTION half of the same mandate.

## Last verified

2026-12-04 — the RED_MODE default, the three proven items and the exit rule
re-read from the working tree.

## Amendment 2026-12-24 (B6, PR 126)

The test exports `MT_ALLOW_NATIVE_CLAUDE_ALIASES=1` for its own runs. Operator decision D20 makes the orchestrator drop claude1..claude5 from every roster, an injected `MT_ALIAS_ROSTER` included, unless that variable is exactly `1`; the test is hermetic (synthetic roster, isolated alias dir) and touches no real alias. Note: the default `RED_MODE=1` passes with and without this fix; only `RED_MODE=0` (what the ruler suite runs) exercises it.

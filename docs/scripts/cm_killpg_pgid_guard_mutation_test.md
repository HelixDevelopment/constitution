# cm_killpg_pgid_guard_mutation_test.sh — the §1.1 proof that the BOB-126 process-group shape fails and the legitimate `kill -9 $pid` does not

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:34:00Z |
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

The paired mutation for `cm_killpg_pgid_guard.sh` (`CM-KILLPG-PGID-GUARD`, §11.4.263). The gate
asserts that no process-group signal call can be issued without a guard, and — the other half —
that the legitimate ordinary single-process `kill -9 $pid` idiom is **never** flagged.

The forensic shape it must catch is the `BOB-126` defect: an unguarded process-group signal call, the
literal defect that `SIGKILL`ed the operator's desktop session seven times over 48h. It must PASS on
the anchor's own prescribed guard idiom applied across **every language class §11.4.263(B) names** —
Python `os.killpg`, Go `syscall.Kill(-pgid,…)`, Rust `nix::killpg`, Bash `kill -<pgid>` / `pkill -g`,
C `killpg` / `kill(-pid,sig)`.

Beyond those two polarities the suite carries two further groups:

- **review round 1 (NO-GO) bypass shapes** — each MUST FAIL, and a `golden-FALSE` set MUST PASS.
  Several of these survive a base gate that "blanks nothing"; the header records that the gate at
  `3ad667a` caught the blanking-class ones and the round-1 shapes were added because they escaped.
- **`R*`** shapes each MUST FAIL; **`GF*`** shapes each MUST PASS.

Every fixture is **inert source text** the gate's scanner reads. No real `killpg`/`kill` syscall is
ever executed.

## Prerequisites

`bash` and the sibling gate. Creates and removes a temp fixture dir under `$TMPDIR` (trap-cleaned).
No network, no commit. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_killpg_pgid_guard_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs-on-mutation AND PASSes-on-clean for every fixture pair |
| `1` | a fixture did not produce its expected verdict — bluff gate, or a **false-positive refusal** |
| `2` | environment error — the gate script is missing |

House convention including `2`. The gate is driven through `--root`, so the test carries no hardcoded
project path (§11.4.28).

## What a FAIL means, and the top three causes

1. **An `R*` bypass shape passed** — a spell of the unguarded call that the scanner does not see. Given
   what this rule protects (the operator's session), every survivor here is a live lane back to the
   original incident.
2. **A `GF*` or `golden-FALSE` case failed** — the legitimate `kill -9 $pid` idiom is being flagged.
   That false-positive refusal is as serious as the miss (§11.4.201(1)): it trains people to bypass the
   guard.
3. **A language-class guard idiom failed** — the anchor prescribes the idiom per language, so a
   refusal there means a compliant call site is blocked.

## Related scripts

- `scripts/gates/cm_killpg_pgid_guard.sh` — the gate.
- `scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh`, `cm_test_mock_pid_explicit_int_mutation_test.sh` — the neighbouring §11.4.263 pairs.
- `Constitution.md` §1.1, §11.4.263, §11.4.201(1), §11.4.28.

## Last verified

2026-12-05T04:34:00Z — read directly from `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh`
(lines 1–12, the exit-code block at 31–40, and the tail). Not executed here.

# p_decide_oneway.sh — a reviewer probe that makes the `decide` line fail one-way, using a self-killing git wrapper

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:51:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why a gate-logic test double is used, deliberately](#why-a-gate-logic-test-double-is-used-deliberately)
- [The three fixtures](#the-three-fixtures)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **reviewer probe** (round 7) for the forward and back members of the `merge-base --is-ancestor` decide line
in `cm_submodule_pin_not_downgraded.sh`. Invoked as `p_decide_oneway.sh <gate>...` — it takes one or more gate
paths so it can report each gate's behaviour side by side.

## Why a gate-logic test double is used, deliberately

It places a `git` wrapper **first on `PATH`** that kills **itself** with `SIGKILL` for exactly one
`merge-base --is-ancestor X Y` pair and passes every other call through to the real `git`. The caller sees
`rc 137` — a real signal death, the shape of an OOM kill or a timeout.

This is a deliberate **§11.4.289(C)(2) gate-logic test double**: no real-git 2.53 shape produces a one-way
rc outside `{0,1}` (both directions run the same code path), so the input the two members exist for cannot
be produced with real git alone. Doubling the *instrument* is legitimate here; doubling the *subject* would
not be.

## The three fixtures

| Mode | Setup | Real gate answer | A gate missing a member answers |
| --- | --- | --- | --- |
| `DOWNKILLBACK` | base pin B, staged A (a true **down**grade); kill `(A,B)` = the gate's **back** call | `BLIND (2)` — fwd `1`, back `137` | `WARN DIVERGED`, exit `0` — **fail-open on a downgrade** |
| `FWDKILLFWD` | base pin B, staged C (a true **forward** bump); kill `(B,C)` = the gate's **fwd** call | `BLIND (2)` — fwd `137`, back `1` | `WARN DIVERGED`, exit `0` — wrong message, exit `0` |
| `CTL` | no kill, staged A | `FAIL (1)` on every gate | — (the double passes calls through unchanged) |

`DOWNKILLBACK` is the serious one: without the back member the gate reports a warning and **exits 0** on a
genuine downgrade. That is the §11.4.233(G) hazard reported as success.

## Prerequisites

`bash`, `git`, `mktemp`. `GIT_CONFIG_GLOBAL` is redirected into the probe's temp dir and
`GIT_CONFIG_NOSYSTEM=1` is set; **`HOME` is NOT reassigned** — the deliberate hygiene the §11.4.287 incident
made mandatory for any script that manipulates a home path.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_probes/p_decide_oneway.sh \
    scripts/gates/cm_submodule_pin_not_downgraded.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the probe ran (the per-gate `MODE=` line carries each gate's verdict) |
| `9` | the temp dir could not be created — a distinct, unambiguous setup failure |

`exit 9` is used consistently across the four `p_*.sh` probes, which is worth knowing: it is deliberately
outside `0`/`1`/`2` so a setup failure cannot be mistaken for a gate verdict.

Output per gate: `MODE=<rc>/<n FAIL>/<n WARN>/<n cannot be decided>[mb back rc]`.

## What a wrong result means

1. **`rc 0` on `DOWNKILLBACK`** — the back member is missing and a real downgrade exits successfully.
2. **`rc 0` on `FWDKILLFWD`** — the forward member is missing; the gate warns with the wrong message and
   still exits `0`.
3. **`rc 9`** — the temp dir was unavailable; fix the environment, do not read a verdict.

## Related scripts

- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate under probe; its mutation test adopts these probes verbatim (round 8).
- `p_graph_missing.sh`, `p_rv7_fresh.sh`, `p_safedir.sh` — the other three round-7 probes.
- `Constitution.md` §11.4.289(C)(2), §11.4.233(G), §11.4.287.

## Last verified

2026-12-05T05:51:00Z — read directly from
`scripts/gates/cm_submodule_pin_not_downgraded_probes/p_decide_oneway.sh` (lines 1–16). Not executed here.

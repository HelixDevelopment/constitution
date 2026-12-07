# lib_invariant_ratchet — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.251 |
| Script | `scripts/gates/lib_invariant_ratchet` |

## Overview

The shared VERDICT + RATCHET tail for the invariant-family gates: a monotone-decreasing ratchet against a checked-in baseline, a `--strict` hard bar, and the 0/1/2/3 exit-code contract, written ONCE.

## Checks

- `cm_ratchet_baseline_value <file>` — the single non-comment integer (or empty)\n- `cm_ratchet_finalize <gate> <anchor> <verdict-tag> <debt> <summary> <baseline> <do_ratchet> <strict> [retain_ids]` — evaluates and EXITS with the gate verdict code\n- With `retain_ids`, the check is a strict SUPERSET: an unmet ID outside the baseline accepted set is a REGRESSION even when the count did not grow

## Edge cases

- A gate that cannot read its baseline reports SKIP, never PASS: an unmeasured tree is not a clean tree.\n- `--ratchet` only ever LOWERS the baseline; it never raises it.\n- Sourced by gates only; it is not an entry point, so it prints no verdict of its own.

## Honest boundary

This is a library, not a gate: it enforces bookkeeping, and the ACCURACY of the debt count is entirely the calling gate responsibility.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/lib_invariant_ratchet [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/lib_invariant_ratchet_mutation_test.sh`
- §11.4.251 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)


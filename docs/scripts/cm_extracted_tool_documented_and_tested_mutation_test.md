# cm_extracted_tool_documented_and_tested_mutation_test — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.274 |
| Script | `scripts/gates/cm_extracted_tool_documented_and_tested_mutation_test` |

## Overview

The §1.1 paired mutation test for `cm_extracted_tool_documented_and_tested.sh`. It plants a REAL violation of the condition the gate asserts in a disposable `mktemp -d` tree, requires the gate to FAIL, restores it and requires the gate to PASS again — plus the ratchet, blind and skip paths.

## Checks

- a golden-GOOD case that PASSes
- at least one CONDITION mutation that FAILs
- a restore case that PASSes again
- the ratchet boundaries (at baseline PASSes, above baseline FAILs)
- `--ratchet` lowering the baseline when the debt shrinks
- the BLIND (exit 2) and SKIP (exit 3) paths

## Edge cases

D43: every mutation adds or removes the ARTEFACT property itself, never a comment that merely names it. The real repository tree is never mutated — each case builds its own scratch root. Exit **2** from the harness-side means the gate itself was missing or unparsable, so nothing was proven.

## Honest boundary

Proves the gate DISCRIMINATES on the fixtures it ships. It does not prove the gate sees every real-world shape of the violation — the honest limits are stated in the gate own header.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_extracted_tool_documented_and_tested_mutation_test [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_extracted_tool_documented_and_tested_mutation_test_mutation_test.sh`
- §11.4.274 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)


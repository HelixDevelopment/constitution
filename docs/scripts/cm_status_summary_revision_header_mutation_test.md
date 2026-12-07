# cm_status_summary_revision_header_mutation_test

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:02:24Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What is mutated](#what-is-mutated)
- [Guarantees](#guarantees)
- [Usage](#usage)
- [Related](#related)
- [Last verified](#last-verified)

**Script:** `scripts/gates/cm_status_summary_revision_header_mutation_test.sh`  
**Gate under test:** `scripts/gates/cm_status_summary_revision_header.sh`  

## Overview
The paired §1.1 mutation test for `cm_status_summary_revision_header`: it mutates the CONDITION the gate asserts, on
scratch fixtures under a temp root, and requires the gate to FAIL. Without this the gate
would be decoration.

## What is mutated
See the header comment of the script for the exact mutation list (M1..Mn) and the
golden-good / control-needle case (G1) that must still PASS.

## Guarantees
- The tracked artifact is never edited: its sha256 is asserted unchanged at the end.
- Every mutation is verified to have actually changed its fixture before the gate runs.
- G1 (an untouched copy) must PASS, so a gate that refuses everything cannot pass itself
  (§11.4.201(1) false-positive guard).

## Usage
```bash
bash scripts/gates/cm_status_summary_revision_header\_mutation_test.sh   # prints META OK / META FAIL, exits 0 on PASS
```

## Related
`docs/scripts/cm_status_summary_revision_header.md`; §1.1 (mutation-paired gates); §11.4.115(F).

## Last verified
2026-12-06 — all mutations killed on this tree.

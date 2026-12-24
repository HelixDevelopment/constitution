# cm_tracker_sync_idempotent_mutation_test

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-24T04:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What is mutated](#what-is-mutated)
- [Guarantees](#guarantees)
- [Usage](#usage)
- [Related](#related)
- [Last verified](#last-verified)

**Script:** `scripts/gates/cm_tracker_sync_idempotent_mutation_test.sh`  
**Gate under test:** `scripts/gates/cm_tracker_sync_idempotent.sh`  

## Overview
The paired §1.1 mutation test for `cm_tracker_sync_idempotent`: it mutates the CONDITION the gate asserts, on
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
bash scripts/gates/cm_tracker_sync_idempotent\_mutation_test.sh   # prints META OK / META FAIL, exits 0 on PASS
```

## Related
`docs/scripts/cm_tracker_sync_idempotent.md`; §1.1 (mutation-paired gates); §11.4.115(F).

## Last verified
2026-12-06 — all mutations killed on this tree.

## Amendment 2026-12-24 (B6, PR 126): build step and exit 77

The real renderer `scripts/workable-items/workable-items` is gitignored and absent in a fresh clone. When absent, the test builds it with `GOPROXY=off go build ./cmd/workable-items` (module cache only) and removes that binary again on exit; a binary that was already there is never touched. Exit codes: `0` all cases behaved; `1` a case failed OR the build failed for a reason that is not a missing host prerequisite (the log tail is printed); `77` SKIP `topology_unsupported` only when go is absent, a module is missing from the cache (`module lookup disabled by GOPROXY=off`, `could not create module cache`), no C compiler is found (checked before the build, which uses `CGO_ENABLED=1`), or sqlite3 is absent. An undeclared import in the source (`cannot find module providing ...`) is a real defect and exits 1. No stub ever stands in for the renderer.

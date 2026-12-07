# cm_work_division_exclusive_claim_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Paired gate | `CM-WORK-DIVISION-EXCLUSIVE-CLAIM` (`scripts/gates/cm_work_division_exclusive_claim.sh`) |
| Anchor | §1.1 (paired mutation), §11.4.176(A), §11.4.58 L3, §11.4.119 |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Internals](#internals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Proves the gate is real: substitutes defective registries through `MT_CLAIM_BIN`: one that admits a second claimant, one that refuses the holder's own re-claim, one that writes the holder row twice, and one where no claim ever succeeds (which must be BLIND, not PASS). Every case changes the CONDITION the anchor states, never an
artefact the gate merely reads, and the gate's own source is never edited.

## Usage

```bash
bash scripts/gates/cm_work_division_exclusive_claim_mutation_test.sh
```

Output is one `PASS:`/`FAIL:` line per case and a final `SUMMARY pass=N fail=M`; exit `0` when every
case holds, `1` otherwise, `2` on an environment error.

## Internals

Each case builds its subject in a `mktemp -d` scratch directory (or substitutes a defective tool
through the gate's documented override variable), runs the gate against it, and asserts the exact
exit code. The scratch directory is removed on exit; the repository is never modified.

## Related scripts

- `scripts/gates/cm_work_division_exclusive_claim.sh` — the gate under test
- `docs/scripts/cm_work_division_exclusive_claim.md` — its guide

## Last verified

2026-12-06 — `SUMMARY` with zero failures on this tree.

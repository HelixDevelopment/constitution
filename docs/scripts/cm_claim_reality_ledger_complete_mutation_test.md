# cm_claim_reality_ledger_complete_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Paired gate | `CM-CLAIM-REALITY-LEDGER-COMPLETE` (`scripts/gates/cm_claim_reality_ledger_complete.sh`) |
| Anchor | §1.1 (paired mutation), §11.4.266, §11.4.212 |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Internals](#internals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Proves the gate is real: builds scratch roots that drop a row, add an orphan row, invent a bluff type, or point a challenge at a path that does not exist, plus a root with no ledger at all. Every case changes the CONDITION the anchor states, never an
artefact the gate merely reads, and the gate's own source is never edited.

## Usage

```bash
bash scripts/gates/cm_claim_reality_ledger_complete_mutation_test.sh
```

Output is one `PASS:`/`FAIL:` line per case and a final `SUMMARY pass=N fail=M`; exit `0` when every
case holds, `1` otherwise, `2` on an environment error.

## Internals

Each case builds its subject in a `mktemp -d` scratch directory (or substitutes a defective tool
through the gate's documented override variable), runs the gate against it, and asserts the exact
exit code. The scratch directory is removed on exit; the repository is never modified.

## Related scripts

- `scripts/gates/cm_claim_reality_ledger_complete.sh` — the gate under test
- `docs/scripts/cm_claim_reality_ledger_complete.md` — its guide

## Last verified

2026-12-06 — `SUMMARY` with zero failures on this tree.

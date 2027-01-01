# tree_fingerprint_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired §1.1 mutation test of `tree_fingerprint_test.sh`. It applies seven catalogued defects one at a time to a copy of `tree_fingerprint.py` and demands the suite FAIL on each: M1 contents ignored, M2 order-dependent, M3 empty tree valid, M4 mtime folded in, M5 symlink silently skipped, M6 names ignored, M7 hidden files skipped. A control run on the unmutated copy must pass.

## Prerequisites

- `bash`, `python3`; `scripts/lib/safe_rm.sh`.

## Usage examples

```bash
bash scripts/custody/tree_fingerprint_mutation_test.sh
# -> KILLED M1 ... KILLED M7
# -> VERDICT: PASS (control green, 7 of 7 mutants killed)
```

## Edge cases

- Each mutation is anchored on exactly one occurrence; if the module text changes so an anchor no longer matches, the test exits 2 instead of letting the mutant silently "survive".
- A control that fails means the harness is blind, and the run fails.

## Internal behaviour

Mutants are written to a mktemp station and run through `TF_MODULE`. The repository tree is never modified.

## Related scripts

- `tree_fingerprint_test.sh`, `tree_fingerprint.py`.

## Last verified

2027-01-01 — control PASS; M1..M7 all KILLED.

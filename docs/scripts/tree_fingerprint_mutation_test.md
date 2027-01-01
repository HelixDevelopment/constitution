# tree_fingerprint_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T16:11:27Z (revision 2: mutants M8..M10 added); 2027-01-01T15:19:41Z |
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

The paired §1.1 mutation test of `tree_fingerprint_test.sh`. It applies ten catalogued defects one at a time to a copy of `tree_fingerprint.py` and demands the suite FAIL on each: M1 contents ignored, M2 order-dependent, M3 empty tree valid, M4 mtime folded in, M5 symlink silently skipped, M6 names ignored, M7 hidden files skipped, M8 basename used instead of the relative path (the reviewer's H4), M9 walk errors swallowed, M10 a non-UTF-8 name not refused. A control run on the unmutated copy must pass.

## Prerequisites

- `bash`, `python3`; `scripts/lib/safe_rm.sh`.

## Usage examples

```bash
bash scripts/custody/tree_fingerprint_mutation_test.sh
# -> KILLED M1 ... KILLED M10
# -> VERDICT: PASS (control green, 10 of 10 mutants killed)
```

## Edge cases

- Each mutation is anchored on exactly one occurrence; if the module text changes so an anchor no longer matches, the test exits 2 instead of letting the mutant silently "survive".
- A control that fails means the harness is blind, and the run fails.

## Internal behaviour

Mutants are written to a mktemp station and run through `TF_MODULE`. The repository tree is never modified.

## Related scripts

- `tree_fingerprint_test.sh`, `tree_fingerprint.py`.

## Last verified

2027-01-01 — control PASS; M1..M7 all KILLED; M8..M10 added in PR 208 round 1, all KILLED.

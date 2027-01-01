# tree_fingerprint_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T16:11:27Z (revision 2: cases F13..F15 added (reviewer H4 and F2/F6 follow-ups)); 2027-01-01T15:19:41Z |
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

The suite for `scripts/custody/tree_fingerprint.py`: 16 cases (F1..F15) over real directories — content-, name- and presence-sensitive; order-, mtime- and mode-independent; an empty tree and a symlink are refused; hidden files count.

## Prerequisites

- `bash`, `python3`, `touch`, `chmod`, `ln`; `scripts/lib/safe_rm.sh`.

## Usage examples

```bash
bash scripts/custody/tree_fingerprint_test.sh
TF_MODULE=/path/to/a/mutant.py bash scripts/custody/tree_fingerprint_test.sh   # run against another copy
```

## Edge cases

- Exit 2 means the instrument could not run (module absent, no python3), never a pass.
- `TF_MODULE` exists so the mutation test can run the same suite against a mutated copy.

## Internal behaviour

One mktemp station, removed through `safe_rm_rf` on exit. Each case builds its own tree and compares against the fingerprint of a reference tree.

## Related scripts

- `tree_fingerprint.py` — the module under test.
- `tree_fingerprint_mutation_test.sh` — its paired mutation test.

## Last verified

2027-01-01 — RED (module absent, exit 2) before the module existed; then 13 of 13 cases PASS; F13 (a file moved between directories), F14 (an unreadable sub-directory is refused) and F15 (a non-UTF-8 name is refused with exit 2) added in PR 208 round 1, 16 of 16 PASS.

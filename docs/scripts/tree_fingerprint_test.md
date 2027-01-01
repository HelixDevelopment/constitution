# tree_fingerprint_test.sh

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

The suite for `scripts/custody/tree_fingerprint.py`: 13 cases (F1..F12) over real directories — content-, name- and presence-sensitive; order-, mtime- and mode-independent; an empty tree and a symlink are refused; hidden files count.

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

2027-01-01 — RED (module absent, exit 2) before the module existed; then 13 of 13 cases PASS.

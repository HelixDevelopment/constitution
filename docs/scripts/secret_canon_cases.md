# secret_canon_cases.py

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

The shared case runner of the credential-primitive custody guards (CON-590, CON-591). It loads the deployed `scripts/workable-items/secret_canon.py` as a module and asks its `hits()` decision about obviously fake, fragment-assembled credential text.

Layer (§11.4.226(1)): support library of `Bug` guards recorded at `runtime` class.

## Prerequisites

- `python3` (3.9+).

## Usage examples

```bash
python3 -I scripts/custody/guards/lib/secret_canon_cases.py --artifact scripts/workable-items/secret_canon.py --item 590
```

## Edge cases

- Unknown item → exit 2.
- The artifact cannot be loaded → exit 2.

## Internal behaviour

1. Load the module from the path.
2. For each case compare `bool(hits(text))` with the expectation.
3. Print `SUMMARY pass= fail=`.

## Related scripts

- `scripts/custody/guards/con590_secret_canon_unlisted_tail_live.sh`, `con591_*` — the wrappers.
- `scripts/workable-items/secret_canon.py` — the subject.

## Last verified

2027-01-01 — seven (CON-590) and nine (CON-591) cases pass on the fixed primitive and fail on `a576b2c6^`.

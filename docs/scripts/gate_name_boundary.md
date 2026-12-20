# gate_name_boundary.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The one definition of where a `CM-*` gate name begins and ends (§11.4.227(A), §11.4.273). It is sourced, has no side effect and defines `GATE_NAME_BOUND_CLASS` (`A-Za-z0-9_-`), `GATE_NAME_ESCAPE_PRE` (a printf escape `\t`, `\n`, `\r` written right before a name) and `gate_name_ere <NAME>`, which prints the ERE (for `grep -E`) that finds NAME as a whole token. Three readers used three rules before review round 5 of `vehicle/gates-main`; `gate_ledger.sh` and `owed_accounted.sh` now take the rule from here.

## Prerequisites
bash. No tool beyond `printf`.

## Usage examples
```bash
. scripts/lib/gate_name_boundary.sh
printf 'x CM-AB y\n' | LC_ALL=C grep -qE -- "$(gate_name_ere CM-AB)" && echo found
printf 'CM-AB-LONG\n' | LC_ALL=C grep -qE -- "$(gate_name_ere CM-AB)" || echo "not the same name"
```

## Edge cases
- `XCM-AB`, `xCM-AB`, `_CM-AB`, `PRE-CM-AB`, `1CM-AB`, `CM-ABx`, `CM-AB_v2`, `CM-AB-x`, `CM-AB--x` are not `CM-AB`.
- `printf 'WV-001\tCM-AB\t'` written as the two characters `\t` is a boundary; `\q` and a bare `t` before the name are not.
- `gate_ledger.sh` carries an identical inline fallback for a fake constitution tree holding only that script; `tests/gates/test_owed_accounted_lib.sh` pins the two equal.

## Internal behaviour
`gate_name_ere` prints `(^|[^CLASS]|ESCAPE)NAME([^CLASS]|$)`. The caller sets `LC_ALL=C`. Tokenizers in Python are compared with it by `scripts/fastcycle/tests/test_gate_token_boundary.sh`.

## Related scripts
[`owed_accounted`](owed_accounted.md) · [`test_gate_token_boundary`](test_gate_token_boundary.md) · [`gate_ledger`](gate_ledger.md)

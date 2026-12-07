# `test_config.py` — unit tests of the `.workable-items-sync.yaml` loader

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests/test_config.py` pins the **fail-closed** reading of the one declaration that turns
the mirror on (§11.4.300(A)). Every case here answers the same question: can a careless edit make the mirror
safer than it says, or noisier?

The cases it pins:

- A missing file is the default-OFF config with **no** errors — absence is off, never an error and never on.
- A duplicate mapping key is refused (plain `safe_load` would silently keep the last one).
- `enabled: yes` stays a **string** under the strict loader, so it is a validation error rather than a silent
  ON; only `true`/`false` are booleans.
- An unknown key is refused.
- `mode` must be `dry-run` or `apply`; `mode: apply` without an `apply_decision` is refused.
- `apply_decision` must be a non-empty, relative path with no `..` and no absolute form — in **every** mode,
  not only when apply is on.
- `trackers` must be bare host names, never a URL and never a credential.
- `token_vars` must hold variable **NAMES**; a value pasted there is refused.
- `interval_hours` must be an integer 1..24 (a boolean is not an integer here).
- `visibility_policy` must be `owning-repo`.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_config.py'
```

No options, no arguments. Temporary YAML files are written by the tests themselves.

## Exit codes

`unittest`'s own: `0` when every case passes, `1` otherwise.

## BLIND vs PASS

There is no skip path. A validator that silently accepted a malformed declaration would show up here as a
failing assertion — that is the whole point of the file.

## Related documents

`docs/scripts/config.md`, `docs/scripts/mode.md`, `Constitution.md` §11.4.300(A).

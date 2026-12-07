# `test_engine_cli.py` — engine and CLI logic over an in-memory tracker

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
- [Edge cases it pins](#edge-cases-it-pins)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests/test_engine_cli.py` exercises the decision path end to end against a fake host, so
the rules that matter for safety are pinned where they are cheapest to check.

It pins: what `plan` would create or update; that dry-run performs **no** write; that `apply` is idempotent
through the footer key (a second run plans `noop`); that a human-edited title is reported rather than
overwritten; that the redaction canary blocks the write; that routing refuses an item the repository does not
own; and that the exit codes stay three-valued (`0` in sync, `1` drift, `2` cannot determine).

The double proves this tool's logic only (§11.4.289).

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_engine_cli.py'
```

No options, no arguments. Fixtures come from `issue_sync.tests_support` (`FakeGitHub`, `FakeGitLab`,
`mkdb`, `cfgfile`, `applycfg`, `PROVEN`).

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## Edge cases it pins

- A run that has nothing to do reports `noop`, not an empty report — silence would be indistinguishable from
  a blind listing.
- `--only-open` filters what is *acted on* but the unfiltered id set is still passed, so an out-of-scope
  item's issue is not misreported as an orphan.
- An issue listing that cannot be read yields `unconfirmed`, never a plan built from an assumed-empty list.

## BLIND vs PASS

The `2` outcome is asserted as a *result*, not as an error path: "cannot determine" must be reachable, must
carry a reason, and must never be reported as `0`.

## Related documents

`docs/scripts/engine.md`, `docs/scripts/cli.md`, `docs/scripts/tests_support.md`, `Constitution.md`
§11.4.289, §11.4.300.

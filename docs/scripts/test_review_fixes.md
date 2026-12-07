# `test_review_fixes.py` — regression tests for the independent-review findings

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

`scripts/issue_sync/tests/test_review_fixes.py` pins every finding raised by an independent review of the
issue-sync engine as a named case, so none of them can silently return. It is the file a reviewer reads to
see whether their finding was answered by code or merely by prose.

The classes it guards: a config that must be refused; an evidence file that proves nothing; a conflict that
must not be silently applied; an HTTP rule that must not blind-retry a create; routing that must not send a
private item to a public tracker; an id that is refused when the footer key cannot carry it; the read-only
open of a WAL-mode database; and the plain-language `mode` decision that must agree with the engine.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_review_fixes.py'
```

No options, no arguments. Fixtures come from `issue_sync.tests_support`; a few cases build a temporary git
repository because the `apply_decision` rule is about a tracked file, not a string.

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## Edge cases it pins

- `apply_decision` is checked in **every** mode, so an invalid path cannot sit in a dry-run config waiting to
  become live.
- The provenance evidence file must name the host **and** record a live create plus read-back; a read-only
  probe or another host's marker proves nothing.
- A limit/`--only-open` run passes the unfiltered id set, so filtering cannot manufacture orphans.

## BLIND vs PASS

These are regression pins: each one fails if the defect returns. A case that cannot run fails the suite; it
is never reported as satisfied.

## Related documents

`docs/scripts/issue_sync.md`, `docs/scripts/prove_failure.md`, `Constitution.md` §11.4.142, §11.4.268,
§11.4.289.

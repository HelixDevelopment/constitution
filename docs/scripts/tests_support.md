# `tests_support.py` — the shared test doubles and fixtures

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What each double does](#what-each-double-does)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests_support.py` holds the in-memory tracker doubles and the throwaway fixtures that the
unit tests and `prove_failure` share. One double, used everywhere, is why a test failure means the code
changed rather than "each test disagrees with its own mock".

These doubles prove what this package's logic does with a given answer. They are **not** evidence that any
real host behaves the same way (§11.4.289).

## Caller contract

Library, imported by the tests and by `prove_failure`; no CLI, no arguments from a command line.

```python
from issue_sync.tests_support import FakeGitHub, FakeGitLab, mkdb, cfgfile, applycfg, PROVEN

f  = FakeGitHub(private=False, fail_after=None)     # callable transport
gl = FakeGitLab(visibility="public")                # callable transport
db = mkdb(rows, subs=())                            # path to a throwaway DB, real schema
c  = cfgfile("enabled: true\nmode: dry-run\n")     # path to a throwaway config
a  = applycfg(extra="")                             # apply config inside a throwaway git repo
```

`PROVEN` is the pair of hosts the **doubles** treat as write-proven. The shipped
`config/forge/issue_sync_proven.tsv` is empty, so a test that forgets to pass `PROVEN` sees an unwritable
host — which is the safe direction to be wrong in.

## What each double does

- `FakeGitHub` emulates the REST subset the adapter uses: repo info, a paged issue list, `POST` and `PATCH`.
  `fail_after` makes the n-th write fail with 502 so the partial-write path is reachable.
- `FakeGitLab` answers the v4 project shape (`visibility`, `issues_access_level`) and records writes;
  `visibility=None` models "the host did not tell us".
- `mkdb(rows, subs=())` builds the real `items` and `sub_projects` schemas in a temp directory.
- `cfgfile` writes a narrow declaration; `applycfg` writes an `apply` config whose `apply_decision` is a
  real, non-empty, git-tracked file — the only shape the CLI accepts.

## Edge cases

- `applycfg` initialises a throwaway git repository per call: the `apply_decision` rule is about a tracked
  file, so a plain temp file would not exercise it.
- The doubles count writes, which is how the visibility proofs assert "no write happened" as well as the
  verdict.

## BLIND vs PASS

A double that answers an unmodelled path returns 404, so an unmodelled verb fails loudly instead of
quietly returning an empty success.

## Related documents

`docs/scripts/tests_support_inbound.md`, `docs/scripts/prove_failure.md`, `docs/scripts/test_engine_cli.md`,
`Constitution.md` §11.4.289, §11.4.27.

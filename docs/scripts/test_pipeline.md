# `test_pipeline.py` — facade, inbound and reconcile tests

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

`scripts/issue_sync/tests_pipeline/test_pipeline.py` exercises the whole bidirectional chain against a
double: the facade's subcommands and their three-valued exits, that a Docs Chain stage refuses
`--apply`/`--write`, that inbound text is quoted as inert data inside a fence long enough to contain it, that
a withheld secret never reaches a proposal, that conflict capture preserves the tracker's version before the
DB wins, and that reconcile distinguishes `db-ahead` from `tracker-edited`.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests_pipeline -p 'test_pipeline.py'
```

No options, no arguments. Fixtures: `FakeGH2` (the GitHub double plus comments and assignees), `mkdb`,
`applycfg`, `cfgfile`, `PROVEN`.

This is the suite `cm_issues_sync_pipeline_proof.sh` runs before its mutation arm.

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## Edge cases it pins

- A stage is side-effect free by construction: any `--apply` / `--write` **or an abbreviation of either** is
  refused, because argparse would accept a unique prefix.
- A footer that does not name the same item as the title key is ignored — untrusted tracker text must not be
  able to hide an intake.
- A conflicting tracker edit is reported and preserved as a proposal; the DB still wins, but only after the
  text is captured.
- A lossy capture (a withheld secret or truncated text) needs `--ack-lossy-capture`, so nobody overwrites a
  human's text without having read it.

## BLIND vs PASS

A tracker error becomes `UNDETERMINED` with a named reason; an unexpected exception is caught and reported
as `unexpected-<Type>`, never a crash and never a pass.

## Related documents

`docs/scripts/pipeline.md`, `docs/scripts/inbound.md`, `docs/scripts/tests_support_inbound.md`,
`Constitution.md` §11.4.289, §11.4.300, §11.4.106.

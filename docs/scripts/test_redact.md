# `test_redact.py` — unit tests of the redaction gate and the field allowlist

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

`scripts/issue_sync/tests/test_redact.py` pins what may and may not leave the repository. It is the test that
stands between the database and a public tracker, so it is deliberately blunt: each secret shape must be
detected, and each way of hiding one must not work.

It pins: detection per pattern class (forge tokens, bearer values, private keys, cloud keys, assignment
shapes, URL credentials, emails, phone numbers, LLM keys); that a finding carries the field and the kind but
**never** the matched text; that a zero-width-split or homoglyph-masked secret is still caught after
normalisation; that the allowlist sends only `atm_id`, `type`, `status`, `title` and `severity` plus the
GENERATED description; and that a verbatim run of a private field inside the title blocks the item.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_redact.py'
```

No options, no arguments, no fixtures on disk: every case is inline, because a pure function needs no
environment.

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## Edge cases it pins

- An item id the footer/title key cannot carry is refused, and the id is withheld from the report as
  `[redacted-id]` — an unkeyable id would otherwise be re-created on every run.
- Normalisation runs before the pattern scan, so a secret split by a zero-width joiner is a hit; the
  private-corpus comparison instead turns zero-width characters into **word breaks**, so a split word still
  matches the corpus.
- A `description` present in the DB is never mirrored; only the fixed generated summary is sent.

## BLIND vs PASS

A BLOCKED verdict is a refusal with kinds, not an error; a run that detects nothing is the only `OK`, and
`prove_failure`'s canary case exists to prove that `OK` can actually flip.

## Related documents

`docs/scripts/redact.md`, `docs/scripts/payload.md`, `Constitution.md` §11.4.300(D), §11.4.10.

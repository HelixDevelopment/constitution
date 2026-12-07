# `tests_support_inbound.py` — the inbound test double

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [What it adds](#what-it-adds)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests_support_inbound.py` adds one class, `FakeGH2`: the `FakeGitHub` transport plus the
two read shapes intake needs — issue **comments** and **assignees**. Without them the inbound path could
only be tested by mocking the adapter, which would leave the code that reads a tracker untested.

Like every double in this package it proves THIS tool's logic and never any host's behaviour (§11.4.289).

## Caller contract

Library, imported by `tests_pipeline/test_pipeline.py` and `prove_pipeline`; no CLI.

```python
from issue_sync.tests_support_inbound import FakeGH2

f = FakeGH2()
n = f.add_human("title", body="", labels=(), assignees=(), comments=(), state="open")
```

`FakeGH2(*args, **kwargs)` takes `FakeGitHub`'s arguments (`private`, `fail_after`). `add_human` plants a
human-authored issue and returns its number.

## What it adds

- A comments listing at `/repos/{o}/{r}/issues/{n}/comments?per_page=100&page={p}`, paged, with stable ids
  derived from the issue number — so a test can assert which comment produced which proposal.
- `assignees` in the normalised issue, so the §11.4.296 intake rule (only issues assigned to a declared
  account) is exercisable.
- A `comment_calls` counter, so a test can prove that an engine-owned issue with **no** comments never
  triggers a comments read at all.

## Edge cases

- An issue may carry `comments` as a count (as the list endpoint returns) or as a list (as
  `add_human` accepts); the double keeps both views consistent, so a test cannot accidentally depend on the
  wrong one.
- `add_human` increments the same number counter as a real create, so a planted issue and an engine-created
  one never collide.

## BLIND vs PASS

The double returns the real paged shape, so a reader that forgets to page sees fewer comments rather than an
error — which is precisely why the pipeline tests assert the number of proposals rather than merely "some
were produced".

## Related documents

`docs/scripts/tests_support.md`, `docs/scripts/inbound.md`, `docs/scripts/test_pipeline.md`,
`Constitution.md` §11.4.289, §11.4.296.

# `test_transport_chaos_mutation.py` — paired §1.1 mutation proof for the transport chaos suite

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:10:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases covered](#edge-cases-covered)
- [Internal behaviour](#internal-behaviour)
- [Honest limits](#honest-limits)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A test suite is evidence only if it can FAIL. This runner copies the `issue_sync` package into a temporary
directory, runs `test_transport_chaos.py` against the **unmutated** copy (the control needle: it must PASS, so a later
failure is attributable to the mutation and not to a broken harness), then applies one mutation at a time to the copy
and requires the suite to FAIL for each.

Six mutations, one per claimed behaviour: the terminal `rate_limited` identity, the non-HTTP/truncated reply
classification, the no-retry rule for an ambiguous write, the redirect refusal, the `Retry-After` gate on 403, and the
malformed-body classification.

## Prerequisites

Python 3 and the `openssl` binary (the chaos suite skips without it, which the runner reports as a control failure —
a skipped suite cannot kill a mutation).

## Usage examples

```bash
python3 scripts/issue_sync/tests/test_transport_chaos_mutation.py        # summary
python3 scripts/issue_sync/tests/test_transport_chaos_mutation.py -v     # suite output per mutation
```

Exit codes: `0` control passed and every mutation killed; `1` at least one mutation SURVIVED (a coverage finding);
`2` the harness itself is broken (the unmutated control failed, or a mutation anchor did not occur exactly once).

## Edge cases covered

A mutation anchor that does not occur exactly once is a **harness error**, never a silent skip: a skipped mutation
proves nothing. The live repository is never mutated — only the temporary copy.

## Internal behaviour

`shutil.copytree` of `scripts/issue_sync` into `tempfile.mkdtemp()`, ignoring `__pycache__`; each mutation is a
single textual substitution verified by `assert text.count(anchor) == 1`; the suite is executed with `sys.executable`
from the copy so `issue_sync` resolves to the mutated code; the copy is removed in a `finally`.

## Honest limits

A survivor means a claimed behaviour is not covered, not that the code is wrong. The runner proves the suite's
discriminating power over the six mutations it declares; it is not a general mutation engine.

## Related scripts

`scripts/issue_sync/tests/test_transport_chaos.py`, `docs/scripts/test_transport_chaos.md`, `docs/scripts/base.md`.

## Last verified date

2026-12-05 — control PASS, 6/6 mutations KILLED on branch `feat/con-643-fallback-error-proof`.

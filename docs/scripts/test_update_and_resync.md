# test_update_and_resync — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why the routing assertion is the important one](#why-the-routing-assertion-is-the-important-one)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_update_and_resync.sh` (97 lines).
Tests under test: `scripts/codegraph_update_and_resync.sh`.

## Overview

Behavioural tests for the codegraph update one-shot. The property under test, from the header:

> prove the pull / index / commit / push one-shot routes every CodeGraph **write** through the single
> writer entry `codegraph_safe.sh` (§11.4.78(7), …)

That is the ONE-writer invariant as a test. The one-shot pulls a new codegraph version, re-indexes and
pushes; every one of those steps can write the index, and none of them may do it directly.

## Prerequisites

- `bash`, `jq`; the one-shot and `codegraph_safe.sh` as siblings; stubs or a fixture for the git
  operations.

## Usage

```sh
bash scripts/codegraph/tests/test_update_and_resync.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every step routed through the writer; no direct invocation |
| `1` | at least one step bypassed the writer |

## Why the routing assertion is the important one

A measured incident: a stock `serve --mcp` writes the index from a file watcher and daemonizes past its
parent; a stray daemon collided with an in-flight bulk `sync` and lost roughly **85 minutes** of
indexing. Any second writer — a direct `codegraph index`, a background sync, a helper that calls the
binary — reintroduces that collision class. "It works when run alone" is exactly the state this test
refuses to accept.

## Edge cases

- The test asserts the **invocation**, not only the outcome: a one-shot that happens to succeed by
  calling stock codegraph directly is a violation even when the index ends up correct.
- Git operations (pull/push) are stubbed; the CodeGraph step is what is under test. A stubbed git layer
  must still record its calls so the ordering (pull → index → commit → push) can be asserted.
- The one-shot must not leave a background process behind; the same "no daemon" assertion as
  [`test_codegraph_mcp`](test_codegraph_mcp.md) applies here.
- Fixtures only — never a real project index.

## Internal behaviour

Configure stubs and a fixture → run the one-shot → capture the recorded invocations → assert every
index write went through `codegraph_safe.sh`, assert order, assert no surviving child → report.

## Related scripts

- [`codegraph_safe`](../codegraph_safe.md) — the single writer entry.
- [`codegraph_update_and_resync`](../codegraph_update_and_resync.md) — the one-shot.
- [`test_unit_safe`](test_unit_safe.md) — the writer's own branch tests.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.

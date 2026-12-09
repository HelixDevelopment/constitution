# test_unit_safe — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-09T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What the branches are, and why they matter](#what-the-branches-are-and-why-they-matter)
- [U42: the `dbinfo` bound is a hang guard, not a performance assertion](#u42-the-dbinfo-bound-is-a-hang-guard-not-a-performance-assertion)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_unit_safe.sh` (945 lines).
Tests under test: [`codegraph_safe`](../codegraph_safe.md) — the single writer entry.

## Overview

Unit tests for `codegraph_safe.sh`, using **stub binaries only**. Its purpose is to prove "every
refusal / routing / verification branch of the launcher" with stubs, and the header adds the caveat
that must accompany that: stubs are allowed **only** in unit tests (§11.4.27).

That caveat is the whole justification for the stubs' existence. The launcher's job is to decide
whether a `codegraph init|index|sync` invocation may run and how; those decisions are pure routing and
refusal, so a stub runner exercises them exactly. What the stubs must **not** be used for is proving
that indexing works — that needs the real runner, and
[`test_update_and_resync`](test_update_and_resync.md) and
[`test_guard`](test_guard.md) cover the real paths.

## Prerequisites

- `bash`; the stub tools in `tests/fixtures/`; `jq`.

## Usage

```sh
bash scripts/codegraph/tests/test_unit_safe.sh
```

Cases are numbered (`U01`, `U02`, …) and later ranges were added with specific fixes: `U46` for the
§12.6 60 %-of-total-RAM heap ceiling, `U47`–`U63` and `U66`–`U70` for the computed `MemAvailable` floor
(an optional operator override may only raise it, or lower it under a recorded `operator_decision`), and
`U88` for the 512 MiB lower clamp of the heap floor on a 1 GiB host,
`U71`–`U87` for the computed heap and scope limits, the run ledger, the heap probe and the memory tripwire,
`U89`–`U90` for memory pressure (PSI) at the preflight and in the tripwire
(paired proof: [`test_memlimit_mutations`](test_memlimit_mutations.md)).

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case passed |
| `1` | at least one case failed |

## What the branches are, and why they matter

`codegraph_safe.sh` is the ONE writer (§11.4.78(7)). Its refusals are the project's protection against
the measured incident class: a stock `serve --mcp` writes the index from a file watcher and daemonizes
past its parent, and a collision with an in-flight `sync` cost roughly 85 minutes of indexing. So the
unit cases assert, among others:

- an unknown subcommand is refused rather than passed through;
- a refusal from the patch tool or the hazard probe maps to the documented exit code, not to success;
- the `--print-bin` path yields the patched runner, never a stock binary on `PATH`;
- the memory floor / heap ceiling are computed and enforced, and an unmeasurable floor refuses.

A launcher whose refusal branch is untested is a launcher that will one day route a write through the
stock binary.

## U42: the `dbinfo` bound is a hang guard, not a performance assertion

Case U42 asserts that `dbinfo` reports `nodes_present` from a LIMIT-1 probe and never counts the `nodes`
table. Its JSON assertion (`nodes_present` true, no counted `nodes` key) is the real, load-independent
evidence; the wall-clock `timeout` around the probe only catches a HANG. Since CON-668 (CON-661 D16) that
bound is 60 s (DATA, `U42_PROBE_HANG_S`) instead of 10 s, because a bound tighter than a busy host's
process startup reports a correct helper as rc 124.

Measured 2026-12-05: the probe costs 0.05-0.08 s wall (0.045 s CPU) against the recursive view, and
0.06-0.21 s wall under the runner's own `nice -n 15 ionice -c3` prefix at load 20. The fixture's view is
engine-bounded — python's sqlite3 3.46 caps this recursive CTE at 1e6 rows, so even a full `COUNT(*)`
costs ~0.6 s, while the `sqlite3` CLI 3.50 engine needs >120 s (both measured) — so the old 10 s bound
never discriminated against a counting implementation in the engine this fixture actually uses, and
raising it to a hang-guard value loses no detection power.

## Edge cases

- Stub behaviour is driven by environment (`STUB_PATCH_RC`, `STUB_PROBE_RC`) and a call log
  (`STUB_CALL_LOG`), so a case can assert **which tool was called with which arguments** — not only the
  exit status.
- No case runs a real index: the suite must stay fast and must never touch a real `.codegraph`.
- The heap/floor cases assert the computed value, not a constant, because both are derived from the
  host (§12.11: never hardcode).

## Related scripts

- [`codegraph_safe`](../codegraph_safe.md) — the launcher under test.
- [`stub_patch_tool`](stub_patch_tool.md), [`stub_probe_tool`](stub_probe_tool.md) — the stubs.
- [`test_bulk_classify_mutations`](test_bulk_classify_mutations.md),
  [`test_memfloor_mutations`](test_memfloor_mutations.md) — the mutation proofs over these cases.
- [`lib_test`](lib_test.md) — the assertion/output library.

## Last verified date

2026-12-05 — header purpose, the stub caveat and the U46/U47-U63 ranges read at this revision. Not
executed.

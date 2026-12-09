# test_memlimit_mutate — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the mutants attack](#what-the-mutants-attack)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_memlimit_mutate.py` (105 lines).
Used by: [`test_memlimit_mutations`](test_memlimit_mutations.md).

## Overview

The mutant table for the **computed writer memory limits** of `codegraph_safe.sh`: the host-adaptive
floor, heap and scope limits derived from `MemTotal`, `MemAvailable`, `mem_policy.conf` and the run
ledger. Each entry is a list of `(file, anchor, replacement)` edits (`DELETE` removes a file) plus the
unit cases of [`test_unit_safe`](test_unit_safe.md) (U71-U87, U89-U90) that must turn RED.

## What the mutants attack

- **Reviewer mutants A1-A7** (round-1 review): reserve percentage, need-heap margin, the policy file
  itself, auto-discovery of `config/index/writer_limits.yaml`, the lower bound of an operator-lowered
  floor, heap equal to the whole of `MemAvailable`, and the trailing-comment strip of the pin. The
  reviewer's A8 (run from a relocated copy) is not an edit: the harness runs its GOLD baseline from a
  relocated copy instead.
- **Own mutants M01-M14**: operator decision ignored or not required, the `2 x (native + reserve)` term
  dropped, the ledger window ignored, `MemorySwapMax` dropped, the tripwire disabled, the heap cap
  removed, a zero native default, a 90 % cap, the probe variable not exported, the tripwire ledger row
  dropped, the probe SIGTERM flush removed, a 200 % scope margin, and native set to the whole RSS.
- **Memory pressure mutants M15-M21 and A9** (cases U89, U90): the PSI some or full preflight gate removed, the full
  gate made inclusive, a kernel without PSI refused instead of skipped, the tripwire ignoring pressure, the trip level not
  exported to the supervisor, a parser that reads a malformed `avg10=` value as 0, and the policy full limit changed 2 -> 3.
- **NC**: an identity edit that must leave every case GREEN (negative control).

## Prerequisites

- `python3`; the launcher; the unit suite.

## Usage

Driven by the harness. `python3 test_memlimit_mutate.py --list` prints the table (`id<TAB>red-cases<TAB>what`,
`NONE` for the negative control); `python3 test_memlimit_mutate.py --apply <id> <copy>` applies one mutant
to a copied tree and exits non-zero when an anchor does not match. A bare run prints usage.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | mutant applied |
| non-zero | an anchor did not match exactly once, or an unknown id (the harness treats it as a refusal, never a kill) |

## Edge cases

- An anchor that no longer matches is a harness error, not a killed mutant.
- Copies only; the live tree is never edited.
- Host-dependent results are pinned by `/proc/meminfo` fixtures, not by the real host (§11.4.50).

## Related scripts

- [`test_memlimit_mutations`](test_memlimit_mutations.md) — runs this table.
- [`test_memfloor_mutate`](test_memfloor_mutate.md) — the older floor-knob table.
- [`codegraph_safe`](codegraph_safe.md) — the code under test.

## Last verified date

2026-12-09 — the whole file read at this revision; every anchor checked to apply.

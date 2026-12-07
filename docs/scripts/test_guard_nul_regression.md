# test_guard_nul_regression — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:41:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The contract it pins](#the-contract-it-pins)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_nul_regression.sh` (72 lines).
Tests under test: [`guard-destructive-paths`](guard-destructive-paths.md).

## Overview

A regression for canon self-scan item 3 (`docs/design/canon_self_scan_triage_2026_10_31.md`). The
measured RED, quoted from the header (lines 2-8): the guard **ignored NUL bytes**, but a shell
reading stdin **drops** them, so `rm -rf /ho<NUL>me` (JSON `\u0000`) executes as `rm -rf /home`
while the guard allowed it — rc=0, for Bash and for a Write of a script. `realpath()` raising
`ValueError` on a NUL was swallowed by `except Exception: return None`, the silent default under
review.

This is the false-**null** class in its purest form: the instrument did not crash, it returned a
clean allow, and only a control needle exposed the blindness.

## Prerequisites

- `bash`, `python3`; the guard as a sibling file.

## Usage

```sh
bash scripts/hooks/test_guard_nul_regression.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| `1` | at least one case disagreed |

## The contract it pins

Three clauses, each a separate case class (header lines 7-9):

1. The **NUL-stripped text the shell would run is analysed too** — a destructive command under NUL
   padding BLOCKS (`rc 2`).
2. **Benign NUL text is not blocked** — no false positive from the fix. A fix that blocks every
   payload containing a NUL would break ordinary binary-adjacent content.
3. An **unexpected exception inside the realpath handling fails closed** (`rc 2`) instead of
   silently allowing. This is the §11.4.201(4) conservative-safe default: an unresolvable input
   refuses, it does not pass.

The header also names the test types it covers — unit-ish (direct `real_alias`), e2e (real hook
invocation), security, chaos (NUL placements) — so the case classes are traceable to §11.4.27/§11.4.169.

## Edge cases

- A NUL in the JSON is written as `\u0000`; a case that puts a literal NUL byte in the shell source
  instead tests a different transport.
- The exception-path case is the one most likely to rot: it requires the guard to keep its
  `except` behaviour fail-closed. If a future refactor makes the exception unreachable, the case
  must be re-pointed at the new seam rather than deleted.

## Internal behaviour

Build NUL-bearing payloads → invoke the guard twice (Bash payload and Write payload) → assert the
observed status → assert the benign control allows.

## Related scripts

- [`guard-destructive-paths`](guard-destructive-paths.md) — the guard.
- [`test_guard_bypasses`](test_guard_bypasses.md), [`test_guard_destructive_paths`](test_guard_destructive_paths.md)
  — the sibling suites.
- §11.4.201(4) / §11.4.201(6) for the fail-closed and false-null rules.

## Last verified date

2026-12-05 — the whole file (72 lines) header and contract read at this revision. Not executed.

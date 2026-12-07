# test_heavy_suite_slot.sh — behaviour tests for the heavy-suite limiter

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What is asserted](#what-is-asserted)
- [Edge cases and test-design traps found while writing it](#edge-cases-and-test-design-traps-found-while-writing-it)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

Proves `scripts/lib/heavy_suite_slot.sh` actually bounds concurrent heavy-suite
execution. Every case is a **behaviour** assertion driven with real concurrent
processes — a limiter that merely *exists* proves nothing, so nothing here
greps the library for a function name and calls it done.

## Prerequisites

- `bash` 4+, `flock(1)`, `mktemp`
- A writable `TMPDIR`

## Usage

```bash
bash tests/lib/test_heavy_suite_slot.sh
```

Or with an explicit repo root:

```bash
REPO=/path/to/constitution bash tests/lib/test_heavy_suite_slot.sh
```

Exit `0` iff every assertion passes. Prints `TOTALS: assertions=N failures=M`
and `HEAVY_SUITE_SLOT: PASS|FAIL`.

## What is asserted

| Group | Assertion |
| --- | --- |
| structural | library exists, is `bash -n` clean, exports `acquire` and `release` |
| configuration | `HEAVY_SUITE_SLOTS` of `0`, `abc`, `-1` each refused with exit 2 |
| the bound is real | with 1 slot held, a second contender is REFUSED with exit 75 |
| refusal is legible | the refusal message names the guard, not a bare status |
| release frees | a slot is acquirable again after release |
| crash safety | a holder killed with TERM does not leak its slot |
| N slots | 2 slots admit 2 holders and refuse the third, with a legible message |

## Edge cases and test-design traps found while writing it

Each of these made a **correct** library look broken, or nearly hid a real bug:

1. **`kill -TERM $$` inside a subshell kills the PARENT.** `$$` is the parent
   pid in a subshell, so the "crashed holder" case killed the test harness
   itself and the run hung until an outer timeout. Fixed by using a child
   `bash -c` so the process that dies is genuinely the slot holder.
2. **A timing race made a correct refusal look like success.** The holder slept
   3s while the waiter polled in 2s steps, so it refused at exactly t=3 — the
   instant the holder released. The margin is now wide enough that a refusal
   cannot coincide with a release.
3. **An `out` variable captured but never asserted** left the "message names the
   guard" claim unproven in one group. It is now asserted, not just captured.

## Internal behaviour

Each case uses its **own** lock directory (`mktemp -d`), so a stray slot from
one case cannot mask another. Background holders are `wait`ed before the next
case starts.

## Related scripts

- `scripts/lib/heavy_suite_slot.sh` — the library under test
- `docs/scripts/heavy_suite_slot.md` — its user guide

## Cross-references

§11.4.224 (test-first), §11.4.201 (a guard must assert the real condition),
§11.4.67(6) (exec redirection scoping), §12.6, §11.4.225.

## Last verified

2026-12-06 — `TOTALS: assertions=13 failures=0`, `HEAVY_SUITE_SLOT: PASS`.

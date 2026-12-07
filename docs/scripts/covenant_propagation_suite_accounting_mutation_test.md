# covenant_propagation_suite_accounting_mutation_test.sh — the §1.1 proof that a failing self-test reaches the suite's exit code AND its tally

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why it exists — a measured false PASS](#why-it-exists-a-measured-false-pass)
  - [The five directions](#the-five-directions)
  - [The seven accounting mutants](#the-seven-accounting-mutants)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for the **failure accounting** of `covenant_propagation_suite.sh` in `gates` mode. A
failing engine self-test — or a failing accounting self-test — must reach three things: the suite's **exit
code**, its **"N non-zero" summary tally**, and its **printed entry line**. The consumer's
`CM-COVENANT-PROPAGATION-SUITE` gate reads exactly those (rc + tally).

### Why it exists — a measured false PASS

Round-3 review `N1`: the SELFTEST entry's accounting line had no paired mutation. Reviewer mutant `RM1`
rewrote it to `if false; then …`; **on its own that changes nothing visible**, but together with an engine
mutant (`ME1`) the suite printed `0 non-zero`, exited `0`, and the consumer gate read **PASS while the engine
self-test was failing**. The consumer's own suite mutation test only rewrites the gate loop's accounting
line, so nothing caught `RM1`.

This is the archetype of a **two-mutation defect**: each edit alone is harmless, and only the pair produces
a false PASS. It is why a per-assertion mutation (not merely a per-file one) is the standard here.

### The five directions

The test copies the REAL suite, engine, compact self-test, data pack and the first row's two wrappers into a
sandbox. The suite runs in `gates` mode with `COVENANT_PROPAGATION_ANCHORS` pointing at a one-row stub pack
whose single gate exits `0`, so the suite's result depends only on the self-test entries.

| Direction | Setup | Caught as |
| --- | --- | --- |
| `NC` | stub self-test exits `0`, engine clean | suite rc `0`, `0 non-zero` (false-positive guard) |
| `D1` | REAL compact self-test + engine mutant `ME1` | rc `1`, tally ≥ 1, SELFTEST entry rc ≠ 0 |
| `D2` | stub self-test exits `1` | same three signals |
| `D3` | self-test file absent, engine present | entry rc `2` |
| `D5` | `INNER` unset, accounting self-test is a stub exiting `1` | caught on the **ACCOUNTING** entry |

### The seven accounting mutants

Applied to the sandbox suite copy (exact old → new text, applied exactly once, the copy still parses); each
must turn its named direction into a **not-caught** run: `SA1` (=`RM1`) `if [ "$rc" -ne 0 ]` → `if false`
(flips `D2`); `SA2` `rc=$?` → `rc=0` (`D2`); `SA3` missing-self-test `rc=2` → `rc=0` (`D3`); `SA4` the
SELFTEST block guard points at a file that never exists (`D2`); `SA5` final `|| exit 1` → `|| exit 0` (`D2`);
`SA6` `bad=0` re-inserted before the gate loop, resetting the tally (`D2`); `SA7` the ACCOUNTING entry `case`
line neutralised (`D5`).

`SA5` and `SA6` are the two that a "does the suite run" check would miss: one removes the exit status, the
other resets the tally while the log still shows the failure.

## Prerequisites

`bash`, the real suite, engine, its two lib siblings, the compact self-test, the data pack, and a `mktemp`
sandbox. The tracked suite and engine are `sha256`-compared at the end.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_suite_accounting_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== ACCOUNTING PAIR VALID: 5 directions demonstrated, 7 accounting mutants seen ===` |
| `1` | `=== ACCOUNTING PAIR NOT DEMONSTRATED: <n> failure(s) ===` |
| `2` | environment error |

## What a FAIL means, and the top three causes

1. **`SA5` or `SA6` survived** — a failing self-test no longer reaches the exit code or the tally. That is
   the exact `RM1`+`ME1` false PASS, restored.
2. **`D3` not caught** — an absent self-test file reads as success rather than `rc 2`, so a deleted check
   looks like a passing one.
3. **`NC` failed** — a clean run is reported as failing, so the suite blocks healthy work.

## Related scripts

- `scripts/gates/covenant_propagation_suite.sh` — the suite under test.
- `covenant_propagation_engine_compact_mutation_test.sh` — the engine self-test these directions mutate.
- `suite_verdict_set_check_mutation_test.sh` — the consumer-side reader whose rule table pins what the suite must print.
- `Constitution.md` §1.1, §11.4.227(B), §11.4.115(F), §11.4.201(6).

## Last verified

2026-12-05T05:26:00Z — read directly from
`scripts/gates/covenant_propagation_suite_accounting_mutation_test.sh` (lines 1–40 and the tail). Not executed here.

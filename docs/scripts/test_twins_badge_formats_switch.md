# test_twins_badge_formats_switch.sh — tests + paired mutations for the Twins badge and the formats-export switch

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:14:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Proves the Twins badge and the constitution's one formats-export switch
(`config/formats_export.conf`, default `false`) behave correctly in every combination of switch state
and twin state. Each case drives the **real** `scripts/badges/compute_badges.sh` on a throw-away git
fixture.

The case set, as named in the file:

| Case | State | Expected |
| --- | --- | --- |
| `OFF_CLEAN` | switch off, no twins | GRAY "markdown only", Readiness green, `TWIN_DOCS=0` |
| `OFF_STALE` | switch off, stale twins present | still GRAY, still nothing probed — twins are not demanded |
| `DEFAULT` | no `DOCS_EXPORT`, shipped conf (`false`) | GRAY — the shipped default is Markdown-only |
| `ON_STALE` | switch on, twins older than the `.md`, header declares them pending | AMBER "0/2 current", Readiness amber |
| `ON_UNTRACKED` | switch on, stale twins, header silent | RED, Readiness red |
| `ON_MISSING` | switch on, twins absent | never green — an absent sibling is not "current" |
| `ON_CURRENT` | switch on, twins newer than the `.md` | GREEN "2/2 current" |
| `BLIND` | `formats_export_lib.sh` absent next to the script | exit `2`, no row — never a guessed or green badge |

## Prerequisites

`bash`, `git`, `sed`, `grep`, `sha256sum`; **not** `python3`. The real `compute_badges.sh`,
`scripts/formats_export_lib.sh` and `config/formats_export.conf` must exist — the suite refuses to run
without them rather than testing nothing.

## Usage examples

```bash
bash scripts/badges/test_twins_badge_formats_switch.sh
```

Exit `0` all PASS · `1` a case or a mutation check failed.

## Edge cases

**The BLIND case is a first-class expectation.** When the shared switch library is missing the computer
must produce **no row at all** and exit `2`; a badge computed without knowing whether exports are on
would be a guess, and a guessed badge is worse than no badge.

**"Switch off" must stop the probing, not just change the colour.** `OFF_STALE` asserts `TWIN_DOCS=0`,
which is the check that the off branch really does nothing rather than computing and then discarding.

**An absent sibling is never "current".** `ON_MISSING` exists because "no twins" and "twins are fine"
are trivially confusable in a staleness comparison, and only one of them is good news.

**Seven mutations, each on a copy of the computer.** `M1` removes the OFF branch, `M2` probes twins while
OFF, `M3` inverts the staleness comparison, `M4` removes the absent-twin rule, `M5` removes the BLIND
return, `M6` lets gray move the Readiness gauge, `M7` flips the shipped conf default to true. The case
set must fail for each, otherwise the test is decoration.

**The control needle is a fabricated token.** `NEEDLE` is asserted absent on every row, proving the
assertion helper can say no.

## Internal behaviour

The suite verifies its three required inputs up front (exiting `2` as BLIND if any is missing), creates
a temp fixture repository, and for each case writes the switch conf, the `.md` and its twins with
controlled mtimes, optionally ensuring the header declares twins pending, then runs the real computer
and asserts on the Twins row text/colour, the Readiness colour and the `TWIN_DOCS` count. The mutation
legs copy the computer, apply one edit, and require the same case set to fail.

## Related scripts

`scripts/badges/compute_badges.sh` (the computer under test) · `scripts/formats_export_lib.sh` (the
switch implementation the BLIND case removes) · `test_static_badges.sh` (the sibling suite for the
static badge passthrough).

## Last verified

2026-11-04.

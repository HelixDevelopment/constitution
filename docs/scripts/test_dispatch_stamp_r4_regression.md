# test_dispatch_stamp_r4_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`test_dispatch_stamp_r4_regression.sh` is the regression guard for finding **R4-I2** of T048 round 4 (the
independent Opus-xhigh review of SpecKit-004 "fast-dev-cycles" User Story 1). The finding, quoted verbatim
in the header, is precise: R3-M1's fix (a neutral `WIT` fallback replacing a hardcoded project-specific
`ATM` literal in `_fc_default_item_prefix()`) had **no regression test**, and the fallback path is
**UNREACHABLE in normal use** — so the reviewer measured *identical* pass/fail counts before and after
putting the old literal back, meaning the then-current suite could not tell the fix from its absence.

This file exists to make that specific path reachable and observable, which is why it is not a duplicate of
`test_dispatch_stamp.sh`: that suite's Section G (jq-absent AWK fallback) overrides the item grammar with
`FC_DISPATCH_ITEM_ID_RE='ATM-[0-9]+'`, a full regex override that `dispatch_stamp.sh` checks **before** ever
calling `_fc_default_item_prefix()`. Section G therefore never exercised — and by design was never intended
to exercise — the R3-M1 fix.

## Prerequisites

- `bash`, `python3` for payload synthesis.
- `dispatch_stamp.sh` beside this file (resolvable as `$DS`), plus a `release_prefix.sh` reachable in the
  default resolution tiers for the positive case.
- `mktemp -d`, removed on exit.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp_r4_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every regression assertion held, including the "failing `release_prefix.sh` is a notice, not a crash" case. |
| `1` | A case diverged, or setup failed (`mktemp -d` failure, `dispatch_stamp.sh` not found). |

The header states the contract as "exit 1 = one or more cases diverged". Only `0` and `1` are emitted; no
`2`/`3`/`4`, so this suite is narrower than the C-001 table.

## Internal behaviour

- **The guard proves the path is reachable, not merely present.** It runs `--extract-item-id` on
  `item=WIT-42` and requires the exact output `WIT-42|0`, then runs GUARD mode and requires `|0` (allow).
  The paired negative is `item=ATM-42` in GUARD mode, which must yield `|2` (block) — so the derivation is
  genuinely producing `WIT`, not accepting everything.
- **A deliberately failing `release_prefix.sh`** (`exit 3`) is injected to assert GUARD mode emits a notice
  naming exit 3 rather than crashing or silently allowing. That fixes the *observable* shape of a
  resolution failure, which is the point the reviewer's finding turned on.
- **The `WIT` branch is the R3-M1 fix itself**: `_fc_derive_key_prefix("")`'s neutral no-letters branch, so
  the suite is asserting a decoupling property (§11.4.28/§11.4.177 — no project-specific literal inside a
  project-agnostic constitution submodule), not a cosmetic string.

## Edge cases

- **Running against a real checkout with a normal `PATH`** makes `release_prefix.sh` resolve successfully,
  which is exactly why the fallback needs an injected failing stub to be observable at all.
- **UNCONFIRMED:** the header records that `bash constitution/scripts/release_prefix.sh` on the authoring
  host prints `atmosphere` unconditionally, so the WIT branch never executes in ordinary use. The suite
  therefore proves the branch *when forced*, not that it is commonly hit.
- **A missing `dispatch_stamp.sh`** exits `1` rather than skipping.

## Related scripts

- `test_dispatch_stamp_r5_regression.sh` — the sibling round-5 guard for `release_prefix.sh`'s own
  `_hrp_project_root()` cwd-dependence; the two findings are adjacent but distinct.
- `test_dispatch_stamp.sh` — the broad suite whose Section G bypasses the code this file covers.
- `test_dispatch_stamp_r6_mutations.sh` — runs this suite as one of five per-mutant guards.

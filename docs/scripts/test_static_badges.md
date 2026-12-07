# test_static_badges.sh — behavioural tests + paired mutations for the static badge passthrough and dotted-patch tags

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:12:00Z |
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

The test suite for two related pieces of the badge computer: the **static (non-derived) badge
passthrough list** in `config/static_badges.list`, and **dotted-patch release tags** in the Version
badge.

Every case drives the **real** `scripts/badges/compute_badges.sh` and the **real** gate scripts
(`cm_badge_*.sh`, `cm_readme_badge_row_at_top.sh`) on throw-away git fixtures — no mocks. The coverage
is deliberately spread across types: unit (the static grammar and the version regex), integration
(computer + gates), end-to-end (the repository's own README via `--check`), security (badge-text
injection), chaos (missing, odd or unreadable config), determinism ×3, idempotency, performance, the
derived-colour guarantee, and paired mutations M1–M6 applied to a **copy** of the tool tree.

## Prerequisites

`bash`, `git`, `sed`, `grep`, `sha256sum`. `python3` is not required. A writable temp directory.

## Usage examples

```bash
bash scripts/badges/test_static_badges.sh
STATIC_TEST_SRC=/path/to/other/tree bash scripts/badges/test_static_badges.sh
```

Exit `0` all PASS · `1` a check failed · `2` BLIND.

## Edge cases

**The control needle is a fabricated badge token.** `NEEDLE='ZZ_FABRICATED_NEEDLE_ZZ'` is asserted
**absent** on every row, which proves the assertion helper can say no. Without that, a suite whose
comparisons always match would pass everything.

**Exit `2` means BLIND, not failed.** A temp directory that cannot be created makes the suite
unrunnable, and reporting that as a plain failure would let a host problem be filed as a badge defect.

**Mutations run against a copy.** M1–M6 each break one guarantee (`--check` behaviour, the static
grammar, the derived-colour rule, tag parsing) on a copy of the tool tree, and the case set **must**
then fail. A mutation that survives is the finding.

**The suite runs the repository's own README.** The end-to-end leg is the real document, which is what
keeps the fixture grammar from drifting away from the shape the project actually publishes.

**`STATIC_TEST_SRC` retargets the source tree.** Used to run the same suite against another checkout,
including a pre-change snapshot, which is how a regression in the tool shows up as a red suite rather
than as a silently different fixture.

## Internal behaviour

`ok()` / `bad()` / `chk()` accumulate the pass and fail counters and print one line per assertion;
`has()` is the substring predicate the row checks use. The suite builds a git fixture repo, writes the
`config/static_badges.list` and README shapes each case needs, and then invokes the real computer and
gates, reading their exit codes and the produced README rows. Determinism legs run the same case three
times and compare output hashes; idempotency re-runs the computer and requires byte-identical output.

## Related scripts

`scripts/badges/compute_badges.sh` (the computer under test) · `test_twins_badge_formats_switch.sh`
(the sibling suite for the Twins badge and formats-export switch) · `scripts/gates/cm_badge_*.sh` and
`cm_readme_badge_row_at_top.sh` (the gates exercised here).

## Last verified

2026-11-04.

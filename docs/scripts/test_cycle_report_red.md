# test_cycle_report_red.sh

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

T023 RED baseline for `cycle/cycle_report.py` — SpecKit-004 User Story 1, contract
`cycle-time-report-cli`. It proves the tool does **not** exist today and documents, as executable contract stubs
plus fixture files, the four behaviours `tasks.md`'s T023 line names:

1. a missing record's stage is the literal **`UNMEASURED: <instrument>`**, **never a number**;
2. an **empty window** reports `no data in window [from, to]`;
3. a **golden fixture** built from ATM-953's **real, hand-verified `item_history` rows**;
4. a **negative control** — an item with every instrument present yields **zero** `UNMEASURED` tokens.

The GAP is documented with a specific verification: measured 2026-09-28 against git HEAD
`ada22d2778276b15e891e263b6243e8129d824a1`, `constitution/scripts/fastcycle/` contained only `lib/`
(`fc_common.py`, `fc_common.sh`, `host_guard.sh`), `tests/`, `run_all.sh` and `check_deps.sh` — **there was no
`cycle/` subdirectory at all**, so neither `cycle_report.py` nor its siblings `select_sample.py` /
`baseline_replay.sh` existed. `tasks.md`'s T041 line names the implementer explicitly as a later, separate task.

Pointer fact worth knowing: the file is 2366 lines because it carries not only the absence proof but a large
`r5_builder_mutant` block that mutates a *builder* to reproduce round-5 reviewer shapes, e.g. `frm <= …[:10] <= to`
rewritten to `frm < …[:10] <= to` (a boundary-off-by-one) and `_instant(off, tz)` rewritten to `_instant(off, "Z")`
(UTC-only handling where an offset is required).

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- The ATM-953 history rows the golden fixture is built from — they are checked in as fixtures, not read live.
- `fc_common.py` and its siblings under `lib/`, plus `scripts/fastcycle/run_all.sh` and `check_deps.sh` as the
  directory contents the absence check asserts.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_cycle_report_red.sh
```

No flags and no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The RED baseline held: the tool is absent and every stub/fixture assertion passed. |
| `1` | Any check failed (`failx()` sets `fail=1`). |

Points to state plainly:

- The file ends with **`exit $fail`**, not `exit 1`. It is safe today only because `failx()` assigns the literal `1`
  (line 118), so the reachable statuses are `0` and `1`. A future `fail=$((fail+1))` would leak codes `2`, `3`, `4`…
  into a caller that reads them as C-001 rows. Logged as fragility, not a defect.
- **There is no `SUMMARY` line.** Unlike the `PASS:`/`SUMMARY pass=… fail=…` suites in this group, this file
  reports by exit status and by the terminal prose block only; a reader cannot count passes from the output.
- No `77` skip path: a missing tool is the *expected* RED state, not a skip, so `0` here means "the RED polarity is
  still correctly observed" — the inverse of the usual reading, and the single most likely misread of this file.
- The asserted tool-side shapes (`UNMEASURED: <instrument>`, `no data in window [from, to]`) are strings, not codes;
  a status-only reading loses which of the four behaviours was checked.

## Internal behaviour

- An **absence check** on the `cycle/` subdirectory — the committed directory listing is verified, not a glob that
  could silently match nothing.
- The four behaviours are encoded as **executable contract stubs** plus fixture files: the contract is testable the
  moment T041 lands, because the stubs already specify the exact expected shapes.
- The golden fixture uses ATM-953's **hand-verified** `item_history` rows, so the expected numbers are traceable to a
  real item rather than to a synthetic record that agrees with whatever the tool later computes.
- The **negative control** (an item with every instrument present ⇒ zero `UNMEASURED` tokens) is what stops a
  "always emit UNMEASURED" implementation from passing; without it, the UNMEASURED rule could be satisfied by
  refusing to measure anything.
- The `r5_builder_mutant` block reverts two specific boundary/timezone decisions in a *builder* copy and requires
  the pre-fix shape to reappear — a guard-viability check rather than a product assertion.

## Edge cases

- **The absence claim ages.** Once `cycle/cycle_report.py` lands, the RED branch flips to GREEN and the file's
  absence section becomes history; the fixture and mutant sections remain load-bearing.
- **Real-data fixture drift.** ATM-953's rows are pinned in the fixture, so a later edit to the tracker does not
  change the expected values — good for determinism, but it means the golden reflects the item's state at authoring
  time.
- **Not covered:** what a *partial* window reports, and any behaviour outside the four named contract points.
- Producer ≠ verifier: the file documents the contract and proves absence; it never implements `cycle_report.py`.

## Related scripts

- `cycle/cycle_report.py` — the T041 implementation this baseline constrains.
- `test_cycle_report_s12_fix_red.sh` — the S12 remediation guard for three defects found in the **already-landed**
  implementation; read together, the two files show the contract and then its first real failures.
- `test_baseline_replay_red.sh` — the sibling RED baseline for `baseline_replay.sh` (T043), named in this file's
  GAP paragraph.
- `docs/scripts/fc_common.md` — the conventions layer the eventual implementation must emit through.

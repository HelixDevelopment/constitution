# test_gate_audit_red.sh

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

T058 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 2) for
`constitution/scripts/fastcycle/gates/gate_audit.py`, the implementation of `plan.md` T-C08 — *"Gate audit: vacuous,
duplicate and single-mention gates; propagation-family consolidation"*.

It proves the tool is **absent today** by **genuinely invoking it** — never merely `[ -f ... ]` — and ships fixtures
for the task line's two named behaviours: **golden-bad**, where a removal without a transferred-mutation record is
refused; and **golden-output**, where the table-driven propagation loop gives per-id verdicts identical to the
existing blocks. It also covers the taxonomy T-C08's own "Work:" line requires `classify()` to compute: **executing**
/ **named-only** / **vacuous**.

**The gap, verified directly (2026-09-28):** `plan.md` places `gate_audit.py` under
`constitution/scripts/fastcycle/gates/`, and that directory **did not exist** (`ls` → *No such file or directory*).
`tasks.md`'s own T064 line names the implementer as a later, separate task — this file's author never implements it
(§11.4.240 producer ≠ verifier).

**CLI-contract alignment (§11.4.251 / §11.4.227):** the sibling `test_catchset_compare_red.sh` (T050, already
landed) already exercises
`gate_audit.py transfer-proof --config <yaml> --gate <id> --into <survivor-gate-id> --out <path>`. This file
**reuses that exact sub-command shape** rather than inventing a second, incompatible one — one tool, one interface,
never two divergent specs for the same not-yet-built script.

## Prerequisites

- `bash`, `python3`.
- A usable `TMPDIR` (`mktemp -d`, else `exit 2`).
- `fixtures/gate_audit/` with the `expected.json` per fixture.
- Five **real, frozen** propagation-gate files from the live repo for the golden-output check.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_gate_audit_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every REAL invocation matched its fixture's recorded expected outcome. |
| `1` | At least one assertion reported `NOT ok`. |
| `2` | The scratch directory could not be created (`TMPDIR` unusable). |

Today the run exits **`1`** — and that is correct. While the tool is absent, `python3` refuses to open the
nonexistent script (`exit 2`, no output), which **never matches any fixture's real expected outcome**, so every
assertion reports `NOT ok`. The file is **self-flipping by construction**: once T064 lands, the same blocks keep
testing something real with **no further edits**, because the assertion was always *"does the real invocation match
the fixture's real expected outcome"*, never *"does the invocation merely fail"*.

## Internal behaviour

- **RED, not a contract-stub bluff** (§11.4.1 / §11.4.6): the file does not print prose describing the absent tool
  and exit 0 regardless. It invokes `python3 $GATE_AUDIT ...` with realistic, contract-shaped arguments and asserts
  the **exact** exit code / classification / verdict from that fixture's `expected.json`.
- This file **adds** three things T050 does not cover: **(a)** the **false-transfer-log-cited** case — a log *is*
  cited but proves the survivor does **not** fail on the removed gate's mutation (distinct from T050's "no record at
  all"); **(b)** the `classify()` taxonomy via a **new** `classify --config <yaml> --gate <id>` sub-command
  introduced here; **(c)** the golden-output check against **five real, frozen propagation-gate files** from the live
  repo, rather than synthetic ones.
- **Three independent §11.4.273 control needles.** Needle **#1**: before trusting "`gates/gate_audit.py` is absent"
  as a finding, a **known-present sibling** (`$FC/lib/fc_common.sh`) is confirmed to resolve through this file's own
  relative-path construction first. Needle **#3**: `gate_removed.sh` genuinely **FAILs** (`exit 1`) against its
  fixture — proving the fixture can detect a removal at all. Without these, "absent" and "my path construction is
  broken" return the identical quiet result.
- The golden-output fixture compares **per-id verdicts**, so a consolidation that changes one gate's verdict while
  preserving the total count is caught.

## Edge cases

- The whole file's polarity is inverted today: `NOT ok` is the **expected** state until T064 lands. A green run now
  would mean either the tool landed or the invocation stopped being real — the second is the dangerous one, which is
  why the assertion compares against recorded expected outcomes instead of asserting failure.
- The "tool absent" finding is only as good as needle #1. If the relative-path construction were broken, the sibling
  needle fails **first**, so the absence claim is guarded — but a later change to `$FC` resolution could still
  produce a genuine `exit 2` from the wrong cause; the expected-outcome comparison is what distinguishes them.
- `classify` is a sub-command this file **introduces**; if T064 implements a different name, the fixtures must be
  updated, and the file's own note about avoiding two divergent specs is the reason to change the contract rather
  than fork the test.
- The five frozen propagation-gate files are **copies**, so they do not track live edits; a propagation-family
  consolidation that changes the live files without touching the frozen set passes the golden-output row.

## Related scripts

- `scripts/fastcycle/tests/test_catchset_compare_red.sh` — T050; the `transfer-proof` sub-command shape this file
  reuses.
- `scripts/fastcycle/tests/fixtures/gate_audit/` — the fixtures and their `expected.json` records.
- `scripts/fastcycle/lib/fc_common.sh` — the known-present sibling used as control needle #1.
- `scripts/fastcycle/gates/gate_audit.py` — the tool this RED baseline targets (absent when written).

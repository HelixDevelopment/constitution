# test_escape_classify_red.sh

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

T086 RED test for `closure/escape_classify.py` — spec 004-fast-dev-cycles, User Story 3, contract
`closure-refusal.md` **EC-001..EC-003**, `data-model.md` §6.1–6.2, plan T-D01, FR-009, SC-004.

It pins the **DEC-19 closed-list classifier** before T094 implements it:

- **E1..E9** escape mechanisms, exactly **one primary** per reopened item;
- **≥ 1 hash-matched `EvidencePath`** per non-`E9` entry;
- **row count == distinct reopened items** in the window.

RED polarity at authoring: confirmed 2026-09-29 that `constitution/scripts/fastcycle/closure/` held only a
`.gitkeep`, so every fixture was expected to fail every real check until T094 landed. Two design decisions make the
file survive that transition unedited:

- **One code path for RED and GREEN** (§11.4.115, "one source, two roles"): "every assertion below reads its
  expected/observed values from files (each fixture's own `expected.json`, the tool's own `--out` JSON / stderr),
  never from an if/else branch on 'does the tool exist yet'".
- **No assumed envelope key.** The checker "recursively searches the parsed JSON document for any dict carrying
  `"item_id" == <expected>` and reads that dict's fields directly", so it is robust to T094's eventual top-level
  container choice while still performing a real per-field comparison (§11.4.107(10)/§11.4.201) — not a vacuous
  "the JSON parsed" check.

## Prerequisites

- `bash`, `python3`, `sqlite3`, `mktemp`.
- The **real, already-tracked project config** `config/fastcycle/fastcycle.yaml` (which declares
  `paths.workable_items_db: docs/workable_items.db`) — never a fixture-invented config. Invocation uses
  `cwd=$ROOT` so the config's relative paths resolve against the repo root.
- Fixtures under `tests/fixtures/escape_classify/` following the **C-005 self-validation triple** naming
  convention (golden-good / golden-bad / negative-control).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_escape_classify_red.sh
```

The contract's invocation, which the fixtures drive:

```bash
python3 scripts/fastcycle/closure/escape_classify.py --config <cfg> --as-of <date> \
  --window-days 0 --classifications <input.yaml> --out escape.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `SUMMARY pass=N fail=0` — every fixture and the count check held. |
| `1` | `SUMMARY pass=N fail=M` with `M>0`; emitted by the explicit `[ "$FAIL" -eq 0 ] && exit 0 \|\| exit 1`. |

The **tool's** contract (contract `closure-refusal.md` "Exit codes" line 51), asserted here:

| Code | Meaning |
| --- | --- |
| `0` | valid + complete |
| `1` | missing / extra / invalid entries |
| `3` | **needle failure** — a known reopened item (default **ATM-953**, reopen event 2026-07-28) not enumerated |
| `4` | **DB unreadable** |

Notes worth stating:

- The suite's **RED-state observation is empirical, never assumed**: `python3 <absent-path> …` returns `rc=2` with
  `python3: can't open file …: [Errno 2] No such file or directory` — verified before writing the test (§11.4.6),
  and never one of the contract's own codes, with no `--out` file ever created. So a RED run's `1` is the *suite*
  failing, not the tool refusing.
- **`3` is a needle-failure code, not a generic `3`.** Unlike C-001, where `3` means "self-test failed / no document
  written", here it means the known-reopened-item control needle was not enumerated — a different meaning on the
  same number across two vocabularies. That is a real cross-contract hazard for any shared runner.
- The count check cross-checks **live** against `docs/workable_items.db`'s own `COUNT(DISTINCT atm_id)` for the
  exact window rather than against a frozen claim — the same live-DB control-needle technique
  `test_cycle_report_red.sh` uses.

## Internal behaviour

- Four fixtures, each with `input.yaml` (the analyst-authored classification: real `item_history` rowids plus real,
  existing, sha256-hashed evidence files) and `expected.json` (the subset of fields asserted, with its own provenance
  notes):

| Fixture | Role |
| --- | --- |
| `ec_good_atm953_e1` | golden — ATM-953 → **E1 wrong-layer-evidence** (`data-model.md` §6.1 E1 cites ATM-953 by name) |
| `ec_good_e7_design_reconsidered` | golden — SPK-609 / ATM-610 / ATM-611 → **E7 design-reconsidered**; also the count check's natural 3-item window |
| `ec_bad_no_evidence_path` | golden-bad — a row with no evidence path must fail (EC-002) |
| `ec_negctrl_atm799_e4_no_e9` | negative control — an item with complete evidence classifies **without E9** |

- The negative control's assertion is deliberately split: **`primary != E9` is load-bearing**, while **`primary == E4`
  is that fixture's own grounded, evidenced claim** — the file distinguishes "the property the suite depends on" from
  "this fixture's particular answer", which is unusually careful.
- `--window-days 0` means `[D, D]` inclusive, matching the `window.from = as_of - window_days` /
  `BETWEEN window.from AND window.to` convention already implemented in `cycle_report.py` — cited, not re-guessed.
- The count check runs as its own labelled section and deliberately does **not** attempt to classify the tracker's
  full real 24-distinct-item window — a scope fence stated in the header rather than implied.

## Edge cases

- **`UNCONFIRMED:` items are marked as such, not hidden.** The contract's "Invocations" section fixes the flag names
  verbatim, but the *test's own* choices — the real `--config` file, the window semantics, the
  `EscapeClassification`/`EvidencePath` field names, and the robust-nested-lookup strategy — are "binding on T094
  unless T094 records an explicit, evidenced deviation".
- **`classified_by` / `reviewed_by`** (named in `data-model.md` line 184) are the tool's own output provenance and are
  deliberately **not** supplied as fixture input — EC-002 lists no such input requirement.
- The DB is read live, so a tracker whose rowids shift makes the fixtures' `item_history` rowids stale — the count
  check would still cross-check, the per-entry assertions would not.
- **Not covered:** the full 24-item window, and any malformed analyst input — that is
  `test_escape_classify_malformed_red.sh`'s subject (finding R1-M3).
- Producer ≠ verifier: this file and its fixtures are authored at the RED step (T086); T094 implements the tool.

## Related scripts

- `test_escape_classify_malformed_red.sh` — the R1-M3 companion for malformed analyst input.
- `closure/escape_classify.py` — the tool under test (T094).
- `test_cycle_report_red.sh` — the source of the live-DB control-needle technique and the window convention.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the consumer gate used by the malformed companion.

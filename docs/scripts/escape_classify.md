# escape_classify.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:12:00Z |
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

`escape_classify.py` **validates an analyst-authored escape classification** against the reopen events the
live tracker database actually records in a window, and against the DEC-19 closed-list contract.

It does **not** derive a classification from keywords. `input.yaml` is the analyst's own judgement; the tool
checks only that the judgement is *complete* (one entry per distinct reopened item in the window — no
missing, no extra, EC-001), *valid* (closed-set membership plus hash-matched evidence — EC-002), and then
emits the per-primary / per-item-type distribution (EC-003). A tool that guessed classes from keywords would
be inventing the very evidence it then validates (§11.4.240 producer ≠ verifier).

Contract source: `contracts/closure-refusal.md`, EC-001..EC-003, plus `data-model.md` §6.1-6.2.

## Prerequisites

- `python3`, `PyYAML` (the classification input is YAML).
- A tracker SQLite database readable by the config.
- `input.yaml` with exactly one `primary` per reopened item, drawn from E1..E9; optional `contributing`; a
  §11.4.34 `detection_channel`; and at least one hash-matched `EvidencePath` for every non-E9 entry.

## Usage examples

```bash
python3 scripts/fastcycle/closure/escape_classify.py \
  --config fastcycle.yaml \
  --as-of 2026-12-04 \
  --window-days 30 \
  --classifications input.yaml \
  --out escape.json
```

The window is `from = as_of - window_days`, `to = as_of`, inclusive `BETWEEN` — the convention already
established by the sibling `cycle_report.py`, cited rather than re-guessed.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The classification is valid **and** complete. |
| `1` | Missing, extra or invalid entries — a finding, and the finding *is* the output. |
| `2` | Usage error: missing/unparseable `--config`, `--config`/`--as-of`/`--window-days`/`--classifications`/`--out` absent, or the YAML not parseable (C-001 row 2). |
| `3` | Needle failure — the DB query did not return a known reopened item (default `ATM-953`, reopen event `2026-07-28`), so the query itself is unproven. |
| `4` | The database is unreadable; no honest verdict is possible (C-001 row 4). |

The `3`/`4` split is the §11.4.201(7)(b) control-needle rule made mechanical: a DB query that returns
*nothing* is indistinguishable from a DB query that is *broken* until a known-present row is found. A later
reopen of a different item does not invalidate the default needle — it is one known anchor, not a census.

## Internal behaviour

- It **never re-derives** a class. The only computation over `input.yaml` is set comparison against the
  window's reopened items and closed-set membership of the values supplied.
- Evidence paths are compared by **hash**, not by presence. A path that exists but whose bytes changed no
  longer matches, which is what stops an "I attached evidence" claim from surviving an edit to that
  evidence.
- Distribution output is keyed twice — by `primary` class and by item type — because the same escape class
  can be dominated by one item type, and a single aggregate hides that.

## Edge cases

- **A reopened item missing from `input.yaml`** is a completeness finding (`1`), not a skip. A silent skip
  is the undercounting hole §11.4.214 was minted to close.
- **An extra entry for an item not reopened in the window** is equally a finding — it inflates coverage.
- **`E9` needs no evidence path** (it is the "no mechanism identified" class); every other class does.
- **A window with zero reopened items** is a legitimate `0` only if the needle still fires; otherwise the
  run is `3`.
- **`--window-days` of `0`** describes a single day and is legal; a negative window is a usage error.

## Related scripts

- `sibling_search_check.sh` / `sibling_search_validate.py` — the adjacent DEC-20 closure-refusal validator.
- `reopen_rate.py` — counts reopens; this tool classifies *why* they escaped.
- `scripts/fastcycle/cycle/cycle_report.py` — the source of the inclusive-`BETWEEN` window convention.

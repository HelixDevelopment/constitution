# scripts/charts-engine — workable-items charts component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/charts-engine/` generates a family of charts from a workable-items SQLite database (BG-004). The
header of `generate_charts.py` names a status distribution, further distribution charts, an open-versus-closed
snapshot, and an honest `PENDING_DATA` burndown placeholder while the item history lacks closure events. It
does not draw a fabricated time series. It knows only the database column names, never project data (§11.4.28).

## Entry points

| Path | Role |
| --- | --- |
| `generate_charts.py` | entry point ([guide](generate_charts.md)) |
| `lib/wi_query.py` | read-only query layer; opens the database with the `mode=ro` URI ([guide](wi_query.md)) |
| `lib/render.py` | matplotlib bar and grouped-pair charts (renderer `matplotlib-agg`) |
| `lib/export.py` | Markdown landing document plus HTML and PDF siblings ([guide](export.md)) |
| `validators/validate_charts.py` | golden-good / golden-bad self-validation ([guide](validate_charts.md)) |

## Usage

```bash
python3 scripts/charts-engine/generate_charts.py --db <workable_items.db> --out <output-root> [--context <name>]
python3 scripts/charts-engine/validators/validate_charts.py --db <real_db> [--workdir <tmp>]
```

`--context` defaults to `default`.

## Inputs and outputs

- Input: a `workable_items.db` that follows the documented schema.
- Output under `<out>/<context>/`: chart PNG and SVG files, `landing.md`, and `manifest.json` citing the real
  row counts each chart drew from. `landing.html` and `landing.pdf` are written only when the constitution's
  formats-export switch is ON (default OFF, `config/formats_export.conf`; `lib/export.py` checks it first and
  records a skip naming the switch) and `pandoc` (HTML) and `weasyprint` (PDF, which needs the HTML step) exist.
  The script writes only under that directory.

## Tests

`validate_charts.py` is the in-tree check: a golden-good run against a real database must produce non-empty
PNGs of the expected pixel dimensions, and a run against an empty or corrupt database must fail, never silently
emit a chart. The check always parses the PNG IHDR chunk with `struct`; the header comment of `validate_charts.py`
mentions Pillow, but the file imports no Pillow. `config/full_suite_manifest.tsv` has no row under
`scripts/charts-engine/`, so the full-suite manifest does not run it (a control search finds the
`scripts/catalog-engine/` rows).

## Honest limits

- The burndown chart is always a snapshot of remaining versus done items; no time series is drawn. Without
  closure events in the history it carries the `PENDING_DATA` note and is flagged in the manifest; with closure
  events the same snapshot is drawn without the note (the time series is a later phase).
- With the formats-export switch OFF, or with `pandoc` or `weasyprint` missing, the HTML or PDF sibling is
  skipped with a recorded reason, not reported as success.
- `lib/render.py` names a planned renderer upgrade (Vega-Lite); only the matplotlib path exists today.

## Related guides

- [Script guides index](README.md). The header of `generate_charts.py` cites design notes under
  `docs/research/charts_engine_bg004/`; that directory does not exist in this tree.

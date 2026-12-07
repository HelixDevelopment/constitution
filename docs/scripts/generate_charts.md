# generate_charts.py — universal workable-items charts engine (P1 generators)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:34:00Z |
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

The entry point of the universal charts engine (BG-004 P1). It reads a `workable-items` SQLite
database and writes the distribution and open-vs-closed snapshot chart family, plus a landing
document and a `manifest.json` that cites the **real row count** each chart drew from.

It carries **zero consumer-project specifics**: the database path, the output root and a context name
all arrive as arguments. That is what makes the engine reusable across consumers instead of being one
project's chart script with the project baked in.

When `item_history` holds no closure events, the burndown chart is emitted as an honest
**`PENDING_DATA` placeholder** rather than a synthetic curve. A drawn line with no events behind it
would be the exact fabrication the manifest exists to prevent.

## Prerequisites

Python 3 with `matplotlib`; `pandoc` and `weasyprint` for the HTML/PDF siblings, both **optional** —
their absence is reported as a SKIP by the shared export helper, never as a fake success. The local
`lib/` modules (`wi_query.py`, `render.py`, `export.py`) are imported from the script's own directory.

## Usage examples

```bash
python3 scripts/charts-engine/generate_charts.py \
    --db workable_items.db --out docs/charts --context main
```

`--context` defaults to `default`. Output lands under `<out>/<context>/`.

## Edge cases

**The manifest is the anti-bluff artefact.** Every chart entry records the row count its query
actually returned, so a consumer can tell a chart of zero items from a chart whose query silently
matched nothing. Without it, an empty chart and a broken query look identical.

**An empty result is an empty list, never a filler row.** The query layer underneath returns real rows
plus the total count it drew from; there is no fabricated-data path anywhere in the chain.

**HTML/PDF are best-effort by design.** The Markdown landing document is the source of truth; the
rendered siblings depend on tools that may be absent, and the honest response to an absent tool is a
reported SKIP.

**Only `<out>/<context>/` is written.** A run cannot escape the directory it was given, which is what
makes it safe to point at a documentation tree.

## Internal behaviour

`generate()` opens the database read-only through `wi_query`, builds each chart through `render`, and
writes PNG/SVG pairs plus the Markdown landing doc; `export.export_html_pdf()` adds the siblings when
the tools exist. `_utc_now()` and `_md_table()` supply the deterministic timestamp and the Markdown
table shape used in the landing doc. `main()` parses the three arguments and returns `0` on success.

## Related scripts

`lib/wi_query.py` (the read-only query layer) · `lib/render.py` (chart drawing) · `lib/export.py`
(four-format export) · `validators/validate_charts.py` (the golden-good/golden-bad self-validation
that proves this generator is not a bluff) · `docs/research/charts_engine_bg004/`.

## Last verified

2026-10-30 (formats-export switch honoured).

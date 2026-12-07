# catalog-engine/lib/render.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Renders catalog records into two artifacts:

- a **hierarchical Markdown catalog** — `TYPE → CLUSTER → COMPONENT → record`;
- a **self-contained interactive HTML page** — the catalog JSON inlined, plus a small vanilla-JS
  search/filter/sort layer and a per-record detail panel.

The HTML is deliberately offline: it works from `file://`, needs no server, and pulls nothing from a CDN. That is the
§11.4.8 self-contained precedent — a catalog that only renders with network access is a catalog that stops working
exactly when someone needs to read it.

It is a **library**: `render_markdown(records, meta) -> str` and `render_html(records, meta) -> str`.

## Prerequisites
- `python3` (stdlib only: `json`, `html`).
- A record list in the §2 schema and a `meta` dict (title and run metadata).

## Usage examples
```python
from lib.render import render_markdown, render_html

md   = render_markdown(records, meta)
page = render_html(records, meta)
open("Catalog.md", "w").write(md)
open("index.html", "w").write(page)
```

## Outputs
Two strings. Both are pure functions of their inputs — no clock, no environment, no filesystem read — so a rerun with
the same records produces the same bytes, which is what makes `generate_catalog.py --check-only` meaningful.

## Exit codes
None — no entry point.

## Edge cases
- **Determinism is load-bearing.** Because rendering is pure, a stale committed catalog is detectable by comparison.
  Introducing anything time- or environment-dependent here would silently defeat `--check-only`.
- **Nothing is escaped by accident on the Markdown side; everything is escaped on the HTML side.** Record content is
  derived from source files, so an HTML renderer must escape it (`html` module) or a test name containing `<` would
  corrupt the page. Do not "simplify" by dropping the escaping.
- **An empty record set renders an empty hierarchy, not an error.** An empty catalog and a clean one look similar at a
  glance; check the record count.
- **The HTML inlines the whole JSON.** For a very large corpus the page becomes large — that is the deliberate trade
  for offline self-containment, not a defect to "fix" by externalising the data.
- **The hierarchy only has three levels.** A taxonomy that wants a fourth grouping must express it inside the cluster
  or component name; `render.py` will not invent a level.

## Internal behaviour
1. Group records by type, then cluster, then component, preserving input order within a group.
2. Markdown: emit headings for each level and one line per record.
3. HTML: serialise the record list to JSON, inline it into a fixed template with a vanilla-JS search/filter/sort
   layer and a detail panel, escaping all interpolated content.

## Related scripts
- `scripts/catalog-engine/generate_catalog.py` — the caller that writes the two strings to `--out`.
- `scripts/catalog-engine/lib/derive.py` — supplies the cluster/component that form the middle levels of the hierarchy.
- `Constitution.md` §11.4.8, §11.4.28.

## Last verified
2026-12-05T09:00:00Z — not invoked directly in this pass (needs a full generation run). **UNCONFIRMED** for a direct
render; the derivation that feeds it was verified live via `validators/validate_catalog.py` → `VERDICT: GREEN`.

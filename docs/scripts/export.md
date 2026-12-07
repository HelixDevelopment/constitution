# export.py — four-format wrapper for a chart landing document

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:38:00Z |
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

Writes a chart landing document as Markdown and then renders its HTML and PDF siblings, so the
published page and the render never drift. It is the charts engine's copy of the four-format export
discipline, kept as a library function rather than each generator shelling out to `pandoc` on its own.

Two properties are deliberate. **Markdown is the source of truth**: the `.md` is written first and
always, and the renders are derived from it. And **an absent tool is an honest SKIP, never a fake
success** — `pandoc` or `weasyprint` missing from `PATH` produces a reported skip, not an empty file
that later reads like a successful render.

## Prerequisites

`pandoc` and `weasyprint` on `PATH` for the rendered siblings. Neither is required for the Markdown
write, so the module is usable on a host that renders nothing.

## Usage examples

```python
import export

export.write_landing_doc(md_path, markdown_body)     # always writes the .md
if export.formats_export_enabled():
    export.export_html_pdf(md_path)                  # adds .html and .pdf
```

## Edge cases

**The formats-export switch gates the renders.** `formats_export_enabled()` reads the constitution's
one formats-export switch (operator order 2026-10-26: agents work only with Markdown). When the switch
is off, no render is produced — the caller skips the export stage rather than producing siblings
nobody asked for.

**A missing tool is reported, not hidden.** `_tool(name)` resolves through `shutil.which`, and the
export path reports the absence. The failure mode this forbids is a zero-byte `.html` that a later
check treats as a current render.

**The parent directory is created.** `write_landing_doc()` makes the directory chain, so a caller
never needs to pre-create an output tree.

**Writes stay under the caller's directory.** The module takes full output paths; it never derives a
location of its own, so it cannot write outside the tree it was handed.

## Internal behaviour

`_tool()` is the single PATH probe. `write_landing_doc()` creates the parent directory and writes the
Markdown in UTF-8, returning the path. `formats_export_enabled()` consults the shared formats-export
library, so the switch has one implementation rather than a per-script copy. `export_html_pdf()`
derives the `.html` and `.pdf` names from the `.md` path and shells out to each renderer in turn,
reporting per-format outcomes.

## Related scripts

`generate_charts.py` (the caller) · `scripts/formats_export_lib.sh` (the switch this module consults,
shared with the shell exporters) · `scripts/render/render-governance-twins.sh` (the governance-document
equivalent of the same export discipline).

## Last verified

2026-10-30.

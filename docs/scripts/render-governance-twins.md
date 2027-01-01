# render-governance-twins.sh — deterministically regenerate the governance Markdown twins

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T03:00:00Z (revision 4: PR 196 round 3: links to the three PDF link guides; a failing rebaser is reported as the rebaser); 2027-01-01T02:17:37Z |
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

Regenerates the governance Markdown → `{.html,.docx,.pdf}` "twins" so the rendered siblings never drift
from the canonical `.md` — the drift that had left a whole anchor absent from the renders.

The pipeline is **reproducible and governed**, not a convenient `pandoc` invocation. It was
reverse-engineered and verified against the operator's historical renders: the exact `<head>` and
OpenDesign styling are reproduced through `assets/governance-template.html5` (HEAD diff = 0 for all five
documents), and the body uses the `gfm` reader — which matches heading IDs, suppresses `colgroup` widths
and leaves smart punctuation off, all verified by round-trip. One documented deviation from the
pre-2026-08-07 renders: those passed the HTML body through a non-standard post-step that escaped literal
`"` to `&quot;`; this pipeline emits standard pandoc output, which renders identically.

## Prerequisites

`pandoc` (a hard failure if absent — the script exits `1`), the template at
`assets/governance-template.html5`, and `weasyprint` for the PDF. Determinism relies on
`SOURCE_DATE_EPOCH` for the docx/pdf timestamps; pinning `weasyprint==69.0` matches the historical PDF
`Producer` exactly (this host has 66.0, so the Producer differs while the content does not).

## Usage examples

```bash
bash scripts/render/render-governance-twins.sh
```

## Edge cases

- PDF link rebasing: if `rebase_pdf_links.py` itself fails the script stops with `FATAL: rebase_pdf_links.py failed for <doc>` and installs no PDF (it is not reported as a weasyprint failure).

**The formats-export switch gates the whole run, and when it is off the script exits `0` having
rendered nothing.** The switch (`config/formats_export.conf`, default `false`) is the operator order
that agents work only with Markdown; the exporter announces its skip. The consequence deserves stating
plainly: **an exit code of `0` here does not mean twins were produced.** Read the announcement line, not
just the status.

**A missing template is fatal.** Rendering with the wrong template produces documents that differ from
every previous render, which is a drift defect disguised as a successful run.

**The script `cd`s to the repository root first**, so a caller's working directory cannot change which
`assets/` and governance documents are used.

**Determinism is pinned, not hoped for.** Timestamps come from `SOURCE_DATE_EPOCH`; without a pinned
value the produced docx/pdf are not comparable run to run.

**The PDF never carries a `file://` link target (CON-PENDING-PDF-FILE-LINKS).** WeasyPrint resolves a relative
`href` against the directory of the HTML it renders, so `[x](docs/y.md)` used to become a
`file://<render directory>/docs/y.md` annotation: it leaked the rendering machine's path and was dead for every
reader (measured 2026-12-31: 1636 such targets across the seven governance PDFs, 0 raw-byte hits because the
annotations sit in compressed object streams). The PDF step now renders a copy of the HTML rewritten by
`scripts/render/rebase_pdf_links.py`: relative links become `<repo>/blob/main/<path>` URLs (repository taken from
`PDF_LINK_BASE`, else the `github`/`origin` remote), and a link that cannot be resolved loses its `href`. The
`.html` sibling keeps its relative links. Check any PDF with `bash scripts/gates/cm_pdf_no_file_links.sh FILE.pdf`
(0 pass, 1 file: target found, 2 blind). After rendering, the script reads each PDF back with
`scripts/render/pdf_link_targets.py` and refuses to install one that still carries a `file:` target or cannot be read
(the PDF is rendered to `<X>.pdf.partial` and moved into place only after that check). Existing PDFs stay as they are until the next release PREPARE render.

## Internal behaviour

The script resolves the repository root from its own location, sources `scripts/formats_export_lib.sh`
and calls `formats_export_gate` before doing any work. It then verifies `pandoc` and the template exist,
and for each governance document renders HTML with the fixed `gfm` reader and template, DOCX through
pandoc, and PDF through `weasyprint`, with the epoch pinned for all of them. The forensic proof of the
pipeline (HEAD diff, round-trip checks, the quoted-escaping deviation) is recorded in
`_tests/evidence/render58/ANALYSIS.md`.

## Related scripts

`scripts/formats_export_lib.sh` (the switch) · `scripts/testing/sync_all_markdown_exports.sh` (the
export seam that calls this) · `test_twins_badge_formats_switch.sh` (proves the switch's badge
consequences) · `docs/design/` renders that depend on this pipeline.

[rebase_pdf_links.md](rebase_pdf_links.md) (the PDF-only link rewriter this script calls) ·
[pdf_link_targets.md](pdf_link_targets.md) (the reader it runs after rendering) ·
[cm_pdf_no_file_links.md](cm_pdf_no_file_links.md) (the gate over the finished PDFs).

## Last verified

2027-01-01 (PDF link rebasing wired and run on CHANGELOG; earlier: formats-export gate wired 2026-10-30, pipeline verified 2026-08-07).

# cm_pdf_no_file_links.sh — gate: a generated governance PDF carries no file:// link target

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T03:00:00Z (revision 2: PR 196 round 3: BLIND also on undecodable streams and actions the reader cannot follow); 2027-01-01T02:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

WeasyPrint turned every relative markdown link into `file://<render dir>/...`; the PDFs then leaked the rendering
machine's path and the links were dead (CON-PENDING-PDF-FILE-LINKS, measured 2026-12-31: 1636 such targets in 7 PDFs).
This gate lists them, reading the PDFs with `scripts/render/pdf_link_targets.py` (`docs/scripts/pdf_link_targets.md`). This guide is reachable from the README through `docs/scripts/render-governance-twins.md` and `docs/scripts/export_docs_formats.md`.

## Usage

```bash
bash scripts/gates/cm_pdf_no_file_links.sh [FILE.pdf ...]
```

With no argument it checks the seven root governance PDFs (Constitution, CLAUDE, AGENTS, QWEN, GEMINI, README,
CHANGELOG). The gate is not wired into any sweep yet; it is run by hand and by `tests/test_pdf_no_file_links.sh`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS: every PDF was readable and none has a `file:` target |
| 1 | FAIL: offenders listed (first five per PDF) |
| 2 | BLIND: no PDF, a default PDF is missing, or a PDF is unreadable (header-only, truncated, encrypted, no page object, a stream that does not decode or has an unsupported filter, a `stream` keyword the reader cannot match, /Launch /GoToR /JavaScript /JS /XFA /Base or an indirect `/URI n n R`); see `docs/scripts/pdf_link_targets.md` |

## Edge cases

- Absence never passes: 1 of 7 default PDFs present is BLIND and the missing names are printed.
- FAIL dominates a clean PDF in the same run; BLIND never turns into PASS.
- A PDF the reader cannot fully decode is BLIND, never a PASS: the reader refuses a stream it cannot read instead of skipping it. The refused forms are the ones listed in `docs/scripts/pdf_link_targets.md`; it is a guard for the PDFs our own renderers write, not a validator: a hostile PDF can still hide a link (an object the file body never reaches, a predictor-encoded stream, an incremental-update Object Stream outside the tail).
- The committed PDFs still carry `file:` targets until the next release render, so the default run FAILs today.

## Tests

`bash tests/test_pdf_no_file_links.sh`.

## Related scripts

`scripts/render/pdf_link_targets.py` · `scripts/render/rebase_pdf_links.py` · `scripts/render/render-governance-twins.sh`.

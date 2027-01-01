# pdf_link_targets.py — list the link targets a PDF carries

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T02:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [When the reader goes blind](#when-the-reader-goes-blind)
- [Edge cases](#edge-cases)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/render/pdf_link_targets.py` prints the `/URI` actions of a PDF, one `<file><TAB><target>` line each. A PDF
written by WeasyPrint keeps its annotation dictionaries inside compressed object streams, so a raw byte search of the
file finds nothing (measured 2026-12-31 on README.pdf: raw search 0, decompressed streams 425). The reader decompresses
every stream and reads literal `(...)` and hex `<...>` strings. Standard library only.

## Usage

```bash
python3 -I scripts/render/pdf_link_targets.py [--scheme S] FILE.pdf [FILE.pdf ...]
```

`--scheme file` lists only `file:` targets. `--scheme` without a value is a usage error (exit 2).

## When the reader goes blind

Exit 2 and no output for a file, never "no targets", when the file has no `%PDF-` header, no `startxref` or no `%%EOF`
in its tail (header-only or truncated), an `/Encrypt` entry (streams cannot be decoded), or no page object (raw or in a
decoded stream). A reader that cannot see would otherwise report zero file links for a PDF it could not read, which is a
false PASS for the gate that uses it.

## Edge cases

- Exit 0 with no output is a real answer only for a PDF that passed the checks above.
- A corrupt stream that does not decompress is skipped; the page-object check still has to succeed.
- The reader never writes.

## Tests

`bash tests/test_pdf_no_file_links.sh` feeds it a header-only file, a truncated PDF, an encrypted PDF, a valid PDF with
https links and one with a `file:` link (fixtures are generated in the test).

## Related scripts

`scripts/gates/cm_pdf_no_file_links.sh` (the gate) · `scripts/render/rebase_pdf_links.py` (the fix) ·
`scripts/render/render-governance-twins.sh` and `scripts/testing/export_docs_formats.sh` (the producers, which read
the PDF back after rendering and refuse a `file:` target).

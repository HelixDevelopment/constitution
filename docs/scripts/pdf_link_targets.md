# pdf_link_targets.py — list the link targets a PDF carries

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T14:30:00Z (revision 3: PR 196 round 5: a skipped binary body is still refused when it holds an object or an action; ObjStm detection ignores comments and honours /First); 2027-01-01T03:00:00Z (revision 2: PR 196 round 3: fail-closed stream, filter and action rules; scheme matching; README reachability); 2027-01-01T02:15:00Z |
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
file finds nothing (measured 2026-12-31 on README.pdf: raw search 0, decompressed streams 425). The reader decodes
streams and reads literal `(...)` and hex `<...>` strings. It is fail-closed: a file it cannot read to the end, or a
stream it cannot decode, is exit 2 (BLIND), never "no targets". Standard library only. Reachable from the README through
`docs/scripts/render-governance-twins.md` and `docs/scripts/export_docs_formats.md`.

## Usage

```bash
python3 -I scripts/render/pdf_link_targets.py [--scheme S] FILE.pdf [FILE.pdf ...]
```

`--scheme file` lists only `file:` targets. `--scheme` without a value is a usage error (exit 2).

## When the reader goes blind

Exit 2 and no output for a file, never "no targets", in each of these cases (all measured by
`tests/test_pdf_no_file_links.sh`, section 2b and 2c):

- no `%PDF-` header, no `startxref` or no `%%EOF` in the tail (header-only or truncated); an `/Encrypt` entry; no page
  object (raw or in a decoded stream; a decoded stream does not count as a page by itself);
- a stream the reader cannot read: the keyword is not `stream` followed by LF or CRLF (for example `stream` + space or a
  bare CR), there is no `endstream`, or the count of `>> stream` keywords differs from the count of streams found;
- a stream filter other than exactly one `/FlateDecode` (ASCIIHex, ASCII85, RunLength, LZW, any chain such as
  ASCIIHex+Flate or Flate+Flate, an indirect `/Filter`), or a `/FlateDecode` stream that does not decode completely
  (garbage, truncated, bad Adler-32, trailing bytes). The only other accepted case is an image filter (DCT, JPX, CCITT,
  JBIG2) on a stream whose dictionary says `/Subtype /Image`, and a stream with no `/Filter` at all (read as is);
- an action the reader cannot follow: `/Launch`, `/GoToR`, `/JavaScript`, `/JS`, `/XFA`, `/Base`, or an indirect
  `/URI n n R`. `#xx` name escapes are decoded first (`/Laun#63h` counts), and a `/URI` that exists only after decoding an
  escape is refused. Words inside a string literal are not actions: a link to `.../Launch/JS/Base` is read normally.

A reader that cannot see would otherwise report zero file links for a PDF it could not read, which is a false PASS for
the gate that uses it. Measured on the 15 PDFs committed in this repository: all read, none refused.

## Edge cases

- Exit 0 with no output is a real answer only for a PDF that passed every check above.
- `--scheme` matching is case-insensitive and ignores white space before the scheme and tab/CR/LF inside it
  (`FILE:`, ` file:` and `fi<TAB>le:` are all `file:`).
- Limits, stated not hidden: no cross-reference walk (an object no xref entry reaches is still read), no predictor
  decoding, and a PDF that hides a link in a construct not named above is outside what this reader claims to see.
- Binary payloads (R4-1): a Flate stream with `/Subtype /Image|Type1C|CIDFontType0C|OpenType`, `/Length1-3` or `/Alternate` is decoded but not searched for `/JS`-style chance words. It is never skipped when it is a `/Type /ObjStm`, has `/First`, or names `/ObjStm` anywhere except inside a comment (a `%` comment cannot hide or fake a marker). Every skipped body (Flate payload or image-filter body) is still refused (BLIND) when it holds `endobj`, `N G obj`, or one of `/URI /Launch /GoToR /JavaScript /SubmitForm /ImportData` (after `#xx` decoding). `/JS`, `/XFA` and `/Base` stay allowed in binary bodies because they occur there by chance. 12 hostile fixtures from the round-4 review (no-type image, `/Length1` object streams, comment-wrapped type, fake image stream wrapped around a real object, and no-`endobj` variants) are each listed or BLIND; `tests/test_pdf_no_file_links.sh` section 2d.
- Hostile forms remain possible (R3-2, still honest after R4-1): an object the file body never reaches, a predictor-encoded stream and an Object Stream in an incremental update outside the tail can hide a link from this reader. It guards the PDFs pandoc + WeasyPrint write; it is not a PDF validator.
- Action words are searched in the file body with stream bodies removed, in plain (unfiltered) stream bodies, and in decoded Flate bodies; compressed bytes are never searched, because they contain `/JS ` by chance (R3-1).
- The reader never writes.

## Tests

`bash tests/test_pdf_no_file_links.sh` feeds it a header-only file, a truncated PDF, an encrypted PDF, a valid PDF with
https links and one with a `file:` link plus about forty generated fixtures for the cases above (each with a valid control next to it).

## Related scripts

`scripts/gates/cm_pdf_no_file_links.sh` (the gate) · `scripts/render/rebase_pdf_links.py` (the fix) ·
`scripts/render/render-governance-twins.sh` and `scripts/testing/export_docs_formats.sh` (the producers, which read
the PDF back after rendering and refuse a `file:` target).

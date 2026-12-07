# escape_unknown_html_tags.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:36:44Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Escapes non-HTML placeholder tags in generated HTML.

Pandoc passes any `<name ...>` it finds in Markdown through as a **raw HTML element**. The §11.4.60 documentation
classes legitimately contain angle-bracket placeholders as literal text — `<pid>`, `<uid>`, `<N>`, `<CON-NNN>`,
`<eval>`, `</dev/null>` and similar — which are not HTML. Exported verbatim they produce invalid markup ("Tag must be
paired", "Special characters must be escaped"), and a browser then renders text that the source did not intend.

The exporter refuses to run without this sanitizer (it exits 6 if it is missing), because an export that mangles
source placeholders is not shipped.

## Prerequisites

- `python3` (standard library only).

## Usage examples

```bash
python3 scripts/testing/escape_unknown_html_tags.py --help
python3 scripts/testing/escape_unknown_html_tags.py --self-test    # golden-good / golden-bad / negative control
```

The exporter invokes it internally during `export_docs_formats.sh`; you rarely run it by hand.

## Exit codes

| code | meaning |
| --- | --- |
| 0 | success (and `--self-test` passed) |
| 1 | the `--self-test` failed |
| 2 | usage error |

## Edge cases

- Idempotent: running it twice must not double-escape (the self-test has a fixture for this).
- Real HTML elements that Pandoc is *supposed* to emit must survive untouched — the sanitiser targets unknown tags,
  not known ones.
- The known-tag set is the mechanism that separates the two; widening it silently would let a placeholder through as
  markup again.

## Internal behaviour

1. Reads HTML on stdin or from the given file.
2. Identifies tags that are not in the known-HTML set.
3. Escapes those occurrences to text entities, leaving real elements alone.
4. `--self-test` asserts both directions plus the negative control and idempotence.

## Related scripts

- `scripts/testing/validate_export_html.py` — validates the result is well-formed.
- `scripts/testing/export_docs_formats.sh` — the only producer; it fails closed (exit 6) without this sanitiser.

## Last verified

2026-12-04 — `python3 scripts/testing/escape_unknown_html_tags.py --self-test` → exit 0 on this repository.

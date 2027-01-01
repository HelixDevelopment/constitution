# rebase_pdf_links.py — make the relative links of an HTML document safe to print into a PDF

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T14:30:00Z (revision 3: PR 196 round 5: lint-only edits (regex flag names, one startswith), no behaviour change; the CR/tab-in-scheme case from the round-4 review is now covered by tests/test_pdf_no_file_links.sh); 2027-01-01T03:00:00Z (revision 2: PR 196 round 3: attribute values unescaped once only; README reachability); 2027-01-01T02:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Base and its validation](#base-and-its-validation)
- [Edge cases](#edge-cases)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

This guide is reachable from the README through `docs/scripts/render-governance-twins.md` and
`docs/scripts/export_docs_formats.md`.

WeasyPrint resolves a relative `href` against the directory of the HTML it renders, so `[x](docs/y.md)` became a
`file://<render directory>/docs/y.md` link annotation in the PDF: it leaked the path of the rendering machine and was
dead for every reader. `scripts/render/rebase_pdf_links.py` rewrites a COPY of the HTML that is handed to WeasyPrint;
the `.html` twin keeps its relative links.

## Usage

```bash
python3 -I scripts/render/rebase_pdf_links.py --dir docs/guides [--base URL] [--root GIT_ROOT] IN.html > OUT.html
```

`--dir` is the repository-relative directory of the source document. Links are found with `html.parser` (single,
double or no quotes, entity-encoded values, any spacing; `<a>` and `<area>`; `href` and `data-href`). Fragment-only
links and links with a scheme other than `file` are kept; a relative link becomes `<base>/<path>`; a link that cannot
be resolved loses its `href` and keeps its text. The `file:` test is case-insensitive (`FILE:`, ` File:` are dropped too).
Attribute values are unescaped once, by `html.parser`, and escaped once on output: `?a=1&amp;copy=2&amp;section=3` stays
intact (it is not turned into `©` or `§`) and `title="use &amp;lt;b&amp;gt;"` stays double-escaped.

## Base and its validation

The base comes from `--base`, else `PDF_LINK_BASE`, else the `github` then `origin` remote of `--root`. Every source
passes ONE validator (`validate_base`): https only, no userinfo, host `[A-Za-z0-9.-]`, an optional numeric port (kept),
path segments `[A-Za-z0-9._~-]`, no query, fragment, percent-encoding or `..`. An invalid explicit base exits 2 with a
message that does not echo the value. A remote that fails validation yields no base. An `ssh://` remote with a port is
rejected: the ssh port is not the https port, so no web URL can be derived from it. With no usable base a warning with the
number of stripped links goes to stderr.

## Edge cases

- A credential-bearing remote (`https://user:token@host/o/r`) yields no base, never a base containing the credential.
- `GIT_DIR` and the other repository-locating git variables are cleared at the top of the file, so an inherited
  `GIT_DIR` cannot make the tool read another repository's remote.
- Exit codes: 0 ok, 2 bad usage or invalid base.

## Tests

`bash tests/test_pdf_no_file_links.sh` covers the rebaser cases, the validator matrix, the inherited-`GIT_DIR` leg and
paired mutants.

## Related scripts

`scripts/render/pdf_link_targets.py` (the reader) · `scripts/gates/cm_pdf_no_file_links.sh` (the gate) ·
`scripts/render/render-governance-twins.sh` and `scripts/testing/export_docs_formats.sh` (the producers).

# Export toolchain — measured state, and how §11.4.60 became enforceable

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:40Z |
| Status | active |

## Table of contents

- [Why this note exists](#why-this-note-exists)
- [1. Toolchain availability (measured, never assumed)](#1-toolchain-availability-measured-never-assumed)
- [2. Path taken](#2-path-taken)
- [3. Before / after, proved by two independent validators](#3-before-after-proved-by-two-independent-validators)
  - [The converter defect that made the first generation malformed](#the-converter-defect-that-made-the-first-generation-malformed)
  - [BEFORE — the project's own well-formedness walk](#before-the-projects-own-well-formedness-walk)
  - [AFTER — after the converter fix and regeneration](#after-after-the-converter-fix-and-regeneration)
- [4. What enforces it now](#4-what-enforces-it-now)
- [5. Owed (honest gaps, tracked for the operator)](#5-owed-honest-gaps-tracked-for-the-operator)
- [Related documents](#related-documents)
- [Last verified](#last-verified)

## Why this note exists

§11.4.12 / §11.4.53 / §11.4.60 require eight documentation classes to carry
`.html` + `.pdf` siblings in sync with their `.md`. On 2026-12-04 the repository
had **zero** such artefacts (`ls docs/*.html docs/*.pdf` → 0 files) while
`scripts/testing/sync_issues_docs.sh --check` exited **0** with
`stage 3/3 formats: SKIPPED`. The script was honest — it never faked an export —
but nothing failed, so the mandate had no enforcement at all.

This note records, with the commands that produced it, what the host actually
provides, which path was taken, the before/after evidence, and what remains owed.

## 1. Toolchain availability (measured, never assumed)

```text
$ for t in pandoc weasyprint wkhtmltopdf libreoffice md-to-pdf xelatex; do command -v $t; done
pandoc           /home/milosvasic/.local/bin/pandoc      # 3.11 (+server +lua)
weasyprint       /home/milosvasic/.local/bin/weasyprint  # WeasyPrint 69.0
wkhtmltopdf      MISSING
libreoffice      /usr/bin/libreoffice
md-to-pdf        MISSING
xelatex          /usr/bin/xelatex
chrome/chromium  /snap/bin/chromium

$ python3 -c "import markdown"    -> ModuleNotFoundError
$ python3 -c "import weasyprint; print(weasyprint.__version__)" -> 69.0
$ python3 -c "import reportlab"   -> ModuleNotFoundError
$ command -v xmllint              -> /usr/bin/xmllint
$ command -v htmlhint             -> MISSING (node/npx present)
```

A working Markdown → HTML → PDF toolchain therefore EXISTS here:
`pandoc --standalone -f markdown-yaml_metadata_block -t html5` then
`weasyprint`. Measured cost: 8 documents in ~60 s (Issues.md alone ≈ 35 s for
its PDF, ~300 MB peak RSS — well inside the §12.6 ceiling).

## 2. Path taken

**Path A (enable the exports and enforce them).** A real toolchain exists, so the
honest action was to generate real artefacts and make the parity check real —
not to make a skip louder.

Two separate gaps had to be closed:

1. **Nothing was exported.** The formats switch ships OFF
   (`config/formats_export.conf`, `formats_export=false`, operator order
   2026-10-26). This repository now opts in through the switch's own documented
   repository-scope mechanism: `docs/context/doc_export.policy` with
   `enabled=1`. The constitution-wide default is UNCHANGED; the opt-in is one
   line and reversible.
2. **No exporter covered classes 5–8.** `workable-items export --formats` covers
   only Issues / Issues_Summary / Fixed / Fixed_Summary. `CONTINUATION.md`,
   `README.md`, every `Status.md` and every `Status_Summary.md` had no exporter.
   `scripts/testing/export_docs_formats.sh` now exports all eight; the sync
   wrapper's stage 3 calls it and reports what it actually did.

## 3. Before / after, proved by two independent validators

### The converter defect that made the first generation malformed

The first generation was **not** shippable: pandoc passes any `<name ...>` in
Markdown through as raw HTML, and these tracker documents legitimately contain
60+ placeholder spellings as literal text (`<pid>`, `<uid>`, `<real uid>`,
`<N>`, `<root>/x`, `<CON-NNN>`, `<hash of ignored non-pycache files>`,
`</dev/null`). Real markup was also mangled two ways: pandoc emits **multi-line**
tags (`<h1\nid="…">`), and the first sanitizer's attribute grammar excluded
newlines, so it escaped the opening tag and orphaned the closer; a `<b>` used as
a *placeholder* was left alone because `b` is a valid element name.

### BEFORE — the project's own well-formedness walk

```text
$ python3 scripts/testing/validate_export_html.py docs/*.html README.html docs/codegraph/*.html
docs/Fixed.html: 46 finding(s)
docs/Issues_Summary.html: 2 finding(s)
docs/CONTINUATION.html: 8 finding(s)
docs/Issues.html: 548 finding(s)
README.html: 100 finding(s)
docs/Fixed_Summary.html: 0 finding(s)
docs/codegraph/Status.html: 10 finding(s)
docs/codegraph/Status_Summary.html: 0 finding(s)
TOTAL: 8 file(s), 714 finding(s), worst file 548
```

An external htmlhint-class validator reported the same two classes on the same
generation — `docs/Fixed.html` 104, `docs/Issues_Summary.html` 348,
`docs/CONTINUATION.html` 16 — counted by a different tool with a different
granularity, so the absolute numbers differ from the walk above while the
finding classes are identical (raw `<`/`>` from the source, and a closer whose
opener was escaped). Both figures are recorded rather than reconciled by picking
the flattering one.

### AFTER — after the converter fix and regeneration

```text
$ python3 scripts/testing/validate_export_html.py docs/*.html README.html docs/codegraph/*.html
TOTAL: 8 file(s), 0 finding(s), worst file 0

$ for f in <the same 8 files>; do xmllint --html --noout "$f"; done
0 error line(s) for every file; 0 files with xmllint errors
```

**Control needle (§11.4.201(7)(b))** — a zero is only evidence if the instrument
can see the defect. The same `xmllint` run on a file carrying the pre-fix shape
reports it, so the zero above is a real pass and not instrument blindness:

```text
$ printf '<html><body>&lt;h1\nid="x">T</h1></body></html>\n' > needle.html
$ xmllint --html --noout needle.html
needle.html:2: HTML parser error : Unexpected end tag : h1
```

Answering the direct question: **`docs/Fixed.html` 104 → 0, and
`docs/Issues_Summary.html` 348 → 0, `docs/CONTINUATION.html` 16 → 0** by the
external validator's classes, and **714 → 0** by the in-tree walk, with
`xmllint` clean on all eight.

## 4. What enforces it now

| Artefact | Role |
| --- | --- |
| `docs/context/doc_export.policy` (`enabled=1`) | this repository's explicit switch opt-in |
| `scripts/lib/doc_class_set.sh` | the ONE §11.4.60 class enumeration |
| `scripts/testing/export_docs_formats.sh` | the ONE exporter for all eight classes |
| `scripts/testing/escape_unknown_html_tags.py` | converter fix (escape placeholders, preserve real markup, balance-aware, idempotent, entity-aware) |
| `scripts/testing/validate_export_html.py` | independent well-formedness oracle (tag stack; unpaired closer, unclosed at EOF, raw angle) |
| `scripts/gates/cm_docs_composite_sync.sh` | §11.4.60 parity gate: FAIL on missing/stale sibling; exit 2 (UNVERIFIED) when the switch is off or the fleet is empty |
| `scripts/gates/cm_docs_composite_sync_mutation_test.sh` | §1.1 paired mutations: 5 that MUST fail, 3 golden-FALSE/unverified that MUST NOT pass |
| `tests/test_export_docs_formats.sh` | real-toolchain test, two independent HTML oracles |
| `scripts/testing/sync_issues_docs.sh` stage 3 | reports `EXPORTED`/`CHECK PASS`/`SKIPPED` from the exporter's real exit code; `--check` exits 7 when the format legs are UNVERIFIED |

## 5. Owed (honest gaps, tracked for the operator)

1. **The §11.4.56 summary generator has LANDED (2026-12-05).**
   `scripts/testing/generate_status_summary.sh` (+ its engine `.py`) now regenerates a
   `Status_Summary.md` from its `Status.md` in the two-audience form §11.4.56 mandates, and exports
   the `.html` + `.pdf` siblings through `export_docs_formats.sh`. `docs/codegraph/Status_Summary.md`
   was regenerated with it, so the composite gate's `SUMMARY-STALE` leg became a **FAIL** (it had
   been a WARN precisely because the remedy did not exist). Paired test:
   `tests/testing/test_generate_status_summary.sh`. See `docs/scripts/generate_status_summary.md`.
2. **The engine's own exporter still has the converter defect.**
   `workable-items export --formats` uses the same `-f markdown-yaml_metadata_block`
   reader without the sanitizer, so any sibling it produces would carry the same
   malformed placeholders. This change routes the sync wrapper past it
   (`export_docs_formats.sh` owns all eight classes), but `export.go` itself was
   out of this task's file scope and is unfixed.
3. **`CM-DOCS-COMPOSITE-SYNC` is not wired into `config/full_suite_manifest.tsv`**
   or the pre-build sweep by this change (both files are owned by another
   workstream). Until it is wired, the gate enforces only when invoked.
4. **`htmlhint` is not installed**, so the exact external tool that produced the
   104/348/16 figures was not re-run here; the AFTER proof rests on the in-tree
   walk plus `xmllint`, with a control needle for the latter.
5. **PDF padding.** WeasyPrint output can carry trailing NUL padding; the files
   are valid PDFs (`%PDF-` header, parsed by `pdfinfo`-class readers) and are
   shipped as produced, not post-processed.

## Related documents

* `docs/scripts/export_docs_formats.md` — the exporter guide.
* `docs/scripts/cm_docs_composite_sync.md` — the gate guide.
* `docs/scripts/sync_issues_docs.md` — the sync wrapper guide (stage 3).
* `Constitution.md` §11.4.60, §11.4.12, §11.4.53, §11.4.56, §11.4.201, §11.4.222.

## Last verified

2026-12-04 — toolchain measured on this host; 8/8 exports validate clean by two
independent parsers; `tests/test_export_docs_formats.sh` 14/14 PASS;
`cm_docs_composite_sync_mutation_test.sh` 9/9 PASS; gate PASS on the repository
with one honest WARN.

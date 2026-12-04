# doc_header_scaffold.py — user guide

**Revision:** 2
**Last modified:** 2026-12-04T16:21:44Z
**Description:** §11.4.44 header scaffold + offset-timestamp normaliser
**Scope:** documents under `docs/` of a governed project

## Overview

`scripts/testing/doc_header_scaffold.py` closes the one §11.4.44 gap the sanctioned bump tool
deliberately leaves open. `scripts/testing/doc_revision_bump.sh` refuses a document that has no
recognisable header — correctly, because bumping an unparseable header would write a lie into the
document's head — so a document that was created without a header and never bumped has **no repair
path at all**. This script is that path, plus a shape normaliser for a timestamp that already records
the right instant in a non-canonical form.

It does two things, and only two:

1. **CREATE** the header block — `**Revision:** 1` and `**Last modified:** <UTC ISO-8601 Z>` —
   directly under the H1 of a document that has none.
2. **NORMALISE** a timestamp carrying a numeric UTC offset (`2026-10-14T14:54:42+05:00`) into the
   same instant with the canonical `Z` suffix (`2026-10-14T09:54:42Z`), leaving the revision
   untouched.

It never increments an existing revision. The bump mechanism stays exactly one:
`doc_revision_bump.sh`.

## Prerequisites

* `python3` >= 3.11 (stdlib only — `argparse`, `datetime` including `datetime.UTC`, `os`, `re`, `sys`,
  `tempfile`, `shutil`). Measured present on this host 2026-12-04 as CPython 3.14.4.
* No network, no `git`, no third-party package, no lock.

## Usage examples

```bash
# report only — the default. Non-zero exit means §11.4.44 debt remains.
python3 scripts/testing/doc_header_scaffold.py --check

# create every missing header, and normalise offset timestamps to Z
python3 scripts/testing/doc_header_scaffold.py --apply --normalize

# purely additive: create headers, do not touch any timestamp shape
python3 scripts/testing/doc_header_scaffold.py --apply

# pin the creation instant (must be YYYY-MM-DDTHH:MM:SSZ) for reproducible fixtures
python3 scripts/testing/doc_header_scaffold.py --apply --timestamp 2026-12-04T00:00:00Z

# summary line only
python3 scripts/testing/doc_header_scaffold.py --check --quiet
```

A representative `--check` run on this repository (2026-12-04, before this pass):

```
SUMMARY total=476 compliant=251 (ok=236 annotated=1 date-only=14) missing=163 offset=28 \
refused-noh1=34 unreadable=0 generated-exempt=0 created=0 normalised=0
VERDICT: FAIL (§11.4.44 debt remains: 225 document(s))
```

and after:

```
SUMMARY total=476 compliant=442 (ok=427 annotated=1 date-only=14) missing=0 offset=0 \
refused-noh1=34 unreadable=0 generated-exempt=0 created=0 normalised=0
VERDICT: FAIL (§11.4.44 debt remains: 34 document(s))
```

The remaining 34 are the documents with no H1 — see Edge cases.

## What is in scope

The canon's own scope, not an invented one (§11.4.44): every tracked `*.md` under `docs/`, minus the
OUT-scope set.

| Class | Handling |
|---|---|
| `CLAUDE.md`, `AGENTS.md` (every layer) | excluded |
| `README.md`, `CONTRIBUTING.md`, `LICENSE`, `NOTICE`, `VERSION`, `OWNERS` | excluded |
| rendered `.html` / `.pdf` | not Markdown, never visited |
| a document carrying an embedded generation-time stamp | reported `SKIP-generated`, never written |
| a document with no H1 | reported `REFUSE-noh1`, never written |

**`README.md` is excluded everywhere, including under `docs/`, and this diverges from the bump tool.**
`doc_revision_bump.sh` bumps an in-`docs/` `README.md`, reasoning that a README in a QA-evidence or
research directory is a work document rather than metadata. This script follows the canon's literal
OUT list instead: the canon names `README.md` as standard metadata with no path qualifier, and
measured 2026-12-04 there are 100 `README.md` files under `docs/` of which exactly 1 carries a header,
so the bump tool's reading would churn 99 index files whose freshness is properly the tree's. The
divergence is recorded here rather than hidden — a header-less in-`docs/` README is a KNOWN, NAMED
gap, reported as excluded, not an oversight.

## Edge cases

* **No H1.** The canon places the header "directly below the main H1 title". A document with no H1 has
  no such position. Measured 2026-12-04: 34 in-scope documents, 30 of them raw captured diffs under
  `docs/qa/**` (`tdiff3.md`, `mutant_table.md`, exported `Fixed.md` snapshots). The script refuses
  rather than fabricating an H1 or dropping the header above the content, and the refusal is always a
  non-zero exit (§11.4.201(4)) — owed work, never a pass.
* **A date-only value** (`2026-12-04`) is left alone and reported `ok-date-only`. The bump tool
  documents date-only as a *supported* shape it deliberately preserves, so a date-only value is not
  malformed under the sanctioned reading; widening it to `T00:00:00Z` would assert midnight, a time
  nobody observed. Repairing it by an actual edit belongs to the bump tool.
* **A trailing annotation** after the timestamp is preserved verbatim; only the leading timestamp
  token is ever substituted. Four documents annotate the value with history that must not be
  destroyed.
* **Table-form headers** (`| Revision | 3 |`) are recognised exactly as the bump tool recognises
  them, so a document using the CONTINUATION.md style is never given a second, bold-form header.
* **Transient foreign files.** A basename starting with `.`, a name ending `.tmp`, a directory
  starting with `.`, a symlink and a non-regular file are all skipped. This guard exists because a
  real transient was measured: another tool seeded `docs/changelogs/pi-lens-seed-<hash>.backup_….md`
  mid-run, the walker treated it as a document, and the run looked non-convergent (total 476 → 477,
  one offset that never cleared). A scan whose result depends on another process's scratch files is
  not deterministic.
* **A document that is compliant is never opened for write**, so a second run over the same tree is
  byte-identical.

## Internal behaviour

For each document the header is read from the first 40 lines only — the same window
`doc_revision_bump.sh` uses — so a `**Revision:**` line quoted in the body of a long report is never
mistaken for the header. The document is classified into exactly one state:

| State | Meaning | `--apply` action |
|---|---|---|
| `ok` | both fields, canonical ISO-Z | none |
| `ok-annotated` | ISO-Z plus trailing history | none |
| `ok-date-only` | both fields, date precision | none |
| `missing` | no complete pair, H1 present | insert the block under the H1 |
| `offset` | both fields, `+HH:MM` timestamp | rewrite the token to the equal `Z` instant |
| `refused-noh1` | no complete pair, no H1 | none — reported |

Writes are atomic: a temp file in the same directory, mode bits copied from the original, one
`os.replace`. A reader never sees a half-written document, and the final-newline state is preserved.

**The created timestamp is the current UTC instant, not a synthetic constant.** The field means "the
last date and time when the document was modified"; creating the header *is* such a modification, so
the instant of creation is the true value. A fixed synthetic date would assert a modification time the
document never had, which §11.4.6 forbids. This also matches the one timestamp source the sanctioned
bump tool already uses.

**Determinism, stated precisely.** The tree converges and then never moves: run 1 writes each new
header once, and every later run is a byte-identical no-op because a valid header is never touched. So
repeated runs over the same tree produce the same bytes. What is *not* claimed: two runs started from
different header-less trees at different instants produce different timestamps — inherent to recording
a true creation time, and the deliberate trade against fabricating one.

Exit codes are the contract: `0` every in-scope document is compliant, `1` debt remains (including any
refusal — a refusal is always owed work), `2` usage error.

## Related scripts

* [`doc_revision_bump.md`](doc_revision_bump.md) — the ONE bump mechanism; this script never bumps.
* `scripts/testing/doc_revision_bump.sh` — its implementation.
* [`sync_issues_docs.md`](sync_issues_docs.md) — composes the bump for the regenerated summaries.
* [`update_readme_doc_links.md`](update_readme_doc_links.md) — the sibling parser for the same three
  header forms.

Constitution anchors: §11.4.44 (the mandate and its scope), §11.4.6 (no fabricated timestamp),
§11.4.201(4) (conservative-safe refusal on an unresolvable signal), §11.4.227 (one mechanism per
purpose), §11.4.18 (this guide and the in-source block).

## Last verified

2026-12-04 — `--check` before/after and idempotency (a second `--apply --normalize` produced
`created=0 normalised=0`), offset conversion verified against the worked example
`2026-12-04T13:18:10+01:00 → 2026-12-04T12:18:10Z`, and the full in-scope scan converged at
`total=476`.

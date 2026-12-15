# doc_header_scaffold.py — user guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-04 |
| Last modified | 2026-12-08T18:33:35Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is in scope](#what-is-in-scope)
- [Edge cases](#edge-cases)
- [The no-H1 exemption list](#the-no-h1-exemption-list)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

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

A document with **no H1** has no "directly below the main H1 title" position, so the script
**refuses** it rather than fabricating a title. A refusal that nobody can account for is invisible
debt, so every refusal is resolved one of two ways and the outcome is recorded:

* **fixed** — the document is a real document that merely lacked a title. Give it an H1 (and the
  script then creates its header). Two documents took this route on 2026-12-04.
* **exempted** — the document genuinely cannot carry a heading (a generator's output format, a
  machine-consumed prompt or template, a hash-pinned evidence capture). One row in
  `scripts/testing/doc_header_scaffold_exemptions.tsv` records WHY, and the refusal becomes a
  reported `EXEMPT-noh1`. Thirty-two documents took this route; see
  [The no-H1 exemption list](#the-no-h1-exemption-list).

## Prerequisites

* `python3` >= 3.11 (stdlib only — `argparse`, `datetime` including `datetime.UTC`, `os`, `re`, `sys`,
  `tempfile`, `shutil`) plus `scripts/testing/pi_frontmatter.py` beside it. Measured present on this host 2026-12-04 as CPython 3.14.4.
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

# point at a different exemption list (a consumer project, or a fixture in a test)
python3 scripts/testing/doc_header_scaffold.py --check --exemptions path/to/list.tsv
```

A representative `--check` run on this repository (2026-12-04, before the repair pass):

```text
SUMMARY total=476 compliant=251 (ok=236 annotated=1 date-only=14) missing=163 offset=28 \
refused-noh1=34 unreadable=0 generated-exempt=0 created=0 normalised=0
VERDICT: FAIL (§11.4.44 debt remains: 225 document(s))
```

and after that pass (headers created, 34 documents still refused for want of an H1):

```text
SUMMARY total=476 compliant=442 (ok=427 annotated=1 date-only=14) missing=0 offset=0 \
refused-noh1=34 unreadable=0 generated-exempt=0 created=0 normalised=0
VERDICT: FAIL (§11.4.44 debt remains: 34 document(s))
```

and after the refusal residue was resolved on the same day (2 documents given an H1 and repaired, 32
exempted with a recorded reason — the tree has grown since, hence the larger `total`):

```text
SUMMARY total=534 compliant=502 (ok=487 annotated=1 date-only=14) missing=0 offset=0 \
refused-noh1=0 exempt-noh1=32 stale-exempt=0 unreadable=0 generated-exempt=0 created=0 normalised=0
VERDICT: PASS (every IN-scope document carries a canonical revision header)
```

## What is in scope

The canon's own scope, not an invented one (§11.4.44): every tracked `*.md` under `docs/`, minus the
OUT-scope set.

| Class | Handling |
| --- | --- |
| `CLAUDE.md`, `AGENTS.md` (every layer) | excluded |
| `README.md`, `CONTRIBUTING.md`, `LICENSE`, `NOTICE`, `VERSION`, `OWNERS` | excluded |
| rendered `.html` / `.pdf` | not Markdown, never visited |
| a document carrying an embedded generation-time stamp | reported `SKIP-generated`, never written |
| a document with no H1, not exempted | reported `REFUSE-noh1`, never written |
| a document with no H1, exempted by a justified row | reported `EXEMPT-noh1`, never written |
| an exemption row that covers no refusal | reported `STALE-EXEMPT`, counted as debt |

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
  no such position, so the script refuses rather than fabricating an H1 or dropping the header above
  the content, and a refusal is a non-zero exit (§11.4.201(4)) — owed work, never a pass. A refusal is
  resolved one of two ways, and the second is only for genuine fragments:
  * **fix the document** when it is a real document that merely lacks a title. Measured 2026-12-04:
    `docs/qa/reviews-2026-12-04/A1-update-sh.md` and `A2-setup-sh.md` are authored prose reviews with
    no sha256 pin and no machine consumer (their sibling `C-claims-audit.md` already carried an H1),
    so each was given a real H1 and the script then created its header. That is the preferred repair.
  * **exempt the document** when it genuinely cannot carry a heading. Measured 2026-12-04: 32 of the
    34 refusals — 27 are evidence captures whose bytes are recorded by sha256 in a sibling
    `SHA256SUMS`/README (editing one breaks the recorded hash), 20 of those are also `tdiff3.py`
    output whose first line is the literal `## Table counts`, 3 are setup follow-up prompts whose body
    is fed verbatim to an agent, and 1 is the release-entry template whose leading HTML comment is
    stripped by its renderer. See below.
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

## The no-H1 exemption list

The mechanism is `scripts/testing/doc_header_scaffold_exemptions.tsv`, shipped next to the script and
read by default (`--exemptions FILE` overrides it). One row per document, exactly three TAB-separated
fields:

```text
<repo-relative path>  TAB  <reason>  TAB  <justification, at least 20 characters>
```

Blank lines and lines starting with `#` are ignored. The reason comes from a **closed set**:

| Reason | For |
| --- | --- |
| `machine-consumed-prompt` | a tool feeds the file to an agent as an instruction body |
| `machine-consumed-template` | a generator reads it as a template whose leading bytes are structural |
| `generated-fragment` | an in-tree generator emits it verbatim, with no H1 by construction |
| `captured-evidence-fragment` | a raw captured table or snapshot of a run, kept as evidence |
| `hash-pinned-evidence` | its bytes are recorded by sha256 in a sibling `README.md`/`SHA256SUMS` |

**The fence** (§11.4.224(E) exclusion-fence style, the same shape as
`config/git_env_class_exemptions.tsv`). A row may only legitimise a document that really is
`refused-noh1`. A row that covers no refusal — the document is absent, or it has an H1 and is
therefore *fixable*, or it is already compliant — is reported by name as `STALE-EXEMPT` and **counted
as debt**, so no exemption can outlive its justification and the list cannot rot. There are no globs,
no directory prefixes, no absolute paths and no duplicate rows, so a single row can never cover
documents nobody justified.

**It fails closed.** An unreadable file, an undecodable file, a malformed row (wrong field count,
blank or too-short justification, unknown reason, absolute path, glob, directory prefix, duplicate) is
a **configuration error: exit 2, with nothing exempted** — never "everything exempt". An **absent**
file is not an error: a consumer project that ships none simply has zero exemptions, which is the
reusable default and keeps every refusal visible.

Measured on 2026-12-04, the list holds 32 rows: 20 `tdiff3.py` outputs (`generated-fragment`), 7
hash-pinned captures (`hash-pinned-evidence`), 3 setup follow-up prompts (`machine-consumed-prompt`),
the release-entry template (`machine-consumed-template`), and one assembled mutant table
(`captured-evidence-fragment`). Every row cites the generator, consumer or sha256 pin it relies on, so
a reader can check it against the repository.

## Internal behaviour

For each document the header is read from the first 40 lines only — the same window
`doc_revision_bump.sh` uses — so a `**Revision:**` line quoted in the body of a long report is never
mistaken for the header. The document is classified into exactly one state:

| State | Meaning | `--apply` action |
| --- | --- | --- |
| `ok` | both fields, canonical ISO-Z | none |
| `ok-annotated` | ISO-Z plus trailing history | none |
| `ok-date-only` | both fields, date precision | none |
| `missing` | no complete pair, H1 present | insert the block under the H1 |
| `offset` | both fields, `+HH:MM` timestamp | rewrite the token to the equal `Z` instant |
| `refused-noh1` | no complete pair, no H1 | none — reported |
| `exempt-noh1` | no complete pair, no H1, a justified exemption row | none — reported |
| `stale-exempt` | an exemption row that covered no refusal this run | none — counted as debt |

Writes go through `pi_frontmatter.write_guarded` (the byte-exact writer of `pi_frontmatter` (see [What the writer guarantees](pi_frontmatter.md#what-the-writer-guarantees))). Every byte outside the edited span is
kept: CR LF line ends, invalid UTF-8 bytes (read with `pi_frontmatter.read_doc`, never replaced
by U+FFFD), and the final-newline state. A single-link file is replaced atomically (temp file in
the same directory with the mode, group and extended attributes copied, fsync, one `os.replace`,
directory fsync), so a reader never sees a half-written document; a hard-linked file is written
in place, which keeps its links but is not atomic against a crash. A file that changed on disk
after the scaffold read it is refused (`ERROR-WRITE`), never reverted.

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

Exit codes are the contract: `0` every in-scope document is compliant or validly exempt, `1` debt
remains (a document still lacking a header, a refusal, or a **stale** exemption row — both are owed
work, and so is a file that could not be written: `ERROR-WRITE`), `2` a usage **or configuration**
error (including an unreadable or malformed exemption list, which exempts nothing), `3` at least one
document was left alone because a header table, ToC, bold header line or header row already sits
inside its YAML frontmatter (`SKIP-CORRUPT-FRONTMATTER`, printed even with `--quiet`; the rule is
`pi_frontmatter.corrupt_frontmatter`, shared with the backfill). `--apply` exits `0` once the headers
it wrote are the only change: a created header is no longer a missing header, and a normalised
timestamp is no longer an offset (fixed 2026-12-08: `--apply --normalize` had returned `1` after a
successful normalisation). Every write goes through `pi_frontmatter.write_guarded`, which refuses a
change of the frontmatter, a read-only file and a file changed on disk since it was read; a timestamp is normalised on its own header line,
never by a search of the whole text. Before 2026-12-04 `--apply` returned `1` after a successful
repair, contradicting this contract; `tests/test_doc_header_scaffold.sh` T1c measured that and the
accounting was fixed.

## Related scripts

* [`doc_revision_bump.md`](doc_revision_bump.md) — the ONE bump mechanism; this script never bumps.
* `scripts/testing/doc_revision_bump.sh` — its implementation.
* `scripts/testing/doc_header_scaffold_exemptions.tsv` — the closed, justified no-H1 exemption list
  (the §11.4.224(E)-style fence; same shape as `config/git_env_class_exemptions.tsv`).
* `scripts/testing/tests/test_doc_header_scaffold.sh` — the behavioural + fence test (51 assertions).
* [`sync_issues_docs.md`](sync_issues_docs.md) — composes the bump for the regenerated summaries.
* [`update_readme_doc_links.md`](update_readme_doc_links.md) — the sibling parser for the same three
  header forms.

Constitution anchors: §11.4.44 (the mandate and its scope), §11.4.6 (no fabricated timestamp),
§11.4.201(1) (a guard must not refuse a clean state), §11.4.201(4) (conservative-safe refusal on an
unresolvable signal), §11.4.224(E) (the exclusion fence), §11.4.227 (one mechanism per purpose),
§11.4.18 (this guide and the in-source block).

## Last verified

2026-12-04 — `--check` before/after (`total=534 compliant=502 refused-noh1=0 exempt-noh1=32
stale-exempt=0`, exit 0), idempotency (a second `--apply --normalize` reported `created=0
normalised=0` and left every byte unchanged), offset conversion verified against the worked example
`2026-12-04T13:18:10+01:00 → 2026-12-04T12:18:10Z`, and
`bash scripts/testing/tests/test_doc_header_scaffold.sh` → **total: PASS=51 FAIL=0**.

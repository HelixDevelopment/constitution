# cm_universal_markdown_export_sync.sh — CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC gate user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Environment variables](#environment-variables)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

§11.4.65 requires every in-scope Markdown document to travel with its rendered
siblings; §11.4.60 makes that a composite invariant measured by mtime: *"the
composite pre-build gate … FAILs the build if ANY `.html` or `.pdf` mtime is older
than its `.md`."*

`CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC` checks three things:

* every PRESENT document in the declared scope has every declared format;
* every declared-scope render is at least as new as its Markdown;
* the PARITY SWEEP: for every Markdown file under the parity globs that has a
  render, the render is at least as new — this is the §11.4.60 composite clause
  and it covers documents a consumer never enumerated.

A stale render is a documentation-layer pass-bluff: readers are shown an older
document than the author wrote.

Out of the box: the scope, the formats, the swept directories and the root are all
consumer DATA with defaults; no project name or id is compiled in.

## Prerequisites

* `bash` 4.2+, `find`, `stat`, `mktemp`.
* A rendered-sibling convention: `<doc>.md` ⇒ `<doc>.html`, `<doc>.pdf`.

## Usage examples

```bash
# default: the six core documents, formats html+pdf, sweep docs/
scripts/gates/cm_universal_markdown_export_sync.sh

# a project with different core documents
CM_EXPORT_SCOPE='docs/Issues.md docs/Backlog.md README.md' \
  scripts/gates/cm_universal_markdown_export_sync.sh

# several document trees, and vendored markdown excluded from the sweep
CM_EXPORT_PARITY_GLOBS='docs guides' \
CM_EXPORT_SKIP_REGEX='^(docs/vendor|docs/generated)/' \
  scripts/gates/cm_universal_markdown_export_sync.sh

# only HTML is rendered in this project
CM_EXPORT_FORMATS=html scripts/gates/cm_universal_markdown_export_sync.sh

# require the declared scope to actually exist (strict adoption)
CM_EXPORT_SCOPE_MISSING_FAIL=1 scripts/gates/cm_universal_markdown_export_sync.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_EXPORT_ROOT` | git top-level of `$PWD`, else the tree above the script | project root |
| `CM_EXPORT_SCOPE` | `docs/Issues.md docs/Issues_Summary.md docs/Fixed.md docs/Fixed_Summary.md docs/CONTINUATION.md README.md` | in-scope documents that MUST carry every format |
| `CM_EXPORT_FORMATS` | `html pdf` | render extensions |
| `CM_EXPORT_PARITY_GLOBS` | `docs` | directories swept by the parity clause |
| `CM_EXPORT_SKIP_REGEX` | *(empty)* | ERE of Markdown paths the sweep ignores |
| `CM_EXPORT_SCOPE_MISSING_FAIL` | `0` | `1` makes an absent scope member a FAIL |
| `CM_EXPORT_QUIET` | `0` | `1` suppresses PASS lines |

## Edge cases

* **No scope member present** ⇒ `SKIP 3` (absent subject, never PASS).
* **A scope member absent while others exist** ⇒ an honest `INFO` gap by default;
  `CM_EXPORT_SCOPE_MISSING_FAIL=1` turns it into a FAIL for a project that has
  fully adopted exports.
* **A render that does not exist at all for a Markdown file outside the scope** ⇒
  NOT a finding on the C4 sweep; §11.4.60's clause is about mtime parity of
  renders that exist. Presence is required only for the declared scope (C2). Set
  the scope to widen it.
* **Equal mtimes pass.** `touch`-based pipelines write both files in the same
  second; refusing equality would be the §11.4.201(1) false-positive failure.
* **Empty parity sweep** (no Markdown under the globs) ⇒ `BLIND 2`. A vacuous
  sweep and a clean one read identically (§11.4.201(6)).
* **Control needle** — a needle pair with one backdated render and one absent
  render is run through the SAME comparator first. If either is not seen, the gate
  exits `BLIND 2` instead of reporting a clean tree.
* **Clock caveat** — mtime parity proves the render was produced AFTER the
  Markdown. It cannot prove the render came from the SAME content (a render built
  from a different document with a newer clock passes). Legibility and fidelity
  are §11.4.168's independent visual validation, a different gate.

## Internal behaviour

1. Parse arguments and environment; discover the root.
2. Build the needle pair in a `mktemp -d` and run `comparator` (C0).
3. Count present scope members; zero ⇒ `SKIP 3` (C1).
4. For each scope member: `comparator` reports `MISSING` and `STALE` renders
   (C2/C3).
5. For each parity directory: `find … -name '*.md'`, apply `CM_EXPORT_SKIP_REGEX`,
   and report `STALE` renders only (C4). Zero Markdown found ⇒ `BLIND 2` (C5).
6. Exit `1` if any violation, else `0`.

`comparator` is a shell function over `test -f` and `test -ot`, so the needle and
the real sweep are guaranteed to use the SAME comparison.

## Related scripts

* `scripts/gates/cm_universal_markdown_export_sync_mutation_test.sh` — the paired
  §1.1 mutation test: a backdated scope render, a missing render, a stale render
  found ONLY by the parity sweep, no-scope and empty-sweep cases, all in scratch
  trees.
* `scripts/gates/cm_fixed_column_alignment.sh` — the §11.4.19 class-specific
  variant that also checks the tracker's column shape and export wiring.
* `scripts/gates/cm_docs_composite_sync.sh` — the eight-class composite gate.
* `scripts/gates/cm_readme_export_sync.sh` — the §11.4.59 single-document variant.
* `scripts/testing/export_docs_formats.sh` — the renderer the freshness leg
  presumes.

## Last verified date

2026-12-07 — run against this repository: `6 in-scope documents, 2219 swept
Markdown files, 0 violation(s)`; paired mutation test `7/7` cases behaved as
required.

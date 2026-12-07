# `doc_reachability_report.py` — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:17:23Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Scope](#scope)
- [What counts as a link](#what-counts-as-a-link)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)
- [Cross-references](#cross-references)

## Overview

`scripts/testing/doc_reachability_report.py` measures §11.4.212 document reachability: it walks the
Markdown links outward from the repository-root `README.md` and reports every in-scope document that no
chain of links reaches. §11.4.212 states the property — "no document may be an orphan" — but shipped no
instrument, so each audit re-invented the measurement by hand, which is the shape §11.4.273 records as a
confident, plausible, wrong number.

The one mechanism that makes a whole directory reachable is that a link to a **directory** resolves to
that directory's `README.md` (the house convention — `docs/scripts/README.md` clearing the first 63
orphans is where the pattern came from). The tool implements exactly that rule, so an index file is
measured as doing its job rather than as a second, unrelated artefact.

## Prerequisites

- Python 3.8+ (standard library only — `argparse`, `fnmatch`, `json`, `os`, `pathlib`, `re`, `urllib`).
- A project root containing a `README.md` entry document.
- Nothing else: no network, no git, no third-party package, no writing.

## Usage examples

```bash
# full report: counts, per-directory breakdown and the orphan list
python3 scripts/testing/doc_reachability_report.py --report

# counts only
python3 scripts/testing/doc_reachability_report.py --summary

# gate form: exit 0 when the tree is clean, 1 when it is not
python3 scripts/testing/doc_reachability_report.py --check

# ratchet form: tolerate up to 40 known orphans while the debt is paid down
python3 scripts/testing/doc_reachability_report.py --check --max-orphans 40

# counts only (one `orphans=N` line, for a script)
python3 scripts/testing/doc_reachability_report.py --quiet

# machine-readable, for another tool or a dashboard
python3 scripts/testing/doc_reachability_report.py --report --json

# bound the walk, or measure another checkout
python3 scripts/testing/doc_reachability_report.py --max-hops 3 --summary
python3 scripts/testing/doc_reachability_report.py --root /path/to/project --report
```

Exit codes:

| code | meaning |
| --- | --- |
| 0 | every in-scope document is reachable (or `--check` is within `--max-orphans`) |
| 1 | orphans found (in `--check`: more than `--max-orphans`) |
| 2 | configuration error — no root, entry document missing or escaping the root, no in-scope document matched, unknown argument, or a **BLIND** walk |

## Scope

Default scope is `*.md docs/**/*.md` — the root governance carriers plus the whole `docs/` tree. The
default exclusions are `.git`, `node_modules`, `.codegraph`, `.helix` and `submodules` (a submodule is a
different repository with its own README; measuring it here would report another project's tree as this
one's orphans). `--scope` and `--exclude` take the same segment-aware globs (`*` stays inside one path
segment, only `**` crosses `/`), and `--no-default-excludes` drops the built-in skips.

## What counts as a link

Markdown inline links, reference-style links and their definitions, `<a href>` targets, and `<….md>`
autolinks, with fenced code blocks and HTML comments stripped first so an example link is never counted
as a real edge. A target resolves to a document when, after dropping `#fragment` and `?query` and
percent-decoding: the path is in scope and exists; or it names a directory and that directory's
`README.md` (then `index.md`) exists; or it has no suffix and `<target>.md` exists. External URLs
(`https:`, `mailto:` and any other scheme), protocol-relative `//host` targets and paths escaping the
root are ignored.

## Edge cases

- **A zero is never evidence.** If the walk resolves no edges at all out of the entry document, the tool
  prints `BLIND` and exits 2 instead of reporting zero orphans — a broken link parser and a clean tree
  return the same quiet zero, which is the §11.4.201(6) false null. The edge count it prints is the
  control needle: 539 reached documents through 1190 edges is an instrument that can see.
- **`--max-hops` bounds the walk, it does not change the corpus.** Documents beyond the bound are
  reported as orphans because, at that reach, they are.
- **`--max-orphans` is the ratchet input**, the §11.4.135 / §11.4.224(E) adoption pattern: day one can be
  green against a captured ceiling, and the ceiling may only come down.
- An unresolvable target is not an error. The tool reports what it could not reach, not why a specific
  link failed; add the missing index (or the missing row in an existing index) and re-measure.

## Internal behaviour

`walk()` enumerates the scope with a segment-aware matcher; `bfs()` walks to a fixpoint (or `--max-hops`)
over documents read lazily and cached; `resolve_target()` applies the directory-to-`README.md` rule;
`strip_noise()` removes fenced blocks and HTML comments before extraction. The report groups orphans by
directory and prints the deepest hop actually needed, which shows how the reachability chain is built.

## Related scripts

- `scripts/testing/update_readme_doc_links.sh` — maintains the root README's tracked-documents table
  (§11.4.57), the sibling of this measurement.
- `scripts/scripts/sync_readme_export.sh`, `scripts/testing/sync_issues_docs.sh` — the export side of the
  same documentation chain.

## Last verified

2026-12-04 against this repository: 661 documents in scope, 661 reached, **0 orphans**, deepest hop 4,
2184 edges resolved. The same command before the index pass (five index files added, four existing
indexes completed) reported **117 orphans** of 656 documents through 1190 edges; the bound-walk control
(`--max-hops 1`) still reports 562 orphans on the clean tree, which is the evidence that the instrument
can see rather than that it reports zero for everything.

## Cross-references

§11.4.212 (the property), §11.4.57 / §11.4.59 (README as entry point), §11.4.65 / §11.4.73 (export
scope), §11.4.18 (this guide plus the in-source block), §11.4.273 (needled measurement), §11.4.201(6).

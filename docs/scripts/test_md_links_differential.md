# test_md_links_differential.py — differential case set for md_links.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Overview

Checks the shared link reader `scripts/lib/md_links.py` ([guide](lib_md_links.md)) against what a
reference renderer links to. Each case is a short Markdown text and the set of `.md` / `.markdown` targets
that pandoc 3.11 `-f gfm` and markdown-it-py 3.0.0 render as `<a href>`. Both sets were captured on
2026-12-09 and are stored in the file, so the test always runs, with or without a renderer installed.

## Usage

```bash
python3 -I scripts/lib/test_md_links_differential.py [--lib <md_links.py>] [--static-only]
```

- `--lib` checks another copy of the reader (the paired mutation test uses it on each mutant).
- `--static-only` skips the reference half.

## The two halves

- **static**: the reader's target set must equal the stored pandoc set, or, for a pinned known limit, the
  stored reader set. A control needle (`[n](needle.md)`) must be seen. This half decides the exit code.
- **reference**: each stored set is re-derived from the installed renderers and must still match. A
  renderer that is not installed prints `REFERENCE-SKIP <renderer> <reason>`. A skip is not a pass of that
  half, and no renderer is replaced by a stub (§11.4.289).

## Case ids

`cNN`: the review round 3 census witnesses. `vNN`: the witnesses of reviewer mutants V1 to V12. `nNN`:
forms added in round 4. `L*`: a known limit of the reader, with the reader's own set stored next to the
renderers' sets.

## Exit codes

0: every static case passed, and the reference half passed or was skipped with a printed reason. 1: a case
failed. 2: the test could not run (library missing or not loadable, bad arguments).

## Side effects and dependencies

None; pandoc reads from stdin. python3; pandoc and markdown-it-py are optional (reference half only).

## Cross-references

§11.4.245 (derived oracle), §11.4.289 (no stub as evidence), §11.4.212, §1.1 (the paired mutation test
`scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh` runs the static half as case D1 on every
mutant).

## Last verified date

2026-12-09

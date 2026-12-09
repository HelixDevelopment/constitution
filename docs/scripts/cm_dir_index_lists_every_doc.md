# cm_dir_index_lists_every_doc.sh — CM-DIR-INDEX-LISTS-EVERY-DOC (§11.4.212)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Overview

Checks that every README under `docs/` which claims "Index of every Markdown document under `docs/x/`"
reaches every Markdown document of that subtree by a link walk that stays inside the subtree, and names each
document it does not reach.

## Usage

```
bash scripts/gates/cm_dir_index_lists_every_doc.sh [--root <dir>] [--quiet]
```

## What it checks

- Claiming indexes: every `README.md` (any letter case) at any depth under `docs/` with a line that
  STARTS with the claim phrase, outside fenced code, HTML comments and code spans. The phrase quoted
  mid-line (a table cell, a guide sentence) is not a claim, and neither is a claim wrapped in emphasis
  such as `**Index of every …**`: such a README is not checked (SKIP if it is the only one).
- Members: every `*.md` / `*.markdown` file (any letter case) in the claimed subtree, symbolic links
  included. A dangling symbolic link is reported as `DIRINDEX-DANGLING` and counted.
- Reach: links are followed from the index, through sub-indexes and documents, but only inside the claimed
  subtree. A link to a directory resolves to its `README.md`. Links are read by
  [scripts/lib/md_links.py](lib_md_links.md).
- Not checked: whether a link target exists (a link to a missing file is not a finding of this gate).
- Directory symbolic links are not descended when members are collected, so documents behind one are not
  members (a file symbolic link is a member).

## Output and exit codes

| Line | Meaning |
| --- | --- |
| `DIRINDEX-ORPHAN<TAB>index<TAB>doc` | a member the index does not reach |
| `DIRINDEX-DANGLING<TAB>index<TAB>doc` | a member that is a dangling symbolic link |
| `DIRINDEX-BLIND<TAB>where<TAB>reason` | the link reader failed its self-test, or an index reaches none of its other documents (members other than the index itself) |
| `DIRINDEX-VERDICT<TAB>V<TAB>indexes<TAB>orphans` | always printed last |

Exit 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP (no claiming index), 64 usage error. `--quiet` drops the
`DIRINDEX-ORPHAN` lines only, and keeps them when the verdict is BLIND.

## How §1.1 proves it is not decoration

`scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh` runs 54 condition cases (exit code, verdict
line and named orphans; among them a link cycle under a 20 s timeout, nested fences, a `.markdown`
sub-index, `--quiet` with BLIND, a fence inside an HTML comment, an info-string line that does not close a
fence, a sibling directory with the same prefix, a linked dangling symlink). Case D1 runs the static half
of the reader's differential case set ([test_md_links_differential.py](test_md_links_differential.md),
81 cases with the target sets of pandoc `-f gfm` and markdown-it) against the reader under test. Then come
37 own code mutants of the gate and the link reader (most with the reader's self-test switched off), the 18
mutants RM1..RM18 of the round-2 independent review and the 12 mutants V1..V12 of the round-3 review. Each
mutant must make a named case fail. Reviewer mutants on the gate apply verbatim; those that targeted the
reader replaced in round 4 are re-expressed with the same change, as the test file states per mutant.

## Related scripts

- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` — whole-tree reachability from the root README (ratcheted).
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep registry row `CM-DIR-INDEX-LISTS-EVERY-DOC`.

## Last verified date

2026-12-09

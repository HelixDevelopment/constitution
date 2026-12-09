# cm_dir_index_lists_every_doc.sh — CM-DIR-INDEX-LISTS-EVERY-DOC (§11.4.212)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T14:29:24Z |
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

- Claiming indexes: every `README.md` (any letter case) at any depth under `docs/` whose text carries the
  claim phrase.
- Members: every `*.md` / `*.markdown` file (any letter case) in the claimed subtree, symbolic links
  included. A dangling symbolic link is reported as `DIRINDEX-DANGLING` and counted.
- Reach: links are followed from the index, through sub-indexes and documents, but only inside the claimed
  subtree. A link to a directory resolves to its `README.md`. Links are read by
  [scripts/lib/md_links.py](lib_md_links.md).
- Not checked: whether a link target exists (a link to a missing file is not a finding of this gate).

## Output and exit codes

| Line | Meaning |
| --- | --- |
| `DIRINDEX-ORPHAN<TAB>index<TAB>doc` | a member the index does not reach |
| `DIRINDEX-DANGLING<TAB>index<TAB>doc` | a member that is a dangling symbolic link |
| `DIRINDEX-BLIND<TAB>where<TAB>reason` | the link reader failed its self-test, or an index reaches none of its members |
| `DIRINDEX-VERDICT<TAB>V<TAB>indexes<TAB>orphans` | always printed last |

Exit 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP (no claiming index), 64 usage error. `--quiet` drops the
`DIRINDEX-ORPHAN` lines only.

## How §1.1 proves it is not decoration

`scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh` runs 34 condition cases (exit code, verdict line
and named orphans) and then 21 code mutants of the gate and the link reader (five of them with the reader's self-test switched off); each mutant must make a case fail.

## Related scripts

- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` — whole-tree reachability from the root README (ratcheted).
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep registry row `CM-DIR-INDEX-LISTS-EVERY-DOC`.

## Last verified date

2026-12-09

# gates / cm_no_local_user_paths.sh

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-09 |
| Last modified | 2026-12-17T04:30:00Z |
| Status | active |

## Overview

Gate `CM-NO-LOCAL-USER-PATHS` (§11.4.10, §11.4.303, CON-584): fails when the local operator account
name occurs in any tracked blob or path, unless a pinned exclusion row explains exactly that
occurrence. A thin wrapper over [local_user_path_scan](local_user_path_scan.md), which holds the
rule, the views and the exclusion format.

## Usage

```sh
bash scripts/gates/cm_no_local_user_paths.sh [--root R] [--rev REV] [--exclusions TSV] [--json OUT]
```

Default: the git index of this repository and the `docs/security/local_path_mask_exclusions.tsv` of
that same tree (with `--rev`, the file of that commit). `--exclusions` overrides it for tests.
Stage a change before running it, or name a commit with `--rev`. Ambient `GIT_DIR`,
`GIT_INDEX_FILE` and the other repository-locating variables are ignored: `--root` decides.

## Outputs and exit codes

`HIT`, `OWED` and `STALE` lines, a `SUMMARY` line and a final `VERDICT:` line. 0 PASS, 1 FAIL,
2 BLIND (never a pass), 64 usage. A full run on this repository took 32 to 75 seconds on the
development host (about 14700 files, 2026-12-16), inside the 900-second sweep budget.

## Edge cases

An unmerged index, an empty file list, a too-short or generic account name and an unreadable
exclusions file are BLIND.

## Related scripts

[cm_no_local_user_paths_mutation_test](cm_no_local_user_paths_mutation_test.md)

## Last verified

2026-12-17.

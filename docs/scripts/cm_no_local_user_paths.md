# gates / cm_no_local_user_paths.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Control needles](#control-needles)
- [Inputs and outputs](#inputs-and-outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_no_local_user_paths.sh` is the gate `CM-NO-LOCAL-USER-PATHS` (§11.4.10, §11.4.303,
item CON-584). It fails when the local operator account name appears inside a path-shaped string in
any tracked file. It does not define the forms itself: it runs
`scripts/security/local_user_path_scan.py`, the one definition that the masking pass also uses.
It runs in the §11.4.32 post-constitution-pull sweep (`config/constitution_rules_sweep.tsv`).

## Prerequisites

`bash`, `git`, `python3` (>= 3.14), `id`, and `pdftotext` (poppler) for PDFs.

## Usage examples

```sh
# the whole repository, account name from the OS (id -un)
bash scripts/gates/cm_no_local_user_paths.sh
# another checkout, a test account name, and a JSON copy of the real scan
bash scripts/gates/cm_no_local_user_paths.sh --root /path/to/checkout \
    --local-user fixtureacct --json /tmp/scan.json
```

Options: `--root <repo>`, `--exclusions <tsv>` (default
`docs/security/local_path_mask_exclusions.tsv` under the root), `--json <out>`, `--local-user <name>`.
The name is taken from `--local-user` or from `id -un`, never from an inherited environment variable,
and it is never printed: the `CONTROL` line only says which source was used (`account=flag` or
`account=os`).

## Control needles

Before the real scan the gate proves the instrument can see (§11.4.273):

1. the scanner self-test (positive needle per form and byte layer, fabricated-name negative,
   golden-FALSE list), run in memory on every scanner invocation;
2. a real-path positive: the scanner writes one control file per form, byte layer and container
   into a mktemp directory, and the same `scan` path must exit 1 and report every form there, each
   container through its own layer, plus the path layer (a file whose name alone carries the path)
   and the symlink layer (a dangling symlink whose target text alone carries it).
   The check fails closed: only the exact word `CHECKED` passes, so a crash or an unreadable JSON is
   BLIND;
3. a real-path negative: the same files scanned under the fabricated name `zqxnobodyq` must exit 0,
   and the golden-FALSE file must exit 0.

## Inputs and outputs

The real scan reads every file and symlink `git ls-files -z` lists, NUL-separated so a path git would
quote (non-ASCII) is still scanned; submodule gitlinks (mode 160000) are left out (or every file and
symlink under a root that is not a git work tree, from `find -print0`). It reads the worktree copy:
a listed path missing from the worktree is BLIND. The positive control requires the plain PDF text
layer (`pdftotext`) on `doc.pdf` and the joined layer (`pdftotext-joined`) on `joined.pdf`, whose
path is split across two text lines. Output: `HIT` lines from the scanner (account name masked as `<USER>`), a `SUMMARY` line,
the `CONTROL` line, and a final `VERDICT:` line. The exit code of the real scan must agree with the
JSON the same run wrote (0 with zero hits and zero stale rows, 1 with at least one of them); a
disagreement is BLIND.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS |
| 1 | FAIL: a hit outside the exclusions, or a stale exclusion row |
| 2 | BLIND: a control misbehaved, the scanner crashed or returned an unexpected code, the exit code contradicts the JSON, or a required file or tool is missing |
| 64 | usage error |

## Edge cases

- Excluded files are still scanned; their hits appear in the summary as `excluded_hits`. An
  exclusion never covers the tracked path itself.
- A stale exclusion row (it matches no tracked file, or its files hold no hit) fails the gate,
  because it could hide a later leak.
- A 7z, lz4 or rar container in the tree makes the scan BLIND: it cannot be opened, so the gate
  cannot say it is clean.

## Honest boundary (§11.4.6)

A PASS means the declared forms and layers are absent from the tracked files outside the declared
exclusions. It does not cover untracked files, git history, forge handles or other mentions that are
not path-shaped (see `docs/security/local_path_mask_exclusions.md` §4), or a path composed at run time.

## Related scripts

- [`local_user_path_scan`](local_user_path_scan.md): the scanner the gate runs.
- [`cm_no_local_user_paths_mutation_test`](cm_no_local_user_paths_mutation_test.md): the paired §1.1 test.
- [`../security/local_path_mask_exclusions.md`](../security/local_path_mask_exclusions.md): the policy.

## Last verified

2026-12-09, CON-584 round 4, in the vehicle worktree with no network (`bwrap --unshare-net`, `env -i`):
105 of 105 cases in two runs, 76 of 76 mutants killed, the gate `VERDICT: PASS` over 14679 files (see
`docs/findings/con584_round4_convergence.md`). Not an independent-review verdict.

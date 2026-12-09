# seam_on_commit.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/release/lib/seam_on_commit.sh` runs the reviewed-digest release seam
(`scripts/release/lib/require_independent_digests.sh`, §11.4.305 gate paragraph) on an **export of one commit**, never
on a working tree. The three scripts that create a release tag call it with the id of the commit they then tag:
`scripts/release_tag.sh`, `scripts/release/tag_and_release.sh` and `scripts/release/release_all.sh` (step 5, on the
release commit).

Why it exists (structural replacement of the round-5 review finding R5-2, 2026-12-09): the earlier design ran the seam
on the working tree and used `git status` to prove that the tree equals HEAD. `git status` does not show a file marked
`assume-unchanged` or `skip-worktree`, and a replace ref changes what every ordinary command shows for a commit, so an
unreviewed commit could be tagged behind a clean status. This helper takes the working tree out of the question: the
seam reads the commit's own objects.

## Prerequisites

- `bash`, `python3`, `git`, `awk`, `df`, `mktemp` on `PATH` (the programs on `PATH` are trusted).
- `scripts/release/lib/commit_export.py` beside this script ([guide](commit_export.md)).
- The repository given with `--repo` holds the commit's objects.
- Free space under `TMPDIR` (default `/tmp`) for the committed blobs plus 512 MiB (§12.9); checked before anything is
  written.

## Usage examples

```bash
# decide applicability only (exit 0, 3 or 4); exports and runs nothing
bash scripts/release/lib/seam_on_commit.sh --probe --repo "$PWD" --commit "$(git rev-parse HEAD)" --canon "$PWD"

# run the seam on an export of HEAD of this repository
TMPDIR=/path/to/scratch bash scripts/release/lib/seam_on_commit.sh \
    --repo "$PWD" --commit "$(git rev-parse HEAD)" --canon "$PWD"
```

`--repo` is the top level of the repository the tag is created in; `--commit` is a full object id (40 or 64
hexadecimal digits, never a ref name); `--canon` is the canonical repository root (the repository the calling release
script lives in).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | the seam passed on the export (with `--probe`: the seam applies and is a regular file in the commit) |
| `1` | the seam refused (any non-zero status of the seam) |
| `2` | could not run: bad arguments, an object missing or not hashing to its id, not enough free space, the export or its index could not be built, or a digest-pack or engine path that lies below a committed symbolic link (the commit alone cannot say whether the pack exists, so applicability cannot be decided; never `3`) |
| `3` | not applicable: `--repo` is not `--canon` and the commit holds neither `scripts/gates/covenant_reviewed_digests.tsv` nor `scripts/gates/lib/covenant_propagation_engine.sh` |
| `4` | the seam applies but `scripts/release/lib/require_independent_digests.sh` is not a regular file in the commit (absent, a symlink, a directory or a submodule) |

A caller must treat every code other than `0` and `3` as a refusal to tag; the three release scripts do.

## Edge cases

- **Applicability is read from the commit.** A digest pack that is committed but deleted or hidden in the working tree
  (for example `skip-worktree` plus `rm`) still makes the seam required.
- **A seam that is a symlink in the commit** is refused with `4`: the export would follow the link to text the commit
  does not hold.
- **Committed symbolic links (round-1 review of the structural replacement, finding F1).** A committed link whose
  target leaves the export (an absolute target, or a relative one that resolves outside the export, also through a
  chain of other links) is written into the export as a regular file holding the link text, and reported on standard
  error as `seam_on_commit: NOTE SYMLINK-NEUTRALISED <path>`. A link that stays inside the export is kept. One
  resolver decides this (`contain_links()` in `commit_export.py`), so after the export no path in it leads outside it.
  The seam itself then refuses (BLIND, exit `1` here) a digest pack, `Constitution.md`, a carrier or a review file
  that is a symbolic link, lies below one, or is recorded in the index as anything but a regular file (the path rule
  `_cpe_contained_regular` of the propagation engine). A review file committed as a link is therefore never accepted,
  even when the link's target holds the correct bytes; the committed links the canonical tree carries elsewhere (one
  of them a dangling absolute test fixture) are exported without breaking the release.
- **Committed directory link above the pack.** In a consumer commit whose `scripts/gates` is a committed symbolic link,
  `probe` reports the pack and engine paths as `symlink-parent` and the helper exits `2`, never `3` (finding F4).
- **Submodules.** A gitlink is exported at its recorded commit from the first local object store found (the
  submodule's own git directory in the work tree, then `<git-common-dir>/modules/<name>`). A store that exists but
  lacks the recorded commit is an error (`2`). A submodule with no local store at all is exported as an empty
  directory, as in a clone made without `--recursive`, and reported on standard error as
  `seam_on_commit: NOTE SUBMODULE-NOT-EXPORTED <path> <oid>`.
- **Environment.** The seam runs under `env -i` with only `PATH`, `TMPDIR`, `HOME` (passed through when non-empty;
  never set or emptied, §11.4.287(C)(2)), `LC_ALL=C`, `GIT_CONFIG_NOSYSTEM=1` and `GIT_CONFIG_GLOBAL=/dev/null`. A
  caller's `COVENANT_PROPAGATION_EXCLUSIONS`, `COVENANT_PROPAGATION_CARRIERS`, `CONSUMER_ROOT`, `GIT_DIR` or any other
  variable does not reach it.
- **The export's index.** The propagation engine checks review files with `git ls-files --error-unmatch`, so the
  export gets an index built from the same hash-checked walk, in a git directory outside the export, with no
  template, hooks, system or global configuration. Its `git ls-files -s` equals `git ls-tree -r` of the commit.

## Internal behaviour

1. Clear the caller's repository-locating `GIT_*` variables (`CL_GIT_SCRUB_VARS`).
2. Parse and check the arguments; `--commit` must be a full object id.
3. `commit_export.py probe` reads only the objects on the way to the pack, the engine and the seam (each hash-checked)
   and reports their kinds; decide `3`, `4` or continue. With `--probe`, exit `0` here.
4. Create a temporary directory under `TMPDIR` (removed on exit through a `${VAR:?}`-guarded `rm -rf`), check free
   space, export the commit into `tree/` and write the index records.
5. Print one `NOTE` line per submodule that was not exported and per committed link that was neutralised. Every
   release script forwards these lines to the operator (finding F2).
6. `git init --template= --separate-git-dir` outside the export, then `git update-index -z --index-info`.
7. Run the committed seam from the export with `--root <export>` under the cleared environment; exit `0` on its pass,
   `1` on any refusal.

## Honest boundary

The helper proves that the seam read the committed content of the commit it was given. It does not cover: a submodule
with no local object store (exported empty), the calling release script and this helper themselves (they run from the
working tree of the repository that calls them), and the programs found on `PATH`. It does not make the seam's own
verdict right; that is the seam's test (`scripts/gates/covenant_reviewed_digests_mutation_test.sh`).

## Related scripts

- `scripts/release/lib/commit_export.py` — the export ([guide](commit_export.md)).
- `scripts/release/lib/require_independent_digests.sh` — the seam it runs.
- `scripts/release_tag.sh` ([guide](release_tag.md)), `scripts/release/tag_and_release.sh`
  ([guide](tag_and_release.md)), `scripts/release/release_all.sh` ([guide](release_all.md)) — the callers.
- `tests/release/test_seam_on_commit.sh` — its test: cases H1 to H18 and mutants MH1 to MH12.

## Last verified

2026-12-09 (structural replacement of R5-2): `tests/release/test_seam_on_commit.sh`, 30 passed, 0 failed (H1 to H18,
and each of the mutants MH1 to MH12 changed at least one case's verdict), run from an archive copy of the vehicle with
the network unshared. RED of H18 against the helper before the `.gitmodules` fix: `0C0`, and MH12 could not be planted
(`docs/qa/anchor_305_structural_r1_2026-12-09/red/seam_on_commit_H18_before_gitmodules_fix.txt`).

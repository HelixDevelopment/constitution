# commit_export.py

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

`scripts/release/lib/commit_export.py` writes the exact content of one git commit into an empty directory, with every
object hash-checked against the id that named it. It is the export step of
`scripts/release/lib/seam_on_commit.sh` ([guide](seam_on_commit.md)), which runs the reviewed-digest release seam on
the text the release tag names (§11.4.305 gate paragraph; structural replacement of the round-5 review finding R5-2).

A checkout, `git archive` or `git status` can disagree with a commit: index flags (`assume-unchanged`,
`skip-worktree`), checkout filters, end-of-line conversion, archive attributes (`export-ignore`, `export-subst`),
replace refs and grafts all change what those commands produce. This program reads raw objects only
(`git --no-replace-objects cat-file --batch`), so the files it writes are, byte for byte, the content of the commit.

## Prerequisites

`python3` and `git`. The repository given with `--repo` (a work tree's top level or a bare repository) must hold the
commit's objects.

## Usage examples

```bash
# the kind of each path in the commit: blob, symlink, tree, gitlink, absent or symlink-parent
python3 -I scripts/release/lib/commit_export.py probe --repo "$PWD" --commit "$(git rev-parse HEAD)" \
    --path scripts/gates/covenant_reviewed_digests.tsv --path scripts/release/lib/require_independent_digests.sh

# write the commit into an empty directory, with index records for git update-index -z --index-info
mkdir /path/to/empty
python3 -I scripts/release/lib/commit_export.py export --repo "$PWD" --commit "$(git rev-parse HEAD)" \
    --dest /path/to/empty --index-info /path/to/index-info
```

The last line of `export` output is `TREE <tree-oid>`; a submodule that was not exported adds a line
`SUBMODULE-NOT-EXPORTED <path> <oid>`, and a committed link that was neutralised (see below) adds a line
`SYMLINK-NEUTRALISED <path>`. `probe` reports `symlink-parent` for a path below a committed symbolic link: the commit
alone cannot say what such a path is, because a working tree may reach it through the link.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | done |
| `2` | any error: bad arguments, a missing or corrupt object (one that does not hash to its id), a malformed tree, an unsafe entry name, a non-empty or symlinked `--dest`, an existing `--index-info` file, a submodule store that lacks the recorded commit |

## Edge cases

- **Unsafe names.** A tree entry named `.`, `..`, `.git` (any case), one holding `/`, or a duplicate name is refused,
  so nothing can be written outside `--dest` or into a git directory.
- **Modes.** `100755` files are written executable, `100644` files not; `120000` entries are written as symlinks with
  the committed target; an unknown mode is an error.
- **Links that leave the export (round-1 review of the §11.4.305 structural replacement, finding F1).** After the walk,
  one resolver, `contain_links()`, replaces every link that could lead outside `--dest` (an absolute target, a
  relative target that leaves `--dest` lexically, or a physical resolution outside it, chains of links included) by a
  regular file (`100644`) holding the link text, and reports it. Each pass decides on the unchanged tree and then
  rewrites, and passes repeat until none changes anything, so the result does not depend on the walk order. A link that
  stays inside `--dest`, dangling or not, is kept. After the export no path under `--dest` leads outside it. The index
  records keep the committed mode (`120000`), so a reader that checks the index (the propagation engine does) still
  sees that the path was a link.
- **Submodules (gitlinks).** Exported recursively at the recorded commit from the first local object store found: the
  submodule's own git directory in the work tree, then `<git-common-dir>/modules/<name>` (the name read from the
  exported `.gitmodules`). A store that exists but lacks the commit is an error, and so is a `.gitmodules` that git
  cannot read (exit 2, "cannot read .gitmodules"): an unreadable file would otherwise hide every name and turn a
  submodule whose only store is `<git-common-dir>/modules/<name>` into an empty export. No store at all: an empty
  directory and the `SUBMODULE-NOT-EXPORTED` line, as in a clone made without `--recursive`.
- **Object format.** SHA-1 and SHA-256 repositories are read; any other format is an error.

## Internal behaviour

1. Clear the caller's repository-locating `GIT_*` variables; run git with `GIT_NO_REPLACE_OBJECTS=1`, no system or
   global configuration and `LC_ALL=C`.
2. Open one `git cat-file --batch` reader; for every object read, check the header and the length, recompute the hash
   of `<type> <size>\0<content>` and compare it with the requested id.
3. `probe`: walk only the trees on the way to each `--path` and print its kind.
4. `export`: walk the commit's tree depth first, write blobs and symlinks, export gitlinks from their stores, and (with
   `--index-info`) write one NUL-terminated `<mode> <oid>\t<path>` record per file, symlink and gitlink of the
   top-level commit.
5. `export`: run `contain_links()` on `--dest` (step above) and print the notes.

## Honest boundary

The program proves that the files it wrote are the content of the commit's objects as stored in the given
repository's object store. It does not prove that the commit is the right one to release, and it trusts `git` on
`PATH` to return the bytes of the object it asked for (each is then hash-checked). A neutralised link is written as
its committed link text, which is the content of its blob, not the content of whatever the link pointed to.

## Related scripts

- `scripts/release/lib/seam_on_commit.sh` — the caller ([guide](seam_on_commit.md)).
- `tests/release/test_seam_on_commit.sh` — the test of both (H1 to H19b, MH1 to MH15 and the round-1 reviewer's
  mutants S1, S4, S7, S13).

## Last verified

2026-12-09 (structural replacement of R5-2): `tests/release/test_seam_on_commit.sh`, 30 passed, 0 failed, run from an
archive copy of the vehicle with the network unshared; the hash check is exercised by H9 (a loose object replaced by
other content: exit 2), the name check by H14, and the `.gitmodules` read check by H18 (a `.gitmodules` git cannot
parse: exit 2; mutant MH12, which ignores that error, is killed by H18).

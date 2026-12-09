# release_tag.sh

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-04 |
| Last modified | 2026-12-09T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
  - [Preconditions this script does NOT enforce](#preconditions-this-script-does-not-enforce)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Creates **one annotated tag** named `<PREFIX>-<version>`, where `<PREFIX>` comes **only** from
`scripts/release_prefix.sh` — no prefix literal lives in this file.

That decoupling is the whole point: the same invocation is run in the main repo and in **every owned submodule**, so
one release shares one prefix (§11.4.151) and is greppable across every repo:

```bash
git tag -l "$(scripts/release_prefix.sh)-*"
```

Run it when: you want the tag and nothing else. It does **no** commit, **no** push, **no** platform release, **no**
changelog handover. For the full release use `scripts/release.sh`; to publish an existing tag use
`scripts/release_publish_gitea.sh` or `scripts/release.sh --publish-only`.

## Prerequisites

- `bash`, `git`, and a git repository (the tag is created in whatever repository you run it from).
- `scripts/release_prefix.sh` must be executable and resolvable **next to this script** — it is invoked as
  `"$here/release_prefix.sh"`, never from the caller's `PATH`.
- `HELIX_RELEASE_PREFIX` or a project-root `.env` (parsed, never sourced) is what usually supplies the prefix;
  without them `release_prefix.sh` falls back to the snake_case of the project-root directory name.
- Permissions: write access to the repository's refs (to create the tag).

### Preconditions this script does NOT enforce

Two §-level preconditions are **the caller's or CI's responsibility**, before this script runs:

- §11.4.40 — the full-suite retest is **GREEN**.
- §11.4.113 — the branch is **merged onto the latest `main`**.

The script itself only does naming, the reviewed-digest seam (with its clean-tree check) and `git tag`. Its header states this explicitly, which matters: a `0` from this
script means "a tag exists", never "the release was validated".

## Usage examples

```bash
# Create the tag for a version that already holds its preconditions
bash scripts/release_tag.sh 1.0.0-dev-0.0.1

# What it prints (the tag plus the fan-out hint), then verify
git tag -l "$(bash scripts/release_prefix.sh)-1.0.0-dev-0.0.1"

# Fan out to every upstream — `origin` pushes to all of them (§2.1)
git push origin "$(bash scripts/release_prefix.sh)-1.0.0-dev-0.0.1"
```

What you should see on success:

```text
created tag: <prefix>-1.0.0-dev-0.0.1
fan-out (§2.1): git push origin "<prefix>-1.0.0-dev-0.0.1"   # origin pushes to every upstream
```

Note the second line is a **printed instruction**, not an action — this script never pushes.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Tag created |
| `1` | No `<version>` argument — the `${1:?…}` expansion fires before any git command; or, where the seam applies, the working tree differs from HEAD, the seam refused or is missing, or HEAD or the tree changed while the seam ran (no tag created) |
| other non-zero | `git tag` failed (`set -euo pipefail`, so a failing git propagates its status) |

Verified behaviour with no argument (nothing is tagged, because the expansion fails on line 11 before `git tag`):

```text
$ bash scripts/release_tag.sh
scripts/release_tag.sh: line 11: 1: usage: release_tag.sh <version>   e.g. 1.0.0-dev-0.0.1
$ echo $?
1
```

## Edge cases

- **No argument.** Exits `1` with the usage text above. Nothing is created.
- **A tag that already exists.** `git tag -a` fails; with `set -e` the script exits non-zero. There is no
  "force" and no overwrite — a re-run of the same version does not silently move the tag.
- **`release_prefix.sh` missing or non-executable** → the command substitution fails and, under `set -e`, the script
  exits non-zero before tagging.
- **Inherited git environment.** The script first unsets the repository-locating git variables (`GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, …). This prevents a caller's environment from making
  `git tag` operate on a *different* repository than the one you think you are tagging. The variable list is
  `CL_GIT_SCRUB_VARS` from `scripts/lib/constitution_layout.sh` and is checked by
  `scripts/validation/git_env_class_census.py`.
- **Run from a submodule vs the main repo.** Same command, same prefix — the prefix is resolved independently, so a
  release keeps one prefix across the whole tree.
- **The prefix is whatever `release_prefix.sh` says.** In a worktree whose directory name is not a project name, the
  fallback produces a directory-derived prefix — see `docs/scripts/release_prefix.md` before assuming a tag name.

- **Reviewed-digest seam (since 2026-12-09, §11.4.305 fourth structural round, review finding R3-6).** In the
  repository this script lives in, and in any repository holding a digest pack
  (`scripts/gates/covenant_reviewed_digests.tsv`) or the propagation engine, the script runs
  `scripts/release/lib/require_independent_digests.sh` before `git tag` (since the structural replacement of R5-2, the
  copy of that seam in the checked commit, on an export of that commit; see the next bullet); a refusal or a missing
  seam exits `1` with no tag. A consumer repository with neither prints "not applicable" and tags as before. This is
  the same decision as the binding seam of `release_all.sh` (step 5, on the release commit). Tested by `tests/release/test_release_tag_digest_seam.sh`
  (T1 seam passes; T2 seam missing; T3 seam refuses; T4 consumer, not applicable; T5 consumer with a pack and no seam;
  mutants M1, the canonical condition replaced by `true`, and M2, the refusal ignored, both killed). RED: the same
  test against the round-3 script, 0 pass, 7 fail (`docs/qa/anchor_305_round4_2026-12-09/red_release_tag_seam_round3.txt`).
- **Checked text = tagged text, by export (since 2026-12-09, structural replacement of the round-5 review finding
  R5-2).** The fifth-round design ran the seam on the working tree and relied on `git status` to prove the tree equal
  to HEAD. `git status` does not see a file marked assume-unchanged or skip-worktree, and a replace ref changes what
  every command shows for a commit, so an unreviewed commit could be tagged behind a clean status (the reviewer's
  `bypass.sh`). The script now records the commit id once and hands it to `scripts/release/lib/seam_on_commit.sh`
  (`docs/scripts/seam_on_commit.md`), which decides applicability from that commit's tree, writes that commit's own
  objects (read with `git --no-replace-objects cat-file`, each hash checked) into a temporary directory, and runs that
  commit's seam there under `env -i` with only `PATH`, `TMPDIR`, `HOME` and three fixed git variables. The tag is
  created on the recorded id. The working tree, its index flags, replace refs and the caller's other environment
  variables are never read by the seam. A tree that `git status` shows as dirty is still refused before the seam
  (exit `1`), as a message for the operator only: the guarantee is the export, not that check. Not covered: a
  submodule with no local object store is exported empty (with a `NOTE SUBMODULE-NOT-EXPORTED` line); this script and
  the helper themselves run from the working tree; the programs on `PATH` are trusted. Tested by T9 (the seam moves
  HEAD: the tag names the checked commit), T9a/T9b/T9c (an unreviewed commit hidden by assume-unchanged,
  skip-worktree or a replace ref: refused), T10 (the seam writes the working tree: the tag names reviewed text), T12
  (a pack hidden in the working tree: applicability read from the commit), T13/T13b (the engine variables
  `COVENANT_PROPAGATION_EXCLUSIONS` and `COVENANT_PROPAGATION_CARRIERS` set by the caller have no effect), and mutants
  M1, M1b and M2 to M7, each killed (24 pass, 0 fail). The previous HEAD re-check after the seam is gone: the seam no longer reads HEAD or the tree, and
  the tag names the recorded id.
- **Committed links and the helper's notes (since 2026-12-09, round-1 review of the structural replacement, findings
  F1 and F2).** A committed symbolic link whose target leaves the export is written into it as a regular file holding
  the link text, and the seam refuses a review file, digest pack, `Constitution.md` or carrier that is a link or lies
  below one, so a review file committed as a link into a host file or a git-ignored working-tree file no longer lets
  this script tag a commit that does not hold the checked bytes. Every `seam_on_commit: NOTE` line (a submodule not
  exported, a link neutralised) is printed to standard error; the helper's other output is printed only when it
  refuses or cannot run. Tested by T14 (an object of the checked commit does not hash to its id: "could not run", no
  tag; the round-1 reviewer's mutant RT, `0|2)`, is killed by it), T15 (both NOTE lines reach the operator; mutant M8,
  the forwarding removed, is killed by it), and end to end by
  `scripts/gates/covenant_reviewed_digests_mutation_test.sh` E2 and E3 (a committed review link to a host file or to
  an ignored file holding the correct bytes: refused).

## Internal behaviour

1. Unset the inherited repository-locating `GIT_*` variables (`git-env-hermetic`).
2. `set -euo pipefail`.
3. Resolve `here` to this script's directory.
4. Read `version` from `$1` — error out (`1`) when absent.
5. `prefix="$("$here/release_prefix.sh")"` — the only source of the prefix.
6. `tag="${prefix}-${version}"`.
7. `cd` to the top level and record HEAD as the checked commit.
8. The reviewed-digest seam decision (see Edge cases): refuse when `scripts/release/lib/seam_on_commit.sh` is missing;
   probe the checked commit (`3` not applicable, `4` the seam is missing from the commit, `0` applicable); where it
   applies, refuse a tree `git status` shows as dirty, run the helper on the checked commit and refuse unless it
   exits `0`, printing every `NOTE` line of the helper; each refusal exits `1`.
9. `git tag -a "$tag" -m "Release $tag" "$checked"`.
10. Print the created tag and the `git push origin` fan-out hint.

## Related scripts

- `scripts/release_prefix.sh` — supplies `<PREFIX>`; **the** single source. `docs/scripts/release_prefix.md`.
- `scripts/release.sh` — the full release (commit, push, tag, publish, handover). `docs/scripts/release.md`.
- `scripts/release_publish_gitea.sh` — publishes a release for an **existing** tag.
  `docs/scripts/release_publish_gitea.md`.
- `scripts/release/release_all.sh` — the release implementation; it creates the tag through its own phases rather than
  calling this script.
- `docs/guides/update_script.md` — the update path, which is where a local tag is treated as "not pushed".

## Last verified

2026-12-09 (§11.4.305 structural replacement, round 1) — `tests/release/test_release_tag_digest_seam.sh`, 24 pass,
0 fail, run from an archive copy of the vehicle with the network unshared; the export seam was also run live in
throwaway clones of `7714275e` (`docs/qa/anchor_305_structural_r1_2026-12-09/live_repro_release_tag.txt`): the
old script tagged the unreviewed commit behind assume-unchanged, skip-worktree and a replace ref, the new script
refuses all three plus staged and unstaged changes and tags HEAD in the clean case. Those tags exist only in the
throwaway clones; no tag was created in this repository.

2026-12-04 — `bash -n` clean, and the no-argument path executed for real (it exits before any `git tag`, so nothing
was created):

```bash
$ bash -n scripts/release_tag.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/release_tag.sh; echo "RC=$?"
scripts/release_tag.sh: line 11: 1: usage: release_tag.sh <version>   e.g. 1.0.0-dev-0.0.1
RC=1
```

A reader can reproduce both. **No tag was created** in this pass; creating one is a repository mutation.

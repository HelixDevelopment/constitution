#!/usr/bin/env bash
# scripts/release_tag.sh — create the §11.4.151 prefixed release tag.
#   usage: bash scripts/release_tag.sh <version>     # e.g. 1.0.0-dev-0.0.1
# Produces an annotated tag "<PREFIX>-<version>" where <PREFIX> comes ONLY from
# scripts/release_prefix.sh (no prefix literal lives here). The SAME invocation
# is run in the main repo and in EVERY owned submodule so one release shares one
# prefix (§11.4.151) and fans out to every upstream (§2.1, never force-push §11.4.113).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
version="${1:?usage: release_tag.sh <version>   e.g. 1.0.0-dev-0.0.1}"
prefix="$("$here/release_prefix.sh")"          # decoupled resolution
tag="${prefix}-${version}"

# Preconditions enforced by caller/CI BEFORE this runs: §11.4.40 full-suite GREEN
# + §11.4.113 merged onto latest main. This script does naming, the reviewed-digest seam below, and tag create.
# Reviewed-digest seam (§11.4.305 gate paragraph, §11.4.240): the same decision as step 4/8 VALIDATE of
# scripts/release/release_all.sh (round-3 review of the §11.4.305 third structural round, finding R3-6). In the
# repository this script lives in, and wherever a digest pack or the propagation engine exists, the seam runs and a
# refusal or a missing seam stops before the tag; only a consumer root with neither prints "not applicable".
# Tested by tests/release/test_release_tag_digest_seam.sh.
# The tag names a COMMIT, so the seam checks that commit and nothing else (structural replacement of the round-5
# review finding R5-2): the commit id is recorded once, scripts/release/lib/seam_on_commit.sh decides applicability
# from that commit's tree, writes that commit's hash-checked content into a temporary directory and runs that
# commit's seam there with a cleared environment, and the tag is created on the recorded id. The working tree, its
# index flags (assume-unchanged, skip-worktree), replace refs and the caller's environment are never read by the seam.
# A committed symbolic link whose target leaves the export is written into it as a regular file holding the link text,
# so no path the seam reads leads outside the commit, and the seam refuses (BLIND) a review file, digest pack,
# Constitution.md or carrier that is a symbolic link or lies below one (round-1 review of the structural replacement,
# finding F1). Every "seam_on_commit: NOTE" line (a submodule not exported, a link neutralised) is shown to the
# operator (finding F2); the helper's other output is shown only when it refuses or cannot run.
# A working tree that differs from HEAD in a way `git status` shows is still refused before the seam, as a message for
# the operator only; the guarantee is the export, not that check.
canon="$(cd -P "$here/.." && pwd)"
proot="$(git rev-parse --show-toplevel)"; proot="$(cd -P "$proot" && pwd)"
helper="$here/release/lib/seam_on_commit.sh"
cd "$proot"
checked="$(git rev-parse --verify HEAD^{commit})"
[ -f "$helper" ] || {
  printf 'independent-review digests: FAILED (scripts/release/lib/seam_on_commit.sh missing beside this script; no tag created)\n' >&2
  exit 1; }
prc=0; pout="$(bash "$helper" --probe --repo "$proot" --commit "$checked" --canon "$canon" 2>&1)" || prc=$?
case "$prc" in
  3) printf 'independent-review digests: not applicable (a consumer commit with no digest pack and no propagation engine)\n' ;;
  4) printf 'independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing from the checked commit %s; no tag created)\n' "$checked" >&2
     exit 1 ;;
  0) if [ -n "$(git status --porcelain --untracked-files=all)" ]; then
       printf 'independent-review digests: FAILED (the working tree differs from HEAD; commit or remove the changes; no tag created)\n' >&2
       exit 1
     fi
     src=0; sout="$(bash "$helper" --repo "$proot" --commit "$checked" --canon "$canon" 2>&1)" || src=$?
     printf '%s\n' "$sout" | grep -E '^seam_on_commit: NOTE ' >&2 || true
     [ "$src" -eq 0 ] || printf '%s\n' "$sout" | grep -vE '^seam_on_commit: NOTE ' | tail -n 12 | sed 's/^/      /' >&2 || true
     case "$src" in
       0) printf 'independent-review digests: ok (the seam passed on an export of %s)\n' "$checked" ;;
       1) printf 'independent-review digests: FAILED (the seam refused on an export of %s; no tag created)\n' "$checked" >&2
          exit 1 ;;
       *) printf 'independent-review digests: FAILED (the seam could not run on an export of %s, exit %s; no tag created)\n' "$checked" "$src" >&2
          exit 1 ;;
     esac ;;
  *) printf '%s\n' "$pout" | tail -n 4 | sed 's/^/      /' >&2
     printf 'independent-review digests: FAILED (could not read the checked commit %s, exit %s; no tag created)\n' "$checked" "$prc" >&2
     exit 1 ;;
esac
git tag -a "$tag" -m "Release $tag" "$checked"
printf 'created tag: %s\n' "$tag"
printf 'fan-out (§2.1): git push origin "%s"   # origin pushes to every upstream\n' "$tag"

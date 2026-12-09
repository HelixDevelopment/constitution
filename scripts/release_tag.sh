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
# The seam reads the WORKING TREE and the tag names a COMMIT, so the two must be the same text (round-4 review of the
# §11.4.305 fourth structural round, finding R4-2): where the seam runs, a working tree that differs from HEAD in any
# way (staged, unstaged or untracked) is refused before the seam, the checked commit is recorded, HEAD and the tree
# are checked again after the seam, and the tag is created on exactly the checked commit.
canon="$(cd -P "$here/.." && pwd)"
proot="$(git rev-parse --show-toplevel)"; proot="$(cd -P "$proot" && pwd)"
seam="$proot/scripts/release/lib/require_independent_digests.sh"
cd "$proot"
checked="$(git rev-parse --verify HEAD^{commit})"
if [ "$proot" != "$canon" ] && [ ! -e "$proot/scripts/gates/covenant_reviewed_digests.tsv" ] \
    && [ ! -e "$proot/scripts/gates/lib/covenant_propagation_engine.sh" ]; then
  printf 'independent-review digests: not applicable (a consumer root with no digest pack and no propagation engine)\n'
elif [ -x "$seam" ]; then
  if [ -n "$(git status --porcelain --untracked-files=all)" ]; then
    printf 'independent-review digests: FAILED (the working tree differs from HEAD, so the checked text would not be the tagged text; commit or remove the changes; no tag created)\n' >&2
    exit 1
  fi
  bash "$seam" --root "$proot" >/dev/null 2>&1 \
    || { printf 'independent-review digests: FAILED (the seam refused; no tag created)\n' >&2; exit 1; }
  if [ "$(git rev-parse HEAD)" != "$checked" ] || [ -n "$(git status --porcelain --untracked-files=all)" ]; then
    printf 'independent-review digests: FAILED (HEAD or the working tree changed while the seam ran; no tag created)\n' >&2
    exit 1
  fi
  printf 'independent-review digests: ok\n'
else
  printf 'independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing or not executable; no tag created)\n' >&2
  exit 1
fi
git tag -a "$tag" -m "Release $tag" "$checked"
printf 'created tag: %s\n' "$tag"
printf 'fan-out (§2.1): git push origin "%s"   # origin pushes to every upstream\n' "$tag"

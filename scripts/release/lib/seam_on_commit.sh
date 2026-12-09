#!/usr/bin/env bash
# seam_on_commit.sh — run the reviewed-digest release seam on an EXPORT of one commit, never on a working tree.
#
# Why (§11.4.305 gate paragraph; structural replacement of the round-5 review finding R5-2): a tag names a COMMIT.
# A seam that reads a working tree reads whatever the working tree holds, and every guard that tries to prove the
# working tree equals the commit (`git status`, `git diff`) has blind spots: index flags (assume-unchanged,
# skip-worktree), replace refs, `submodule.<name>.ignore`, checkout filters. Measured in the round-5 review: with
# `git update-index --assume-unchanged` or `--skip-worktree` on the reverted file, `git status` is empty, the seam
# passes on the reviewed text and the tag lands on the commit that carries the unreviewed text. This helper removes
# the working tree from the question: it writes the commit's own content (every object hash-checked by
# commit_export.py, replace refs off) into a fresh temporary directory, gives it an index built from the same
# hash-checked walk (the engine's `git ls-files --error-unmatch` needs one), and runs THAT commit's seam on it, with
# a cleared environment. The caller then tags the same commit id.
#
# Usage: seam_on_commit.sh [--probe] --repo <top-level> --commit <full object id> --canon <canonical root>
#   --repo    the repository the tag is created in (its top level)
#   --commit  the full object id of the commit to check and tag (40 or 64 hexadecimal digits)
#   --canon   the canonical repository root (the repository the calling release script lives in)
#   --probe   decide applicability only (exit 0, 3 or 4); export nothing, run nothing
# Applicability is decided from the COMMIT, never from the working tree: the seam is required when --repo is
# --canon, or when the commit holds scripts/gates/covenant_reviewed_digests.tsv or
# scripts/gates/lib/covenant_propagation_engine.sh; the seam must then be a regular file at
# scripts/release/lib/require_independent_digests.sh in the commit.
# Exit: 0 the seam passed on the export; 1 the seam refused (any non-zero seam status); 2 could not run (bad
# arguments, an object missing or not hashing to its id, not enough free space, the index could not be built);
# 3 not applicable (a consumer commit with neither a digest pack nor the engine); 4 the seam is not a regular file in
# the commit. A digest-pack or engine path below a committed symbolic link is exit 2 (applicability cannot be decided
# from the commit), never 3. The seam's own output passes through. Submodules whose objects are not stored locally are
# exported as empty directories (as in a clone made without --recursive) and listed on standard error as
# "seam_on_commit: NOTE SUBMODULE-NOT-EXPORTED <path> <oid>". A committed symbolic link whose target leaves the export
# is written as a regular file holding the link text (commit_export.py, contain_links) and listed as
# "seam_on_commit: NOTE SYMLINK-NEUTRALISED <path>"; callers forward every NOTE line to the operator.
# Documentation: docs/scripts/seam_on_commit.md. Tests: tests/release/test_seam_on_commit.sh.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
LC_ALL=C; export LC_ALL
here="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
PROBE=0 REPO="" COMMIT="" CANON=""
while [ $# -gt 0 ]; do
    case "$1" in
        --probe) PROBE=1; shift ;;
        --repo|--commit|--canon)
            [ $# -ge 2 ] || { echo "seam_on_commit: $1 needs a value" >&2; exit 2; }
            case "$1" in --repo) REPO="$2" ;; --commit) COMMIT="$2" ;; --canon) CANON="$2" ;; esac
            shift 2 ;;
        *) echo "seam_on_commit: unknown argument: $1" >&2; exit 2 ;;
    esac
done
[ -n "$REPO" ] && [ -n "$COMMIT" ] && [ -n "$CANON" ] \
    || { echo "seam_on_commit: --repo, --commit and --canon are required" >&2; exit 2; }
[[ $COMMIT =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || { echo "seam_on_commit: --commit is not a full object id: $COMMIT" >&2; exit 2; }
repo_p="$(cd -P "$REPO" 2>/dev/null && pwd)" || { echo "seam_on_commit: --repo is not a directory: $REPO" >&2; exit 2; }
canon_p="$(cd -P "$CANON" 2>/dev/null && pwd)" || { echo "seam_on_commit: --canon is not a directory: $CANON" >&2; exit 2; }
EXPORT_PY="$here/commit_export.py"
[ -f "$EXPORT_PY" ] || { echo "seam_on_commit: commit_export.py missing beside this script" >&2; exit 2; }
SEAM_REL=scripts/release/lib/require_independent_digests.sh
PACK_REL=scripts/gates/covenant_reviewed_digests.tsv
ENGINE_REL=scripts/gates/lib/covenant_propagation_engine.sh

probe="$(python3 -I "$EXPORT_PY" probe --repo "$repo_p" --commit "$COMMIT" \
    --path "$PACK_REL" --path "$ENGINE_REL" --path "$SEAM_REL")" \
    || { echo "seam_on_commit: cannot read commit $COMMIT in $repo_p" >&2; exit 2; }
kind() { awk -v p="$1" '$2 == p { print $1 }' <<<"$probe"; }
# a pack or engine path below a committed symlink: the commit cannot say whether it exists, so applicability is not
# decidable; refuse, never "not applicable" (round-1 review of the structural replacement, finding F4)
for _p in "$PACK_REL" "$ENGINE_REL"; do
    if [ "$(kind "$_p")" = symlink-parent ]; then
        echo "seam_on_commit: $_p lies below a committed symbolic link in commit $COMMIT; applicability cannot be decided from the commit (make the directory a real directory)" >&2
        exit 2
    fi
done
if [ "$repo_p" != "$canon_p" ] && [ "$(kind "$PACK_REL")" = absent ] && [ "$(kind "$ENGINE_REL")" = absent ]; then
    echo "seam_on_commit: not applicable (commit $COMMIT holds neither a digest pack nor the propagation engine)"
    exit 3
fi
if [ "$(kind "$SEAM_REL")" != blob ]; then
    echo "seam_on_commit: $SEAM_REL is not a regular file in commit $COMMIT ($(kind "$SEAM_REL"))" >&2
    exit 4
fi
[ "$PROBE" -eq 1 ] && exit 0

base="$(mktemp -d "${TMPDIR:-/tmp}/seam_on_commit.XXXXXX")" || { echo "seam_on_commit: cannot create a temporary directory" >&2; exit 2; }
trap 'rm -rf -- "${base:?}"' EXIT
# §12.9: refuse before writing when the receiving volume cannot hold the committed blobs plus 512 MiB
need="$(git -C "$repo_p" --no-replace-objects ls-tree -r -l --full-tree "$COMMIT" 2>/dev/null \
    | awk '$2 == "blob" { s += $4 } END { printf "%d", s + 536870912 }')"
avail="$(df -Pk -- "$base" 2>/dev/null | awk 'NR == 2 { printf "%d", $4 * 1024 }')"
[ -n "$need" ] && [ -n "$avail" ] && [ "$avail" -ge "$need" ] \
    || { echo "seam_on_commit: not enough free space under ${TMPDIR:-/tmp} (need ${need:-?} bytes, have ${avail:-?})" >&2; exit 2; }
mkdir "$base/tree" || exit 2
out="$(python3 -I "$EXPORT_PY" export --repo "$repo_p" --commit "$COMMIT" --dest "$base/tree" \
    --index-info "$base/index-info")" || { echo "seam_on_commit: cannot export commit $COMMIT" >&2; exit 2; }
printf '%s\n' "$out" | awk '$1 == "SUBMODULE-NOT-EXPORTED" || $1 == "SYMLINK-NEUTRALISED" { print "seam_on_commit: NOTE " $0 }' >&2
# the engine checks review files with `git ls-files --error-unmatch`: give the export an index of exactly the
# hash-checked paths, in a git directory outside the export (no hooks, no global or system configuration)
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git init -q --template= --separate-git-dir="$base/gitdir" "$base/tree" \
    >/dev/null 2>&1 || { echo "seam_on_commit: cannot create the export's git directory" >&2; exit 2; }
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$base/tree" update-index -z --index-info <"$base/index-info" \
    || { echo "seam_on_commit: cannot build the export's index" >&2; exit 2; }
# the committed seam, on the export, with a cleared environment: no caller variable (for example the engine's
# COVENANT_PROPAGATION_EXCLUSIONS or COVENANT_PROPAGATION_CARRIERS files, or CONSUMER_ROOT) can change what it reads.
# PATH and HOME are passed through unchanged (HOME is never set or emptied here, §11.4.287(C)(2)).
seam_env=(PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null)
[ -n "${HOME:-}" ] && seam_env+=(HOME="$HOME")
( cd "$base/tree" && exec env -i "${seam_env[@]}" bash "$base/tree/$SEAM_REL" --root "$base/tree" )
rc=$?
if [ "$rc" -eq 0 ]; then
    echo "seam_on_commit: the seam passed on an export of commit $COMMIT"
    exit 0
fi
echo "seam_on_commit: the seam refused (exit $rc) on an export of commit $COMMIT" >&2
exit 1

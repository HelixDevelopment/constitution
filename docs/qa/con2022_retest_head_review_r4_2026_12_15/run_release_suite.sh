#!/usr/bin/env bash
# run_release_suite.sh WORKTREE LABEL OUTDIR [overlay-path ...]
# Builds a scratch copy of WORKTREE's HEAD (git archive), overlays the given working-tree paths (uncommitted
# edits), runs tests/release/test_release_all.sh in it under `nice -n 10 bwrap --unshare-net env -i`, and writes
# OUTDIR/LABEL.log plus a one-line summary. The scratch copy is removed afterwards (guarded path).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
wt="${1:?worktree}"; label="${2:?label}"; outdir="${3:?outdir}"; shift 3
mkdir -p "$outdir"
S="$(mktemp -d "${SCRATCH_BASE:?set SCRATCH_BASE to a scratch directory}/s1fix.XXXXXX")" || exit 2
mkdir "$S/tree" "$S/tmp"
git -C "$wt" archive HEAD | tar -x -C "$S/tree" || exit 2
for p in "$@"; do cp "$wt/$p" "$S/tree/$p" || exit 2; done
head_sha="$(git -C "$wt" rev-parse HEAD)"
start="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
( cd "$S/tree" && nice -n 10 bwrap --dev-bind / / --unshare-net \
    env -i PATH=/usr/bin:/bin TMPDIR="$S/tmp" LANG=C.UTF-8 \
    bash tests/release/test_release_all.sh ) >"$outdir/$label.log" 2>&1
rc=$?
end="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
sum="$(sha256sum "$outdir/$label.log" | cut -c1-64)"
tot="$(grep -E '^total: ' "$outdir/$label.log" | tail -1)"
leftover="$(find "$S/tmp" -mindepth 1 -maxdepth 1 | wc -l)"
printf '%s rc=%s head=%s overlay=[%s] start=%s end=%s %s log_sha256=%s tmp_leftovers=%s\n' \
    "$label" "$rc" "$head_sha" "$*" "$start" "$end" "$tot" "$sum" "$leftover" | tee -a "$outdir/runs.txt"
rm -rf "${S:?}/tree" "${S:?}/tmp"; rmdir "${S:?}"

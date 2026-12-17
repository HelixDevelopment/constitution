#!/usr/bin/env bash
# probe_record_preconditions.sh ENGINE OUTFILE
# Live probe (review r4 F5): what --record-retest-evidence does before it reaches its own block, in four
# throw-away repositories: no tag and no config; a prefix with no matching tag; a tag but no release target;
# a tag and a supported remote (record mode then reads the log). Writes a transcript to OUTFILE.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
eng="${1:?engine}"; out="${2:?outfile}"
P="$(mktemp -d "${SCRATCH_BASE:?set SCRATCH_BASE to a scratch directory}/s1probe.XXXXXX")" || exit 2
printf 'x\n' >"$P/log.txt"
gc() { git -c user.name=probe -c user.email=probe@invalid "$@"; }
run() { # LABEL  (cwd = repo)
    local o rc
    o="$(bash scripts/release/release_all.sh --record-retest-evidence "$P/log.txt" 2>&1)"; rc=$?
    printf '%-26s rc=%s last-line: %s\n' "$1" "$rc" "$(printf '%s\n' "$o" | tail -1 | sed "s#$P#<tmp>#g")"
}
{
    printf 'engine sha256: %s\n' "$(sha256sum "$eng" | cut -c1-64)"
    git init -q "$P/a" && cd "$P/a" && mkdir -p scripts/release && cp "$eng" scripts/release/ \
        && git add -A && gc commit -q -m e && run no-tag-no-config
    git init -q "$P/b" && cd "$P/b" && mkdir -p scripts/release config && cp "$eng" scripts/release/ \
        && printf 'TAG_PREFIX=probe-v\n' >config/release.conf && git add -A && gc commit -q -m e && run prefix-no-matching-tag
    git init -q "$P/c" && cd "$P/c" && mkdir -p scripts/release config && cp "$eng" scripts/release/ \
        && printf 'TAG_PREFIX=probe-v\n' >config/release.conf && git add -A && gc commit -q -m e \
        && git tag probe-v1.0.0 && run tag-no-target
    git init -q "$P/d" && cd "$P/d" && mkdir -p scripts/release config && cp "$eng" scripts/release/ \
        && printf 'TAG_PREFIX=probe-v\n' >config/release.conf && git add -A && gc commit -q -m e \
        && git tag probe-v1.0.0 && git remote add github git@github.com:Example/example.git && run tag-and-remote
} >"$out" 2>&1
cd / && rm -rf "${P:?}"
cat "$out"

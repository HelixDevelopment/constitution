#!/usr/bin/env bash
# gitleaks_run_scan.sh — Helix Universal gitleaks — run a REAL secrets scan +
#                         capture REAL findings as sink-side evidence (§11.4.69).
#
# Purpose      : Run `gitleaks detect` against the INVOCATION project
#                (§11.4.177), covering the full git history by default, and
#                write the REAL findings (JSON) plus a Markdown report to a
#                captured-evidence dir. A PASS here cites the real findings
#                count pulled from gitleaks' own report — never "command
#                exited 0" alone (§11.4 / §11.4.5 / §11.4.69).
# Usage        : bash gitleaks_run_scan.sh [project-root] [-- <extra gitleaks args>]
# Inputs (env) : GITLEAKS_CONFIG override path to a .gitleaks.toml
# Outputs      : Evidence dir containing findings.json, GITLEAKS_SCAN_REPORT.md.
# Exit codes   : 0 scan ran, ZERO leaks found ·
#                1 scan ran, ONE OR MORE leaks found (gitleaks' own convention) ·
#                2 gitleaks missing / scan could not run ·
#                3 INCONCLUSIVE: the attribute control needles were not all seen,
#                  git could not read the whole history (for example a really
#                  shallow clone), or a ref points straight at a blob or a tree
#                  (git log never reads those); never a PASS
#                Exit 2 also covers a refused argument: only --log-opts --all (CON-586: every
#                other value selects fewer revisions or changes what is printed, so it is refused)
#                and --redact/--verbose/-v/--no-color/--no-git are accepted.
#                What a PASS means is printed on its line: the history read (git log --all, every ref,
#                merge diffs), the raw commit and annotated-tag objects, or NO HISTORY READ with --no-git.
#                Exit 3 also covers a repository whose own git config sets a key outside the reviewed
#                allow-list (glrs_config_key_ok): the scan is refused, never run on an unreviewed setting.
# Side-effects : Creates the evidence dir. Read-only against the scanned repo.
#                Builds and removes one throwaway needle repository under
#                ${TMPDIR:-/tmp} (glrs_selfcheck.*) before the scan.
# Dependencies : bash, git, gitleaks, ../lib/safe_rm.sh
# Cross-ref    : §11.4.184(I) · §11.4.5 · §11.4.6 · §11.4.69 · §11.4.177
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CON-435: gitleaks detect reads the full history through its own `git log -p`, which follows
# refs/replace/* unless GIT_NO_REPLACE_OBJECTS is set, so a replace ref can hide a secret commit
# or blob. Export it AFTER the scrub above (which clears a caller's value) so the scanner, which
# inherits this environment, reads the stored objects. git honours any value; measured with
# gitleaks 8.30.1 and git 2.53.0 it also wins over core.useReplaceRefs=true in the repository
# config and in GIT_CONFIG_PARAMETERS (tests/security/test_gitleaks_run_scan_replace.sh).
# CON-453: the scanned repository's own .git/info/grafts and .git/shallow also rewrite
# what `git log` walks: a graft can drop the parent of a commit and a shallow entry stops the
# walk there, so the commits behind them (and the secrets in them) are never read. Measured with
# gitleaks 8.30.1 and git 2.53.0: GIT_NO_REPLACE_OBJECTS does not disable grafts. Point both at
# files that hold nothing (after the scrub, which clears a caller's values) so the scan walks the
# stored parents. The graft path is one that cannot exist: any existing graft file, /dev/null
# included, makes git print a deprecation hint on stderr, and gitleaks then stops reading the
# history and reports 0 leaks (measured). A repository that really is shallow (the objects are absent) then makes git
# fail; the pre-flight below turns that into INCONCLUSIVE (exit 3), never a PASS.
# Round 3 of the scanner cluster (class "ambient or repository-local git setting narrows or hides what git log -p
# prints"). Rounds 1 and 2 closed this class key by key (override list) and a deny-list missed members twice
# (log.diffMerges=off hid every merge diff; diff.relative narrowed a subdirectory root). The class is now closed in
# ONE place by construction, with no key list that can lack a member:
#   1. every GIT_* variable of the caller is removed (the repository-locating ones above, and any other: GIT_TRACE,
#      GIT_PAGER, GIT_DIFF_OPTS, GIT_EXTERNAL_DIFF, GIT_NAMESPACE, GIT_CONFIG_*, ...); only the settings this script
#      exports itself remain;
#   2. the user and system config are switched off (GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM = /dev/null, GIT_CONFIG_NOSYSTEM)
#      and XDG_CONFIG_HOME/HOME are not consulted (git reads $XDG_CONFIG_HOME/git/config only when GIT_CONFIG_GLOBAL is
#      unset);
#   3. the scanned repository's OWN config (every scope, includes followed) is read with `git config --list` and the
#      scan is REFUSED (exit 3 INCONCLUSIVE, key NAMES printed, never values) when any key is outside the reviewed
#      allow-list of glrs_config_key_ok below. A scan that is refused is honest; a scan that trusted an unreviewed key
#      is not. The alternative (scanning a config-free mirror, as history_secret_scan.sh does) was rejected for this
#      script because it would also drop the scanned working tree's .gitleaksignore and change what the scanner
#      reports on the real repository; the allow-list keeps the real source and refuses instead.
for _ge_c in $(compgen -v GIT_ || true); do unset "${_ge_c}"; done; unset _ge_c
export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null/no-grafts GIT_SHALLOW_FILE=/dev/null
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./gitleaks_lib.sh
. "${SCRIPT_DIR}/gitleaks_lib.sh"

PROJ_ARG=""; EXTRA_ARGS=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        --) shift; while [ "$#" -gt 0 ]; do EXTRA_ARGS+=("$1"); shift; done ;;
        *) if [ -z "${PROJ_ARG}" ]; then PROJ_ARG="$1"; fi; shift ;;
    esac
done
ROOT="$(gl_project_root "${PROJ_ARG}")"
[ -d "${ROOT}" ] || { gl_err "project root not found: ${PROJ_ARG:-$PWD}"; exit 2; }

gl_have_gitleaks || { gl_err "gitleaks not on PATH — run gitleaks_install_check.sh"; exit 2; }

EVID="$(gl_evidence_dir "${ROOT}")"
mkdir -p "${EVID}"
gl_log "project root : ${ROOT}"
gl_log "evidence dir : ${EVID}"

# CON-589: ONE configuration for the self-check and the real run. gitleaks itself reads
# GITLEAKS_CONFIG and GITLEAKS_CONFIG_TOML from its environment when no --config is given, so an
# inherited value silently changed the rules of any call made without --config. The configuration is
# resolved here once, passed to EVERY gitleaks call as an explicit --config (or none), and both
# variables are removed from the environment the scanner inherits. A GITLEAKS_CONFIG that names a
# file which does not exist is refused (exit 2), never ignored: the old code skipped it and let gitleaks
# fall back to its own idea of the configuration.
CFG_ARGS=()
if [ -n "${GITLEAKS_CONFIG:-}" ]; then
    if [ -f "${GITLEAKS_CONFIG}" ] && [ -r "${GITLEAKS_CONFIG}" ]; then
        CFG_ARGS=(--config "${GITLEAKS_CONFIG}")
        gl_log "using config: ${GITLEAKS_CONFIG}"
    else
        gl_err "GITLEAKS_CONFIG names a file that is not a readable file: ${GITLEAKS_CONFIG}"; exit 2
    fi
elif [ -f "${ROOT}/.gitleaks.toml" ]; then
    CFG_ARGS=(--config "${ROOT}/.gitleaks.toml")
    gl_log "using project config: ${ROOT}/.gitleaks.toml"
fi
if [ -n "${GITLEAKS_CONFIG_TOML:-}" ]; then gl_log "GITLEAKS_CONFIG_TOML is set and is NOT used (only an explicit config file is)"; fi
# Every other GITLEAKS_* variable is removed as well (class: ambient scanner setting; the two named
# above are the ones gitleaks documents, the rest is UNCONFIRMED and removed for the same reason).
for _glrs_v in $(compgen -v GITLEAKS_ || true); do unset "${_glrs_v}"; done; unset _glrs_v

# CON-453 (CON-438 class): gitleaks detect reads the history through its own
# `git log -p -U0 ...`, and git applies diff attributes to that output. A path marked -diff
# (or `binary`, or a diff driver with binary=true) is shown as "Binary files differ", and a
# diff driver with a textconv shows the converted text; either way gitleaks never sees the
# added lines (measured live with gitleaks 8.30.1 and git 2.53.0: exit 0, 0 leaks). The
# attribute can come from the scanned history itself (a committed .gitattributes), from
# .git/info/attributes, from attr.tree, or from the caller (core.attributesFile at any config
# level, the default $XDG_CONFIG_HOME/git/attributes, GIT_CONFIG_PARAMETERS/COUNT,
# GIT_ATTR_SOURCE). No environment setting reaches all of these, so the fix works on the
# effect: --text makes git print every change as text whatever the attributes say, and
# --no-textconv turns every textconv off. -m (also forced) prints the diff of a merge against
# each parent, so a secret that exists only in a merge commit (an "evil merge") is read too;
# without it `git log -p` prints no diff for merges at all. They are appended LAST to the log options, so a
# caller value cannot undo them (git: the last of --text/--textconv wins). Without a caller
# --log-opts the value starts with gitleaks 8.30.1's own default (measured from its argv:
# `--full-history --all --diff-filter=tuxdb`), because --log-opts replaces that default.
GLRS_TEXT_OPTS="-m --text --no-textconv --no-color --no-ext-diff"
GLRS_DEFAULT_LOG_OPTS="--full-history --all --diff-filter=tuxdb"
# CON-586 (round 2, F1): what the caller may change. The log options decide which commits are read and
# what is printed for them. EVERY value other than the default selection `--all` reads LESS than the default
# (a branch name, a range, --branches, --tags, --remotes, --full-history alone (HEAD only), --branches=GLOB,
# --glob=GLOB, a bare `--`, ...) or prints less (--no-patch, --first-parent, --max-count, --diff-filter, ...),
# and a clean result about fewer commits is not a clean result about the history. So the only value accepted is
# `--all`, and it is replaced by the full default (gitleaks 8.30.1's own default plus the forced options). A
# narrowed scan, if ever needed, must end in a verdict that is not PASS; this script has none.
glrs_check_logopts() { # VALUE -> 0 acceptable, 1 refused
    [ "$1" = "--all" ]
}
glrs_check_extra() { # ARG -> 0 acceptable, 1 refused
    case "$1" in
        --redact|--redact=*|-v|--verbose|--no-color|--no-git) return 0 ;;
    esac
    return 1
}
SCAN_ARGS=(); _glrs_lo=0; _glrs_i=0; GLRS_NOGIT=0
while [ "${_glrs_i}" -lt "${#EXTRA_ARGS[@]}" ]; do
    _glrs_a="${EXTRA_ARGS[${_glrs_i}]}"
    case "${_glrs_a}" in
        --log-opts=*)
            glrs_check_logopts "${_glrs_a#--log-opts=}" || { gl_err "refused --log-opts value: only --all is accepted, every other value reads less than the full history or prints less of it"; exit 2; }
            _glrs_lo=1 ;;
        --log-opts)
            if [ $((_glrs_i + 1)) -lt "${#EXTRA_ARGS[@]}" ]; then
                _glrs_i=$((_glrs_i + 1))
                glrs_check_logopts "${EXTRA_ARGS[${_glrs_i}]}" || { gl_err "refused --log-opts value: only --all is accepted, every other value reads less than the full history or prints less of it"; exit 2; }
                _glrs_lo=1
            else
                gl_err "--log-opts needs a value"; exit 2
            fi ;;
        *)
            glrs_check_extra "${_glrs_a}" || { gl_err "refused scanner argument: ${_glrs_a} (accepted: --log-opts, --redact, --verbose, -v, --no-color, --no-git)"; exit 2; }
            case "${_glrs_a}" in --no-git) GLRS_NOGIT=1 ;; esac
            SCAN_ARGS+=("${_glrs_a}") ;;
    esac
    _glrs_i=$((_glrs_i + 1))
done
SCAN_ARGS+=(--log-opts "${GLRS_DEFAULT_LOG_OPTS} ${GLRS_TEXT_OPTS}")
unset _glrs_a _glrs_i _glrs_lo

# Round 3 (class "repository config hides or narrows git log -p"): the allow-list. A repository-local config key
# (any scope: .git/config, config.worktree, files reached through include.path, includeIf) that is NOT in this list
# makes the scan INCONCLUSIVE (exit 3). A key is listed only when it cannot change what `git log -p` reads or prints:
#   - exact core keys written by `git init`/`git clone` (core.repositoryformatversion, filemode, bare, logallrefupdates,
#     ignorecase, symlinks, precomposeunicode) and extensions.worktreeconfig / extensions.objectformat;
#   - the sections user, remote, branch, submodule, gc, pack, receive, uploadpack, http, credential, lfs, init, pull,
#     push, fetch, commit, rebase, rerere, stash, status, alias, advice, help, tag, protocol, safe, maintenance,
#     sendemail, gpg, filter: they configure identity, transport, storage and porcelain, not the log output;
#   - color.*: colour is switched off for the run by the forced --no-color (tests H1-H2 prove it);
#   - diff.<driver>.textconv|cachetextconv|binary|command|xfuncname|wordregex: a per-driver setting, neutralised by the forced
#     --text --no-textconv --no-ext-diff (tests F-attribute needles and H14).
# Everything else is refused, notably log.*, format.*, i18n.*, notes.*, merge.*, every other core.* and every other
# diff.* key (diff.relative, diff.noprefix, diff.srcPrefix, diff.renames, diff.orderFile, ...), and any key that is not
# known at all. glrs_config_key_ok KEY(lower-case) -> 0 allowed, 1 refused.
glrs_config_key_ok() {
    case "$1" in
        core.repositoryformatversion|core.filemode|core.bare|core.logallrefupdates|core.ignorecase|core.symlinks|core.precomposeunicode) return 0 ;;
        extensions.worktreeconfig|extensions.objectformat) return 0 ;;
        user.*|remote.*|branch.*|submodule.*|gc.*|pack.*|receive.*|uploadpack.*|http.*|credential.*|lfs.*|init.*|pull.*|push.*|fetch.*) return 0 ;;
        commit.*|rebase.*|rerere.*|stash.*|status.*|alias.*|advice.*|help.*|tag.*|protocol.*|safe.*|maintenance.*|sendemail.*|gpg.*|filter.*) return 0 ;;
        color.*) return 0 ;;
        diff.*.textconv|diff.*.cachetextconv|diff.*.binary|diff.*.command|diff.*.xfuncname|diff.*.wordregex) return 0 ;;
    esac
    return 1
}
# glrs_check_repo_config ROOT EVIDDIR -> 0 every key allowed, 3 refused (key names in EVIDDIR/repo_config_refused.txt), 2 config unreadable
glrs_check_repo_config() {
    local root=$1 evid=$2 rec key bad=0
    : >"${evid}/repo_config_refused.txt"
    git -C "${root}" config --list --includes -z >"${evid}/repo_config.lst" 2>"${evid}/repo_config.err" || return 2
    [ ! -s "${evid}/repo_config.err" ] || return 2
    while IFS= read -r -d '' rec; do
        key="${rec%%$'\n'*}"; key="${key,,}"
        glrs_config_key_ok "${key}" || { printf '%s\n' "${key}" >>"${evid}/repo_config_refused.txt"; bad=$((bad + 1)); }
    done <"${evid}/repo_config.lst"
    rm -f -- "${evid:?}/repo_config.lst"
    [ "${bad}" = 0 ] || return 3
    return 0
}
if [ "${GLRS_NOGIT}" = 0 ]; then
    _glrs_crc=0; glrs_check_repo_config "${ROOT}" "${EVID}" || _glrs_crc=$?
    case "${_glrs_crc}" in
        0) ;;
        3) gl_err "INCONCLUSIVE: the repository's own git config sets $(sort -u "${EVID}/repo_config_refused.txt" | wc -l) key(s) outside the reviewed allow-list that can change what git log prints (first: $(sort -u "${EVID}/repo_config_refused.txt" | head -3 | tr '\n' ' ')); the scan cannot show it read the whole history. Remove or move those keys (git config --unset) or scan a clone made without them; the list of names is in ${EVID}/repo_config_refused.txt"
           echo "INCONCLUSIVE: gitleaks scan not run (repository git config outside the reviewed allow-list)"; exit 3 ;;
        *) gl_err "INCONCLUSIVE: the repository's git config could not be read (see ${EVID}/repo_config.err)"
           echo "INCONCLUSIVE: gitleaks scan not run (repository git config unreadable)"; exit 3 ;;
    esac
    unset _glrs_crc
fi

# Round 2 (F3), round 3 (R2-1, R2-2): commit and annotated-tag objects. `git log -p` prints a commit message but a
# secret in it is not part of any diff, whether gitleaks 8.30.1 scans messages is UNCONFIRMED, a tag message (tag
# objects are never printed by git log) is never in the output at all, and `%B` (round 2) showed the message body only:
# author, committer, extra headers and mergetag headers were not read. So the RAW objects are written to a throwaway
# directory (commit_objects.txt: `git cat-file --batch` of every commit reachable from any ref, headers and message;
# one tag_<oid>.txt per tag object, chains of tags included) and scanned by the SAME gitleaks binary and configuration
# with --no-git, whose rules then see them as plain text. The self-check below plants a token in a commit message, in
# an unknown commit header and in a tag message and requires all three to be found.
# Failure is never silent: git writing anything to stderr, a listed commit that is not a commit, a count that does not
# match, or a tag chain longer than the hard limit (GLRS_TAG_CHAIN_MAX) all return 1 (the caller: INCONCLUSIVE, exit 3).
# glrs_dump_msgs REPO DIR -> 0 or 1 (git could not list or read them completely).
GLRS_TAG_CHAIN_MAX=1000
glrs_dump_msgs() {
    local repo=$1 dir=$2 t o d n
    mkdir -p "${dir}" || return 1
    : >"${dir}/dump.err"
    git -C "${repo}" rev-list --all >"${dir}/revs.lst" 2>>"${dir}/dump.err" || return 1
    n="$(wc -l <"${dir}/revs.lst")"
    git -C "${repo}" cat-file --batch-check='%(objecttype)' <"${dir}/revs.lst" >"${dir}/types.lst" 2>>"${dir}/dump.err" || return 1
    [ "$(wc -l <"${dir}/types.lst")" = "${n}" ] && [ "$(grep -c -x commit "${dir}/types.lst" || true)" = "${n}" ] || return 1
    git -C "${repo}" cat-file --batch <"${dir}/revs.lst" >"${dir}/commit_objects.txt" 2>>"${dir}/dump.err" || return 1
    git -C "${repo}" for-each-ref --format='%(objecttype) %(objectname) %(refname)' >"${dir}/refs.lst" 2>>"${dir}/dump.err" || return 1
    [ ! -s "${dir}/dump.err" ] || return 1
    while read -r t o _; do
        [ "${t}" = tag ] || continue
        d=0
        while [ "${t}" = tag ]; do
            [ "${d}" -lt "${GLRS_TAG_CHAIN_MAX}" ] || return 1
            git -C "${repo}" cat-file -p "${o}" >"${dir}/tag_${o}.txt" 2>/dev/null || return 1
            o="$(sed -n 's/^object //p;/^$/q' "${dir}/tag_${o}.txt" | head -1)"
            [ -n "${o}" ] || return 1
            t="$(git -C "${repo}" cat-file -t "${o}" 2>/dev/null)" || return 1
            d=$((d + 1))
        done
    done <"${dir}/refs.lst"
    rm -f -- "${dir:?}/dump.err" "${dir:?}/refs.lst" "${dir:?}/revs.lst" "${dir:?}/types.lst"
    return 0
}
# glrs_scan_msgs REPO DIR JSON -> 0 clean, 1 found, 2 error, 3 messages could not be read
glrs_scan_msgs() {
    local rc=0
    glrs_dump_msgs "$1" "$2" || return 3
    # `|| rc=$?`: the script runs with errexit on after the main scan (set -e below), and exit 1 means leaks found
    ( cd "$2" && gitleaks detect --no-git --source "$2" --report-format json --report-path "$3" --no-banner \
        ${CFG_ARGS[@]+"${CFG_ARGS[@]}"} ) >"$2.log" 2>&1 || rc=$?
    case "${rc}" in 0|1) return "${rc}" ;; *) return 2 ;; esac
}

# Positive evidence for the options above (§11.4.201(7)(b), §11.4.273): before the real scan,
# the SAME gitleaks binary, in the SAME environment, scans a throwaway repository whose needles
# are hidden by attributes: n.env is marked -diff (found only if --text is honoured), t.env has
# a diff driver whose textconv prints nothing (found only if --no-textconv is honoured), m.env
# exists only in a merge commit (found only if -m is honoured), and c.txt holds plain text
# (must NOT be found). A miss means this scan cannot see what the
# attributes hide, and the run stops as INCONCLUSIVE (exit 3), never PASS. The needle values
# are random per run and never printed.
glrs_attr_selfcheck() {
    local sc rc mrc nn nt nm nc nmc nmt nmh
    [ -f "${SCRIPT_DIR}/../lib/safe_rm.sh" ] || { gl_err "missing ${SCRIPT_DIR}/../lib/safe_rm.sh"; return 2; }
    # shellcheck source=../lib/safe_rm.sh
    . "${SCRIPT_DIR}/../lib/safe_rm.sh" || return 2
    sc="$(mktemp -d "${TMPDIR:-/tmp}/glrs_selfcheck.XXXXXX")" || return 2
    rc=0
    (
        set -e
        export GIT_AUTHOR_NAME=glrs-needle GIT_AUTHOR_EMAIL=needle@invalid GIT_COMMITTER_NAME=glrs-needle GIT_COMMITTER_EMAIL=needle@invalid
        r="${sc}/r"
        tn="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        tt="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        tm="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        tc="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        tg="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        th="$(head -c 4096 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-36)"
        [ "${#tn}" -eq 36 ] && [ "${#tt}" -eq 36 ] && [ "${#tm}" -eq 36 ] && [ "${#tc}" -eq 36 ] && [ "${#tg}" -eq 36 ] && [ "${#th}" -eq 36 ]
        # the token values stay in files of the throwaway directory: the report is matched by value, never by file name
        printf '%s%s' "gh""p_" "${tc}" >"${sc}/tok_msgc"; printf '%s%s' "gh""p_" "${tg}" >"${sc}/tok_tag"; printf '%s%s' "gh""p_" "${th}" >"${sc}/tok_hdr"
        git init -q "${r}"
        git -C "${r}" config diff.glrsneedle.textconv true
        printf 'n.env -diff\nt.env diff=glrsneedle\n' >"${r}/.gitattributes"
        bn="$(printf 'T=%s%s\n' "gh""p_" "${tn}" | git -C "${r}" hash-object -w --stdin)"
        bt="$(printf 'T=%s%s\n' "gh""p_" "${tt}" | git -C "${r}" hash-object -w --stdin)"
        bc="$(printf 'glrs negative control, plain text\n' | git -C "${r}" hash-object -w --stdin)"
        t="$(printf '100644 blob %s\tc.txt\n100644 blob %s\tn.env\n100644 blob %s\tt.env\n' "${bc}" "${bn}" "${bt}" | git -C "${r}" mktree)"
        c="$(git -C "${r}" commit-tree "${t}" -m glrs-needle)"
        e="$(git -C "${r}" mktree </dev/null)"
        c="$(git -C "${r}" commit-tree "${e}" -p "${c}" -m glrs-needle)"
        # merge-only needle: two empty-tree parents, the merge adds m.env, the next commit drops it
        bm="$(printf 'T=%s%s\n' "gh""p_" "${tm}" | git -C "${r}" hash-object -w --stdin)"
        x="$(git -C "${r}" commit-tree "${e}" -m glrs-x)"
        y1="$(printf 'y1\n' | git -C "${r}" hash-object -w --stdin)"
        y2="$(printf 'y2\n' | git -C "${r}" hash-object -w --stdin)"
        y1="$(git -C "${r}" commit-tree "$(printf '100644 blob %s\ty1.txt\n' "${y1}" | git -C "${r}" mktree)" -p "${x}" -m glrs-y1)"
        y2="$(git -C "${r}" commit-tree "$(printf '100644 blob %s\ty2.txt\n' "${y2}" | git -C "${r}" mktree)" -p "${x}" -m glrs-y2)"
        m="$(git -C "${r}" commit-tree "$(printf '100644 blob %s\tm.env\n100644 blob %s\ty1.txt\n100644 blob %s\ty2.txt\n' "${bm}" \
            "$(git -C "${r}" rev-parse "${y1}:y1.txt")" "$(git -C "${r}" rev-parse "${y2}:y2.txt")" | git -C "${r}" mktree)" -p "${y1}" -p "${y2}" -m glrs-merge)"
        m="$(git -C "${r}" commit-tree "$(git -C "${r}" rev-parse "${y1}^{tree}")" -p "${m}" -m glrs-drop)"
        git -C "${r}" update-ref refs/heads/main "${c}"
        git -C "${r}" update-ref refs/heads/merge "${m}"
        # message needles (F3): a token only in a commit message, a token only in an annotated tag message
        git -C "${r}" update-ref refs/heads/msgc "$(git -C "${r}" commit-tree "${e}" -m "$(printf 'T=%s%s' "gh""p_" "${tc}")")"
        printf 'object %s\ntype commit\ntag glrsneedle\ntagger glrs <n@invalid> 946684800 +0000\n\nT=%s%s\n' "${c}" "gh""p_" "${tg}" \
            | git -C "${r}" hash-object -t tag -w --stdin >"${sc}/tagobj"
        git -C "${r}" update-ref refs/tags/glrsneedle "$(cat "${sc}/tagobj")"
        # header needle (R2-2): a token only in an unknown header of a commit object (neither message nor diff)
        git -C "${r}" cat-file commit "$(git -C "${r}" commit-tree "${e}" -m glrs-hdr)" \
            | awk -v t="gh""p_${th}" '{print} /^committer /&&!d{print "glrshdr " t; d=1}' | git -C "${r}" hash-object -t commit -w --stdin >"${sc}/hdrobj"
        git -C "${r}" update-ref refs/heads/hdr "$(cat "${sc}/hdrobj")"
    ) >"${sc}/setup.log" 2>&1 || rc=2
    if [ "${rc}" = 0 ]; then
        ( cd "${sc}/r" && gitleaks detect --source "${sc}/r" --report-format json \
            --report-path "${sc}/needle.json" --no-banner \
            ${CFG_ARGS[@]+"${CFG_ARGS[@]}"} --log-opts "${GLRS_DEFAULT_LOG_OPTS} ${GLRS_TEXT_OPTS}" ) >"${sc}/needle.log" 2>&1
        case "$?" in 0|1) ;; *) rc=2 ;; esac
        nn=0; nt=0; nm=0; nc=0
        if [ -s "${sc}/needle.json" ]; then
            nn="$(grep -c '"File": *"n\.env"' "${sc}/needle.json")"
            nt="$(grep -c '"File": *"t\.env"' "${sc}/needle.json")"
            nm="$(grep -c '"File": *"m\.env"' "${sc}/needle.json")"
            nc="$(grep -c '"File": *"c\.txt"' "${sc}/needle.json")"
        fi
        gl_log "control needles: -diff=${nn} textconv=${nt} merge=${nm} negative=${nc}"
        if [ "${rc}" = 0 ] && { [ "${nn}" -lt 1 ] || [ "${nt}" -lt 1 ] || [ "${nm}" -lt 1 ] || [ "${nc}" -ne 0 ]; }; then
            rc=3
            # F9: when NO needle at all is seen the cause is more likely a configuration without a rule for the
            # needle token shape than hidden content; say so (it still fails safe, never PASS).
            if [ "${nn}" -lt 1 ] && [ "${nt}" -lt 1 ] && [ "${nm}" -lt 1 ]; then
                gl_err "no control needle was seen at all: the configuration in use may have no rule that matches a GitHub token (ghp_...) or may allow-list the needle paths (*.env); that is a rule-coverage cause, not necessarily hidden content"
            fi
        fi
        if [ "${rc}" = 0 ]; then
            mrc=0; glrs_scan_msgs "${sc}/r" "${sc}/msgs" "${sc}/msgs.json" || mrc=$?
            nmc=0; nmt=0; nmh=0
            if [ "${mrc}" = 0 ] || [ "${mrc}" = 1 ]; then
                if [ -s "${sc}/msgs.json" ]; then
                    nmc="$(grep -c -F -- "$(cat "${sc}/tok_msgc")" "${sc}/msgs.json" || true)"
                    nmt="$(grep -c -F -- "$(cat "${sc}/tok_tag")" "${sc}/msgs.json" || true)"
                    nmh="$(grep -c -F -- "$(cat "${sc}/tok_hdr")" "${sc}/msgs.json" || true)"
                fi
            else rc=2; fi
            gl_log "message needles: commit-message=${nmc} commit-header=${nmh} tag-message=${nmt}"
            if [ "${rc}" = 0 ] && { [ "${nmc}" -lt 1 ] || [ "${nmt}" -lt 1 ] || [ "${nmh}" -lt 1 ]; }; then rc=3; fi
        fi
    fi
    safe_rm_rf "${sc:?}" || gl_err "cleanup refused for ${sc}"
    return "${rc}"
}
glrs_attr_selfcheck; _glrs_sc=$?
if [ "${_glrs_sc}" = 3 ]; then
    gl_err "INCONCLUSIVE: the control needles were not all seen (this scan cannot see what git attributes hide, or merge diffs)"
    echo "INCONCLUSIVE: gitleaks scan not trusted (attribute control needles failed)"
    exit 3
elif [ "${_glrs_sc}" != 0 ]; then
    gl_err "the attribute self-check could not run"; exit 2
fi

# Git pre-flight (measured with gitleaks 8.30.1: when its `git log` fails, for example on a
# really shallow clone, gitleaks logs "stderr is not empty", scans 0 commits and exits 0 with
# no leaks, a false PASS). Run the same git log, with the same options and environment, and
# require exit 0 and an empty stderr; otherwise the history cannot be read and the run is
# INCONCLUSIVE. Not done with --no-git (no history is read then).
# CON-585: `git log --all` (and so gitleaks detect) reads COMMITS. A ref that points straight at a
# blob or a tree, a tag of a blob or a tree, or a chain of tags ending at one, is silently skipped, so a
# secret stored that way is never read (measured: 0 leaks, exit 0). Every ref, refs/replace/* included
# (round 2, F2: a replacement COMMIT is reached through --all, but a replacement BLOB or TREE is never
# read, the same shape), must peel to a commit; otherwise the run is INCONCLUSIVE (exit 3), listing the
# ref NAMES. This script is read-only against the repository, so it cannot wrap such objects in a commit;
# history_secret_scan.sh does.
glrs_noncommit_refs() { # prints the names of refs that do not peel to a commit
    local ref
    git -C "${ROOT}" for-each-ref --format='%(refname)' | while IFS= read -r ref; do
        git -C "${ROOT}" rev-parse -q --verify "${ref}^{commit}" >/dev/null 2>&1 || printf '%s\n' "${ref}"
    done
}
_glrs_lopt=""; _glrs_nogit=0; _glrs_i=0
while [ "${_glrs_i}" -lt "${#SCAN_ARGS[@]}" ]; do
    case "${SCAN_ARGS[${_glrs_i}]}" in
        --log-opts=*) _glrs_lopt="${SCAN_ARGS[${_glrs_i}]#--log-opts=}" ;;
        --log-opts) _glrs_i=$((_glrs_i + 1)); _glrs_lopt="${SCAN_ARGS[${_glrs_i}]}" ;;
        --no-git) _glrs_nogit=1 ;;
    esac
    _glrs_i=$((_glrs_i + 1))
done
if [ "${_glrs_nogit}" = 0 ]; then
    _glrs_nc="$(glrs_noncommit_refs; true)"
    if [ -n "${_glrs_nc}" ]; then
        gl_err "INCONCLUSIVE: $(printf '%s\n' "${_glrs_nc}" | wc -l) ref(s) point straight at a blob or a tree, which git log never reads (first: $(printf '%s\n' "${_glrs_nc}" | head -1)); scan them with scripts/security/history_secret_scan.sh, which wraps them in a commit, or remove them"
        printf '%s\n' "${_glrs_nc}" >"${EVID}/noncommit_refs.txt"
        echo "INCONCLUSIVE: gitleaks scan not run (a ref points straight at a blob or a tree)"
        exit 3
    fi
    # gitleaks splits --log-opts on spaces; so does this unquoted expansion.
    # shellcheck disable=SC2086
    git -C "${ROOT}" log -p -U0 ${_glrs_lopt} >/dev/null 2>"${EVID}/git_preflight.err"; _glrs_grc=$?
    if [ "${_glrs_grc}" != 0 ] || [ -s "${EVID}/git_preflight.err" ]; then
        gl_err "INCONCLUSIVE: git could not read the whole history (git log exit ${_glrs_grc}; see ${EVID}/git_preflight.err)"
        _glrs_cd="$(git -C "${ROOT}" rev-parse --git-common-dir 2>/dev/null)"
        case "${_glrs_cd}" in /*) ;; ?*) _glrs_cd="${ROOT}/${_glrs_cd}" ;; esac
        if [ -n "${_glrs_cd}" ] && [ -s "${_glrs_cd}/shallow" ]; then gl_err "the repository is shallow: fetch the full history (git fetch --unshallow) and scan again"; fi
        echo "INCONCLUSIVE: gitleaks scan not run (git could not read the whole history)"
        exit 3
    fi
fi
unset _glrs_lopt _glrs_nogit _glrs_i _glrs_grc _glrs_cd

if [ "${GLRS_NOGIT}" = 1 ]; then
    gl_log "running gitleaks detect --no-git: NO HISTORY IS READ, only the working tree ..."
else
    gl_log "running gitleaks detect over git log --all (every ref, merge diffs) ..."
fi
# The evidence directory is named by the second, so a second run in the same second shares it: a report
# left by the earlier run must never be read as this run's (a scanner that writes none would then PASS).
rm -f -- "${EVID:?}/findings.json"
set +e
( cd "${ROOT}" && gitleaks detect \
    --source "${ROOT}" \
    --report-format json \
    --report-path "${EVID}/findings.json" \
    --no-banner \
    ${CFG_ARGS[@]+"${CFG_ARGS[@]}"} \
    "${SCAN_ARGS[@]}" ) >"${EVID}/gitleaks.log" 2>&1
SCAN_RC=$?
set -e 2>/dev/null || true

# gitleaks' own convention: 0 = no leaks, 1 = leaks found, >1 = scan error.
if [ "${SCAN_RC}" -gt 1 ]; then
    gl_err "gitleaks exited ${SCAN_RC} (scan error) — see ${EVID}/gitleaks.log"
    tail -20 "${EVID}/gitleaks.log" >&2 || true
    exit 2
fi

# The verdict is checked against the report (CON-586 class): a scanner exit code that contradicts the
# report, a missing report or an unparseable one is a scan error, never PASS. jq is required for this.
command -v jq >/dev/null 2>&1 || { gl_err "jq is required to check the scanner report"; exit 2; }
if [ ! -s "${EVID}/findings.json" ]; then
    gl_err "the scanner wrote no report (${EVID}/findings.json): the scan result cannot be trusted"; exit 2
fi
TOTAL="$(jq -e 'if type=="array" then length else error("not an array") end' "${EVID}/findings.json" 2>/dev/null)" \
    || { gl_err "the scanner report is not a JSON array: the scan result cannot be trusted"; exit 2; }
if [ "${SCAN_RC}" -eq 1 ] && [ "${TOTAL}" -eq 0 ]; then
    gl_err "gitleaks exited 1 (leaks) but its report holds none: inconsistent, the scan result cannot be trusted"; exit 2
fi
if [ "${SCAN_RC}" -eq 0 ] && [ "${TOTAL}" -gt 0 ]; then
    gl_err "gitleaks exited 0 but its report holds ${TOTAL} finding(s): reporting them as a FAIL"; SCAN_RC=1
fi

# F3: commit and annotated-tag objects (see glrs_dump_msgs); not with --no-git (no history is read then).
# F10: what a PASS covers is stated, never implied.
if [ "${GLRS_NOGIT}" = 1 ]; then
    GLRS_SCOPE="NO HISTORY READ (--no-git: working tree only; commits, merge diffs, messages and tags were not read)"
else
    GLRS_SCOPE="read: git log --all (every ref, merge diffs, attributes ignored), raw commit objects (every header and the message) and annotated-tag objects; repository config outside the reviewed allow-list is refused, not read: unreachable objects, reflogs"
    GLRS_MD="$(mktemp -d "${TMPDIR:-/tmp}/glrs_msgs.XXXXXX")" || { gl_err "cannot create a directory for the message scan"; exit 2; }
    rm -f -- "${EVID:?}/findings_messages.json"
    _glrs_mrc=0; glrs_scan_msgs "${ROOT}" "${GLRS_MD}" "${EVID}/findings_messages.json" || _glrs_mrc=$?
    safe_rm_rf "${GLRS_MD:?}" || gl_err "cleanup refused for ${GLRS_MD}"
    rm -f -- "${GLRS_MD}.log"
    case "${_glrs_mrc}" in
        0|1) ;;
        3) gl_err "INCONCLUSIVE: git could not list the commit and tag messages"
           echo "INCONCLUSIVE: gitleaks scan not trusted (commit and tag messages could not be read)"; exit 3 ;;
        *) gl_err "the scan of the commit and tag messages failed"; exit 2 ;;
    esac
    [ -s "${EVID}/findings_messages.json" ] || { gl_err "the message scan wrote no report: the scan result cannot be trusted"; exit 2; }
    _glrs_mt="$(jq -e 'if type=="array" then length else error("not an array") end' "${EVID}/findings_messages.json" 2>/dev/null)" \
        || { gl_err "the message scan report is not a JSON array: the scan result cannot be trusted"; exit 2; }
    if { [ "${_glrs_mrc}" = 1 ] && [ "${_glrs_mt}" -eq 0 ]; }; then gl_err "message scan exited 1 but its report holds none: inconsistent"; exit 2; fi
    if [ "${_glrs_mt}" -gt 0 ]; then
        jq -s 'add' "${EVID}/findings.json" "${EVID}/findings_messages.json" >"${EVID}/findings.merged.json" \
            && mv -f -- "${EVID}/findings.merged.json" "${EVID}/findings.json" || { gl_err "cannot merge the message findings"; exit 2; }
        TOTAL=$((TOTAL + _glrs_mt)); SCAN_RC=1
    fi
fi

REPORT="${EVID}/GITLEAKS_SCAN_REPORT.md"
{
    echo "# gitleaks Scan Report"
    echo
    echo "**Revision:** 1"
    echo "**Last modified:** $(date -u +%FT%TZ)"
    echo
    echo "| Field | Value |"
    echo "|---|---|"
    echo "| Project root | \`${ROOT}\` |"
    echo "| gitleaks | $(gitleaks version 2>&1 | head -1) |"
    echo "| Real findings (leaks) | **${TOTAL}** |"
    echo "| Scope | ${GLRS_SCOPE} |"
    echo
    echo "Full finding list captured at \`findings.json\` in this directory as the §11.4.69 sink-side evidence for this scan."
} >"${REPORT}"

echo "----------------------------------------------------------------------"
if [ "${SCAN_RC}" -eq 0 ]; then
    echo "PASS: gitleaks scan completed — ${TOTAL} real leak(s) found; ${GLRS_SCOPE}"
else
    echo "FAIL: gitleaks scan completed — ${TOTAL} real leak(s) found; ${GLRS_SCOPE}"
fi
echo "      [evidence: ${EVID}]"
echo "----------------------------------------------------------------------"
exit "${SCAN_RC}"

#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_release_tag_carry.sh — CM-RELEASE-TAG-CARRY gate (§11.4.151 decimal-carry
# clause; grammar owned by §11.4.235(E.5)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Every release tag and version name of a project (§11.4.151) obeys the
# POSITIONAL-DIGIT ID GRAMMAR of §11.4.235(E.5), read on the id (the name after
# `<PREFIX>-` and an optional version marker `v`): (i) in EVERY dotted numeric
# group (two or more dot-joined decimal positions) every non-leftmost position
# is a single digit 0..9 and the leftmost has no leading zero; (ii) no two
# numeric runs are joined by a single dash; (iii) the OWNED group (the
# dot-joined positions that end the id after its last dash, or the whole id)
# has no leading zero (`-pre-01`, `-dev-01`, `v074` FAIL; `-pre-10` PASSes).
# An id ending in a non-numeric suffix (`-rc01`, `-beta02`) has no owned group
# and is held to (i) and (ii) alone. So `<PREFIX>-1.0.0-dev-0.0.9` is followed
# by `<PREFIX>-1.0.0-dev-0.1.0` and NEVER by `<PREFIX>-1.0.0-dev-0.0.10` (the
# operator directive of 2026-11-25). The release tool version_grammar.py and
# this gate are held to ONE table, tests/release/version_grammar_vectors.tsv.
# This gate reads the REAL tag names of a repository (or a tag
# list) and FAILs on any tag of the project's prefix that breaks the grammar.
# It is the tag-level counterpart of the ledger-level CM-VERSION-DECIMAL-CARRY
# check inside cm_version_increment_on_deploy.sh.
#
# Honest scope (§11.4.6): proves no prefixed tag is in the no-carry form. It
# does NOT prove each tag is the immediate successor of the previous one, and
# it ignores tags that do not start with `<PREFIX>-` (prefix naming is
# §11.4.151's own recommended gate CM-RELEASE-PREFIX-NAMING).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_release_tag_carry.sh --prefix <PREFIX> (--repo <dir> | --tags-file <file>)
#                           [--exempt-decision-ref <ref>]
#     --prefix <P>   release prefix (default: $HELIX_RELEASE_PREFIX; one of
#                    the two MUST be set, else exit 2)
#     --repo <dir>   read `git tag -l '<P>-*'` of that repository
#     --tags-file F  read one tag name per line (blank/# lines ignored)
#     --exempt-decision-ref R  the consumer declared a non-positional scheme
#                    (SemVer/CalVer) by recorded operator decision R
#                    (§11.4.235(E.5), §11.4.66): honest SKIP, never a PASS
#     -h|--help      print this header
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; `git tag -l` only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, git (only with --repo). Parses clean under bash -n.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.151, §11.4.235(E.5), §11.4.201(1), §11.4.6, §1.1 (paired mutation:
#   cm_release_tag_carry_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL (a tag breaks the grammar) · 2 environment/usage error ·
#   4 SKIP (no prefixed tag yet, or declared exemption) — never read as PASS.
#   Machine-readable line: `VERDICT: PASS|FAIL|ERROR|SKIP`.
#
# Classification: universal (§11.4.17).

set -uo pipefail
GATE="CM-RELEASE-TAG-CARRY"

usage() { sed -n '2,/^# Classification/p' "$0" | sed 's/^# \{0,1\}//'; }
err() { echo "VERDICT: ERROR"; echo "${GATE}: $*" >&2; exit 2; }

prefix="${HELIX_RELEASE_PREFIX:-}"; repo=""; tfile=""; exempt=""
while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) [ $# -ge 2 ] || err "--prefix needs a value"; prefix="$2"; shift 2 ;;
        --repo) [ $# -ge 2 ] || err "--repo needs a value"; repo="$2"; shift 2 ;;
        --tags-file) [ $# -ge 2 ] || err "--tags-file needs a value"; tfile="$2"; shift 2 ;;
        --exempt-decision-ref) [ $# -ge 2 ] || err "--exempt-decision-ref needs a value"; exempt="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) err "unknown argument: $1" ;;
    esac
done

[ -n "$prefix" ] || err "no release prefix: pass --prefix or set HELIX_RELEASE_PREFIX (§11.4.151)"
case "$prefix" in *[!A-Za-z0-9_]*) err "prefix '$prefix' has characters outside [A-Za-z0-9_]" ;; esac
[ -n "$repo" ] && [ -n "$tfile" ] && err "give --repo OR --tags-file, not both"
[ -n "$repo" ] || [ -n "$tfile" ] || err "give --repo <dir> or --tags-file <file>"

if [ -n "$exempt" ]; then
    echo "SKIP: declared non-positional scheme, recorded operator decision '${exempt}' (§11.4.235(E.5)); the carry check is not run"
    echo "VERDICT: SKIP"; exit 4
fi

if [ -n "$repo" ]; then
    [ -d "$repo" ] || err "--repo '$repo' is not a directory"
    tags="$(git -C "$repo" tag -l "${prefix}-*" 2>&1)" || err "git tag -l failed in '$repo': $tags"
else
    [ -r "$tfile" ] || err "--tags-file '$tfile' is not readable"
    tags="$(grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*#' "$tfile" || true)"
fi
tags="$(printf '%s\n' "$tags" | awk -v p="${prefix}-" 'index($0,p)==1')"
if [ -z "$tags" ]; then
    echo "SKIP: no tag starting with '${prefix}-' (an empty set is never a PASS)"
    echo "VERDICT: SKIP"; exit 4
fi

report="$(printf '%s\n' "$tags" | awk -v plen="$((${#prefix}+1))" '
function bad(t, why) { printf "FAIL %s: %s\n", t, why; n++ }
{
    t = $0; v = substr(t, plen + 1)   # the prefix itself is not part of the version grammar
    # the §11.4.151 version marker `v` right after the prefix (`<P>-v74`) is not part of the id either: the id of
    # `<P>-v074` is `074`, whose owned group has a leading zero (review O-2, CON-PENDING-V74-PRE-N)
    if (v ~ /^v[0-9]/) v = substr(v, 2)
    # The per-id rules below are those of §11.4.235(E.5), in the same form as the ledger check of
    # cm_version_increment_on_deploy.sh (CM-VERSION-DECIMAL-CARRY), so the two gates read one grammar.
    # (ii) two numeric runs joined by a single dash: digit-dash-digit
    if (v ~ /[0-9]-[0-9]/) { bad(t, "(ii) two numeric runs joined by a single dash (ambiguous owned group)"); next }
    # (i) EVERY dotted numeric group (two or more dot-joined decimal positions, a suffix included): the leftmost
    # position has no leading zero, every other position is a single digit 0..9
    rest = v
    while (match(rest, /[0-9]+(\.[0-9]+)+/)) {
        g = substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH)
        m = split(g, pos, ".")
        if (pos[1] ~ /^0[0-9]/) bad(t, "(i) leftmost position \"" pos[1] "\" of group " g " has a leading zero")
        for (i = 2; i <= m; i++)
            if (pos[i] !~ /^[0-9]$/) { bad(t, "(i) position \"" pos[i] "\" of group " g " is not a single digit 0..9 (carry required)"); break }
    }
    # (iii) the OWNED group only: the dot-joined positions that END the id after its last dash, or the whole id
    # when it has no dash, have no leading zero in any position (`-pre-01`, `-dev-01`, `074` FAIL; a single
    # position may grow: `-pre-10`). An id ending in a non-numeric suffix (`-rc01`, `-beta02`, `-rc.01`,
    # `-build-007x`) has NO owned group and is held to (i) and (ii) alone (review r3, finding F1)
    if (match(v, /(^|-)[0-9]+(\.[0-9]+)*$/)) {
        og = substr(v, RSTART, RLENGTH); sub(/^-/, "", og)
        m = split(og, pos, ".")
        for (i = 1; i <= m; i++)
            if (pos[i] ~ /^0[0-9]/) { bad(t, "(iii) owned group " og ": position \"" pos[i] "\" has a leading zero"); break }
    }
    checked++
}
END { printf "CHECKED %d tag(s), %d violation(s)\n", checked + 0, n + 0; exit (n > 0) }')" && rc=0 || rc=$?

echo "$report"
if [ "$rc" -ne 0 ]; then
    echo "VERDICT: FAIL"; echo "❌ ${GATE}: FAIL — a release tag breaks the decimal-carry grammar (§11.4.151 / §11.4.235(E.5))"; exit 1
fi
echo "VERDICT: PASS"; echo "✅ ${GATE}: PASS — every '${prefix}-' tag obeys the decimal-carry grammar"; exit 0

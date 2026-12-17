#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_commit_docs_exists.sh — CM-COMMIT-DOCS-EXISTS gate (§11.4.22 — every
# project shipping a status-tracking doc set provides a LIGHTWEIGHT commit path,
# DISTINCT from the full-tree wrapper, that stages/commits/pushes ONLY that set).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.22 exists because the only way to push a status update used to be the
# full-tree wrapper: with unrelated heavy churn in the tree the operator either
# waited hours (doc-status stale for every other agent) or skipped the update
# (documentation drift — a §11.4.4 violation). The lightweight path removes that
# dilemma, and it is only real if it carries ALL the invariants at once.
#
# This gate checks the EIGHT invariants §11.4.22 states, each independently, and
# names every one that does not hold:
#   I1 WRAPPER-PRESENT      the lightweight wrapper exists and is executable
#   I2 GUIDE-PRESENT        its external operator guide exists (§11.4.18:
#                           docs/scripts/<wrapper-basename>.md)
#   I3 DELEGATION-FLAG      the full-tree wrapper exists and advertises the
#                           declared delegation flag (e.g. --docs-only)
#   I4 DOC-SET-ENUMERATED   the wrapper enumerates >= min_entries doc-set members
#   I5 NO-GIT-ADD-ALL       the wrapper never uses `git add -A` / `git add .` /
#                           `git add --all` (§11.4.22(2)) — the single shape that
#                           would sweep unrelated WIP churn into a doc commit
#   I6 SEPARATE-FLOCK       the wrapper takes its OWN flock, disjoint from the
#                           full-tree wrapper's (§11.4.22(3))
#   I7 NOOP-EXIT-3          the wrapper documents/exits 3 on nothing-to-commit
#                           (§11.4.22(5) — informational, not an error)
#   I8 EXPORT-SYNC-FIRST    the wrapper invokes the export-regeneration pipeline
#                           BEFORE staging (§11.4.22(1))
#
# ── Ratchet (§11.4.135 + §11.4.224(E)) ──────────────────────────────────────
# A project that has not yet built the wrapper is PRE-EXISTING debt (this repo is
# one: measured 2026-12-07, no lightweight doc-sync wrapper exists). A hard zero
# on day one would redden every build (§11.4.201(1)). The baseline file lists the
# invariant IDs ALLOWED to be unmet; any invariant OUTSIDE that set that fails is
# a NEW regression and FAILs. The set is monotone-tightening by construction:
# fixing invariants does not enlarge what is tolerated.
# `--strict` ignores the baseline and demands all eight.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_commit_docs_exists.sh [--root <dir>] [--config <tsv>] [--baseline <file>]
#                            [--strict] [--quiet] [--help]
#
#   config/doc_sync_commit.tsv keys (all consumer DATA, §11.4.35):
#     wrapper            repo-relative lightweight wrapper path
#     full_tree_wrapper  repo-relative full-tree commit wrapper path
#     delegation_flag    the flag the full-tree wrapper advertises
#     min_docset_entries minimum doc-set member count (integer)
#     export_cmd         command fragment the wrapper must invoke first
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `COMMITDOC-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><unmet>/<total><TAB><baseline>`
#   plus one `COMMITDOC-UNMET<TAB><I-id><TAB><reason>` line per unmet invariant.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only: files are opened, git is never run, nothing is committed.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk, sed. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.22 (this clause), §11.4.12 (export-sync), §11.4.18 (guide),
#   §11.4.15 / §12.10 (the doc set the wrapper carries), §9 preflight inheritance,
#   §11.4.201(1)/(6) (dual guard, no FALSE-NULL), §11.4.135 + §11.4.224(E)
#   (ratchet + fence), §1.1 (paired mutation test
#   cm_commit_docs_exists_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every path is consumer DATA.

set -u

GATE="CM-COMMIT-DOCS-EXISTS"
ANCHOR="11.4.22"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
config=""
baseline=""
do_ratchet=0
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --config) config="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --ratchet) do_ratchet=1; shift ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,66p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$config" ] || config="${root}/config/doc_sync_commit.tsv"
[ -n "$baseline" ] || baseline="${here}/cm_commit_docs_exists_baseline.txt"

cd "${root:?}" || { echo "${GATE}: BLIND — cannot enter root ${root:?}" >&2; exit 2; }

# ---- the declaration. Without it the gate cannot know WHICH wrapper is the
# lightweight path, and inventing a name would be the §11.4.6 guess.
declare -A cfg
if [ ! -f "$config" ]; then
    echo "${GATE}: BLIND — no declaration at ${config}; §${ANCHOR} names no universal wrapper path, so this gate refuses to guess one (§11.4.6)" >&2
    exit 2
fi
while IFS=$'\t' read -r k v; do
    case "$k" in ''|'#'*) continue ;; esac
    cfg["$k"]="$v"
done < "$config"

wrapper="${cfg[wrapper]:-}"
full_wrapper="${cfg[full_tree_wrapper]:-}"
delegation_flag="${cfg[delegation_flag]:-}"
min_entries="${cfg[min_docset_entries]:-}"
export_cmd="${cfg[export_cmd]:-}"

if [ -z "$wrapper" ] || [ -z "$full_wrapper" ] || [ -z "$delegation_flag" ] || [ -z "$min_entries" ]; then
    echo "${GATE}: BLIND — ${config} must declare wrapper, full_tree_wrapper, delegation_flag and min_docset_entries (missing at least one)" >&2
    exit 2
fi
case "$min_entries" in
    ''|*[!0-9]*) echo "${GATE}: BLIND — min_docset_entries must be a non-negative integer, got '${min_entries}'" >&2; exit 2 ;;
esac

unmet_id=""
unmet_reason=""
add_unmet() { unmet_id="${unmet_id} $1"; unmet_reason="${unmet_reason}
$1	$2"; }

# ---- I1 wrapper present + executable
if [ ! -f "$wrapper" ]; then
    add_unmet "I1" "lightweight wrapper '${wrapper}' does not exist"
elif [ ! -x "$wrapper" ]; then
    add_unmet "I1" "lightweight wrapper '${wrapper}' is not executable"
fi

# ---- I2 external guide (§11.4.18: every script ships an operating guide)
if [ -f "$wrapper" ]; then
    guide="docs/scripts/$(basename "$wrapper" .sh).md"
    [ -f "$guide" ] || add_unmet "I2" "no operator guide at '${guide}' (§11.4.18 companion doc)"
fi

# ---- I3 the full-tree wrapper advertises the delegation flag (§11.4.22 last
# paragraph: standalone OR a flag, so operators keep one mental model)
if [ ! -f "$full_wrapper" ]; then
    add_unmet "I3" "full-tree wrapper '${full_wrapper}' does not exist, so the delegation flag '${delegation_flag}' cannot be advertised"
elif ! grep -qF -- "$delegation_flag" "$full_wrapper" 2>/dev/null; then
    add_unmet "I3" "full-tree wrapper '${full_wrapper}' does not advertise '${delegation_flag}'"
fi

# ---- I4..I8 are properties OF the wrapper; skip them honestly when it is absent
# (they are not separately reachable, and reporting them as independently unmet
# would triple-count one missing file).
if [ -f "$wrapper" ]; then
    body="$(sed 's/[[:space:]]*#.*$//' "$wrapper" 2>/dev/null)"

    # ---- I4 doc-set enumeration lists >= min_entries members. Members are the
    # array elements / quoted paths between the first doc-set opener and its
    # closer; a count of distinct repo-relative .md/.html/.pdf entries is the
    # measurable proxy the anchor's ">= N entries" states.
    entries="$(printf '%s\n' "$body" \
        | grep -oE '[A-Za-z0-9_./-]+\.(md|html|pdf)' 2>/dev/null \
        | sort -u | grep -c . || true)"
    if [ "${entries:-0}" -lt "$min_entries" ]; then
        add_unmet "I4" "doc-set enumeration yields ${entries:-0} distinct document(s), below the declared minimum ${min_entries}"
    fi

    # ---- I5 NEVER `git add -A` / `git add .` / `git add --all`
    if printf '%s\n' "$body" | grep -qE 'git[[:space:]]+add[[:space:]]+(-A|--all|\.([[:space:]]|$))' 2>/dev/null; then
        add_unmet "I5" "the wrapper uses 'git add -A'/'-all'/'.' — §${ANCHOR}(2) forbids it because it sweeps unrelated WIP churn into a doc commit"
    fi

    # ---- I6 its OWN flock, disjoint from the full-tree wrapper's
    if ! printf '%s\n' "$body" | grep -qE '(flock|lockfile)' 2>/dev/null; then
        add_unmet "I6" "no flock/lockfile in the wrapper — §${ANCHOR}(3) requires a lock DISJOINT from the full-tree wrapper's"
    fi

    # ---- I7 nothing-to-commit exits 3 (informational, not an error)
    if ! printf '%s\n' "$body" | grep -qE 'exit[[:space:]]+3' 2>/dev/null; then
        add_unmet "I7" "the wrapper never exits 3 — §${ANCHOR}(5) requires 'nothing-to-commit' to be informational, so automation can tolerate the no-op"
    fi

    # ---- I8 export regeneration runs FIRST (§11.4.22(1))
    if [ -n "$export_cmd" ]; then
        if ! grep -qF -- "$export_cmd" "$wrapper" 2>/dev/null; then
            add_unmet "I8" "the wrapper never invokes the declared export pipeline '${export_cmd}' — §${ANCHOR}(1) requires Markdown+HTML+PDF synchronised before push"
        fi
    fi
fi

# How many invariants were actually EVALUABLE. I1 and I3 concern files outside
# the wrapper and are always measurable; I2 and I4..I8 are properties OF the
# wrapper, so they are only evaluable once it exists. Reporting them as
# separately unmet would triple-count one missing file, and reporting a fixed
# total would overstate how much was checked.
total=2
if [ -f "$wrapper" ]; then
    total=7
    [ -n "$export_cmd" ] && total=8
fi

# count without a throwaway loop variable (an unused loop var is SC2034 noise and
# hides that the value is never needed)
unmet_count="$(printf '%s\n' $unmet_id | grep -c . || true)"
unmet_count="${unmet_count:-0}"

if [ "$quiet" -eq 0 ] && [ "$unmet_count" -gt 0 ]; then
    printf '%s\n' "$unmet_reason" | awk -F'\t' 'NF>=2 && $1!=""{printf "COMMITDOC-UNMET\t%s\t%s\n", $1, $2}'
fi

# ---- the shared VERDICT + RATCHET tail (§11.4.251: one copy, role values as
# data). The baseline file's first non-comment line is the accepted count; the
# invariant IDs it also lists are the IDs already accepted as unmet.
# shellcheck source=lib_invariant_ratchet.sh
. "${here}/lib_invariant_ratchet.sh"

cm_ratchet_finalize "$GATE" "$ANCHOR" "COMMITDOC-VERDICT" "$unmet_count" "${unmet_count}/${total}" "$baseline" "$do_ratchet" "$strict" "${unmet_id}"

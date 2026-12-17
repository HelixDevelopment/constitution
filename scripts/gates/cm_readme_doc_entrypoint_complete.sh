#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_readme_doc_entrypoint_complete.sh — CM-README-DOC-ENTRYPOINT-COMPLETE gate
# (§11.4.212 — the main README is the canonical ENTRY POINT of ALL project
# documentation: every in-scope document is reachable by SOME link path from
# README.md — directly or transitively — and a doc no link-path reaches is an
# ORPHAN, a §11.4.212 violation).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.57 mandated a `Tracked-Items` doc-link SECTION covering the tracker /
# status set; §11.4.212 GENERALISED it to every in-scope document, so the README
# is the single navigable root of the documentation tree. The condition is a
# LINK-GRAPH property, which nothing measured: a doc written, tracked, exported
# and perfectly in sync could sit in the tree that no reader (and no agent
# starting from README) could ever find. This gate computes the real reachability
# graph and names every orphan.
#
# It does NOT re-check the presence of the README's own doc-link TABLE — that is
# CM-README-DOC-LINK-SECTION-PRESENT / -ROWS-COMPLETE / -FRESHNESS (§11.4.57),
# and restating another gate's condition would be the §11.4.227 duplication
# disease. This gate answers the DIFFERENT question §11.4.212 asks: "is it
# findable AT ALL?", where the sibling gates ask "is the mandated TABLE right?".
#
# ── Ratchet (§11.4.135 pattern, §11.4.224(E) adoption fence) ─────────────────
# The orphan backlog is PRE-EXISTING governance debt, so enforcing a hard zero
# on day one would redden every build and teach operators to bypass the gate
# (§11.4.201(1)). The debt is snapshotted ONCE in
# `cm_readme_doc_entrypoint_complete_baseline.txt` and may only DECREASE:
#   current > baseline  -> FAIL (new orphans appeared)
#   current <= baseline -> PASS, and when lower the gate prints a tightening
#                          hint so the ratchet is driven down deliberately
# `--strict` ignores the baseline and demands zero orphans (the end-state).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_readme_doc_entrypoint_complete.sh [--root <dir>] [--entry <file>]
#        [--exemptions <tsv>] [--baseline <file>] [--ratchet]
#        [--strict] [--quiet] [--help]
#     --root <dir>        project root (default: two levels above this file)
#     --entry <file>      entry point, repo-relative (default: README.md)
#     --exemptions <tsv>  declared OUT-of-scope prefixes, one `prefix<TAB>reason`
#                         per line (default: config/doc_entrypoint_exempt.tsv).
#                         A prefix with no written reason is REFUSED.
#     --baseline <file>   ratchet baseline (default: alongside this script)
#     --ratchet           lower the baseline to the measured count when lower
#     --strict            demand zero orphans (ignore the baseline)
#     --quiet             suppress the per-orphan dump; verdict lines always print
#     -h|--help           print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `ENTRY-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><measured><TAB><baseline>`
#   plus one `ENTRY-ORPHAN<TAB><path>` line per orphan on the dump path.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only, EXCEPT `--ratchet`, which rewrites the baseline file's single
#   value line. Never touches git, the network or a device.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, sort, realpath. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.212 (this clause), §11.4.57 (the README doc-link TABLE — sibling gates,
#   deliberately NOT restated), §11.4.65 (export scope), §11.4.106 (docs-chain
#   sync), §11.4.201(1)/(6)/(7) (dual guard, no FALSE-NULL, carrier-vs-thing),
#   §11.4.135 (ratchet pattern), §11.4.224(E) (adoption fence), §1.1 (paired
#   mutation test cm_readme_doc_entrypoint_complete_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every path is consumer DATA.

set -u

GATE="CM-README-DOC-ENTRYPOINT-COMPLETE"
ANCHOR="11.4.212"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
entry="README.md"
exempt_file=""
baseline=""
do_ratchet=0
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --entry) entry="${2:-}"; shift 2 ;;
        --exemptions) exempt_file="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --ratchet) do_ratchet=1; shift ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,90p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$baseline" ] || baseline="${here}/cm_readme_doc_entrypoint_complete_baseline.txt"
[ -n "$exempt_file" ] || exempt_file="${root}/config/doc_entrypoint_exempt.tsv"

cd "$root" || { echo "${GATE}: BLIND — cannot enter root $root" >&2; exit 2; }

# ---- entry point present? (§11.4.96 latent binding: no README => the SUBJECT is
# absent, not an instrument error. The README's own presence is owned by
# CM-README-DOC-LINK-SECTION-PRESENT; this gate must not double-charge it.)
if [ ! -f "$entry" ]; then
    echo "${GATE}: SKIP — no entry point '${entry}' in ${root}; §${ANCHOR} has no subject here (README presence is CM-README-DOC-LINK-SECTION-PRESENT's condition, never restated here)"
    exit 3
fi
[ -r "$entry" ] || { echo "${GATE}: BLIND — '${entry}' exists but is unreadable" >&2; exit 2; }

# ---- declared OUT-of-scope prefixes. Each needs a written reason: a bare
# exemption is how an orphan backlog is silently declared healthy (§11.4.6).
declare -A exempt
exempt_bad=0
if [ -f "$exempt_file" ]; then
    while IFS=$'\t' read -r pfx why; do
        case "$pfx" in ''|'#'*) continue ;; esac
        if [ -z "$why" ]; then
            echo "${GATE}: FAIL — exemption '${pfx}' in ${exempt_file} carries no written reason; an unjustified exemption voids the measurement (§11.4.6)" >&2
            exempt_bad=1
            continue
        fi
        exempt["$pfx"]=1
    done < "$exempt_file"
fi
[ "$exempt_bad" -eq 0 ] || exit 1

is_exempt() {
    local p="$1" k
    for k in ${!exempt[@]+"${!exempt[@]}"}; do
        case "$p" in "$k"*) return 0 ;; esac
    done
    return 1
}

# ---- link extraction: every `](target)` in a markdown file, resolved to a real
# repo-relative file (fragments/query strings dropped; external schemes and
# pure in-page anchors ignored). Carrier stripping (§11.4.201(7)(a)): fenced code
# blocks are removed first, because a link EXAMPLE inside a fence is not a link.
extract_targets() { # $1 = repo-relative file
    local f="$1" dir base
    dir="$(dirname "$f")"
    awk '
        /^[[:space:]]*```/ { fence = !fence; next }
        fence              { next }
        { print }
    ' "$f" 2>/dev/null \
    | grep -oE '\]\([^)]*\)' 2>/dev/null \
    | sed -e 's/^](//' -e 's/)$//' \
    | while IFS= read -r t; do
        t="${t%%#*}"
        t="${t%%\?*}"
        t="$(printf '%s' "$t" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^<//' -e 's/>$//')"
        [ -n "$t" ] || continue
        case "$t" in
            http://*|https://*|mailto:*|tel:*|ftp://*|'#'*) continue ;;
        esac
        case "$t" in
            /*) base="${t#/}" ;;
            *)  base="${dir}/${t}" ;;
        esac
        realpath -m --relative-to="$root" "$base" 2>/dev/null || true
    done
}

# ---- transitive breadth-first walk from the entry point over every IN-REPO file
# it links (a link through an index page, an HTML page or a sub-README is a valid
# path — §11.4.212(A) requires reachability, not a direct link).
seen_file="$(mktemp)"
trap 'rm -f "${seen_file:?}"' EXIT

frontier="$entry"
printf '%s\n' "$entry" >> "$seen_file"

while [ -n "$frontier" ]; do
    next=""
    for f in $frontier; do
        [ -f "$f" ] || continue
        targets="$(extract_targets "$f")"
        [ -n "$targets" ] || continue
        while IFS= read -r t; do
            [ -n "$t" ] || continue
            [ -f "$t" ] || continue
            grep -qxF "$t" "$seen_file" && continue
            printf '%s\n' "$t" >> "$seen_file"
            next="${next} ${t}"
        done <<TGT
$targets
TGT
    done
    frontier="$next"
done

# ---- CONTROL NEEDLE, positive (§11.4.201(7)(b)): the link reader must SEE the
# entry point's own outbound links. A parser that silently found none would
# report EVERY doc as an orphan — the failure mode this gate exists to prevent,
# reported as if it were the tree's fault. A zero here is instrument blindness.
entry_links="$(extract_targets "$entry" | grep -c . || true)"
if [ "${entry_links:-0}" -eq 0 ]; then
    echo "${GATE}: BLIND — the link reader extracted ZERO outbound links from '${entry}'; either the parser cannot read this dialect or the entry point links nothing. Orphan counts under a blind reader are a FALSE-NULL (§11.4.201(6)), never a measurement" >&2
    exit 2
fi

# ---- CONTROL NEEDLE, negative: a fabricated target must never be counted
# reachable. If it is, the walk is marking everything reachable and the orphan
# count would be structurally zero — a gate that cannot fail.
neg="docs/__CM212_NEGATIVE_CONTROL_NEEDLE__.md"
if grep -qxF "$neg" "$seen_file"; then
    echo "${GATE}: BLIND — negative control '${neg}' (a path that does not exist) was counted reachable; the reachability set is too broad to certify anything" >&2
    exit 2
fi

# ---- the in-scope document set (every Markdown document under docs/) minus the
# declared exemptions. Vacuity is BLIND, not clean (§11.4.201(6)).
all_docs="$(find docs -type f -name '*.md' 2>/dev/null | sort)"
if [ -z "$all_docs" ]; then
    echo "${GATE}: BLIND — no Markdown documents under docs/; there is nothing to reach, so a clean verdict would be a FALSE-NULL" >&2
    exit 2
fi

total=0
orphans=0
orphan_list=""
while IFS= read -r d; do
    [ -n "$d" ] || continue
    is_exempt "$d" && continue
    total=$((total + 1))
    if ! grep -qxF "$d" "$seen_file"; then
        orphans=$((orphans + 1))
        orphan_list="${orphan_list}${d}
"
        [ "$quiet" -eq 0 ] && printf 'ENTRY-ORPHAN\t%s\n' "$d"
    fi
done <<DOCS
$all_docs
DOCS

if [ "$total" -eq 0 ]; then
    echo "${GATE}: BLIND — every document under docs/ is exempt; a fully-exempt corpus measures nothing (§11.4.201(6)); narrow the exemption set" >&2
    exit 2
fi

# ---- baseline (single non-comment value line)
baseline_value() {
    [ -f "$1" ] || return 0
    awk '/^[ \t]*#/ {next} /^[ \t]*$/ {next} {gsub(/^[ \t]+|[ \t]+$/,"",$0); print; exit}' "$1"
}
base="$(baseline_value "$baseline")"
case "$base" in ''|*[!0-9]*) base=-1 ;; esac

if [ "$do_ratchet" -eq 1 ] && [ "$base" -ge 0 ] && [ "$orphans" -lt "$base" ]; then
    # FU-7: keep every existing comment and blank line (the dated history),
    # drop only the old value line, then append one dated line and the value.
    ratchet_tmp="${baseline}.ratchet.$$"
    {
        awk '/^[ \t]*#/ || /^[ \t]*$/ {print}' "$baseline"
        printf '# %s: ratchet %s -> %s (--ratchet)\n' "$(date -u +%Y-%m-%d)" "$base" "$orphans"
        printf '%s\n' "$orphans"
    } > "$ratchet_tmp" && mv -f -- "$ratchet_tmp" "$baseline"
    echo "${GATE}: ratchet — baseline lowered ${base} -> ${orphans}"
    base="$orphans"
fi

if [ "$strict" -eq 1 ]; then
    if [ "$orphans" -gt 0 ]; then
        printf 'ENTRY-VERDICT\tFAIL\t%s\t%s\n' "$orphans" "strict(0)"
        echo "${GATE}: FAIL — ${orphans} of ${total} in-scope document(s) are unreachable from '${entry}' by any link path; §${ANCHOR} forbids an orphan document (--strict demands zero)" >&2
        exit 1
    fi
    printf 'ENTRY-VERDICT\tPASS\t0\tstrict(0)\n'
    echo "${GATE}: PASS — all ${total} in-scope document(s) are reachable from '${entry}' by a link path (§${ANCHOR}, strict)"
    exit 0
fi

if [ "$base" -lt 0 ]; then
    printf 'ENTRY-VERDICT\tSKIP\t%s\tnone\n' "$orphans"
    echo "${GATE}: SKIP — no ratchet baseline at ${baseline}; measured ${orphans} orphan(s) of ${total} in-scope document(s). Record one with --ratchet, or use --strict for the hard zero (§${ANCHOR})"
    exit 3
fi

if [ "$orphans" -gt "$base" ]; then
    printf 'ENTRY-VERDICT\tFAIL\t%s\t%s\n' "$orphans" "$base"
    echo "${GATE}: FAIL — ${orphans} orphan(s) exceed the accepted baseline ${base}: ${orphans} - ${base} = $((orphans - base)) NEW unreachable document(s). §${ANCHOR} requires a link path from '${entry}' to every in-scope doc" >&2
    exit 1
fi

if [ "$orphans" -lt "$base" ]; then
    echo "${GATE}: PASS — ${orphans} orphan(s) of ${total} in-scope document(s), BELOW the baseline ${base}; run --ratchet to lock the improvement in (§${ANCHOR})"
else
    echo "${GATE}: PASS — ${orphans} orphan(s) of ${total} in-scope document(s), at the accepted baseline ${base} (§${ANCHOR}; ratchet is monotone-decreasing)"
fi
printf 'ENTRY-VERDICT\tPASS\t%s\t%s\n' "$orphans" "$base"
exit 0

#!/usr/bin/env bash
# cm_design_doc_provenance_markers.sh — CM-DESIGN-DOC-PROVENANCE-MARKERS gate
# (§11.4.223 — every design document carries provenance markers from a closed
# vocabulary, and the area index maintains the SINGLE open-item registry,
# TREE-VERIFIED in BOTH directions).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.223(1) makes an unmarked load-bearing claim read as UNVERIFIED, and
# presenting an assumption as verified is a §11.4.6 violation of §11.4 PASS-bluff
# severity at the design-documentation layer. §11.4.223(3) makes the registry
# TREE-VERIFIED both ways: "an id in the tree missing from the registry, or a
# registry ghost with no tree presence, is a violation". §11.4.223(4) makes every
# registry row name its OWNER file(s) and STATE. This gate measures all of it.
#
#   M1 MARKED        every design document uses at least one marker from the
#                    declared vocabulary (a document with no marker has claims
#                    that read UNVERIFIED by the anchor's own rule)
#   M2 REGISTRY      the area index's open-item registry exists
#   M3 NO-GHOSTS     every registry id appears in the design tree
#   M4 NO-ORPHANS    every `[OPEN: id]` in the design tree appears in the registry
#   M5 ROW-COMPLETE  every registry row carries an id, an owner and a state
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# M1 is a VOCABULARY check, not a semantics check: it proves a document declares
# its provenance, not that a `[VERIFIED]` marker is true. M3/M4 are set equality
# over an id family; they cannot see an open decision a document failed to write
# DOWN at all. Those stay §11.4.194 review territory.
#
# ── Ratchet (§11.4.135 + §11.4.224(E)) ──────────────────────────────────────
# Debt is the count of violations across M1/M3/M4/M5; the baseline snapshots it
# and may only DECREASE. `--strict` demands zero.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_design_doc_provenance_markers.sh [--root <dir>] [--design-dir <rel>]
#        [--registry <rel>] [--baseline <file>] [--ratchet] [--strict]
#        [--quiet] [--help]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `DESIGN-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><debt><TAB><baseline>`
#   plus one `DESIGN-VIOLATION<TAB><M-id><TAB><detail>` line per violation.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only, EXCEPT `--ratchet`, which rewrites the baseline's value line.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, find, grep, sed, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.223 (this clause), §11.4.6 (assumption-as-verified), §11.4.54 (stable
#   ids), §11.4.186 (the both-directions consistency discipline applied to design
#   opens), §11.4.197 (an open is driven to a terminal state, never abandoned),
#   §11.4.201(1)/(6), §11.4.135 + §11.4.224(E), §1.1 (paired mutation test
#   cm_design_doc_provenance_markers_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every path and the marker vocabulary
# are consumer DATA (§11.4.35).

set -u

GATE="CM-DESIGN-DOC-PROVENANCE-MARKERS"
ANCHOR="11.4.223"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
design_dir="docs/design"
registry=""
baseline=""
do_ratchet=0
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --design-dir) design_dir="${2:-}"; shift 2 ;;
        --registry) registry="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --ratchet) do_ratchet=1; shift ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,56p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$registry" ] || registry="${design_dir}/OPEN_ITEMS_REGISTRY.tsv"
[ -n "$baseline" ] || baseline="${here}/cm_design_doc_provenance_markers_baseline.txt"

cd "${root:?}" || { echo "${GATE}: BLIND — cannot enter root ${root:?}" >&2; exit 2; }

# ---- the subject. No design area => §11.4.223 has nothing to bind here
# (§11.4.96 latent binding): SKIP, never PASS and never FAIL.
if [ ! -d "$design_dir" ]; then
    echo "${GATE}: SKIP — no design area '${design_dir}' in ${root}; §${ANCHOR} has no subject (latent binding, §11.4.96)"
    exit 3
fi

docs="$(find "$design_dir" -type f -name '*.md' 2>/dev/null | sort)"
if [ -z "$docs" ]; then
    echo "${GATE}: SKIP — '${design_dir}' holds no Markdown document; the provenance discipline has no subject (latent binding)"
    exit 3
fi

# ---- the closed marker vocabulary (§11.4.223(1) minimum core + the extensions
# the anchor enumerates). A project extends it per §11.4.35; the minimum core is
# not optional.
MARKER_RE='\[(VERIFIED|OPERATOR|DEFAULT — adjustable|OPEN: [A-Za-z0-9._/-]+|RESEARCH|ASSUMED|BUILD-NEW|GAP: [A-Za-z0-9._/-]+|IN-HOUSE:[^]]*|CONSTITUTION §[0-9][^]]*)\]'

debt=0
viol=""
add_viol() { debt=$((debt + 1)); viol="${viol}$1	$2
"; }

# ---- M1 every design document uses at least one marker
doc_count=0
for d in $docs; do
    doc_count=$((doc_count + 1))
    if ! grep -qE -- "$MARKER_RE" "$d" 2>/dev/null; then
        add_viol "M1" "${d} declares no provenance marker; its claims read UNVERIFIED by §${ANCHOR}(1)"
    fi
done

# ---- CONTROL NEEDLE, positive: the reader must see content in the design area.
# A zero-line corpus makes every document look unmarked — the exact FALSE-NULL
# shape, and here it would blame the documents for the instrument's blindness.
body_lines=0
for d in $docs; do
    n="$(grep -c '[^[:space:]]' "$d" 2>/dev/null || true)"
    body_lines=$((body_lines + ${n:-0}))
done
if [ "$body_lines" -eq 0 ]; then
    echo "${GATE}: BLIND — the ${doc_count} design document(s) yielded ZERO non-blank lines; the reader cannot see file content, so its marker census is a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi
# ---- CONTROL NEEDLE, negative: a fabricated marker must never be counted.
if grep -qE '\[ZZ_ABSENT_PROVENANCE_NEEDLE\]' $docs 2>/dev/null; then
    echo "${GATE}: BLIND — negative control '[ZZ_ABSENT_PROVENANCE_NEEDLE]' was found in the design tree; the marker pattern is too broad to certify anything" >&2
    exit 2
fi

# ---- M2 the registry exists
if [ ! -f "$registry" ]; then
    add_viol "M2" "no open-item registry at ${registry}; §${ANCHOR}(3) requires the area index to hold the SINGLE canonical registry"
fi

if [ -f "$registry" ]; then
    # ---- M5 every row names id + owner + state
    lineno=0
    while IFS= read -r line; do
        lineno=$((lineno + 1))
        case "$line" in ''|'#'*) continue ;; esac
        nf="$(printf '%s' "$line" | awk -F'\t' '{print NF}')"
        first="$(printf '%s' "$line" | cut -f1)"
        if [ "${nf:-0}" -lt 3 ]; then
            add_viol "M5" "${registry}:${lineno} row '${first}' carries ${nf:-0} field(s); §${ANCHOR}(3) requires an id, an owner file and a state"
        else
            owner="$(printf '%s' "$line" | cut -f2)"
            state="$(printf '%s' "$line" | cut -f3)"
            if [ -z "$owner" ] || [ -z "$state" ]; then
                add_viol "M5" "${registry}:${lineno} row '${first}' names no owner or no state"
            fi
        fi
    done < "$registry"

    reg_ids="$(awk -F'\t' '/^[ \t]*#/ {next} /^[ \t]*$/ {next} {print $1}' "$registry" | sort -u | grep . || true)"
    tree_ids="$(grep -ohE '\[OPEN: [A-Za-z0-9._/-]+\]' $docs 2>/dev/null \
        | sed -e 's/^\[OPEN: //' -e 's/\]$//' | sort -u | grep . || true)"

    # ---- M3 registry ghosts: an id the tree never mentions
    while IFS= read -r id; do
        [ -n "$id" ] || continue
        grep -qxF -- "$id" <<IDS
$tree_ids
IDS
        [ $? -eq 0 ] || add_viol "M3" "registry lists '${id}' but no design document carries [OPEN: ${id}] — a registry GHOST"
    done <<REG
$reg_ids
REG

    # ---- M4 tree orphans: an [OPEN: id] the registry never lists
    while IFS= read -r id; do
        [ -n "$id" ] || continue
        grep -qxF -- "$id" <<IDS
$reg_ids
IDS
        [ $? -eq 0 ] || add_viol "M4" "[OPEN: ${id}] appears in the design tree but the registry does not list it"
    done <<TREE
$tree_ids
TREE
fi

if [ "$quiet" -eq 0 ] && [ "$debt" -gt 0 ]; then
    printf '%s' "$viol" | awk -F'\t' 'NF>=2{printf "DESIGN-VIOLATION\t%s\t%s\n", $1, $2}' | head -25
fi

# ---- the shared VERDICT + RATCHET tail (§11.4.251: one copy, role values as
# data). The baseline file's first non-comment line is the accepted count; the
# invariant IDs it also lists are the IDs already accepted as unmet.
# shellcheck source=lib_invariant_ratchet.sh
. "${here}/lib_invariant_ratchet.sh"

cm_ratchet_finalize "$GATE" "$ANCHOR" "DESIGN-VERDICT" "$debt" "${debt}" "$baseline" "$do_ratchet" "$strict"

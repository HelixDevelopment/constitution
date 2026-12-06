#!/usr/bin/env bash
# cm_architecture_diagram_present_accurate.sh — CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE gate
# (§11.4.258 — the project's architecture view exists as a real diagram and stays accurate).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Asserts, for every architecture diagram the consumer DECLARES, that the diagram
# is (a) real — the file exists, is non-empty, carries a Mermaid fenced block
# whose opener is the architecture class (`flowchart`/`graph`), and that block
# contains more than a single decoration node (>= 2 edges); (b) ACCURATE against
# its declared element inventory — every element the consumer declares for that
# diagram (a script, directory, submodule or component the architecture must
# show) appears as literal text INSIDE the Mermaid block, not merely in the
# document's prose; (c) grounded — the document records how it was verified
# (a `Status summary`, `Grounding` or `Verification record` field), so
# "accurate" is a claim with a stated basis rather than an unqualified one; and
# (d) free of placeholder residue (`TODO`/`TBD`/`FIXME`/`<placeholder>` inside
# the diagram block).
#
# Honest boundary (§11.4.6): this gate proves the declared ELEMENTS are drawn and
# the diagram is grounded; it does NOT prove the diagram matches the running
# system (no oracle in this repository renders the code into a graph — that is
# §11.4.258's own stated hard problem, and the sibling
# CM-DIAGRAM-EMBEDDED-NOT-ORPHAN covers reachability, not accuracy). It reads a
# consumer-owned inventory (§11.4.28/§11.4.35): this gate carries zero project
# literals, and an undeclared/empty inventory is reported BLIND (exit 2) rather
# than passed vacuously — a green verdict on an empty declaration is the
# decoration §11.4.227(A) forbids.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_architecture_diagram_present_accurate.sh [--root <dir>] [--manifest <path>]
#     --root <dir>       project root (default: $CONSUMER_ROOT or ".").
#     --manifest <path>  inventory TSV, relative to --root unless absolute
#                         (default: docs/diagrams/ARCHITECTURE_MANIFEST.tsv).
#
# ── Manifest format (consumer DATA, §11.4.35) ────────────────────────────────
#   TSV, `#`-comments and blank lines ignored. Data row (3 fields):
#     <diagram_id><TAB><diagram_path relative to --root><TAB><required_element>
#   One row per required element; several rows may name one diagram.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `OK`/`FAIL ... reason=<CODE>` line per diagram, a SUMMARY line, and a
#   final PASS/FAIL banner naming every offending diagram.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.258 (mandate), §11.4.35 (consumer DATA), §11.4.6 (no-guessing),
#   §11.4.201 (a verdict on nothing is not a pass), §11.4.18 (this doc block +
#   docs/scripts/cm_architecture_diagram_present_accurate.md), §1.1 (paired
#   mutation test cm_architecture_diagram_present_accurate_mutation_test.sh),
#   sibling cm_diagram_embedded_not_orphan.sh (reachability half).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every declared diagram is present, class-correct, grounded, and draws
#       every declared element.
#   1 — at least one diagram is missing, empty, class-wrong, stubbed, ungrounded,
#       placeholder-marked, or missing a declared element.
#   2 — BLIND: root not found, manifest absent, or zero data rows.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE"
ANCHOR="11.4.258"
root="${CONSUMER_ROOT:-.}"
manifest_rel="docs/diagrams/ARCHITECTURE_MANIFEST.tsv"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        --manifest) manifest_rel="$2"; shift 2 ;;
        -h|--help) sed -n '1,60p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
case "$manifest_rel" in /*) manifest="$manifest_rel" ;; *) manifest="${root}/${manifest_rel}" ;; esac
[ -f "$manifest" ] || { echo "${GATE}: BLIND — inventory not found: $manifest (nothing declared; refusing to report a vacuous PASS)" >&2; exit 2; }

rows="$(awk -F'\t' '!/^[[:space:]]*#/ && NF>=3 && $1!="" {n++} END{print n+0}' "$manifest")"
[ "$rows" -gt 0 ] || { echo "${GATE}: BLIND — inventory declares zero elements: $manifest" >&2; exit 2; }

# Prints the body of the Nth (1-based) Mermaid block of a file. Per-BLOCK
# evaluation is load-bearing: concatenating every block in a document let an
# unrelated block satisfy the class assertion for the diagram being checked —
# measured by the sibling statemachine mutation case C4 before this fix.
mermaid_block() {
    awk -v want="$2" '
        /^[[:space:]]*```mermaid[[:space:]]*$/ {i++; inb=(i==want); next}
        /^[[:space:]]*```[[:space:]]*$/ {if (inb) inb=0; next}
        inb {print}
    ' "$1"
}

fail=0
diagrams=0

for rel in $(awk -F'\t' '!/^[[:space:]]*#/ && NF>=3 && $2!="" {print $2}' "$manifest" | awk '!seen[$0]++'); do
    diagrams=$((diagrams + 1))
    case "$rel" in /*) abs="$rel" ;; *) abs="${root}/${rel}" ;; esac
    id="$(awk -F'\t' -v p="$rel" '!/^[[:space:]]*#/ && $2==p {print $1; exit}' "$manifest")"

    if [ ! -f "$abs" ] || [ ! -s "$abs" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL diagram='${id}' path='${rel}' reason=MISSING_OR_EMPTY"; continue
    fi

    blocks="$(grep -cE '^[[:space:]]*```mermaid[[:space:]]*$' "$abs" || true)"
    if [ "${blocks:-0}" -eq 0 ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL diagram='${id}' path='${rel}' reason=NO_MERMAID_BLOCK"; continue
    fi
    if ! grep -qE '^\|?[[:space:]]*\*{0,2}(Status summary|Grounding|Verification record)' "$abs"; then
        fail=$((fail + 1)); echo "${GATE}: FAIL diagram='${id}' path='${rel}' reason=NO_GROUNDING_FIELD (accurate is asserted; how it was verified must be recorded)"; continue
    fi

    reason="WRONG_DIAGRAM_CLASS (no flowchart/graph opener)"; edges=0; matched=""
    i=1
    while [ "$i" -le "$blocks" ]; do
        block="$(mermaid_block "$abs" "$i")"; i=$((i + 1))
        [ -n "$block" ] || continue
        printf '%s\n' "$block" | grep -qE '^[[:space:]]*(flowchart|graph)([[:space:]]|$)' || continue
        if printf '%s\n' "$block" | grep -qEi '<(placeholder|todo)>|(^|[^a-z])(TODO|TBD|FIXME)([^a-z]|$)'; then
            reason="PLACEHOLDER_RESIDUE"; continue
        fi
        e="$(printf '%s\n' "$block" | grep -cE -- '(-->|---|-\.->|==>)' || true)"
        if [ "${e:-0}" -lt 2 ]; then reason="STUB_DIAGRAM edges=${e:-0} (an architecture view needs >= 2 edges)"; continue; fi
        missing=""
        while IFS= read -r el; do
            [ -n "$el" ] || continue
            printf '%s\n' "$block" | grep -Fq -- "$el" || missing="${missing} ${el}"
        done <<EOF
$(awk -F'\t' -v p="$rel" '!/^[[:space:]]*#/ && $2==p && NF>=3 {print $3}' "$manifest")
EOF
        if [ -n "$missing" ]; then reason="MISSING_ELEMENTS:${missing}"; continue; fi
        matched="yes"; edges="$e"; break
    done
    if [ -z "$matched" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL diagram='${id}' path='${rel}' reason=${reason}"; continue
    fi

    echo "${GATE}: OK diagram='${id}' path='${rel}' edges=${edges} elements=$(awk -F'\t' -v p="$rel" '!/^[[:space:]]*#/ && $2==p && NF>=3 {n++} END{print n+0}' "$manifest")"
done

echo "${GATE}: SUMMARY manifest=${manifest} diagrams=${diagrams} fail=${fail}"
if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail}/${diagrams} declared architecture diagram(s) missing, class-wrong, stubbed, ungrounded or missing a declared element (§${ANCHOR})" >&2
    exit 1
fi
echo "${GATE}: PASS — ${diagrams} declared architecture diagram(s) present, class-correct, grounded and drawing every declared element (§${ANCHOR})"
exit 0

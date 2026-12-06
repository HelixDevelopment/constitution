#!/usr/bin/env bash
# cm_dataflow_diagram_per_service.sh — CM-DATAFLOW-DIAGRAM-PER-SERVICE gate
# (§11.4.258 — every declared service shows where its data goes).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Asserts, for every service the consumer DECLARES, that the declared data-flow
# document draws it in a REAL Mermaid data-flow block: the block's opener is the
# flow class (`flowchart`/`graph`), the service appears as literal text INSIDE
# that block (a node, not a prose mention), the block carries at least two edges
# (an isolated node is not a flow), and the document records how it was verified
# (`Status summary`, `Grounding` or `Verification record`). A service listed in
# prose but absent from the flow block — the exact "documented but not drawn"
# drift §11.4.258 names — FAILs.
#
# Honest boundary (§11.4.6): the gate proves each DECLARED service is drawn in a
# real flow; it does not prove the flow matches runtime behaviour (no runtime
# tracer is an oracle here), and it covers exactly the declared service set — an
# undeclared service is out of scope by construction, which is why an empty or
# absent inventory is BLIND (exit 2), never a vacuous PASS (§11.4.201).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_dataflow_diagram_per_service.sh [--root <dir>] [--manifest <path>]
#     --root <dir>       project root (default: $CONSUMER_ROOT or ".").
#     --manifest <path>  inventory TSV, relative to --root unless absolute
#                         (default: docs/diagrams/DATAFLOW_MANIFEST.tsv).
#
# ── Manifest format (consumer DATA, §11.4.35) ────────────────────────────────
#   TSV, `#`-comments and blank lines ignored. Data row (2 fields):
#     <service_id><TAB><diagram_path relative to --root>
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `OK`/`FAIL ... reason=<CODE>` line per service, a SUMMARY line, and a
#   final PASS/FAIL banner naming every offending service.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.258 (mandate), §11.4.35 (consumer DATA), §11.4.6, §11.4.201,
#   §11.4.18 (docs/scripts/cm_dataflow_diagram_per_service.md), §1.1 (paired
#   mutation test), siblings cm_architecture_diagram_present_accurate.sh and
#   cm_diagram_embedded_not_orphan.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every declared service is drawn in a real, grounded data-flow block.
#   1 — at least one declared service is missing from the flow, the block is
#       class-wrong/stubbed, the document is missing/unverified.
#   2 — BLIND: root not found, manifest absent, or zero data rows.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-DATAFLOW-DIAGRAM-PER-SERVICE"
ANCHOR="11.4.258"
root="${CONSUMER_ROOT:-.}"
manifest_rel="docs/diagrams/DATAFLOW_MANIFEST.tsv"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        --manifest) manifest_rel="$2"; shift 2 ;;
        -h|--help) sed -n '1,55p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
case "$manifest_rel" in /*) manifest="$manifest_rel" ;; *) manifest="${root}/${manifest_rel}" ;; esac
[ -f "$manifest" ] || { echo "${GATE}: BLIND — inventory not found: $manifest (nothing declared; refusing to report a vacuous PASS)" >&2; exit 2; }

rows="$(awk -F'\t' '!/^[[:space:]]*#/ && NF>=2 && $1!="" {n++} END{print n+0}' "$manifest")"
[ "$rows" -gt 0 ] || { echo "${GATE}: BLIND — inventory declares zero services: $manifest" >&2; exit 2; }

# Prints the body of the Nth (1-based) Mermaid block of a file. Per-BLOCK
# evaluation is load-bearing: concatenating every block in a document let an
# unrelated block satisfy the flow assertions for the service being checked —
# measured by the sibling statemachine mutation case C4 before this fix.
mermaid_block() {
    awk -v want="$2" '
        /^[[:space:]]*```mermaid[[:space:]]*$/ {i++; inb=(i==want); next}
        /^[[:space:]]*```[[:space:]]*$/ {if (inb) inb=0; next}
        inb {print}
    ' "$1"
}

fail=0
services=0

while IFS=$'\t' read -r svc rel; do
    [ -n "${svc:-}" ] || continue
    services=$((services + 1))
    case "$rel" in /*) abs="$rel" ;; *) abs="${root}/${rel}" ;; esac

    if [ ! -f "$abs" ] || [ ! -s "$abs" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL service='${svc}' path='${rel}' reason=MISSING_OR_EMPTY"; continue
    fi

    blocks="$(grep -cE '^[[:space:]]*```mermaid[[:space:]]*$' "$abs" || true)"
    if [ "${blocks:-0}" -eq 0 ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL service='${svc}' path='${rel}' reason=NO_MERMAID_BLOCK"; continue
    fi
    if ! grep -qE '^\|?[[:space:]]*\*{0,2}(Status summary|Grounding|Verification record)' "$abs"; then
        fail=$((fail + 1)); echo "${GATE}: FAIL service='${svc}' path='${rel}' reason=NO_GROUNDING_FIELD"; continue
    fi

    reason="WRONG_DIAGRAM_CLASS (a data flow needs flowchart/graph)"; edges=0; matched=""
    i=1
    while [ "$i" -le "$blocks" ]; do
        block="$(mermaid_block "$abs" "$i")"; i=$((i + 1))
        [ -n "$block" ] || continue
        printf '%s\n' "$block" | grep -qE '^[[:space:]]*(flowchart|graph)([[:space:]]|$)' || continue
        if ! printf '%s\n' "$block" | grep -Fq -- "$svc"; then
            reason="SERVICE_NOT_IN_FLOW (named in prose only is not a drawn flow)"; continue
        fi
        e="$(printf '%s\n' "$block" | grep -cE -- '(-->|---|-\.->|==>)' || true)"
        if [ "${e:-0}" -lt 2 ]; then reason="STUB_DIAGRAM edges=${e:-0} (an isolated node is not a flow)"; continue; fi
        matched="yes"; edges="$e"; break
    done
    if [ -z "$matched" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL service='${svc}' path='${rel}' reason=${reason}"; continue
    fi

    echo "${GATE}: OK service='${svc}' path='${rel}' edges=${edges}"
done < <(awk -F'\t' '!/^[[:space:]]*#/ && NF>=2 && $1!="" {print $1"\t"$2}' "$manifest")

echo "${GATE}: SUMMARY manifest=${manifest} services=${services} fail=${fail}"
if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail}/${services} declared service(s) not drawn in a real, grounded data-flow block (§${ANCHOR})" >&2
    exit 1
fi
echo "${GATE}: PASS — ${services} declared service(s) each drawn in a real, grounded data-flow block (§${ANCHOR})"
exit 0

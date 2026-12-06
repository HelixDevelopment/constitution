#!/usr/bin/env bash
# cm_sequence_diagram_per_critical_workflow.sh — CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW gate
# (§11.4.258 — every declared critical workflow / cross-component protocol has a real sequence).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Asserts, for every critical workflow the consumer DECLARES, that the declared
# document draws it as a REAL Mermaid sequence: a sequence-diagram class block
# (`sequenceDiagram`), at least three message arrows (a two-line sketch is not a
# sequence), and EVERY declared participant actually declared in that block as a
# `participant <X>` / `participant <X> as <label>` line — i.e. the actor or
# component that takes part must be a declared participant, not a name that
# happens to appear in prose. A workflow whose sequence omits a declared
# participant FAILs.
#
# Honest boundary (§11.4.6): the gate proves the DECLARED participants appear in a
# real sequence block; it does not prove the sequence matches observed runtime
# traffic (that is §11.4.199's exact-sequence discipline or a trace oracle, not
# this gate), and it covers exactly the declared workflow set — an empty/absent
# inventory is BLIND (exit 2), never a vacuous PASS (§11.4.201).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_sequence_diagram_per_critical_workflow.sh [--root <dir>] [--manifest <path>]
#     --root <dir>       project root (default: $CONSUMER_ROOT or ".").
#     --manifest <path>  inventory TSV, relative to --root unless absolute
#                         (default: docs/diagrams/SEQUENCE_MANIFEST.tsv).
#
# ── Manifest format (consumer DATA, §11.4.35) ────────────────────────────────
#   TSV, `#`-comments and blank lines ignored. Data row (3 fields):
#     <workflow_id><TAB><diagram_path relative to --root><TAB><participant>
#   One row per expected participant; several rows may name one workflow.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `OK`/`FAIL ... reason=<CODE>` line per workflow, a SUMMARY line, and a
#   final PASS/FAIL banner naming every offending workflow.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.258 (mandate), §11.4.35 (consumer DATA), §11.4.6, §11.4.201,
#   §11.4.18 (docs/scripts/cm_sequence_diagram_per_critical_workflow.md),
#   §1.1 (paired mutation test), siblings cm_statemachine_diagram_per_stateful_entity.sh
#   and cm_dataflow_diagram_per_service.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every declared workflow has a real sequence declaring every participant.
#   1 — at least one workflow's document is missing, class-wrong, stubbed, or
#       omits a declared participant.
#   2 — BLIND: root not found, manifest absent, or zero data rows.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW"
ANCHOR="11.4.258"
root="${CONSUMER_ROOT:-.}"
manifest_rel="docs/diagrams/SEQUENCE_MANIFEST.tsv"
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

rows="$(awk -F'\t' '!/^[[:space:]]*#/ && NF>=3 && $1!="" {n++} END{print n+0}' "$manifest")"
[ "$rows" -gt 0 ] || { echo "${GATE}: BLIND — inventory declares zero participants: $manifest" >&2; exit 2; }

# Prints the body of the Nth (1-based) Mermaid block of a file. Per-BLOCK
# evaluation is load-bearing: concatenating every block in a document let one
# sequence block satisfy the participant set asserted for another — measured by
# the sibling statemachine mutation case C4 before this fix.
mermaid_block() {
    awk -v want="$2" '
        /^[[:space:]]*```mermaid[[:space:]]*$/ {i++; inb=(i==want); next}
        /^[[:space:]]*```[[:space:]]*$/ {if (inb) inb=0; next}
        inb {print}
    ' "$1"
}

fail=0
workflows=0

for wf in $(awk -F'\t' '!/^[[:space:]]*#/ && NF>=3 && $1!="" {print $1}' "$manifest" | awk '!seen[$0]++'); do
    workflows=$((workflows + 1))
    rel="$(awk -F'\t' -v w="$wf" '!/^[[:space:]]*#/ && $1==w && $2!="" {print $2; exit}' "$manifest")"
    case "$rel" in /*) abs="$rel" ;; *) abs="${root}/${rel}" ;; esac

    if [ ! -f "$abs" ] || [ ! -s "$abs" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL workflow='${wf}' path='${rel}' reason=MISSING_OR_EMPTY"; continue
    fi

    blocks="$(grep -cE '^[[:space:]]*```mermaid[[:space:]]*$' "$abs" || true)"
    if [ "${blocks:-0}" -eq 0 ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL workflow='${wf}' path='${rel}' reason=NO_MERMAID_BLOCK"; continue
    fi

    reason="WRONG_DIAGRAM_CLASS (a workflow needs sequenceDiagram)"; arrows=0; matched=""
    i=1
    while [ "$i" -le "$blocks" ]; do
        block="$(mermaid_block "$abs" "$i")"; i=$((i + 1))
        [ -n "$block" ] || continue
        printf '%s\n' "$block" | grep -qE '^[[:space:]]*sequenceDiagram([[:space:]]|$)' || continue
        a="$(printf '%s\n' "$block" | grep -cE -- '(-{1,2}>>?|-{1,2}x)' || true)"
        if [ "${a:-0}" -lt 3 ]; then reason="STUB_DIAGRAM arrows=${a:-0} (a workflow needs >= 3 messages)"; continue; fi
        missing=""
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            if ! printf '%s\n' "$block" | grep -qE "^[[:space:]]*(participant|actor)[[:space:]]+[^[:space:]]+[[:space:]]+as[[:space:]]+.*${p}|^[[:space:]]*(participant|actor)[[:space:]]+${p}([[:space:]]|$)"; then
                missing="${missing} ${p}"
            fi
        done <<EOF
$(awk -F'\t' -v w="$wf" '!/^[[:space:]]*#/ && $1==w && NF>=3 {print $3}' "$manifest")
EOF
        if [ -n "$missing" ]; then reason="MISSING_PARTICIPANTS:${missing}"; continue; fi
        matched="yes"; arrows="$a"; break
    done
    if [ -z "$matched" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL workflow='${wf}' path='${rel}' reason=${reason}"; continue
    fi

    echo "${GATE}: OK workflow='${wf}' path='${rel}' arrows=${arrows} participants=$(awk -F'\t' -v w="$wf" '!/^[[:space:]]*#/ && $1==w && NF>=3 {n++} END{print n+0}' "$manifest")"
done

echo "${GATE}: SUMMARY manifest=${manifest} workflows=${workflows} fail=${fail}"
if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail}/${workflows} declared critical workflow(s) missing a real sequence or a declared participant (§${ANCHOR})" >&2
    exit 1
fi
echo "${GATE}: PASS — ${workflows} declared critical workflow(s) each drawn as a real sequence with every declared participant (§${ANCHOR})"
exit 0

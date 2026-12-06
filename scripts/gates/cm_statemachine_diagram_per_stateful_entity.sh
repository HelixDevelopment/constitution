#!/usr/bin/env bash
# cm_statemachine_diagram_per_stateful_entity.sh — CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY gate
# (§11.4.258 — every declared stateful entity draws its real lifecycle).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Asserts, for every stateful entity the consumer DECLARES, that a real Mermaid
# state diagram exists for it and carries EVERY state the consumer declares for
# that entity: a state-diagram class block (`stateDiagram`/`stateDiagram-v2`),
# at least two transitions, the declared entity named in the document, and each
# declared state present as a WHOLE state token inside the block (so
# `InProgress` is not satisfied by the prose word "in progress", and `Fixed` is
# not satisfied by `Fixed.md`). A lifecycle that silently drops a terminal state
# — the drift §11.4.258 exists to catch — FAILs.
#
# Honest boundary (§11.4.6): the gate proves the DECLARED state set is drawn in a
# real state machine; it does not prove the implementation only ever reaches those
# states (that is a code-level property, §11.4.108), and it covers exactly the
# declared entities — an empty/absent inventory is BLIND (exit 2), never a
# vacuous PASS (§11.4.201).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_statemachine_diagram_per_stateful_entity.sh [--root <dir>] [--manifest <path>]
#     --root <dir>       project root (default: $CONSUMER_ROOT or ".").
#     --manifest <path>  inventory TSV, relative to --root unless absolute
#                         (default: docs/diagrams/STATEMACHINE_MANIFEST.tsv).
#
# ── Manifest format (consumer DATA, §11.4.35) ────────────────────────────────
#   TSV, `#`-comments and blank lines ignored. Data row (3 fields):
#     <entity_id><TAB><diagram_path relative to --root><TAB><expected_state>
#   One row per expected state; several rows may name one entity.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `OK`/`FAIL ... reason=<CODE>` line per entity, a SUMMARY line, and a
#   final PASS/FAIL banner naming every offending entity.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.258 (mandate), §11.4.35 (consumer DATA), §11.4.6, §11.4.201,
#   §11.4.18 (docs/scripts/cm_statemachine_diagram_per_stateful_entity.md),
#   §1.1 (paired mutation test), siblings cm_architecture_diagram_present_accurate.sh
#   and cm_dataflow_diagram_per_service.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every declared entity's state machine is present and carries every
#       declared state.
#   1 — at least one entity's diagram is missing, class-wrong, stubbed, unnamed,
#       or missing a declared state.
#   2 — BLIND: root not found, manifest absent, or zero data rows.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY"
ANCHOR="11.4.258"
root="${CONSUMER_ROOT:-.}"
manifest_rel="docs/diagrams/STATEMACHINE_MANIFEST.tsv"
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
[ "$rows" -gt 0 ] || { echo "${GATE}: BLIND — inventory declares zero states: $manifest" >&2; exit 2; }

# Prints the body of the Nth (1-based) Mermaid block of a file. Per-BLOCK
# evaluation is load-bearing: concatenating every block in a document (this
# gate's first revision) let ONE state diagram anywhere in the file satisfy the
# class assertion for an entity drawn elsewhere as a flowchart — measured by
# mutation case C4, which PASSED a swapped opener until this fix.
mermaid_block() {
    awk -v want="$2" '
        /^[[:space:]]*```mermaid[[:space:]]*$/ {i++; inb=(i==want); next}
        /^[[:space:]]*```[[:space:]]*$/ {if (inb) inb=0; next}
        inb {print}
    ' "$1"
}

fail=0
entities=0

for entity in $(awk -F'\t' '!/^[[:space:]]*#/ && NF>=3 && $1!="" {print $1}' "$manifest" | awk '!seen[$0]++'); do
    entities=$((entities + 1))
    rel="$(awk -F'\t' -v e="$entity" '!/^[[:space:]]*#/ && $1==e && $2!="" {print $2; exit}' "$manifest")"
    case "$rel" in /*) abs="$rel" ;; *) abs="${root}/${rel}" ;; esac

    if [ ! -f "$abs" ] || [ ! -s "$abs" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL entity='${entity}' path='${rel}' reason=MISSING_OR_EMPTY"; continue
    fi

    blocks="$(grep -cE '^[[:space:]]*```mermaid[[:space:]]*$' "$abs" || true)"
    if [ "${blocks:-0}" -eq 0 ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL entity='${entity}' path='${rel}' reason=NO_MERMAID_BLOCK"; continue
    fi
    if ! grep -Fiq -- "$entity" "$abs"; then
        fail=$((fail + 1)); echo "${GATE}: FAIL entity='${entity}' path='${rel}' reason=ENTITY_NOT_NAMED (the document must name the entity it draws)"; continue
    fi

    reason="WRONG_DIAGRAM_CLASS (a lifecycle needs stateDiagram)"; edges=0; matched=""
    i=1
    while [ "$i" -le "$blocks" ]; do
        block="$(mermaid_block "$abs" "$i")"; i=$((i + 1))
        [ -n "$block" ] || continue
        printf '%s\n' "$block" | grep -qE '^[[:space:]]*stateDiagram(-v2)?([[:space:]]|$)' || continue
        t="$(printf '%s\n' "$block" | grep -cE -- '-->' || true)"
        if [ "${t:-0}" -lt 2 ]; then reason="STUB_DIAGRAM transitions=${t:-0}"; continue; fi
        missing=""
        while IFS= read -r st; do
            [ -n "$st" ] || continue
            printf '%s\n' "$block" | grep -qE "(^|[^A-Za-z0-9_])${st}([^A-Za-z0-9_]|$)" || missing="${missing} ${st}"
        done <<EOF
$(awk -F'\t' -v e="$entity" '!/^[[:space:]]*#/ && $1==e && NF>=3 {print $3}' "$manifest")
EOF
        if [ -n "$missing" ]; then reason="MISSING_STATES:${missing}"; continue; fi
        matched="yes"; edges="$t"; break
    done
    if [ -z "$matched" ]; then
        fail=$((fail + 1)); echo "${GATE}: FAIL entity='${entity}' path='${rel}' reason=${reason}"; continue
    fi

    echo "${GATE}: OK entity='${entity}' path='${rel}' transitions=${edges} states=$(awk -F'\t' -v e="$entity" '!/^[[:space:]]*#/ && $1==e && NF>=3 {n++} END{print n+0}' "$manifest")"
done

echo "${GATE}: SUMMARY manifest=${manifest} entities=${entities} fail=${fail}"
if [ "$fail" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fail}/${entities} declared stateful entity(ies) missing a real, complete state machine (§${ANCHOR})" >&2
    exit 1
fi
echo "${GATE}: PASS — ${entities} declared stateful entity(ies) each drawn with every declared state (§${ANCHOR})"
exit 0

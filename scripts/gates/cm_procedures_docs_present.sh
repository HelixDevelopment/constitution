#!/usr/bin/env bash
# cm_procedures_docs_present.sh — CM-PROCEDURES-DOCS-PRESENT gate
# (§11.4.19 — the tracked-item procedure document set: the five documents an
# operator/agent actually works from MUST all be present, non-empty, structurally
# readable, and the two SUMMARY companions MUST carry the aligned Status + Type
# columns the anchor's column-alignment clause mandates).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.19's first pre-build gate checks the document SET before it checks the
# column alignment itself: a procedure chain with a missing companion cannot be
# followed, and a summary without the Status/Type columns cannot be sorted or
# cross-checked against the open/closed trackers (the anchor's whole point).
# This gate asserts, over the declared five-document procedure set:
#   1. all five documents exist;
#   2. each is non-empty and carries an H1 title (a titled document, not a stub);
#   3. the two SUMMARY companions carry BOTH a Status and a Type column in their
#      table header row (the alignment contract's minimum, §11.4.19(1)/(2));
#   4. no document consists only of a placeholder body (TODO/TBD/FIXME as its
#      entire non-heading content).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_procedures_docs_present.sh [--root <dir>]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner listing the five documents, their sizes and the two verified
#   summary headers; the unmet condition on FAIL.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.19 (this gate's mandate: Fixed column alignment + the document set),
#   §11.4.53 (Fixed_Summary parity), §11.4.12 (Issues_Summary), §12.10
#   (CONTINUATION.md), §11.4.201 (real condition, needle-proven), §11.4.96
#   (latent binding), §1.1 (paired mutation test
#   cm_procedures_docs_present_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — all five documents present, non-empty, titled, summaries column-aligned.
#   1 — a condition above is unmet.
#   2 — BLIND: root unreadable.
#   3 — SKIP: the project declares NO procedure document at all (none of the
#       five exists) — latent binding, never PASS.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-PROCEDURES-DOCS-PRESENT"
ANCHOR="11.4.19"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,50p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

docs="docs/Issues.md docs/Issues_Summary.md docs/Fixed.md docs/Fixed_Summary.md docs/CONTINUATION.md"

present=0
for d in $docs; do
    [ -f "${root}/${d}" ] && present=$((present + 1))
done
if [ "$present" -eq 0 ]; then
    echo "${GATE}: SKIP — none of the five procedure documents exists; this project declares no tracked-item lifecycle (§11.4.96 latent binding, never PASS)"
    exit 3
fi

echo "${GATE}: procedure document set — ${present}/5 present"

# ---- control needle (§11.4.201(7)(b)): the reader must SEE a known-present H1
# token in a present tracker before an empty-body/placeholder verdict is
# believed. Checked against the first present, NON-EMPTY document so an empty
# document FAILs on its own condition instead of blinding the instrument.
needle_file=""
for d in $docs; do
    [ -s "${root}/${d}" ] && { needle_file="${root}/${d}"; break; }
done
if [ -n "$needle_file" ]; then
    grep -q '^# ' "$needle_file" || {
        echo "${GATE}: BLIND — control needle (an H1 line) not found in ${needle_file}; the instrument cannot read these documents" >&2
        exit 2
    }
fi

missing=""
for d in $docs; do
    f="${root}/${d}"
    if [ ! -f "$f" ]; then
        missing="${missing} ${d}"
        continue
    fi
    if [ ! -s "$f" ]; then
        echo "${GATE}: FAIL — ${d} is empty; a procedure document with no content cannot be followed (§${ANCHOR})" >&2
        exit 1
    fi
    if ! grep -q '^# ' "$f"; then
        echo "${GATE}: FAIL — ${d} carries no H1 title; an untitled document is a stub, not a procedure document (§${ANCHOR})" >&2
        exit 1
    fi
done

if [ -n "$missing" ]; then
    echo "${GATE}: FAIL — procedure document(s) absent:${missing}. §${ANCHOR} requires the whole tracked-item document set (open tracker + summary, closed tracker + summary, continuation) — a missing companion breaks the atomic-migration and parity clauses (§11.4.53, §11.4.12, §12.10)" >&2
    exit 1
fi

# ---- condition 3: both summaries carry the Status + Type columns
for s in docs/Issues_Summary.md docs/Fixed_Summary.md; do
    header="$(grep -m1 '^|' "${root}/${s}")"
    if [ -z "$header" ]; then
        echo "${GATE}: FAIL — ${s} carries no table header row: the summary cannot be sorted by Status (§${ANCHOR}(2))" >&2
        exit 1
    fi
    case "$header" in
        *Status*) : ;;
        *) echo "${GATE}: FAIL — ${s} header row carries no Status column: '${header}' (§${ANCHOR}(2))" >&2; exit 1 ;;
    esac
    case "$header" in
        *Type*) : ;;
        *) echo "${GATE}: FAIL — ${s} header row carries no Type column: '${header}' (§${ANCHOR}(2), §11.4.16)" >&2; exit 1 ;;
    esac
done

# ---- condition 4: no document whose entire body is a placeholder marker
for d in $docs; do
    body="$(grep -vE '^#|^[[:space:]]*$|^\|' "${root}/${d}" | head -5)"
    nonempty="$(printf '%s\n' "$body" | grep -c '[A-Za-z]' || true)"
    if [ "${nonempty:-0}" -eq 0 ]; then
        if grep -qE '\b(TODO|TBD|FIXME)\b' "${root}/${d}"; then
            echo "${GATE}: FAIL — ${d} carries only a TODO/TBD/FIXME placeholder body; a placeholder in the procedure chain is not a document (§${ANCHOR})" >&2
            exit 1
        fi
    fi
done

echo "${GATE}: PASS — all five procedure documents present, non-empty and titled; Issues_Summary and Fixed_Summary both carry the Status + Type columns (§${ANCHOR})"
exit 0

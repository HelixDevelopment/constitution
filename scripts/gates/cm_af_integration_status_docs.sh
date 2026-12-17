#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_af_integration_status_docs.sh — CM-AF-INTEGRATION-STATUS-DOCS gate (§11.4.45).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.45: "Every non-trivial domain integration MUST have a
# `docs/<domain>/<integration>/Status.md` carrying the §11.4.44 revision header
# + auto-synced HTML+PDF + … captured-evidence table … + closed status
# vocabulary (PASS / FAIL / SKIP / PENDING_FORENSICS / OPERATOR-BLOCKED) …
# + reference from CONTINUATION.md §3 when non-terminal." An integration status
# document that carries no revision header cannot be checked for freshness, one
# that speaks no closed vocabulary cannot be summarised mechanically, and one
# whose status summary is missing breaks the two-audience pair §11.4.56 builds
# on it.
#
# The gate asserts, for every `docs/**/Status.md` it discovers:
#   1. the document carries a §11.4.44 revision header (bold or field-table);
#   2. it speaks the closed status vocabulary — at least one member of
#      {PASS, FAIL, SKIP, PENDING_FORENSICS, OPERATOR-BLOCKED} appears (a document
#      that names none of them is not a status report), and it cites captured
#      evidence: at least one file/sha256 reference, the anchor's
#      "every claim cites the test log / recording / sink-probe path" leg;
#   3. its `Status_Summary.md` sibling exists and carries its own revision
#      header (§11.4.56's pair);
#   4. both documents are reachable from README.md (§11.4.212 — no orphan).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_af_integration_status_docs.sh [--root <project-root>] [--docs <dir>] [--verbose]
#   env: CM_AF_INTEGRATION_STATUS_DOCS_ROOT / ..._DOCS  (consumer DATA)
#   default root: the enclosing git work-tree of this script
#   default docs: <root>/docs
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   every docs/**/Status.md and its sibling Status_Summary.md · README.md
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: one `OK …` / `FAIL … reason=…` line per obligation, a SUMMARY line
#           and a machine-readable `VERDICT: PASS|FAIL|SKIP`.
#   exit:   0 PASS · 1 FAIL · 2 BLIND (unreadable docs dir / unproven
#           instrument) · 3 SKIP (no Status.md anywhere)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   none — read-only; one mktemp -d scratch directory for the control needle.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash 4+, git, grep, find.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.45 · §11.4.44 · §11.4.56 · §11.4.212 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_af_integration_status_docs_mutation_test.sh
#   Guide: docs/scripts/cm_af_integration_status_docs.md
#
# Classification: universal (§11.4.17). Consumer data: root, docs directory and
# the README path; the four assertions themselves are not configurable.
set -uo pipefail

GATE="CM-AF-INTEGRATION-STATUS-DOCS"
ANCHOR="11.4.45"
VOCAB=(PASS FAIL SKIP PENDING_FORENSICS OPERATOR-BLOCKED)
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path)
# An unhonoured value is IGNORED and the real default used (fail closed): a stray 
# CM_AF_INTEGRATION_STATUS_DOCS_ROOT pointed at an empty tree can never turn this verdict into PASS.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set root CM_AF_INTEGRATION_STATUS_DOCS_ROOT "" path
cm_gate_env_set docs CM_AF_INTEGRATION_STATUS_DOCS_DOCS "" path
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --docs)    docs="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,52p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
[ -n "$docs" ] || docs="$root/docs"
if [ ! -d "$docs" ]; then
    echo "${GATE}: SKIP — no docs directory at ${docs}: this project tracks no integration status documents"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
if [ ! -r "$docs" ]; then
    echo "${GATE}: BLIND — the docs directory exists but is unreadable: ${docs}" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

has_revision_header() {
    grep -qE '^\*\*Revision:\*\*[[:space:]]*[0-9]+|^[[:space:]]*\|[[:space:]]*Revision[[:space:]]*\|[[:space:]]*[0-9]+' "$1" 2>/dev/null
}

# has_evidence_ref <file> → 0 when the file cites a captured-evidence artefact
has_evidence_ref() {
    grep -qE '[A-Za-z0-9_./-]+\.(sh|py|json|jsonl|tsv|log|md|txt|html|db|yaml)([^A-Za-z0-9_.-]|$)' "$1" 2>/dev/null \
        || grep -qE '\b[0-9a-f]{40,64}\b' "$1" 2>/dev/null
}

# vocab_hits <file> → number of DISTINCT closed-vocabulary members named
vocab_hits() {
    local f="$1" w hits=0
    for w in "${VOCAB[@]}"; do
        if grep -qF -- "$w" "$f" 2>/dev/null; then hits=$((hits + 1)); fi
    done
    printf '%s\n' "$hits"
}

# ---- control needles (§11.4.201(6), §11.4.273) ---------------------------
printf '# needle\n\n**Revision:** 2\n**Last modified:** 2026-01-01T00:00:00Z\n' > "$D/headed.md"
printf '# needle\n\n| Revision | 3 |\n' > "$D/table.md"
printf '# needle\n\nnothing systematic here\n' > "$D/bare.md"
printf 'PASS FAIL SKIP\n' > "$D/vocab3.md"
printf 'plain prose only\n' > "$D/vocab0.md"
printf 'verdict FAIL, see docs/run.log\n' > "$D/evidence.md"
printf 'verdict FAIL, unbacked\n' > "$D/noevidence.md"
if ! has_revision_header "$D/headed.md" || ! has_revision_header "$D/table.md" || has_revision_header "$D/bare.md"; then
    echo "${GATE}: NEEDLE-FAIL — the revision-header reader cannot separate headed from header-less fixtures" >&2
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
if [ "$(vocab_hits "$D/vocab3.md")" -ne 3 ] || [ "$(vocab_hits "$D/vocab0.md")" -ne 0 ]; then
    echo "${GATE}: NEEDLE-FAIL — the vocabulary reader cannot separate a three-member fixture from a zero-member one" >&2
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
if ! has_evidence_ref "$D/evidence.md" || has_evidence_ref "$D/noevidence.md"; then
    echo "${GATE}: NEEDLE-FAIL — the captured-evidence reader cannot separate an evidence-citing fixture from an unbacked one" >&2
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# the discoverer must SEE a Status.md it is known to contain
mkdir -p "$D/tree/domain"
printf '# needle status\n' > "$D/tree/domain/Status.md"
if ! find "$D/tree" -name 'Status.md' -type f | grep -q .; then
    echo "${GATE}: NEEDLE-FAIL — the Status.md discoverer cannot see a document it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report 'no integrations' from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — header reader separates headed/header-less, vocabulary reader separates 3-member/0-member, discoverer sees a known Status.md (positive + negative controls)"

mapfile -t statuses < <(find "$docs" -name 'Status.md' -type f | sort)
if [ "${#statuses[@]}" -eq 0 ]; then
    echo "${GATE}: SKIP — no docs/**/Status.md under ${docs}: this project tracks no integration status documents"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

readme="$root/README.md"
fails=0
checked=0

for st in "${statuses[@]}"; do
    rel="${st#"$root"/}"
    checked=$((checked + 1))
    if [ ! -r "$st" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=UNREADABLE"; continue
    fi
    if ! has_revision_header "$st"; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=NO_REVISION_HEADER — a status document with no §11.4.44 header cannot be checked for freshness"; continue
    fi
    hits="$(vocab_hits "$st")"
    if [ "$hits" -lt 1 ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=NO_CLOSED_VOCABULARY — the document names no member of the closed status vocabulary (${VOCAB[*]}), so it is not a status report"; continue
    fi
    if ! has_evidence_ref "$st"; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel} reason=NO_CAPTURED_EVIDENCE — no claim in the document cites a captured-evidence artefact (path or digest), so its verdicts are unbacked (§11.4.5)"; continue
    fi

    summary="${st%Status.md}Status_Summary.md"
    rel_summary="${summary#"$root"/}"
    checked=$((checked + 1))
    if [ ! -e "$summary" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel_summary} reason=SUMMARY_ABSENT — every Status.md owes its Status_Summary.md pair (§11.4.56)"; continue
    fi
    if ! has_revision_header "$summary"; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${rel_summary} reason=NO_REVISION_HEADER — the pair's summary carries no §11.4.44 header"; continue
    fi

    checked=$((checked + 1))
    if [ ! -r "$readme" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=README.md reason=UNREADABLE — reachability of ${rel} cannot be established (§11.4.212)"; continue
    fi
    missing=""
    grep -qF -- "$rel" "$readme" || missing="$rel"
    [ -n "$missing" ] || grep -qF -- "$rel_summary" "$readme" || missing="$rel_summary"
    if [ -n "$missing" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=${missing} reason=ORPHAN — neither this document nor its pair is linked from README.md (§11.4.212)"; continue
    fi
    echo "${GATE}: OK path=${rel} pair=${rel_summary} state=headed+vocab-${hits}+reachable"
done

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} docs=${docs} status_docs=${#statuses[@]}"
echo "${GATE}: SUMMARY status_docs=${#statuses[@]} checks=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} integration-status obligation(s) unmet across ${#statuses[@]} Status.md document(s) (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — all ${#statuses[@]} Status.md document(s) are headed, speak the closed vocabulary, carry their Status_Summary pair and are README-reachable (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0

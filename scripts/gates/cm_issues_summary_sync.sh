#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_issues_summary_sync.sh — CM-ISSUES-SUMMARY-SYNC gate (§11.4.12).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.12 makes Issues_Summary.md an always-sync companion of Issues.md, with
# its HTML + PDF exports travelling alongside it: "Stale exports are §11.4.53
# violations regardless of whether the underlying `.md` is correct" (the sibling
# anchor) — and here the same discipline binds the Issues pair. A summary whose
# export predates the summary, or a project that publishes Issues.md with no
# regenerable summary at all, is the documentation-layer drift §11.4.12 exists
# to forbid.
#
# The gate asserts, for the declared tracker pair:
#   1. Issues.md exists (else SKIP — the project tracks no open items);
#   2. Issues_Summary.md exists, is non-empty and carries its own §11.4.44
#      revision + last-modified header;
#   3. the declared sync wrapper exists (the mechanism that regenerates the
#      summary on every Issues.md edit) — consumer DATA, default
#      scripts/testing/sync_issues_docs.sh; absent wrapper = FAIL, because a
#      summary with no regeneration path is stale by construction;
#   4. when export is enabled: Issues_Summary.html and .pdf exist and are each
#      at least as new as Issues_Summary.md.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_issues_summary_sync.sh [--root <project-root>] [--wrapper <file>]
#                             [--exports enabled|disabled] [--verbose]
#   env: CM_ISSUES_SUMMARY_SYNC_ROOT / ..._WRAPPER / ..._EXPORTS (consumer DATA)
#   default root:    the enclosing git work-tree of this script
#   default wrapper: <root>/scripts/testing/sync_issues_docs.sh
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   docs/Issues.md · docs/Issues_Summary.md (+ .html/.pdf) · the sync wrapper
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: `OK …` / `FAIL … reason=…` lines, a SUMMARY line and a
#           machine-readable `VERDICT: PASS|FAIL|SKIP`.
#   exit:   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no Issues.md, or export disabled)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   none — read-only; one mktemp -d scratch directory for the control needle.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash 4+, git, stat, grep.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.12 · §11.4.53 · §11.4.44 · §11.4.60 · §11.4.201 · §11.4.273
#   Sibling gates: cm_fixed_summary_sync.sh · cm_docs_composite_sync.sh
#   Paired mutation test: cm_issues_summary_sync_mutation_test.sh
#   Guide: docs/scripts/cm_issues_summary_sync.md
#
# Classification: universal (§11.4.17). Consumer data: root, docs directory,
# wrapper path and the export-enabled declaration; the sync obligations
# themselves are not configurable.
set -uo pipefail

GATE="CM-ISSUES-SUMMARY-SYNC"
ANCHOR="11.4.12"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# The root is the scan root and the wrapper is the program whose presence is asserted; both are guarded with NO trusted
# production path, because the shipped defaults (below) ARE the production values — --root/--wrapper/--exports stay honoured.
cm_gate_env_set root CM_ISSUES_SUMMARY_SYNC_ROOT "" path
cm_gate_env_set wrapper CM_ISSUES_SUMMARY_SYNC_WRAPPER "" path
cm_gate_env_set exports CM_ISSUES_SUMMARY_SYNC_EXPORTS "enabled" value
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --wrapper) wrapper="${2:-}"; shift 2 ;;
        --exports) exports="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,56p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

case "$exports" in
    enabled|disabled) : ;;
    *) echo "${GATE}: BLIND — --exports must be 'enabled' or 'disabled' (got '${exports}')" >&2; exit 2 ;;
esac

[ -n "$root" ] || root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
[ -n "$wrapper" ] || wrapper="$root/scripts/testing/sync_issues_docs.sh"

mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || true; }

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# has_revision_header <file> → 0 when the file carries a §11.4.44 revision literal
has_revision_header() {
    grep -qE '^\*\*Revision:\*\*[[:space:]]*[0-9]+|^[[:space:]]*\|[[:space:]]*Revision[[:space:]]*\|[[:space:]]*[0-9]+' "$1" 2>/dev/null
}

# ---- control needles (§11.4.201(6), §11.4.273) ---------------------------
printf '# needle\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n' > "$D/bold.md"
printf '# needle\n\n| Revision | 4 |\n' > "$D/table.md"
printf '# no header here\n' > "$D/plain.md"
if ! has_revision_header "$D/bold.md" || ! has_revision_header "$D/table.md"; then
    echo "${GATE}: NEEDLE-FAIL — the revision-header reader is blind to a shape it is known to contain" >&2
    echo "${GATE}: BLIND — refusing a verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# the reader must also DISTINGUISH a header-less file (else every file would pass)
if has_revision_header "$D/plain.md"; then
    echo "${GATE}: NEEDLE-FAIL — the revision-header reader reports a header on a file that has none" >&2
    echo "${GATE}: BLIND — refusing a verdict from an undiscerning instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
printf 'needle\n' > "$D/m1"; sleep 1; printf 'needle newer\n' > "$D/m2"
m1="$(mtime "$D/m1")"; m2="$(mtime "$D/m2")"
if [ -z "$m1" ] || [ -z "$m2" ] || ! [ "$m2" -gt "$m1" ]; then
    echo "${GATE}: NEEDLE-FAIL — the mtime reader cannot distinguish older (${m1:-<empty>}) from newer (${m2:-<empty>})" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — revision reader sees both §11.4.44 shapes and rejects a header-less file; mtime reader distinguishes ${m1} from ${m2} (positive + negative controls)"

issues="$root/docs/Issues.md"
summary="$root/docs/Issues_Summary.md"

if [ ! -e "$issues" ]; then
    echo "${GATE}: SKIP — no open-item tracker at ${issues}: this project publishes no Issues_Summary here"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
if [ ! -r "$issues" ]; then
    echo "${GATE}: BLIND — ${issues} exists but is unreadable" >&2
    exit 2
fi

fails=0
checked=0
checked=$((checked + 1))
if [ ! -e "$summary" ]; then
    fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.md reason=ABSENT — Issues.md is tracked but its summary companion does not exist"
elif [ ! -s "$summary" ]; then
    fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.md reason=EMPTY — a zero-length summary summarises nothing"
elif ! has_revision_header "$summary"; then
    fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.md reason=NO_REVISION_HEADER — the summary carries no §11.4.44 header, so its freshness cannot be read"
else
    echo "${GATE}: OK path=docs/Issues_Summary.md state=present+nonempty+headed"
fi

checked=$((checked + 1))
if [ ! -e "$wrapper" ]; then
    fails=$((fails + 1)); echo "${GATE}: FAIL path=${wrapper#"$root"/} reason=NO_SYNC_WRAPPER — no regeneration path exists for the summary, so it is stale by construction (§${ANCHOR})"
elif ! grep -q 'Issues_Summary' "$wrapper" 2>/dev/null; then
    fails=$((fails + 1)); echo "${GATE}: FAIL path=${wrapper#"$root"/} reason=WRAPPER_IGNORES_SUMMARY — the declared wrapper never regenerates Issues_Summary"
else
    echo "${GATE}: OK path=${wrapper#"$root"/} state=regenerates+Issues_Summary"
fi

if [ "$exports" = "disabled" ]; then
    echo "${GATE}: SKIP-NOTE — export is declared disabled (CM_ISSUES_SUMMARY_SYNC_EXPORTS=disabled): the .html/.pdf parity legs are not owed"
elif [ -r "$summary" ]; then
    sm="$(mtime "$summary")"
    if [ -z "$sm" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.md reason=UNREADABLE_MTIME"
    else
        for ext in html pdf; do
            checked=$((checked + 1))
            sib="$root/docs/Issues_Summary.${ext}"
            if [ ! -e "$sib" ]; then
                fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.${ext} reason=ABSENT — export is enabled but the sibling was never produced"; continue
            fi
            if ! sib_m="$(mtime "$sib")" || [ -z "$sib_m" ]; then
                fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.${ext} reason=UNREADABLE_MTIME"; continue
            fi
            if [ "$sib_m" -lt "$sm" ]; then
                fails=$((fails + 1)); echo "${GATE}: FAIL path=docs/Issues_Summary.${ext} reason=STALE mtime=${sib_m} summary_mtime=${sm}"; continue
            fi
            echo "${GATE}: OK path=docs/Issues_Summary.${ext} mtime=${sib_m} summary_mtime=${sm}"
        done
    fi
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} wrapper=${wrapper} exports=${exports}"
echo "${GATE}: SUMMARY checks=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} Issues_Summary sync obligation(s) unmet (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — Issues_Summary exists, is headed, is regenerated by the declared wrapper and its enabled exports are current (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0

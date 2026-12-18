#!/usr/bin/env bash
# scripts/custody/guards/con269_doc_reachability_index_live.sh
#
# Purpose : LIVE regression guard for CON-269 — 164 tracked `docs/*.md` documents
#           were unreachable from README.md while the README's R18 cell claimed
#           "link-reachability check: no orphan under docs/" (§11.4.212). The
#           defect is a property of the DEPLOYED INDEX BYTES: the link table a
#           reader follows is the table the reachability walk follows, so the
#           guard hands the artifact to the real instrument and reads the walk's
#           own count. Nothing is parsed out of prose and nothing is inferred
#           from the source text: the pre-fix table looks perfectly reasonable,
#           and only a real walk over the real corpus distinguishes the two
#           artifacts.
#
#           Observation: the artifact is installed as `docs/scripts/README.md`
#           inside a station that carries the repository's start document
#           (`README.md`) and its real `docs/scripts/*.md` corpus, then
#           `scripts/testing/doc_reachability_report.py --check --json` walks
#           links outward from the start document to a fixpoint. The verdict is
#           the walk's `orphans` count: ZERO passes, anything else fails with the
#           count named. Measured polarity (2026-12-07): the pre-fix blob
#           (`git:94770bb6^:docs/scripts/README.md`) leaves 1320 of 1556
#           documents unreached; the current table leaves 0.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact is a Markdown document that
#                 carries at least one link, so the guard is grading an index and
#                 not an empty or unrelated file.
#             N0  instrument needle: the walk must report a non-trivial corpus
#                 (>= 100 documents in scope AND >= 100 reached). A zero-orphan
#                 verdict from a walk that never entered the corpus is the
#                 FALSE-NULL this needle exists to exclude (§11.4.201(6)).
#             N1  acceptance needle: the artifact itself must be REACHED. If the
#                 start document no longer links `docs/scripts/README.md`, then
#                 "0 orphans among the index's targets" would be a statement
#                 about a graph the artifact is not part of.
#             N2  determinism: the walk runs twice and both counts must agree
#                 (§11.4.50) — a verdict that moves between identical runs is not
#                 a verdict.
#
# Usage   : con269_doc_reachability_index_live.sh [--artifact <path>]
#           --artifact  the `docs/scripts/README.md` index under test. Default:
#                       this repository's own file. The custody pair points this
#                       at the file the live deployment target installed, so the
#                       guard grades the DEPLOYED bytes.
#
# Inputs  : the artifact file; the repository's `README.md`, `docs/scripts/*.md`
#           corpus and `scripts/testing/doc_reachability_report.py` instrument;
#           python3 (3.9+), mktemp, sha256sum; scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Every
#           verdict-bearing line carries its own case id and a count — never a
#           temporary path — so three iterations are byte-identical apart from the
#           one ARTIFACT_SHA256 line, which is evidence, not verdict.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 the artifact, the corpus, the instrument or a prerequisite binary is
#           unusable (a PASS in that state would be a bluff, §11.4.3).
# Side-effects: one mktemp station under $TMPDIR holding the station tree, removed
#           on exit through `safe_rm_rf` (§11.4.287). Nothing in the repository
#           or in the deployment root is written; the artifact is only read.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum, cp/find.
# Cross-refs: CON-269 (the item; review F1 of the README-link pass), the subject
#           `docs/scripts/README.md`, its pre-fix revision `94770bb6^` (the commit
#           that added the 66 index lines), `scripts/gates/cm_doc_reachability.sh`
#           and `scripts/testing/doc_reachability_report.py` (the §11.4.212
#           enforcement seam and its instrument), the CON-269 closure evidence
#           `docs/qa/docs_lane_2026_12_06/con269_reachability.txt`,
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (the live target driver and its
#           per-item DATA row), `docs/scripts/con269_doc_reachability_index_live.md`
#           (the §11.4.18 guide); §11.4.212 (README is the entry point, no
#           orphans), §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 / §11.4.201(6)(7) (control-needled
#           instruments), §11.4.287 (sanctioned delete helper).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter; the corpus, the start
#           document and the instrument are resolved from the repository the guard
#           belongs to (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied line:
# $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel` of this guard,
# then the guard's own relative fallback. See guard_paths.sh.
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/docs/scripts/README.md"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }

INSTRUMENT="${REPO}/scripts/testing/doc_reachability_report.py"
[ -f "$INSTRUMENT" ] || { echo "VERDICT: FAIL the reachability instrument is absent: $INSTRUMENT"; exit 2; }
START_DOC="${REPO}/README.md"
[ -f "$START_DOC" ] || { echo "VERDICT: FAIL the start document is absent: $START_DOC"; exit 2; }
CORPUS_DIR="${REPO}/docs/scripts"
[ -d "$CORPUS_DIR" ] || { echo "VERDICT: FAIL the docs/scripts corpus is absent: $CORPUS_DIR"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con269-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── the station: the real corpus, the real start document, THE ARTIFACT ──────
# Only the index is under test; the corpus and the start document are the live
# environment the index has to work in. The artifact is copied under the ONE name
# the start document links, whatever file name it arrived with.
mkdir -p "${STATION}/docs/scripts" || { echo "VERDICT: FAIL could not build the station"; exit 2; }
cp -f "$START_DOC" "${STATION}/README.md" || { echo "VERDICT: FAIL could not copy the start document"; exit 2; }
for f in "$CORPUS_DIR"/*.md; do
    [ -f "$f" ] || continue
    cp -f "$f" "${STATION}/docs/scripts/" || { echo "VERDICT: FAIL could not copy the corpus file: $(basename "$f")"; exit 2; }
done
cp -f "$ARTIFACT" "${STATION}/docs/scripts/README.md" || { echo "VERDICT: FAIL could not install the artifact into the station"; exit 2; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact is an index (a Markdown document carrying a link) ───────
if grep -qE '\]\([^)]+\.md' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact carries at least one Markdown .md link, so it is the index under test"
else
    bad "E0: the artifact carries no Markdown .md link" "refusing to grade a file that is not the docs/scripts index"
fi

# ── the observation: the real instrument walks the station ───────────────────
# `--check --json` is the instrument's own machine output (§11.4.115(F)); the
# guard reads counts, never prose, and never invents a number of its own.
# The instrument's exit status is NOT the count: `--check` exits 1 when orphans
# exceed the permitted number, which is a MEASURED result and must not be read as
# "the instrument could not run". Only status > 1 (or output that is not JSON) is
# a refusal, and only then does this guard refuse.
walk() { # $1 = output file for the raw JSON; echoes "IN_SCOPE REACHED ORPHANS ARTIFACT_REACHED"
    local rc
    python3 -I "$INSTRUMENT" --check --json --root "$STATION" >"$1" 2>"${1}.err"
    rc=$?
    if [ "$rc" -gt 1 ]; then
        return "$rc"
    fi
    python3 -I - "$1" <<'PY'
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, ValueError):
    raise SystemExit(3)
orphans = data.get("orphan_paths") or []
print(
    int(data.get("documents_in_scope") or 0),
    int(data.get("documents_reached") or 0),
    int(data.get("orphans") or 0),
    "no" if "docs/scripts/README.md" in orphans else "yes",
)
PY
}

JSON1="${STATION}/walk-1.json"
if counts="$(walk "$JSON1")"; then
    # `counts` is "<in_scope> <reached> <orphans> <artifact_reached>"; split it
    # with positional parameters so the guard parses under POSIX `sh -n` too, the
    # way every other custody guard does (§11.4.67).
    set -- $counts
    in_scope="${1:-}"; reached="${2:-}"; orphans="${3:-}"; artifact_reached="${4:-}"
else
    rc=$?
    echo "VERDICT: FAIL the reachability instrument could not measure the station (rc ${rc}: $(tail -n 1 "${JSON1}.err" 2>/dev/null))"
    exit 2
fi

# ── N0: the walk entered the corpus (a zero from a blind walk proves nothing) ─
if [ "${in_scope:-0}" -ge 100 ] && [ "${reached:-0}" -ge 100 ]; then
    ok "N0: instrument needle -- the walk measured ${in_scope} document(s) in scope and reached ${reached}, so a zero orphan count is a measurement"
else
    bad "N0: the walk saw ${in_scope:-0} in scope and reached ${reached:-0}" \
        "a walk that never entered the corpus cannot distinguish a clean index from a blind instrument (§11.4.201(6))"
fi

# ── N1: the artifact is part of the graph it is being graded on ──────────────
if [ "$artifact_reached" = "yes" ]; then
    ok "N1: acceptance needle -- the start document reaches docs/scripts/README.md, so the artifact is in the walked graph"
else
    bad "N1: the start document does not reach docs/scripts/README.md" \
        "grading an index nothing links would state nothing about reachability"
fi

# ── A0: the defect surface -- the index must leave no document orphaned ──────
if [ "${orphans:-1}" -eq 0 ]; then
    ok "A0: the deployed index leaves 0 of ${in_scope} document(s) unreached (the CON-269 defect is absent)"
else
    bad "A0: the deployed index leaves ${orphans} of ${in_scope} document(s) unreached -- a docs/scripts guide no link path from README reaches (the CON-269 defect)" \
        "R18's 'no orphan under docs/' claim is false for those documents"
fi

# ── N2: determinism — the same station measured twice must agree ─────────────
JSON2="${STATION}/walk-2.json"
if counts2="$(walk "$JSON2")"; then
    set -- $counts2
    in_scope2="${1:-}"; reached2="${2:-}"; orphans2="${3:-}"
    if [ "$in_scope2" = "${in_scope:-}" ] && [ "$reached2" = "${reached:-}" ] && [ "$orphans2" = "${orphans:-}" ]; then
        ok "N2: the live observation is repeatable (${in_scope2} in scope, ${reached2} reached, ${orphans2} orphan(s) both times)"
    else
        bad "N2: the live observation is not repeatable" \
            "first ${in_scope:-?}/${reached:-?}/${orphans:-?}, second ${in_scope2}/${reached2}/${orphans2}"
    fi
else
    bad "N2: the second walk could not be completed" "a verdict that cannot be repeated is not a verdict (§11.4.50)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the reachability walk over the deployed index was observed through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1

#!/usr/bin/env bash
# cm_status_summary_exists_for_every_status.sh — CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS (§11.4.56).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.56 gives every integration Status.md a two-audience companion so the
# non-developer view can never diverge from the engineering view, and names this
# gate verbatim:
#
#   "`CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` — for every `docs/**/Status.md`,
#    the sibling `Status_Summary.md` MUST exist (+ HTML + PDF) with mtime ≥
#    Status.md mtime − tolerance."
#
# Checks:
#   C0 control needle — a synthetic pair of integration directories (one with the
#      full companion trio, one with the Status.md only) is scanned first; if the
#      detector flags the wrong directory or misses the bare one, the gate is
#      BLIND (exit 2) and claims nothing (§11.4.201(7)(b)).
#   C1 the scan found at least one Status.md; zero is SKIP (exit 3), because
#      §11.4.56 binds wherever §11.4.45 applies and a project with no
#      domain-scoped Status docs owes nothing (§11.4.96 latent binding).
#   C2 every Status.md has the sibling Status_Summary.md.
#   C3 every Status.md has the sibling Status_Summary.html export.
#   C4 every Status.md has the sibling Status_Summary.pdf export.
#   C5 the summary markdown is not older than its Status.md (minus tolerance).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the COMPANION SET exists and is not older than its source. It
# does NOT prove the summary's two-audience content (that is
# CM-STATUS-SUMMARY-TWO-AUDIENCE), its §11.4.44 revision header (that is
# CM-STATUS-SUMMARY-REVISION-HEADER), or that the HTML/PDF were regenerated FROM
# the current markdown (mtime ordering is the anchor's own stated proof, and a
# hand-touched file defeats it — the sync wrapper, not this gate, owns content
# freshness).
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_status_summary_exists_for_every_status.sh [--root DIR] [--scope RELPATH]
#                                                [--tolerance SECONDS] [--quiet]
#     --root DIR          project root (default: this script's repository)
#     --scope RELPATH     directory scanned for `*/Status.md`
#                         (default: docs — the §11.4.56 `<domain>/<integration>`
#                         tree)
#     --tolerance SECONDS how much older the summary may be (default 0; the
#                         anchor's "− tolerance" is consumer DATA per §11.4.35)
#     --quiet             suppress PASS lines
#     -h|--help           print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   `<root>/<scope>/**/Status.md` and their sibling files. No environment
#   variable affects the verdict.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, then a summary line naming the count.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle tree lives in a `mktemp -d`, removed
#   on exit. bash, find, stat, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.56 (the anchor), §11.4.45 (Status.md per integration), §11.4.44
#   (revision header — the sibling gate), §11.4.12/§11.4.53 (parity + mtime
#   discipline), §11.4.60 (composite docs sync), §11.4.96 (latent binding),
#   §11.4.201(7)(b), §1.1 (paired mutation:
#   cm_status_summary_exists_for_every_status_mutation_test.sh), §11.4.18
#   (guide: docs/scripts/cm_status_summary_exists_for_every_status.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no Status.md in scope) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SCOPE="docs"
TOLERANCE=0
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --scope) [ $# -ge 2 ] || { echo "${GATE}: --scope needs a value" >&2; exit 64; }; SCOPE="$2"; shift 2 ;;
        --tolerance) [ $# -ge 2 ] || { echo "${GATE}: --tolerance needs a value" >&2; exit 64; }; TOLERANCE="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,85p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
case "$TOLERANCE" in ''|*[!0-9]*) echo "${GATE}: --tolerance must be a non-negative integer" >&2; exit 64 ;; esac

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_status_summary.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# scan <dir> : every Status.md under <dir>, sorted, as paths relative to <dir>
scan() {
    [ -d "$1" ] || return 0
    ( cd "$1" && find . -type f -name 'Status.md' -print 2>/dev/null | LC_ALL=C sort )
}

# missing_companions <dir> <relpath> : one line per absent/inferior sibling
COMPLAINTS=""
complain() { COMPLAINTS="${COMPLAINTS}$1; "; }

audit_one() { # audit_one <root> <relpath-to-Status.md>  -> appends to COMPLAINTS
    local base="$1" rel="$2" dir summary mtime_status mtime_summary
    dir="$(dirname "$rel")"
    summary="$dir/Status_Summary.md"
    [ -f "$base/$summary" ] || { complain "$rel: no sibling Status_Summary.md"; return 0; }
    [ -f "$base/$dir/Status_Summary.html" ] || complain "$rel: no sibling Status_Summary.html"
    [ -f "$base/$dir/Status_Summary.pdf" ] || complain "$rel: no sibling Status_Summary.pdf"
    mtime_status="$(stat -c '%Y' "$base/$rel" 2>/dev/null || echo '')"
    mtime_summary="$(stat -c '%Y' "$base/$summary" 2>/dev/null || echo '')"
    case "$mtime_status$mtime_summary" in
        ''|*[!0-9]*) complain "$rel: cannot read mtimes (summary freshness unproven)" ; return 0 ;;
    esac
    if [ "$((mtime_summary + TOLERANCE))" -lt "$mtime_status" ]; then
        complain "$rel: Status_Summary.md (${mtime_summary}) is older than Status.md (${mtime_status}) beyond the ${TOLERANCE}s tolerance"
    fi
    return 0
}

# ── C0: certify the detector on a synthetic tree ────────────────────────────
NEEDLE="$WORK/needle"
mkdir -p "$NEEDLE/alpha" "$NEEDLE/beta"
printf '# Alpha — Status\n' > "$NEEDLE/alpha/Status.md"
printf '# Alpha — Status Summary\n' > "$NEEDLE/alpha/Status_Summary.md"
printf '<html></html>\n' > "$NEEDLE/alpha/Status_Summary.html"
printf '%%PDF\n' > "$NEEDLE/alpha/Status_Summary.pdf"
printf '# Beta — Status\n' > "$NEEDLE/beta/Status.md"
COMPLAINTS=""
needle_hits="$(scan "$NEEDLE")"
[ -n "$needle_hits" ] || blind "the scan found no Status.md in a tree carrying two of them"
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    audit_one "$NEEDLE" "$rel"
done <<< "$needle_hits"
case "$COMPLAINTS" in
    *'alpha/Status.md'*) blind "the detector complained about a directory that carries the complete companion set — the instrument over-reports, so a real finding could not be trusted" ;;
    *'beta/Status.md: no sibling Status_Summary.md'*) pass "C0 control needle: the detector flags the bare integration (beta) and not the complete one (alpha)" ;;
    *) blind "the detector did not flag the planted bare integration — a null on the real tree would be blindness, not compliance (got: ${COMPLAINTS:-nothing})" ;;
esac

# ── C1: discover Status.md docs ─────────────────────────────────────────────
STATUS_DOCS="$(scan "$ROOT/$SCOPE")"
if [ -z "$STATUS_DOCS" ]; then
    skip "no Status.md under ${SCOPE}/ — §11.4.56 binds wherever §11.4.45 applies, and this project declares no domain-scoped integration Status doc"
fi
N_DOCS="$(printf '%s\n' "$STATUS_DOCS" | grep -c . || true)"
pass "C1 discovered ${N_DOCS} Status.md doc(s) under ${SCOPE}/"

# ── C2..C5: every Status.md has a current companion set ────────────────────
COMPLAINTS=""
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    audit_one "$ROOT/$SCOPE" "$rel"
done <<< "$STATUS_DOCS"

if [ -z "$COMPLAINTS" ]; then
    pass "C2..C5 every Status.md carries Status_Summary.md + .html + .pdf and is not older than its source"
else
    fail "C2..C5 the §11.4.56 companion set is incomplete or stale — ${COMPLAINTS}"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — all ${N_DOCS} Status.md doc(s) under ${SCOPE}/ carry a current Status_Summary.md + .html + .pdf companion"
exit 0

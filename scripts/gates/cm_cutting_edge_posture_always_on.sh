#!/usr/bin/env bash
# cm_cutting_edge_posture_always_on.sh — CM-CUTTING-EDGE-POSTURE-ALWAYS-ON gate (§11.4.260).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.260 mandates that every work product is built for cutting-edge
# enterprise quality aimed at production deployment, and pins a CLOSED set of
# ten production-readiness invariants (functional completeness, observability,
# resilience, security, performance, maintainability, deployability,
# documentability, testability, operational runbook) that every change is
# expected to satisfy. Its registered deferral (OWED-GATE-016) recorded this
# gate as "blocked: depends on the production-readiness tracker landing first";
# the tracker landed as CM-PRODUCTION-READINESS-TRACKER-PRESENT, so the blocker
# is expired and the remaining question is decidable: is each invariant
# EVALUATED for each declared component, or is a component silently carried with
# unexamined invariants?
#
# "Always on" is operationalised as the property a machine can decide: the
# tracker's per-component matrix has NO unexamined invariant. A component row
# that leaves an invariant column blank has not evaluated that invariant, which
# is exactly the "nasty surprise" the anchor exists to prevent — a component
# that looks ready because nobody looked at one of its invariants.
#
# Checks:
#   C1 the tracker exists at its declared path (default docs/PRODUCTION_READINESS.md);
#   C2 the matrix header declares the CLOSED ten-invariant column set (all ten,
#      no extras inside the invariant columns);
#   C3 every per-component data row carries a value in every invariant column,
#      each drawn from the closed symbol set {G, A, R, N/A, UNK};
#   C4 at least one component row exists — zero declared components ⇒ SKIP
#      (exit 3), NEVER a PASS: absence of evidence is not evidence of posture.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# Every check here is a "does this token appear / is this token legal"
# instrument. An absent token and a blind instrument print the same quiet
# nothing, so before any verdict the SAME instruments run against a synthetic
# sample where a planted valid matrix MUST be found, and two planted defect
# carriers MUST be rejected: an out-of-set token (`YELLOW`) and a row with a
# BLANK invariant cell. A needle that fails ⇒ BLIND (exit 2), never a claim.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves every declared component has EVALUATED all ten invariants
# with a legal symbol. It does NOT prove any cell's claim is true: a `G` citing
# evidence that does not exist, or a stale cell, is a §11.4.262 / §11.4.226
# matter owned by CM-PRODUCTION-READINESS-TRACKER-PRESENT's declared gap and by
# the evidence gates, not by this one.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_cutting_edge_posture_always_on.sh [--root <project-root>] [--path <relpath>] [--quiet]
#     --root DIR    project root (default: this script's repository)
#     --path REL    tracker path relative to the root
#                   (default: docs/PRODUCTION_READINESS.md)
#     --quiet       suppress PASS lines (FAIL/BLIND/SKIP lines always print)
#     -h|--help     print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The tracker document. No environment variable affects the verdict.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.260 (the anchor), §11.4.259 (the badge the tracker feeds), §11.4.35
#   (the tracker path is consumer DATA), §11.4.201(1)/(6)/(7)(b), §11.4.6,
#   §1.1 (paired mutation: cm_cutting_edge_posture_always_on_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_cutting_edge_posture_always_on.md),
#   OWED-GATE-016 (the deferral this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (tracker present, no component declared)
#   · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CUTTING-EDGE-POSTURE-ALWAYS-ON"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RELPATH="docs/PRODUCTION_READINESS.md"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --path)  [ $# -ge 2 ] || { echo "${GATE}: --path needs a value" >&2; exit 64; }; RELPATH="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
DOC="$ROOT/$RELPATH"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# The CLOSED invariant column set (§11.4.260's ten clauses, in the anchor's order).
INVARIANTS=(F O R S P M D Doc T U)
# The CLOSED symbol set (§11.4.260's tracker legend: G green / A amber / R red /
# N/A no subject with a stated reason / UNK not established).
SYMBOLS=(G A R "N/A" UNK)

in_closed_set() { # in_closed_set <token>; 0 when the symbol is legal
    local t="$1" s
    for s in "${SYMBOLS[@]}"; do [ "$t" = "$s" ] && return 0; done
    return 1
}

# hdr_columns <file>: prints the invariant column names of the FIRST table header
# that declares every closed invariant token, or nothing.
# A table header is a `|`-line whose first cell is a component label and whose
# remaining cells are the invariant names.
# The verdict must be decided in END: a bare `exit 0` inside a rule still runs
# END, so an earlier `END { exit 1 }` reported 1 on a fully-valid needle — a
# false BLIND caught by this gate's own control needle. (Written without
# backticks inside the awk program, which would open a shell substitution.)
HDR_AWK='
BEGIN { n = split(env_inv, want, " ") }
/^[[:space:]]*\|/ {
    line = $0
    sub(/^[[:space:]]*\|/, "", line); sub(/\|[[:space:]]*$/, "", line)
    nc = split(line, cell, "|")
    if (nc < 2) next
    hit = 0
    for (i = 1; i <= n; i++) {
        found = 0
        for (j = 2; j <= nc; j++) {
            c = cell[j]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
            if (c == want[i]) { found = 1; break }
        }
        if (!found) break
        hit++
    }
    if (hit == n) { print nc - 1; ok = 1; exit }
}
END { if (ok) exit 0; exit 1 }
'

# row_report <file> <want-cols>: one line per data row of the DECLARING table,
# shaped `<rowno>\t<ncells>\t<comma-separated offending invariant names>`.
# Offending = blank cell, or a token outside the closed symbol set.
ROW_AWK='
BEGIN {
    n = split(env_inv, want, " ")
    legal["G"]=1; legal["A"]=1; legal["R"]=1; legal["N/A"]=1; legal["UNK"]=1
    intable = 0
}
function is_sep(s) { return s ~ /^[[:space:]]*:?-+:?[[:space:]]*$/ }
/^[[:space:]]*\|/ {
    line = $0
    sub(/^[[:space:]]*\|/, "", line); sub(/\|[[:space:]]*$/, "", line)
    nc = split(line, cell, "|")
    if (!intable) {
        hit = 0
        for (i = 1; i <= n; i++) {
            found = 0
            for (j = 2; j <= nc; j++) {
                c = cell[j]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
                if (c == want[i]) { found = 1; break }
            }
            if (!found) break
            hit++
        }
        if (hit == n) { intable = 1 }
        next
    }
    if (is_sep(cell[2])) next
    bad = ""
    for (i = 1; i <= n; i++) {
        c = cell[i + 1]
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
        if (c == "" || !(c in legal)) bad = bad (bad == "" ? "" : ",") want[i]
    }
    printf "%d\t%d\t%s\n", NR, nc, bad
    next
}
{ if (intable) intable = 0 }
'

# ── Control needles ───────────────────────────────────────────────────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_ceposture.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT

{
    printf '# Production readiness — component × invariant × evidence source\n\n'
    printf '| Component | F | O | R | S | P | M | D | Doc | T | U |\n'
    printf '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n'
    printf '| needle-component | G | N/A | A | G | A | G | G | G | G | UNK |\n'
} > "${needle_dir:?}/NEEDLE.md"

# defect carrier 1: a token outside the closed symbol set in an invariant cell
{
    printf '| Component | F | O | R | S | P | M | D | Doc | T | U |\n'
    printf '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n'
    printf '| needle-component | YELLOW | N/A | A | G | A | G | G | G | G | G |\n'
} > "${needle_dir:?}/NEEDLE_BAD_TOKEN.md"

# defect carrier 2: an UNEXAMINED invariant (blank cell)
{
    printf '| Component | F | O | R | S | P | M | D | Doc | T | U |\n'
    printf '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n'
    printf '| needle-component | G |  | A | G | A | G | G | G | G | G |\n'
} > "${needle_dir:?}/NEEDLE_BLANK.md"

export env_inv="${INVARIANTS[*]}"
hdr_cols="$(awk -v env_inv="$env_inv" "$HDR_AWK" "${needle_dir:?}/NEEDLE.md" 2>/dev/null)" \
    || blind "the header instrument did not see a known-present, fully-declaring matrix header (a zero on the tracker would be blindness, not absence)"
[ "${hdr_cols:-0}" -eq 10 ] \
    || blind "the header instrument reported ${hdr_cols:-0} invariant columns on a ten-invariant needle (it miscounts)"
row_seen="$(awk -v env_inv="$env_inv" "$ROW_AWK" "${needle_dir:?}/NEEDLE.md" 2>/dev/null)"
[ -n "$row_seen" ] || blind "the row instrument saw no data row in a known-present matrix"
case "$row_seen" in
    *$'\t') : ;;   # fields are "<rowno>\t<ncells>\t<badlist>": a trailing TAB is an EMPTY badlist
    *) blind "the row instrument reported a defect in a fully-valid needle row (it would fire on a clean row): ${row_seen}" ;;
esac
awk -v env_inv="$env_inv" "$ROW_AWK" "${needle_dir:?}/NEEDLE_BAD_TOKEN.md" 2>/dev/null | grep -q 'F' \
    || blind "the symbol instrument accepted 'YELLOW' as a legal invariant symbol (it would pass an out-of-set value)"
awk -v env_inv="$env_inv" "$ROW_AWK" "${needle_dir:?}/NEEDLE_BLANK.md" 2>/dev/null | grep -q 'O' \
    || blind "the row instrument accepted a BLANK invariant cell (it would pass an unexamined invariant)"
pass "control needles: header, row and closed-symbol instruments certified (including both defect carriers)"

# ── C1: the tracker exists ──────────────────────────────────────────────────
if [ ! -f "$DOC" ]; then
    fail "C1 no ${RELPATH} at ${ROOT} — §11.4.260's per-component × invariant tracker is the artefact this posture check reads; its absence is a missing mandated artefact, not an out-of-scope project"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 tracker present at ${RELPATH}"

# ── C2: the header declares the CLOSED ten-invariant set ────────────────────
declared_cols="$(awk -v env_inv="$env_inv" "$HDR_AWK" "$DOC" 2>/dev/null)" || declared_cols=""
if [ -z "$declared_cols" ]; then
    fail "C2 no table header declares all ten closed §11.4.260 invariants (${INVARIANTS[*]}) — a matrix missing an invariant column makes that invariant invisible for every component"
else
    pass "C2 the matrix header declares the closed ten-invariant set (${declared_cols} invariant column(s))"
fi

# ── C3/C4: every declared component has evaluated all ten invariants ────────
if [ -n "$declared_cols" ]; then
    rows="$(awk -v env_inv="$env_inv" "$ROW_AWK" "$DOC" 2>/dev/null)"
    n_rows=0
    if [ -n "$rows" ]; then n_rows="$(printf '%s\n' "$rows" | grep -c . || true)"; fi
    if [ "${n_rows:-0}" -eq 0 ]; then
        echo "⏭️  SKIP  C4 the tracker declares no per-component matrix row — nothing is claimed, so nothing is confirmed (§11.4.3: no PASS on absence)"
        echo "----------------------------------------------------------------------"
        echo "⏭️  ${GATE}: SKIP — tracker present with zero declared components; no posture claim to verify"
        exit 3
    fi
    pass "C3 ${n_rows} declared component row(s) found in the matrix"
    bad_rows="$(printf '%s\n' "$rows" | awk -F'\t' '$3 != "" { printf "row %s (%s offending: %s); ", $1, $2 " cells", $3 }')"
    if [ -z "$bad_rows" ]; then
        pass "C4 every declared component evaluates all ten closed invariants with a legal symbol"
    else
        fail "C4 unexamined or illegal invariant cells: ${bad_rows% }— each listed invariant is either BLANK (never evaluated) or outside the closed symbol set {G,A,R,N/A,UNK}"
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — every declared component has evaluated all ten closed §11.4.260 invariants"
exit 0

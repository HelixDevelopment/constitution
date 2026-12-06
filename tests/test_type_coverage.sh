#!/usr/bin/env bash
# tests/test_type_coverage.sh — §11.4.27 test-type coverage matrix verifier.
#
# Purpose
#   Recompute, from config/full_suite_manifest.tsv, how many declared test rows exist for each of the
#   15 §11.4.27 test types, and FAIL when that measured reality disagrees with the disposition table
#   recorded in docs/notes/test-type-coverage.md. The §11.4.27 breadth requirement ("the codebase MUST
#   be covered by every supported test type") is otherwise unprovable: a type with zero rows looked
#   exactly like a type with coverage, so the honest gap was invisible. This gate makes the gap
#   machine-checked and stops the recorded matrix from silently rotting as the manifest changes.
#
# Usage
#   tests/test_type_coverage.sh            # verify; exit 0 on perfect agreement
#   tests/test_type_coverage.sh --matrix   # print the measured matrix and exit 0 (no assertion)
#   tests/test_type_coverage.sh --help
#
# Inputs
#   config/full_suite_manifest.tsv   (READ ONLY — the census of test entry points; columns
#                                     "path kind class tier runner covered_by note", §11.4.40)
#   docs/notes/test-type-coverage.md (READ ONLY — the recorded disposition table)
#   .gitmodules + submodules/        (READ ONLY — probed only to keep the SKIP reasons truthful)
#   Environment: TEST_TYPE_COVERAGE_ROOT (optional repo root override; default = this file's repo)
#
# Outputs
#   stdout: one line per test type "<type>\t<measured>\t<recorded>\t<verdict>", a final TOTALS line,
#           and on drift a "DRIFT:" line naming every disagreement.
#   Exit codes: 0 = measured reality matches the recorded matrix (or --matrix/--help)
#               1 = DRIFT (a recorded COVERED type lost all its rows, a recorded SKIPPED type gained
#                   rows, a dependency submodule appeared/disappeared, or the doc lacks a type)
#               2 = CONFIG ERROR (manifest or doc missing/unreadable, or a manifest row is malformed)
#   No files are written except inside a mktemp -d scratch that is removed by an EXIT trap.
#
# Side-effects
#   None on the repository. Creates and deletes one mktemp -d scratch directory (§11.4.287: the path is
#   validated non-empty and under the temp root before any removal, and removal goes through
#   scripts/lib/safe_rm.sh). No network, no device, no writes to the manifest.
#
# Dependencies
#   bash (>=4.0 for associative arrays), awk, grep, sort, mktemp, sed. git is OPTIONAL: when absent the
#   submodule probe reports "git-not-available" and the two dependency-type rows are still bound by the
#   `.gitmodules` text probe, which needs no git.
#
# Determinism
#   Pure text census over two tracked files: no clocks, no network, no PIDs, no random order. Sorting is
#   explicit (LC_ALL=C). Two consecutive runs return byte-identical stdout (§11.4.50).
#
# Cross-references
#   §11.4.27  the mandate this gate measures (test-type breadth incl. Challenges + HelixQA)
#   §11.4.289 nothing here claims a live result; a zero row count is reported as a gap, never as a pass
#   §11.4.6   every cause is a measured count or an observed file, never a guess
#   §11.4.3   SKIPPED is a recorded terminal outcome with a reason, not a failure to be hidden
#   §11.4.201 the gate asserts the REAL condition (manifest rows) and fails closed on an unreadable input
#   §11.4.18  this documentation block; the external user guide is docs/testing/test_type_coverage.md
#   §11.4.40  the manifest and scripts/run_full_suite.sh it feeds
#   docs/notes/test-type-coverage.md  the recorded matrix this gate binds
#   docs/testing/test_type_coverage.md  the external user guide (§11.4.18 part 2)
#
# Last verified: 2026-12-04 (measured 9 COVERED / 2 PARTIAL / 4 SKIPPED, exit 0)
set -uo pipefail

ROOT="${TEST_TYPE_COVERAGE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
MANIFEST="$ROOT/config/full_suite_manifest.tsv"
DOC="$ROOT/docs/notes/test-type-coverage.md"
GITMODULES="$ROOT/.gitmodules"
SUBMODULES_DIR="$ROOT/submodules"
export LC_ALL=C

MODE="verify"
case "${1:-}" in
  --matrix) MODE="matrix" ;;
  --help|-h) sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) echo "unknown argument: $1 (try --help)" >&2; exit 2 ;;
esac

die() { echo "CONFIG ERROR: $*" >&2; exit 2; }

[ -d "$ROOT" ]    || die "repo root not found: $ROOT"
[ -r "$MANIFEST" ] || die "manifest unreadable: $MANIFEST"
[ -r "$DOC" ]      || die "recorded matrix unreadable: $DOC"

# Scratch (§11.4.287): mktemp -d, asserted non-empty and under the temp root, removed by a trap.
TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-type-coverage.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/test-type-coverage.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
# shellcheck disable=SC2329  # invoked indirectly: `trap cleanup EXIT` below
cleanup() {
  [ -n "${SB:-}" ] || return 0
  if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
    SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SB" >/dev/null 2>&1
  else
    rm -rf -- "${SB:?}"
  fi
}
trap cleanup EXIT

# --- census -------------------------------------------------------------------------------------
# A row is a non-comment line with >= 7 TAB-separated fields. Anything shorter is a malformed row and
# is a CONFIG ERROR, never silently skipped (§11.4.201 fail-closed).
BODY="$SB/body.tsv"
grep -v '^#' "$MANIFEST" > "$BODY" || true
[ -s "$BODY" ] || die "manifest has no data rows: $MANIFEST"

bad=$(awk -F'\t' 'NF<7{print NR": "NF" fields: "$0}' "$BODY")
[ -z "$bad" ] || die "malformed manifest rows (expected 7 TAB fields):
$bad"

TOTAL_ROWS=$(wc -l < "$BODY" | tr -d ' ')

# count_type <token...> — number of rows whose PATH column (lowercased) contains any given token.
count_type() {
  awk -F'\t' -v toks="$*" '
    BEGIN { n = split(toks, a, " "); c = 0 }
    { p = tolower($1)
      for (i = 1; i <= n; i++) if (index(p, a[i]) > 0) { c++; next } }
    END { print c }' "$BODY"
}

# The token sets are the ones documented in docs/notes/test-type-coverage.md; changing a token here
# without changing the document is exactly the drift this gate exists to catch.
declare -A TOK=(
  [unit]="test_unit"
  [integration]="test_integration"
  [e2e]="test_e2e"
  [full-automation]=""
  [security]="security/"
  [ddos]="ddos"
  [scaling]="scal"
  [chaos]="chaos"
  [stress]="stress"
  [performance]="perf"
  [benchmarking]="bench"
  [ui]="test_ui"
  [ux]="test_ux"
  [Challenges]="challeng"
  [HelixQA]="helixqa"
)
# Declared order matters for output stability only.
ORDER=(unit integration e2e full-automation security ddos scaling chaos stress performance
       benchmarking ui ux Challenges HelixQA)

RUNALL_ROWS=$(awk -F'\t' '$2=="runall"{c++} END{print c+0}' "$BODY")
# Carrier correction (§11.4.201(7)(a)): "challeng" matches the substring in "unchallenged". Count only
# rows that name a real Challenges artefact (a path segment or file stem), never a carrier word.
CHALLENGES_ROWS=$(awk -F'\t' 'tolower($1) ~ /(^|\/)(challenges?)(\/|$)|test_challenge|challenges_/ {c++} END{print c+0}' "$BODY")

measure() {
  local t="$1"
  case "$t" in
    full-automation) echo "$RUNALL_ROWS" ;;
    Challenges)      echo "$CHALLENGES_ROWS" ;;
    *)               count_type "${TOK[$t]}" ;;
  esac
}

# --- recorded dispositions from the doc ---------------------------------------------------------
# The matrix rows look like: "| 6 | ddos | 0 | **SKIPPED** | ... |". With -F'|', field 1 is the empty
# text before the leading pipe, so: $2 = number, $3 = type, $4 = recorded row count, $5 = disposition.
# Printed as "<first integer in the rows cell>\t<disposition>"; empty when the type is absent.
recorded_row() {
  local t="$1"
  awk -F'|' -v t="$t" '
    { ty = $3; gsub(/^[ \t]+|[ \t]+$/, "", ty)
      if (ty != t) next
      rows = $4; disp = $5
      gsub(/^[ \t]+|[ \t]+$/, "", disp); gsub(/\*/, "", disp)
      n = ""
      if (match(rows, /[0-9]+/)) n = substr(rows, RSTART, RLENGTH)
      print n "\t" disp; exit }' "$DOC"
}

# --- submodule probes (keep the SKIP reasons truthful) ------------------------------------------
gitmodules_names() { [ -r "$GITMODULES" ] && grep -oE '^[[:space:]]*path[[:space:]]*=.*' "$GITMODULES" | sed 's/.*=[[:space:]]*//' || true; }
probe_submodule() { # probe_submodule <name> -> present|declared-not-checked-out|absent
  local n="$1"
  if [ -d "$SUBMODULES_DIR/$n" ]; then echo "present"; return; fi
  if gitmodules_names | grep -qiE "(^|/)$n$"; then echo "declared-not-checked-out"; return; fi
  echo "absent"
}
CHALLENGES_PROBE="$(probe_submodule challenges)"
HELIXQA_PROBE="$(probe_submodule helixqa)"

# --- report -------------------------------------------------------------------------------------
printf '%-16s %8s %8s  %s\n' "TYPE" "MEASURED" "RECORDED" "VERDICT"
DRIFT=0
DRIFT_MSGS=()
MISSING_DOC=0
n_cov=0; n_part=0; n_skip=0

for t in "${ORDER[@]}"; do
  m="$(measure "$t")"
  case "$m" in ''|*[!0-9]*) die "non-numeric count for $t: '$m'" ;; esac
  rec_line="$(recorded_row "$t")"
  rec="${rec_line#*$'\t'}"
  doc_rows="${rec_line%%$'\t'*}"
  [ "$rec_line" = "$rec" ] && rec=""   # no TAB => type absent from the doc
  verdict="ok"
  if [ -z "$rec" ]; then
    MISSING_DOC=$((MISSING_DOC + 1))
    DRIFT_MSGS+=("$t: absent from the recorded matrix in docs/notes/test-type-coverage.md")
    verdict="DOC-MISSING"
    record="(absent)"
  else
    record="$rec"
    case "$rec" in
      COVERED) n_cov=$((n_cov + 1)) ;;
      PARTIAL) n_part=$((n_part + 1)) ;;
      SKIPPED) n_skip=$((n_skip + 1)) ;;
      *) DRIFT_MSGS+=("$t: recorded disposition '$rec' is not one of COVERED|PARTIAL|SKIPPED")
         verdict="BAD-DISPOSITION"; DRIFT=$((DRIFT + 1)) ;;
    esac
    # Assertion 1: the row count the document records must equal the count just measured. This is what
    # makes the recorded matrix non-stale in BOTH directions (a type gaining rows is drift too).
    if [ -n "$doc_rows" ] && [ "$doc_rows" -ne "$m" ] 2>/dev/null; then
      DRIFT_MSGS+=("$t: document records $doc_rows row(s) but the manifest measures $m — re-measure and update the matrix")
      [ "$verdict" = ok ] && verdict="DRIFT"
      DRIFT=$((DRIFT + 1))
    fi
    # Assertion 2: the disposition must be consistent with the measured count.
    # COVERED needs rows; SKIPPED needs none. PARTIAL is the honest middle.
    case "$rec" in
      COVERED) if [ "$m" -eq 0 ]; then
                 DRIFT_MSGS+=("$t: recorded COVERED but the manifest has 0 rows — coverage was lost or never existed")
                 [ "$verdict" = ok ] && verdict="DRIFT"; DRIFT=$((DRIFT + 1))
               fi ;;
      SKIPPED) if [ "$m" -ne 0 ]; then
                 DRIFT_MSGS+=("$t: recorded SKIPPED but the manifest now has $m row(s) — re-measure and update the matrix")
                 [ "$verdict" = ok ] && verdict="DRIFT"; DRIFT=$((DRIFT + 1))
               fi ;;
    esac
  fi
  printf '%-16s %8s %8s  %s\n' "$t" "$m" "$record" "$verdict"
done

# Dependency-submodule probe: a SKIPPED dependency type is only truthful while its submodule is
# genuinely absent. If one appears, the matrix must be re-measured (this is real drift).
#
# The probe fires ONLY while the type is still recorded SKIPPED. Once the type has rows and a recorded
# disposition off SKIPPED, a present submodule is the EXPECTED state — the incorporation this gate is
# asking for has happened — and firing here would be a false-positive refusal of a healthy tree
# (§11.4.201(1)): measured 2026-12-06, after submodules/helixqa was declared and registered, the
# unconditional form failed the gate on the real repository with three drifts of which two were the
# stale document (a real, fixable drift) and the third was this probe. Paired mutation:
# tests/gates/test_type_coverage_probe_mutation_test.sh asserts this conditional is load-bearing.
for pair in "Challenges:$CHALLENGES_PROBE" "HelixQA:$HELIXQA_PROBE"; do
  t="${pair%%:*}"; p="${pair#*:}"
  printf '%-16s %8s %8s  %s\n' "  submodule" "-" "$p" "$([ "$p" = absent ] && echo ok || echo NOTE)"
  if [ "$p" != "absent" ]; then
    probe_disp="$(recorded_row "$t" | cut -f2)"
    if [ "$probe_disp" = "SKIPPED" ]; then
      DRIFT_MSGS+=("$t: submodule probe changed to '$p' while the matrix still records SKIPPED — it is now available, so '${t}' can and must move off SKIPPED")
      DRIFT=$((DRIFT + 1))
    fi
  fi
done

echo "TOTALS: rows=$TOTAL_ROWS runall=$RUNALL_ROWS  COVERED=$n_cov PARTIAL=$n_part SKIPPED=$n_skip types=${#ORDER[@]}"

if [ "$MODE" = "matrix" ]; then
  echo "(--matrix: measurement only, no assertion)"
  exit 0
fi

if [ "$DRIFT" -ne 0 ] || [ "$MISSING_DOC" -ne 0 ]; then
  echo "DRIFT:"
  printf '  - %s\n' "${DRIFT_MSGS[@]}"
  echo "DRIFT: ${#DRIFT_MSGS[@]} disagreement(s) between config/full_suite_manifest.tsv and docs/notes/test-type-coverage.md"
  exit 1
fi

echo "OK: measured reality matches the recorded §11.4.27 test-type matrix"
exit 0

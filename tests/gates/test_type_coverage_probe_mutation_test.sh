#!/usr/bin/env bash
# tests/gates/test_type_coverage_probe_mutation_test.sh — paired §1.1 mutation for the dependency-submodule
# probe of tests/test_type_coverage.sh.
#
# Purpose
#   tests/test_type_coverage.sh marks a type SKIPPED only while its dependency submodule is genuinely
#   absent. When one appears the gate tells the operator to re-measure the matrix. Before 2026-12-06 that
#   instruction fired UNCONDITIONALLY, so the moment the submodule was actually incorporated and the type
#   registered with real rows, the gate failed a healthy tree forever — a §11.4.201(1) false-positive
#   refusal (measured: `HelixQA 1 SKIPPED DRIFT` plus `submodule - present NOTE` on the real repository
#   after submodules/helixqa was declared). The probe now fires only while the type is STILL recorded
#   SKIPPED. This file proves that conditional is load-bearing (mutating it away makes the guard case
#   fail) and that the guard case is not vacuous (the drift case still fires).
#
# Usage
#   bash tests/gates/test_type_coverage_probe_mutation_test.sh        # 0 all cases hold, 1 one broke
#   bash tests/gates/test_type_coverage_probe_mutation_test.sh --help # this block
#
# Inputs
#   tests/test_type_coverage.sh (the gate under test, unmodified). Nothing else from the repository:
#   every fixture is a throwaway tree built under a mktemp scratch root.
#
# Outputs
#   stdout: one `PASS <case> ...` / `FAIL <case> ...` line per case, then a `cases: PASS=n FAIL=n` line.
#   Exit: 0 when every case holds, 1 when any case breaks.
#
# Side-effects
#   Builds and removes fixture trees under $TMPDIR. The repository under test is never written.
#
# Dependencies
#   bash, mktemp, sed, grep, awk. No network, no clocks, no PIDs, no random order.
#
# Cross-references
#   tests/test_type_coverage.sh · §1.1 (mutation-paired gates) · §11.4.201(1) (no false-positive refusal) ·
#   §11.4.27(B) (the HelixQA incorporation that exposed the defect) · docs/mission/v74/P4_helixqa_gap.md
set -uo pipefail

ROOT="${TYPE_COVERAGE_MUTATION_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
GATE="$ROOT/tests/test_type_coverage.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,32p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }
[ -r "$GATE" ] || die "gate under test is missing: $GATE"

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-type-coverage-mut.XXXXXX")" || die "mktemp failed"
case "$SB" in "$TMPBASE"/test-type-coverage-mut.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 1 ;; esac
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

PASS_N=0; FAIL_N=0
pass() { echo "PASS $*"; PASS_N=$((PASS_N + 1)); }
fail() { echo "FAIL $*"; FAIL_N=$((FAIL_N + 1)); }

# fixture <dir> <helixqa_row_count> <helixqa_disposition>
#   A throwaway tree holding only what the gate reads: config/full_suite_manifest.tsv (one non-token row
#   plus the requested number of `helixqa` rows), docs/notes/test-type-coverage.md (all 15 types, every
#   other type honestly 0/SKIPPED) and a PRESENT submodules/helixqa directory — the condition under test.
fixture() {
  local d="$1" nrows="$2" disp="$3" t i=1
  mkdir -p "$d/config" "$d/docs/notes" "$d/submodules/helixqa" || return 1
  {
    echo "# fixture manifest (test_type_coverage probe mutation)"
    printf 'tests/fixture/neutral.sh\tsh\tentry\tdefault\tbash\t-\tfixture\n'
    while [ "$i" -le "$nrows" ]; do
      printf 'tests/helixqa/test_helixqa_%s.sh\tsh\tentry\tdefault\tbash\t-\tfixture\n' "$i"
      i=$((i + 1))
    done
  } >"$d/config/full_suite_manifest.tsv" || return 1
  {
    echo "# fixture matrix"
    echo "| # | type | rows | disposition | note |"
    for t in unit integration e2e full-automation security ddos scaling chaos stress performance \
             benchmarking ui ux Challenges HelixQA; do
      if [ "$t" = "HelixQA" ]; then
        printf '| 15 | %s | %s | **%s** | fixture |\n' "$t" "$nrows" "$disp"
      else
        printf '| 1 | %s | 0 | **SKIPPED** | fixture |\n' "$t"
      fi
    done
  } >"$d/docs/notes/test-type-coverage.md" || return 1
}

run_gate() { # run_gate <gate-path> <fixture-root> <logfile> -> echoes the exit code
  TEST_TYPE_COVERAGE_ROOT="$2" timeout -k 10 120 bash "$1" >"$3" 2>&1
  echo $?
}

# ---- case 1: the drift the probe exists for still fires -----------------------------------------
# Submodule PRESENT while the matrix still records the type SKIPPED => the operator must re-measure.
fixture "$SB/fixture-drift" 0 SKIPPED || die "fixture-drift could not be built"
RC="$(run_gate "$GATE" "$SB/fixture-drift" "$SB/drift.log")"
if [ "$RC" = 1 ] && grep -q "while the matrix still records SKIPPED" "$SB/drift.log"; then
  pass "case_drift_fires a present submodule with a still-SKIPPED matrix fails the gate (exit 1, reason printed)"
else
  fail "case_drift_fires expected exit 1 with the SKIPPED-matrix reason, got exit $RC; output:"; sed -n '1,20p' "$SB/drift.log" | sed 's/^/    /'
fi

# ---- case 2: CONTROL — the false-positive the conditional prevents is gone ----------------------
# Same present submodule, but the type is registered (1 row) and recorded PARTIAL: the incorporation the
# probe was asking for HAS happened, so the gate must be green. Cross-checked with the OK needle so a
# crash cannot masquerade as success.
fixture "$SB/fixture-ok" 1 PARTIAL || die "fixture-ok could not be built"
RC="$(run_gate "$GATE" "$SB/fixture-ok" "$SB/ok.log")"
if [ "$RC" = 0 ] && grep -q "OK: measured reality matches" "$SB/ok.log"; then
  pass "case_registered_is_green a present submodule with a registered PARTIAL type passes the gate (exit 0, OK needle)"
else
  fail "case_registered_is_green expected exit 0 with the OK needle, got exit $RC; output:"; sed -n '1,20p' "$SB/ok.log" | sed 's/^/    /'
fi

# ---- case 3: PAIRED MUTATION — the conditional is load-bearing ---------------------------------
# Copy the gate and replace `if [ "$probe_disp" = "SKIPPED" ]; then` with `if true; then`, i.e. restore
# the pre-fix unconditional behaviour. The guard case above must now FAIL: if it still passes, the
# conditional is decoration (§1.1).
MUT="$SB/gate-mutated.sh"
sed 's/^\( *\)if \[ "\$probe_disp" = "SKIPPED" \]; then/\1if true; then/' "$GATE" >"$MUT" || die "sed failed"
if cmp -s "$GATE" "$MUT"; then
  fail "case_mutation_applied the mutation left the gate byte-identical — the substitution no longer matches the gate text, so this case proves nothing"
else
  RC="$(run_gate "$MUT" "$SB/fixture-ok" "$SB/mut.log")"
  if [ "$RC" = 1 ] && grep -q "while the matrix still records SKIPPED" "$SB/mut.log"; then
    pass "case_mutation_applied the gate with the conditional removed FAILS the registered fixture (exit 1) — the conditional is load-bearing"
  else
    fail "case_mutation_applied the mutated gate returned exit $RC on the registered fixture (want 1) — the conditional is not load-bearing; output:"; sed -n '1,20p' "$SB/mut.log" | sed 's/^/    /'
  fi
fi

echo "cases: PASS=$PASS_N FAIL=$FAIL_N"
[ "$FAIL_N" -eq 0 ]

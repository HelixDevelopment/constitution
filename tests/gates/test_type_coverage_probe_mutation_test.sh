#!/usr/bin/env bash
# tests/gates/test_type_coverage_probe_mutation_test.sh — paired §1.1 mutations for tests/test_type_coverage.sh.
#
# Purpose
#   tests/test_type_coverage.sh makes two claims machine-checked: that every manifest row names a real
#   entry point, and that a type may read COVERED only when a registered paired §1.1 mutation test for it
#   or an observed-RED record is found and opened. Both were added on 2026-12-06 after the gate was
#   measured validating TEXT and no test: a fixture whose only manifest rows were ghost paths
#   (`tests/unit/test_unit_ghost.sh`, `tests/security/test_DOES_NOT_EXIST.sh`, `tests/ddos/test_ghost.sh`
#   — none on disk) printed `security 1 COVERED ok`, `ddos 1 COVERED ok` and exited 0 "OK".
#
#   This file proves every guard is load-bearing (§1.1), that each guard's failure case really fires
#   (not vacuous), and that no guard refuses a healthy tree (§11.4.201(1)):
#     case_ghost_paths_exit2      RED: ghost rows are a CONFIG ERROR (exit 2), never a silent pass
#     case_dangling_symlink_ok    CONTROL: a row naming a dangling symlink is still a real entry point
#     case_unproven_covered_fails RED: COVERED without proof is UNPROVEN and FAILs (exit 1)
#     case_proven_by_mutation_ok  CONTROL: COVERED + a registered mutation test is green (exit 0)
#     case_proven_by_red_record_ok CONTROL: COVERED + an observed-RED record named by the matrix is green
#     case_mutation_path_check    PAIRED MUTATION: neutralize the existence guard -> the ghost fixture
#                                 passes, so the guard is load-bearing
#     case_mutation_proof_check   PAIRED MUTATION: neutralize the proof assertion -> the unproven
#                                 fixture passes, so the assertion is load-bearing
#     case_drift_fires / case_registered_is_green / case_probe_conditional (the pre-existing submodule
#                                 probe cases, unchanged in intent)
#
# Usage
#   bash tests/gates/test_type_coverage_probe_mutation_test.sh        # 0 all cases hold, 1 one broke
#   bash tests/gates/test_type_coverage_probe_mutation_test.sh --help # this block
#
# Inputs
#   tests/test_type_coverage.sh (the gate under test, unmodified). Nothing else from the repository:
#   every fixture is a throwaway tree built under a mktemp scratch root, and every path a fixture
#   manifest names is CREATED inside that tree — a fixture that named a path it did not create would
#   now be refused by the very guard under test.
#
# Outputs
#   stdout: one `PASS <case> ...` / `FAIL <case> ...` line per case, then a `cases: PASS=n FAIL=n` line.
#   Exit: 0 when every case holds, 1 when any case breaks.
#
# Side-effects
#   Builds and removes fixture trees under $TMPDIR. The repository under test is never written, and
#   $HOME is never reassigned (§11.4.287).
#
# Dependencies
#   bash, mktemp, sed, grep, awk, cmp, timeout. No network, no clocks, no PIDs, no random order.
#
# Cross-references
#   tests/test_type_coverage.sh · §1.1 (mutation-paired gates) · §11.4.201 (assert the real condition;
#   (1) no false-positive refusal) · §11.4.201(7)(a) (match the thing, not a carrier) ·
#   §11.4.27(B) (the HelixQA incorporation that exposed the submodule-probe defect) ·
#   docs/mission/v74/P4_helixqa_gap.md · docs/testing/test_type_coverage.md (external guide)
set -uo pipefail

ROOT="${TYPE_COVERAGE_MUTATION_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
GATE="$ROOT/tests/test_type_coverage.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 && !/^#/ { exit }' "${BASH_SOURCE[0]}"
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

ALL_TYPES="unit integration e2e full-automation security ddos scaling chaos stress performance benchmarking ui ux Challenges HelixQA"

# doc_matrix <dir> <type>=<rows>=<disposition>[=<evidence-cell>] ...
#   Writes docs/notes/test-type-coverage.md with all 15 types; a type not named is honestly 0/SKIPPED.
#   Plain `case` matching instead of an associative array: `set -u` plus an unset associative key is an
#   unbound-variable error on older bash, and a fixture builder must not be the thing that breaks.
doc_matrix() {
  local d="$1"; shift
  local spec t r disp cell i=1 hit rest rest2
  mkdir -p "$d/docs/notes" || return 1
  {
    echo "# fixture matrix"
    echo "| # | type | rows | disposition | note |"
    for t in $ALL_TYPES; do
      hit=""
      for spec in "$@"; do
        case "$spec" in "$t="*) hit="$spec"; break ;; esac
      done
      if [ -n "$hit" ]; then
        rest="${hit#*=}"
        r="${rest%%=*}"
        rest2="${rest#*=}"
        disp="${rest2%%=*}"
        cell="fixture"
        case "$rest2" in *"="*) cell="${rest2#*=}" ;; esac
        printf '| %s | %s | %s | **%s** | %s |\n' "$i" "$t" "$r" "$disp" "$cell"
      else
        printf '| %s | %s | 0 | **SKIPPED** | fixture |\n' "$i" "$t"
      fi
      i=$((i + 1))
    done
  } >"$d/docs/notes/test-type-coverage.md" || return 1
}

# write_row <dir> <repo-relative-path> [contents] — create the file a manifest row will name, so the
# row is a real entry point (the guard under test opens it).
write_row() {
  local d="$1" p="$2" body="${3:-#!/bin/sh\nexit 0}"
  mkdir -p "$d/$(dirname "$p")" || return 1
  printf '%b\n' "$body" >"$d/$p" || return 1
  chmod +x "$d/$p" 2>/dev/null || true
}

# add_manifest_row <dir> <path>
add_manifest_row() { printf '%s\tsh\tentry\tdefault\tbash\t-\tfixture\n' "$2" >>"$1/config/full_suite_manifest.tsv"; }

# new_fixture <dir> — a manifest with one neutral row. It deliberately does NOT create
# submodules/helixqa: a present dependency submodule while the matrix still records HelixQA SKIPPED is
# the submodule-probe drift the later cases test, so it must be opt-in per fixture.
new_fixture() {
  local d="$1"
  mkdir -p "$d/config" "$d/docs/notes" || return 1
  echo "# fixture manifest (test_type_coverage mutation)" >"$d/config/full_suite_manifest.tsv" || return 1
  write_row "$d" "tests/fixture/neutral.sh" || return 1
  add_manifest_row "$d" "tests/fixture/neutral.sh" || return 1
}

# new_fixture_with_helixqa <dir> — new_fixture plus a PRESENT submodules/helixqa: the condition the
# submodule-probe cases exist for.
new_fixture_with_helixqa() {
  new_fixture "$1" || return 1
  mkdir -p "$1/submodules/helixqa" || return 1
}

run_gate() { # run_gate <gate-path> <fixture-root> <logfile> -> echoes the exit code
  TEST_TYPE_COVERAGE_ROOT="$2" timeout -k 10 120 bash "$1" >"$3" 2>&1
  echo $?
}

# ================================================================================================
# The defect this file was extended for: ghost manifest rows counted as coverage.
# ================================================================================================

# ---- case 1: RED — ghost manifest rows are a CONFIG ERROR, never a silent pass -----------------
# The exact measured bluff: three rows naming paths absent from disk, the matrix recording them COVERED.
GHOST="$SB/fixture-ghost"
mkdir -p "$GHOST/config" "$GHOST/docs/notes" || die "fixture-ghost could not be built"
{
  echo "# ghost manifest: none of these paths exists on disk"
  printf 'tests/unit/test_unit_ghost.sh\tsh\tentry\tdefault\tbash\t-\tghost\n'
  printf 'tests/security/test_DOES_NOT_EXIST.sh\tsh\tentry\tdefault\tbash\t-\tghost\n'
  printf 'tests/ddos/test_ghost.sh\tsh\tentry\tdefault\tbash\t-\tghost\n'
} >"$GHOST/config/full_suite_manifest.tsv"
doc_matrix "$GHOST" unit=1=COVERED security=1=COVERED ddos=1=COVERED || die "ghost matrix could not be built"
RC="$(run_gate "$GATE" "$GHOST" "$SB/ghost.log")"
if [ "$RC" = 2 ] \
   && grep -q "name a path that does not exist" "$SB/ghost.log" \
   && grep -q "tests/security/test_DOES_NOT_EXIST.sh" "$SB/ghost.log" \
   && grep -q "tests/ddos/test_ghost.sh" "$SB/ghost.log" \
   && ! grep -q "COVERED ok" "$SB/ghost.log"; then
  pass "case_ghost_paths_exit2 ghost manifest rows are a CONFIG ERROR (exit 2) naming each absent path, and no type reads 'COVERED ok'"
else
  fail "case_ghost_paths_exit2 expected exit 2 + the absent paths + no 'COVERED ok', got exit $RC; output:"; sed -n '1,25p' "$SB/ghost.log" | sed 's/^/    /'
fi

# ---- case 2: CONTROL — a dangling symlink is a real entry point, not a missing path -----------
# This repository carries a DELIBERATE dangling-symlink fixture, so `-e` alone would refuse a healthy
# row (§11.4.201(1)). The row must be accepted; the run's verdict is then about the matrix, not the path.
DANG="$SB/fixture-dangling"
new_fixture "$DANG" || die "fixture-dangling could not be built"
mkdir -p "$DANG/tests/fixture" || die "dangling fixture dir"
ln -s /nonexistent/target/does/not/exist "$DANG/tests/fixture/broken_link" || die "symlink could not be created"
add_manifest_row "$DANG" "tests/fixture/broken_link"
doc_matrix "$DANG" || die "dangling matrix"
RC="$(run_gate "$GATE" "$DANG" "$SB/dangling.log")"
if [ "$RC" != 2 ] && ! grep -q "does not exist" "$SB/dangling.log" && ! grep -q "broken_link" "$SB/dangling.log"; then
  pass "case_dangling_symlink_ok a row naming a dangling symlink is accepted (exit $RC, no CONFIG ERROR) — the existence guard does not refuse a healthy row"
else
  fail "case_dangling_symlink_ok a dangling-symlink row was refused (exit $RC); output:"; sed -n '1,25p' "$SB/dangling.log" | sed 's/^/    /'
fi

# ---- case 3: RED — COVERED with no proving test is UNPROVEN and FAILs --------------------------
# Rows exist on disk (so the existence guard is satisfied) but nothing can FAIL for this type: no
# registered mutation test, no observed-RED record. The row count is not proof.
UNP="$SB/fixture-unproven"
new_fixture "$UNP" || die "fixture-unproven could not be built"
write_row "$UNP" "tests/unit/test_unit_plain.sh" || die "unproven row"
add_manifest_row "$UNP" "tests/unit/test_unit_plain.sh"
doc_matrix "$UNP" unit=1=COVERED || die "unproven matrix"
RC="$(run_gate "$GATE" "$UNP" "$SB/unproven.log")"
if [ "$RC" = 1 ] \
   && grep -qE '^unit .*UNPROVEN' "$SB/unproven.log" \
   && grep -q "recorded COVERED but nothing proves it" "$SB/unproven.log"; then
  pass "case_unproven_covered_fails a COVERED type with no mutation test and no observed-RED record is UNPROVEN (exit 1)"
else
  fail "case_unproven_covered_fails expected exit 1 with unit UNPROVEN, got exit $RC; output:"; sed -n '1,25p' "$SB/unproven.log" | sed 's/^/    /'
fi

# ---- case 4: CONTROL — COVERED proven by a registered mutation test is green --------------------
PROV="$SB/fixture-proven"
new_fixture "$PROV" || die "fixture-proven could not be built"
write_row "$PROV" "tests/unit/test_unit_plain.sh" || die "proven row"
write_row "$PROV" "tests/unit/test_unit_plain_mutations.sh" || die "proven mutation row"
add_manifest_row "$PROV" "tests/unit/test_unit_plain.sh"
add_manifest_row "$PROV" "tests/unit/test_unit_plain_mutations.sh"
doc_matrix "$PROV" unit=2=COVERED || die "proven matrix"
RC="$(run_gate "$GATE" "$PROV" "$SB/proven.log")"
if [ "$RC" = 0 ] && grep -q "OK: measured reality matches" "$SB/proven.log" \
   && grep -qE '^unit .*ok +mutation:tests/unit/test_unit_plain_mutations.sh' "$SB/proven.log"; then
  pass "case_proven_by_mutation_ok COVERED backed by a registered mutation test passes (exit 0, proof printed)"
else
  fail "case_proven_by_mutation_ok expected exit 0 with the mutation proof printed, got exit $RC; output:"; sed -n '1,25p' "$SB/proven.log" | sed 's/^/    /'
fi

# ---- case 5: CONTROL — COVERED proven by an observed-RED record named in the matrix is green ---
# The alternative proof form: the matrix's evidence column names a capture whose file name carries a
# RED token. The gate OPENS it; a name alone would be the text-trust this fix removes.
RED="$SB/fixture-red"
new_fixture "$RED" || die "fixture-red could not be built"
write_row "$RED" "tests/ux/test_ux_plain.sh" || die "red row"
add_manifest_row "$RED" "tests/ux/test_ux_plain.sh"
mkdir -p "$RED/docs/qa/fixture" || die "red evidence dir"
printf 'observed RED: tests/ux/test_ux_plain.sh exited 1 before the fix\n' >"$RED/docs/qa/fixture/ux_red_baseline.txt"
doc_matrix "$RED" ux=1=COVERED='`docs/qa/fixture/ux_red_baseline.txt` — capture' || die "red matrix"
RC="$(run_gate "$GATE" "$RED" "$SB/red.log")"
if [ "$RC" = 0 ] && grep -q "OK: measured reality matches" "$SB/red.log" \
   && grep -qE '^ux .*ok +red-record:docs/qa/fixture/ux_red_baseline.txt' "$SB/red.log"; then
  pass "case_proven_by_red_record_ok COVERED backed by an observed-RED record named in the matrix passes (exit 0)"
else
  fail "case_proven_by_red_record_ok expected exit 0 with the red-record proof printed, got exit $RC; output:"; sed -n '1,25p' "$SB/red.log" | sed 's/^/    /'
fi

# ---- case 6: PAIRED MUTATION — the row-existence guard is load-bearing -------------------------
# Neutralize the existence test (`[ ! -e "$ROOT/$row_path" ]` -> `false`) on a copy of the gate. The
# ghost fixture must then be accepted, proving the guard is what refuses it (§1.1).
MUT_PATH="$SB/gate-no-existence-check.sh"
sed 's/\[ ! -e "\$ROOT\/\$row_path" \]/false/' "$GATE" >"$MUT_PATH" || die "sed failed (existence)"
if cmp -s "$GATE" "$MUT_PATH"; then
  fail "case_mutation_path_check the mutation left the gate byte-identical — the substitution no longer matches the gate text, so this case proves nothing"
else
  RC="$(run_gate "$MUT_PATH" "$GHOST" "$SB/mut-path.log")"
  if [ "$RC" != 2 ] && ! grep -q "name a path that does not exist" "$SB/mut-path.log"; then
    pass "case_mutation_path_check with the existence guard neutralized the ghost fixture is no longer refused (exit $RC) — the guard is load-bearing"
  else
    fail "case_mutation_path_check the mutated gate still refused the ghost fixture (exit $RC) — the guard is not load-bearing; output:"; sed -n '1,25p' "$SB/mut-path.log" | sed 's/^/    /'
  fi
fi

# ---- case 7: PAIRED MUTATION — the proof-of-COVERED assertion is load-bearing ------------------
MUT_PROOF="$SB/gate-no-proof-check.sh"
sed 's/if \[ "\$rec" = "COVERED" \] && \[ -z "\$proof" \]; then/if false; then/' "$GATE" >"$MUT_PROOF" || die "sed failed (proof)"
if cmp -s "$GATE" "$MUT_PROOF"; then
  fail "case_mutation_proof_check the mutation left the gate byte-identical — the substitution no longer matches the gate text, so this case proves nothing"
else
  RC="$(run_gate "$MUT_PROOF" "$UNP" "$SB/mut-proof.log")"
  if [ "$RC" = 0 ] && ! grep -q "recorded COVERED but nothing proves it" "$SB/mut-proof.log"; then
    pass "case_mutation_proof_check with the proof assertion neutralized the unproven fixture passes (exit 0) — the assertion is load-bearing"
  else
    fail "case_mutation_proof_check the mutated gate still failed the unproven fixture (exit $RC) — the assertion is not load-bearing; output:"; sed -n '1,25p' "$SB/mut-proof.log" | sed 's/^/    /'
  fi
fi

# ================================================================================================
# The pre-existing submodule-probe cases (2026-12-06): a SKIPPED dependency type fires only while it is
# still recorded SKIPPED. Their fixtures are unchanged in intent; the rows they name are now created,
# because the existence guard would otherwise refuse them before the probe was ever reached.
# ================================================================================================

# fixture <dir> <helixqa_row_count> <helixqa_disposition>
fixture() {
  local d="$1" nrows="$2" disp="$3" i=1
  new_fixture_with_helixqa "$d" || return 1
  while [ "$i" -le "$nrows" ]; do
    write_row "$d" "tests/helixqa/test_helixqa_$i.sh" || return 1
    add_manifest_row "$d" "tests/helixqa/test_helixqa_$i.sh"
    i=$((i + 1))
  done
  doc_matrix "$d" "HelixQA=$nrows=$disp" || return 1
}

# ---- case 8: the drift the probe exists for still fires ----------------------------------------
fixture "$SB/fixture-drift" 0 SKIPPED || die "fixture-drift could not be built"
RC="$(run_gate "$GATE" "$SB/fixture-drift" "$SB/drift.log")"
if [ "$RC" = 1 ] && grep -q "while the matrix still records SKIPPED" "$SB/drift.log"; then
  pass "case_drift_fires a present submodule with a still-SKIPPED matrix fails the gate (exit 1, reason printed)"
else
  fail "case_drift_fires expected exit 1 with the SKIPPED-matrix reason, got exit $RC; output:"; sed -n '1,20p' "$SB/drift.log" | sed 's/^/    /'
fi

# ---- case 9: CONTROL — the false-positive the conditional prevents is gone ---------------------
fixture "$SB/fixture-ok" 1 PARTIAL || die "fixture-ok could not be built"
RC="$(run_gate "$GATE" "$SB/fixture-ok" "$SB/ok.log")"
if [ "$RC" = 0 ] && grep -q "OK: measured reality matches" "$SB/ok.log"; then
  pass "case_registered_is_green a present submodule with a registered PARTIAL type passes the gate (exit 0, OK needle)"
else
  fail "case_registered_is_green expected exit 0 with the OK needle, got exit $RC; output:"; sed -n '1,20p' "$SB/ok.log" | sed 's/^/    /'
fi

# ---- case 10: PAIRED MUTATION — the submodule-probe conditional is load-bearing ----------------
MUT="$SB/gate-mutated.sh"
sed 's/^\( *\)if \[ "\$probe_disp" = "SKIPPED" \]; then/\1if true; then/' "$GATE" >"$MUT" || die "sed failed"
if cmp -s "$GATE" "$MUT"; then
  fail "case_probe_conditional the mutation left the gate byte-identical — the substitution no longer matches the gate text, so this case proves nothing"
else
  RC="$(run_gate "$MUT" "$SB/fixture-ok" "$SB/mut.log")"
  if [ "$RC" = 1 ] && grep -q "while the matrix still records SKIPPED" "$SB/mut.log"; then
    pass "case_probe_conditional the gate with the conditional removed FAILS the registered fixture (exit 1) — the conditional is load-bearing"
  else
    fail "case_probe_conditional the mutated gate returned exit $RC on the registered fixture (want 1) — the conditional is not load-bearing; output:"; sed -n '1,20p' "$SB/mut.log" | sed 's/^/    /'
  fi
fi

echo "cases: PASS=$PASS_N FAIL=$FAIL_N"
[ "$FAIL_N" -eq 0 ]

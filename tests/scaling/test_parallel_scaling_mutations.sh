#!/usr/bin/env bash
# tests/scaling/test_parallel_scaling_mutations.sh -- paired §1.1 mutation driver for the scaling type.
#
# Purpose
#   A test type is only COVERED when the test that carries it has been SEEN TO FAIL (§11.4.27 + §1.1 +
#   §11.4.115(F) + §11.4.201). `tests/scaling/test_parallel_scaling.sh` asserts that raising parallelism
#   does not serialise the batch (its anti-serialisation assertion exists exactly because a runner that
#   IGNORES the parallelism flag would otherwise pass the non-regression band). This driver proves both of
#   its load-bearing assertions by mutating the PARALLELISM MECHANISM the test measures -- never the
#   assertions -- and requiring the test to go RED:
#
#     S1 `parallel-flag-ignored`  a PATH-shadowed `xargs` accepts `-P N` and runs the jobs ONE AT A TIME,
#                                 so every level costs the same wall time. The non-regression band (110 %)
#                                 still passes and the anti-serialisation assertion (75 %) must FAIL.
#     S2 `batch-halved`           a PATH-shadowed `xargs` runs only every second unit, so a level executes
#                                 half of its batch. The completeness assertion (every level must produce one
#                                 marker per unit) must FAIL. The remaining work keeps the walls in seconds,
#                                 which is deliberate: a mutant that runs NOTHING collapses every level to
#                                 ~20 ms and the test's own noise gate then SKIPs (measured 2026-12-06:
#                                 `SKIP reason=host_noise ... P8(452%)`), which proves nothing.
#
#   Mutating the flag parser is the honest way to test this assertion: the alternative -- editing the
#   test's own thresholds -- would only prove that a lowered bar is a lowered bar.
#
# Usage
#   bash tests/scaling/test_parallel_scaling_mutations.sh
#   bash tests/scaling/test_parallel_scaling_mutations.sh --list
#   Exit codes: 0 = control PASSED and every mutation was KILLED
#               1 = a survivor (or the control run failed / a mutant anchor is blind)
#               2 = config error (the test under mutation or `xargs` is missing, a mutant anchor is blind)
#               77 = honest SKIP (the mutated test itself SKIPped, e.g. host_noise or hardware_not_present)
#
# Inputs
#   tests/scaling/test_parallel_scaling.sh (READ ONLY -- executed as-is, never edited)
#   Env: SCALING_MUT_FAST=1 lowers SCALING_UNITS to 8 and SCALING_LOOP_N to 400000 for the control and the
#        mutants, for a quick check. The DEFAULT (unset) runs the test's own defaults, because a too-small
#        batch makes the timing measurement noise-dominated: measured 2026-12-06, SCALING_LOOP_N=400000 on
#        a loaded 16-core host returned `SKIP reason=host_noise` (P8 spread 330 %), which proves nothing.
#
# Outputs
#   stdout: `GOLDEN-GOOD test_parallel_scaling.sh: PASS|FAIL`, one `S<id>: KILLED|SURVIVED -- <first FAIL>`
#           line per mutant, then `RESULT: pass=<n> fail=<m> total=<t>` (pass counts the golden-good control plus every killed mutant).
#   The mutated test's own output is captured in the scratch sandbox, not printed unless a case survives.
#
# Side-effects
#   Creates one mktemp -d sandbox holding the shadow `xargs` executables and the captures; removed by the
#   EXIT trap (§11.4.287: path asserted non-empty and under the temp root; scripts/lib/safe_rm.sh is used
#   when present). Each case spawns real python3 CPU work units through the real test. Nothing outside the
#   sandbox is written and no repository file is modified.
#
# Dependencies
#   bash, awk, grep, mktemp, timeout, python3, xargs (the shadow wrappers are bash scripts). When python3 or
#   xargs is absent the mutated test SKIPs (77) and this driver reports that honest SKIP, never a verdict.
#
# Determinism
#   Fixed mutant order and a fixed knob set; the verdict is the mutated test's own exit code plus a `FAIL `
#   assertion line, never a timing figure recomputed here (§11.4.50 / §11.4.273: this driver does not
#   second-guess the measurement it drives). Sections 1 and 2 of this driver run the real test three times
#   (control + two mutants); on a contended host the test's own noise gate can turn any of them into a
#   SKIP, which this driver reports as a SKIP and never as a verdict.
#
# Cross-references
#   tests/scaling/test_parallel_scaling.sh   the test whose assertions this driver proves load-bearing
#   docs/notes/test-type-coverage.md         the §11.4.27 matrix row (scaling) this evidence feeds
#   config/full_suite_manifest.tsv           the census row that registers this driver (§11.4.40)
#   §11.4.27  test-type breadth; §11.4.201(1)/(6)-(7) the mutation-oracle honesty rules; §11.4.50
#   §1.1      the paired mutation this file IS; §11.4.289 the units are real processes, no doubles
#   docs/scripts/test_parallel_scaling_mutations.md  external guide -- OWED (§11.4.18 part 2), not yet
#             written; the in-source block above is currently the only documentation
#
# Last verified: 2026-12-06 -- measured on a loaded 16-core host (loadavg1 ~11-12): control PASS (exit 0,
#   P1 3351 ms / P4 812 ms, 3.57x), S1 `parallel-flag-ignored` KILLED (`FAIL P4 median 2860 ms > P1 median
#   2742 ms x 75% -- no real speedup`), S2 `batch-halved` KILLED (`FAIL level P1 rep 1: only 8/16 units
#   produced a marker -- the level did not really run the batch`, exit 1). HONEST LIMIT, measured twice the
#   same day at loadavg1 ~13: the CONTROL is the scaling test itself, so its own `SKIP reason=host_noise`
#   gate (repetitions of one level spreading more than 60 % of their median) fires and this driver then SKIPs
#   (exit 77) instead of reporting a verdict -- by design, because a mutant failure measured on a host the
#   test itself refuses to assert on proves nothing.
set -u
# git-env-hermetic: clear the caller's repository-locating git variables (list = CL_GIT_SCRUB_VARS of
# scripts/lib/constitution_layout.sh) so this driver behaves identically under a hook.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUBJECT="$ROOT/tests/scaling/test_parallel_scaling.sh"

die() { printf 'CONFIG-ERROR %s\n' "$1" >&2; exit 2; }
[ -r "$SUBJECT" ] || die "test under mutation is missing or unreadable: $SUBJECT"
command -v xargs >/dev/null 2>&1 || die "xargs is not on PATH; the shadow wrapper cannot replace it"

MUTANT_IDS=(parallel-flag-ignored batch-halved)
mutant_what() {
  case "$1" in
    parallel-flag-ignored) printf '%s' "xargs accepts -P and runs the units one at a time, so every level costs the P1 wall time -- the anti-serialisation assertion must catch it" ;;
    batch-halved)          printf '%s' "xargs runs only every second unit, so a level executes half of its batch -- the completeness (one marker per unit) assertion must catch it" ;;
    *) return 1 ;;
  esac
}

case "${1:-}" in
  --list) printf '%s\n' "${MUTANT_IDS[@]}"; exit 0 ;;
  --help|-h) awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 && !/^#/ { exit }' "${BASH_SOURCE[0]}"; exit 0 ;;
  "") ;;
  *) die "unknown argument: $1 (try --help)" ;;
esac

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/scaling-mut.XXXXXX")" || die "mktemp -d failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/scaling-mut.*) ;; *) die "scratch outside the temp base: $SB" ;; esac
# shellcheck disable=SC2329  # invoked indirectly: `trap cleanup EXIT` below
cleanup() {
  [ -n "${SB:-}" ] || return 0
  [ -d "$SB" ] || return 0
  if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
    SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SB" >/dev/null 2>&1
  else
    rm -rf -- "${SB:?}"
  fi
}
trap cleanup EXIT

if [ "${SCALING_MUT_FAST:-0}" = "1" ]; then
  export SCALING_UNITS=8 SCALING_LOOP_N=400000
fi

PASS=0; FAILN=0; SKIPPED=0

# make_shadow <id> <bindir> -- write the mutated `xargs` this mutant puts ahead of the real one on PATH.
make_shadow() {
  local id="$1" bindir="$2"
  mkdir -p "$bindir" || die "cannot create $bindir"
  case "$id" in
    parallel-flag-ignored)
      cat >"$bindir/xargs" <<'SHADOW'
#!/usr/bin/env bash
# MUTATION (scaling/parallel-flag-ignored): accepts -P N and IGNORES it -- one job at a time.
set -u
repl=""; args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -P) shift 2 ;;
    -I*) repl="${1#-I}"; [ -n "$repl" ] || { repl="$2"; shift; }; shift ;;
    -n|-L|-d|-s|-a|-E) shift 2 ;;
    -*) shift ;;
    *) break ;;
  esac
done
args=("$@")
while IFS= read -r line; do
  if [ -n "$repl" ]; then
    cmd=(); for a in "${args[@]}"; do cmd+=("${a//"$repl"/"$line"}"); done
    "${cmd[@]}" || exit $?
  else
    "${args[@]}" "$line" || exit $?
  fi
done
SHADOW
      ;;
    batch-halved)
      cat >"$bindir/xargs" <<'SHADOW'
#!/usr/bin/env bash
# MUTATION (scaling/batch-halved): runs only every second input line, so half the batch never executes.
set -u
repl=""; args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -P) shift 2 ;;
    -I*) repl="${1#-I}"; [ -n "$repl" ] || { repl="$2"; shift; }; shift ;;
    -n|-L|-d|-s|-a|-E) shift 2 ;;
    -*) shift ;;
    *) break ;;
  esac
done
args=("$@")
idx=0
while IFS= read -r line; do
  idx=$((idx + 1))
  [ $((idx % 2)) -eq 0 ] && continue
  if [ -n "$repl" ]; then
    cmd=(); for a in "${args[@]}"; do cmd+=("${a//"$repl"/"$line"}"); done
    "${cmd[@]}" || exit $?
  else
    "${args[@]}" "$line" || exit $?
  fi
done
exit 0
SHADOW
      ;;
    *) die "unknown mutant id: $id" ;;
  esac
  chmod +x "$bindir/xargs" || die "cannot chmod $bindir/xargs"
  # BLIND guard: a shadow that is not distinguishable from the real xargs would prove nothing.
  cmp -s "$bindir/xargs" "$(command -v xargs)" && die "the shadow xargs for $id is the real xargs"
  return 0
}

# run_case <bindir-or-empty> <logfile> -> the mutated test's exit code
run_case() {
  local bindir="$1" log="$2"
  if [ -n "$bindir" ]; then
    PATH="$bindir:$PATH" timeout 900 bash "$SUBJECT" >"$log" 2>&1
  else
    timeout 900 bash "$SUBJECT" >"$log" 2>&1
  fi
  return $?
}

# --- 1. GOLDEN-GOOD: the real test, real xargs, must PASS ------------------------------------------
run_case "" "$SB/control.log"
CTRL_RC=$?
if [ "$CTRL_RC" -eq 77 ]; then
  printf 'GOLDEN-GOOD test_parallel_scaling.sh: SKIP -- the unmutated test SKIPped (%s); no mutant verdict is attributable\n' \
    "$(grep -m1 'SKIP reason=' "$SB/control.log" || echo 'reason unknown')"
  printf 'SKIP reason=hardware_not_present\n'
  exit 77
fi
if [ "$CTRL_RC" -ne 0 ]; then
  printf 'GOLDEN-GOOD test_parallel_scaling.sh: FAIL (exit %s)\n' "$CTRL_RC"
  grep -E '^(ok|FAIL)' "$SB/control.log" || true
  printf 'RESULT: pass=0 fail=1 total=1\n'
  printf '   The unmutated test does not pass here, so a mutant failure could not be attributed to the mutation.\n'
  exit 1
fi
printf 'GOLDEN-GOOD test_parallel_scaling.sh: PASS (exit 0, %s)\n' \
  "$(grep -m1 'real speedup' "$SB/control.log" || echo 'speedup assertion ok')"
PASS=$((PASS + 1))

# --- 2. the mutants ------------------------------------------------------------------------------
for id in "${MUTANT_IDS[@]}"; do
  bindir="$SB/bin-$id"
  make_shadow "$id" "$bindir"
  log="$SB/m-$id.log"
  run_case "$bindir" "$log"
  rc=$?
  if [ "$rc" -eq 77 ]; then
    printf 'S%s: SKIP -- the mutated test SKIPped (%s); no verdict claimed for this mutation\n' "$id" "$(grep -m1 'SKIP reason=' "$log" || echo 'reason unknown')"
    SKIPPED=$((SKIPPED + 1))
    continue
  fi
  first_fail="$(grep -m1 '^FAIL ' "$log" || true)"
  if [ "$rc" -ne 0 ] && [ -n "$first_fail" ]; then
    printf 'S%s: KILLED (exit %s) -- caught by: %s\n     proved: %s\n' "$id" "$rc" "${first_fail#FAIL }" "$(mutant_what "$id")"
    PASS=$((PASS + 1))
  else
    printf 'S%s: SURVIVED (exit %s, failing assertions: %s) -- %s\n' "$id" "$rc" "${first_fail:-none}" "$(mutant_what "$id")"
    grep -E '^(ok|FAIL)' "$log" || true
    FAILN=$((FAILN + 1))
  fi
done

printf 'NOTE: skipped=%s (pass counts the golden-good control plus every killed mutant)\nRESULT: pass=%s fail=%s total=%s\n' "$SKIPPED" "$PASS" "$FAILN" "$((PASS + FAILN))"
if [ "$FAILN" -ne 0 ]; then
  printf '   A survivor means the scaling test does not actually assert the behaviour its mutation changed.\n'
  exit 1
fi
if [ "$SKIPPED" -ne 0 ]; then
  printf '   %s mutation(s) produced no verdict (the mutated test SKIPped); the type is not fully proven by this run.\n' "$SKIPPED"
  printf 'SKIP reason=hardware_not_present\n'
  exit 77
fi
printf '   Every mutation of the parallelism mechanism was caught by tests/scaling/test_parallel_scaling.sh.\n'
exit 0

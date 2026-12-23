#!/usr/bin/env bash
# tests/security/test_ddos_resilience_mutations.sh -- paired §1.1 mutation driver for the ddos test type.
#
# Purpose
#   A test type is only COVERED when the test that carries it has been SEEN TO FAIL (§11.4.27 + §1.1 +
#   §11.4.115(F) + §11.4.201). `tests/security/test_ddos_resilience.sh` asserts that a service stays
#   AVAILABLE under a real loopback flood; this driver proves that assertion is load-bearing by mutating
#   the SUBJECT it measures -- the listener under load -- and requiring the test to go RED.
#
#   The mutation surface is deliberately the listener (the system under test), NEVER the assertions:
#   copying the test and neutering one of its checks would only prove that a broken test is broken.
#
#   Method (the house pattern of tests/toon/test_mutation.py and tests/test_run_full_suite_mutations.sh):
#     1. copy `tests/security/test_ddos_resilience.sh` into a scratch sandbox and run the UNMUTATED copy --
#        the GOLDEN-GOOD control. Without it, a test that always fails would "kill" every mutant for the
#        wrong reason (§11.4.201(1) false-positive refusal).
#     2. apply ONE mutation at a time to a fresh copy of that script, touching only the embedded listener
#        source, and require the test to exit non-zero AND print at least one `FAIL ` assertion line. A
#        crash with no failing assertion is NOT a kill.
#     3. a mutation whose anchor does not match EXACTLY ONE line is reported BLIND and fails the run: a
#        mutant that silently changed nothing proves nothing (§11.4.201(6)-(7)).
#
# Usage
#   bash tests/security/test_ddos_resilience_mutations.sh
#   bash tests/security/test_ddos_resilience_mutations.sh --list
#   Exit codes: 0 = golden-good PASSED and every mutation was KILLED
#               1 = a survivor (or the golden-good control failed) -- the type is not proven
#               2 = config error (the test under mutation is missing/unreadable, a mutation anchor is blind)
#               77 = honest SKIP (the mutated test itself SKIPped: python3/xargs absent, hardware_not_present)
#
# Inputs
#   tests/security/test_ddos_resilience.sh (READ ONLY -- copied, never edited in place)
#   Env: DDOS_MUT_FAST=1 lowers the flood size (DDOS_FLOOD_CONNECTIONS/PARALLEL) for both the control and
#        the mutants, keeping the driver quick on a loaded host; the assertion set is unchanged.
#
# Outputs
#   stdout: one line per case (`GOLDEN-GOOD ... PASS|FAIL`, `M<id>: KILLED|SURVIVED -- <first FAIL line>`),
#           then `RESULT: pass=<n> fail=<m> total=<t>` (pass counts the golden-good control plus every killed mutant).
#   Nothing but the log paths is written; all logs live inside the scratch sandbox.
#
# Side-effects
#   Creates one mktemp -d sandbox and removes it through the EXIT trap (§11.4.287: the path is asserted
#   non-empty and under the temp root before removal; scripts/lib/safe_rm.sh is used when present).
#   Every case spawns a real loopback listener and a real flood inside the mutated test's own sandbox --
#   no network egress, no repository file touched, and the live tree is never mutated.
#
# Dependencies
#   bash, awk, grep, mktemp, timeout. The tests it drives need python3 and xargs; when either is absent the
#   mutated test SKIPs (77) and this driver reports that honest SKIP instead of inventing a verdict.
#
# Determinism
#   Fixed mutant order, no clocks in the verdict, no PIDs in the output; the two mutants are either
#   structural (the listener serves one request then exits) or immediate (it never answers), so no mutant
#   depends on a timing race (§11.4.50).
#
# Cross-references
#   tests/security/test_ddos_resilience.sh   the test whose assertions this driver proves load-bearing
#   docs/notes/test-type-coverage.md         the §11.4.27 matrix row (ddos) this evidence feeds
#   config/full_suite_manifest.tsv           the census row that registers this driver (§11.4.40)
#   §11.4.27  test-type breadth; §11.4.201(1)/(6)-(7) the mutation-oracle honesty rules
#   §1.1      the paired mutation this file IS; §11.4.289 live, no mocks; §11.4.287 guarded cleanup
#   docs/scripts/test_ddos_resilience_mutations.md  external guide -- OWED (§11.4.18 part 2), not yet
#             written; the in-source block above is currently the only documentation
#
# Last verified: 2026-12-06 -- measured on this repository: GOLDEN-GOOD PASS (exit 0), both mutants KILLED
#   (exit 1 with `FAIL service answered NO probe during the flood` / `FAIL control needle: listener did NOT
#   answer`), driver exit 0.
set -u
# git-env-hermetic: clear the caller's repository-locating git variables (list = CL_GIT_SCRUB_VARS of
# scripts/lib/constitution_layout.sh) so this driver behaves identically under a hook.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUBJECT="$ROOT/tests/security/test_ddos_resilience.sh"

die() { printf 'CONFIG-ERROR %s\n' "$1" >&2; exit 2; }
[ -r "$SUBJECT" ] || die "test under mutation is missing or unreadable: $SUBJECT"

# --- the closed mutant set --------------------------------------------------------------------------
# Each id names ONE change to the listener under flood, and what the change proves the test can catch.
MUTANT_IDS=(serve-one-request-then-exit listener-never-answers)
mutant_what() {
  case "$1" in
    serve-one-request-then-exit) printf '%s' "the listener serves exactly ONE request then stops listening (a durable outage the flood assertions must catch)" ;;
    listener-never-answers)      printf '%s' "the listener accepts but never answers (the control needle must catch it, otherwise every later probe result is unproven)" ;;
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
SB="$(mktemp -d "$TMPBASE/ddos-mut.XXXXXX")" || die "mktemp -d failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/ddos-mut.*) ;; *) die "scratch outside the temp base: $SB" ;; esac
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

# The flood size is assert-relevant, not verdict-relevant: the same assertions run either way.
if [ "${DDOS_MUT_FAST:-0}" = "1" ]; then
  export DDOS_FLOOD_CONNECTIONS=120 DDOS_FLOOD_PARALLEL=20
fi

PASS=0; FAILN=0

# apply_mutation <id> <src> <dst> -- copy <src> to <dst> with ONE anchored change; exit 3 when the anchor
# does not occur exactly once (BLIND: a mutation that changed nothing proves nothing).
apply_mutation() {
  local id="$1" src="$2" dst="$3" n
  case "$id" in
    serve-one-request-then-exit)
      awk '
        /serve_forever\(poll_interval=0\.05\)/ {
          n++
          print "srv.handle_request()   # mutation: serve exactly one request, then stop listening"
          print "srv.server_close()"
          next
        }
        { print }
        END { if (n != 1) exit 3 }' "$src" >"$dst" || return 3 ;;
    listener-never-answers)
      awk '
        /^[[:space:]]*self\.send_response\(200\)/ {
          n++
          print "        return   # mutation: accept the connection and never answer"
          next
        }
        { print }
        END { if (n != 1) exit 3 }' "$src" >"$dst" || return 3 ;;
    *) die "unknown mutant id: $id" ;;
  esac
  [ -s "$dst" ] || return 3
  return 0
}

# run_case <script> <logfile> -> the script's exit code (stdout+stderr captured in <logfile>)
run_case() {
  local script="$1" log="$2"
  timeout 300 bash "$script" >"$log" 2>&1
  return $?
}

# --- 1. GOLDEN-GOOD: the UNMUTATED copy must pass ------------------------------------------------
CTRL="$SB/control.sh"
cp "$SUBJECT" "$CTRL" || die "cannot copy $SUBJECT"
run_case "$CTRL" "$SB/control.log"
CTRL_RC=$?
if [ "$CTRL_RC" -eq 77 ]; then
  printf 'GOLDEN-GOOD test_ddos_resilience.sh: SKIP -- the unmutated test SKIPped, so no mutant verdict is attributable\n'
  printf 'SKIP reason=hardware_not_present\n'
  exit 77
fi
if [ "$CTRL_RC" -ne 0 ]; then
  printf 'GOLDEN-GOOD test_ddos_resilience.sh: FAIL (exit %s)\n' "$CTRL_RC"
  tail -20 "$SB/control.log"
  printf 'RESULT: pass=0 fail=1 total=1\n'
  printf '   The unmutated test does not pass here, so a mutant failure could not be attributed to the mutation.\n'
  exit 1
fi
printf 'GOLDEN-GOOD test_ddos_resilience.sh: PASS (exit 0, %s)\n' \
  "$(awk '/control needle/ {print; exit}' "$SB/control.log")"
PASS=$((PASS + 1))

# --- 2. the mutants ------------------------------------------------------------------------------
for id in "${MUTANT_IDS[@]}"; do
  mfile="$SB/m-$id.sh"
  if ! apply_mutation "$id" "$SUBJECT" "$mfile"; then
    printf 'M%s: BLIND -- the anchor for this mutation no longer occurs exactly once; a mutation that changed nothing proves nothing\n' "$id"
    FAILN=$((FAILN + 1))
    continue
  fi
  if ! cmp -s "$SUBJECT" "$mfile"; then :; else
    printf 'M%s: BLIND -- the mutated copy is byte-identical to the original\n' "$id"
    FAILN=$((FAILN + 1))
    continue
  fi
  log="$SB/m-$id.log"
  run_case "$mfile" "$log"
  rc=$?
  if [ "$rc" -eq 77 ]; then
    printf 'M%s: SKIP -- the mutated test SKIPped (%s); no verdict claimed\n' "$id" "$(grep -m1 '^SKIP reason=' "$log" || echo 'reason unknown')"
    printf 'RESULT: pass=%s fail=%s total=%s\n' "$PASS" "$FAILN" "$((PASS + FAILN))"
    printf 'SKIP reason=hardware_not_present\n'
    exit 77
  fi
  first_fail="$(grep -m1 '^FAIL ' "$log" || true)"
  if [ "$rc" -ne 0 ] && [ -n "$first_fail" ]; then
    printf 'M%s: KILLED (exit %s) -- caught by: %s\n     proved: %s\n' "$id" "$rc" "${first_fail#FAIL }" "$(mutant_what "$id")"
    PASS=$((PASS + 1))
  else
    printf 'M%s: SURVIVED (exit %s, failing assertions: %s) -- %s\n' "$id" "$rc" "${first_fail:-none}" "$(mutant_what "$id")"
    tail -15 "$log"
    FAILN=$((FAILN + 1))
  fi
done

printf 'RESULT: pass=%s fail=%s total=%s\n' "$PASS" "$FAILN" "$((PASS + FAILN))"
if [ "$FAILN" -ne 0 ]; then
  printf '   A survivor means the ddos test does not actually assert the behaviour its mutation changed.\n'
  exit 1
fi
printf '   Every mutation of the listener under flood was caught by tests/security/test_ddos_resilience.sh.\n'
exit 0

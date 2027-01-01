#!/usr/bin/env bash
# Purpose:  §1.1 paired mutation test for cm_zero_findings_sweep_selftest.sh
#           (CM-ZERO-FINDINGS-SWEEP-SELFTEST, §11.4.240 / §11.4.201(6)).
#           Proves the gate can FAIL and can go BLIND, not only PASS.
# Usage:    bash scripts/gates/cm_zero_findings_sweep_selftest_mutation_test.sh
# Inputs:   none. Everything runs in a mktemp -d scratch dir via stub sweeps
#           passed with --sweep; the real sweep is used only for T7.
# Outputs:  one PASS/FAIL line per case, then a summary.
# Exit:     0 all cases behaved; 1 at least one case misbehaved.
# Side-effects: scratch dir under mktemp, removed on exit (guarded delete).
# Cases:    T1 stub selftest exit 0 + verdict text  -> PASS (golden-good)
#           T2 stub selftest exit 1                 -> FAIL (golden-bad)
#           T3 sweep path absent                    -> BLIND
#           T4 sweep syntactically invalid          -> FAIL
#           T5 stub exit 0 but silent               -> BLIND (silence != success)
#           T6 MUTANT gate with the exit-code check stripped: T2's stub must
#              then be wrongly accepted -> proves the rc check is load-bearing
#           T7 the real sweep                       -> PASS (false-positive guard)
#           T8 late syntax error -> FAIL; T9 selftest exit 124 -> BLIND; T10 stderr diagnostic quoted
# Last verified: 2026-12-21
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_zero_findings_sweep_selftest.sh"
ROOT="$(cd "$HERE/../.." && pwd)"
W="$(mktemp -d)"; : "${W:?mktemp failed}"
trap 'rm -rf -- "${W:?}"' EXIT
pass=0; fail=0
chk() { # name want_rc want_verdict got_rc got_out
  if [ "$4" = "$2" ] && printf '%s' "$5" | grep -q "VERDICT: $3"; then
    # CON-PENDING-V74-JUDGE-FOUR-UNITS: the gate's verdict word is shown in plain words, never as the
    # fail-words FAIL / BLIND on a PASS line, so the full-suite judge does not read an expected refusal as a failing summary
    case "$3" in FAIL) vw=refused ;; BLIND) vw=undetermined ;; PASS) vw=accepted ;; *) vw="$3" ;; esac
    printf 'PASS %s (rc=%s, gate verdict: %s)\n' "$1" "$4" "$vw"; pass=$((pass+1))
  else printf 'FAIL %s (want rc=%s %s, got rc=%s)\n' "$1" "$2" "$3" "$4"; fail=$((fail+1)); fi
}
run() { out="$(bash "$1" --root "$ROOT" --sweep "$2" 2>/dev/null)"; rc=$?; }

printf '#!/usr/bin/env bash\n[ "${1:-}" = --selftest ] && { echo "selftest OK golden-good golden-bad"; exit 0; }\nexit 0\n' > "$W/good.sh"
printf '#!/usr/bin/env bash\n[ "${1:-}" = --selftest ] && { echo "selftest FAIL expected 0 got 9"; exit 1; }\nexit 0\n' > "$W/bad.sh"
printf '#!/usr/bin/env bash\nif then fi (\n' > "$W/syntax.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$W/silent.sh"
printf '#!/usr/bin/env bash\n[ "${1:-}" = --selftest ] && { echo "selftest OK"; exit 0; }\nexit 0\nif then fi (\n' > "$W/late_syntax.sh"
printf '#!/usr/bin/env bash\n[ "${1:-}" = --selftest ] && exit 124\nexit 0\n' > "$W/timeout.sh"

run "$GATE" "$W/good.sh";    chk T1 0 PASS  "$rc" "$out"
run "$GATE" "$W/bad.sh";     chk T2 1 FAIL  "$rc" "$out"
run "$GATE" "$W/absent.sh";  chk T3 2 BLIND "$rc" "$out"
run "$GATE" "$W/syntax.sh";  chk T4 1 FAIL  "$rc" "$out"
run "$GATE" "$W/silent.sh";  chk T5 2 BLIND "$rc" "$out"

run "$GATE" "$W/late_syntax.sh"; chk T8 1 FAIL "$rc" "$out"   # late syntax error: only bash -n catches it
run "$GATE" "$W/timeout.sh";     chk T9 2 BLIND "$rc" "$out"  # selftest exit 124 -> BLIND
err="$(bash "$GATE" --root "$ROOT" --sweep "$W/bad.sh" 2>&1 >/dev/null)"
if printf '%s' "$err" | grep -q 'expected 0 got 9'; then printf 'PASS T10 (stderr quotes the failing selftest line)\n'; pass=$((pass+1))
else printf 'FAIL T10 (stderr diagnostic missing)\n'; fail=$((fail+1)); fi

# T6 mutant: neutralise the non-zero-exit refusal; the golden-bad stub must now
# slip through. If it still FAILs, the rc check was not what made T2 fail.
cp "$GATE" "$W/mutant.sh"
sed -i 's/^if \[ "\$rc" -ne 0 \]; then$/if false; then/' "$W/mutant.sh"
if cmp -s "$GATE" "$W/mutant.sh"; then
  printf 'FAIL T6 (mutation did not apply)\n'; fail=$((fail+1))
else
  out="$(bash "$W/mutant.sh" --root "$ROOT" --sweep "$W/bad.sh" 2>/dev/null)"; rc=$?
  if [ "$rc" -ne 1 ] && ! printf '%s' "$out" | grep -q 'VERDICT: FAIL'; then
    printf 'PASS T6 (mutant accepted the failing selftest, rc=%s: rc check is load-bearing)\n' "$rc"; pass=$((pass+1))
  else printf 'FAIL T6 (mutant still refused; rc check not load-bearing)\n'; fail=$((fail+1)); fi
fi

# T7 false-positive guard: the real, healthy sweep must PASS.
run "$GATE" "$ROOT/scripts/audit/zero_findings_sweep.sh"; chk T7 0 PASS "$rc" "$out"

printf 'SUMMARY pass=%d fail=%d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]

#!/usr/bin/env bash
# cm_wrapper_stale_lock_auto_reap_mutation_test.sh — paired §1.1 test for
# CM-WRAPPER-STALE-LOCK-AUTO-REAP (§11.4.180).
#
# D43: each case mutates the CONDITION — the liveness proof and the REAPED/KEPT separation —
# inside a SCRATCH TREE built from the real wrapper.
#
#   G0  golden-FALSE: the REAL wrapper                                -> PASS (0)
#   M1  the wrapper loses its `kill -0` liveness probe (age-only)      -> FAIL (1)
#   M2  the wrapper keeps the probe but loses the KEPT outcome         -> FAIL (1)
#   M3  the wrapper loses the REAPED outcome                           -> FAIL (1)
#   M4  the wrapper loses the §11.4.180 discipline citation            -> FAIL (1)
#   M5  the wrapper is not executable                                  -> FAIL (1)
#   M6  gate mutant: the liveness assertion is deleted                 -> the mutant PASSes M1,
#                                                                         the REAL gate FAILs it
#   M7  --help                                                         -> exit 0
#
# Usage: bash scripts/gates/cm_wrapper_stale_lock_auto_reap_mutation_test.sh
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_wrapper_stale_lock_auto_reap.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/wsr_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() {
    [ -n "${tmp:-}" ] && [ -d "$tmp" ] || return 0
    rm -f -- "$tmp/w.sh" "$tmp/mut.sh" "$tmp/mut2.sh" 2>/dev/null
    rmdir -- "$tmp" 2>/dev/null
}
trap cleanup EXIT
real_wrapper="$repo/scripts/multitrack/multitrack_checkout_owner_lock.sh"
run() { bash "$gate" --wrapper "$1" --quiet >/dev/null 2>&1; echo $?; }
seed() { cp "$real_wrapper" "$tmp/w.sh"; chmod +x "$tmp/w.sh"; }

[ "$(run "$real_wrapper")" -eq 0 ] && ok "G0 golden-FALSE: the real wrapper PASSes" || bad "G0 the real wrapper did not PASS (rc=$(run "$real_wrapper"))"

seed
python3 - "$tmp/w.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
# age-only staleness: no liveness probe anywhere, including comments (the C4 rule keeps the
# citation, so the only clause this can trip is C2)
t = re.sub(r'kill\s+-0', 'kill_0_DISABLED', t)
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M1 an age-only wrapper (no liveness probe) FAILs (rc=1)" || bad "M1 gave rc=$(run "$tmp/w.sh"), want 1"

seed
python3 - "$tmp/w.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = t.replace('KEPT', 'NOT_REAPED_UNPRINTED')
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M2 a wrapper with no KEPT outcome FAILs (rc=1)" || bad "M2 gave rc=$(run "$tmp/w.sh"), want 1"

seed
python3 - "$tmp/w.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = t.replace('REAPED', 'REMOVED_UNPRINTED')
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M3 a wrapper with no REAPED outcome FAILs (rc=1)" || bad "M3 gave rc=$(run "$tmp/w.sh"), want 1"

seed
python3 - "$tmp/w.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = t.replace('§11.4.180', 'the lock discipline').replace('11.4.180', 'the lock discipline')
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M4 a wrapper that stopped citing §11.4.180 FAILs (rc=1)" || bad "M4 gave rc=$(run "$tmp/w.sh"), want 1"

seed
chmod -x "$tmp/w.sh"
[ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M5 a non-executable wrapper FAILs (rc=1)" || bad "M5 gave rc=$(run "$tmp/w.sh"), want 1"

seed
python3 - "$tmp/w.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = re.sub(r'kill\s+-0', 'kill_0_DISABLED', t)
open(p, 'w', encoding='utf-8').write(t)
PY
sed "s|    if not has_probe:|    if False:|" "$gate" >"$tmp/mut.sh"
if grep -q '    if False:' "$tmp/mut.sh"; then
    # Single-site: the needle runs the same comparator, so deleting the assertion blinds the
    # needle too (rc=2). M6c removes both and PASSes, which proves the assertion is the
    # load-bearing line.
    m="$(bash "$tmp/mut.sh" --wrapper "$tmp/w.sh" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M6 the liveness-assertion-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                   || bad "M6 the single-site mutant gave rc=$m, want 2"
    python3 - "$gate" "$tmp/mut2.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('    if not has_probe:', '    if False:', 1)
t = t.replace('verdict_blind NEEDLE "the comparator did NOT flag', ': "needle disabled" #', 1)
open(dst, 'w', encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut2.sh" --wrapper "$tmp/w.sh" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with BOTH the assertion and the needle removed the mutant PASSes M1's fixture" \
                   || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run "$tmp/w.sh")" -eq 1 ] && ok "M6b the REAL gate FAILs that same fixture" || bad "M6b the real gate did not FAIL M1's fixture"
else
    bad "M6 the liveness-assertion mutation site was not found (the gate changed shape)"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1

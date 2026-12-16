#!/bin/sh
# CON-104 paired-mutation evidence: the runner's judge() sees a FATAL 91 as FAIL
# and the fixed SKIP as SKIP. Builds a mutant of the subject with the honest-SKIP
# block replaced by the old FATAL 91, runs both against a mock-less project root,
# and asks the real run_full_suite.judge() for the verdict.
set -u
C=/home/USER/Projects/constitution
SUB="$C/scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh"
EV="$C/qa-results/multitrack/con104_mock_skip_contract"
mkdir -p "$EV"
W=$(mktemp -d /tmp/con104mut.XXXXXX)
mkdir -p "$W/fakeproj"

# --- mutant: restore the pre-fix FATAL 91 -----------------------------------
python3 -I - "$SUB" "$W/mutant_balance.sh" <<'PY'
import re, sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
start = s.index('[ -f "$MOCK" ] || {')
end = s.index('}', s.index('exit 77', start)) + 1
block = s[start:end]
assert 'SKIP reason=topology_unsupported' in block, 'anchor not found'
mut = '[ -f "$MOCK" ] || { echo "FATAL: RB-05 mock not found: $MOCK" >&2; exit 91; }'
open(dst, 'w').write(s.replace(block, mut, 1))
print('mutant written: %d bytes replaced by %d' % (len(block), len(mut)))
PY
sh -n "$W/mutant_balance.sh" || exit 92

run() { # run <label> <script>
    MT_TEST_CONST_ROOT="$C" MT_TEST_PROJECT_ROOT="$W/fakeproj" \
        MT_BAT_TEST_EVIDENCE_DIR="$EV/$1_ev" timeout 120 sh "$2" >"$EV/$1.out" 2>&1
    rc=$?
    printf '%s\n' "$rc" > "$EV/$1.rc"
    printf '%s: rc=%s last=[%s]\n' "$1" "$rc" "$(grep -v '^[[:space:]]*$' "$EV/$1.out" | tail -1)"
}

echo "=== fixed subject (expect 77 + SKIP reason=...) ==="
run fixed "$SUB"
echo "=== mutant subject, FATAL 91 restored (expect 91) ==="
run mutant "$W/mutant_balance.sh"

echo "=== the REAL runner judge() on both ==="
python3 -I - "$C" "$EV" <<'PY'
import sys
root, ev = sys.argv[1], sys.argv[2]
sys.path.insert(0, root + "/scripts/full_suite")
import run_full_suite as r
for label in ("fixed", "mutant"):
    rc = int(open("%s/%s.rc" % (ev, label)).read().strip())
    text = open("%s/%s.out" % (ev, label)).read()
    v, reason, src, counts = r.judge(rc, False, text, "sh")
    print("judge(%-6s rc=%-3s) -> %s reason=%s via=%s" % (label, rc, v, reason, src))
PY
echo "SCRATCH=$W"

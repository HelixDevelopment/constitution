#!/usr/bin/env bash
# cm_process_ownership_verified_mutation_test.sh — paired §1.1 test for
# CM-PROCESS-OWNERSHIP-VERIFIED (§11.4.196(D)).
#
# D43: each case mutates the CONDITION — the real-identity resolution and the guard-set
# pairing — inside a SCRATCH TREE built from the real files.
#
#   G0  golden-FALSE: the REAL tree                                    -> PASS (0)
#   M1  the decision guard loses its /proc/<pid>/cmdline read            -> FAIL (1)
#   M2  the guard keeps the read but loses the exclusion of a match      -> FAIL (1)
#   M3  the RB-02 paired test is removed                                 -> FAIL (1)
#   M4  a decision guard is added that decides on a bare `pgrep -f`      -> FAIL (1)
#   M5  the RB-02 paired test loses its executable bit                   -> FAIL (1)
#   M6  gate mutant: the cmdline assertion is deleted                    -> the mutant PASSes M1,
#                                                                           the REAL gate FAILs it
#   M7  --help                                                           -> exit 0
#
# Usage: bash scripts/gates/cm_process_ownership_verified_mutation_test.sh
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_process_ownership_verified.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/pov_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() {
    [ -n "${tmp:-}" ] && [ -d "$tmp" ] || return 0
    rm -f -- "$tmp/tree/scripts/multitrack/multitrack_host_budget.sh" \
             "$tmp/tree/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh" \
             "$tmp/tree/scripts/hooks/guard-bare.sh" "$tmp/mut.sh" "$tmp/mut2.sh" 2>/dev/null
    rmdir -- "$tmp/tree/scripts/multitrack" "$tmp/tree/scripts/hooks" "$tmp/tree/scripts" "$tmp/tree" 2>/dev/null
    rmdir -- "$tmp" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$tmp/tree/scripts/multitrack" "$tmp/tree/scripts/hooks" "$tmp/tree/scripts/lib" \
    || { echo "mkdir failed" >&2; exit 1; }
run() { bash "$gate" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?; }
seed() {
    cp "$repo/scripts/multitrack/multitrack_host_budget.sh" "$tmp/tree/scripts/multitrack/multitrack_host_budget.sh"
    cp "$repo/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh" \
       "$tmp/tree/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh"
    rm -f -- "$tmp/tree/scripts/hooks/guard-bare.sh" 2>/dev/null
}

seed
[ "$(run)" -eq 0 ] && ok "G0 golden-FALSE: the real decision guard + its RB-02 test PASS" || bad "G0 the real tree did not PASS (rc=$(run))"

seed
python3 - "$tmp/tree/scripts/multitrack/multitrack_host_budget.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
# rename past every needle: a `_RENAMED` suffix still CONTAINS the word, so the gate's
# regex would still match and the mutation would prove nothing (§11.4.273 instrument error)
t = t.replace('cmdline', 'cmdxline')
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M1 a guard that no longer reads /proc/<pid>/cmdline FAILs (rc=1)" || bad "M1 gave rc=$(run), want 1"

seed
python3 - "$tmp/tree/scripts/multitrack/multitrack_host_budget.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
# keep the read, drop every exclusion vocabulary so nothing is ever skipped by identity
# every word the gate's C2 probe accepts must go, including 'skip' — leaving one behind
# makes the mutation prove nothing (§11.4.273: the instrument, not the condition, decided)
for w in ('exclude', 'carrier', 'engine', 'skip'):
    t = re.sub(w, 'ZZZ', t, flags=re.I)
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M2 a guard that reads cmdline but excludes nothing FAILs (rc=1)" || bad "M2 gave rc=$(run), want 1"

seed
rm -f -- "$tmp/tree/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh"
[ "$(run)" -eq 1 ] && ok "M3 removing the RB-02 paired test FAILs (rc=1)" || bad "M3 gave rc=$(run), want 1"

seed
printf '%s\n' '#!/usr/bin/env bash' 'n=$(pgrep -f "$PATTERN" | wc -l)' 'echo "$n"' >"$tmp/tree/scripts/hooks/guard-bare.sh"
[ "$(run)" -eq 1 ] && ok "M4 a decision guard that counts bare pgrep hits FAILs (rc=1)" || bad "M4 gave rc=$(run), want 1"

seed
chmod -x "$tmp/tree/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh"
[ "$(run)" -eq 1 ] && ok "M5 a non-executable RB-02 paired test FAILs (rc=1)" || bad "M5 gave rc=$(run), want 1"

seed
python3 - "$tmp/tree/scripts/multitrack/multitrack_host_budget.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
# rename past every needle: a `_RENAMED` suffix still CONTAINS the word, so the gate's
# regex would still match and the mutation would prove nothing (§11.4.273 instrument error)
t = t.replace('cmdline', 'cmdxline')
open(p, 'w', encoding='utf-8').write(t)
PY
sed 's|    if not CMDLINE.search(b):|    if False:|' "$gate" >"$tmp/mut.sh"
if grep -q '    if False:' "$tmp/mut.sh"; then
    # Single-site mutant: the first `if False` disables C1, but the needle still runs the
    # same comparator, so the mutant reports BLIND (2) rather than a silent PASS.
    # C1 and C2 are INDEPENDENT assertions about the same file, so deleting C1 alone leaves
    # C2 firing: the mutant still FAILs (rc=1). Deleting BOTH (M6c) makes it PASS, which is
    # what proves the pair is load-bearing; the real gate still FAILs the fixture (M6b).
    m="$(bash "$tmp/mut.sh" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 1 ] && ok "M6 with C1 deleted the mutant STILL FAILs M1's fixture (rc=1) — C2 is an independent assertion" \
                   || bad "M6 the single-site mutant gave rc=$m, want 1"
    python3 - "$gate" "$tmp/mut2.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('    return f, len(seen)', '    return [], len(seen)', 1)
open(dst, 'w', encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut2.sh" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with the clause set neutralised the mutant PASSes M1's fixture, so the clauses are load-bearing" \
                   || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run)" -eq 1 ] && ok "M6b the REAL gate FAILs that same fixture" || bad "M6b the real gate did not FAIL M1's fixture"
else
    bad "M6 the C1 mutation site was not found (the gate changed shape)"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1

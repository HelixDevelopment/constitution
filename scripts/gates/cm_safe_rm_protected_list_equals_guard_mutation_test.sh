#!/usr/bin/env bash
# cm_safe_rm_protected_list_equals_guard_mutation_test.sh — paired §1.1 test for
# CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD (§11.4.287).
#
# D43: every mutation changes the CONDITION (the alignment between the helper's list and
# the guard's sets) in a SCRATCH TREE — never a bare literal in the gate.
#
#   G0  golden-FALSE: the REAL list + REAL guard                -> PASS (0)
#   M1  a scratch list gains an entry the guard lacks           -> FAIL (1)
#   M2  the scratch guard loses a child the list HAS (inverse)  -> FAIL (1)
#   M3  a scratch list gains a malformed line (not abs, not ~/)  -> FAIL (1)
#   M4  a scratch list gains an absolute entry the guard lacks   -> FAIL (1)
#   M5  the scratch guard's HOME_CHILDREN declaration is removed -> BLIND (2), never PASS
#   M6  gate mutant: the child-membership check is deleted        -> the mutant PASSes M1,
#                                                                  while the real gate FAILs it
#   M7  --help                                                   -> exit 0
#
# Usage: bash scripts/gates/cm_safe_rm_protected_list_equals_guard_mutation_test.sh
# Exit 0 = every assertion passed; 1 = at least one failed. Scratch trees only.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_safe_rm_protected_list_equals_guard.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/smrg_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() {
    [ -n "${tmp:-}" ] && [ -d "$tmp" ] || return 0
    rm -f -- "$tmp/list.tsv" "$tmp/guard.py" "$tmp/mut.sh" "$tmp/mut2.sh" 2>/dev/null
    rmdir -- "$tmp" 2>/dev/null
}
trap cleanup EXIT

real_list="$repo/scripts/lib/protected_paths.list"
real_guard="$repo/scripts/hooks/guard-destructive-paths.py"
run() { bash "$gate" --list "$1" --guard "$2" --quiet >/dev/null 2>&1; echo $?; }

[ "$(run "$real_list" "$real_guard")" -eq 0 ] \
    && ok "G0 golden-FALSE: the real list is aligned with the real guard (PASS)" \
    || bad "G0 the real list/guard pair did not PASS"

# M1: the LIST grows an entry the guard does not protect (the drift shape).
{ cat "$real_list"; printf '%s\n' '~/secrets'; } >"$tmp/list.tsv"
[ "$(run "$tmp/list.tsv" "$real_guard")" -eq 1 ] \
    && ok "M1 a list entry the guard lacks FAILs (rc=1)" || bad "M1 gave rc=$(run "$tmp/list.tsv" "$real_guard"), want 1"

# M2: the inverse — the GUARD loses a child the list has.
python3 - "$real_guard" "$tmp/guard.py" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
# the set is formatted one name per line; keep the one-line form working too
n = t.count('    "Projects",\n')
t = t.replace('    "Projects",\n', '', 1) if n else t.replace('"Projects", ', '', 1)
assert t != open(src, encoding='utf-8').read(), "M2 anchor not applied"

open(dst, "w", encoding='utf-8').write(t)
PY
[ "$(run "$real_list" "$tmp/guard.py")" -eq 1 ] \
    && ok "M2 dropping a child from the guard's set FAILs (rc=1)" || bad "M2 gave rc=$(run "$real_list" "$tmp/guard.py"), want 1"

# M3: a malformed line is a silent hole and FAILs.
{ cat "$real_list"; printf '%s\n' 'scripts/lib/relative-path'; } >"$tmp/list.tsv"
[ "$(run "$tmp/list.tsv" "$real_guard")" -eq 1 ] \
    && ok "M3 a malformed list line FAILs (rc=1)" || bad "M3 gave rc=$(run "$tmp/list.tsv" "$real_guard"), want 1"

# M4: an absolute entry the guard never mentions.
{ cat "$real_list"; printf '%s\n' '/srv/__cm_needle_abs__'; } >"$tmp/list.tsv"
[ "$(run "$tmp/list.tsv" "$real_guard")" -eq 1 ] \
    && ok "M4 an absolute entry absent from the guard FAILs (rc=1)" || bad "M4 gave rc=$(run "$tmp/list.tsv" "$real_guard"), want 1"

# M5: an unreadable guard declaration is BLIND, never a vacuous PASS.
python3 - "$real_guard" "$tmp/guard.py" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('HOME_CHILDREN = {', 'HOME_CHILDREN_RENAMED = {', 1)
open(dst, "w", encoding='utf-8').write(t)
PY
[ "$(run "$real_list" "$tmp/guard.py")" -eq 2 ] \
    && ok "M5 a renamed HOME_CHILDREN declaration reports BLIND (rc=2), never PASS" || bad "M5 gave rc=$(run "$real_list" "$tmp/guard.py"), want 2"

# M6: delete the child-membership check -> the mutant PASSes M1's fixture, which proves the
# check is the load-bearing line; the REAL gate still FAILs it.
{ cat "$real_list"; printf '%s\n' '~/secrets'; } >"$tmp/list.tsv"
sed 's|    for c in sorted(lc - gc):|    for c in []:|' "$gate" >"$tmp/mut.sh"
if grep -q 'for c in \[\]:' "$tmp/mut.sh"; then
    # A single-site mutant cannot go silently green: the control needle runs the same
    # comparator, so deleting the check also blinds the needle and the mutant reports
    # BLIND (2). M6c removes BOTH and then PASSes — which proves the child-membership
    # check itself is the load-bearing line.
    m="$(bash "$tmp/mut.sh" --list "$tmp/list.tsv" --guard "$real_guard" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M6 the child-check-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                   || bad "M6 the single-site mutant gave rc=$m, want 2"
    python3 - "$gate" "$tmp/mut2.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding="utf-8").read()
t = t.replace("    for c in sorted(lc - gc):", "    for c in []:", 1)
t = t.replace('verdict_blind NEEDLE "the comparator did NOT flag', ': "needle disabled" #', 1)
open(dst, "w", encoding="utf-8").write(t)
PY2
    m="$(bash "$tmp/mut2.sh" --list "$tmp/list.tsv" --guard "$real_guard" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with BOTH the check and the needle removed the mutant PASSes M1's fixture, so the check is load-bearing" \
                   || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run "$tmp/list.tsv" "$real_guard")" -eq 1 ] \
        && ok "M6b the REAL gate FAILs that same fixture (the suite discriminates)" \
        || bad "M6b the real gate did not FAIL M1's fixture"
else
    bad "M6 the child-membership mutation site was not found (the gate changed shape)"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1

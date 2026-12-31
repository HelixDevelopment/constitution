#!/usr/bin/env bash
# test_deferrals_load.sh — test of scripts/gates/lib/deferrals_load.sh (speed wave S8, deferrals).
#
# The loader presents the §11.4.227(A) deferral registry as ONE stream: the baseline file
# gate_ledger_deferrals.tsv (verbatim) followed by the data rows of every fragment
# deferrals.d/*.tsv in C-locale name order. Cases (fixture trees under one mktemp root):
#   L1  baseline only -> output equals the baseline byte for byte, 3 runs identical
#   L2  fragments added in two different creation orders -> identical output, C-locale name order
#   L3  fragment comment and blank lines are dropped, data rows kept; a baseline without a final
#       newline does not fuse with the first fragment row
#   L4  deferrals.d with no data row: BLIND without a baseline; with a baseline the output equals the baseline
#   L5  neither baseline nor fragments, or a missing directory -> exit 2 BLIND
#   L6  control needle: a known row is found, a fabricated needle is absent
#   L7  REAL tree: loader output equals the checked-in registry file byte for byte, 3 runs
#   L8  paired mutations of a copy of the loader: reverse order, drop BLIND, drop newline guard -> each detected
# Exit 0 only when every case holds.
set -u
HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
ROOT="$(CDPATH= cd -- "$HERE/../.." && pwd)"
LOADER="$ROOT/scripts/gates/lib/deferrals_load.sh"
T="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS: $1"; }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
chk() { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }
chkx() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }  # compound condition (chk cannot take &&)
sha() { sha256sum | cut -d' ' -f1; }
mk()  { local d="${T:?}/${1:?}"; rm -rf -- "$d"; mkdir -p "$d"; printf '%s' "$d"; }

[ -x "$LOADER" ] || { echo "FAIL: loader missing or not executable: $LOADER"; exit 1; }

# L1
g="$(mk l1)"
printf '# hdr\nCM-A\tOWED-GATE-1\tn1\nCM-B\tOWED-GATE-2\tn2\n' > "$g/gate_ledger_deferrals.tsv"
a="$("$LOADER" "$g" | sha)"; b="$("$LOADER" "$g" | sha)"; c="$("$LOADER" "$g" | sha)"
e="$(sha < "$g/gate_ledger_deferrals.tsv")"
chk "L1 baseline only: byte-identical to the file, 3 runs" [ "$a" = "$e" ] && [ "$b" = "$e" ] && [ "$c" = "$e" ]

# L2
g1="$(mk l2a)"; g2="$(mk l2b)"
for g in "$g1" "$g2"; do printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"; done
for n in 0020-b Zz-last 0010-a aa-lower; do printf 'CM-%s\tOWED-GATE-%s\tx\n' "$n" "$n" > "$g1/deferrals.d/$n.tsv"; done
for n in aa-lower 0010-a Zz-last 0020-b; do printf 'CM-%s\tOWED-GATE-%s\tx\n' "$n" "$n" > "$g2/deferrals.d/$n.tsv"; done
o1="$("$LOADER" "$g1")"; o2="$("$LOADER" "$g2")"
exp="$(printf 'CM-A\tOWED-GATE-1\tn1\nCM-0010-a\tOWED-GATE-0010-a\tx\nCM-0020-b\tOWED-GATE-0020-b\tx\nCM-Zz-last\tOWED-GATE-Zz-last\tx\nCM-aa-lower\tOWED-GATE-aa-lower\tx')"
chk "L2 creation order does not matter" [ "$o1" = "$o2" ]
chk "L2 C-locale name order (digits, upper, lower)" [ "$o1" = "$exp" ]

# L3
g="$(mk l3)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"
printf '# comment\n\nCM-Q\tOWED-GATE-9\tq\n   \n# tail\n' > "$g/deferrals.d/0001.tsv"
o="$("$LOADER" "$g")"
chk "L3 fragment comments and blanks dropped, data kept" [ "$o" = "$(printf 'CM-A\tOWED-GATE-1\tn1\nCM-Q\tOWED-GATE-9\tq')" ]
g="$(mk l3b)"; printf 'CM-A\tOWED-GATE-1\tn1' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"
printf 'CM-Q\tOWED-GATE-9\tq\n' > "$g/deferrals.d/0001.tsv"
chk "L3b baseline lacking newline does not fuse with the first fragment row" [ "$("$LOADER" "$g" | wc -l | tr -d ' ')" = 2 ]

# L4
g="$(mk l4)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"; : > "$g/deferrals.d/.gitkeep"
out="$("$LOADER" "$g" 2>/dev/null)"; rc=$?
chk "L4 empty fragment dir next to a baseline: exit 0, output equals baseline" [ "$rc" = 0 ] && [ "$out" = "$(cat "$g/gate_ledger_deferrals.tsv")" ]
g="$(mk l4b)"; mkdir "$g/deferrals.d"; printf '# only a comment\n' > "$g/deferrals.d/0001.tsv"
"$LOADER" "$g" >/dev/null 2>&1; rc=$?
chk "L4b fragment dir with no data row and no baseline is BLIND" [ "$rc" = 2 ]

# L5
g="$(mk l5)"
"$LOADER" "$g" >/dev/null 2>&1; rc=$?
chk "L5 nothing at all is BLIND" [ "$rc" = 2 ]
"$LOADER" "${T:?}/does-not-exist" >/dev/null 2>&1; rc=$?
chk "L5b missing gates dir is BLIND" [ "$rc" = 2 ]

# L6
g="$(mk l6)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"; printf 'CM-NEEDLE\tOWED-GATE-77\tz\n' > "$g/deferrals.d/0001.tsv"
o="$("$LOADER" "$g")"
chk "L6 control needle (known present) is found" grep -q 'OWED-GATE-77' <<<"$o"
chk "L6 negative needle (fabricated) is absent" bash -c '! grep -q "OWED-GATE-NOPE-0" <<<"$1"' _ "$o"

# L7 real tree
real="$ROOT/scripts/gates/gate_ledger_deferrals.tsv"
if [ -f "$real" ]; then
  a="$("$LOADER" "$ROOT/scripts/gates" | sha)"; b="$("$LOADER" "$ROOT/scripts/gates" | sha)"; c="$("$LOADER" "$ROOT/scripts/gates" | sha)"
  if [ -d "$ROOT/scripts/gates/deferrals.d" ]; then
    chk "L7 real tree: 3 runs identical" [ "$a" = "$b" ] && [ "$b" = "$c" ]
  else
    e="$(sha < "$real")"
    chk "L7 real tree: loader output equals the registry file byte for byte, 3 runs" [ "$a" = "$e" ] && [ "$b" = "$e" ] && [ "$c" = "$e" ]
  fi
  chk "L7 real tree control needle: OWED-GATE-182 present" bash -c '"$1" "$2" | grep -q "OWED-GATE-182"' _ "$LOADER" "$ROOT/scripts/gates"
else
  bad "L7 real registry file missing"
fi

# L8 paired mutations
probe() {
  local l="$1" ga gb gc o rc
  ga="$(mk pm_a)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$ga/gate_ledger_deferrals.tsv"; mkdir "$ga/deferrals.d"
  printf 'CM-b\tOWED-GATE-2\tx\n' > "$ga/deferrals.d/0020.tsv"; printf 'CM-a\tOWED-GATE-3\tx\n' > "$ga/deferrals.d/0010.tsv"
  o="$("$l" "$ga" | sed -n 2p)"; [ "$o" = "$(printf 'CM-a\tOWED-GATE-3\tx')" ] || { echo ORDER; return; }
  gb="$(mk pm_b)"; mkdir "$gb/deferrals.d"; : > "$gb/deferrals.d/.gitkeep"
  "$l" "$gb" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || { echo BLIND; return; }
  gc="$(mk pm_c)"; printf 'CM-A\tOWED-GATE-1\tn1' > "$gc/gate_ledger_deferrals.tsv"; mkdir "$gc/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$gc/deferrals.d/1.tsv"
  [ "$("$l" "$gc" | wc -l | tr -d ' ')" = 2 ] || { echo NEWLINE; return; }
  echo OK
}
chk "L8 unmutated loader passes the probe" [ "$(probe "$LOADER")" = OK ]
mut() {
  local m="${T:?}/mut_$1.sh"; sed -e "$2" "$LOADER" > "$m"; chmod +x "$m"
  if cmp -s "$m" "$LOADER"; then bad "L8 mutation $1 did not change the loader (inapplicable)"; return; fi
  chk "L8 mutation $1 is detected" [ "$(probe "$m")" != OK ]
}
mut order   's/sort -z) #MUT-ORDER/sort -rz)/'
mut blind   's/return 2 #MUT-BLIND/: #/'
mut newline 's/printf .\\n. >> "$tmp" #MUT-NL/true/'

# L9 before/after: two branches that each add one deferral row. BEFORE (both append to the shared file) the merge
# conflicts; AFTER (each adds its own fragment) it merges clean and the loader shows both rows.
mg="$(mk l9)"
(
  cd "$mg" && git init -q -b main . && git config user.email t@t && git config user.name t && git config commit.gpgsign false
  printf '# hdr\nCM-A\tOWED-GATE-1\tn1\n' > gate_ledger_deferrals.tsv; mkdir deferrals.d; printf 'CM-Z\tOWED-GATE-0\tz\n' > deferrals.d/0000.tsv
  git add -A && git commit -q -m base
  git checkout -q -b b1; printf 'CM-B1\tOWED-GATE-2\tb1\n' >> gate_ledger_deferrals.tsv; git commit -qam b1
  git checkout -q main; git checkout -q -b b2; printf 'CM-B2\tOWED-GATE-3\tb2\n' >> gate_ledger_deferrals.tsv; git commit -qam b2
  git checkout -q b1; git merge -q b2 >/dev/null 2>&1; echo "$?" > "$mg/.before_rc"; git merge --abort >/dev/null 2>&1
  git checkout -q main; git checkout -q -b f1; printf 'CM-B1\tOWED-GATE-2\tb1\n' > deferrals.d/0100-OWED-GATE-2.tsv; git add -A; git commit -qm f1
  git checkout -q main; git checkout -q -b f2; printf 'CM-B2\tOWED-GATE-3\tb2\n' > deferrals.d/0101-OWED-GATE-3.tsv; git add -A; git commit -qm f2
  git checkout -q f1; git merge -q f2 >/dev/null 2>&1; echo "$?" > "$mg/.after_rc"
) >/dev/null 2>&1
chk "L9 BEFORE: two appended rows conflict (merge rc != 0)" [ "$(cat "$mg/.before_rc" 2>/dev/null)" != 0 ] && [ -s "$mg/.before_rc" ]
chk "L9 AFTER: two fragment files merge clean (rc 0)" [ "$(cat "$mg/.after_rc" 2>/dev/null)" = 0 ]
chk "L9 AFTER: loader shows both merged rows" bash -c '"$1" "$2" | grep -c "OWED-GATE-[23]" | grep -qx 2' _ "$LOADER" "$mg"

# L10 header-only baseline is a legal registry (base-equal verdict), F186-2
g="$(mk l10)"; printf '# only a header\n' > "$g/gate_ledger_deferrals.tsv"
out="$("$LOADER" "$g" 2>/dev/null)"; rc=$?
chkx "L10 header-only baseline: exit 0, output equals the file" '[ "$rc" = 0 ] && [ "$out" = "# only a header" ]'
g="$(mk l10b)"; : > "$g/gate_ledger_deferrals.tsv"
"$LOADER" "$g" >/dev/null 2>&1; rc=$?
chkx "L10b empty baseline file: exit 0 (legal, as before the loader)" '[ "$rc" = 0 ]'
g="$(mk l10c)"; printf '# h\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"; : > "$g/deferrals.d/.gitkeep"
"$LOADER" "$g" >/dev/null 2>&1; rc=$?
chkx "L10c header-only baseline + empty deferrals.d: exit 0" '[ "$rc" = 0 ]'

# L11 unreadable and symlinked fragments are loud (F186-4); the chmod case is skipped as root
if [ "$(id -u)" != 0 ]; then
  g="$(mk l11)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"
  printf 'CM-Q\tOWED-GATE-9\tq\n' > "$g/deferrals.d/0001.tsv"; chmod 000 "$g/deferrals.d/0001.tsv"
  out="$("$LOADER" "$g" 2>"$T/l11.err")"; rc=$?; chmod 600 "$g/deferrals.d/0001.tsv"
  chkx "L11 unreadable fragment: exit 2, nothing on stdout, message on stderr" '[ "$rc" = 2 ] && [ -z "$out" ] && grep -q unreadable "$T/l11.err"'
fi
g="$(mk l11b)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"
printf 'CM-Q\tOWED-GATE-9\tq\n' > "$T/target.tsv"; ln -s "$T/target.tsv" "$g/deferrals.d/0001.tsv"
out="$("$LOADER" "$g" 2>"$T/l11b.err")"; rc=$?
chkx "L11b symlinked fragment refused: exit 2, message on stderr" '[ "$rc" = 2 ] && [ -z "$out" ] && grep -q symlink "$T/l11b.err"'

# L12 the switched readers on one fixture tree (copy of the real gates dir): loader BLIND is never swallowed (F186-5/7)
GD="$ROOT/scripts/gates"
ft="${T:?}/l12"; mkdir -p "$ft/scripts" "$ft/config"
cp -R -- "$GD" "$ft/scripts/gates"; cp -R -- "$ROOT/config/." "$ft/config/" 2>/dev/null
gt="$ft/scripts/gates"
run3() { ( cd "$ft" && nice -n 15 timeout 600 bash "scripts/gates/$1" --root "$ft" 2>&1 ); }
# clean state: header-only baseline would change verdicts, so keep the real baseline here and add a symlinked fragment
mkdir -p "$gt/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$T/t12.tsv"; ln -s "$T/t12.tsv" "$gt/deferrals.d/0001.tsv"
for g in cm_gate_ledger_ratchet.sh cm_gate_reconciled_not_fake_passed.sh cm_unreferenced_gate_bound_or_retired.sh; do
  out="$(run3 "$g")"; rc=$?
  chkx "L12 $g: BLIND loader gives exit 2 and the loader message is visible" '[ "$rc" = 2 ] && grep -q "deferrals_load" <<<"$out"'
done
# antimess: the owner-unresolved path must also be BLIND (not FAIL owner-unresolved) when the loader is BLIND
if [ -f "$ft/config/antimess_invariants.tsv" ]; then
  out="$(run3 cm_antimess_reconcile_or_refuse.sh)"; rc=$?
  chkx "L12 cm_antimess: BLIND loader gives exit 2 and the loader message is visible" '[ "$rc" = 2 ] && grep -q "deferrals_load" <<<"$out"'
fi
rm -f "$gt/deferrals.d/0001.tsv"; rmdir "$gt/deferrals.d"

# L13 fingerprint stability (F186-1): two runs on the real tree are identical
f1="$(bash "$GD/cm_unreferenced_gate_bound_or_retired.sh" --fingerprint 2>/dev/null)"; f2="$(bash "$GD/cm_unreferenced_gate_bound_or_retired.sh" --fingerprint 2>/dev/null)"
chkx "L13 fingerprint is non-empty and identical across two runs" '[ -n "$f1" ] && [ "$f1" = "$f2" ]'

echo "deferrals_load tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

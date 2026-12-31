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
#   L4  deferrals.d exists but yields no data row (only .gitkeep, or only comments) -> exit 2 BLIND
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
chk "L4 empty fragment dir is BLIND (exit 2, no stdout)" [ "$rc" = 2 ] && [ -z "$out" ]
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
  gb="$(mk pm_b)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$gb/gate_ledger_deferrals.tsv"; mkdir "$gb/deferrals.d"; : > "$gb/deferrals.d/.gitkeep"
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

echo "deferrals_load tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

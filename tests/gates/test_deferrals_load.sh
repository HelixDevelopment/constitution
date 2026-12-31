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
#   L14 deferrals.d symlink / mode-000 / dangling-symlink baseline -> exit 2 with the loader message; one mutant each
#   L15 a fragment row is SEEN by each switched gate (ledger ratchet, antimess, reconciled, unreferenced)
#   L16 the unreferenced-gate fingerprint changes when a row changes; mutants M5 (constant hash), M6 (baseline read),
#       M7 (antimess greps the baseline), M8 (loader presence check dropped)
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
chkx "L1 baseline only: byte-identical to the file, 3 runs" '[ "$a" = "$e" ] && [ "$b" = "$e" ] && [ "$c" = "$e" ]'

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
chkx "L4 empty fragment dir next to a baseline: exit 0, output equals baseline" '[ "$rc" = 0 ] && [ "$out" = "$(cat "$g/gate_ledger_deferrals.tsv")" ]'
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
    chkx "L7 real tree: 3 runs identical" '[ "$a" = "$b" ] && [ "$b" = "$c" ]'
  else
    e="$(sha < "$real")"
    chkx "L7 real tree: loader output equals the registry file byte for byte, 3 runs" '[ "$a" = "$e" ] && [ "$b" = "$e" ] && [ "$c" = "$e" ]'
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
mut order   's/sort -z > "$list" #MUT-ORDER/sort -rz > "$list"/'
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
chkx "L9 BEFORE: two appended rows conflict (merge rc != 0)" '[ "$(cat "$mg/.before_rc" 2>/dev/null)" != 0 ] && [ -s "$mg/.before_rc" ]'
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

# L14 directory-level and baseline-level BLIND cases (R2-2); the mode-000 case is skipped as root
g="$(mk l14a)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir -p "$T/l14real"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$T/l14real/0001.tsv"
ln -s "$T/l14real" "$g/deferrals.d"
out="$("$LOADER" "$g" 2>"$T/l14a.err")"; rc=$?
chkx "L14a symlinked deferrals.d: exit 2, nothing on stdout, loader message" '[ "$rc" = 2 ] && [ -z "$out" ] && grep -q "deferrals.d is a symlink" "$T/l14a.err"'
if [ "$(id -u)" != 0 ]; then
  g="$(mk l14b)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; mkdir "$g/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$g/deferrals.d/0001.tsv"; chmod 000 "$g/deferrals.d"
  out="$("$LOADER" "$g" 2>"$T/l14b.err")"; rc=$?; chmod 700 "$g/deferrals.d"
  chkx "L14b mode-000 deferrals.d: exit 2, nothing on stdout, loader message" '[ "$rc" = 2 ] && [ -z "$out" ] && grep -q "not readable and searchable" "$T/l14b.err"'
fi
g="$(mk l14c)"; mkdir "$g/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$g/deferrals.d/0001.tsv"; ln -s "$T/does-not-exist.tsv" "$g/gate_ledger_deferrals.tsv"
out="$("$LOADER" "$g" 2>"$T/l14c.err")"; rc=$?
chkx "L14c dangling-symlink baseline next to a fragment: exit 2, loader message" '[ "$rc" = 2 ] && [ -z "$out" ] && grep -q "dangling symlink" "$T/l14c.err"'
g="$(mk l14d)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$g/gate_ledger_deferrals.tsv"; : > "$g/deferrals.d"
"$LOADER" "$g" >/dev/null 2>"$T/l14d.err"; rc=$?
chkx "L14d deferrals.d that is a regular file: exit 2" '[ "$rc" = 2 ] && grep -q "not a directory" "$T/l14d.err"'
probe14() {
  local l="$1" ga gc
  ga="$(mk pm14a)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$ga/gate_ledger_deferrals.tsv"; ln -s "$T/l14real" "$ga/deferrals.d"
  "$l" "$ga" >/dev/null 2>&1 && { echo DIRLINK; return; }
  gc="$(mk pm14c)"; mkdir "$gc/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$gc/deferrals.d/0001.tsv"; ln -s "$T/does-not-exist.tsv" "$gc/gate_ledger_deferrals.tsv"
  "$l" "$gc" >/dev/null 2>&1 && { echo DANGLE; return; }
  if [ "$(id -u)" != 0 ]; then
    local gp; gp="$(mk pm14p)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$gp/gate_ledger_deferrals.tsv"; mkdir "$gp/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$gp/deferrals.d/1.tsv"; chmod 000 "$gp/deferrals.d"
    "$l" "$gp" >/dev/null 2>&1; local r=$?; chmod 700 "$gp/deferrals.d"; [ "$r" = 2 ] || { echo DIRPERM; return; }
    local gf; gf="$(mk pm14f)"; printf 'CM-A\tOWED-GATE-1\tn1\n' > "$gf/gate_ledger_deferrals.tsv"; mkdir "$gf/deferrals.d"; printf 'CM-Q\tOWED-GATE-9\tq\n' > "$gf/deferrals.d/1.tsv"
    # find failure: a subdirectory that find cannot descend is not reached with maxdepth 1, so use a PATH-shadowed failing find
    mkdir -p "$T/fakebin14"; printf '#!/bin/sh\nexit 1\n' > "$T/fakebin14/find"; chmod +x "$T/fakebin14/find"
    PATH="$T/fakebin14:$PATH" "$l" "$gf" >/dev/null 2>&1 && { echo FINDRC; return; }
  fi
  echo OK
}
chk "L14 unmutated loader passes probe14" [ "$(probe14 "$LOADER")" = OK ]
mut14() {
  local m="${T:?}/mut14_$1.sh"; sed -e "$2" "$LOADER" > "$m"; chmod +x "$m"
  if cmp -s "$m" "$LOADER"; then bad "L14 mutation $1 did not change the loader (inapplicable)"; return; fi
  chk "L14 mutation $1 is detected" [ "$(probe14 "$m")" != OK ]
}
mut14 dirlink 's/return 2; fi #MUT-DIRLINK/: ; fi/'
mut14 dangle  's/return 2 #MUT-DANGLE/: #/'
mut14 dirperm 's/return 2; fi #MUT-DIRPERM/: ; fi/;s/if \[ "${ps\[0\]}" -ne 0 \] || \[ "${ps\[1\]}" -ne 0 \]; then #MUT-FINDRC/if false; then/'
mut14 findrc  's/if \[ "${ps\[0\]}" -ne 0 \] || \[ "${ps\[1\]}" -ne 0 \]; then #MUT-FINDRC/if false; then/'

# L15/L16 fragment row seen by every switched gate; fingerprint tracks row content; gate-level mutants
fx() { # fx <name> -> fresh copy of the real gates dir + config under $T/<name>; prints the root
  local r="${T:?}/$1"; rm -rf -- "$r"; mkdir -p "$r/scripts" "$r/config"
  cp -R -- "$GD" "$r/scripts/gates"; cp -R -- "$ROOT/config/." "$r/config/" 2>/dev/null; printf '%s' "$r"
}
# ledger ratchet: tiny git-tracked root; one named gate with no implementation. No row -> ratchet violated (rc 1);
# the same row supplied ONLY as a fragment -> deferred, PASS (rc 0)
r="${T:?}/l15a"; rm -rf -- "$r"; mkdir -p "$r/scripts/gates/lib" "$r/scripts/lib"
cp -- "$GD/cm_gate_ledger_ratchet.sh" "$GD/gate_ledger.sh" "$r/scripts/gates/"; cp -- "$GD/lib/deferrals_load.sh" "$r/scripts/gates/lib/"
cp -- "$ROOT/scripts/lib/gate_env_override.sh" "$r/scripts/lib/" 2>/dev/null
printf '# Probe\nThe probe names gate `CM-FRAGMENT-ONLY-PROBE-A` here.\n' > "$r/Constitution.md"
printf '0\n' > "$r/scripts/gates/gate_ledger_baseline.txt"; printf 'CM-FRAGMENT-ONLY-PROBE-A\n' > "$r/scripts/gates/gate_ledger_prev_names.txt"
printf '# hdr\n' > "$r/scripts/gates/gate_ledger_deferrals.tsv"
git -C "$r" init -q 2>/dev/null; git -C "$r" add -A 2>/dev/null
LANG=C.UTF-8 bash "$r/scripts/gates/cm_gate_ledger_ratchet.sh" --root "$r" --quiet >/dev/null 2>&1; rcb=$?
mkdir -p "$r/scripts/gates/deferrals.d"; printf 'CM-FRAGMENT-ONLY-PROBE-A\tOWED-GATE-9995\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
LANG=C.UTF-8 bash "$r/scripts/gates/cm_gate_ledger_ratchet.sh" --root "$r" --quiet >/dev/null 2>&1; rcf=$?
chkx "L15a ratchet gate sees a fragment row: rc 1 without it, rc 0 with it" '[ "$rcb" = 1 ] && [ "$rcf" = 0 ]'
# antimess: owner resolved ONLY through a fragment row
r="$(fx l15b)"; mkdir -p "$r/config" "$r/scripts/gates/deferrals.d"
printf 'INV-G-01\tG\tthe anchor block appears exactly once per carrier\tscripts/gates/cm_a.sh\tscripts/gates/cm_a_mutation_test.sh\towned-by:CM-FRAG-OWNER\tverdict-log\n' > "$r/config/antimess_invariants.tsv"
LANG=C.UTF-8 bash "$GD/cm_antimess_reconcile_or_refuse.sh" --root "$r" >/dev/null 2>&1; rc0=$?
printf 'CM-FRAG-OWNER\tOWED-GATE-9998\tfragment owner\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
LANG=C.UTF-8 bash "$GD/cm_antimess_reconcile_or_refuse.sh" --root "$r" >/dev/null 2>&1; rc1=$?
chkx "L15b antimess: owner unresolved without the fragment (rc 1), resolved via the fragment (rc 0)" '[ "$rc0" = 1 ] && [ "$rc1" = 0 ]'
# unreferenced gate: fingerprint changes when a fragment row changes (L16). Needs the full scripts tree (seam files):
# ONE shared full copy, reset between uses.
FULL="${T:?}/full"; mkdir -p "$FULL"; cp -a -- "$ROOT/scripts" "$FULL/scripts"; cp -a -- "$ROOT/config" "$FULL/config"; cp -- "$ROOT/Constitution.md" "$FULL/"
full_reset() { rm -rf -- "${FULL:?}/scripts/gates/deferrals.d"; cp -p -- "$GD/cm_unreferenced_gate_bound_or_retired.sh" "$GD/cm_antimess_reconcile_or_refuse.sh" "$FULL/scripts/gates/"; cp -p -- "$GD/lib/deferrals_load.sh" "$FULL/scripts/gates/lib/"; rm -f -- "$FULL/config/antimess_invariants.tsv"; cp -p -- "$ROOT/config/antimess_invariants.tsv" "$FULL/config/" 2>/dev/null; }
r="$FULL"; full_reset; mkdir -p "$r/scripts/gates/deferrals.d"
fp0="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
printf 'CM-FRAG-ROW\tOWED-GATE-9997\tone\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
fp1="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
printf 'CM-FRAG-ROW\tOWED-GATE-9997\ttwo\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
fp2="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
chkx "L16 fingerprint non-empty, changes when a fragment row is added and when it is edited" '[ -n "$fp0" ] && [ "$fp0" != "$fp1" ] && [ "$fp1" != "$fp2" ]'
# reconciled gate: a fragment row for a name that has no implementation must be visible to the gate (deferral row found)
r="$(fx l15c)"; mkdir -p "$r/scripts/gates/deferrals.d"
o0="$(cd "$r" && LANG=C.UTF-8 timeout 600 bash scripts/gates/cm_gate_reconciled_not_fake_passed.sh --root "$r" 2>&1)"
printf 'CM-FRAGMENT-ONLY-PROBE-C\tOWED-GATE-9996\tfragment probe\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
o1="$(cd "$r" && LANG=C.UTF-8 timeout 600 bash scripts/gates/cm_gate_reconciled_not_fake_passed.sh --root "$r" 2>&1)"
chkx "L15c reconciled gate output changes when a fragment row is added (row seen)" '[ "$o0" != "$o1" ]'

# gate-level mutants: mutate ONE gate in the shared full copy, run the probe, restore
gmut() { # gmut <label> <gate file> <sed expr> <probe fn>
  local g="$FULL/scripts/gates/$2" res pr="$4"
  full_reset; sed -i -e "$3" "$g"
  if cmp -s "$g" "$GD/$2"; then bad "gate mutant $1 did not change the gate (inapplicable)"; full_reset; return; fi
  res="$($4 "$FULL")"; full_reset
  chkx "gate mutant $1 is detected (probe says $res)" '[ "$res" != OK ]'
  chkx "gate unmutated passes probe for $1" '[ "$($pr "$FULL")" = OK ]'; full_reset
}
p_fp() { # fingerprint must change on a fragment row
  local r="$1" a b; mkdir -p "$r/scripts/gates/deferrals.d"
  a="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
  printf 'CM-FRAG-ROW\tOWED-GATE-9997\tone\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
  b="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
  { [ -n "$a" ] && [ "$a" != "$b" ]; } && echo OK || echo FPSTUCK
}
p_ant() { # owner resolved only via fragment
  local r="$1"; mkdir -p "$r/config" "$r/scripts/gates/deferrals.d"
  printf 'INV-G-01\tG\tthe anchor block appears exactly once per carrier\tscripts/gates/cm_a.sh\tscripts/gates/cm_a_mutation_test.sh\towned-by:CM-FRAG-OWNER\tverdict-log\n' > "$r/config/antimess_invariants.tsv"
  printf 'CM-FRAG-OWNER\tOWED-GATE-9998\tfragment owner\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
  LANG=C.UTF-8 bash "$r/scripts/gates/cm_antimess_reconcile_or_refuse.sh" --root "$r" >/dev/null 2>&1 && echo OK || echo ANT
}
p_ldr() { # unreferenced gate: missing loader must be exit 2
  local r="$1" o rc; rm -f -- "$r/scripts/gates/lib/deferrals_load.sh"
  o="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" 2>&1)"; rc=$?
  [ "$rc" = 2 ] && grep -q "missing or not executable" <<<"$o" && echo OK || echo LDR
}
p_base() { # unreferenced gate must NOT read the baseline file: poison the baseline AFTER the fragment-only view is expected
  local r="$1"; mkdir -p "$r/scripts/gates/deferrals.d"
  a="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
  printf 'CM-FRAG-ROW\tOWED-GATE-9997\tone\n' > "$r/scripts/gates/deferrals.d/0001.tsv"
  b="$(bash "$r/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh" --root "$r" --fingerprint 2>/dev/null)"
  [ "$a" != "$b" ] && echo OK || echo BASEREAD
}
gmut M5 cm_unreferenced_gate_bound_or_retired.sh 's|^\(            hash_of < "\$p"\)$|            if [ "$_defl_default" = 1 ] \&\& [ "$p" = "$DEFERRALS" ]; then printf constant \| hash_of; else hash_of < "$p"; fi|' p_fp
gmut M6 cm_unreferenced_gate_bound_or_retired.sh 's|DEFERRALS="\$TMP/gate_ledger_deferrals.tsv"|DEFERRALS="$GATES_DIR/gate_ledger_deferrals.tsv"|' p_base
gmut M7 cm_antimess_reconcile_or_refuse.sh 's|printf .%s\\n. "\$_defl_rows" \| grep -qE|cat "${root}/scripts/gates/gate_ledger_deferrals.tsv" \| grep -qE|' p_ant
gmut M8 cm_unreferenced_gate_bound_or_retired.sh 's|if \[ ! -x "\$SELF_DIR/lib/deferrals_load.sh" \]; then #MUT-LDR|if false; then|' p_ldr

echo "deferrals_load tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

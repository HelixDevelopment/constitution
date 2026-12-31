#!/usr/bin/env bash
# tests/review/test_next_action.sh -- WP-S11 tests for scripts/review/next_action.py.
# Fixture journals only prove the printer's decisions (gate-logic class, §11.4.289(C)); they say
# nothing about real PR timing. Override the script under test with NEXT_ACTION=<path>.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
NA="${NEXT_ACTION:-$ROOT/scripts/review/next_action.py}"
BASE="${TMPDIR:-/tmp}"; mkdir -p "${BASE:?}"
W="$(mktemp -d "${BASE:?}/na.XXXXXX")" || exit 2
case "$W" in "${BASE:?}"/na.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'rm -rf -- "${W:?}"' EXIT
fails=0
ok()  { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
mk() { # file, event [pr round]
  printf '{"event": "%s", "head": "abc", "item": "CON-1", "pr": %s, "round": %s, "t": "%s"}\n' \
    "$2" "${3:-7}" "${4:-1}" "${5:-2026-12-30T10:00:00Z}" >>"$1"; }
expect() { # name, event, expected-action
  local j="$W/$1.jsonl"; : >"$j"; mk "$j" "$2"
  local out; out="$(python3 -I "$NA" --journal "$j" 2>&1)"; local rc=$?
  if [ $rc -eq 0 ] && [ "$(printf '%s\n' "$out" | wc -l)" = 1 ] && printf '%s' "$out" | grep -q "action=$3 "; then ok "state $2 -> $3"; else bad "state $2 -> $3 (rc=$rc out=$out)"; fi; }
expect s1  first_commit    run-precheck
expect s2  precheck_start  wait-precheck
expect s3  precheck_end    dispatch-review
expect s4  review_dispatch wait-review-start
expect s5  review_start    wait-review
expect s6  review_end      read-verdict
expect s7  fix_start       wait-fix
expect s8  fix_end         run-precheck
expect s9  harness_start   wait-harness
expect s10 harness_end     read-harness-result
expect s11 queue_wait      wait-queue
expect s12 base_merge      run-precheck
expect s13 merged          verify-upstream-parity
expect s14 reopened        start-fix
# parity_done = closed: prints nothing, exit 0
j="$W/done.jsonl"; : >"$j"; mk "$j" merged; mk "$j" parity_done 7 1 2026-12-30T11:00:00Z
out="$(python3 -I "$NA" --journal "$j" 2>&1)"; rc=$?
[ $rc -eq 0 ] && [ -z "$out" ] && ok "closed PR prints nothing" || bad "closed PR (rc=$rc out=$out)"
# negative control: an unknown state is BLIND (exit 2), never a guessed action
j="$W/unk.jsonl"; : >"$j"; mk "$j" bogus_event
out="$(python3 -I "$NA" --journal "$j" 2>&1)"; rc=$?
[ $rc -eq 2 ] && printf '%s' "$out" | grep -q BLIND && ! printf '%s' "$out" | grep -q "action=" && ok "unknown event BLIND" || bad "unknown event BLIND (rc=$rc out=$out)"
# unreadable journal and malformed line are BLIND
python3 -I "$NA" --journal "$W/none.jsonl" >/dev/null 2>&1; [ $? -eq 2 ] && ok "missing journal BLIND" || bad "missing journal BLIND"
mk "$W/mal.jsonl" merged; printf 'not json\n' >>"$W/mal.jsonl"; python3 -I "$NA" --journal "$W/mal.jsonl" >/dev/null 2>&1; [ $? -eq 2 ] && ok "malformed line BLIND" || bad "malformed line BLIND"
# empty journal: BLIND (nothing to decide on), never "no work"
: >"$W/empty.jsonl"; python3 -I "$NA" --journal "$W/empty.jsonl" >/dev/null 2>&1; [ $? -eq 2 ] && ok "empty journal BLIND" || bad "empty journal BLIND"
# latest round + latest time win; file order breaks ties
j="$W/multi.jsonl"; : >"$j"
mk "$j" review_end 7 1 2026-12-30T10:00:00Z; mk "$j" fix_start 7 2 2026-12-30T12:00:00Z
mk "$j" precheck_end 8 1 2026-12-30T09:00:00Z
out="$(python3 -I "$NA" --journal "$j")"
printf '%s\n' "$out" | grep -q "pr=7 .*round=2 .*action=wait-fix " && printf '%s\n' "$out" | grep -q "pr=8 .*action=dispatch-review " && [ "$(printf '%s\n' "$out" | wc -l)" = 2 ] && ok "one action per PR, latest round wins" || bad "multi PR (out=$out)"
out="$(python3 -I "$NA" --journal "$j" --pr 8)"; [ "$(printf '%s\n' "$out" | wc -l)" = 1 ] && ok "--pr filter" || bad "--pr filter"
# claims: two concurrent callers cannot claim one action
j="$W/claim.jsonl"; : >"$j"; mk "$j" precheck_end; C="$W/claims"
for i in 1 2 3 4 5 6 7 8; do ( python3 -I "$NA" --journal "$j" --claim --claims-dir "$C" --owner "o$i" >"$W/c$i.out" 2>&1; echo $? >"$W/c$i.rc" ) & done; wait
won=0; lost=0
for i in 1 2 3 4 5 6 7 8; do
  if grep -q "claimed=yes" "$W/c$i.out"; then won=$((won+1)); fi
  if grep -q "claimed=no" "$W/c$i.out"; then lost=$((lost+1)); fi
done
[ $won -eq 1 ] && [ $lost -eq 7 ] && ok "8 concurrent callers: exactly 1 claims" || bad "concurrent claim (won=$won lost=$lost)"
# a new state (new event) is claimable again
mk "$j" review_dispatch 7 1 2026-12-30T10:05:00Z
python3 -I "$NA" --journal "$j" --claim --claims-dir "$C" --owner z | grep -q "claimed=yes" && ok "new state claimable" || bad "new state claimable"
# claim needs a claims dir outside a git work tree
python3 -I "$NA" --journal "$j" --claim --claims-dir "$ROOT/claims_in_tree" --owner z >/dev/null 2>&1; [ $? -eq 2 ] && [ ! -e "$ROOT/claims_in_tree" ] && ok "claims dir inside work tree refused" || bad "claims dir inside tree"
if [ -d "$ROOT/claims_in_tree" ]; then rm -f -- "$ROOT"/claims_in_tree/*; rmdir "$ROOT/claims_in_tree"; fi
python3 -I "$NA" --journal "$j" --claim --owner z >/dev/null 2>&1; [ $? -eq 2 ] && ok "--claim without dir/owner refused" || bad "--claim without dir"
# ---- review round (F1..F6, F12) ----
PY="$(command -v python3)"
# F1: validate all PRs before claiming any; a later bogus PR must not strand earlier claims
j="$W/f1.jsonl"; : >"$j"; mk "$j" precheck_end 1; mk "$j" bogus_event 2; C1="$W/f1claims"
python3 -I "$NA" --journal "$j" --claim --claims-dir "$C1" --owner o >"$W/f1.out" 2>&1; rc=$?
n=0; [ -d "$C1" ] && n=$(ls -A "$C1" | wc -l)
[ $rc -eq 2 ] && [ "$n" = 0 ] && ! grep -q "claimed=" "$W/f1.out" && ok "F1 bogus later PR leaves no claim" || bad "F1 (rc=$rc claims=$n)"
# F2: unreadable inputs are BLIND exit 2, no traceback
j="$W/f2.jsonl"; printf '\377\376\n' >"$j"
out="$(python3 -I "$NA" --journal "$j" 2>&1)"; rc=$?
[ $rc -eq 2 ] && ! printf '%s' "$out" | grep -q Traceback && ok "F2 non-UTF-8 journal BLIND" || bad "F2 non-utf8 (rc=$rc)"
if [ "$(id -u)" != 0 ]; then
  j="$W/f2b.jsonl"; : >"$j"; mk "$j" precheck_end; chmod 000 "$j"
  out="$(python3 -I "$NA" --journal "$j" 2>&1)"; rc=$?; chmod 600 "$j"
  [ $rc -eq 2 ] && ! printf '%s' "$out" | grep -q Traceback && ok "F2 mode-000 journal BLIND" || bad "F2 mode 000 (rc=$rc)"
fi
j="$W/f2c.jsonl"; : >"$j"; mk "$j" precheck_end; : >"$W/regfile"
out="$(python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/regfile" --owner o 2>&1)"; rc=$?
[ $rc -eq 2 ] && ! printf '%s' "$out" | grep -q Traceback && ok "F2 claims dir is a regular file BLIND" || bad "F2 claims file (rc=$rc)"
out="$(env -i PATH=/nonexistent "$PY" -I "$NA" --journal "$j" --claim --claims-dir "$W/nogit" --owner o 2>&1)"; rc=$?
[ $rc -eq 2 ] && ! printf '%s' "$out" | grep -q Traceback && [ ! -e "$W/nogit" ] && ok "F2 missing git BLIND, no claim" || bad "F2 no git (rc=$rc out=$out)"
# F3: precheck_end text names the receipt condition
python3 -I "$NA" --journal "$j" | grep -q "if receipt GREEN dispatch review, else fix" && ok "F3 precheck_end conditional text" || bad "F3 text"
# F4: losing claimer is shown the holder
python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/f4c" --owner first >/dev/null
out="$(python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/f4c" --owner second)"
printf '%s' "$out" | grep -q "claimed=no owner=first" && ok "F4 loser sees holder" || bad "F4 holder (out=$out)"
# F5: claims dir under .git refused; GIT_* env scrubbed for the tree check
mkdir -p "$W/fake/.git"; python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/fake/.git/c" --owner o >/dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && [ ! -e "$W/fake/.git/c" ] && ok "F5 claims dir under .git refused" || bad "F5 .git (rc=$rc)"
GIT_DIR="$ROOT/.git" GIT_WORK_TREE="$W" python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/f5c" --owner o 2>&1 | grep -q "claimed=yes" && ok "F5 GIT_DIR/GIT_WORK_TREE scrubbed" || bad "F5 git env"
# F6: ordering discriminators
j="$W/o1.jsonl"; : >"$j"; mk "$j" fix_start 3 2 2026-12-30T09:00:00Z; mk "$j" review_end 3 1 2026-12-30T12:00:00Z
python3 -I "$NA" --journal "$j" | grep -q "action=wait-fix " && ok "F6 round 2 at 09:00 beats round 1 at 12:00" || bad "F6 round beats time"
j="$W/o2.jsonl"; : >"$j"; mk "$j" fix_end 3 1 2026-12-30T12:00:00Z; mk "$j" fix_start 3 1 2026-12-30T09:00:00Z
python3 -I "$NA" --journal "$j" | grep -q "action=run-precheck " && ok "F6 out-of-order times: later time wins" || bad "F6 time beats file order"
j="$W/o3.jsonl"; : >"$j"; mk "$j" fix_start 3 1 2026-12-30T10:00:00Z; mk "$j" fix_end 3 1 2026-12-30T10:00:00Z
python3 -I "$NA" --journal "$j" | grep -q "action=run-precheck " && ok "F6 equal times: later file line wins" || bad "F6 tie-break"
# input validation
j="$W/v.jsonl"; : >"$j"; mk "$j" precheck_end 7
out="$(python3 -I "$NA" --journal "$j" --pr 99 2>&1)"; rc=$?; [ $rc -eq 2 ] && ok "absent --pr BLIND" || bad "absent --pr (rc=$rc)"
for bad_row in '{"event":"merged","pr":"7","round":1,"t":"2026-12-30T10:00:00Z"}' \
  '{"event":"merged","pr":7,"round":true,"t":"2026-12-30T10:00:00Z"}' \
  '{"event":"merged","pr":7,"round":1,"t":5}' \
  '{"event":"merged","pr":7,"round":1,"t":"not-a-time"}'; do
  printf '%s\n' "$bad_row" >"$W/vb.jsonl"; python3 -I "$NA" --journal "$W/vb.jsonl" >/dev/null 2>&1; rc=$?
  [ $rc -eq 2 ] && ok "bad row BLIND: $bad_row" || bad "bad row (rc=$rc): $bad_row"
done
python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/oc" >/dev/null 2>&1; [ $? -eq 2 ] && [ ! -e "$W/oc" ] && ok "owner missing alone refused" || bad "owner missing alone"
# F12: newlines in item are sanitised to one output line
printf '{"event":"precheck_end","item":"a\\nb","pr":7,"round":1,"t":"2026-12-30T10:00:00Z"}\n' >"$W/nl.jsonl"
[ "$(python3 -I "$NA" --journal "$W/nl.jsonl" | wc -l)" = 1 ] && ok "F12 item newline sanitised" || bad "F12 newline"
# ---- review round 2 (N1..N3) ----
# N1: a lone surrogate in the journal is BLIND exit 2, no traceback, no claim left behind
printf '{"event":"precheck_end","item":"a\\ud800b","pr":7,"round":1,"t":"2026-12-30T10:00:00Z"}\n' >"$W/n1.jsonl"
out="$(python3 -I "$NA" --journal "$W/n1.jsonl" --claim --claims-dir "$W/n1c" --owner o 2>&1)"; rc=$?
n=0; [ -d "$W/n1c" ] && n=$(ls -A "$W/n1c" | wc -l)
[ $rc -eq 2 ] && ! printf '%s' "$out" | grep -q Traceback && [ "$n" = 0 ] && ok "N1 lone surrogate BLIND, no claim" || bad "N1 surrogate (rc=$rc claims=$n out=$out)"
# N2: stdout cannot take the line -> exit 2 and the claim is removed (caller never saw it)
j="$W/n2.jsonl"; : >"$j"; mk "$j" precheck_end
python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n2c" --owner o >/dev/full 2>/dev/null; rc=$?
n=0; [ -d "$W/n2c" ] && n=$(ls -A "$W/n2c" | wc -l)
[ $rc -eq 2 ] && [ "$n" = 0 ] && ok "N2 print failure removes the claim" || bad "N2 stdout (rc=$rc claims=$n)"
# N2: claim write fails (file size limit 0) -> exit 2 and no half-written claim
( ulimit -f 0; python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n2d" --owner o >/dev/null 2>&1 ); rc=$?
n=0; [ -d "$W/n2d" ] && n=$(ls -A "$W/n2d" | wc -l)
[ $rc -eq 2 ] && [ "$n" = 0 ] && ok "N2 claim write failure removes the claim" || bad "N2 write (rc=$rc claims=$n)"
# N3: claim file not creatable (read-only claims dir) is BLIND
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$W/n3ro"; chmod 500 "$W/n3ro"
  out="$(python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n3ro" --owner o 2>&1)"; rc=$?; chmod 700 "$W/n3ro"
  [ $rc -eq 2 ] && printf '%s' "$out" | grep -q "not creatable" && ! printf '%s' "$out" | grep -q Traceback && ok "N3 uncreatable claim file BLIND" || bad "N3 uncreatable (rc=$rc out=$out)"
fi
# N3: empty / unreadable existing claim file shows owner UNKNOWN, claimed=no
python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n3c" --owner first >/dev/null
f="$(ls "$W/n3c" | head -1)"; : >"$W/n3c/$f"
out="$(python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n3c" --owner second)"
printf '%s' "$out" | grep -q "claimed=no owner=UNKNOWN" && ok "N3 empty claim file shows UNKNOWN" || bad "N3 empty (out=$out)"
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$W/n3c/$f"
  out="$(python3 -I "$NA" --journal "$j" --claim --claims-dir "$W/n3c" --owner second)"; chmod 600 "$W/n3c/$f"
  printf '%s' "$out" | grep -q "claimed=no owner=UNKNOWN" && ok "N3 unreadable claim file shows UNKNOWN" || bad "N3 unreadable (out=$out)"
fi
# N3: __doc__ guard: python3 -OO strips docstrings; the printer must still run
out="$(python3 -OO -I "$NA" --journal "$j" 2>&1)"; rc=$?
[ $rc -eq 0 ] && printf '%s' "$out" | grep -q "action=dispatch-review " && ok "N3 works under python3 -OO" || bad "N3 -OO (rc=$rc out=$out)"
# printer latency (measured, 200 PRs); reported, trend only
j="$W/big.jsonl"; : >"$j"; for p in $(seq 1 200); do mk "$j" review_end "$p"; done
s=$(date +%s%N); python3 -I "$NA" --journal "$j" >/dev/null; e=$(date +%s%N)
echo "MEASURED: printer latency for 200 open PRs = $(( (e-s)/1000000 )) ms (this host, this run; wait-reduction value UNCONFIRMED until S14)"
[ $fails -eq 0 ] && { echo "ALL PASS"; exit 0; } || { echo "$fails FAILED"; exit 1; }

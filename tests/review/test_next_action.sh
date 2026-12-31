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
# printer latency (measured, 200 PRs); reported, trend only
j="$W/big.jsonl"; : >"$j"; for p in $(seq 1 200); do mk "$j" review_end "$p"; done
s=$(date +%s%N); python3 -I "$NA" --journal "$j" >/dev/null; e=$(date +%s%N)
echo "MEASURED: printer latency for 200 open PRs = $(( (e-s)/1000000 )) ms (this host, this run; wait-reduction value UNCONFIRMED until S14)"
[ $fails -eq 0 ] && { echo "ALL PASS"; exit 0; } || { echo "$fails FAILED"; exit 1; }

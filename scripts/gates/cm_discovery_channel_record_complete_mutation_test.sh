#!/usr/bin/env bash
# cm_discovery_channel_record_complete_mutation_test.sh — paired §1.1 meta-test for
# cm_discovery_channel_record_complete.sh (CM-DISCOVERY-CHANNEL-RECORD-COMPLETE, §11.4.238(E)).
#
# Mutation class (§1.1) — the condition is the RECORD STORE's schema, so each case writes a scratch
# store and mutates the SUBJECT: an invented channel, a missing caught-by, a `none` with no
# justification, a producer recording its own escape, an empty store. No line of the gate is edited.
#
# Cases
#   G1 two well-formed records                     -> exit 0
#   M1 channel outside the closed set              -> exit 1
#   M2 missing should_have_been_caught_by          -> exit 1
#   M3 'none' with no justification                -> exit 1
#   M4 authored_by == produced_by                  -> exit 1
#   M5 empty store                                 -> exit 2 (control needle, BLIND)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.238(E), §11.4.240, §11.4.201(1), docs/scripts/cm_discovery_channel_record_complete.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_DISCOVERY_GATE_UNDER_TEST:-$HERE/cm_discovery_channel_record_complete.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_disc_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }
rec(){ # rec <id> <channel> <caught> [extra-json]
  printf '{"event":"defect","defect_id":"%s","channel":"%s","should_have_been_caught_by":"%s","authored_by":"verifier seam","produced_by":"fixer agent"%s}\n' "$1" "$2" "$3" "${4:-}"
}
run(){ bash "$GATE" --records "$1" --quiet >"$TMP/out" 2>&1; echo $?; }

{ rec D1 agent_inspection "a unit test for the parser"
  rec D2 manual_qa "e2e coverage of the upload path"; } > "$TMP/g1.jsonl"
[ "$(run "$TMP/g1.jsonl")" = 0 ] && ok "G1 well-formed records: PASS" || { bad "G1 expected 0"; sed -n '1,5p' "$TMP/out"; }

{ rec D1 agent_inspection "a unit test"; rec D2 gut_feeling "e2e coverage"; } > "$TMP/m1.jsonl"
[ "$(run "$TMP/m1.jsonl")" = 1 ] && ok "M1 channel outside the closed set: FAIL" || bad "M1 expected 1"

{ rec D1 agent_inspection "a unit test"; printf '{"event":"defect","defect_id":"D3","channel":"manual_qa","authored_by":"verifier seam","produced_by":"fixer"}\n'; } > "$TMP/m2.jsonl"
[ "$(run "$TMP/m2.jsonl")" = 1 ] && ok "M2 missing should_have_been_caught_by: FAIL" || bad "M2 expected 1"

{ rec D1 agent_inspection "none"; } > "$TMP/m3.jsonl"
[ "$(run "$TMP/m3.jsonl")" = 1 ] && ok "M3 'none' without justification: FAIL" || bad "M3 expected 1"

{ rec D1 agent_inspection "none" ',"caught_by_none_reason":"the capability is provider-gated and unobservable"'; } > "$TMP/g2.jsonl"
[ "$(run "$TMP/g2.jsonl")" = 0 ] && ok "G2 'none' WITH justification: PASS (the disclosed-gap path)" || bad "G2 expected 0"

printf '{"event":"defect","defect_id":"D4","channel":"manual_qa","should_have_been_caught_by":"e2e","authored_by":"fixer agent","produced_by":"fixer agent"}\n' > "$TMP/m4.jsonl"
[ "$(run "$TMP/m4.jsonl")" = 1 ] && ok "M4 producer records its own escape: FAIL" || bad "M4 expected 1"

: > "$TMP/m5.jsonl"
[ "$(run "$TMP/m5.jsonl")" = 2 ] && ok "M5 empty store: BLIND" || bad "M5 expected 2"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0

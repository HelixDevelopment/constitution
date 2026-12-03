#!/usr/bin/env bash
# test_jev_place_nli.sh — F6: jev-place.sh candidates include nli-onnx profiles (decide-nli) next to systemone-native ones, and an
# already-running operator-started model is adopted and NEVER stopped (§11.4.291(G)).
# GATE-LOGIC test (§11.4.289(C)(2)): the labelled stub llmctl (fixtures/bin-place/llmctl) answers `decide capacity` and
# `capacity --json` from declared files in the pinned shape; the REAL-llmctl check of the same code is tests/jev_live
# (integ.place_candidates_real) and the evidence in the F6 report.
#   N1 decide capacity {decide-n nli-onnx, decide-a systemone-native, decide-x letter-logit} => candidates = decide-a,decide-n (x excluded)
#   N2 decide-n running (operator unit, verdict running): acquire adopts it (joined_running), starts nothing, release never stops it
#   N3 JEV_PLACE_PROTOCOLS narrows the candidate protocols (control: systemone-native only => decide-n excluded)
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"; FIXTURES="$HERE/fixtures"
. "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
PLACE="$ROOT/scripts/jev/jev-place.sh"
make_fixture_env nli
export PATH="$FIXTURES/bin-place:$PATH" JEV_TEST=1 PLACE_CAP_JSON="$T/cap.json" PLACE_DCAP_JSON="$T/dcap.json" JEV_LOCK_TIMEOUT=2
: > "$STUB_LOG/llmctl.log"
CACHE="$CMA_PROVIDERS_DIR/jev-endpoints.json"
echo '{"decision_instances":{"decide-x":{"protocol":"letter-logit"},"decide-a":{"protocol":"systemone-native"},"decide-n":{"protocol":"nli-onnx"}}}' > "$T/dcap.json"
mkcap() { # mkcap <n-running 0|1>
  jq -n --argjson run "$1" '
    def pr($v): {verdict:$v, verdict_class:$v, running:false, threads:(if $v=="does_not_fit" then 0 else 3 end), reasons:[], headroom:{footprint_mb:1000}};
    {schema:"llmctl.capacity/1", time:1700000000, measurement:{ok:true, critical_inputs_unreadable:[]},
     host:{cpus_online:16, mem_total_mb:20000, mem_available_mb:18000, usable_mem_mb:15000, swap_total_mb:0, swap_free_mb:0,
           load:{"1":1.0,"5":1.0,"15":1.0}, psi:{memory:{some:0.0,full:0.0},cpu:{some:0.0},io:{some:0.0,full:0.0}}, cgroup:{memory_max_mb:null}, nproc:{headroom:5000}},
     reserve:{mem_reserved_mb:4000, cpus_reserved:4}, pressure:{ok:true, reasons:[]},
     llmctl:{units:(if $run == 1 then [{unit:"llmctl-onnx@decide-n.service", profile:"decide-n", base_profile:"decide-n", owner:"self", status:"ok", reasons:[]}] else [] end)},
     fallback:{recommended:"cloud", key_variable:null}, unknown_profiles:[], degraded:false, largest_decision_fit:null,
     profiles:{"decide-a":pr("fits"), "decide-n":pr("fits"), "decide-x":pr("fits")}}' > "$T/cap.json"
}
mkcap 0
# N1
"$PLACE" verdict --json > "$T/v.json" 2>"$T/v.err"; rc=$?
assert_rc 0 "$rc" "N1 verdict rc 0"
assert_eq "decide-a,decide-n" "$(jq -r '[.candidates[].profile]|sort|join(",")' "$T/v.json")" "N1 candidates = systemone-native + nli-onnx, letter-logit excluded"
# N3 control
JEV_PLACE_PROTOCOLS=systemone-native "$PLACE" verdict --json > "$T/v3.json" 2>/dev/null
assert_eq "decide-a" "$(jq -r '[.candidates[].profile]|sort|join(",")' "$T/v3.json")" "N3 JEV_PLACE_PROTOCOLS=systemone-native keeps the old candidate set"
# N2 running operator-started decide-n: restrict candidates to it, as the operator-started model is the one in use
mkcap 1; : > "$STUB_LOG/running.decide-n"; : > "$STUB_LOG/llmctl.log"
export PLACE_CAP_JSON="$T/cap.json"
jq '.profiles["decide-n"] = {verdict:"running", verdict_class:null, running:true, threads:0, reasons:["already running"], headroom:{footprint_mb:1000}}' "$T/cap.json" > "$T/cap.r" && mv "$T/cap.r" "$T/cap.json"
JEV_PLACE_PROFILES=decide-n "$PLACE" acquire sess1 --pid $$ > "$T/a.out" 2>"$T/a.err"; rc=$?
assert_rc 0 "$rc" "N2 acquire on a running operator-started decide-n rc 0"
assert_eq joined_running "$(jq -r '.placement.event' "$JEV_STATE_DIR/placement.json")" "N2 event joined_running (adopted)"
assert_eq false "$(jq -r '.sets["decide-n"].constitution_started' "$JEV_STATE_DIR/leases.json")" "N2 recorded as operator-started (constitution_started=false)"
assert_eq 0 "$(grep -c '^llmctl start' "$STUB_LOG/llmctl.log" || true)" "N2 nothing started"
JEV_PLACE_PROFILES=decide-n "$PLACE" release sess1 > /dev/null 2>&1
assert_eq 0 "$(grep -c '^llmctl stop' "$STUB_LOG/llmctl.log" || true)" "N2 release of the last lease never stops an operator-started model"
finish

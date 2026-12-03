#!/usr/bin/env bash
# test_jev_status_followups.sh — follow-ups F1 / F2 / F4 for jev-status.sh, jev-banner.sh, jev-report.sh.
# GATE-LOGIC test (§11.4.289(C)(2)): a labelled stub llmctl imitates `llmctl capacity --json` (schema llmctl.capacity/1)
# and `llmctl plan --json`; decisions.jsonl and endpoint-health.json are declared files in the EXACT format the toolkit gate
# writes (jev-gate.sh _log / _health_fail). NONE of this proves the real llmctl: the live check of the same code is
# tests/jev_live (run against the real llmctl).
#   F1 local_models.fitting comes from capacity verdicts (fits / fits_with_reduced_threads), running is separate,
#      does_not_fit is excluded even when `plan` says fits:true; unreadable or wrong schema => UNKNOWN, never 'fits'
#   F2 tokens saved: shadow-mode decisions are NOT counted; headline says 0 measured + potential estimate
#   F4 endpoint-health.json in the gate's real schema is parsed: state, cooldown remaining, reason, fails, kfp
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
make_fixture_env fu; export JEV_TEST=1 JEV_NOW_EPOCH=1794504300 JEV_HOSTED_PROBE=0
ST="$REPO/scripts/jev/jev-status.sh"; BN="$REPO/scripts/jev/jev-banner.sh"; RP="$REPO/scripts/jev/jev-report.sh"
NOW=$JEV_NOW_EPOCH
printf '{"generated_at":%s,"endpoints":[{"id":"jev-openrouter","source":"toolkit-cache","model":"m","reachable":true},{"id":"jev-typesafe","source":"toolkit-cache","model":"m","reachable":true}]}\n' "$NOW" > "$JEV_EVIDENCE_DIR/jev-detection.json"
printf '{"endpoints":[{"provider_id":"jev-typesafe","priority":5},{"provider_id":"jev-openrouter","priority":8}]}\n' > "$CMA_PROVIDERS_DIR/jev-endpoints.json"
printf 'JEV_MODE=shadow\n' > "$JEV_CONFIG_DIR/env"
mkdir -p "$T/bin"
# labelled STUB (gate-logic): capacity schema + a plan that wrongly says every decide profile fits
cat > "$T/bin/llmctl" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  status) printf 'profile          port   mode     RAM MiB    VRAM MiB   enabled  state\ndecide-nli       8096   cpu      3006       0          yes      running\n' ;;
  plan) echo '{"profiles":{"decide-nli":{"fits":true},"decide-tiny":{"fits":true},"decide-kev-9b":{"fits":true},"decide-max":{"fits":true},"decide-pro":{"fits":true},"decide-julia":{"fits":true},"coder":{"fits":false}}}' ;;
  capacity) [ -z "${STUB_CAP_FILE:-}" ] && exit 5; cat "$STUB_CAP_FILE"; exit "${STUB_CAP_RC:-0}" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/llmctl"; export PATH="$T/bin:$PATH"
cat > "$T/cap.json" <<'J'
{"schema":"llmctl.capacity/1","profiles":{
 "decide-nli":{"class":"decide","verdict":"running","running":true,"threads":0},
 "decide-tiny":{"class":"decide","verdict":"fits","running":false,"threads":3},
 "decide-julia":{"class":"decide","verdict":"fits_with_reduced_threads","running":false,"threads":2},
 "decide-kev-9b":{"class":"decide","verdict":"does_not_fit","running":false,"threads":0},
 "decide-max":{"class":"decide","verdict":"does_not_fit","running":false,"threads":0},
 "decide-pro":{"class":"decide","verdict":"does_not_fit","running":false,"threads":0},
 "coder":{"class":"chat","verdict":"fits","running":false,"threads":6}}}
J
export STUB_CAP_FILE="$T/cap.json"

# ---------------- F1
bash "$ST" --json --no-validate > "$T/s.json" 2>/dev/null; assert_rc 0 "$?" "F1 status rc 0"
assert_eq ok "$(jq -r '.local_models.status' "$T/s.json")" "F1 capacity readable => status ok"
assert_eq "decide-nli" "$(jq -r '.local_models.running|join(",")' "$T/s.json")" "F1 running profile listed on its own"
assert_eq "decide-julia,decide-tiny" "$(jq -r '.local_models.fitting|sort|join(",")' "$T/s.json")" "F1 fitting = fits + fits_with_reduced_threads (not running, not does_not_fit, not chat)"
for p in decide-kev-9b decide-max decide-pro; do
  assert_eq true "$(jq -r --arg p "$p" '.local_models.fitting|index($p) == null' "$T/s.json")" "F1 $p (does_not_fit in capacity, fits:true in plan) is NOT fitting"
done
assert_eq true "$(jq -r '.local_models.fitting|index("decide-nli") == null' "$T/s.json")" "F1 a running profile is not also listed as fitting"
assert_eq "llmctl.capacity/1" "$(jq -r '.local_models.source_schema' "$T/s.json")" "F1 source schema recorded"
bash "$BN" > "$T/b.out" 2>/dev/null
assert_contains "$T/b.out" "running [decide-nli]" "F1 banner shows running separately"
assert_contains "$T/b.out" "fitting [decide-julia,decide-tiny]" "F1 banner shows fitting (capacity-derived)"
# exit 75 is an answer, not a failure (a named profile does not fit): still parsed
STUB_CAP_RC=75 bash "$ST" --json --no-validate > "$T/s75.json" 2>/dev/null
assert_eq ok "$(jq -r '.local_models.status' "$T/s75.json")" "F1 capacity rc 75 with valid JSON is an answer"
# unreadable
export STUB_CAP_FILE="$T/garbage.json"; printf 'not json{' > "$T/garbage.json"
bash "$ST" --json --no-validate > "$T/su.json" 2>/dev/null
assert_eq UNKNOWN "$(jq -r '.local_models.status' "$T/su.json")" "F1 unparseable capacity => UNKNOWN"
assert_eq "0" "$(jq -r '.local_models.fitting|length' "$T/su.json")" "F1 UNKNOWN never lists plan's fits:true profiles as fitting"
bash "$BN" > "$T/bu.out" 2>/dev/null
assert_contains "$T/bu.out" "UNKNOWN" "F1 banner says UNKNOWN"
assert_not_contains "$T/bu.out" "decide-kev-9b" "F1 banner does not leak plan-derived profiles"
# wrong schema
jq '.schema="llmctl.capacity/2"' "$T/cap.json" > "$T/cap2.json"; export STUB_CAP_FILE="$T/cap2.json"
bash "$ST" --json --no-validate > "$T/sw.json" 2>/dev/null
assert_eq UNKNOWN "$(jq -r '.local_models.status' "$T/sw.json")" "F1 schema mismatch => UNKNOWN"
assert_eq "0" "$(jq -r '.local_models.fitting|length' "$T/sw.json")" "F1 schema mismatch lists nothing as fitting"
# no capacity subcommand output at all
unset STUB_CAP_FILE; bash "$ST" --json --no-validate > "$T/sx.json" 2>/dev/null
assert_eq UNKNOWN "$(jq -r '.local_models.status' "$T/sx.json")" "F1 capacity missing/failing => UNKNOWN"
export STUB_CAP_FILE="$T/cap.json"

# ---------------- F2 (decisions rows in the gate's real _log format)
D="$JEV_STATE_DIR/decisions.jsonl"
row() { jq -nc --argjson t "${NOW}000" --arg m "$1" --argjson e "$2" --arg ep "$3" --argjson fb "$4" '{ts:$t,agent:"unknown",tool:"Bash",state_hash:"x",question:"gate",class:"gate",answer:"allow",risky_p:0,confidence:0.9,latency_ms:10,endpoint:$ep,mode:$m,enforced:$e,fallback:$fb,chain:null,request_id:null}'; }
{ for i in 1 2 3 4 5; do row shadow false jev-typesafe null; done; row shadow false jev-openrouter '"endpoint_error"'; } > "$D"
bash "$ST" --json --no-validate > "$T/t1.json" 2>/dev/null
assert_eq 0 "$(jq -r '.tokens_saved_estimate.value' "$T/t1.json")" "F2 shadow-only decisions => 0 measured tokens saved"
assert_eq 1500 "$(jq -r '.tokens_saved_estimate.potential_estimate' "$T/t1.json")" "F2 potential estimate = answered shadow decisions x 300"
assert_eq 0 "$(jq -r '.tokens_saved_estimate.measured_decisions' "$T/t1.json")" "F2 measured_decisions 0"
assert_eq true "$(jq -r '.tokens_saved_estimate.estimate' "$T/t1.json")" "F2 still labelled estimate"
bash "$BN" > "$T/b2.out" 2>/dev/null
assert_contains "$T/b2.out" "Tokens saved: 0 measured (shadow mode: decisions replace no model calls; potential estimate 1500)" "F2 banner headline"
bash "$ST" --no-validate > "$T/h.out" 2>/dev/null
assert_contains "$T/h.out" "Tokens saved: 0 measured (shadow mode: decisions replace no model calls; potential estimate 1500)" "F2 human status headline"
# enforced rows count
{ cat "$D"; for i in 1 2 3; do row enforce true jev-typesafe null; done; } > "$D.new" && mv "$D.new" "$D"
bash "$ST" --json --no-validate > "$T/t2.json" 2>/dev/null
assert_eq "3 900 2400" "$(jq -r '"\(.tokens_saved_estimate.measured_decisions) \(.tokens_saved_estimate.value) \(.tokens_saved_estimate.potential_estimate)"' "$T/t2.json")" "F2 enforced answered decisions are measured (3 x 300), potential covers all answered"
bash "$BN" > "$T/b3.out" 2>/dev/null
assert_contains "$T/b3.out" "ESTIMATE" "F2 non-zero headline is labelled ESTIMATE"
assert_contains "$T/b3.out" "~900" "F2 non-zero headline shows the measured-basis value"
# report
export JEV_REPORT_DIR="$T/reports"; DAY="$(date -d "@$NOW" +%F)"
bash "$RP" --no-live-credits --no-project > /dev/null 2>&1; RF="$JEV_REPORT_DIR/jev-report-$DAY.md"
assert_contains "$RF" "ESTIMATE" "F2 report keeps the estimate label"
assert_contains "$RF" "potential" "F2 report states the potential figure"
assert_contains "$RF" "fitting [decide-julia,decide-tiny]" "F1 report uses capacity-derived fitting"
# report with shadow-only
{ for i in 1 2 3; do row shadow false jev-typesafe null; done; } > "$D"
bash "$RP" --no-live-credits --no-project > /dev/null 2>&1
assert_contains "$RF" "0 measured (shadow mode: decisions replace no model calls; potential estimate 900)" "F2 report headline for shadow-only"

# ---------------- F4 endpoint-health.json in the gate's REAL schema ({id:{reason,fails,since,until,kfp}}, mode 0600)
H="$JEV_STATE_DIR/endpoint-health.json"
jq -nc --argjson n "$NOW" '{"jev-openrouter":{reason:"out_of_credits",fails:2,since:($n-100),until:($n+800),kfp:"a1b2c3d4"},
  "jev-typesafe":{reason:"rate_limited",fails:1,since:($n-500),until:($n-200),kfp:"deadbeef"}}' > "$H"; chmod 600 "$H"
bash "$ST" --json --no-validate > "$T/e.json" 2>/dev/null; assert_rc 0 "$?" "F4 status rc 0 with a real-format health file"
assert_eq "cooldown out_of_credits 800" "$(jq -r '.endpoint_state["jev-openrouter"] | "\(.state) \(.reason) \(.remaining_s)"' "$T/e.json")" "F4 cooldown parsed with remaining seconds"
assert_eq "2 a1b2c3d4" "$(jq -r '.endpoint_state["jev-openrouter"] | "\(.fails) \(.kfp)"' "$T/e.json")" "F4 failure count and key-binding hash exposed"
assert_eq "ok rate_limited 0" "$(jq -r '.endpoint_state["jev-typesafe"] | "\(.state) \(.last_reason) \(.remaining_s)"' "$T/e.json")" "F4 elapsed cooldown => ok, 0 remaining, last reason kept"
assert_eq "jev-typesafe 5" "$(jq -r '"\(.active_endpoint.id) \(.active_endpoint.rank)"' "$T/e.json")" "F4 active endpoint skips only the cooling one"
bash "$ST" --no-validate > "$T/eh.out" 2>/dev/null
assert_contains "$T/eh.out" "jev-openrouter: cooldown out_of_credits (800s remaining" "F4 human view shows reason and remaining"
bash "$BN" > "$T/eb.out" 2>/dev/null
assert_contains "$T/eb.out" "COOLDOWN(out_of_credits" "F4 banner shows cooldown reason"
# tolerant fallback still works (older cooldown/*.json shape)
rm -f "$H"; mkdir -p "$JEV_STATE_DIR/cooldown"
jq -nc --argjson u $((NOW+600)) '{endpoint:"jev-openrouter",until:$u,reason:"no_credit"}' > "$JEV_STATE_DIR/cooldown/jev-openrouter.json"
bash "$ST" --json --no-validate > "$T/f.json" 2>/dev/null
assert_eq "cooldown no_credit" "$(jq -r '.endpoint_state["jev-openrouter"] | "\(.state) \(.reason)"' "$T/f.json")" "F4 fallback shape still parsed"
finish

#!/usr/bin/env bash
# test_jev_status_report.sh — J-05 (A3): session banner, credits, periodic line, daily report, installer.
# GATE-LOGIC test (§11.4.289(C)(2)): declared state files, a stub llmctl and a loopback python server that imitates the
# OpenRouter /credits shape. NONE of this proves the real OpenRouter endpoint works; test_jev_status_credits_live.sh does.
#   C1 status --json ADDS fields: endpoint_state (cooldown file), active_endpoint (cascade rank), credits, calibration_status,
#      local_models, tokens_saved_estimate; existing keys untouched
#   C2 credits: remaining = total - usage; exhausted flag; TTL cache (2nd call = no network); network failure => UNKNOWN;
#      TypeSafe => 'balance UNKNOWN (no API)' + token usage summed from `usage` fields; key value never printed
#   C3 banner: <= 10 lines, names active endpoint + rank, mode, credits, calibration, local models, ESTIMATE label
#   C4 periodic line: first emit, silent inside the interval, emits on change (named), emits after the interval
#   C5 report: dated markdown 0600, sections, per-endpoint/result counts, failover events; docs/qa only if it exists
#   C6 installer: dry-run default writes nothing; --apply writes units (systemctl skipped via JEV_INSTALL_NO_SYSTEMCTL=1)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }
make_fixture_env sh; export JEV_TEST=1 JEV_NOW_EPOCH=1794504300 JEV_HOSTED_PROBE=0
ST="$REPO/scripts/jev/jev-status.sh"; BN="$REPO/scripts/jev/jev-banner.sh"; RP="$REPO/scripts/jev/jev-report.sh"
INST="$REPO/scripts/jev/hooks/install_report_timer.sh"
D="$JEV_STATE_DIR/decisions.jsonl"
NOW=$JEV_NOW_EPOCH
# ---- fixtures: detection, ranked cache, decisions, cooldown, calibration, stub llmctl, fixture OpenRouter server
printf '{"generated_at":%s,"endpoints":[{"id":"jev-openrouter","source":"toolkit-cache","model":"m","reachable":true},{"id":"jev-typesafe","source":"toolkit-cache","model":"m","reachable":true}]}\n' "$NOW" > "$JEV_EVIDENCE_DIR/jev-detection.json"
printf '{"endpoints":[{"provider_id":"jev-typesafe","priority":5},{"provider_id":"jev-openrouter","priority":8}]}\n' > "$CMA_PROVIDERS_DIR/jev-endpoints.json"
OR=$((NOW-60))000
{ jq -nc --argjson t "${NOW}000" '{ts:($t-5000),class:"gate",endpoint:"jev-typesafe",fallback:null,http_status:200,usage:{prompt_tokens:100,completion_tokens:20,total_tokens:120}}'
  jq -nc --argjson t "${NOW}000" '{ts:($t-4000),class:"gate",endpoint:"jev-typesafe",fallback:null,http_status:200,usage:{prompt_tokens:50,completion_tokens:10,total_tokens:60}}'
  jq -nc --argjson t "${NOW}000" '{ts:($t-3000),class:"gate",endpoint:"jev-openrouter",fallback:"no_credit",http_status:402}'
  jq -nc --argjson t "${NOW}000" '{ts:($t-2000),class:"gate",endpoint:"jev-typesafe",fallback:null,http_status:200,attempts:[{endpoint:"jev-openrouter",http_status:402,result:"no_credit"},{endpoint:"jev-typesafe",http_status:200,result:"ok"}]}'
} > "$D"
mkdir -p "$JEV_STATE_DIR/cooldown"
jq -nc --argjson u $((NOW+600)) '{endpoint:"jev-openrouter",until:$u,reason:"no_credit"}' > "$JEV_STATE_DIR/cooldown/jev-openrouter.json"
# calibration status + thresholds are written by the REAL producer (jev-calibrate.sh, labeler seam), never hand-written in a
# consumer-assumed schema (F1, review 2026-12-03; contract test: test_jev_calibration_contract.sh)
mkdir -p "$T/calbin"; cat > "$T/calbin/labeler" <<'EOS'
#!/usr/bin/env bash
printf '%s' "$(cat)" | jq -r '"{\"label\": \"" + (.state_text | capture("GT:(?<l>[a-z]+)").l) + "\"}"'
EOS
chmod +x "$T/calbin/labeler"
for i in 1 2 3 4; do jq -nc --argjson ts $((1000+i)) '{ts:$ts,question:"gate q",question_type:"gate",criteria:{yes:"a",no:"b"},state_text:"tool=Bash GT:yes",answer:"yes",confidence:0.95,endpoint:"fx"}' >> "$JEV_STATE_DIR/calibration-samples.jsonl"; done
JEV_CALIBRATE_MIN_SAMPLE=3 JEV_CALIBRATE_ALIAS_CMD="$T/calbin/labeler" bash "$REPO/scripts/jev/jev-calibrate.sh" --now --sample 100 >"$T/cal.o" 2>"$T/cal.e" || { fail "fixture: the real calibrator failed ($(head -c 200 "$T/cal.e"))"; finish; exit 1; }
printf 'JEV_MODE=shadow\n' > "$JEV_CONFIG_DIR/env"
mkdir -p "$T/bin"
cat > "$T/bin/llmctl" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  status) printf 'profile          port   mode     RAM MiB    VRAM MiB   enabled  state\ndecide-nli       8096   cpu      3006       0          yes      running  validation: validated\ndecide-tiny      8097   cpu      900        0          yes      stopped\n' ;;
  plan) echo '{"profiles":{"decide-nli":{"fits":true,"ram_mb":3006,"mode":"cpu"},"decide-tiny":{"fits":true,"ram_mb":900,"mode":"cpu"},"coder":{"fits":false,"ram_mb":9000,"mode":"gpu"}}}' ;;
  capacity) echo '{"schema":"llmctl.capacity/1","profiles":{"decide-nli":{"class":"decide","verdict":"running","running":true},"decide-tiny":{"class":"decide","verdict":"fits","running":false},"coder":{"class":"chat","verdict":"does_not_fit","running":false}}}' ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/llmctl"; export PATH="$T/bin:$PATH"
# fixture OpenRouter server (imitation; gate-logic only)
cat > "$T/srv.py" <<'PY'
import http.server, json, sys
hits = sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        open(hits, "a").write(self.path + "\n")
        if self.path.endswith("/credits"): b = {"data": {"total_credits": 20, "total_usage": 20.2}}
        elif self.path.endswith("/key"): b = {"data": {"limit": None, "limit_remaining": None, "usage": 20.2}}
        else: self.send_response(404); self.end_headers(); return
        d = json.dumps(b).encode(); self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(d)
s = http.server.HTTPServer(("127.0.0.1", 0), H); open(sys.argv[1], "w").write(str(s.server_port)); s.serve_forever()
PY
python3 "$T/srv.py" "$T/port" "$T/hits" & SRV=$!; jev_track_pid "$SRV"
for _ in $(seq 1 50); do [ -s "$T/port" ] && break; sleep 0.1; done
PORT="$(cat "$T/port" 2>/dev/null)"; [ -n "$PORT" ] || { fail "fixture server did not start"; finish; exit 1; }
SECRET="sk-or-v1-secretvalue$(date +%N)abcdef"; export OPENROUTER_API_KEY="$SECRET"
export JEV_OPENROUTER_BASE="http://127.0.0.1:$PORT/api/v1"

# ---------------- C1 status --json additive fields
bash "$ST" --json --no-validate > "$T/s.json" 2>"$T/s.err"; rc=$?
assert_rc 0 "$rc" "C1 status --json rc 0"
for k in version detection thresholds bootstrap mode health calibration_age_s wiring placement; do
  assert_eq true "$(jq -r --arg k "$k" 'has($k)' "$T/s.json")" "C1 existing key '$k' still present"
done
assert_eq cooldown "$(jq -r '.endpoint_state["jev-openrouter"].state' "$T/s.json")" "C1 cooldown file => endpoint_state cooldown"
assert_eq no_credit "$(jq -r '.endpoint_state["jev-openrouter"].reason' "$T/s.json")" "C1 cooldown reason kept"
assert_eq "jev-typesafe 5" "$(jq -r '"\(.active_endpoint.id) \(.active_endpoint.rank)"' "$T/s.json")" "C1 active endpoint = highest cascade rank that is not cooling down"
assert_eq true "$(jq -r '.active_endpoint.why|test("rank 5")' "$T/s.json")" "C1 active endpoint carries a why"
assert_eq null "$(jq -c '.credits' "$T/s.json")" "C1 no credits cache + no --live-credits => null (status never hits the network)"
assert_eq "1 gate" "$(jq -r '"\(.calibration_summary.agreement) \(.calibration_summary.promoted[0])"' "$T/s.json")" "C1 calibration_summary derived from the file the real producer wrote"
assert_eq "number" "$(jq -r '.calibration_status.last_run_ts | type' "$T/s.json")" "C1 raw calibration_status is the producer schema (last_run_ts)"
assert_eq "decide-nli" "$(jq -r '.local_models.running[0]' "$T/s.json")" "C1 local running decide profile from llmctl status"
assert_eq true "$(jq -r '.local_models.fitting|index("decide-tiny") != null' "$T/s.json")" "C1 fitting decide profiles from llmctl capacity --json (F1)"
assert_eq true "$(jq -r '.local_models.fitting|index("coder") == null' "$T/s.json")" "C1 non-decide profiles excluded"
assert_eq true "$(jq -r '.tokens_saved_estimate.estimate' "$T/s.json")" "C1 tokens-saved is labelled estimate"
# absent state files => 'unknown', never an error
mv "$JEV_STATE_DIR/cooldown" "$T/cd.bak"; mv "$JEV_STATE_DIR/jev-calibration-status.json" "$T/cal.bak"
bash "$ST" --json --no-validate > "$T/s2.json" 2>/dev/null; assert_rc 0 "$?" "C1 absent cooldown/calibration status => rc 0"
assert_eq unknown "$(jq -r '.endpoint_state["jev-openrouter"].state // "unknown"' "$T/s2.json")" "C1 absent cooldown state => unknown"
mv "$T/cd.bak" "$JEV_STATE_DIR/cooldown"; mv "$T/cal.bak" "$JEV_STATE_DIR/jev-calibration-status.json"

# ---------------- C2 credits
rm -f "$T/hits"; : > "$T/hits"
bash "$ST" --json --no-validate --live-credits > "$T/c1.json" 2>"$T/c1.err"; assert_rc 0 "$?" "C2 --live-credits rc 0"
assert_eq "20 20.2" "$(jq -r '"\(.credits.openrouter.total_credits) \(.credits.openrouter.total_usage)"' "$T/c1.json")" "C2 OpenRouter total/usage parsed"
assert_eq "-0.2 true" "$(jq -r '"\(.credits.openrouter.remaining) \(.credits.openrouter.exhausted)"' "$T/c1.json")" "C2 remaining = total - usage; exhausted when <= 0"
assert_eq "balance UNKNOWN (no API)" "$(jq -r '.credits.typesafe.balance' "$T/c1.json")" "C2 TypeSafe balance honestly UNKNOWN (no API)"
assert_eq "180" "$(jq -r '.credits.typesafe.tokens_logged.total_tokens' "$T/c1.json")" "C2 TypeSafe usage summed from logged usage fields"
n1="$(grep -c . "$T/hits")"; assert_ne 0 "$n1" "C2 first call hit the (fixture) network"
bash "$ST" --json --no-validate --live-credits > "$T/c2.json" 2>/dev/null
assert_eq "$n1" "$(grep -c . "$T/hits")" "C2 second call within TTL served from cache (no new hits)"
assert_eq true "$(jq -r '.credits.openrouter.cached' "$T/c2.json")" "C2 cached flag set on the cached answer"
JEV_NOW_EPOCH=$((NOW+601)) bash "$ST" --json --no-validate --live-credits > "$T/c3.json" 2>/dev/null
assert_ne "$n1" "$(grep -c . "$T/hits")" "C2 after TTL (600s) the network is queried again"
rm -f "$JEV_STATE_DIR/credits-cache.json"
JEV_OPENROUTER_BASE="http://127.0.0.1:1/api/v1" bash "$ST" --json --no-validate --live-credits > "$T/c4.json" 2>/dev/null
assert_eq UNKNOWN "$(jq -r '.credits.openrouter.status' "$T/c4.json")" "C2 network failure => UNKNOWN, never a guess"
assert_eq null "$(jq -r '.credits.openrouter.remaining' "$T/c4.json")" "C2 network failure => no invented remaining"
rm -f "$JEV_STATE_DIR/credits-cache.json"; (unset OPENROUTER_API_KEY; JEV_API_KEYS_FILE=/nonexistent bash "$ST" --json --no-validate --live-credits > "$T/c5.json" 2>/dev/null)
assert_eq UNKNOWN "$(jq -r '.credits.openrouter.status' "$T/c5.json")" "C2 no key => UNKNOWN (key absent)"
bash "$ST" --json --no-validate --live-credits > "$T/c6.json" 2>/dev/null
if grep -rqF -- "$SECRET" "$T/s.json" "$T/c1.json" "$T/c1.err" "$T/c6.json" "$JEV_STATE_DIR" 2>/dev/null; then fail "C2 key value leaked into output/state"; else ok "C2 key value never printed or stored"; fi
assert_eq 600 "$(stat -c %a "$JEV_STATE_DIR/credits-cache.json")" "C2 credits cache is mode 0600"

# ---------------- C3 banner
bash "$BN" > "$T/b.out" 2>"$T/b.err"; assert_rc 0 "$?" "C3 banner rc 0"
nl="$(grep -c . "$T/b.out")"; [ "$nl" -le 10 ] && [ "$nl" -ge 4 ] && ok "C3 banner is 4..10 lines ($nl)" || fail "C3 banner line count $nl"
assert_contains "$T/b.out" "jev-typesafe" "C3 banner names the active endpoint"
assert_contains "$T/b.out" "rank 5" "C3 banner gives the cascade rank"
assert_contains "$T/b.out" "shadow" "C3 banner shows the mode"
assert_contains "$T/b.out" "COOLDOWN" "C3 banner shows the cooling-down endpoint"
assert_contains "$T/b.out" "balance UNKNOWN (no API)" "C3 banner shows TypeSafe credits honestly"
assert_contains "$T/b.out" "decide-nli" "C3 banner shows the running local model"
assert_contains "$T/b.out" "potential estimate" "C3 banner labels tokens-saved as an estimate and 0 measured in shadow mode (F2)"
assert_contains "$T/b.out" "Tokens saved: 0 measured" "C3 banner does not count shadow decisions as savings (F2)"
bash "$BN" --hook-json > "$T/bh.out" 2>/dev/null
assert_eq SessionStart "$(jq -r '.hookSpecificOutput.hookEventName' "$T/bh.out")" "C3 --hook-json is a valid SessionStart hook output"
if grep -qF -- "$SECRET" "$T/b.out" "$T/bh.out"; then fail "C3 key leaked in banner"; else ok "C3 banner never prints a key"; fi

# ---------------- C4 periodic line
PS="$JEV_STATE_DIR/status-line-state.json"; rm -f "$PS"
bash "$BN" --periodic > "$T/p1.out" 2>/dev/null; assert_ne 0 "$(grep -c . "$T/p1.out")" "C4 first prompt emits one line"
assert_eq 1 "$(grep -c . "$T/p1.out")" "C4 periodic output is exactly one line"
assert_eq true "$(jq -e . "$PS" >/dev/null 2>&1 && echo true || echo false)" "C4 state file is valid JSON (atomic write)"
JEV_NOW_EPOCH=$((NOW+60)) bash "$BN" --periodic > "$T/p2.out" 2>/dev/null
assert_eq 0 "$(grep -c . "$T/p2.out")" "C4 silent when nothing changed inside the interval"
rm -f "$JEV_STATE_DIR/cooldown/jev-openrouter.json"
JEV_NOW_EPOCH=$((NOW+120)) bash "$BN" --periodic > "$T/p3.out" 2>/dev/null
assert_eq 1 "$(grep -c . "$T/p3.out")" "C4 emits when something changed (cooldown cleared)"
assert_contains "$T/p3.out" "changed" "C4 change line says what changed"
assert_contains "$T/p3.out" "jev-openrouter" "C4 change line names the endpoint"
JEV_NOW_EPOCH=$((NOW+120+1801)) bash "$BN" --periodic > "$T/p4.out" 2>/dev/null
assert_eq 1 "$(grep -c . "$T/p4.out")" "C4 emits again after the 30-minute interval with no change"
JEV_STATUS_INTERVAL_MIN=5 JEV_NOW_EPOCH=$((NOW+120+1801+301)) bash "$BN" --periodic > "$T/p5.out" 2>/dev/null
assert_eq 1 "$(grep -c . "$T/p5.out")" "C4 interval is configurable (JEV_STATUS_INTERVAL_MIN)"
printf 'garbage{' > "$PS"; JEV_NOW_EPOCH=$((NOW+9000)) bash "$BN" --periodic > "$T/p6.out" 2>/dev/null; assert_rc 0 "$?" "C4 corrupt state file tolerated (rc 0)"
assert_eq 1 "$(grep -c . "$T/p6.out")" "C4 corrupt state => emit and rewrite"

# ---------------- C5 report
export JEV_REPORT_DIR="$T/reports"; DAY="$(date -d "@$NOW" +%F)"
mkdir -p "$T/proj/docs"; export JEV_PROJECT_DIR="$T/proj"; ( cd "$T/proj" && bash "$RP" --no-live-credits > "$T/r.out" 2>"$T/r.err" ); assert_rc 0 "$?" "C5 report rc 0"
RF="$JEV_REPORT_DIR/jev-report-$DAY.md"
assert_file_exists "$RF" "C5 dated report written ($RF)"
assert_eq 600 "$(stat -c %a "$RF")" "C5 report mode 0600"
for sec in "Decisions per endpoint" "Failover" "Credits" "Calibration" "Local" "agreement"; do assert_contains "$RF" "$sec" "C5 report has '$sec'"; done
assert_contains "$RF" "jev-typesafe" "C5 report lists endpoints"
assert_contains "$RF" "no_credit" "C5 report lists result classes"
assert_file_absent "$T/proj/docs/qa/jev-report-$DAY.md" "C5 no docs/qa emission when docs/qa does not exist"
mkdir -p "$T/proj/docs/qa"; ( cd "$T/proj" && bash "$RP" --no-live-credits >"$T/r2.out" 2>&1 )
assert_file_exists "$T/proj/docs/qa/jev-report-$DAY.md" "C5 docs/qa emission when the dir exists"
if grep -qF -- "$SECRET" "$RF"; then fail "C5 key leaked in report"; else ok "C5 report never prints a key"; fi
( cd "$T/proj" && bash "$RP" --no-live-credits >/dev/null 2>&1 ); assert_eq 1 "$(ls "$JEV_REPORT_DIR" | wc -l)" "C5 re-run overwrites the same dated file (idempotent)"

# ---------------- C6 installer
export HOME_UNITS="$HOME/.config/systemd/user"
bash "$INST" > "$T/i1.out" 2>&1; assert_rc 0 "$?" "C6 installer dry-run rc 0"
assert_file_absent "$HOME_UNITS/jev-report.timer" "C6 dry-run writes nothing"
assert_contains "$T/i1.out" "dry-run" "C6 dry-run says so"
JEV_INSTALL_NO_SYSTEMCTL=1 bash "$INST" --apply > "$T/i2.out" 2>&1; assert_rc 0 "$?" "C6 --apply rc 0"
assert_file_exists "$HOME_UNITS/jev-report.timer" "C6 timer unit installed"
assert_file_exists "$HOME_UNITS/jev-report.service" "C6 service unit installed"
assert_contains "$HOME_UNITS/jev-report.timer" "OnCalendar=daily" "C6 timer is daily"
assert_contains "$HOME_UNITS/jev-report.service" "$REPO/scripts/jev/jev-report.sh" "C6 service runs jev-report.sh"
assert_not_contains "$HOME_UNITS/jev-report.service" "@" "C6 no unsubstituted placeholder"
finish

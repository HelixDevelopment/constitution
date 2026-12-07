#!/usr/bin/env bash
# Gate-logic tests + paired mutations for scripts/testing/kimi_live_matrix.py (§11.4.289(C)(2)).
# Fixtures (fixture HOME, fake kimi binary) exercise the harness's CHECK LOGIC only; they are NOT
# evidence that real Kimi works, and they never touch the real ~/.kimi*. Real evidence = a harness run
# against the real home.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
H="$HERE/../kimi_live_matrix.py"
REPO="$(cd "$HERE/../../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); echo "  ok   $1"; }
bad(){ FAIL=$((FAIL+1)); echo "  FAIL $1"; }
[ -f "$H" ] || { echo "RED: harness missing"; exit 1; }

jwt(){ python3 - "$1" "$2" <<'P'
import base64,json,sys
b=lambda o:base64.urlsafe_b64encode(json.dumps(o).encode()).decode().rstrip("=")
print(b({"alg":"x"})+"."+b({"region":sys.argv[1],"user_id":sys.argv[2],"sub":sys.argv[2]})+".sig")
P
}
FUT=$(( $(date +%s)+86400 )); PST=$(( $(date +%s)-86400 ))
# cred <home> <region_claim> <user> <expires_s> <with_refresh 1|0>
cred(){ mkdir -p "$1/credentials"; python3 - "$1/credentials/c.json" "$(jwt "$2" "$3")" "$4" "$5" <<'P'
import json,sys
d={"access_token":sys.argv[2],"expires_at":int(sys.argv[3]),"token_type":"Bearer"}
if sys.argv[4]=="1": d["refresh_token"]="r-"+"x"*40
json.dump(d,open(sys.argv[1],"w"))
P
}
# mk <dir> <region_marker> <base_host> <expires_s> [oauth_host_line]
mk(){ d="$1"; mkdir -p "$d/home/.kimi-code" "$d/proj"; K="$d/home/.kimi-code"; printf '%s' "$2" >"$K/region"
  { echo 'default_model = "kimi-code/k3"'; echo '[providers."managed:kimi-code"]'; echo 'type = "kimi"'
    echo "base_url = \"https://$3/coding/v1\""
    [ -n "${5:-}" ] && { echo '[providers."managed:kimi-code".oauth]'; echo "oauth_host = \"$5\""; }
    echo '[[hooks]]'; echo 'event = "PreToolUse"'; echo 'command = "bash jev-gate.sh"'
    echo '[mcp_servers.jev]'; echo 'command = "python3"'; } >"$K/config.toml"
  cred "$K" overseas userA "$4" 1
  echo "{\"kimi-coding\":{\"access\":\"x\",\"refresh\":\"y\",\"expires\":$((FUT*1000))}}" >"$d/auth.json"
  cat >"$d/kimi" <<'K'
#!/usr/bin/env bash
echo "$PWD" >>"${FAKE_OBS:-/dev/null}.cwd"; echo "NOAU=${KIMI_CODE_NO_AUTO_UPDATE:-}" >>"${FAKE_OBS:-/dev/null}.env"
n=$(cat "$FAKE_CNT" 2>/dev/null || echo 0); n=$((n+1)); echo $n >"$FAKE_CNT"
case "$1" in
 --version) echo 9.9.9;;
 doctor)
   case "${FAKE_DOCTOR:-good}" in
     good) echo "OK config.toml"; echo "  Unknown top-level key ignored by the v2 engine: mcp_servers.";;
     noneedle) echo "all fine";;
     alt) d=$(cat "$FAKE_CNT.doc" 2>/dev/null || echo 0); d=$((d+1)); echo $d >"$FAKE_CNT.doc"; if [ $((d%2)) -eq 0 ]; then echo "OK config.toml"; else echo "FAIL config.toml"; fi;;
     nomcpignored) echo "OK config.toml";;
     otherkey) echo "OK config.toml"; echo "  Unknown top-level key ignored by the v2 engine: foo."; echo "  mcp_servers loaded";;
   esac;;
 provider) echo "managed:kimi-code  type=kimi  models=6";;
 acp) if [ "${FAKE_ACP:-good}" = err ]; then echo '{"jsonrpc":"2.0","id":1,"error":{"code":-1,"message":"x"},"result":{}}'; else echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1}}'; fi;;
 -p)
   sid=session_fake1; w="$KIMI_CODE_HOME/sessions/wd_x/$sid/agents/main"
   case "${FAKE_P:-ok}" in
     ok|okquota|ok429)
       mkdir -p "$w"; printf '%s\n' '{"type":"usage.record","model":"kimi-code/fake-model","usage":{"inputOther":10,"output":2}}' '{"type":"turn.ended","requestId":"req_fake_123","reason":"completed","replyModel":{"id":"fake-model"}}' >"$w/wire.jsonl"
       echo '{"role":"assistant","content":"OK"}'
       echo '{"role":"meta","type":"session.resume_hint","session_id":"'$sid'"}'
       [ "$FAKE_P" = okquota ] && echo "Note: 12% of weekly quota used" >&2
       [ "$FAKE_P" = ok429 ] && echo "skipped 429 cached files" >&2
       echo "Authorization: Bearer sk-RAWTOKENabcdefghij1234" >&2; echo "sk-RAWTOKENabcdefghij1234" >&2; exit 0;;
     quota) echo '{"type":"error","error":{"type":"exceeded_current_quota_error","status":429}}'; exit 1;;
     strayok) echo '{"role":"meta","content":"all OK here"}'; exit 0;;
   esac;;
esac
K
  chmod +x "$d/kimi"; }
# run <dir> [env...] -> echoes rc
run(){ d="$1"; shift; ( export HOME="$d/home" KM_KIMI_BIN="$d/kimi" KM_KIMI_HOME="$d/home/.kimi-code" KIMI_CODE_HOME="$d/home/.kimi-code" KM_PI_AUTH="$d/auth.json" KM_EVID_DIR="$d/ev" KM_PROJECT_ROOT="$d/proj" KM_CALL_BUDGET="${KM_CALL_BUDGET:-0}" FAKE_CNT="$d/cnt" FAKE_OBS="$d/obs"; for kv in "$@"; do export "$kv"; done; python3 "$H" >"$d/out" 2>&1; echo $? ); }
fld(){ FE="$3" python3 -c "
import json,os,sys
d=json.load(open(sys.argv[1]+'/ev/summary.json'));c=d['checks'][sys.argv[2]]
print(eval(os.environ['FE']))" "$1" "$2" 2>/dev/null; }
verdict(){ fld "$1" "$2" "c['verdict']"; }
reason(){ fld "$1" "$2" "c['reason']"; }
exp(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got '$2' want '$3')"; }

# ---- baseline
mk "$T/good" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/good" >/dev/null
exp "K3 consistent PASS" "$(verdict "$T/good" K3)" PASS
exp "K8 acp PASS" "$(verdict "$T/good" K8)" PASS
exp "K4 budget0 SKIP" "$(verdict "$T/good" K4)" SKIP
exp "K9 own cred+refresh PASS" "$(verdict "$T/good" K9)" PASS
exp "K7 mcp only in ignored key FAIL" "$(verdict "$T/good" K7)" FAIL
exp "C1 K6 static registration is PROVISIONAL, never PASS" "$(verdict "$T/good" K6)" PROVISIONAL
exp "summary sha256 equals real digest" "$(cat "$T/good/ev/summary.json.sha256")" "$(sha256sum "$T/good/ev/summary.json" | cut -d' ' -f1)"
exp "I2 summary names binary sha256" "$(python3 -c "import json;print(json.load(open('$T/good/ev/summary.json'))['kimi_bin_sha256'])")" "$(sha256sum "$T/good/kimi" | cut -d' ' -f1)"
python3 -c "import json;d=json.load(open('$T/good/ev/summary.json'));assert d['harness_sha256'] and 'KM_KIMI_BIN' in d['overrides']" && ok "I2 harness hash + overrides recorded" || bad "I2 fields"
# I2: override without evidence dir refuses, writes nothing into docs/qa
b=$(ls "$REPO/docs/qa/kimi_live" 2>/dev/null | wc -l)
( export HOME="$T/good/home" KM_KIMI_BIN="$T/good/kimi" KM_KIMI_HOME="$T/good/home/.kimi-code"; unset KM_EVID_DIR; python3 "$H" >"$T/ov.out" 2>&1; echo $? >"$T/ov.rc" )
a=$(ls "$REPO/docs/qa/kimi_live" 2>/dev/null | wc -l)
exp "I2 override without KM_EVID_DIR refused (rc 3)" "$(cat "$T/ov.rc")" 3
exp "I2 nothing written to docs/qa" "$a" "$b"
# ---- I3 K3 follows kimi's resolution
mk "$T/k3a" mainland-cn api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k3a" >/dev/null
exp "I3 stale marker does not FAIL K3 (oauth_host wins)" "$(verdict "$T/k3a" K3)" PASS
exp "I3 stale marker reported as WARN" "$(fld "$T/k3a" K3 "'warn_stale_region_marker' in c['evidence']")" True
mk "$T/k3b" global api.kimi.com "$FUT" https://auth.kimi.ai; run "$T/k3b" >/dev/null
exp "K3 real mismatch (effective global, base_url .com) FAIL" "$(verdict "$T/k3b" K3)" FAIL
mk "$T/k3c" global notkimi.ai "$FUT" https://auth.kimi.ai; run "$T/k3c" >/dev/null
exp "m1 notkimi.ai FAIL (dot boundary)" "$(verdict "$T/k3c" K3)" FAIL
mk "$T/k3d" weird api.kimi.ai "$FUT"; run "$T/k3d" >/dev/null   # no oauth_host; token claim overseas => global
exp "K3 falls to token region claim" "$(verdict "$T/k3d" K3)" PASS
mk "$T/k3e" weird api.kimi.ai "$FUT"; cred "$T/k3e/home/.kimi-code" cosmic userA "$FUT" 1; run "$T/k3e" >/dev/null
exp "K3 unknown everywhere BLIND" "$(verdict "$T/k3e" K3)" BLIND
# ---- I4 K9
mk "$T/k9a" global api.kimi.ai "$PST" https://auth.kimi.ai; run "$T/k9a" >/dev/null
exp "I4 expired access + refresh present => PASS" "$(verdict "$T/k9a" K9)" PASS
mk "$T/k9b" global api.kimi.ai "$PST" https://auth.kimi.ai; cred "$T/k9b/home/.kimi-code" overseas userA "$PST" 0; run "$T/k9b" >/dev/null
exp "I4 expired, no refresh => FAIL" "$(verdict "$T/k9b" K9)" FAIL
exp "I4 pi copy expiry is informational" "$(fld "$T/k9b" K9 "'pi_copy_expires_utc' in c['evidence']")" True
# ---- I5 K10
mk "$T/k10" global api.kimi.ai "$FUT" https://auth.kimi.ai; mkdir -p "$T/k10/home/.kimi-code-kimi1"; cred "$T/k10/home/.kimi-code-kimi1" overseas userB "$PST" 1; run "$T/k10" >/dev/null
exp "I5 K10 SKIP" "$(verdict "$T/k10" K10)" SKIP
case "$(reason "$T/k10" K10)" in *different*user*expired*) ok "I5 reason names different user + expired, not 'not logged in'";; *) bad "I5 reason: $(reason "$T/k10" K10)";; esac
mk "$T/k10b" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k10b" >/dev/null
case "$(reason "$T/k10b" K10)" in *no_second*) ok "K10 no sibling => no_second_account";; *) bad "K10b: $(reason "$T/k10b" K10)";; esac
# ---- C1 K6 / K7
mk "$T/k6" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/jev-gate/other/' "$T/k6/home/.kimi-code/config.toml"; run "$T/k6" >/dev/null
exp "K6 hooks without gate => FAIL" "$(verdict "$T/k6" K6)" FAIL
mk "$T/k6b" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/bash jev-gate.sh/bash other.sh/' "$T/k6b/home/.kimi-code/config.toml"; echo '# jev-gate mentioned in a comment only' >>"$T/k6b/home/.kimi-code/config.toml"; run "$T/k6b" >/dev/null
exp "K6 gate string outside hooks block => FAIL" "$(verdict "$T/k6b" K6)" FAIL
mk "$T/k6c" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i '/\[\[hooks\]\]/,/^command/d' "$T/k6c/home/.kimi-code/config.toml"; run "$T/k6c" >/dev/null
exp "K6 no hook => FAIL" "$(verdict "$T/k6c" K6)" FAIL
mk "$T/k7a" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i '/mcp_servers/,$d' "$T/k7a/home/.kimi-code/config.toml"; echo '{"mcpServers":{"jev":{"command":"python3"}}}' >"$T/k7a/home/.kimi-code/mcp.json"; run "$T/k7a" FAKE_DOCTOR=nomcpignored >/dev/null
exp "I7 K7 sees jev in mcp.json => PROVISIONAL (not PASS)" "$(verdict "$T/k7a" K7)" PROVISIONAL
mk "$T/k7b" global api.kimi.ai "$FUT" https://auth.kimi.ai; mkdir -p "$T/k7b/proj/.kimi-code"; echo '{"mcpServers":{"jev":{}}}' >"$T/k7b/proj/.kimi-code/mcp.json"; run "$T/k7b" >/dev/null
exp "K7 sees jev in <cwd>/.kimi-code/mcp.json => PROVISIONAL" "$(verdict "$T/k7b" K7)" PROVISIONAL
mk "$T/k7c" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k7c" FAKE_DOCTOR=otherkey >/dev/null
exp "m2 ignored-key test is structural: foo ignored, mcp_servers loaded => not 'ignored'" "$(reason "$T/k7c" K7 | grep -c 'IGNORED')" 0
# ---- reviewer mutations MA-MG
mk "$T/k1" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k1" FAKE_DOCTOR=noneedle >/dev/null
exp "MD K1 needle absent => BLIND" "$(verdict "$T/k1" K1)" BLIND
mk "$T/nd" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/nd" FAKE_DOCTOR=alt >/dev/null
exp "MB nondeterministic K1 forced FAIL" "$(verdict "$T/nd" K1)" FAIL
exp "MB reason names non-determinism" "$(reason "$T/nd" K1 | grep -c 'non-deterministic')" 1
mk "$T/k8" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k8" FAKE_ACP=err >/dev/null
exp "ME K8 error reply => FAIL" "$(verdict "$T/k8" K8)" FAIL
# ---- K4 / I6 / I7 (budget 1 on fixture)
mk "$T/p1" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/p1" FAKE_P=ok >/dev/null
exp "K4 success => PASS" "$(verdict "$T/p1" K4)" PASS
exp "§289(D) model id from wire.jsonl" "$(fld "$T/p1" K4 "c['evidence']['wire']['model']")" kimi-code/fake-model
exp "§289(D) request id from wire.jsonl" "$(fld "$T/p1" K4 "c['evidence']['wire']['request_id']")" req_fake_123
exp "§289(D) usage from wire.jsonl" "$(fld "$T/p1" K4 "c['evidence']['wire']['usage']['output']")" 2
exp "§289(D) endpoint + binary hash" "$(fld "$T/p1" K4 "c['evidence']['endpoint']+'|'+c['evidence']['kimi_bin_sha256'][:8]")" "https://api.kimi.ai/coding/v1|$(sha256sum "$T/p1/kimi" | cut -c1-8)"
exp "MA raw sk- token redacted from evidence" "$(grep -rc 'sk-RAWTOKEN' "$T/p1/ev" | awk -F: '{s+=$2} END{print s}')" 0
[ "$(sort -u "$T/p1/obs.cwd" | wc -l)" -ge 1 ] && [ "$(sort -u "$T/p1/obs.cwd" | grep -c "$REPO")" -eq 0 ] && ok "I7 kimi never run from the repo cwd" || bad "I7 cwd"
grep -q 'NOAU=1' "$T/p1/obs.env" && ! grep -q 'NOAU=$' "$T/p1/obs.env" && ok "I7 KIMI_CODE_NO_AUTO_UPDATE=1 on every kimi call" || bad "I7 NOAU"
mk "$T/p2" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/p2" FAKE_P=okquota >/dev/null
exp "I6 success + stderr 'weekly quota' => PASS not BLOCKED_QUOTA" "$(verdict "$T/p2" K4)" PASS
mk "$T/p3" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/p3" FAKE_P=ok429 >/dev/null
exp "I6 success + stderr '429 cached' => PASS" "$(verdict "$T/p3" K4)" PASS
mk "$T/p4" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/p4" FAKE_P=quota >/dev/null
exp "429 error event => BLOCKED_QUOTA" "$(verdict "$T/p4" K4)" BLOCKED_QUOTA
exp "K5 derived BLOCKED_QUOTA" "$(verdict "$T/p4" K5)" BLOCKED_QUOTA
mk "$T/p5" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/p5" FAKE_P=strayok >/dev/null
exp "stray OK text => FAIL not PASS" "$(verdict "$T/p5" K4)" FAIL
mk "$T/p6" global api.kimi.ai "$FUT" https://auth.kimi.ai; rc=$(KM_CALL_BUDGET=abc run "$T/p6" FAKE_DOCTOR=nomcpignored)
exp "m3 non-integer budget => exit 2" "$rc" 2
exp "m3 K4 BLIND" "$(verdict "$T/p6" K4)" BLIND
# ---- provisional K4 record from wire (no model call)
OLD="$T/old_K4.json"; echo '{"verdict":"PASS","evidence":{"captured":"{\"role\":\"assistant\",\"content\":\"OK\"}"}}' >"$OLD"
mk "$T/pv" global api.kimi.ai "$FUT" https://auth.kimi.ai; mkdir -p "$T/pv/home/.kimi-code/sessions/wd_x/session_fake1/agents/main"
printf '%s\n' '{"type":"usage.record","model":"kimi-code/fake-model","usage":{"output":2}}' '{"type":"turn.ended","requestId":"req_fake_123","reason":"completed"}' >"$T/pv/home/.kimi-code/sessions/wd_x/session_fake1/agents/main/wire.jsonl"
( export HOME="$T/pv/home" KM_KIMI_BIN="$T/pv/kimi" KM_KIMI_HOME="$T/pv/home/.kimi-code"; python3 "$H" --provisional-k4 "$OLD" session_fake1 >"$T/pv.json" 2>&1 )
python3 -c "import json;d=json.load(open('$T/pv.json'));assert d['verdict']=='PROVISIONAL' and d['evidence']['wire']['request_id']=='req_fake_123' and d['evidence']['model_call_made_this_round'] is False" && ok "provisional K4 relabel carries wire fields, no new call" || bad "provisional K4"
echo "TOTAL pass=$PASS fail=$FAIL"; [ "$FAIL" -eq 0 ]

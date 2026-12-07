#!/usr/bin/env bash
# Gate-logic tests + paired mutations for scripts/testing/kimi_live_matrix.py (§11.4.289(C)(2)).
# The fake kimi binary reproduces REAL captured/kimi-2.9.0-code shapes (doctor text, ACP initialize result,
# wire.jsonl turn.ended.error records, formatStartupError stderr); it is NOT evidence that real Kimi works and
# never touches the real ~/.kimi*. Real evidence = a harness run against the real home.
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
# HERMETIC BY CONSTRUCTION (R3-C2): the real HOME, real kimi binary and real ~/.kimi* are unreachable from every case here.
# HOME is a fixture whose default kimi path holds a TRAP binary that records any invocation; every harness run is either
# given explicit fake targets + KM_EVID_DIR, or runs from a COPY of the harness whose ROOT (and docs/qa) is scratch.
for v in $(env | grep -oE '^(KIMI|KM)_[A-Za-z0-9_]*'); do unset "$v"; done
HERMETIC="$T/hermetic"; mkdir -p "$HERMETIC/.kimi-code/bin"; TRAP_LOG="$T/trap.log"; : >"$TRAP_LOG"
printf '#!/usr/bin/env bash\necho "TRAP $*" >>"%s"\nexit 99\n' "$TRAP_LOG" >"$HERMETIC/.kimi-code/bin/kimi"; chmod +x "$HERMETIC/.kimi-code/bin/kimi"
export HOME="$HERMETIC"
QA0=$(ls "$REPO/docs/qa/kimi_live" 2>/dev/null | wc -l)
NOW=$(date +%s); FUT=$((NOW+86400)); PST=$((NOW-86400)); LONGPST=$((NOW-86400*60)); LONGFUT=$((NOW+86400*30))

# jwt <region> <user> <exp>
jwt(){ python3 - "$1" "$2" "$3" <<'P'
import base64,json,sys
b=lambda o:base64.urlsafe_b64encode(json.dumps(o).encode()).decode().rstrip("=")
print(b({"alg":"x"})+"."+b({"region":sys.argv[1],"user_id":sys.argv[2],"sub":sys.argv[2],"exp":int(sys.argv[3])})+".sig")
P
}
# cred <home> <user> <access_exp_s> <refresh ok|dead|none>
cred(){ mkdir -p "$1/credentials"; python3 - "$1/credentials/c.json" "$(jwt overseas "$2" "$3")" "$3" "$4" "$(jwt overseas "$2" "$LONGFUT")" "$(jwt overseas "$2" "$LONGPST")" <<'P'
import json,sys
d={"access_token":sys.argv[2],"expires_at":int(sys.argv[3]),"token_type":"Bearer"}
if sys.argv[4]=="ok": d["refresh_token"]=sys.argv[5]
if sys.argv[4]=="dead": d["refresh_token"]=sys.argv[6]
json.dump(d,open(sys.argv[1],"w"))
P
}
# mk <dir> <marker> <base_host> <access_exp> <oauth_host_url|-> [oauth_key|-]
mk(){ d="$1"; mkdir -p "$d/home/.kimi-code" "$d/proj"; K="$d/home/.kimi-code"; printf '%s' "$2" >"$K/region"
  { echo 'default_model = "kimi-code/k3"'; echo '[providers."managed:kimi-code"]'; echo 'type = "kimi"'
    echo "base_url = \"https://$3/coding/v1\""
    if [ "${5:--}" != "-" ] || [ "${6:--}" != "-" ]; then echo '[providers."managed:kimi-code".oauth]'; echo 'storage = "file"'
      [ "${6:--}" != "-" ] && echo "key = \"$6\""; [ "${5:--}" != "-" ] && echo "oauth_host = \"$5\""; fi
    echo '[[hooks]]'; echo 'event = "PreToolUse"'; echo 'command = "bash jev-gate.sh"'
    echo '[mcp_servers.jev]'; echo 'command = "python3"'; } >"$K/config.toml"
  cred "$K" userA "$4" ok
  echo "{\"kimi-coding\":{\"access\":\"x\",\"refresh\":\"y\",\"expires\":$((FUT*1000))}}" >"$d/auth.json"
  cat >"$d/kimi" <<'K'
#!/usr/bin/env bash
{ echo "$PWD"; } >>"${FAKE_OBS:-/dev/null}.cwd"; echo "NOAU=${KIMI_CODE_NO_AUTO_UPDATE:-}" >>"${FAKE_OBS:-/dev/null}.env"
echo "ENTRIES=$(ls -A "$PWD" | wc -l) GIT=$(git -C "$PWD" rev-parse --is-inside-work-tree 2>/dev/null || echo no)" >>"${FAKE_OBS:-/dev/null}.cwdinfo"
case "$1" in
 --version) echo "2.9.0";;
 doctor)
   case "${FAKE_DOCTOR:-good}" in
     good|noneedle|alt|alt2|nomcpignored|otherkey)
       mode="${FAKE_DOCTOR:-good}"
       d=$(cat "$FAKE_CNT.doc" 2>/dev/null || echo 0); d=$((d+1)); echo $d >"$FAKE_CNT.doc"
       echo "Kimi doctor"; echo
       if [ "$mode" = noneedle ]; then echo "all fine"; exit 0; fi
       if [ "$mode" = alt ] && [ $((d%2)) -eq 1 ]; then echo "FAIL config.toml  $HOME/.kimi-code/config.toml"
       elif [ "$mode" = alt2 ] && [ "$d" -gt 1 ]; then echo "FAIL config.toml  $HOME/.kimi-code/config.toml"
       else echo "OK config.toml  $HOME/.kimi-code/config.toml"; fi
       case "$mode" in nomcpignored|alt|alt2) ;; otherkey) echo "  Unknown top-level key ignored by the v2 engine: foo."; echo "  mcp_servers loaded";;
         *) echo "  Unknown top-level key ignored by the v2 engine: mcp_servers.";; esac
       echo "OK tui.toml     $HOME/.kimi-code/tui.toml"; echo; echo "All checked config files are valid.";;
   esac;;
 provider) printf 'managed:kimi-code  type=kimi  models=6  source=oauth\n\nDefault model: kimi-code/k3\n';;
 acp) case "${FAKE_ACP:-good}" in
        good) echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1,"agentCapabilities":{"loadSession":true,"promptCapabilities":{"image":true,"audio":false,"embeddedContext":true},"sessionCapabilities":{"list":{},"resume":{}},"mcpCapabilities":{"http":true,"sse":true},"auth":{"logout":{}}},"authMethods":[{"id":"login","type":"terminal","name":"Login with Kimi account"}],"agentInfo":{"name":"Kimi Code CLI","version":"2.9.0"}}}';;
        err) echo '{"jsonrpc":"2.0","id":1,"error":{"code":-1,"message":"x"},"result":{"protocolVersion":1,"agentInfo":{"name":"Kimi Code CLI","version":"2.9.0"}}}';;
        thin) echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1}}';;
        id2) echo '{"jsonrpc":"2.0","id":2,"result":{"protocolVersion":1,"agentInfo":{"name":"Kimi Code CLI","version":"2.9.0"}}}';;
        ailist) echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1,"agentInfo":["x"]}}';;
        sess) sd="$KIMI_CODE_HOME/sessions/wd_$(basename "$PWD")_h1/session_stale/agents/main"; mkdir -p "$sd"; printf '%s\n' '{"type":"usage.record","model":"STALE/model","usage":{"output":1}}' '{"type":"turn.ended","reason":"completed","requestId":"rSTALE"}' >"$sd/wire.jsonl"
              echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"Kimi Code CLI","version":"2.9.0"}}}';;
      esac;;
 -p)
   P="${FAKE_P:-ok}"; sid=session_fake1; w="$KIMI_CODE_HOME/sessions/wd_x/$sid/agents/main"
   wirefail(){ mkdir -p "$w"; printf '%s\n' "{\"type\":\"turn.ended\",\"agentId\":\"main\",\"turnId\":0,\"reason\":\"failed\",\"durationMs\":1234,\"error\":{\"code\":\"$1\",\"name\":\"$2\",\"retryable\":$3,\"message\":\"$5\",\"details\":{\"statusCode\":$4,\"requestId\":null,\"traceId\":\"TRACE\"}}}" >"$w/wire.jsonl"; }
   w="$KIMI_CODE_HOME/sessions/wd_$(basename "$PWD")_h1/$sid/agents/main"
   # REAL `kimi -p` failure stderr (runV2Print plain Error "<code>: <message>" printed by formatStartupError); no `message:` line
   stderrfail(){ printf 'error: failed to run prompt: provider.api_error: %s\nSee log: /x/kimi.log\n' "$1" >&2; }
   Q429="You've reached your weekly (7-day) usage limit. Your quota will reset at a later time."
   okwire(){ mkdir -p "$w"; printf '%s\n' '{"type":"usage.record","agentId":"main","model":"kimi-code/fake-model","usage":{"inputOther":10,"output":2},"usageScope":"turn"}' '{"type":"turn.ended","agentId":"main","turnId":0,"reason":"completed","requestId":"req_fake_123","replyModel":{"model":"fake-model","provider":"openai"}}' >"$w/wire.jsonl"; }
   okout(){ echo '{"role":"meta","type":"system.version","version":"2.9.0"}'; echo '{"role":"assistant","content":"OK"}'; echo '{"role":"meta","type":"session.resume_hint","session_id":"'$sid'"}'; }
   case "$P" in
     ok) okwire; okout;;
     okquota) okwire; okout; echo "Note: 12% of weekly quota used" >&2;;
     okwarn) okwire; okout; stderrfail "$Q429";;
     okconc) okwire; okout; mkdir -p "$KIMI_CODE_HOME/sessions/wm_zzz/session_other/agents/main"; printf '%s\n' '{"type":"usage.record","model":"OTHER/desktop-model","usage":{"output":9}}' '{"type":"turn.ended","reason":"completed","requestId":"rOTHER"}' >"$KIMI_CODE_HOME/sessions/wm_zzz/session_other/agents/main/wire.jsonl";;
     okmulti) okwire; okout; mkdir -p "$w/../../../s2/agents/main"; cp "$w/wire.jsonl" "$w/../../../s2/agents/main/wire.jsonl";;
     noreq) mkdir -p "$w"; printf '%s\n' '{"type":"usage.record","model":"kimi-code/fake-model","usage":{"output":2}}' '{"type":"turn.ended","reason":"completed"}' >"$w/wire.jsonl"; okout;;
     nomodel) mkdir -p "$w"; printf '%s\n' '{"type":"turn.ended","reason":"completed","requestId":"req_x"}' >"$w/wire.jsonl"; okout;;
     ok429) okwire; okout; echo "skipped 429 cached files" >&2;;
     oksecret) okwire; okout; echo "Authorization: Bearer sk-RAWTOKENabcdefghij1234" >&2; echo "sk-RAWTOKENabcdefghij1234" >&2; echo "config at $HOME/.kimi-code/config.toml" >&2;;
     okrc1) okwire; okout; exit 1;;
     nowire) okout;;
     quota429) echo '{"role":"meta","type":"system.version","version":"2.9.0"}'; wirefail provider.api_error APIProviderQuotaExhaustedError false 429 "$Q429"; stderrfail "$Q429"; exit 1;;
     quota429other) wirefail provider.api_error SomeOtherError false 429 "rate"; echo "x" >&2; exit 1;;
     quota403) wirefail provider.auth_error APIStatusError false 403 "403 You've reached your 5-hour usage limit. Your quota will reset soon."; exit 1;;
     auth403) wirefail provider.auth_error APIStatusError false 403 "403 token expired or revoked"; exit 1;;
     detlist) mkdir -p "$w"; printf '%s\n' '{"type":"turn.ended","reason":"failed","error":{"code":"x","name":"E","retryable":false,"message":"m","details":[1]}}' >"$w/wire.jsonl"; exit 1;;
     retry429) wirefail provider.api_error ChatProviderError true 429 "temporary"; exit 1;;
     stderronly) stderrfail "$Q429"; exit 1;;
     strayok) echo '{"role":"meta","content":"all OK here"}'; exit 0;;
     nondict) echo '429'; exit 1;;
   esac;;
esac
K
  chmod +x "$d/kimi"; }
run(){ d="$1"; shift; ( export HOME="$d/home" KM_KIMI_BIN="$d/kimi" KM_KIMI_HOME="$d/home/.kimi-code" KIMI_CODE_HOME="$d/home/.kimi-code" KM_PI_AUTH="$d/auth.json" KM_EVID_DIR="$d/ev" KM_PROJECT_ROOT="$d/proj" KM_CALL_BUDGET="${KM_CALL_BUDGET:-0}" FAKE_CNT="$d/cnt" FAKE_OBS="$d/obs"; for v in $(env | grep -oE '^KIMI_[A-Za-z0-9_]*'); do unset "$v"; done; export KIMI_CODE_HOME="$d/home/.kimi-code"; for kv in "$@"; do export "$kv"; done; python3 "$H" >"$d/out" 2>&1; echo $? ); }
fld(){ FE="$3" python3 -c "
import json,os,sys
d=json.load(open(sys.argv[1]+'/ev/summary.json'));c=d['checks'][sys.argv[2]]
print(eval(os.environ['FE']))" "$1" "$2" 2>/dev/null; }
verdict(){ fld "$1" "$2" "c['verdict']"; }
reason(){ fld "$1" "$2" "c['reason']"; }
exp(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got '$2' want '$3')"; }
OKD=nomcpignored

# ---- baseline (real doctor/ACP shapes)
mk "$T/good" global api.kimi.ai "$FUT" https://auth.kimi.ai; rc=$(run "$T/good")
exp "K1 real doctor text PASS" "$(verdict "$T/good" K1)" PASS
exp "K3 consistent PASS" "$(verdict "$T/good" K3)" PASS
exp "K8 real ACP result PASS" "$(verdict "$T/good" K8)" PASS
exp "K4 budget0 SKIP" "$(verdict "$T/good" K4)" SKIP
exp "K9 own cred valid PASS" "$(verdict "$T/good" K9)" PASS
exp "K7 mcp only in ignored key FAIL" "$(verdict "$T/good" K7)" FAIL
exp "C1 K6 static registration PROVISIONAL" "$(verdict "$T/good" K6)" PROVISIONAL
exp "exit 1 when any FAIL" "$rc" 1
exp "summary sha256 equals real digest" "$(cat "$T/good/ev/summary.json.sha256")" "$(sha256sum "$T/good/ev/summary.json" | cut -d' ' -f1)"
exp "I2 summary names binary sha256" "$(python3 -c "import json;print(json.load(open('$T/good/ev/summary.json'))['kimi_bin_sha256'])")" "$(sha256sum "$T/good/kimi" | cut -d' ' -f1)"
python3 -c "import json;d=json.load(open('$T/good/ev/summary.json'));assert d['harness_sha256'] and 'KM_KIMI_BIN' in d['overrides']" && ok "I2 harness hash + overrides recorded" || bad "I2 fields"
exp "N3 no stale-marker WARN when marker agrees" "$(fld "$T/good" K3 "'warn_stale_region_marker' in c['evidence']")" False
exp "m3 exit 5 when only PASS/PROVISIONAL/SKIP" "$(run "$T/good" FAKE_DOCTOR=$OKD)" 5
# ---- I4 / N7: every override alone is refused without KM_EVID_DIR; nothing lands in docs/qa
# Each member is judged by the pure functions (no kimi, no HOME access): compute_overrides + refused.
py(){ python3 -c "import importlib.util;s=importlib.util.spec_from_file_location('m','$H');m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
$1"; }
for ov in KM_KIMI_BIN KM_KIMI_HOME KM_PI_AUTH KM_PROJECT_ROOT KIMI_CODE_HOME KIMI_CODE_BASE_URL KIMI_MODEL_NAME KIMI_MODEL_API_KEY KIMI_MODEL_BASE_URL KIMI_MODEL_PROVIDER_TYPE KIMI_CODE_OAUTH_HOST KIMI_OAUTH_HOST KIMI_CODE_REGION_MARKER KIMI_PLUGIN_ROOT KIMI_DISABLE_OAUTH_LOCK KIMI_ANYTHING_ELSE; do
  exp "N7/R3-I2 $ov alone is an override and is refused without KM_EVID_DIR" "$(py "e={'HOME':'/h','$ov':'x'};o=m.compute_overrides(e,'/h');print('$ov' in o, m.refused(o,None), m.refused(o,'/e'))")" "True True False"
done
exp "KIMI_CODE_NO_AUTO_UPDATE (set by the harness itself) is not an override" "$(py "print(m.compute_overrides({'HOME':'/h','KIMI_CODE_NO_AUTO_UPDATE':'1'},'/h'))")" "[]"
exp "R3-I2/Q4b real HOME + no overrides => not refused" "$(py "o=m.compute_overrides({'HOME':'/h'},'/h');print(o, m.refused(o,None))")" "[] False"
exp "HOME differing from the account home is an override" "$(py "o=m.compute_overrides({'HOME':'/other'},'/h');print(o, m.refused(o,None))")" "['HOME'] True"
exp "m HOME trailing slash is the same home (not an override)" "$(py "print(m.compute_overrides({'HOME':'/h/'},'/h'))")" "[]"
exp "no resolvable account home => HOME is an override" "$(py "print(m.compute_overrides({'HOME':'/h'},None))")" "['HOME']"
exp "guarded(): a crashing check is BLIND with evidence, not an uncaught exception" "$(py "print(m.guarded(lambda: 1/0)['verdict'])")" BLIND
# End-to-end, from a COPY of the harness (ROOT = scratch): HOME fixture is an override, so rc 3, and nothing is reached.
CP="$T/cp"; mkdir -p "$CP/scripts/testing"; cp "$H" "$CP/scripts/testing/"
rc=$( ( unset KM_EVID_DIR; python3 "$CP/scripts/testing/kimi_live_matrix.py" >"$T/ov.out" 2>&1; echo $? ) )
exp "HOME override end-to-end refused (rc 3)" "$rc" 3
exp "R3-C2 trap kimi never invoked (0 calls of any kind)" "$(wc -l <"$TRAP_LOG")" 0
exp "R3-C2 no docs/qa written in the harness copy" "$(ls "$CP/docs/qa" 2>/dev/null | wc -l)" 0
# ---- I3 K3: kimi's real resolution (no JWT claim)
mk "$T/k3a" mainland-cn api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k3a" >/dev/null
exp "K3 configured oauth_host beats stale marker => PASS" "$(verdict "$T/k3a" K3)" PASS
exp "K3 stale marker surfaced as WARN (evidence)" "$(fld "$T/k3a" K3 "'warn_stale_region_marker' in c['evidence']")" True
grep -q "WARN K3" "$T/k3a/out" && ok "m4 stale-marker WARN printed on console" || bad "m4 console WARN"
mk "$T/k3b" global api.kimi.com "$FUT" https://auth.kimi.ai; run "$T/k3b" >/dev/null
exp "K3 real mismatch FAIL" "$(verdict "$T/k3b" K3)" FAIL
mk "$T/k3c" global notkimi.ai "$FUT" https://auth.kimi.ai; run "$T/k3c" >/dev/null
exp "m1 notkimi.ai FAIL" "$(verdict "$T/k3c" K3)" FAIL
mk "$T/p3" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/p3" KIMI_CODE_OAUTH_HOST=https://auth.kimi.com >/dev/null
exp "P3/N4 env full URL .com beats config => mainland-cn => FAIL" "$(verdict "$T/p3" K3)" FAIL
mk "$T/p3b" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/p3b" KIMI_CODE_OAUTH_HOST=auth.kimi.ai >/dev/null
exp "P3b bare-host env unrecognised => mainland-cn => FAIL" "$(verdict "$T/p3b" K3)" FAIL
mk "$T/p3c" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/p3c" KIMI_OAUTH_HOST=https://auth.kimi.ai/ >/dev/null
exp "env full URL with trailing slash normalised => global => PASS" "$(verdict "$T/p3c" K3)" PASS
mk "$T/p4" mainland-cn api.kimi.ai "$FUT" -; run "$T/p4" >/dev/null
exp "P4 no oauth_host, marker mainland-cn, JWT region claim ignored => FAIL" "$(verdict "$T/p4" K3)" FAIL
mk "$T/p4b" global api.kimi.ai "$FUT" - oauth/kimi-code; run "$T/p4b" >/dev/null
exp "P4b oauth key oauth/kimi-code => mainland-cn beats marker => FAIL" "$(verdict "$T/p4b" K3)" FAIL
mk "$T/k3m" global api.kimi.ai "$FUT" -; run "$T/k3m" >/dev/null
exp "K3 marker global used when no host/key => PASS" "$(verdict "$T/k3m" K3)" PASS
mk "$T/k3d" weird api.kimi.com "$FUT" -; run "$T/k3d" >/dev/null
exp "K3 invalid marker => default mainland-cn => PASS vs kimi.com" "$(verdict "$T/k3d" K3)" PASS
mk "$T/k3e" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/^oauth_host/#oauth_host/' "$T/k3e/home/.kimi-code/config.toml"; run "$T/k3e" >/dev/null
exp "n1 commented-out oauth_host ignored (falls to marker global)" "$(fld "$T/k3e" K3 "c['evidence']['source']")" "region marker file"
# ---- I2 K9 (refresh JWT exp)
mk "$T/k9a" global api.kimi.ai "$PST" https://auth.kimi.ai; run "$T/k9a" >/dev/null
exp "K9 expired access + refresh unexpired by exp => PROVISIONAL" "$(verdict "$T/k9a" K9)" PROVISIONAL
mk "$T/k9b" global api.kimi.ai "$LONGPST" https://auth.kimi.ai; cred "$T/k9b/home/.kimi-code" userA "$LONGPST" dead; run "$T/k9b" >/dev/null
exp "P1 both expired (refresh exp past) => FAIL" "$(verdict "$T/k9b" K9)" FAIL
mk "$T/k9c" global api.kimi.ai "$PST" https://auth.kimi.ai; cred "$T/k9c/home/.kimi-code" userA "$PST" none; run "$T/k9c" >/dev/null
exp "K9 expired, no refresh => FAIL" "$(verdict "$T/k9c" K9)" FAIL
exp "K9 pi copy expiry informational" "$(fld "$T/k9c" K9 "'pi_copy_expires_utc' in c['evidence']")" True
mk "$T/k9d" global api.kimi.ai "$FUT" https://auth.kimi.ai; cred "$T/k9d/home/.kimi-code" userA "$FUT" ok; run "$T/k9d" >/dev/null
exp "K9 fully valid => PASS" "$(verdict "$T/k9d" K9)" PASS
# ---- R3 K3 residuals (Q1-Q3), K9 (R3M3, X1, X3, first-file), K7 key class (R3-I5), crash class, exit precedence
mk "$T/q1k" global api.kimi.ai "$FUT" https://auth.kimi.ai; rm -rf -- "${T:?}/q1k/home/.kimi-code/credentials"; sed -i '/^oauth_host/d' "$T/q1k/home/.kimi-code/config.toml"; : >"$T/q1k/home/.kimi-code/region"; run "$T/q1k" >/dev/null
exp "Q1 logged out + no valid marker => K3 BLIND (not a false FAIL)" "$(verdict "$T/q1k" K3)" BLIND
mk "$T/q1m" global api.kimi.ai "$FUT" https://auth.kimi.ai; rm -rf -- "${T:?}/q1m/home/.kimi-code/credentials"; run "$T/q1m" >/dev/null
exp "Q1b logged out + valid marker global vs api.kimi.ai => PASS via marker" "$(fld "$T/q1m" K3 "c['verdict']+'|'+c['evidence']['source']")" "PASS|region marker file"
mk "$T/q2" global api.kimi.ai "$FUT" -; run "$T/q2" KIMI_CODE_REGION_MARKER=off >/dev/null
exp "Q2 KIMI_CODE_REGION_MARKER=off ignores the marker => default mainland-cn => FAIL vs kimi.ai" "$(verdict "$T/q2" K3)" FAIL
mk "$T/q3" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/q3" KIMI_CODE_OAUTH_HOST= KIMI_OAUTH_HOST=https://auth.kimi.com >/dev/null
exp "Q3 empty KIMI_CODE_OAUTH_HOST (A ?? B keeps '') falls to config global => PASS" "$(verdict "$T/q3" K3)" PASS
mk "$T/r3m3" global api.kimi.ai "$FUT" https://auth.kimi.ai; python3 - "$T/r3m3/home/.kimi-code/credentials/c.json" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); d["refresh_token"]="not-a-jwt"; json.dump(d,open(sys.argv[1],"w"))
P
run "$T/r3m3" >/dev/null
exp "R3M3 unreadable refresh JWT => K9 BLIND (never PASS)" "$(verdict "$T/r3m3" K9)" BLIND
exp "exit precedence: FAIL (K7) beats BLIND (K9) => rc 1" "$(run "$T/r3m3")" 1
mk "$T/x3" global api.kimi.ai "$FUT" https://auth.kimi.ai; python3 - "$T/x3/home/.kimi-code/credentials/c.json" <<'P'
import json,sys,base64
d=json.load(open(sys.argv[1])); d["refresh_token"]="x."+base64.urlsafe_b64encode(b"[1]").decode().rstrip("=")+".y"; json.dump(d,open(sys.argv[1],"w"))
P
run "$T/x3" >/dev/null
exp "X3 refresh payload is a JSON list => K9 BLIND, evidence written" "$(verdict "$T/x3" K9)" BLIND
mk "$T/x1" global api.kimi.ai "$FUT" https://auth.kimi.ai; python3 - "$T/x1/home/.kimi-code/credentials/c.json" <<'P'
import json,sys
d=json.load(open(sys.argv[1])); d["expires_at"]=10**20; json.dump(d,open(sys.argv[1],"w"))
P
run "$T/x1" >/dev/null
exp "X1 expires_at 1e20 => K9 BLIND (no crash), evidence written" "$(verdict "$T/x1" K9)" BLIND
mk "$T/k9two" global api.kimi.ai "$FUT" https://auth.kimi.ai; cp "$T/k9two/home/.kimi-code/credentials/c.json" "$T/k9two/home/.kimi-code/credentials/d.json"; run "$T/k9two" >/dev/null
exp "own_cred: two credential files => K9 BLIND (kimi's choice not modelled)" "$(verdict "$T/k9two" K9)" BLIND
for kind in servers mcp_servers top; do
  mk "$T/hj$kind" global api.kimi.ai "$FUT" https://auth.kimi.ai
  case $kind in servers) j='{"servers":{"jev":{}}}';; mcp_servers) j='{"mcp_servers":{"jev":{}}}';; top) j='{"jev":{"command":"x"}}';; esac
  echo "$j" >"$T/hj$kind/home/.kimi-code/mcp.json"; run "$T/hj$kind" >/dev/null
  exp "R3M10 mcp.json key '$kind' is NOT read by kimi (only mcpServers) => K7 not PROVISIONAL" "$(verdict "$T/hj$kind" K7)" FAIL
done
mk "$T/x2" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/x2" FAKE_ACP=ailist >/dev/null
exp "X2 ACP agentInfo is a list => K8 FAIL (no crash)" "$(verdict "$T/x2" K8)" FAIL
mk "$T/id2" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/id2" FAKE_ACP=id2 >/dev/null
exp "R3M6 ACP reply with id 2 => K8 FAIL" "$(verdict "$T/id2" K8)" FAIL
# ---- K10
mk "$T/k10" global api.kimi.ai "$FUT" https://auth.kimi.ai; mkdir -p "$T/k10/home/.kimi-code-kimi1"; cred "$T/k10/home/.kimi-code-kimi1" userB "$PST" ok; run "$T/k10" >/dev/null
exp "K10 SKIP" "$(verdict "$T/k10" K10)" SKIP
case "$(reason "$T/k10" K10)" in *different*user*expired*"refresh exp"*) ok "I5 reason: different user + expired + refresh exp";; *) bad "I5 reason: $(reason "$T/k10" K10)";; esac
mk "$T/k10b" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k10b" >/dev/null
case "$(reason "$T/k10b" K10)" in *no_second*) ok "K10 no sibling";; *) bad "K10b";; esac
# ---- K6 / K7
mk "$T/k6" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/jev-gate/other/' "$T/k6/home/.kimi-code/config.toml"; run "$T/k6" >/dev/null
exp "MF K6 hooks without gate => FAIL" "$(verdict "$T/k6" K6)" FAIL
mk "$T/k6b" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/bash jev-gate.sh/bash other.sh/' "$T/k6b/home/.kimi-code/config.toml"; echo '# jev-gate in a comment only' >>"$T/k6b/home/.kimi-code/config.toml"; run "$T/k6b" >/dev/null
exp "K6 gate string outside hooks command => FAIL" "$(verdict "$T/k6b" K6)" FAIL
mk "$T/k6c" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i '/\[\[hooks\]\]/,/^command/d' "$T/k6c/home/.kimi-code/config.toml"; run "$T/k6c" >/dev/null
exp "K6 no hook => FAIL" "$(verdict "$T/k6c" K6)" FAIL
mk "$T/k7a" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i '/mcp_servers/,$d' "$T/k7a/home/.kimi-code/config.toml"; echo '{"mcpServers":{"jev":{"command":"python3"}}}' >"$T/k7a/home/.kimi-code/mcp.json"; run "$T/k7a" FAKE_DOCTOR=$OKD >/dev/null
exp "K7 jev in KH/mcp.json => PROVISIONAL" "$(verdict "$T/k7a" K7)" PROVISIONAL
exp "K7 KH/mcp.json is loaded from scratch cwd" "$(fld "$T/k7a" K7 "c['evidence']['locations'][0]['loaded_from_harness_scratch_cwd']")" True
mk "$T/k7b" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i '/mcp_servers/,$d' "$T/k7b/home/.kimi-code/config.toml"; mkdir -p "$T/k7b/proj/.kimi-code"; echo '{"mcpServers":{"jev":{}}}' >"$T/k7b/proj/.kimi-code/mcp.json"; run "$T/k7b" FAKE_DOCTOR=$OKD >/dev/null
exp "m6 project-level mcp.json => PROVISIONAL" "$(verdict "$T/k7b" K7)" PROVISIONAL
exp "m6 ... flagged NOT loaded from scratch cwd" "$(fld "$T/k7b" K7 "c['evidence']['locations'][0]['loaded_from_harness_scratch_cwd']")" False
mk "$T/k7c" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k7c" FAKE_DOCTOR=otherkey >/dev/null
exp "m2 other ignored key + mcp_servers mentioned => not IGNORED" "$(reason "$T/k7c" K7 | grep -c 'IGNORED')" 0
mk "$T/k7d" global api.kimi.ai "$FUT" https://auth.kimi.ai; sed -i 's/^\[mcp_servers.jev\]/# [mcp_servers.jev]/' "$T/k7d/home/.kimi-code/config.toml"; run "$T/k7d" FAKE_DOCTOR=$OKD >/dev/null
exp "n1 commented-out mcp_servers.jev => not registered FAIL" "$(verdict "$T/k7d" K7)" FAIL
# ---- K1/K8 mutants
mk "$T/k1" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k1" FAKE_DOCTOR=noneedle >/dev/null
exp "MD K1 needle absent => BLIND" "$(verdict "$T/k1" K1)" BLIND
mk "$T/nd" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/nd" FAKE_DOCTOR=alt >/dev/null
exp "MB nondeterministic K1 => FAIL" "$(verdict "$T/nd" K1)" FAIL
exp "MB reason names non-determinism" "$(reason "$T/nd" K1 | grep -c 'non-deterministic')" 1
mk "$T/nd2" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/nd2" FAKE_DOCTOR=alt2 >/dev/null
exp "N2 first iteration PASS then FAIL => verdict forced FAIL" "$(verdict "$T/nd2" K1)" FAIL
mk "$T/k8" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k8" FAKE_ACP=err >/dev/null
exp "ME K8 error reply => FAIL" "$(verdict "$T/k8" K8)" FAIL
mk "$T/k8t" global api.kimi.ai "$FUT" https://auth.kimi.ai; run "$T/k8t" FAKE_ACP=thin >/dev/null
exp "K8 thin result (no agentInfo) => FAIL" "$(verdict "$T/k8t" K8)" FAIL
# ---- K4 (budget 1, real shapes)
k4(){ mk "$T/$1" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/$1" FAKE_DOCTOR=$OKD "FAKE_P=$2" >"$T/$1.rc"; }
k4 p1 ok
exp "K4 success + identity => PASS" "$(verdict "$T/p1" K4)" PASS
exp "§289(D) model id" "$(fld "$T/p1" K4 "c['evidence']['wire']['model']")" kimi-code/fake-model
exp "§289(D) request id" "$(fld "$T/p1" K4 "c['evidence']['wire']['request_id']")" req_fake_123
exp "§289(D) usage" "$(fld "$T/p1" K4 "c['evidence']['wire']['usage']['output']")" 2
exp "§289(D) endpoint+binary hash" "$(fld "$T/p1" K4 "c['evidence']['endpoint']+'|'+c['evidence']['kimi_bin_sha256'][:8]")" "https://api.kimi.ai/coding/v1|$(sha256sum "$T/p1/kimi" | cut -c1-8)"
exp "m3 exit 0 impossible while K10 SKIP; K4 PASS run => exit 5" "$(cat "$T/p1.rc")" 5
k4 p6 nowire; exp "P6/R2-I5 assistant OK without wire identity => PROVISIONAL" "$(verdict "$T/p6" K4)" PROVISIONAL
k4 sec oksecret
exp "MA raw sk- token redacted" "$(grep -rc 'sk-RAWTOKEN' "$T/sec/ev" | awk -F: '{s+=$2} END{print s}')" 0
exp "N6 HOME path redacted from evidence" "$(grep -rc "$T/sec/home" "$T/sec/ev" | awk -F: '{s+=$2} END{print s}')" 0
exp "N1 kimi cwd is the empty scratch dir (basename)" "$(sort -u "$T/p1/obs.cwd" | sed 's#.*/##' | cut -c1-16 | sort -u)" "kimi_matrix_cwd_"
exp "N1 scratch cwd empty at call time" "$(sort -u "$T/p1/obs.cwdinfo" | head -1 | cut -d' ' -f1)" "ENTRIES=0"
exp "n6 scratch cwd not inside a git work tree" "$(sort -u "$T/p1/obs.cwdinfo" | grep -c 'GIT=true')" 0
grep -q 'NOAU=1' "$T/p1/obs.env" && ! grep -q 'NOAU=$' "$T/p1/obs.env" && ok "I7 KIMI_CODE_NO_AUTO_UPDATE=1 on every call" || bad "I7 NOAU"
# n6: scratch inside a git work tree => BLIND
mkdir -p "$T/gitroot"; git -C "$T/gitroot" init -q; mk "$T/n6" global api.kimi.ai "$FUT" https://auth.kimi.ai
( export TMPDIR="$T/gitroot"; KM_CALL_BUDGET=1 run "$T/n6" FAKE_DOCTOR=$OKD >/dev/null ); exp "n6 scratch inside git work tree => K4 BLIND" "$(verdict "$T/n6" K4)" BLIND
k4 p2 okquota; exp "I6 success + stderr 'weekly quota' => PASS" "$(verdict "$T/p2" K4)" PASS
k4 p3w okwarn; exp "I6 success + stderr 'message:' quota warning => PASS (success first)" "$(verdict "$T/p3w" K4)" PASS
k4 p3 ok429; exp "I6 success + stderr '429 cached' => PASS" "$(verdict "$T/p3" K4)" PASS
k4 q1 quota429; exp "R2-I1 real quota shape (wire APIProviderQuotaExhaustedError/429, stderr) => BLOCKED_QUOTA" "$(verdict "$T/q1" K4)" BLOCKED_QUOTA
exp "R2-I1 K5 derived BLOCKED_QUOTA" "$(verdict "$T/q1" K5)" BLOCKED_QUOTA
exp "m3 exit 4 for BLOCKED_QUOTA" "$(cat "$T/q1.rc")" 4
k4 q2 quota429other; exp "N5 429 non-retryable, other error name => BLOCKED_QUOTA (status branch)" "$(verdict "$T/q2" K4)" BLOCKED_QUOTA
k4 q3 quota403; exp "real 403 'usage limit' provider.auth_error => BLOCKED_QUOTA" "$(verdict "$T/q3" K4)" BLOCKED_QUOTA
k4 q4 retry429; exp "retryable 429 is not a quota block => FAIL" "$(verdict "$T/q4" K4)" FAIL
k4 q5 stderronly; exp "stderr-only 'usage limit' (no wire) => BLOCKED_QUOTA" "$(verdict "$T/q5" K4)" BLOCKED_QUOTA
k4 q6 strayok; exp "stray OK text => FAIL" "$(verdict "$T/q6" K4)" FAIL
k4 q7 okrc1; exp "N8 assistant OK with rc 1 => not PASS" "$(verdict "$T/q7" K4)" FAIL
k4 q8 nondict; exp "P7/m2 non-dict JSON stdout line => BLIND, no crash" "$(verdict "$T/q8" K4)" BLIND
k4 q9 auth403; exp "R3M8 real auth 403 'token expired' (no usage limit) => FAIL, NOT BLOCKED_QUOTA" "$(verdict "$T/q9" K4)" FAIL
k4 q10 detlist; exp "X4 wire error.details is a list => no crash (FAIL)" "$(verdict "$T/q10" K4)" FAIL
k4 c1 okconc; exp "R3-I1/Q5 concurrent wm_* session is not taken for our call => PASS with OUR model" "$(fld "$T/c1" K4 "c['verdict']+'|'+c['evidence']['wire']['model']+'|'+c['evidence']['session_id']")" "PASS|kimi-code/fake-model|session_fake1"
k4 c2 okmulti; exp "R3-I1 two new sessions for our cwd slug => BLIND (ambiguous)" "$(verdict "$T/c2" K4)" BLIND
mk "$T/c3" global api.kimi.ai "$FUT" https://auth.kimi.ai; KM_CALL_BUDGET=1 run "$T/c3" FAKE_DOCTOR=$OKD FAKE_ACP=sess FAKE_P=ok >/dev/null
exp "R3M2 a wire created before the call (by acp) is excluded by the before/after diff" "$(fld "$T/c3" K4 "c['verdict']+'|'+c['evidence']['wire']['model']")" "PASS|kimi-code/fake-model"
k4 c4 noreq; exp "R3M1 wire without requestId => PROVISIONAL, not PASS" "$(verdict "$T/c4" K4)" PROVISIONAL
k4 c5 nomodel; exp "wire without model => PROVISIONAL, not PASS" "$(verdict "$T/c5" K4)" PROVISIONAL
exp "real-shape stderr (no wire) 'failed to run prompt: provider.api_error: ...usage limit' => BLOCKED_QUOTA" "$(verdict "$T/q5" K4)" BLOCKED_QUOTA
mk "$T/p6b" global api.kimi.ai "$FUT" https://auth.kimi.ai; rc=$(KM_CALL_BUDGET=abc run "$T/p6b" FAKE_DOCTOR=$OKD)
exp "m3 non-integer budget => exit 2" "$rc" 2
exp "non-integer budget K4 BLIND" "$(verdict "$T/p6b" K4)" BLIND
# ---- m1 harness_commit reflects the dirty file that ran
G="$T/gr"; mkdir -p "$G/scripts/testing"; cp "$H" "$G/scripts/testing/"; git -C "$G" init -q; git -C "$G" add -A; git -C "$G" -c user.email=a@b -c user.name=t commit -qm x
echo "# edit" >>"$G/scripts/testing/kimi_live_matrix.py"
mk "$T/m1" global api.kimi.ai "$FUT" https://auth.kimi.ai; H0="$H"; H="$G/scripts/testing/kimi_live_matrix.py"; run "$T/m1" FAKE_DOCTOR=$OKD >/dev/null; H="$H0"
case "$(python3 -c "import json;print(json.load(open('$T/m1/ev/summary.json'))['harness_commit'])")" in *-dirty) ok "m1 harness_commit marks dirty file";; *) bad "m1";; esac
# ---- provisional K4 from wire (no model call)
OLD="$T/old_K4.json"; echo '{"verdict":"PASS","evidence":{"captured":"{\"role\":\"assistant\",\"content\":\"OK\"}"}}' >"$OLD"
mk "$T/pv" global api.kimi.ai "$FUT" https://auth.kimi.ai; mkdir -p "$T/pv/home/.kimi-code/sessions/wd_x/session_fake1/agents/main"
printf '%s\n' '{"type":"usage.record","model":"kimi-code/fake-model","usage":{"output":2}}' '{"type":"turn.ended","requestId":"req_fake_123","reason":"completed"}' >"$T/pv/home/.kimi-code/sessions/wd_x/session_fake1/agents/main/wire.jsonl"
( export HOME="$T/pv/home" KM_KIMI_BIN="$T/pv/kimi" KM_KIMI_HOME="$T/pv/home/.kimi-code"; python3 "$H" --provisional-k4 "$OLD" session_fake1 >"$T/pv.json" 2>&1 )
python3 -c "import json;d=json.load(open('$T/pv.json'));e=d['evidence'];assert d['verdict']=='PROVISIONAL' and e['wire']['request_id']=='req_fake_123' and e['model_calls_by_this_command'] == 0 and 'unintended_model_calls_earlier_in_round_3' in e and e['source']['sha256'] and 'kimi_bin_sha256_at_relabel_time' in e and 'tracked item: none found' in e['verification_job']" && ok "m5 provisional K4: wire fields, source pointer, owed job, no call" || bad "provisional K4"
exp "R3-C2 TRAP: the trap kimi was never invoked in the whole suite (0 -p calls, 0 calls)" "$(wc -l <"$TRAP_LOG")" 0
exp "R3-C2 real repo docs/qa/kimi_live unchanged by the suite" "$(ls "$REPO/docs/qa/kimi_live" 2>/dev/null | wc -l)" "$QA0"
echo "TRAP_LOG_LINES=$(wc -l <"$TRAP_LOG") REPO_DOCS_QA_DIRS_BEFORE=$QA0 AFTER=$(ls "$REPO/docs/qa/kimi_live" 2>/dev/null | wc -l)"
echo "TOTAL pass=$PASS fail=$FAIL"; [ "$FAIL" -eq 0 ]

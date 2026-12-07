#!/usr/bin/env bash
# Gate-logic tests + paired mutations for scripts/testing/kimi_live_matrix.py (§11.4.289(C)(2)).
# Fixtures feed the harness's CHECK LOGIC (fixture homes, fake kimi binary); they are NOT evidence
# that real Kimi works. Real evidence = the harness run against the real ~/.kimi-code.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
H="$HERE/../kimi_live_matrix.py"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); echo "  ok   $1"; }
bad(){ FAIL=$((FAIL+1)); echo "  FAIL $1"; }
# mk <dir> <region> <base_host> <expires_ms>
mk(){ d="$1"; mkdir -p "$d/h"; printf '%s' "$2" >"$d/h/region"
  cat >"$d/h/config.toml" <<C
default_model = "kimi-code/k3"
[providers."managed:kimi-code"]
type = "kimi"
base_url = "https://$3/coding/v1"
[[hooks]]
event = "PreToolUse"
command = "bash jev-gate.sh"
[mcp_servers.jev]
command = "python3"
C
  echo "{\"kimi-coding\":{\"access\":\"x\",\"expires\":$4}}" >"$d/auth.json"
  cat >"$d/kimi" <<'K'
#!/usr/bin/env bash
case "$1" in
 --version) echo 9.9.9;;
 doctor) echo "OK config.toml"; echo "  Unknown top-level key ignored by the v2 engine: mcp_servers.";;
 provider) echo "managed:kimi-code  type=kimi  models=6";;
 acp) echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1}}';;
esac
K
  chmod +x "$d/kimi"; }
run(){ d="$1"; shift; KM_KIMI_BIN="$d/kimi" KM_KIMI_HOME="$d/h" KM_PI_AUTH="$d/auth.json" KM_EVID_DIR="$d/ev" KM_CALL_BUDGET=0 python3 "$H" "$@" >"$d/out" 2>&1; echo $?; }
verdict(){ python3 -c "import json,sys;print(json.load(open('$1/ev/summary.json'))['checks']['$2']['verdict'])" 2>/dev/null; }
FUT=$(( ($(date +%s)+86400)*1000 )); PST=$(( ($(date +%s)-86400)*1000 ))

[ -f "$H" ] || { echo "RED: harness missing"; exit 1; }
mk "$T/good" global api.kimi.ai "$FUT"; run "$T/good" >/dev/null
[ "$(verdict "$T/good" K3)" = PASS ] && ok "K3 consistent region PASS" || bad "K3 consistent"
[ "$(verdict "$T/good" K9)" = PASS ] && ok "K9 unexpired PASS" || bad "K9 unexpired"
[ "$(verdict "$T/good" K8)" = PASS ] && ok "K8 acp initialize PASS" || bad "K8"
[ "$(verdict "$T/good" K4)" = SKIP ] && ok "K4 budget 0 -> SKIP, never PASS" || bad "K4 budget"
[ "$(verdict "$T/good" K7)" = FAIL ] && ok "K7 mcp in ignored key -> FAIL" || bad "K7"
[ -s "$T/good/ev/summary.json.sha256" ] && ok "sha256 written" || bad "sha256"
# mutation 1: region mismatch must FAIL K3
mk "$T/m1" mainland-cn api.kimi.ai "$FUT"; run "$T/m1" >/dev/null
[ "$(verdict "$T/m1" K3)" = FAIL ] && ok "MUT region mismatch -> K3 FAIL" || bad "MUT1"
# mutation 2: expired token must FAIL K9
mk "$T/m2" global api.kimi.ai "$PST"; run "$T/m2" >/dev/null
[ "$(verdict "$T/m2" K9)" = FAIL ] && ok "MUT expired -> K9 FAIL" || bad "MUT2"
# mutation 3: unknown region value -> BLIND not PASS
mk "$T/m3" weird api.kimi.ai "$FUT"; run "$T/m3" >/dev/null
[ "$(verdict "$T/m3" K3)" = BLIND ] && ok "MUT unknown region -> K3 BLIND" || bad "MUT3"
# mutation 4: no hooks -> K6 FAIL
mk "$T/m4" global api.kimi.ai "$FUT"; sed -i '/\[\[hooks\]\]/,/^command/d' "$T/m4/h/config.toml"; run "$T/m4" >/dev/null
[ "$(verdict "$T/m4" K6)" = FAIL ] && ok "MUT no hook -> K6 FAIL" || bad "MUT4"
# mutation 5: quota-blocked model call must be BLOCKED_QUOTA (fake kimi emits 429)
mk "$T/m5" global api.kimi.ai "$FUT"
cat >"$T/m5/kimi" <<'K'
#!/usr/bin/env bash
case "$1" in -p) echo '{"type":"error","error":{"type":"exceeded_current_quota_error","status":429,"auth":"Bearer sk-LEAKME123456789012345"}}'; exit 1;; --version) echo 9;; doctor) echo "OK config.toml";; provider) echo managed:kimi-code;; acp) echo '{"jsonrpc":"2.0","id":1,"result":{}}';; esac
K
KM_KIMI_BIN="$T/m5/kimi" KM_KIMI_HOME="$T/m5/h" KM_PI_AUTH="$T/m5/auth.json" KM_EVID_DIR="$T/m5/ev" KM_CALL_BUDGET=1 python3 "$H" >"$T/m5/out" 2>&1
[ "$(verdict "$T/m5" K4)" = BLOCKED_QUOTA ] && ok "429 -> K4 BLOCKED_QUOTA (not PASS)" || bad "MUT5 quota"
# mutation 6: token never leaks into evidence
grep -rq 'sk-LEAKME' "$T/m5/ev" && bad "token leak" || ok "no token in evidence"
# mutation 7: 'OK' only inside non-assistant text must NOT be PASS; real assistant OK must be PASS
mk "$T/m7" global api.kimi.ai "$FUT"
printf '#!/usr/bin/env bash\ncase "$1" in -p) echo "{\\"role\\":\\"meta\\",\\"content\\":\\"all OK here\\"}"; exit 0;; --version) echo 9;; doctor) echo "OK config.toml";; provider) echo managed:kimi-code;; acp) echo "{}";; esac\n' >"$T/m7/kimi"
KM_KIMI_BIN="$T/m7/kimi" KM_KIMI_HOME="$T/m7/h" KM_PI_AUTH="$T/m7/auth.json" KM_EVID_DIR="$T/m7/ev" KM_CALL_BUDGET=1 python3 "$H" >/dev/null 2>&1
[ "$(verdict "$T/m7" K4)" = FAIL ] && ok "MUT stray OK text -> K4 FAIL not PASS" || bad "MUT7 ($(verdict "$T/m7" K4))"
mk "$T/m8" global api.kimi.ai "$FUT"
printf '#!/usr/bin/env bash\ncase "$1" in -p) echo "{\\"role\\":\\"assistant\\",\\"content\\":\\"OK\\"}"; exit 0;; --version) echo 9;; doctor) echo "OK config.toml";; provider) echo managed:kimi-code;; acp) echo "{}";; esac\n' >"$T/m8/kimi"
KM_KIMI_BIN="$T/m8/kimi" KM_KIMI_HOME="$T/m8/h" KM_PI_AUTH="$T/m8/auth.json" KM_EVID_DIR="$T/m8/ev" KM_CALL_BUDGET=1 python3 "$H" >/dev/null 2>&1
[ "$(verdict "$T/m8" K4)" = PASS ] && ok "assistant OK -> K4 PASS" || bad "m8 ($(verdict "$T/m8" K4))"
echo "TOTAL pass=$PASS fail=$FAIL"; [ "$FAIL" -eq 0 ]

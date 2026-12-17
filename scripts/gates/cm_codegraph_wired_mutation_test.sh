#!/usr/bin/env bash
# §1.1 paired mutation test for cm_codegraph_wired.sh (§11.4.78/§11.4.80).
# Each case mutates the ASSERTED CONDITION (the registration's resolvability and its
# --no-watch posture) in a temp copy of .mcp.json; the gate is never edited.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$G/cm_codegraph_wired.sh"; ROOT="$(cd "$G/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
pass=0; fail=0
check() { local name="$1" want="$2" file="$3" out rc
    out="$(bash "$GATE" --root "$ROOT" --mcp-file "$file" 2>&1)"; rc=$?
    if [ "$rc" = "$want" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$name" "$rc" "$(printf '%s' "$out" | tail -1)"
    else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s\n%s\n' "$name" "$rc" "$want" "$out"; fi; }
cp "$ROOT/.mcp.json" "$TMP/base.json"
check "live registration (PASS baseline)" 0 "$TMP/base.json"
python3 - "$TMP/base.json" "$TMP/nowatch.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
d["mcpServers"]["codegraph"]["args"]=[a for a in d["mcpServers"]["codegraph"]["args"] if a!="--no-watch"]
json.dump(d,open(sys.argv[2],"w"))
PY
check "serve --mcp without --no-watch -> FAIL" 1 "$TMP/nowatch.json"
python3 - "$TMP/base.json" "$TMP/missing.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
d["mcpServers"]["codegraph"]["args"]=["${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/absent.sh","serve","--mcp","--no-watch"]
json.dump(d,open(sys.argv[2],"w"))
PY
check "wrapper does not resolve -> FAIL" 1 "$TMP/missing.json"
python3 - "$TMP/base.json" "$TMP/noserver.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); d["mcpServers"].pop("codegraph")
json.dump(d,open(sys.argv[2],"w"))
PY
check "server not registered -> FAIL" 1 "$TMP/noserver.json"
printf 'not json\n' > "$TMP/broken.json"
check "unparseable registration -> BLIND" 2 "$TMP/broken.json"
printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]

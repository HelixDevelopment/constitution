#!/usr/bin/env bash
# test_session_usage_mutation.sh — paired mutations for scripts/context/session_usage.py.
# Purpose  : prove test_session_usage.sh can FAIL: each mutant of the tool must make it fail.
# Usage    : bash tests/context/test_session_usage_mutation.sh
# Inputs   : the real tool; the real test (run against a mutated copy via SESSION_USAGE).
# Outputs  : one KILLED/SURVIVED line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_session_usage_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="$ROOT/scripts/context/session_usage.py"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
survived=0; killed=0

apply() { # name old new -> writes $T/<name>.py, fails when old is not found exactly once
  python3 -I - "$TOOL" "$T/$1.py" "$2" "$3" <<'PY'
import sys
src=open(sys.argv[1]).read(); old,new=sys.argv[3],sys.argv[4]
if src.count(old)!=1:
    sys.stderr.write("mutation anchor found %d times\n"%src.count(old)); sys.exit(3)
open(sys.argv[2],"w").write(src.replace(old,new))
PY
}
# control: the unmutated copy must pass, or "killed" would mean nothing
cp "$TOOL" "$T/clean.py"
if SESSION_USAGE="$T/clean.py" nice -n 15 bash "$HERE/test_session_usage.sh" >"$T/clean.out" 2>&1; then
  echo "CONTROL clean copy passes"
else
  echo "CONTROL FAILED: clean copy does not pass"; tail -3 "$T/clean.out"; exit 1
fi
mut() {
  local name="$1"
  if ! apply "$@"; then echo "BROKEN $name (mutation anchor missing)"; survived=$((survived+1)); return; fi
  if SESSION_USAGE="$T/$name.py" nice -n 15 bash "$HERE/test_session_usage.sh" >"$T/$name.out" 2>&1; then
    echo "SURVIVED $name"; survived=$((survived+1))
  else
    echo "KILLED   $name"; killed=$((killed+1))
  fi
}
mut count-cache-read-as-zero '"cache_read": tot["cache_read"],' '"cache_read": 0,'
mut zero-fill-missing-field 'v = usage.get(api)' 'v = usage.get(api, 0)'
mut accept-no-usage 'if not by_id:' 'if False:'
mut double-count-repeated-id 'if not isinstance(mid, str) or not mid:' 'if True:'
mut floor-token-estimate 'return -(-nbytes // 4)' 'return nbytes // 4'
mut absent-reported-as-zero-bytes 'return {"status": "absent", "bytes": None, "est_tokens": None}' 'return {"status": "absent", "bytes": 0, "est_tokens": 0}'
mut drop-controls-from-record '        "controls": controls,
' ''
mut ignore-imports 'imp = find_imports(root, [paths[k] for k in present if items[k]["cls"] == "carrier"], seen_real)' 'imp = {}'
mut accept-duplicate-probe-id 'elif pid in ids:' 'elif False:'
mut ignore-freeze-mismatch 'if frozen != h:' 'if False:'
mut allow-model-statement-oracle 'o.get("source") not in ORACLES or' 'o.get("source") not in ORACLES + ("model_statement",) or'
mut compare-ignores-arm-mismatch 'if b.get(k) != c.get(k):' 'if False:'
mut compare-drops-separate-fields 'fields[k] = {"before": x, "after": y, "delta": y - x,' 'fields[k] = {"before": x, "after": y, "delta": 0,'
echo "RESULT killed=$killed survived=$survived"
[ "$survived" -eq 0 ]

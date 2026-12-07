#!/usr/bin/env bash
# Paired mutation checks for pi_live_matrix.py (gate-logic test, §11.4.289(C)(2)).
# The wrapper below is a GATE-LOGIC double (never cited as evidence of pi behaviour):
# it forwards to the real pi except for one deliberately corrupted answer, and the
# harness MUST then report the matching test as FAIL/BLIND. Each mutant must flip its verdict.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRV="$HERE/pi_live_matrix.py"
REAL_PI="$(command -v pi)" || { echo "SKIP(hardware_not_present): no pi CLI"; exit 0; }
W="$(mktemp -d)"; : "${W:?}"
trap 'rm -rf -- "${W:?}"' EXIT
fail=0
verdict_of() { python3 -I - "$1" "$2" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); print(next(t["verdict"] for t in d["tests"] if t["id"]==sys.argv[2]))
PY
}
run() { # name test mutation-script expected
  local name="$1" tid="$2" body="$3" want="$4"
  cat >"$W/pi_$name" <<EOS
#!/usr/bin/env bash
$body
exec "$REAL_PI" "\$@"
EOS
  chmod +x "$W/pi_$name"
  PI_MATRIX_PI_BIN="$W/pi_$name" python3 -I "$DRV" --only "$tid" --out "$W/o_$name" --iterations 1 >/dev/null 2>&1
  local got; got="$(verdict_of "$W/o_$name/summary.json" "$tid" 2>/dev/null || echo NOFILE)"
  if [ "$got" = "$want" ]; then echo "PASS mutant $name -> $tid=$got"; else echo "FAIL mutant $name -> $tid=$got (want $want)"; fail=1; fi
}
# baseline (unmutated) must PASS P01
PI_MATRIX_PI_BIN="$REAL_PI" python3 -I "$DRV" --only P01 --out "$W/base" --iterations 1 >/dev/null 2>&1
b="$(verdict_of "$W/base/summary.json" P01 2>/dev/null || echo NOFILE)"
[ "$b" = PASS ] && echo "PASS baseline P01=PASS" || { echo "FAIL baseline P01=$b"; fail=1; }
run badver P01 '[ "${1:-}" = "--version" ] && { echo 9.9.9; exit 0; }' FAIL
run silentver P01 '[ "${1:-}" = "--version" ] && exit 0' BLIND
run nolist P02 '[ "${1:-}" = "list" ] && { printf "User packages:\n  npm:pi-lmstudio\n    /x\n"; exit 0; }' FAIL
run blindlist P02 '[ "${1:-}" = "list" ] && exit 0' BLIND
run skillwarn P04 '[ "${1:-}" = "--list-models" ] && { echo "Warning: skill name collision foo" >&2; }' FAIL
run badauth P03 '[ "${1:-}" = "auth" ] && { echo "garbage"; exit 0; }' FAIL
exit $fail

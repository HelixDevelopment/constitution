#!/usr/bin/env bash
# tests/context/test_carrier_generate_mutation.sh — paired §1.1 mutations for scripts/context/carrier_generate.py.
#
# Purpose : prove tests/context/test_carrier_generate.sh is load-bearing: first the real tool passes it (control),
#           then each planted defect in a COPY of the tool must make it FAIL. A mutation that still passes is a
#           failure of this test. A missing tool must also fail it (the RED of the test-first order).
# Usage   : bash tests/context/test_carrier_generate_mutation.sh
# Exit    : 0 every mutation killed | 1 a mutation survived or the control failed | 2 setup failed
# Side-effects: scratch copies under ${TMPDIR:-/tmp}, removed on exit. Never touches the checkout.
# Deps    : bash, python3, sed.
# Cross-refs: tests/context/test_carrier_generate.sh, docs/scripts/carrier_generate.md.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$HERE/../.." && pwd)"
SRC="$REAL/scripts/context/carrier_generate.py"
W="$(mktemp -d "${TMPDIR:-/tmp}/cgmut.XXXXXX")" || exit 2
trap 'rm -rf "${W:?}"' EXIT
fails=0; n=0
runtest() { CG="$1" bash "$HERE/test_carrier_generate.sh" >"$W/out.txt" 2>&1; }
runtest "$SRC" || { echo "FAIL control: the real tool does not pass the test"; tail -5 "$W/out.txt"; exit 1; }
echo "ok   control: the real tool passes the test"
runtest "$W/does-not-exist.py" && { echo "FAIL RED: a missing tool passed the test"; exit 1; }
echo "ok   RED: a missing tool fails the test"
mut() { # mut NAME PATTERN REPLACEMENT : replace the first PATTERN (python str.replace, once) and require a failing test
  local name="$1" pat="$2" rep="$3"
  n=$((n+1))
  python3 - "$SRC" "$W/m.py" "$pat" "$rep" <<'PY'
import sys
s=open(sys.argv[1]).read()
if sys.argv[3] not in s:
    sys.exit(3)
open(sys.argv[2],"w").write(s.replace(sys.argv[3],sys.argv[4],1))
PY
  [ $? -eq 0 ] || { echo "FAIL $name: the pattern is not in the tool (stale mutation)"; fails=$((fails+1)); return; }
  if runtest "$W/m.py"; then echo "FAIL $name: SURVIVED (the test passed with the defect)"; fails=$((fails+1)); else echo "ok   $name: killed"; fi
}
mut M1-no-rollback            'restore(root, n, snaps[n])' 'pass'
mut M2-declaration-not-updated 'put_file(cfg, render_forms(forms_lines, new_forms), 0o644)' 'pass'
mut M3-timestamp-in-thin-text 'return body.encode("utf-8")' 'import time; return (body + str(time.time())).encode("utf-8")'
mut M4-lockstep-removed       'sorted(names) != sorted(CARRIERS)' 'False'
mut M5-limit-ignored          'if len(thin) > lim:' 'if False:'
mut M6-full-text-not-kept     'put_file(fp, spec["full"], mode)' 'pass'
mut M7-post-check-removed     'if post.returncode != 0:' 'if False:'
mut M8-layer-check-skipped    'if form != "full" and not skip_layer:' 'if False:'
mut M9-partly-full-allowed    'if 0 < nfull < 4:' 'if False:'
mut M10-link-not-restored     'put_link(fp, "../../" + name)' 'pass'
echo "RESULT: $((n-fails)) of $n mutations killed"
[ "$fails" -eq 0 ]

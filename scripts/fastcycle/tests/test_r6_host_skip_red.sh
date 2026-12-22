#!/usr/bin/env bash
# test_r6_host_skip_red.sh -- regression + paired mutation for r6_host_skip.py (the r6 runner's host-skip classifier).
# Golden-true: a REAL survivor (no skip marker, or a marker that does not excuse) is SURVIVED (runner fails).
# Golden-false: a mutant whose oracle cell printed its own closed-reason SKIP is SKIPPED (runner does not fail).
# Paired mutations of the classifier: each must be caught by a row below. Needs python3 only; no host topology.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/r6_host_skip.py"
W="$(mktemp -d)"; trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok $*"; }
bad() { FAIL=$((FAIL+1)); echo "NOT ok $*"; }

cat > "$W/cases.py" <<'PYEOF'
import sys, importlib.util
spec = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
W = "NOT ok [R8MATRIX] ok x closed-out"
SK = "SKIP [R8MATRIX] ok x closed-out: env reopens fds [reason=topology_unsupported]"
cases = [
 ("caught",            0 + 1, W + " detail\n",                       W, "CAUGHT"),
 ("host-skip",         0,     SK + "\nok other\n",                    W, "SKIPPED"),
 ("host-skip-rc1",     1,     SK + "\n",                              W, "SKIPPED"),
 ("real-survivor",     0,     "ok [R8MATRIX] ok x closed-out\n",      W, "SURVIVED"),
 ("skip-no-reason",    0,     "SKIP [R8MATRIX] ok x closed-out: x\n", W, "SURVIVED"),
 ("skip-open-reason",  0,     "SKIP [R8MATRIX] ok x closed-out [reason=lazy]\n", W, "SURVIVED"),
 ("skip-other-cell",   0,     "SKIP [R8MATRIX] ok x closed-err [reason=topology_unsupported]\n", W, "SURVIVED"),
 ("skip-not-line-start",0,    "x SKIP [R8MATRIX] ok x closed-out [reason=topology_unsupported]\n", W, "SURVIVED"),
 ("fail-line-and-skip",0,     W + "\n" + SK + "\n",                   W, "SURVIVED"),   # oracle failed on rc 0: not excused
 ("no-NOT-ok-want",    0,     SK + "\n",                              "ok [R8MATRIX]", "SURVIVED"),
 ("timeout-rc",        "TIMEOUT", SK + "\n",                          W, "SKIPPED"),
 ("timeout-nomark",    "TIMEOUT", "partial\n",                        W, "SURVIVED"),
]
bads = [n for n, rc, out, want, exp in cases if m.classify(rc, out, want)[0] != exp]
print("BADS=" + ",".join(bads))
PYEOF

run() { python3 -I "$W/cases.py" "$1" 2>&1 | sed -n 's/^BADS=//p'; }

b="$(run "$SRC")"
[ -z "$b" ] && ok "[HS-golden] all 12 golden cases classified as expected" || bad "[HS-golden] misclassified: $b"

mut() { # id, sed-expr, expected-failing-case-substring
  sed "$2" "$SRC" > "$W/m_$1.py"
  if cmp -s "$SRC" "$W/m_$1.py"; then bad "[HS-$1] mutation did not change the source"; return; fi
  local r; r="$(run "$W/m_$1.py")"
  case "$r" in *"$3"*) ok "[HS-$1] mutant caught by case $3";; *) bad "[HS-$1] SURVIVED (BADS='$r', wanted '$3')";; esac
}
mut M1 's/if m and m.group(1) in HOST_REASONS:/if m:/'                      "skip-open-reason"
mut M2 's/if l.startswith("SKIP ") and tag in l:/if l.startswith("SKIP "):/' "skip-other-cell"
mut M3 's/if tag and not hit:/if tag:/'                                      "fail-line-and-skip"
mut M4 's/if l.startswith("SKIP ")/if "SKIP " in l/'                         "skip-not-line-start"
mut M5 's/    return "SURVIVED", None/    return "SKIPPED", None/'           "real-survivor"
mut M6 's/if rc != 0 and hit:/if hit:/'                                      "fail-line-and-skip"

echo "SUMMARY pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]

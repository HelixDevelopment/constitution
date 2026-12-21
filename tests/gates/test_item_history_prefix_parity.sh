#!/usr/bin/env bash
# test_item_history_prefix_parity.sh — the refused-prefix list of the Go engine test (history_effects_prefix_class_test.go,
# `refusedPrefixes`) is the ONE list; the Python mirror correction_prefix_regex (cm_item_history_append_only.sh) must refuse every
# entry and accept the same valid ones (review gm_s5 R11 / PFX-EMPTY: two languages, one grammar, one list).
# Exit 0 PASS, 1 FAIL, 2 BLIND (a list that cannot be read or is empty is never a pass).
set -u
cd "$(dirname "$0")/../.." || exit 2
GO=scripts/workable-items/cmd/workable-items/history_effects_prefix_class_test.go
GATE="${PARITY_GATE:-scripts/gates/cm_item_history_append_only.sh}"
[ -r "$GO" ] && [ -r "$GATE" ] || { echo "BLIND: cannot read $GO or $GATE"; exit 2; }
H="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${H:?}"' EXIT
python3 -I - "$GO" "$GATE" <<'PY'
import re, sys
go, gate = sys.argv[1], sys.argv[2]
t = open(go, encoding="utf-8").read()
m = re.search(r"var refusedPrefixes = \[\]string\{(.*?)\n\}", t, re.S)
if not m: print("BLIND: refusedPrefixes not found"); sys.exit(2)
refused = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))
m2 = re.search(r"for _, p := range \[\]string\{(.*?)\} \{\n\t\tif !validCorrectionPrefix", t, re.S)
if not m2: print("BLIND: valid list not found"); sys.exit(2)
valid = re.findall(r'"((?:[^"\\]|\\.)*)"', m2.group(1))
if len(refused) < 20 or len(valid) < 3: print("BLIND: lists too small", len(refused), len(valid)); sys.exit(2)
g = open(gate, encoding="utf-8").read()
s = g.index("def correction_prefix_regex"); e = g.index("_EFFECTS = None")
ns = {"re": re}; exec(g[s:e], ns)
f = ns["correction_prefix_regex"]
bad = 0
for p in refused:
    try: f(p); print("FAIL: python accepts refused prefix %r" % p); bad += 1
    except ValueError: pass
for p in valid:
    try: f(p)
    except ValueError: print("FAIL: python refuses valid prefix %r" % p); bad += 1
print("parity: %d refused, %d valid, %d mismatches" % (len(refused), len(valid), bad))
sys.exit(1 if bad else 0)
PY

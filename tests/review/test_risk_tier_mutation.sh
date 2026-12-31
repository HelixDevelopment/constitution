#!/usr/bin/env bash
# tests/review/test_risk_tier_mutation.sh -- paired mutants of scripts/review/risk_tier.py and its map: the unmutated
# copies must pass tests/review/test_risk_tier.sh (control); every mutant must make it fail. Mutants live in a scratch copy.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/review/risk_tier.py"
MAP="$ROOT/config/review_risk_tiers.tsv"
SCR_BASE="${RISK_TIER_SCRATCH:-${TMPDIR:-/tmp}/risk_tier_mut}"
mkdir -p "${SCR_BASE:?}"
W="$(mktemp -d "${SCR_BASE:?}/m.XXXXXX")" || exit 2
case "$W" in "${SCR_BASE:?}"/m.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'rm -rf -- "${W:?}"' EXIT
fails=0
run() { RISK_TIER="$1" RISK_TIER_MAP="$2" bash "$HERE/test_risk_tier.sh" >"$W/out.txt" 2>&1; }
cp "$SRC" "$W/control.py"; cp "$MAP" "$W/control.tsv"
if run "$W/control.py" "$W/control.tsv"; then echo "PASS: control (unmutated copies pass)"; else echo "FAIL: control fails"; fails=$((fails+1)); fi
mut() { # name, old text, new text  (tool mutant)
  python3 -I - "$SRC" "$W/m.py" "$2" "$3" <<'PY'
import sys
s = open(sys.argv[1]).read(); old, new = sys.argv[3], sys.argv[4]
if s.count(old) != 1:
    sys.exit("mutation anchor not unique: %r (%d)" % (old, s.count(old)))
open(sys.argv[2], "w").write(s.replace(old, new))
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 (cannot apply)"; fails=$((fails+1)); return; }
  if run "$W/m.py" "$W/control.tsv"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mapmut() { # name, grep -v pattern (map mutant: delete rows)
  grep -v -E -- "$2" "$MAP" > "$W/m.tsv"
  if cmp -s "$MAP" "$W/m.tsv"; then echo "FAIL: $1 (no row removed)"; fails=$((fails+1)); return; fi
  if run "$W/control.py" "$W/m.tsv"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mut "unknown path defaults to T0"        't, why = 3, "unknown path"' 't, why = 0, "unknown path"'
mut "diff takes lowest tier not highest" 'if t > best[0]:' 'if best[0] < 0 or t < best[0]:'
mut "path takes first match not highest" 'max(hits, key=lambda h: h[0])' 'hits[0]'
mut "empty diff is not BLIND"            'raise Blind("empty diff")' 'return "T0", "", "empty", 0'
mut "dotdot path accepted"               'if any(seg in ("", "..") for seg in p.split("/")):' 'if any(seg == "" for seg in p.split("/")):'
mut "absolute path accepted"             'or p.startswith("/"):' ':'
mut "malformed map tier accepted"        'f[1] not in TIERS or ' ''
mut "input order leaks (no sort)"        'paths = sorted({norm(p.strip()) for p in paths if p.strip()})' 'paths = list(dict.fromkeys(norm(p.strip()) for p in paths if p.strip()))[::-1] if False else [norm(p.strip()) for p in paths if p.strip()]'
mapmut "Jev scripts row removed (data)"  '^scripts/jev/\*\*'
mapmut "Jev name row removed (data)"     '^\*\*/\*jev\*'
mapmut "gates row removed (data)"        '^\*\*/gates/\*\*'
mapmut "map self-row removed (data)"     '^config/review_risk_tiers\.tsv'
echo "risk_tier mutation suite: fails=$fails"
[ "$fails" -eq 0 ]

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
mut() { # name, old text, new text [, old2, new2]  (tool mutant); RISK_TIER_ONLY=<regex> runs only matching mutants
  [ -z "${RISK_TIER_ONLY:-}" ] || [[ "$1" =~ $RISK_TIER_ONLY ]] || return 0
  python3 -I - "$SRC" "$W/m.py" "$2" "$3" "${4:-}" "${5:-}" <<'PY'
import sys
s = open(sys.argv[1]).read()
for old, new in ((sys.argv[3], sys.argv[4]), (sys.argv[5], sys.argv[6])):
    if not old:
        continue
    if s.count(old) != 1:
        sys.exit("mutation anchor not unique: %r (%d)" % (old, s.count(old)))
    s = s.replace(old, new)
open(sys.argv[2], "w").write(s)
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 (cannot apply)"; fails=$((fails+1)); return; }
  if run "$W/m.py" "$W/control.tsv"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mapmut() { # name, grep -v pattern (map mutant: delete rows)
  [ -z "${RISK_TIER_ONLY:-}" ] || [[ "$1" =~ $RISK_TIER_ONLY ]] || return 0
  grep -v -E -- "$2" "$MAP" > "$W/m.tsv"
  if cmp -s "$MAP" "$W/m.tsv"; then echo "FAIL: $1 (no row removed)"; fails=$((fails+1)); return; fi
  if run "$W/control.py" "$W/m.tsv"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mut "unknown path defaults to T0"        't, why = 3, "unknown path"' 't, why = 0, "unknown path"'
mut "diff takes lowest tier not highest" 'if t > best[0]:' 'if best[0] < 0 or t < best[0]:'
mut "path takes first match not highest" 'max(hits, key=lambda h: h[0])' 'hits[0]'
mut "empty diff is not BLIND"            'raise Blind("empty diff")' 'return "T0", "", "empty", 0'
mut "dotdot path accepted"               'seg in ("", ".", "..")' 'seg in ("", ".")'
mut "backslash path accepted"            'or "\\" in p' ''
mut "malformed map tier accepted"        'f[1] not in TIERS or ' ''
mut "input order leaks (no sort)"        'paths = sorted({norm(p) for p in paths if p != ""})' 'paths = list(dict.fromkeys(norm(p) for p in paths if p != ""))'
mut "git failure not BLIND (git returns empty)" 'raise Blind("git %s failed" % a[0])' 'return ""'
mut "--map-from-git ignored"             'mtext = git("cat-file", "blob", "%s:%s" % (a.map_from_git, MAP_REL))' 'mtext = read_text(os.environ.get("RISK_TIER_MAP"))'
mut "--no-renames dropped"               '"--no-renames", ' ''
mut "--no-relative dropped"              '"--no-relative", ' ''
mut "--ignore-submodules=none dropped"   '"--ignore-submodules=none",' ''
mut "ambient GIT_* env not scrubbed"     'if not k.startswith("GIT_")}' 'if True}'
mut "ambient git config not ignored"     'env["GIT_CONFIG_GLOBAL"] = os.devnull' 'pass'
mut "map with no rules accepted"         'raise Blind("map has no rules")' 'pass'
mut "dot segment accepted"               'seg in ("", ".", "..")' 'seg in ("", "..")'
mut "surrounding whitespace accepted"    'if p != p.strip():' 'if False:'
mut "env map beats explicit --map"       'mpath = a.map
            if mpath is None:
                mpath = os.environ.get("RISK_TIER_MAP")' 'mpath = os.environ.get("RISK_TIER_MAP") or a.map
            if mpath is None:
                mpath = os.environ.get("RISK_TIER_MAP")'
mut "--map with --map-from-git accepted" 'if (a.map is not None) and (a.map_from_git is not None):' 'if False:'
mut "usage error exits 2"                'sys.exit(64)' 'sys.exit(2)'
mut "option-like diff ref accepted"      'if ref == "" or ref.startswith("-") or' 'if ref == "" or'
mut "--diff refs not resolved, no trailing --" 'shas = [resolve_commit(ref) for ref in a.diff]' 'shas = list(a.diff)' 'shas[0], shas[1], "--")' 'shas[0], shas[1])'
mut "--diff refs not verified as commits" 'sha = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").strip()' 'sha = git("rev-parse", "--verify", "--end-of-options", ref).strip()'
mut "empty flag values accepted"         'if getattr(a, name) is not None and getattr(a, name) == "":' 'if False:'
mut "empty --diff refs accepted"         'if a.diff is not None and "" in a.diff:' 'if False:'
mut "several input sources accepted"     'if nsrc != 1:' 'if nsrc < 1:'
mut "no input source accepted"           'if nsrc != 1:' 'if nsrc > 1:'
mut "stray positional accepted"          'if a.src is not None and a.src != "-":' 'if False:'
mut "newline in a path accepted"         ' or "\n" in p' ''
mut "protected rows case-sensitive only" 'if f[1] == "T3" else None' 'if False else None'
mut "non-UTF-8 output crashes"           'sys.stdout.reconfigure(errors="backslashreplace")' 'sys.stdout.reconfigure(errors="strict")'
mut "GIT_CONFIG_NOSYSTEM dropped"        'env["GIT_CONFIG_NOSYSTEM"] = "1"' 'pass'
mut "option-like map ref accepted"       'if a.map_from_git.startswith("-"):' 'if False:'
mut "NUL-separated listing not split"    'sep = "\0"' 'sep = "\n"'
mut "internal error re-raised, not BLIND" 'print("BLIND\tinternal error %s" % e.__class__.__name__)' 'raise'
mut "carriage return inside a path accepted" ' or "\r" in p' ''
mut "case-insensitive matching on every tier" 'if f[1] == "T3" else None' 'if f[1] else None'
mut "undecodable stdin bytes dropped"    'sys.stdin.buffer.read().decode("utf-8", "surrogateescape")' 'sys.stdin.buffer.read().decode("utf-8", "ignore")'
mut "undecodable file bytes dropped"     'raw = read_text(a.paths_file, "surrogateescape")' 'raw = read_text(a.paths_file, "ignore")'
mut "undecodable git bytes dropped"      'return r.stdout.decode("utf-8", "surrogateescape")' 'return r.stdout.decode("utf-8", "ignore")'
mapmut "Jev scripts and directory rows removed (data)" '^(scripts/jev/\*\*|\*\*/\*jev\*/\*\*)'
mapmut "gates row removed (data)"        '^\*\*/gates/\*\*'
mapmut "map self-row removed (data)"     '^config/review_risk_tiers\.tsv'
mapmut "prose-extension row removed (data)" '^docs/\*\*/\*\.md'
mapmut "docs ratchet rows removed (data)" '^docs/(\*\*/\*ratchet|findings/\*_ratchet)'
mapmut "release-evidence row removed (data)" '^docs/qa/release-evidence'
mapmut "workable-items row removed (data)" '^scripts/workable-items'
mapmut "context router rows removed (data)" '^(scripts|config)/context/\*\*'
mapmut "issue_sync rows removed (data)"  '^scripts/issue_sync'
mapmut "credscan row removed (data)"     '^scripts/credscan'
mapmut "setup scripts rows removed (data)" '^scripts/(setup|update|install)'
# every T3 row lowered to T0, one mutant per row, run against the rows-only section of the suite (a row with no unique
# representative is listed in tests/review/fixtures/risk_tier_shadowed_rows.txt and is expected to survive: lowering it changes nothing)
if [ -z "${RISK_TIER_ONLY:-}" ] || [[ "row-lowered" =~ $RISK_TIER_ONLY ]]; then
  mkdir -p "$W/rows"
  python3 -I - "$MAP" "$W/rows" "$HERE/fixtures/risk_tier_shadowed_rows.txt" <<'PY'
import sys
src, outdir, shadow = sys.argv[1:4]
lines = open(src, encoding="utf-8").read().split("\n")
doc = set(l for l in open(shadow, encoding="utf-8").read().split("\n") if l and not l.startswith("#"))
idx = open(outdir + "/index.tsv", "w", encoding="utf-8")
n = 0
for i, l in enumerate(lines):
    f = l.split("\t")
    if len(f) == 3 and not l.startswith("#") and f[1] == "T3":
        n += 1
        m = list(lines); m[i] = "\t".join([f[0], "T0", f[2]])
        open("%s/%d.tsv" % (outdir, n), "w", encoding="utf-8").write("\n".join(m))
        idx.write("%d\t%s\t%s\n" % (n, f[0], "shadowed" if f[0] in doc else "live"))
PY
  killed=0; survived=0; shadowed_ok=0; rowfail=0
  while IFS=$'\t' read -r n glob kind; do
    if RISK_TIER="$W/control.py" RISK_TIER_MAP="$W/rows/$n.tsv" RISK_TIER_SECTION=rows bash "$HERE/test_risk_tier.sh" >"$W/rowout.txt" 2>&1; then
      if [ "$kind" = shadowed ]; then shadowed_ok=$((shadowed_ok+1)); else echo "FAIL: row-lowered mutant survived: $glob"; rowfail=$((rowfail+1)); fi
    else
      if [ "$kind" = shadowed ]; then echo "FAIL: documented-shadowed row was killed (stale document entry): $glob"; rowfail=$((rowfail+1)); else killed=$((killed+1)); fi
    fi
  done < "$W/rows/index.tsv"
  if [ "$rowfail" -eq 0 ]; then echo "PASS: row-lowered mutants: $killed killed, $shadowed_ok documented shadowed rows unaffected"; else fails=$((fails+rowfail)); fi
fi
echo "risk_tier mutation suite: fails=$fails"
[ "$fails" -eq 0 ]

#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
# test_build_layers.sh — behaviour proof for scripts/context/build_layers.py (WP1, context-efficiency plan).
# Purpose  : the L1 index, the per-anchor cards and the extended split must be generated from Constitution.md,
#            reproducible, complete (every anchor has a card and appears literally in one L1 row), byte-exact
#            against canon, inside their budgets, and the check mode must FAIL on each kind of drift.
# Usage    : bash tests/context/test_build_layers.sh        (BUILD=<path> runs another copy of the generator)
# Inputs   : the real Constitution.md and the real generated layers; scratch copies for the failure cases.
# Outputs  : one PASS/FAIL line per check; exit 0 only when every check passes.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_build_layers.md, tests/context/test_build_layers_mutation.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BUILD="${BUILD:-$ROOT/scripts/context/build_layers.py}"
T="$(mktemp -d)"; : "${T:?}"
trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
PASS=0; FAIL=0
ok(){ printf '  PASS  %s\n' "$1"; PASS=$((PASS+1)); }
no(){ printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL+1)); }
chk(){ if [ "$1" = "$2" ]; then ok "$3 (got $1)"; else no "$3 (expected $2, got $1)"; fi; }
bl(){ nice -n 15 python3 -I "$BUILD" "$@"; }
SRC="$ROOT/Constitution.md"; PROG="$ROOT/progressive"; CFG="$ROOT/config/context"
fresh(){ # name -> a scratch out dir holding a full copy of the committed layers
  mkdir -p "$T/$1"; cp -r "$PROG/." "$T/$1/"; }

# T0 the generator exists and the committed layers pass its own check
bl --check >"$T/c0.out" 2>"$T/c0.err"; chk $? 0 "T0 committed layers pass --check"

# T1 canon addressability: the split reaches the five anchors it used to miss
python3 -I - "$PROG/catalog.json" "$PROG/rules_manifest.json" "$PROG" <<'PY' && ok "T1 §11.4.10.A, §11.4.184(I), §11.4.184(J), §1.1, §2.1 are catalog ids with a rule file" || no "T1 a missed anchor is still not addressable"
import json,sys,os
c=json.load(open(sys.argv[1])); m=json.load(open(sys.argv[2]))["rules"]
ids={a["id"] for a in c["anchors"]}
for want in ("§11.4.10.A","§11.4.184(I)","§11.4.184(J)","§1.1","§2.1"):
    assert want in ids, want
    f=os.path.dirname(sys.argv[3])+"/"+m[want]["file"]
    assert os.path.isfile(f), f
PY

# T1b the lettered clause's rule file name has no parentheses
[ -f "$PROG/rules/11.4.184_I.md" ] && [ -f "$PROG/rules/11.4.10.A.md" ] && ok "T1b rules/11.4.184_I.md and rules/11.4.10.A.md exist" || no "T1b lettered rule file names are wrong"

# T2 independent heading count of canon equals the number of anchors (no extra, no missing)
python3 -I - "$SRC" "$PROG/catalog.json" <<'PY' && ok "T2 independent count of canon clause openers == catalog anchors" || no "T2 canon openers and catalog disagree"
import re,sys,json
lines=open(sys.argv[1],encoding="utf-8").read().split("\n")
ids=set()
for l in lines:
    m=re.match(r"^#{2,6} §?(\d+(?:\.\d+)*(?:\.[A-Z])?)\.?(?: |$|—)",l)
    if m and (l.startswith("## §") or l.startswith("### §") or re.match(r"^#{3} \d+\.\d+ ",l) or l.startswith("#### §") or l.startswith("##### §")):
        ids.add("§"+m.group(1)); continue
    m=re.match(r"^\*\*§(\d+(?:\.\d+)*)(\([A-Z]\))? ?(?:—|-)",l)
    if m: ids.add("§"+m.group(1)+(m.group(2) or ""))
cat={a["id"] for a in json.load(open(sys.argv[2]))["anchors"]}
print("canon openers",len(ids),"catalog",len(cat), "missing",sorted(ids-cat)[:5],"extra",sorted(cat-ids)[:5])
assert ids==cat
PY

# T3 every card is a byte-exact substring of canon, has its rule path and a source hash that matches the rule file
python3 -I - "$SRC" "$PROG" <<'PY' && ok "T3 every card text is byte-exact canon text; rule path and hash resolve" || no "T3 a card is not byte-exact canon text or points nowhere"
import json,sys,hashlib,os
src=open(sys.argv[1],"rb").read(); prog=sys.argv[2]
cards=[json.loads(l.rstrip(",")) for l in open(prog+"/cards.json",encoding="utf-8").read().split("\n") if l.startswith('{"id"')]
cat=json.load(open(prog+"/catalog.json"))
assert len(cards)==cat["anchor_count"], (len(cards),cat["anchor_count"])
assert [c["id"] for c in cards]==[a["id"] for a in cat["anchors"]]
for c in cards:
    t=c["text"].encode("utf-8")
    assert t and t in src, c["id"]
    rp=os.path.dirname(prog)+"/"+c["rule"]
    d=open(rp,"rb").read()
    assert t in d, ("not in own rule file",c["id"])
    assert hashlib.sha256(d).hexdigest().startswith(c["sha"]) and len(c["sha"])>=16, c["id"]
PY

# T4 every anchor id appears literally in exactly one L1 row
python3 -I - "$PROG" <<'PY' && ok "T4 every anchor id is a literal token in exactly one L1 group row" || no "T4 an anchor id is missing from L1 or in two rows"
import json,sys,re,collections
prog=sys.argv[1]
ids=[a["id"].lstrip("§") for a in json.load(open(prog+"/catalog.json"))["anchors"]]
rows=collections.defaultdict(list); cur=None
for l in open(prog+"/index.md",encoding="utf-8"):
    l=l.rstrip("\n")
    if l.startswith("## "): cur=l[3:]; continue
    if l.startswith("ids: ") and cur:
        for t in l[5:].split(","): rows[t.strip()].append(cur)
for i in ids:
    assert len(rows[i])==1,(i,rows[i])
assert set(rows)==set(ids), sorted(set(rows)^set(ids))[:5]
PY

# T5 budgets: L1 within 6,144 B; every card within 600 B unless a reason is recorded; none over 2,000 B
python3 -I - "$PROG" <<'PY' && ok "T5 L1 <= 6144 B; cards <= 600 B or long with a reason; none > 2000 B" || no "T5 a budget is breached"
import json,sys,os
prog=sys.argv[1]
assert os.path.getsize(prog+"/index.md")<=6144, os.path.getsize(prog+"/index.md")
for l in open(prog+"/cards.json",encoding="utf-8").read().split("\n"):
    if not l.startswith('{"id"'): continue
    c=json.loads(l.rstrip(",")); n=len(c["text"].encode("utf-8"))
    assert n<=2000,(c["id"],n)
    if n>600: assert c.get("long"),(c["id"],n)
PY

# T6 reproducibility: three --write runs into fresh dirs are byte-identical to the committed layers
for n in 1 2 3; do mkdir -p "$T/w$n"; bl --write --out "$T/w$n" --config "$T/cfg$n" >"$T/w$n.out" 2>&1 || true; done
h(){ (cd "$1" && find . -type f -not -path './rules/*' -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16); }
h1="$(h "$T/w1")"; h2="$(h "$T/w2")"; h3="$(h "$T/w3")"
if [ -n "$h1" ] && [ "$h1" = "$h2" ] && [ "$h2" = "$h3" ]; then ok "T6 three --write runs hash identically ($h1)"; else no "T6 runs differ ($h1 $h2 $h3)"; fi
d6b=0; for f in catalog.json rules_manifest.json index.md cards.json; do cmp -s "$T/w1/$f" "$PROG/$f" || { d6b=1; echo "    differs: $f"; }; done
diff -rq "$T/w1/rules" "$PROG/rules" >/dev/null 2>&1 || { d6b=1; echo "    differs: rules/"; }
if [ "$d6b" = 0 ]; then ok "T6b a fresh write equals the committed generated files"; else no "T6b committed progressive/ differs from a fresh write"; fi

# T7 --check FAILS (exit 1) on each kind of drift in a scratch copy
fresh d1; echo "tampered" >> "$T/d1/index.md"
bl --check --out "$T/d1" >/dev/null 2>&1; chk $? 1 "T7a edited index.md is drift"
fresh d2; python3 -I - "$T/d2/cards.json" <<'PY'
import sys
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); del L[i]
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
bl --check --out "$T/d2" >/dev/null 2>&1; chk $? 1 "T7b a dropped card is drift"
fresh d3; python3 -I - "$T/d3/cards.json" <<'PY'
import sys,json
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); c=json.loads(L[i].rstrip(","))
c["text"]=c["text"].replace(" ","  ",1) if " " in c["text"] else c["text"]+"x"
L[i]=json.dumps(c,sort_keys=True,ensure_ascii=False,separators=(",",":"))+("," if L[i].endswith(",") else "")
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
bl --check --out "$T/d3" >/dev/null 2>&1; chk $? 1 "T7c a one-word change in a card is drift"
fresh d4; python3 -I - "$T/d4/cards.json" <<'PY'
import sys,json
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); c=json.loads(L[i].rstrip(","))
c["sha"]="0"*16
L[i]=json.dumps(c,sort_keys=True,ensure_ascii=False,separators=(",",":"))+("," if L[i].endswith(",") else "")
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
bl --check --out "$T/d4" >/dev/null 2>&1; chk $? 1 "T7d a stale source hash is drift"
fresh d5; python3 -I - "$T/d5/index.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p,encoding="utf-8").read(); s=s.replace(",11.4.1,",",",1); open(p,"w",encoding="utf-8").write(s)
PY
bl --check --out "$T/d5" >/dev/null 2>&1; chk $? 1 "T7e an id dropped from L1 is drift"
fresh d6; rm "$T/d6/rules/11.4.10.A.md"
bl --check --out "$T/d6" >/dev/null 2>&1; chk $? 1 "T7f a missing rule file is drift"

# T7g-j the budget and coverage checks speak for themselves (the message is named, not only the exit code)
mkpatch(){ # dir expr : rewrite the first card of dir/cards.json with python code operating on dict c
  python3 -I - "$1/cards.json" "$2" <<'PY'
import sys,json
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); c=json.loads(L[i].rstrip(","))
exec(sys.argv[2])
L[i]=json.dumps(c,sort_keys=True,ensure_ascii=False,separators=(",",":"))+("," if L[i].endswith(",") else "")
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
}
fresh e1; mkpatch "$T/e1" 'c["text"]=c["text"]+" "+"x"*700; c.pop("long",None)'
bl --check --out "$T/e1" >/dev/null 2>"$T/e1.err"; chk $? 1 "T7g a >600 B card with no reason fails"
grep -q 'with no recorded reason' "$T/e1.err" && ok "T7g names the missing reason" || no "T7g does not name the missing reason"
fresh e2; mkpatch "$T/e2" 'c["text"]=c["text"]+" "+"x"*2100; c["long"]="r"'
bl --check --out "$T/e2" >/dev/null 2>"$T/e2.err"; chk $? 1 "T7h a >2000 B card fails even with a reason"
grep -q 'over 2000 B' "$T/e2.err" && ok "T7h names the 2000 B breach" || no "T7h does not name the 2000 B breach"
fresh e3; python3 -I - "$T/e3/index.md" <<'PY'
import sys
p=sys.argv[1]; open(p,"a",encoding="utf-8").write("pad "*2000+"\n")
PY
bl --check --out "$T/e3" >/dev/null 2>"$T/e3.err"; chk $? 1 "T7i an oversize L1 fails"
grep -q 'L1 is' "$T/e3.err" && ok "T7i names the L1 breach" || no "T7i does not name the L1 breach"
fresh e4; python3 -I - "$T/e4/cards.json" <<'PY'
import sys
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); del L[i]
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
bl --check --out "$T/e4" >/dev/null 2>"$T/e4.err"
grep -q 'no card for' "$T/e4.err" && ok "T7j a missing card is named" || no "T7j a missing card is not named"

# T12 --write removes the rule file of an anchor that no longer exists
mkdir -p "$T/s12/out/rules" "$T/s12/cfg"; cp "$CFG/group_triggers.json" "$T/s12/cfg/"
printf 'stale\n' > "$T/s12/out/rules/9999.md"
bl --write --out "$T/s12/out" --config "$T/s12/cfg" >/dev/null 2>&1
if [ ! -e "$T/s12/out/rules/9999.md" ] && [ -f "$T/s12/out/rules/7.1.md" ]; then ok "T12 a stale rule file is removed, real ones are written"; else no "T12 stale rule file handling wrong"; fi

# T13 trigger data must match the groups in use: an unused group and a missing group both fail the build
mkdir -p "$T/s13/cfg"; cat > "$T/s13/canon.md" <<'MD'
# T
### §11.4.1 — One anchor
You MUST keep this anchor in the testing group or the anti-bluff group, whichever the range says.
MD
python3 -I - "$CFG/group_triggers.json" "$T/s13/cfg/group_triggers.json" <<'PY'
import sys,json
d=json.load(open(sys.argv[1])); json.dump(d,open(sys.argv[2],"w"))
PY
bl --write --source "$T/s13/canon.md" --out "$T/s13/out" --config "$T/s13/cfg" >/dev/null 2>"$T/s13/err"; chk $? 1 "T13 trigger entries for groups no anchor uses fail the build"
grep -q 'no anchor uses' "$T/s13/err" && ok "T13b the unused group is named" || no "T13b the unused group is not named"
python3 -I - "$T/s13/cfg/group_triggers.json" <<'PY'
import sys,json
p=sys.argv[1]; d=json.load(open(p)); d["groups"]={"git-and-data-safety":["git"]}; json.dump(d,open(p,"w"))
PY
bl --write --source "$T/s13/canon.md" --out "$T/s13/out" --config "$T/s13/cfg" >/dev/null 2>"$T/s13/err2"; chk $? 1 "T13c a group with no trigger words fails the build"
grep -q 'without trigger words' "$T/s13/err2" && ok "T13d the group without triggers is named" || no "T13d the group without triggers is not named"

# T8 budget breach is a FAIL even when the files are consistent: a tight limits file
mkdir -p "$T/cfg8"; cp "$CFG/"*.json "$T/cfg8/"
python3 -I - "$T/cfg8/layer_limits.json" <<'PY'
import sys,json
p=sys.argv[1]; d=json.load(open(p)); d["l1_max_bytes"]=1000; json.dump(d,open(p,"w"),indent=1,sort_keys=True)
PY
bl --check --config "$T/cfg8" >/dev/null 2>&1; chk $? 1 "T8 L1 over its limit fails --check"
mkdir -p "$T/cfg8b"; cp "$CFG/"*.json "$T/cfg8b/"
python3 -I - "$T/cfg8b/layer_limits.json" <<'PY'
import sys,json
p=sys.argv[1]; d=json.load(open(p)); d["cards_form_limit_bytes"]=1000; json.dump(d,open(p,"w"),indent=1,sort_keys=True)
PY
bl --check --config "$T/cfg8b" >/dev/null 2>&1; chk $? 1 "T8b cards form over its limit fails --check"

# T8c a limits file that disagrees with the measurement is drift even when it is looser
mkdir -p "$T/cfg8c"; cp "$CFG/"*.json "$T/cfg8c/"
python3 -I - "$T/cfg8c/layer_limits.json" <<'PY'
import sys,json
p=sys.argv[1]; d=json.load(open(p)); d["cards_form_limit_bytes"]=209999; json.dump(d,open(p,"w"),indent=1,sort_keys=True)
PY
bl --check --config "$T/cfg8c" >/dev/null 2>"$T/c8c.err"; chk $? 1 "T8c a hand-loosened limit is refused"
grep -q 'layer_limits.json' "$T/c8c.err" && ok "T8c names the limits file" || no "T8c does not name the limits file"

# T9 an anchor with no group is a build failure, never a silent drop
mkdir -p "$T/s9"; cat > "$T/s9/canon.md" <<'MD'
# T
### §11.4.9999 — Unmapped anchor
You MUST NOT ship an anchor without a group.
MD
bl --write --source "$T/s9/canon.md" --out "$T/s9/out" --config "$T/s9/cfg" >/dev/null 2>"$T/s9/err"; rc=$?
chk "$rc" 1 "T9 anchor with no group exits 1"
grep -q '11.4.9999' "$T/s9/err" && ok "T9b the unmapped id is named" || no "T9b the unmapped id is not named"

# T10 unreadable canon is exit 2, for both modes
bl --check --source "$T/nope.md" >/dev/null 2>&1; chk $? 2 "T10 --check with missing canon exits 2"
bl --write --source "$T/nope.md" --out "$T/o10" --config "$T/c10" >/dev/null 2>&1; chk $? 2 "T10b --write with missing canon exits 2"

# T11 --check prints the measured cards-form size
grep -Eq 'cards form +: [0-9]+ B' "$T/c0.out" && ok "T11 --check prints the measured cards form size" || no "T11 no measured size line"

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

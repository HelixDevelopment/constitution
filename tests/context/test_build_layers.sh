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
    if m: ids.add("§"+m.group(1)+(m.group(2) or "")); continue
    m=re.match(r"^## (\d+)\. \S",l)
    if m: ids.add("§"+m.group(1)); continue
    m=re.match(r"^## Appendix ([A-Z]) ?(?:—|-) \S",l)
    if m: ids.add("§Appendix."+m.group(1))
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
    rp=os.path.dirname(prog)+"/"+c["rule"]
    d=open(rp,"rb").read()
    spans=c["text"].split(" […] ") if c.get("rev") else [c["text"]]   # hand-reviewed cards join verbatim spans
    for sp in spans:
        t=sp.encode("utf-8")
        assert t and t in src, c["id"]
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
mkdir -p "$T/s12/out/rules" "$T/s12/cfg"; cp "$CFG/group_triggers.json" "$CFG/card_overrides.json" "$T/s12/cfg/"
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


# ---------------------------------------------------------------- review round 2 (F1-F6)
# synthetic-canon helpers: ids 11.4.1.. land in anti-bluff-and-evidence, trigger "bluff" is grounded in the text
mkcfg(){ # dir [extra trigger json fragment]
  mkdir -p "$1"; printf '{"groups":{"anti-bluff-and-evidence":["bluff"%s]}}\n' "${2:-}" > "$1/group_triggers.json"; }

# T20 F2/F3 card quality: bad-shape fixtures are all caught, good sentences are not (the shape detector itself)
python3 -I - "$BUILD" <<'PY' && ok "T20 bad_shape flags gap/incident/citation/mutation/quote/cut sentences and accepts rules" || no "T20 bad_shape misses a bad card shape or flags a good one"
import importlib.util,sys
sp=importlib.util.spec_from_file_location("bl",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
bad=["Short.",
 "The following MUST hold, in order:",
 "The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227): nothing bound it before.",
 "Forensic incident. On 2026-05-27 the conductor invoked a script synchronously and it blocked the stream for minutes.",
 "(spec.md:132, FR-029) an actor who deletes an entry and recomputes the chain is not detected by the chain alone.",
 "Paired §1.1 mutation: strip the literal and the gate must fail on the golden fixture file.",
 "> \"We had been in position that all tests do execute with success and all Challenges as well, but nothing worked!\"",
 "Every request MUST be respected, e.g.",
 "Every request MUST be respected, in this order: 1.",
 "Every request MUST be respected and \"quoted never closed here for the reader."]
good=["Every destructive operation MUST execute, in strict order, after a full backup of the repository.",
 "Any force-push is STRICTLY FORBIDDEN against every repository this constitution governs, with no exception.",
 "A test (e.g. a regression test) MUST fail before the fix and pass after it, on the same artifact."]
miss=[b for b in bad if not m.bad_shape(b)]
fp=[g for g in good if m.bad_shape(g)]
assert not miss, miss
assert not fp, fp
PY

# T20b verbatim check: a hand-reviewed span that is not canon text fails the build, naming the anchor
cat > "$T/c20.md" <<'MD'
# T
### §11.4.1 — One
Every feature MUST be proven with captured evidence, never a bluff of any kind, before it is called done.
MD
mkcfg "$T/cfg20"
printf '{"cards":{"§11.4.1":{"spans":["Every feature MUST be proven with captured evidence"],"why":"fixture"}}}\n' > "$T/cfg20/card_overrides.json"
bl --write --source "$T/c20.md" --out "$T/o20" --config "$T/cfg20" >/dev/null 2>"$T/e20"; chk $? 0 "T20b a verbatim span is accepted"
printf '{"cards":{"§11.4.1":{"spans":["Every feature MUST be proven with captured evidence and nothing else"],"why":"fixture"}}}\n' > "$T/cfg20/card_overrides.json"
bl --write --source "$T/c20.md" --out "$T/o20b" --config "$T/cfg20" >/dev/null 2>"$T/e20b"; chk $? 1 "T20c a non-verbatim span fails the build"
grep -q '11.4.1' "$T/e20b" && grep -qi 'verbatim' "$T/e20b" && ok "T20c names the anchor and the verbatim rule" || no "T20c message does not name anchor+verbatim"
printf '{"cards":{"§11.4.1":{"spans":["Every feature MUST be proven with captured evidence"],"why":"fixture","see":["§11.4.8888"]}}}\n' > "$T/cfg20/card_overrides.json"
bl --write --source "$T/c20.md" --out "$T/o20s" --config "$T/cfg20" >/dev/null 2>"$T/e20s"; chk $? 1 "T20c2 an override whose 'see' names an anchor canon does not have fails"
grep -q '11.4.8888' "$T/e20s" && grep -q "'see'" "$T/e20s" && ok "T20c2 the missing 'see' anchor is named" || no "T20c2 'see' error does not name the anchor: $(head -c 150 "$T/e20s")"
printf '{"cards":{"§11.4.7777":{"spans":["x"],"why":"fixture"}}}\n' > "$T/cfg20/card_overrides.json"
bl --write --source "$T/c20.md" --out "$T/o20c" --config "$T/cfg20" >/dev/null 2>"$T/e20c"; chk $? 1 "T20d an override for an anchor canon does not have fails"
# a committed card whose text was edited is caught by --check
fresh e20e; python3 -I - "$T/e20e/cards.json" <<'PY'
import sys
p=sys.argv[1]; t=open(p,encoding="utf-8").read(); t=t.replace("MUST","MAY",1); open(p,"w",encoding="utf-8").write(t)
PY
bl --check --out "$T/e20e" >/dev/null 2>"$T/e20e.err"; chk $? 1 "T20e an edited card text fails --check"
grep -q 'not verbatim canon' "$T/e20e.err" && ok "T20e names the non-verbatim card" || no "T20e does not name the non-verbatim card"
# a heuristic card with a bad shape and no override fails the build
cat > "$T/c20f.md" <<'MD'
# T
### §11.4.2 — Two
Short.
MD
mkcfg "$T/cfg20f"; bl --write --source "$T/c20f.md" --out "$T/o20f" --config "$T/cfg20f" >/dev/null 2>"$T/e20f"; chk $? 1 "T20f a bad-shape heuristic card with no override fails the build"
grep -q 'bad shape' "$T/e20f" && ok "T20f says bad shape" || no "T20f does not say bad shape"

# T21 F2 named-anchor card content: the cards a reviewer found misleading now say the rule
python3 -I - "$PROG/cards.json" <<'PY' && ok "T21 named cards carry the rule: 11.4.41/.113/.167/.211/.224/.241/.287/.292/.302/.303/9.2/11" || no "T21 a named card is missing its rule or its pointer"
import json,sys
cards={}
for l in open(sys.argv[1],encoding="utf-8").read().split("\n"):
    if l.startswith('{"id"'): c=json.loads(l.rstrip(",")); cards[c["id"]]=c
def need(i,*words,see=None):
    t=cards[i]["text"]
    for w in words: assert w in t, (i,w,t[:120])
    if see: assert see in cards[i].get("see",[]), (i,"see",see)
need("§11.4.41","force-push","merge-","pipeline",see="§11.4.113")
need("§11.4.113","STRICTLY FORBIDDEN")
need("§9.2","Force-push",see="§11.4.113")
need("§11.4.167","feature work-stream","lands on `main`",see="§11.4.288")
need("§11.4.211","merge-CONFLICT","Opus")
need("§11.4.224","TEST-FIRST BINDS ALL WORK","85%")
need("§11.4.241","TYPE SYSTEM","RUNTIME ASSERTION")
need("§11.4.287","recursively delete","safe_rm_rf")
need("§11.4.292","reproduce","LIVE")
need("§11.4.302","fixed","never the end state")
need("§11.4.303","PRIVATE","submodule")
need("§11.4.290","marked done at once","contrary evidence")
need("§11.4.10","credentials",see="§11.4.303")
need("§11","End-user quality covenant",see="§11.4")
need("§1","four layers")
for i,c in cards.items():
    assert "Full anchor" not in c["text"][:30], i
PY

# T22 F4 hard ceiling: a limits file above the ceiling fails --check; a canon whose cards exceed it fails the build
fresh e22; mkdir -p "$T/cfg22"; cp "$CFG/"*.json "$T/cfg22/"
python3 -I - "$T/cfg22/layer_limits.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["cards_form_limit_bytes"]=d["cards_form_hard_ceiling_bytes"]+1
json.dump(d,open(p,"w"),indent=1,sort_keys=True); open(p,"a").write("\n")
PY
bl --check --out "$T/e22" --config "$T/cfg22" >/dev/null 2>"$T/e22.err"; chk $? 1 "T22 a limit above the hard ceiling fails --check"
grep -qi 'ceiling' "$T/e22.err" && ok "T22b the ceiling breach is named" || no "T22b the ceiling breach is not named"
python3 -I - "$T/big.md" "$T/cfg22b" "$ROOT" <<'PY'
import sys,json,os
sys.path.insert(0,sys.argv[3]+"/scripts/anchors"); import anchor_lib
ids=[]
for n in range(1,299):
    try: anchor_lib.assign_group("11.4.%d"%n); ids.append(n)
    except Exception: pass
groups=sorted({anchor_lib.assign_group("11.4.%d"%n) for n in ids})
words=["trigword%s"%chr(97+i) for i in range(len(groups))]
out=["# T"]
for n in ids:
    out+=["### §11.4.%d — Anchor %d"%(n,n),"Every change number %d MUST carry captured evidence, never a bluff, and %s %s" % (n, " ".join(words), "padding words " * 100)]
open(sys.argv[1],"w").write("\n".join(out)+"\n")
os.makedirs(sys.argv[2],exist_ok=True)
json.dump({"groups":{g:[w] for g,w in zip(groups,words)}},open(sys.argv[2]+"/group_triggers.json","w"))
PY
bl --write --source "$T/big.md" --out "$T/o22b" --config "$T/cfg22b" >/dev/null 2>"$T/e22c"; rc=$?
grep -q 'ceiling' "$T/e22c" && [ "$rc" = 1 ] && ok "T22c a canon whose cards exceed the hard ceiling fails the build" || no "T22c oversize cards form not refused (rc=$rc: $(head -c 150 "$T/e22c"))"

# T22d the derived limit is clamped: a canon whose cards form sits just under the ceiling (measured + 10 % would be above it) gets limit == ceiling
gen_big() { python3 -I - "$T/big2.md" "$T/cfg22d" "$ROOT" "$1" <<'PY'
import sys,json,os
sys.path.insert(0,sys.argv[3]+"/scripts/anchors"); import anchor_lib
ids=[]
for n in range(1,299):
    try: anchor_lib.assign_group("11.4.%d"%n); ids.append(n)
    except Exception: pass
groups=sorted({anchor_lib.assign_group("11.4.%d"%n) for n in ids})
words=["trigword%s"%chr(97+i) for i in range(len(groups))]
out=["# T"]
for n in ids:
    out+=["### §11.4.%d — Anchor %d"%(n,n),"Every change number %d MUST carry captured evidence, never a bluff, and %s %s" % (n, " ".join(words), "padding words " * int(sys.argv[4]))]
open(sys.argv[1],"w").write("\n".join(out)+"\n")
os.makedirs(sys.argv[2],exist_ok=True)
json.dump({"groups":{g:[w] for g,w in zip(groups,words)}},open(sys.argv[2]+"/group_triggers.json","w"))
PY
}
okp=""
for P in $(seq 40 -1 20); do
  gen_big "$P"; rm -rf "$T/o22d"
  if bl --write --source "$T/big2.md" --out "$T/o22d" --config "$T/cfg22d" >/dev/null 2>&1; then okp="$P"; break; fi
done
if [ -n "$okp" ]; then
  python3 -I - "$T/o22d" "$T/cfg22d" <<'PY' && ok "T22d limit clamped to the ceiling when measured+10% would exceed it" || no "T22d limit not clamped"
import sys,json
d=json.load(open(sys.argv[2]+"/layer_limits.json"))
assert d["cards_form_limit_bytes"]==d["cards_form_hard_ceiling_bytes"]==210000, d
assert d["measured_cards_form_bytes"]*11//10 > 210000, d
PY
else no "T22d no padding value fitted under the ceiling"; fi

# T23 F5 --check covers non-.md files, sub-directories and symlinks under rules/ ; --write removes them
for kind in txt dir link emptydir swap; do
  fresh e23$kind
  case $kind in txt) printf 'x\n' > "$T/e23$kind/rules/notes.txt";; dir) mkdir -p "$T/e23$kind/rules/sub"; printf 'x\n' > "$T/e23$kind/rules/sub/z.md";; link) ln -s 7.1.md "$T/e23$kind/rules/alias.md";; emptydir) mkdir "$T/e23$kind/rules/emptydir";; swap) cp "$T/e23$kind/rules/7.1.md" "$T/e23$kind/orig71.md"; rm "$T/e23$kind/rules/7.1.md"; ln -s ../orig71.md "$T/e23$kind/rules/7.1.md";; esac
  bl --check --out "$T/e23$kind" >/dev/null 2>"$T/e23$kind.err"; chk $? 1 "T23 an extra rules/ $kind is drift"
  grep -q 'extra' "$T/e23$kind.err" && ok "T23 the extra $kind is named" || no "T23 the extra $kind is not named"
done
cp "$CFG/"*.json "$T/cfg22/"; bl --write --out "$T/e23dir" --config "$T/cfg22" >/dev/null 2>&1
[ ! -e "$T/e23dir/rules/sub" ] && ok "T23 --write removes an extra sub-directory" || no "T23 --write left the extra sub-directory"
bl --write --out "$T/e23txt" --config "$T/cfg22" >/dev/null 2>&1; [ ! -e "$T/e23txt/rules/notes.txt" ] && ok "T23 --write removes an extra non-.md file" || no "T23 --write left the extra file"

# T24 F6 trigger data: generic, duplicated, short and nonsense triggers each fail the build
for bad in '"red"' '"ab"' '"zzqxnonsense"'; do
  mkcfg "$T/cfg24" ",$bad"; bl --write --source "$T/c20.md" --out "$T/o24" --config "$T/cfg24" >/dev/null 2>"$T/e24"; chk $? 1 "T24 trigger $bad is refused"
done
grep -q 'occurs in no anchor' "$T/e24" && ok "T24 a nonsense trigger is named as ungrounded" || no "T24 nonsense trigger message missing"
mkcfg "$T/cfg24" ',"of"'; bl --write --source "$T/c20.md" --out "$T/o24" --config "$T/cfg24" >/dev/null 2>"$T/e24s"; chk $? 1 "T24 a 2-character trigger is refused"
grep -q 'shorter than 3' "$T/e24s" && ok "T24 the short trigger is named" || no "T24 short-trigger message missing: $(head -c 150 "$T/e24s")"
mkcfg "$T/cfg24" ',"red"'; bl --write --source "$T/c20.md" --out "$T/o24" --config "$T/cfg24" >/dev/null 2>"$T/e24g"; grep -q 'generic word' "$T/e24g" && ok "T24 the generic trigger is named" || no "T24 generic message missing"
printf '{"groups":{"anti-bluff-and-evidence":["bluff"],"lifecycle":["bluff2","bluff"]}}\n' > "$T/cfg24/group_triggers.json"
bl --write --source "$T/c20.md" --out "$T/o24" --config "$T/cfg24" >/dev/null 2>"$T/e24b"; chk $? 1 "T24 a duplicated trigger is refused"
grep -q "is in both" "$T/e24b" && ok "T24 the cross-group duplicate is named" || no "T24 duplicate message missing: $(head -c 150 "$T/e24b")"

# T25 F6 false-trigger risk: ordinary prompts match no group; topic prompts match the group that holds the anchor
python3 -I - "$CFG/group_triggers.json" "$PROG/index.md" <<'PY' && ok "T25 ordinary prompts fire no trigger; 11.4.303/.8/.150/.78/.79/.80/.275/.76/.161/.173 topics reach their group" || no "T25 false trigger or a topic without a trigger"
import json,re,sys
g=json.load(open(sys.argv[1]))["groups"]
def hits(prompt):
    p=prompt.lower(); out=set()
    for grp,ws in g.items():
        for w in ws:
            if re.search(r"(?<![\w-])"+re.escape(w)+r"(?![\w-])",p): out.add(grp)
    return out
for q in ["make the button red","load the page faster","build the table of names","tag the photo with a name","the agent smiled","green light for the party","process the order","open the gate","an image of a cat","change the label colour","delete the old photo","what is the weather"]:
    h=hits(q); assert not h,(q,h)
cur=None;ids={}
for l in open(sys.argv[2],encoding="utf-8"):
    if l.startswith("## "): cur=l[3:].strip()
    elif l.startswith("ids: "): ids[cur]=set(l[5:].strip().split(","))
def reaches(q,anchor):
    return any(anchor in ids[x] for x in hits(q))
for q,a in [("where may a signing key and passphrase live: a private submodule","11.4.303"),("we need deep research before implementing","11.4.8"),("deep research on the topic","11.4.150"),("use codegraph to find callers","11.4.78"),("the lumen semantic search index is stale","11.4.275"),("update the code index scope","11.4.79"),("rootless podman containers","11.4.161"),("use the containers submodule","11.4.76")]:
    assert reaches(q,a),(q,a)
PY

# T26 F1 independent census: canon_census.py shares no code with the generator and sees what it misses
CENSUS="${CENSUS:-$ROOT/scripts/context/canon_census.py}"
nice -n 15 python3 -I "$CENSUS" >"$T/cen.out" 2>"$T/cen.err"; chk $? 0 "T26 the independent census of the real canon passes"
grep -Eq '332 heading-shaped canon lines' "$T/cen.out" && ok "T26b the census counted 332 heading-shaped canon lines" || no "T26b census count line missing: $(head -c 200 "$T/cen.out")"
cat > "$T/cen.md" <<'MD'
# Title
intro line
## 1. First numbered section
Rule one MUST hold.
### §11.4.1 — A clause
Clause text MUST hold, no bluff.
## Appendix A — Notes
Appendix text.
MD
python3 -I - "$ROOT/progressive/generate_split.py" "$T/cen.md" "$T/cenroot/progressive" <<'PY'
import importlib.util,sys
from pathlib import Path
sp=importlib.util.spec_from_file_location("g",sys.argv[1]); g=importlib.util.module_from_spec(sp); sp.loader.exec_module(g)
g.build(Path(sys.argv[2]),Path(sys.argv[3]))
PY
python3 -I "$CENSUS" --canon "$T/cen.md" --manifest "$T/cenroot/progressive/rules_manifest.json" --rules-dir "$T/cenroot" --needle-present '§1' >"$T/cen2.out" 2>&1; chk $? 0 "T26c '## N.' sections and appendices are anchors the census accounts for"
grep -q '§1\b' "$T/cenroot/progressive/rules_manifest.json" && grep -q 'Appendix.A' "$T/cenroot/progressive/rules_manifest.json" && ok "T26d the generator made rules for §1 and Appendix.A" || no "T26d §1 or Appendix.A missing from the generated manifest"
# R7: a heading form the generator cannot parse is swallowed by it but seen by the census
printf '#### 12.99 Swallowed heading\nbody MUST hold\n' >> "$T/cen.md"
python3 -I "$CENSUS" --canon "$T/cen.md" --manifest "$T/cenroot/progressive/rules_manifest.json" --rules-dir "$T/cenroot" --needle-present '§1' >"$T/cen3.out" 2>&1; chk $? 1 "T26e a new heading form the generator swallows fails the census"
grep -q "C1 line .*starts no rule" "$T/cen3.out" && ok "T26e2 the swallowed heading is named by check C1" || no "T26e2 C1 not reported: $(head -c 200 "$T/cen3.out")"
# R9: canon edited, rule files not regenerated
printf 'Rule one MUST hold, and now also this.\n' >> "$T/cen.md"; sed -i '$d' "$T/cen.md"; sed -i '$d' "$T/cen.md"
python3 -I - "$T/cen.md" <<'PY'
p=__import__("sys").argv[1]; t=open(p).read().replace("Rule one MUST hold.","Rule one MUST hold, edited.",1); open(p,"w").write(t)
PY
python3 -I "$CENSUS" --canon "$T/cen.md" --manifest "$T/cenroot/progressive/rules_manifest.json" --rules-dir "$T/cenroot" --needle-present '§1' >"$T/cen4.out" 2>&1; chk $? 1 "T26f a canon edit with rule files not regenerated fails the census"
grep -q "C4 rule file of" "$T/cen4.out" && ok "T26f2 the stale rule file is named by check C4" || no "T26f2 C4 not reported: $(head -c 200 "$T/cen4.out")"
# C3 / C5 isolated: a manifest range that leaves a gap, and a rule file that gained a non-blank line
rm -rf "$T/cenroot2"; cp -r "$T/cenroot" "$T/cenroot2"
python3 -I - "$T/cenroot2/progressive/rules_manifest.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); r=sorted(d["rules"].values(), key=lambda x:x["line_start"])
r[0]["line_end"]-=1; json.dump(d,open(p,"w"))
PY
python3 -I - "$T/cen.md" <<'PY'
p=__import__("sys").argv[1]; t=open(p).read().replace("Rule one MUST hold, edited.","Rule one MUST hold.",1); open(p,"w").write(t.split("#### 12.99")[0])
PY
python3 -I "$CENSUS" --canon "$T/cen.md" --manifest "$T/cenroot2/progressive/rules_manifest.json" --rules-dir "$T/cenroot2" --needle-present '§1' >"$T/cen7.out" 2>&1; chk $? 1 "T26j a manifest range with a gap fails the census"
grep -q "C3 gap or overlap" "$T/cen7.out" && ok "T26j2 the gap is named by check C3" || no "T26j2 C3 not reported: $(head -c 200 "$T/cen7.out")"
printf 'one more non-blank line\n' >> "$T/cenroot/progressive/rules/1.md"
python3 -I "$CENSUS" --canon "$T/cen.md" --manifest "$T/cenroot/progressive/rules_manifest.json" --rules-dir "$T/cenroot" --needle-present '§1' >"$T/cen8.out" 2>&1; chk $? 1 "T26k a rule file with an extra non-blank line fails the census"
grep -q "C5 canon has" "$T/cen8.out" && ok "T26k2 the count mismatch is named by check C5" || no "T26k2 C5 not reported: $(head -c 200 "$T/cen8.out")"
# control needles: an instrument that cannot see (needle absent) or that sees everything is refused
python3 -I "$CENSUS" --needle-present '§11.4.999' >"$T/cen5.out" 2>&1; chk $? 1 "T26g a present-needle that is not in canon fails (instrument cannot see)"
python3 -I "$CENSUS" --needle-absent '§1' >"$T/cen6.out" 2>&1; chk $? 1 "T26h an absent-needle that IS in canon fails (instrument sees everything)"
python3 -I "$CENSUS" --canon "$T/nope.md" >/dev/null 2>&1; chk $? 2 "T26i unreadable canon is exit 2"

# T27 F1 the checks that cite counts: structure validator knows §1-§7 and the appendices
python3 -I "$ROOT/progressive/validate_structure.py" >"$T/vs.out" 2>&1; grep -E 'catalog_complete|anchor_integrity|independent_census' "$T/vs.out" | grep -vq FAIL && ok "T27 validate_structure: catalog_complete, anchor_integrity, independent_census do not fail" || no "T27 a structure check about the anchor set fails: $(grep -E 'FAIL' "$T/vs.out" | head -3 | tr '\n' ' ')"

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

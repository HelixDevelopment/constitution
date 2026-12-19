#!/usr/bin/env python3
"""Author's model of the HLBA-2 v2 (revision 3) gates. NOT the owed gate code.
It implements decision_table.tsv exactly: one predicate per table row, the gate,
exit and scope kind of a row are read from the table. Exit codes: 0 PASS,
1 FAIL, 2 BLIND, 3 SKIP. A case is JSON: tree (path -> text of every file
tracked in the release commit), note_path, heading (null or a heading line),
valid_waivers (the gate values cbg_validate_waiver reported VALID)."""
import csv, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
FIELDS = ["subject_name","subject_sha256","source_commit","build_type","external_parameters",
          "builder_id_declared","build_digest","rebuild_digest","result","reason_code"]
H64 = re.compile(r"^[0-9a-f]{64}$"); HC = re.compile(r"^(?:[0-9a-f]{40}|[0-9a-f]{64})$")
NAME = re.compile(r"^[A-Za-z0-9_./-]{1,128}$")
RES = ("match", "mismatch", "not-claimed")
CODES = ("rebuild-failed", "not-attempted", "no-built-artifact")   # priority order, highest first
PREFIX = "Local build assurance (HLBA-2), "
FORBID = re.compile(r"slsa[ -]?(?:build[ -]?)?(?:l|level)[ -]?2")   # applied to lower-cased text
GATE = {"1": "CM-HLBA2-RECORD-VALID", "2": "CM-HLBA2-MISMATCH-BLOCKS-RELEASE", "3": "CM-HLBA2-LINE-FROM-RECORD"}
DECL = "config/hlba2.conf"
OPT = {"marker": True, "indent": True, "fence": True, "section": True, "suffix": True,
       "waiver": "scoped", "blind": True}

def table():
    with open(os.path.join(HERE, "decision_table.tsv")) as f:
        return list(csv.DictReader(f, delimiter="\t"))

def norm(line):                 # THE one claim rule: normalise, then test the prefix
    pat = r"^" + (r"\s*" if OPT["indent"] else "") + (r"(?:[-*+>]|\d+[.)])?" if OPT["marker"] else "") + r"\s*"
    return re.sub(pat, "", line)
def is_claim(line): return norm(line).startswith(PREFIX)

def section(note, heading):
    lines = note.split("\n")
    if heading is None or not OPT["section"]: return lines, True
    if not heading.startswith("#"): return None, False
    hits = [i for i, l in enumerate(lines) if l.rstrip() == heading]
    if len(hits) != 1: return None, False
    lvl = len(heading) - len(heading.lstrip("#")); out = []
    for l in lines[hits[0] + 1:]:
        m = re.match(r"^(#+) ", l)
        if m and len(m.group(1)) <= lvl: break
        out.append(l)
    return out, True

def unfenced(lines):
    out, fence = [], False
    for l in lines:
        if OPT["fence"] and l.lstrip().startswith("```"): fence = not fence; continue
        if not fence: out.append(l)
    return out

class Ctx: pass
def context(case):
    c = Ctx(); c.tree = case["tree"]; c.waivers = case.get("valid_waivers", [])
    c.note = c.tree.get(case["note_path"]); c.declared = DECL in c.tree
    suffix = ".hlba2.json" if OPT["suffix"] else ".json"
    c.recs = []
    for p in sorted(c.tree):
        if p.endswith(suffix):
            try: o = json.loads(c.tree[p])
            except Exception: o = None
            c.recs.append((p, o))
    c.sec, c.sec_ok = (section(c.note, case.get("heading")) if c.note is not None else (None, False))
    c.lines = unfenced(c.sec) if c.sec_ok else []
    c.claims = [norm(l) for l in c.lines if is_claim(l)]
    objs = [(p, o) for p, o in c.recs if isinstance(o, dict)]
    c.exact = [(p, o) for p, o in objs if set(o) == set(FIELDS)]
    # gate-3 usable records, grouped by name
    c.byname = {}
    for p, o in objs:
        if isinstance(o.get("subject_name"), str) and o.get("result") in RES and isinstance(o.get("result"), str):
            c.byname.setdefault(o["subject_name"], []).append(o)
    return c

def s(x): return isinstance(x, str)
def each(c, f): return [p for p, o in c.exact if f(o)]
def a_shape(o): return o["result"] in ("match", "mismatch")
def nc_shape(o): return o["result"] == "not-claimed"
def digs(o): return [o["subject_sha256"], o["build_digest"], o["rebuild_digest"]]
def wf(o): return all(s(d) and H64.match(d) for d in digs(o))

def rendering(rs):
    n = len(rs)
    if any(r["result"] == "mismatch" for r in rs): return "rebuild comparison: match no" + (f" (records {n})" if n > 1 else "")
    if any(r["result"] == "match" for r in rs): return "rebuild comparison: match yes" + (f" (records {n})" if n > 1 else "")
    codes = [r.get("reason_code") for r in rs]
    for k in CODES:
        if k in codes: return f"not claimed ({k})"
    return f"not claimed ({codes[0]})"

def claim_parts(c):
    out = []
    for n in c.claims:
        rest = n[len(PREFIX):]
        out.append(rest.split(": ", 1) if ": " in rest else [None, rest])
    return out

def _p1a(c): return [""] if c.note is None else []
def _p1b(c): return [""] if (c.note is not None and not c.sec_ok) else []
def _p2(c): return [""] if (not c.declared and c.claims) else []
def _p3(c): return [""] if (not c.declared and not c.claims) else []
def _r101(c): return [p for p, o in c.recs if not isinstance(o, dict)]
def _r102(c): return [p for p, o in c.recs if isinstance(o, dict) and set(o) != set(FIELDS)]
def _r103(c): return each(c, lambda o: not (s(o["build_type"]) and o["build_type"]))
def _r104(c): return each(c, lambda o: not isinstance(o["external_parameters"], dict))
def _r105(c): return each(c, lambda o: not (s(o["builder_id_declared"]) and o["builder_id_declared"]))
def _r106(c): return each(c, lambda o: not (s(o["source_commit"]) and HC.match(o["source_commit"])))
def _r107(c): return each(c, lambda o: not (s(o["subject_name"]) and (o["subject_name"] == "(none)" or NAME.match(o["subject_name"]))))
def _r108(c): return each(c, lambda o: s(o["subject_name"]) and FORBID.search(o["subject_name"].lower()))
def _r109(c): return each(c, lambda o: not (s(o["result"]) and o["result"] in RES))
def _r110(c): return each(c, lambda o: s(o["result"]) and a_shape(o) and not wf(o))
def _r111(c): return each(c, lambda o: s(o["result"]) and a_shape(o) and wf(o) and o["build_digest"] != o["subject_sha256"])
def _r112(c): return each(c, lambda o: s(o["result"]) and a_shape(o) and wf(o) and ((o["result"] == "match") != (o["build_digest"] == o["rebuild_digest"])))
def _r113(c): return each(c, lambda o: s(o["result"]) and a_shape(o) and o["reason_code"] is not None)
def _r114(c): return each(c, lambda o: s(o["result"]) and nc_shape(o) and not (s(o["reason_code"]) and o["reason_code"] in CODES))
def _bc(o): return s(o["result"]) and nc_shape(o) and s(o["reason_code"]) and o["reason_code"] in CODES[:2]
def _r115(c): return each(c, lambda o: _bc(o) and not (s(o["subject_sha256"]) and H64.match(o["subject_sha256"]) and s(o["build_digest"]) and H64.match(o["build_digest"]) and o["subject_sha256"] == o["build_digest"]))
def _r116(c): return each(c, lambda o: _bc(o) and o["rebuild_digest"] is not None)
def _dd(o): return s(o["result"]) and nc_shape(o) and o["reason_code"] == "no-built-artifact"
def _r117(c): return each(c, lambda o: _dd(o) and (o["subject_name"] != "(none)" or any(d is not None for d in digs(o))))
def _r118(c): return each(c, lambda o: o["subject_name"] == "(none)" and not _dd(o))
def _r119(c):
    n, h = {}, {}
    for p, o in c.exact:
        if s(o["subject_name"]) and s(o["subject_sha256"]):
            n.setdefault(o["subject_name"], set()).add(o["subject_sha256"]); h.setdefault(o["subject_sha256"], set()).add(o["subject_name"])
    return ["store"] if any(len(v) > 1 for v in list(n.values()) + list(h.values())) else []
def _r120(c):
    d = {o["source_commit"] for p, o in c.exact if _dd(o) and s(o["source_commit"])}
    x = {o["source_commit"] for p, o in c.exact if s(o["source_commit"]) and s(o["result"]) and (a_shape(o) or _bc(o))}
    return ["store"] if d & x else []
def _r201(c): return [""] if not c.recs else []
def _r202(c):
    return sorted({o["subject_sha256"] for p, o in c.recs if isinstance(o, dict) and o.get("result") == "mismatch" and s(o.get("subject_sha256"))})
def _r301(c): return ["note"] if any(FORBID.search(l.lower()) for l in c.lines) else []
def _r302(c): return ["note"] if any(nm is None for nm, _ in claim_parts(c)) else []
def _r303(c): return sorted({nm for nm, _ in claim_parts(c) if nm is not None and nm not in c.byname})
def _r304(c):
    names = [nm for nm, _ in claim_parts(c) if nm is not None]
    return sorted({n for n in names if names.count(n) > 1})
def _r305(c): return sorted({nm for nm, rest in claim_parts(c) if nm is not None and nm in c.byname and rest != rendering(c.byname[nm])})

PRED = {"P1a": _p1a, "P1b": _p1b, "P2": _p2, "P3": _p3}
for i, f in enumerate([_r101,_r102,_r103,_r104,_r105,_r106,_r107,_r108,_r109,_r110,_r111,_r112,_r113,_r114,_r115,_r116,_r117,_r118,_r119,_r120], 1):
    PRED[f"R1-{i:02d}"] = f
PRED.update({"R2-01": _r201, "R2-02": _r202, "R3-01": _r301, "R3-02": _r302, "R3-03": _r303, "R3-04": _r304, "R3-05": _r305})

def waived(c, gate, scope):
    ks = [w for w in c.waivers if w.startswith(GATE[gate] + ":")]
    if OPT["waiver"] == "never": return False
    if OPT["waiver"] == "always": return True
    if OPT["waiver"] == "anyscope": return bool(ks)
    return f"{GATE[gate]}:{scope}" in c.waivers

def evaluate(case, pred=None):
    pred = pred or PRED; rows = {r["id"]: r for r in table()}
    c = context(case); fired = []
    def run(rid):
        sc = pred[rid](c)
        for x in sc: fired.append((rid, x))
        return sc
    pre = {rid: run(rid) for rid in ("P1a", "P1b", "P2", "P3")}
    if pre["P1a"] or pre["P1b"]: return [2, 2, 2], fired
    if pre["P2"]: return [1, 1, 1], fired
    if pre["P3"]: return [3, 3, 3], fired
    out = []
    for g in "123":
        ex = 0
        for rid, r in rows.items():
            if r["gate"] != g: continue
            for sc in run(rid):
                e = int(r["exit"])
                if e == 2 and OPT["blind"]: ex = 2
                elif ex != 2 and not (r["scope"] != "none" and waived(c, g, sc)): ex = max(ex, 1)
        out.append(ex)
    return out, fired

if __name__ == "__main__":
    bad = 0
    for path in sys.argv[1:]:
        case = json.load(open(path)); got, fired = evaluate(case)
        ok = got == case["want"] and sorted({r for r, _ in fired}) == sorted(case["fires"])
        bad += not ok
        print(f"{os.path.basename(path):52s} want={case['want']} got={got} fires={sorted({r for r, _ in fired})} {'OK' if ok else 'WRONG'}")
    sys.exit(1 if bad else 0)

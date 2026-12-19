#!/usr/bin/env python3
"""Author's model of the HLBA-2 v2 (revision 2) gate contracts, an extension of
the round-1 reviewer's literal model. NOT the owed gate code. Exit codes per
gate: 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP. Input: case JSON (see fixtures/)."""
import json, re, sys
FIELDS = ["subject_name","subject_sha256","source_commit","build_type",
          "external_parameters","builder_id_declared","build_digest",
          "rebuild_digest","result","reason_code","attempt"]
H64 = re.compile(r"^[0-9a-f]{64}$"); H40 = re.compile(r"^[0-9a-f]{40}$")
CODES = {"no-built-artifact","not-attempted","rebuild-failed"}
PREFIX = "Local build assurance (HLBA-2), "
FORBID = re.compile(r"SLSA[ -]?(Build )?(L|Level )?2", re.I)
G2 = "CM-HLBA2-MISMATCH-BLOCKS-RELEASE"

def note_lines(note):                    # lines outside ``` fences
    out, fence = [], False
    for l in note:
        if l.startswith("```"): fence = not fence; continue
        if not fence: out.append(l)
    return out

def load(case):
    """record files: only names ending .hlba2.json are records; others ignored."""
    recs, bad = [], []
    for f in case.get("files", []):
        if not f["name"].endswith(".hlba2.json"): continue
        try: recs.append(json.loads(f["content"]))
        except Exception: bad.append(f["name"])
    return recs, bad

def shape_ok(r):
    if not isinstance(r, dict) or set(r) != set(FIELDS): return "fields"
    if not (isinstance(r["build_type"], str) and r["build_type"]): return "build_type"
    if not isinstance(r["external_parameters"], dict): return "external_parameters"
    if not (isinstance(r["builder_id_declared"], str) and r["builder_id_declared"]): return "builder_id"
    if not (isinstance(r["source_commit"], str) and H40.match(r["source_commit"])): return "source_commit"
    if not (isinstance(r["subject_name"], str) and r["subject_name"]): return "subject_name"
    a = r["attempt"]
    if not (isinstance(a, int) and not isinstance(a, bool) and a >= 0): return "attempt"
    res = r["result"]
    if res in ("match", "mismatch"):
        for d in ("subject_sha256","build_digest","rebuild_digest"):
            if not (isinstance(r[d], str) and H64.match(r[d])): return d
        if r["build_digest"] != r["subject_sha256"]: return "build!=subject"
        if r["reason_code"] is not None: return "reason_code"
        if a < 1: return "attempt"
        if (res == "match") != (r["build_digest"] == r["rebuild_digest"]): return "result!=digests"
        return None
    if res != "not-claimed": return "result"
    if r["rebuild_digest"] is not None or r["reason_code"] not in CODES: return "not-claimed shape"
    if r["reason_code"] == "no-built-artifact":
        if (r["subject_name"], r["subject_sha256"], r["build_digest"], a) != ("(none)", None, None, 0): return "no-built-artifact shape"
    else:
        for d in ("subject_sha256","build_digest"):
            if not (isinstance(r[d], str) and H64.match(r[d])): return d
        if r["build_digest"] != r["subject_sha256"]: return "build!=subject"
        if r["reason_code"] == "not-attempted" and a != 0: return "not-attempted attempt"
        if r["reason_code"] == "rebuild-failed" and a < 1: return "rebuild-failed attempt"
    return None

def groups(recs, commit):
    g = {}
    for r in recs:
        if r.get("source_commit") == commit: g.setdefault((r["subject_sha256"], r["subject_name"]), []).append(r)
    return g

def outcome(rs):
    n = sum(1 for r in rs if r["attempt"] >= 1)
    suffix = f" (attempts {n})" if n > 1 else ""
    if any(r["result"] == "mismatch" for r in rs): return "rebuild comparison: match no" + suffix
    if any(r["result"] == "match" for r in rs): return "rebuild comparison: match yes" + suffix
    top = max(rs, key=lambda r: r["attempt"])
    return f"not claimed ({top['reason_code']})"

def preamble(case):
    claim = any(l.startswith(PREFIX) or "HLBA-2" in l for l in note_lines(case["note"]))
    if case.get("declared", True): return None
    if case.get("declared_history") or claim: return 1   # withdrawn / undeclared claim
    return 3

def gate1(case):
    recs, bad = load(case)
    if bad: return 1, f"unparsable {bad}"
    for r in recs:
        e = shape_ok(r)
        if e: return 1, f"shape {e}"
    keyed = {}
    for r in recs: keyed.setdefault((r["subject_sha256"], r["source_commit"]), []).append(r)
    for k, rs in keyed.items():
        ats = sorted(r["attempt"] for r in rs if r["attempt"] >= 1)
        if ats != list(range(1, len(ats)+1)): return 1, f"attempt gap/dup {ats}"
        if any(r["attempt"] == 0 for r in rs) and (len(rs) != 1): return 1, "attempt 0 with others"
    return 0, ""

def waived(case, sha, commit):
    return f"{G2}:{sha}:{commit}" in case.get("valid_waiver_gates", [])

def gate2(case):
    recs, _ = load(case)
    if not any(r.get("source_commit") == case["commit"] for r in recs): return 2, "no record of release commit"
    win = set([case["commit"]] + case.get("window_ancestors", []))
    for r in recs:
        if r.get("source_commit") in win and r.get("result") == "mismatch" and not waived(case, r["subject_sha256"], r["source_commit"]):
            return 1, "unresolved mismatch"
    return 0, ""

def gate3(case):
    recs, _ = load(case); lines = note_lines(case["note"])
    g = groups(recs, case["commit"]); names = {n for (_, n) in g}
    for l in lines:
        if FORBID.search(l): return 1, "forbidden spelling"
    hl = [l for l in lines if l.startswith(PREFIX)]
    for l in hl:
        name = l[len(PREFIX):].split(": ", 1)[0]
        if name not in names: return 1, f"line for unrecorded subject {name}"
    for (sha, name), rs in g.items():
        want = PREFIX + f"{name}: " + outcome(rs)
        mine = [l for l in hl if l.startswith(PREFIX + name + ": ")]
        if mine != [want]: return 1, f"line mismatch {name}"
    return 0, ""

def run(case):
    p = preamble(case)
    if p is not None: return {"gate1": p, "gate2": p, "gate3": p}
    return {"gate1": gate1(case)[0], "gate2": gate2(case)[0], "gate3": gate3(case)[0]}

if __name__ == "__main__":
    for path in sys.argv[1:]:
        c = json.load(open(path))
        got = run(c)
        ok = [got["gate1"], got["gate2"], got["gate3"]] == c["want"]
        print(f"{path.rsplit('/',1)[-1]:45s} want={c['want']} got={[got['gate1'],got['gate2'],got['gate3']]} {'OK' if ok else 'WRONG'}  # {c['why']}")

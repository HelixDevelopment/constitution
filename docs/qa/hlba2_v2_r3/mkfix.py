#!/usr/bin/env python3
"""Generates fixtures/*.json from decision_table.tsv: for every row, one fixture per
trigger recipe (expected: that row fires), one per near-miss recipe (expected: row
does not fire), and for every waivable single-row trigger a matching-waiver and a
wrong-scope-waiver fixture. Expected exit triples are derived from the table by
expected(), which is separate code from model.py. Also writes reviewer_fixtures/."""
import copy, csv, hashlib, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
H = lambda x: hashlib.sha256(x.encode()).hexdigest()
A, B = H("A"), H("B"); C1, C2 = "1" * 40, "2" * 40
P = "Local build assurance (HLBA-2), "
YES, NO = "rebuild comparison: match yes", "rebuild comparison: match no"
GN = {"1": "CM-HLBA2-RECORD-VALID", "2": "CM-HLBA2-MISMATCH-BLOCKS-RELEASE", "3": "CM-HLBA2-LINE-FROM-RECORD"}

def rec(name="A", sha=A, commit=C1, res="match", code=None, reb=None):
    if res == "not-claimed": reb = None
    elif reb is None: reb = sha if res == "match" else H("other")
    return {"subject_name": name, "subject_sha256": sha, "source_commit": commit, "build_type": "https://example.invalid/bt",
            "external_parameters": {}, "builder_id_declared": "local", "build_digest": sha, "rebuild_digest": reb,
            "result": res, "reason_code": code}
NB = {"subject_name": "(none)", "subject_sha256": None, "source_commit": C1, "build_type": "https://example.invalid/bt",
      "external_parameters": {}, "builder_id_declared": "local", "build_digest": None, "rebuild_digest": None,
      "result": "not-claimed", "reason_code": "no-built-artifact"}
def note(v2, v1=(P + "A: " + NO,)):
    return "\n".join(["# Release notes", "", "## v2"] + list(v2) + ["", "## v1"] + list(v1) + [""])
BASE_V2 = [P + "A: " + YES]
def base():
    return {"tree": {"config/hlba2.conf": "reserved\n", "records/a.hlba2.json": json.dumps(rec()), "RELEASE_NOTES.md": note(BASE_V2)},
            "note_path": "RELEASE_NOTES.md", "heading": "## v2", "valid_waivers": []}
def put(c, path, o): c["tree"][path] = o if isinstance(o, str) else json.dumps(o)
def v2(c, lines): c["tree"]["RELEASE_NOTES.md"] = note(lines)
def extra(c, lines): v2(c, BASE_V2 + list(lines))
def bad(c, **kw):                         # a second, damaged record for subject B (no note line refers to it)
    o = rec("B", B); o.update(kw); put(c, "records/bad.hlba2.json", o); return "records/bad.hlba2.json"
def badraw(c, text): put(c, "records/bad.hlba2.json", text); return "records/bad.hlba2.json"
def drop(c, key): del c["tree"][key]

R = {}
def recipe(f): R[f.__name__] = f; return f
# ---- preamble
@recipe
def note_missing(c): drop(c, "RELEASE_NOTES.md")
@recipe
def note_no_heading_arg(c): c["heading"] = None; v2(c, []); c["tree"]["RELEASE_NOTES.md"] = P + "A: " + YES + "\n"
@recipe
def heading_missing(c): c["heading"] = "## v9"
@recipe
def heading_dup(c): c["tree"]["RELEASE_NOTES.md"] += "\n## v2\nsecond\n"
@recipe
def heading_not_hash(c): c["heading"] = "v2"
@recipe
def heading_picks_other_section(c):
    c["heading"] = "## v1"; c["tree"]["RELEASE_NOTES.md"] = note([P + "B: " + YES], [P + "A: " + YES])
@recipe
def undeclared_claim(c): drop(c, "config/hlba2.conf")
@recipe
def undeclared_claim_bullet(c): drop(c, "config/hlba2.conf"); v2(c, ["- " + P + "A: " + YES])
@recipe
def undeclared_negation_carrier(c): drop(c, "config/hlba2.conf"); v2(c, ["This project does not adopt HLBA-2."])
@recipe
def undeclared_claim_fenced(c): drop(c, "config/hlba2.conf"); v2(c, ["```", P + "A: " + YES, "```"])
@recipe
def undeclared_silent(c): drop(c, "config/hlba2.conf"); v2(c, ["plain release note"])
@recipe
def declared_base(c): pass
# ---- gate 1
@recipe
def rec_unparsable(c): return badraw(c, "{")
@recipe
def rec_array(c): return badraw(c, "[]")
@recipe
def prose_file_not_suffix(c): put(c, "docs/example.json", {"result": "mismatch", "subject_sha256": B}); put(c, "docs/notes.md", "a mismatch happened")
@recipe
def rec_missing_field(c):
    o = rec("B", B); del o["builder_id_declared"]; return badraw(c, json.dumps(o))
@recipe
def rec_extra_field(c):
    o = rec("B", B); o["attempt"] = 1; return badraw(c, json.dumps(o))
@recipe
def build_type_empty(c): return bad(c, build_type="")
@recipe
def ext_params_string(c): return bad(c, external_parameters="x")
@recipe
def builder_empty(c): return bad(c, builder_id_declared="")
@recipe
def commit_upper(c): return bad(c, source_commit="AB" * 20)
@recipe
def commit_41(c): return bad(c, source_commit="1" * 41)
@recipe
def commit_64_lower(c): return bad(c, source_commit="1" * 64)
@recipe
def name_space(c): return bad(c, subject_name="a b")
@recipe
def name_star(c): return bad(c, subject_name="a*b")
@recipe
def name_dir_dot(c): return bad(c, subject_name="dir/a_b.c-d")
@recipe
def name_slsa(c): return bad(c, subject_name="slsa-l2-x")
@recipe
def name_conformance(c): return bad(c, subject_name="slsa-conformance-x")
@recipe
def result_pass(c): return bad(c, result="pass")
@recipe
def digest_malformed(c): return bad(c, rebuild_digest="xyz")
@recipe
def digest_upper(c): return bad(c, rebuild_digest=B.upper())
@recipe
def build_ne_subject(c): return bad(c, build_digest=H("o"), rebuild_digest=H("o"))
@recipe
def result_ne_digests(c): return bad(c, result="match", rebuild_digest=H("z"))
@recipe
def reason_on_match(c): return bad(c, reason_code="no-built-artifact")
@recipe
def code_unknown(c): return bad(c, result="not-claimed", reason_code="other", rebuild_digest=None)
@recipe
def nc_digest_bad(c): return bad(c, result="not-claimed", reason_code="rebuild-failed", rebuild_digest=None, subject_sha256="not-a-hash", build_digest="not-a-hash")
@recipe
def nc_rebuild_set(c): return bad(c, result="not-claimed", reason_code="not-attempted", rebuild_digest=B)
@recipe
def d_name_a(c): o = dict(NB, subject_name="B", source_commit=C2); return badraw(c, json.dumps(o))
@recipe
def d_digest_set(c): o = dict(NB, subject_sha256=B, source_commit=C2); return badraw(c, json.dumps(o))
@recipe
def none_name_on_b(c): return bad(c, subject_name="(none)", result="not-claimed", reason_code="rebuild-failed", rebuild_digest=None)
@recipe
def one_name_two_sha(c):
    put(c, "records/b.hlba2.json", rec("A", B)); v2(c, [P + "A: " + YES + " (records 2)"]); return "store"
@recipe
def one_sha_two_names(c): put(c, "records/b.hlba2.json", rec("A2", A)); return "store"
@recipe
def same_sha_two_files(c): put(c, "records/b.hlba2.json", rec("A", A)); v2(c, [P + "A: " + YES + " (records 2)"])
@recipe
def d_beside_match(c): put(c, "records/d.hlba2.json", dict(NB, source_commit=C1)); return "store"
@recipe
def d_other_commit(c): put(c, "records/d.hlba2.json", dict(NB, source_commit=C2))
# ---- gate 2
@recipe
def no_records(c): drop(c, "records/a.hlba2.json"); v2(c, ["plain release note"])
@recipe
def mismatch_alone(c): put(c, "records/a.hlba2.json", rec(res="mismatch")); v2(c, [P + "A: " + NO]); return A
@recipe
def mismatch_then_match(c): put(c, "records/b.hlba2.json", rec(res="mismatch")); v2(c, [P + "A: " + NO + " (records 2)"]); return A
@recipe
def other_subject_match(c): put(c, "records/b.hlba2.json", rec("B", B))
# ---- gate 3
@recipe
def slsa_l2(c): extra(c, ["This build meets SLSA L2."]); return "note"
@recipe
def slsa_level_2(c): extra(c, ["This build meets SLSA Level 2."]); return "note"
@recipe
def slsa_dash(c): extra(c, ["SLSA-L2 reached."]); return "note"
@recipe
def slsa_build(c): extra(c, ["Meets slsa build l2."]); return "note"
@recipe
def slsa_negation(c): extra(c, ["This build is not SLSA L2 (CON-641 open)."]); return "note"
@recipe
def slsa_fenced(c): extra(c, ["```", "meets SLSA L2", P + "A: " + YES, "```"])
@recipe
def slsa_paraphrase(c): extra(c, ["This build meets SLSA level two."])
@recipe
def claim_no_colon(c): extra(c, [P + "B rebuild comparison match yes"]); return "note"
def forged(c, line): extra(c, [line]); return "B"
@recipe
def forged_plain(c): return forged(c, P + "B: " + YES)
@recipe
def forged_bullet(c): return forged(c, "- " + P + "B: " + YES)
@recipe
def forged_indented(c): return forged(c, "   " + P + "B: " + YES)
@recipe
def forged_indented_bullet(c): return forged(c, "   - " + P + "B: " + YES)
@recipe
def forged_numbered(c): return forged(c, "1. " + P + "B: " + YES)
@recipe
def forged_quote(c): return forged(c, "> " + P + "B: " + YES)
@recipe
def forged_fenced(c): extra(c, ["```", P + "B: " + YES, "```"])
@recipe
def forged_other_section(c): c["tree"]["RELEASE_NOTES.md"] = note(BASE_V2, [P + "B: " + YES])
@recipe
def omit_line(c): v2(c, ["plain release note"])
@recipe
def prose_mentions_hlba2(c): extra(c, ["See the HLBA-2 notes for the method."])
@recipe
def two_lines(c): v2(c, BASE_V2 + BASE_V2); return "A"
@recipe
def line_lies(c): v2(c, [P + "A: " + NO]); return "A"
@recipe
def line_no_records_suffix(c): put(c, "records/b.hlba2.json", rec("A", A)); return "A"
@recipe
def line_wrong_code(c):
    put(c, "records/a.hlba2.json", rec(res="not-claimed", code="rebuild-failed")); v2(c, [P + "A: not claimed (not-attempted)"]); return "A"
@recipe
def line_equals_rendering(c):
    put(c, "records/a.hlba2.json", rec(res="not-claimed", code="not-attempted")); v2(c, [P + "A: not claimed (not-attempted)"])

def expected(fires, gate_of, exit_of):
    """exit triple from table facts only. fires: list of (rowid, scope, waived)."""
    pre = [exit_of[r] for r, _, _ in fires if gate_of[r] == "all"]
    if pre: return [pre[0]] * 3
    out = []
    for g in "123":
        es = [exit_of[r] for r, _, w in fires if gate_of[r] == g and not w]
        out.append(2 if 2 in es else (1 if 1 in es else 0))
    return out

def main():
    rows = list(csv.DictReader(open(os.path.join(HERE, "decision_table.tsv")), delimiter="\t"))
    gate_of = {r["id"]: r["gate"] for r in rows}; exit_of = {r["id"]: int(r["exit"]) for r in rows}
    os.makedirs(os.path.join(HERE, "fixtures"), exist_ok=True)
    n = 0
    def save(name, c, why, fires):
        nonlocal n
        c = dict(c); c["why"] = why; c["fires"] = sorted({f[0] for f in fires}); c["want"] = expected(fires, gate_of, exit_of)
        json.dump(c, open(os.path.join(HERE, "fixtures", name + ".json"), "w"), indent=1, sort_keys=True); n += 1
    for r in rows:
        rid = r["id"]; low = rid.lower().replace("-", "_")
        also = [x for x in r["also"].split(",") if x]
        for rn in r["trigger"].split(","):
            c = base(); sc = R[rn](c)
            fires = [(rid, sc, False)] + [(a, "", False) for a in also]
            save(f"{low}__{rn}", c, f"{rid} trigger: {r['condition']}", fires)
            if r["scope"] != "none" and not also and rn == r["trigger"].split(",")[0]:
                for kind, key, w in (("waived", f"{GN[r['gate']]}:{sc}", True), ("wrongscope", f"{GN[r['gate']]}:zzz", False)):
                    c2 = base(); R[rn](c2); c2["valid_waivers"] = [key]
                    save(f"{low}__{rn}__{kind}", c2, f"{rid} trigger with a {kind} waiver", [(rid, sc, w)])
        for nr in [x for x in r["near"].split(",") if x]:
            c = base(); R[nr](c)
            save(f"{low}__near_{nr}", c, f"{rid} near miss (must not fire {rid}): {nr}", [(x, "", False) for x in NEAR_FIRES.get(nr, [])])
    print(n)
NEAR_FIRES = {"undeclared_negation_carrier": ["P3"], "undeclared_claim_fenced": ["P3"]}
if __name__ == "__main__": main()

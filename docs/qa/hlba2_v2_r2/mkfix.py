import json, hashlib
H = lambda s: hashlib.sha256(s.encode()).hexdigest()
A, B = H("A"), H("B"); X = H("X")
C1, C2 = "1"*40, "2"*40
def rec(name="A", sha=A, commit=C1, res="match", att=1, reb=None, code=None):
    reb = reb or (sha if res == "match" else H("other"))
    if res == "not-claimed": reb = None
    return {"subject_name":name,"subject_sha256":sha,"source_commit":commit,"build_type":"https://example.invalid/bt",
            "external_parameters":{},"builder_id_declared":"local","build_digest":sha,"rebuild_digest":reb,
            "result":res,"reason_code":code,"attempt":att}
NB = {"subject_name":"(none)","subject_sha256":None,"source_commit":C1,"build_type":"https://example.invalid/bt",
      "external_parameters":{},"builder_id_declared":"local","build_digest":None,"rebuild_digest":None,
      "result":"not-claimed","reason_code":"no-built-artifact","attempt":0}
def files(*rs, extra=()):
    f = [{"name":f"{i}.hlba2.json","content":json.dumps(r)} for i, r in enumerate(rs)]
    return f + list(extra)
P = "Local build assurance (HLBA-2), "
Y = "rebuild comparison: match yes"; N = "rebuild comparison: match no"
cases = {
 "C0_pos_mismatch_blocks": dict(why="positive control: mismatch at release commit", want=[0,1,0], commit=C1, files=files(rec(res="mismatch")), note=[P+"A: "+N]),
 "G3_line_lies": dict(why="gate 3 golden-TRUE: mismatch record whose line says match yes", want=[0,1,1], commit=C1, files=files(rec(res="mismatch")), note=[P+"A: "+Y]),
 "C1_pos_bad_record": dict(why="positive control: match with differing digests", want=[1,0,0], commit=C1, files=files({**rec(), "rebuild_digest":H("z")}), note=[P+"A: "+Y]),
 "C2_neg_honest_match": dict(why="negative control: honest match", want=[0,0,0], commit=C1, files=files(rec()), note=[P+"A: "+Y]),
 "M1_retry_one_record": dict(why="V2-01a: one record attempt 2, first attempt unrecorded", want=[1,0,0], commit=C1, files=files(rec(att=2)), note=[P+"A: "+Y]),
 "M1b_retry_recorded_mismatch_then_match": dict(why="V2-01a: both attempts recorded: mismatch blocks, line says match no (attempts 2)", want=[0,1,0], commit=C1, files=files(rec(res="mismatch",att=1), rec(att=2)), note=[P+"A: "+N+" (attempts 2)"]),
 "M1c_match_attempts2_surfaced": dict(why="V2-01a: failed rebuild then match, attempts surfaced", want=[0,0,0], commit=C1, files=files(rec(res="not-claimed",att=1,code="rebuild-failed"), rec(att=2)), note=[P+"A: "+Y+" (attempts 2)"]),
 "M1d_match_attempts2_unsurfaced": dict(why="V2-01a: attempts 2 but line hides it", want=[0,0,1], commit=C1, files=files(rec(res="not-claimed",att=1,code="rebuild-failed"), rec(att=2)), note=[P+"A: "+Y]),
 "M2_line_without_record": dict(why="V2-04: line for subject B, no record", want=[0,0,1], commit=C1, files=files(rec()), note=[P+"A: "+Y, P+"B: "+Y]),
 "M3_undeclared_claim": dict(why="V2-05a: not declared, note claims HLBA-2", want=[1,1,1], declared=False, commit=C1, files=[], note=[P+"A: "+Y]),
 "M3b_undeclared_silent": dict(why="non-adopter: SKIP", want=[3,3,3], declared=False, commit=C1, files=[], note=["plain release note"]),
 "M4_declaration_withdrawn": dict(why="V2-05b: declared in history, removed after mismatch", want=[1,1,1], declared=False, declared_history=True, commit=C2, files=files(rec(res="mismatch")), note=["plain"]),
 "M5_recommit_then_match": dict(why="V2-01b: mismatch at ancestor C1, match at C2", want=[0,1,0], commit=C2, window_ancestors=[C1], files=files(rec(res="mismatch"), rec(commit=C2)), note=[P+"A: "+Y]),
 "M5w_waived": dict(why="V2-08: ancestor mismatch with a valid scoped waiver", want=[0,0,0], commit=C2, window_ancestors=[C1], valid_waiver_gates=[f"CM-HLBA2-MISMATCH-BLOCKS-RELEASE:{A}:{C1}"], files=files(rec(res="mismatch"), rec(commit=C2)), note=[P+"A: "+Y]),
 "M5x_other_branch_mismatch": dict(why="carrier: mismatch at a commit outside the release window", want=[0,0,0], commit=C2, window_ancestors=[], files=files(rec(res="mismatch"), rec(commit=C2)), note=[P+"A: "+Y]),
 "M5w_wrong_scope": dict(why="V2-08: a waiver scoped to another subject does not waive", want=[0,1,0], commit=C2, window_ancestors=[C1], valid_waiver_gates=[f"CM-HLBA2-MISMATCH-BLOCKS-RELEASE:{B}:{C1}"], files=files(rec(res="mismatch"), rec(commit=C2)), note=[P+"A: "+Y]),
 "Z0_declared_no_records": dict(why="declared, zero records at release commit: BLIND, never pass", want=[0,2,0], commit=C2, files=files(rec()), note=["plain"]),
 "M6_failed_then_match": dict(why="V2-02: rebuild-failed then match: no permanent refusal", want=[0,0,0], commit=C1, files=files(rec(res="not-claimed",att=1,code="rebuild-failed"), rec(att=2)), note=[P+"A: "+Y+" (attempts 2)"]),
 "M7_valid_not_claimed": dict(why="V2-03: not-attempted, writable and valid", want=[0,0,0], commit=C1, files=files(rec(res="not-claimed",att=0,code="not-attempted")), note=[P+"A: not claimed (not-attempted)"]),
 "M7b_no_built_artifact": dict(why="V2-03: CON-641's own case", want=[0,0,0], commit=C1, files=files(NB), note=[P+"(none): not claimed (no-built-artifact)"]),
 "M7c_relabel_with_digest": dict(why="V2-10: not-claimed that keeps a rebuild digest", want=[1,0,0], commit=C1, files=files({**rec(res="not-claimed",att=1,code="rebuild-failed"), "rebuild_digest":A}), note=[P+"A: not claimed (rebuild-failed)"]),
 "M8_record_for_other_file": dict(why="V2-09: binding to the shipped file is UNENFORCED (listed); gates cannot see it", want=[0,0,0], commit=C1, files=files(rec(name="X", sha=X)), note=[P+"X: "+Y]),
 "M9_slsa_l2": dict(why="V2-06: forbidden spelling", want=[0,0,1], commit=C1, files=files(rec()), note=[P+"A: "+Y, "This local build meets SLSA L2."]),
 "M9b_slsa_dash": dict(why="V2-06: SLSA-L2 spelling", want=[0,0,1], commit=C1, files=files(rec()), note=[P+"A: "+Y, "SLSA-L2 reached."]),
 "G1_carrier_prose_file": dict(why="gate 1 golden-FALSE: prose file mentioning mismatch + valid not-claimed", want=[0,0,0], commit=C1, files=files(rec(res="not-claimed",att=0,code="not-attempted"), extra=[{"name":"notes.md","content":"a mismatch happened once"}]), note=[P+"A: not claimed (not-attempted)"]),
 "G3_carrier_fenced_line": dict(why="gate 3 golden-FALSE: rendered line quoted in a code fence", want=[0,0,0], commit=C1, files=files(rec()), note=[P+"A: "+Y, "```", P+"A: "+Y, "meets SLSA L2", "```"]),
 "G3_two_lines": dict(why="gate 3 golden-TRUE: two real lines for one subject", want=[0,0,1], commit=C1, files=files(rec()), note=[P+"A: "+Y, P+"A: "+Y]),
}
for n, c in cases.items():
    c.setdefault("declared", True); c.setdefault("window_ancestors", []); c.setdefault("valid_waiver_gates", [])
    json.dump(c, open(f"fixtures/{n}.json","w"), indent=1)
print(len(cases))

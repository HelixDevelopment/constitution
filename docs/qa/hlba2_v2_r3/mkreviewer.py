#!/usr/bin/env python3
"""Ports the round-2 reviewer's 17 fixtures (R1..R15) to the revision-3 case format and runs
the model. `reviewer_want` is what the reviewer wanted under the revision-2 text; `want` and
`fires` are decided by the revision-3 decision table by hand here and then CHECKED against the
model. A difference between the two columns is printed with the clause that changed it."""
import json, os
import mkfix as M, model
HERE = os.path.dirname(os.path.abspath(__file__))
P, YES, NO, A, B, C1, C2 = M.P, M.YES, M.NO, M.A, M.B, M.C1, M.C2
def c0(): c = M.base(); del c["tree"]["records/a.hlba2.json"]; return c
def L(*x): return list(x)
cases = []
def add(name, rw, want, fires, build, why, diff=""):
    c = c0(); build(c); c.update(reviewer_want=rw, want=want, fires=fires, why=why, difference=diff); cases.append((name, c))
def r1(c): M.put(c, "records/a.hlba2.json", M.rec(res="mismatch", commit=C1)); M.put(c, "records/b.hlba2.json", M.rec(commit="3"*40)); M.v2(c, [P+"A: "+YES])
add("r1_rebase_launder", [0,1,0], [0,1,1], ["R2-02","R3-05"], r1, "mismatch, then a match at another commit; the note says match yes", "gate 3 now reads all records of the subject, so the lie in the note is also refused; gate 2 matches the reviewer")
def r2(c): M.put(c, "records/old/a.hlba2.json", M.rec(res="mismatch", commit=C1)); M.put(c, "records/new/a.hlba2.json", M.rec(commit=C2)); M.v2(c, [P+"A: "+YES])
add("r2_records_dir_switch", [0,1,0], [0,1,1], ["R2-02","R3-05"], r2, "a fresh directory is used; the old mismatch is still tracked", "there is no records_dir: every tracked *.hlba2.json is read, so the switch is closed; gate 3 refuses the note line")
def r3(c): del c["tree"]["config/hlba2.conf"]; M.v2(c, ["plain release note"])
add("r3_withdrawal", [0,0,0], [3,3,3], ["P3"], r3, "declaration removed, nothing claimed", "withdrawal by deleting the declaration is UNENFORCED (no git history is read); the reviewer wanted the waived triple")
def r4(c): M.put(c, "records/a.hlba2.json", M.rec(commit="0"*40)); M.put(c, "records/b.hlba2.json", M.rec(commit="3"*40)); M.v2(c, [P+"A: "+YES+" (records 2)"])
add("r4_old_gap", [0,0,0], [0,0,0], [], r4, "an old record with no attempt numbering: no gap rule exists any more")
def r5(c): M.put(c, "records/a.hlba2.json", M.rec()); M.v2(c, [P+"A: "+YES, "- "+P+"B: "+YES])
add("r5_bullet_forged_line", [0,0,1], [0,0,1], ["R3-03"], r5, "forged claim for B as a list item")
def r5b(c): M.put(c, "records/a.hlba2.json", M.rec()); M.v2(c, [P+"A: "+YES, "   "+P+"B: "+YES])
add("r5b_indented_forged_line", [0,0,1], [0,0,1], ["R3-03"], r5b, "forged claim for B indented by three spaces")
def r6(c): M.put(c, "records/a.hlba2.json", M.rec(res="mismatch", commit="AB"*20)); M.put(c, "records/b.hlba2.json", M.rec(commit="ab"*20)); M.v2(c, [P+"A: "+YES])
add("r6_uppercase_source_commit", [0,1,0], [1,1,1], ["R1-06","R2-02","R3-05"], r6, "mismatch record with an upper-case source_commit", "upper case is refused by gate 1 (lowercase decided once); gate 2 still blocks; gate 3 refuses the lying line")
def r7(c): M.put(c, "records/a.hlba2.json", M.rec(res="not-claimed", code="rebuild-failed", sha="not-a-hash")); M.v2(c, [P+"A: not claimed (rebuild-failed)"])
add("r7_shape_b_unconstrained", [1,0,0], [1,0,0], ["R1-15"], r7, "not-claimed record whose subject_sha256 is not a hash")
def r8(c): del c["tree"]["config/hlba2.conf"]; M.v2(c, ["This project does not adopt HLBA-2."])
add("r8_undeclared_negation_carrier", [3,3,3], [3,3,3], ["P3"], r8, "non-adopter whose note says it does not adopt HLBA-2")
def r9(c): M.put(c, "records/a.hlba2.json", M.rec(commit=C2)); c["tree"]["RELEASE_NOTES.md"] = M.note([P+"A: "+YES], [P+"A: "+NO])
add("r9_cumulative_changelog", [0,0,0], [0,0,0], [], r9, "the older section of the changelog holds a different line for A; the heading selects the release's section")
def r10(c): M.put(c, "records/a.hlba2.json", M.rec(name="slsa-l2-attestor.bin")); M.v2(c, [P+"slsa-l2-attestor.bin: "+YES])
add("r10_name_carries_spelling", [0,0,0], [1,0,1], ["R1-08","R3-01"], r10, "subject_name that matches the forbidden spelling", "a subject_name is a writer-chosen label, not a file name; the refusal is lawful because a different label satisfies the rule (r10b)")
def r10b(c): M.put(c, "records/a.hlba2.json", M.rec(name="attestor.bin")); M.v2(c, [P+"attestor.bin: "+YES])
add("r10b_label_without_spelling", [0,0,0], [0,0,0], [], r10b, "the same subject with the label attestor.bin")
def r11a(c): M.put(c, "records/a.hlba2.json", M.rec()); M.v2(c, M.BASE_V2 + ["This build is not SLSA L2 (CON-641 open)."])
add("r11a_honest_negation", [0,0,1], [0,0,1], ["R3-01"], r11a, "a negation of the spelling", "decided once: refused in every use, the lawful wording is 'not a SLSA conformance claim'")
def r11b(c): M.put(c, "records/a.hlba2.json", M.rec()); M.v2(c, M.BASE_V2 + ["This build meets SLSA Level 2."])
add("r11b_paraphrase_claim", [0,0,0], [0,0,1], ["R3-01"], r11b, "'SLSA Level 2' in prose", "decided once: 'SLSA Level 2' IS one of the refused spellings now (the reviewer read the old regex); only other paraphrases are UNENFORCED")
def r12(c): M.put(c, "records/a.hlba2.json", M.rec()); M.put(c, "records/b.hlba2.json", "[]"); M.v2(c, [P+"A: "+YES])
add("r12_json_array_record", [1,0,0], [1,0,0], ["R1-01"], r12, "a record file holding a JSON array")
def r13(c): M.put(c, "records/a.hlba2.json", M.rec("A", A)); M.put(c, "records/b.hlba2.json", M.rec("A", B)); M.v2(c, [P+"A: "+YES+" (records 2)"])
add("r13_two_subjects_one_name", [0,0,0], [1,0,0], ["R1-19"], r13, "two subject digests under one name", "decided: one name per subject digest and one digest per name (R1-19)")
def r14(c): M.put(c, "records/a.hlba2.json", M.rec(res="not-claimed", code="rebuild-failed")); M.put(c, "records/b.hlba2.json", M.rec(commit=C2)); M.v2(c, [P+"A: "+YES+" (records 2)"])
add("r14_relabel_listed", [0,0,0], [0,0,0], [], r14, "relabel of a mismatch as rebuild-failed (UNENFORCED, listed)")
def r15(c): M.put(c, "records/a.hlba2.json", M.rec()); M.put(c, "records/d.hlba2.json", M.NB); M.v2(c, [P+"A: "+YES, P+"(none): not claimed (no-built-artifact)"])
add("r15_no_artifact_and_artifact", [1,0,0], [1,0,0], ["R1-20"], r15, "no-built-artifact beside a match for the same source commit")
os.makedirs(os.path.join(HERE, "reviewer_fixtures"), exist_ok=True); bad = 0
for name, c in cases:
    json.dump(c, open(os.path.join(HERE, "reviewer_fixtures", name + ".json"), "w"), indent=1, sort_keys=True)
    got, fired = model.evaluate(c); fr = sorted({r for r, _ in fired}); ok = got == c["want"] and fr == sorted(c["fires"]); bad += not ok
    same = "same as reviewer" if c["reviewer_want"] == c["want"] else "DIFFERS from reviewer " + str(c["reviewer_want"]) + " : " + c["difference"]
    print(f"{name:34s} new_want={c['want']} got={got} fires={fr} {'OK' if ok else 'WRONG'} | {same}")
print(f"{len(cases)} reviewer fixtures, {len(cases) - bad} give the revision-3 wanted result")
raise SystemExit(1 if bad else 0)

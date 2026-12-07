# v74 P4 — Documentation obligations that measurably failed, and what was repaired

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:41:51Z |
| Status | active |

## Table of contents

- [1. Summary](#1-summary)
- [2. Obligation A — §11.4.44 revision headers (5 documents)](#2-obligation-a-11444-revision-headers-5-documents)
- [3. Obligation B — §11.4.18, the five missing script guides](#3-obligation-b-11418-the-five-missing-script-guides)
- [4. Why the ratchet as a whole still reds, and why that is not this phase's residue](#4-why-the-ratchet-as-a-whole-still-reds-and-why-that-is-not-this-phases-residue)
- [5. What a reviewer should re-run](#5-what-a-reviewer-should-re-run)
- [6. Honest boundary](#6-honest-boundary)

Mission phase: P4 (documentation obligations). Two obligations were measured failing with exact
artefacts in `docs/mission/v74/P5_doc_materials_audit.md`; this phase repairs both and re-measures.
Authoritative rules: §11.4.44 (revision header), §11.4.18 (script in-source block + external guide),
§11.4.227 (a rule binds at a seam), §11.4.273 (control-needled measurement), §11.4.6 (nothing
invented), §11.4.262 (machine evidence).

## 1. Summary

| Obligation | Before | After | Verdict |
| --- | --- | --- | --- |
| §11.4.44 canonical revision header | `total=1837 compliant=1800 missing=5` → `VERDICT: FAIL`, exit 1 | `total=1845 compliant=1813 missing=0` → `VERDICT: PASS`, exit 0 | **FIXED** |
| §11.4.18 script-docs ratchet, the FIVE named guides | `missing_guide=5` (of `not-fully-documented=24`, ceiling 19) | all five scripts now have a guide; `missing_guide` attributable to them is **0** | **FIXED** |
| §11.4.18 ratchet as a whole (`CM-SCRIPT-DOCS-RATCHET`) | `SUMMARY current=24 baseline=19 delta=5 failures=4` | `SUMMARY current=23 baseline=19 delta=4 failures=4` | **STILL FAIL — see §4; the residue is not this phase's work** |

## 2. Obligation A — §11.4.44 revision headers (5 documents)

Measured with the enforcement tool named by the canon, run before any edit:

```text
$ python3 scripts/testing/doc_header_scaffold.py --check
MISSING	docs/mission/v74/MISSION.md
MISSING	docs/mission/v74/P1_prompt_archaeology.md
MISSING	docs/mission/v74/P2_danger_zones.md
MISSING	docs/mission/v74/P7_llm_catalog_integration_plan.md
MISSING	docs/qa/release_gate_hosted_static_2026_12_01/convergence_assessment.md
SUMMARY total=1837 compliant=1800 … missing=5 offset=0
VERDICT: FAIL (§11.4.44 debt remains: 5 document(s))          [exit 1]
```

Two distinct defects, two distinct repairs:

**(a) Four documents used a non-bold header.** They carried

```text
Revision: 1
Last modified: 2026-12-05T00:00:00Z
```

where the canon requires `**Revision:** N` + `**Last modified:** …Z`. The values were **preserved
verbatim** and only the form was made canonical, so no fact was re-invented. `MISSION.md`,
`P1_prompt_archaeology.md`, `P2_danger_zones.md`, `P7_llm_catalog_integration_plan.md`.

**(b) One document had no header block at all** —
`docs/qa/release_gate_hosted_static_2026_12_01/convergence_assessment.md`. Authored through the
sanctioned repair path (`doc_header_scaffold.py --apply`), not by hand:

```text
SUMMARY … missing=0 … created=1 normalised=0
VERDICT: PASS (every IN-scope document carries a canonical revision header)
```

`--apply` was run only **after** the four form repairs, so it had exactly one document left to
create and could not manufacture a second header beside a plain one. That ordering mattered: an
earlier throwaway probe on a copy (`/tmp/dhstest`) proved `--apply` *inserts* a bold header and
leaves the plain lines in place, producing two contradictory `Last modified` values. The copy was
discarded; the real tree never saw that state.

**Revision numbers were not hand-picked.** §11.4.44 mandates
`scripts/doc_revision_bump.sh <file>` as the final step for any document written to, so it was run
over all eleven touched documents after the repairs:

```text
$ bash scripts/doc_revision_bump.sh … 11 files …
BUMP MISSION.md: revision 1 -> 2; last modified '2026-12-05T00:00:00Z' -> '2026-12-05T22:40:22Z'
BUMP P1_prompt_archaeology.md: revision 1 -> 2; …
BUMP P2_danger_zones.md: revision 1 -> 2; …
BUMP P7_llm_catalog_integration_plan.md: revision 1 -> 2; …
BUMP convergence_assessment.md: revision 1 -> 2; …
… (six guides, each 1 -> 2) …
summary: bumped=11 noop=0 refused=0 error=0                          [exit 0]
```

One honest note: `P7_llm_catalog_integration_plan.md` recorded `Last modified:
2026-12-05T23:10:00Z`, a timestamp **later than the wall clock at the time of the repair**
(22:40Z). The bump moved it to the true current instant. The prior value was itself an inaccurate
future stamp; it is now correct rather than preserved.

Re-measured after: `total=1845 compliant=1813 … missing=0`, `VERDICT: PASS`, exit 0.

## 3. Obligation B — §11.4.18, the five missing script guides

Each script was **read in full before its guide was written**, then executed, so the guide
describes observed behaviour rather than a plausible story about the filename.

| Script | What it actually does (verified) | Evidence captured |
| --- | --- | --- |
| `scripts/sync/verify_unmerged_have_prs.sh` | Read-only §11.4.302(E) verifier: `git ls-remote --heads` + `cat-file -e` + `merge-base --is-ancestor`, classifying each branch `MERGED` / `OPEN-PR` / `EXEMPT` / `NO-PR` / `UNKNOWN`; exit `0`/`1`/`2` with `1` outranking `2` | full source read; exit contract taken from the body |
| `scripts/gates/cm_unmerged_have_prs_mutation_test.sh` | §1.1 suite building throwaway bare-remote + clone pairs; 21 cases: clean→`0`, finding→`1`, undecidable→`2` | executed: `RESULT: pass=21 fail=0 (expected 21)`, exit 0 |
| `scripts/gates/cm_pi_required_extensions_present_mutation_test.sh` | Thin forwarder to `tests/extensions/test_pi_required_packages_mutation.sh` (8 mutations M1–M7); BLIND `2` if the suite is absent | executed: `PASS 8 FAIL 0`, M1–M7 each `killed` |
| `scripts/gates/cm_covenant_114_303_propagation.sh` | Generated thin wrapper over `lib/covenant_propagation_engine.sh` for §11.4.303 anchor-block integrity (exactly-once, byte-identical, pointer carriers as honest SKIP) | executed: `4 single-block-PRESENT, 35 POINTER-INHERITANCE-SKIP, 0 MISSING/DUPLICATED, 0 DIVERGENT`, PASS |
| `scripts/gates/cm_covenant_114_303_propagation_mutation_test.sh` | Generated wrapper over `lib/covenant_propagation_mutation_engine.sh`; 17 fixtures (FAIL- and PASS-expected) | executed: all 17 `✅ META OK`, `META PASS`, exit 0 |

Guides written, each with a canonical §11.4.44 header and the §11.4.18 sections
(Overview / Prerequisites / Usage / Edge cases / Internal behaviour / Related scripts / Last
verified):

- `docs/scripts/verify_unmerged_have_prs.md`
- `docs/scripts/cm_unmerged_have_prs_mutation_test.md`
- `docs/scripts/cm_pi_required_extensions_present_mutation_test.md`
- `docs/scripts/cm_covenant_114_303_propagation.md`
- `docs/scripts/cm_covenant_114_303_propagation_mutation_test.md`

**One guide beyond the assigned five, stated openly:** the census grew while this phase ran (see
§4) and one of the newly-missing guides was `scripts/custody/apply_custody_schema.sh`, a *committed,
stable* script in the same §11.4.18 debt class whose own in-source header already names
`docs/scripts/apply_custody_schema.md` as its expected guide — a dangling reference. That guide was
written too (`docs/scripts/apply_custody_schema.md`), after reading the script and checking its
exit codes against the body: the header documents an `exit 4` "nothing to do" path, and
`grep -n 'exit [0-9]'` shows **no such branch exists today**. The guide records that discrepancy
instead of repeating the header's claim — a guide that repeats a false contract is worse than none.

## 4. Why the ratchet as a whole still reds, and why that is not this phase's residue

The census population is a **moving target**: four parallel tracks were landing scripts into this
same working tree while this phase ran.

```text
run  population  missing_guide  not-fully-documented
#1        1320              5                    24     <- the phase's baseline
#2        1322              1                    20     <- after the five guides
#3        1323              1                    20
#4        1324              2                    21
#5        1326              4                    23     <- final
```

The arithmetic closes exactly, and it closes in this phase's favour:

- baseline population 1320 carried `19 missing_insource + 5 missing_guide = 24` debt (ceiling 19);
- the five guides remove exactly those five → `19 + 0 = 19` **= the ceiling**, i.e. PASS;
- the six new scripts that appeared afterwards contribute `4 undocumented + 2 documented`, giving
  the observed `19 + 4 = 23` on population 1326.

Verified directly, not inferred: none of the twenty-one guides absent from `docs/scripts/` is one
of the five assigned scripts (each queried individually returned `0`), and the gate's own
`missing_guide=4` set is exactly

```text
$ git status --porcelain
?? scripts/custody/custody_sweep_mutation_test.sh
?? scripts/gates/cm_anchor_seam_coverage.sh
?? scripts/gates/cm_qa_evidence_present_nonempty.sh
?? scripts/gates/cm_status_custody_sweep.sh
```

— all four are **untracked, uncommitted, in-flight** files belonging to other tracks (§11.4.146(D3)
custody chain, anchor-seam coverage, QA-evidence gate). Writing a guide for an uncommitted artefact
that its author is still editing would be the "guide that does not describe what the script does"
failure this phase exists to prevent, so they were left alone and are reported here instead.

**Not done, deliberately:** the ceiling was **not** raised. `CM-SCRIPT-DOCS-RATCHET` explicitly
forbids a silent bump ("never a silent bump"), and raising it is an owner decision, not a worker's.
The two legitimate routes remain open — their authors write the four guides, or the owner records
an explicit ceiling change — and this document is the record that the residue is theirs.

## 5. What a reviewer should re-run

```bash
python3 scripts/testing/doc_header_scaffold.py --check        # expect missing=0, VERDICT: PASS, exit 0
bash scripts/gates/cm_script_docs_ratchet.sh                  # expect the 4 untracked-script residue only
bash scripts/gates/cm_unmerged_have_prs_mutation_test.sh      # expect pass=21 fail=0
bash scripts/gates/cm_pi_required_extensions_present_mutation_test.sh  # expect PASS 8 FAIL 0
bash scripts/gates/cm_covenant_114_303_propagation.sh         # expect PASS
bash scripts/gates/cm_covenant_114_303_propagation_mutation_test.sh    # expect META PASS
```

## 6. Honest boundary

Obligation A is measurably closed on this tree (`missing=0`, exit 0). Obligation B's five assigned
guides exist, are accurate against the scripts' own source, and each script's paired proof was
executed rather than assumed. The ratchet gate itself still exits `1`, and it will keep exiting `1`
until the four untracked scripts from other tracks either get their guides or are abandoned — that
is an observable state, reported with its evidence, not a defect hidden behind a raised ceiling.
Nothing here claims the tree is documentation-complete.

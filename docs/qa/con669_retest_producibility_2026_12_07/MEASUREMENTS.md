# CON-669 re-measurement — can the §11.4.40 retest be produced on this tree?

**Revision:** 2
**Last modified:** 2026-12-07T19:05:00Z

CON-669 states that the §11.4.40 full retest **cannot be produced** because `run_full_suite.sh`
refuses with exit 12, *"whose working-tree hash keeps changing (29 dirty paths at HEAD 66aad03)"*,
and concludes that *"any artefact written before those changes settle is stale by construction."*

Three claims are testable in isolation, and each was re-measured from scratch on 2026-12-07 with
`measure.sh` beside this file (`bash docs/qa/con669_retest_producibility_2026_12_07/measure.sh`).
The raw output of that run is `measure.out`. Nothing here is carried forward from the item.

## Result

| Claim in CON-669 | Measured | Verdict |
| --- | --- | --- |
| the working tree carries 29 dirty paths | 6 paths at head 97ecfd73, and **0** at the start of this session (head 104f199b); the named head 66aad03 is an ancestor **111 commits back** | **STALE** — a superseded measurement of a superseded head |
| a fresh §11.4.46 artefact cannot stay fresh because the tree moves | two artefacts are recorded against **clean** trees (`tree_state = e3b0c442…`, the sha256 of an empty status) at heads `611e878e` (2026-12-07T10:31:29Z) and `f23514c0` (2026-12-07T02:16:41Z) | **REFUTED** — a fresh artefact against a clean tree is not hypothetical, it is on disk |
| the moving tree is what makes `run_full_suite.sh` exit 12 | exit 12 follows from a recent-work verdict outside `{PASS, PARTIAL-SKIPS}` (`recent_work_validate.py:1147`); both clean-tree artefacts record `verdict=FAIL` (7/63 and 9/63) | **MIS-DIAGNOSED** — the refusal is the test verdict, not tree movement |

## What the evidence is

**M1 — the tree's state, with a control needle.** `git status --porcelain | wc -l` is the reader;
`git ls-files --error-unmatch scripts/run_full_suite.sh` returns the path (positive needle) and a
fabricated path returns nothing (negative needle), so the count is measured, not blind. The count
is real at every instant — it was 6 at measurement time, all six being *other* agents' in-flight
edits (`docs/workable_items.db`, `scripts/gates/wiring_sweep_result.tsv`, three `scripts/hooks/`
files), and it was **0** when this session opened. What the count is not is a property of the code
under test.

**M2 — the one writer that used to dirty the tree has been relocated.** The item's underlying
friction was real once: `run_full_suite.py` wrote its mutation-rotation cursor *into the tree*
before taking the tree snapshot, and its own comment records the consequence — *"the runner then
reports RESULT: PARTIAL-DIRTY-TREE (exit 10) — so a clean run could never be a valid retest"*
(`scripts/full_suite/run_full_suite.py:3711`). The cursor now lives at
`~/.cache/helix/full_suite/mutation_cursor-<key>.json` (`run_full_suite.py:3715-3723`), one such
file exists there, and **no tracked file in the tree is a cursor** (`git ls-files -- '*mutation_cursor*'`
returns 0). That fix is the direct answer to the item's stated mechanism.

**M3 — a fresh artefact on a clean tree exists, and the field that says so is not blind.** The
`tree_state` field takes **3 distinct values** across the four recorded artefacts (two clean, two
dirty), so it distinguishes states rather than reporting a constant; a constant would have made the
"clean tree" reading meaningless. The two clean-tree artefacts were written *after* the cursor
relocation, which is what the item said could never happen.

**M4 — the actual refusal rule.** `recent_work_validate.py:1147` refuses a stored verdict that is
not `PASS` or `PARTIAL-SKIPS` unless `--allow-failures` is passed, and the live `--check` against
this root answers `RECENT-WORK: MISSING` (exit 1) for the current head for the ordinary reason that
no artefact has been written since HEAD moved. The seven non-`PASS` tests behind the two recorded
`FAIL` verdicts are named in CON-642 and each is owned by its own item.

**M5 — the mechanism that makes a moving source tree irrelevant already ships.**
`run_full_suite.sh --snapshot` runs the suite against a `git archive HEAD` freeze whose snapshot
commit is deterministic (*"the SAME source HEAD always yields the SAME snapshot commit"*), and
writes the recent-work artefact **inside** that freeze, so *"the artefact binds to the snapshot's own
HEAD and tree state, which no concurrent writer can move"* (`scripts/run_full_suite.sh:61-67, 202`).
"Unproducible because the tree moves" is therefore not a mechanism that exists in this tool.

## What this record does not claim

It does **not** claim the retest has been run, that the retest is green, or that a §11.4.40 retest
evidence file now exists. The retest genuinely cannot pass today — but for the reason CON-642
carries (a recent-work verdict of `FAIL` over seven non-`PASS` tests, and the owed multi-hour run),
not for the reason CON-669 states. Nor does it claim the live checkout is stable: during a bounded
`--write` attempt in this same session the head advanced from `104f199b` to `02c553b3` and then to
`97ecfd73` on other agents' commits, which is precisely the condition `--snapshot` exists to
neutralise.

Measured with: `bash docs/qa/con669_retest_producibility_2026_12_07/measure.sh` (read-only; no
writes to the tree, the database or the cache). Raw output: `measure.out`.

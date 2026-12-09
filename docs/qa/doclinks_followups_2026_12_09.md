# Doc-links vehicle: follow-ups to file (review rounds 1 and 2)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T16:30:00Z |
| Status | active |

These are findings from the independent reviews of the doc-links vehicle (CM-DIR-INDEX-LISTS-EVERY-DOC,
§11.4.212). The vehicle does not fix them. Each one needs its own tracked item, filed through the
workable-items engine (§11.4.202, §11.4.302). No ids are allocated here: the engine assigns them.

## FU-1 (review round 2, N7): 15 documents whose fenced block never closes

- **Scope.** A fence is "closed" by a line that carries an info string, such as ` ```bash `. Under
  CommonMark, and on GitHub, such a line does not close the fence. Everything after it renders as code,
  and any link there is not a link.
- **Measurement.** On the tree of this vehicle, the review's `unclosed.py` instrument lists these
  documents (open line, then links swallowed after it):

| Document | Fence opens at line | Links after |
| --- | --- | --- |
| `docs/multi_subscription/EXTENSION_OWNERSHIP.md` | 39 | 1 |
| `docs/scripts/retrieval_bench.md` | 44 | 0 |
| `docs/scripts/host_guard.md` | 67 | 0 |
| `docs/scripts/fc_entry.md` | 56 | 0 |
| `docs/scripts/sync_wizard_ui_block.md` | 57 | 0 |
| `docs/qa/codegraph_lumen_2026-12-05/README.md` | 127 | 0 |
| `docs/qa/codegraph_lumen_2026-12-05/APPLY.md` | 25 | 0 |
| `docs/qa/con034_con036_con047_con066_2026_12_06/CON-066.md` | 22 | 0 |
| `docs/mission/v77/SPEC002_READY.md` | 21 | 0 |
| `docs/mission/v77/RISKS_NEW.md` | 27 | 0 |
| `docs/mission/v77/UNBUILT_PROMISES.md` | 39 | 0 |
| `docs/mission/v77/FORGOTTEN.md` | 63 | 0 |
| `docs/mission/v77/TEST_COVERAGE.md` | 18 | 0 |
| `docs/mission/v77/SPECKIT_STATE.md` | 34 | 0 |
| `docs/mission/v77/LLM_CATALOG_STATE.md` | 42 | 0 |

- **Cause.** The reviewer attributes it to commit `10c6110a`, "polish: fence language … (MD040)", which
  added the info string to the closing line as well as the opening one. That attribution is
  UNCONFIRMED by this vehicle.
- **Effect today.** The gate reads these documents as CommonMark does, so a link inside a swallowed
  region does not count. One real link is affected: `msub-identity-defect.md` in
  `EXTENSION_OWNERSHIP.md`.
- **Acceptance.**
  - Each closing line is a bare fence.
  - A guard refuses a fence-closing line that carries an info string.
  - The instrument reports 0.

## FU-2 (review round 2, N8): the vehicle has no Roadmap item

- The commits carry `Roadmap-Item: UNFILED - owed`, which is not an item id (§11.4.293(A)).
- CON-653 is the git-env census and does not fit.
- **Acceptance.** An item is filed for "CM-DIR-INDEX-LISTS-EVERY-DOC gate and directory-index orphan
  links (§11.4.212)", and the landing names its id.

## FU-3 (review round 2, N10): `--quiet` together with BLIND

- **Status.** Closed in this vehicle by case Y4, which kills reviewer mutant RM13.
- **Why it is still listed.** So that its closure is recorded. No item is needed unless the review
  disagrees.

## FU-4 (round 1 and 2 hand-backs): the entrypoint gate still has its own link reader

- **Scope.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh` strips fenced code only. It does not
  use `scripts/lib/md_links.py`, so the forms that library handles are read differently by the two
  gates: comments, code spans, titles, reference links, percent-encoding and data-href.
- **Acceptance.** The entrypoint gate reads links through the shared library, with its paired mutation
  test extended.

## FU-5 (round 2 hand-back): sweep row CM-ZERO-FINDINGS-SWEEP-SELFTEST has no paired test

- **Scope.** On `main`, the row in `config/constitution_rules_sweep.tsv` has paired_test `-`. The
  sweep's CONST-035 anti-bluff check therefore fails. The failure predates this vehicle.
- **Acceptance.** The row names a real paired mutation test, and CONST-035 passes.

## FU-6 (round 1 and 2): link forms the shared reader does not read

- **Scope.** Indented (4-space) code blocks are not stripped. A destination containing a balanced
  `(...)` pair is not read. A reference definition with its destination on the next line is not read.
- **Measurement.** The review's census (2026-12-09) found 0 real instances of each, and each zero is
  backed by a control needle.
- **Acceptance.** The forms are read, or a guard refuses them in `docs/`.

## FU-7 (round 3): `--ratchet` erases the baseline file's history comments

- **Scope.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh --ratchet` rewrites the baseline file
  with three fixed comment lines and the new value. Every dated history comment is dropped. On
  2026-12-09 it dropped the 2026-12-07 "207 -> 18" note, which this vehicle restored by hand.
- **Acceptance.** The ratchet keeps the existing comment lines, appends a dated line, and a test
  covers it.

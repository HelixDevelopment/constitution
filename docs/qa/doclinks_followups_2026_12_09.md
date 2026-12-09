# Doc-links vehicle: follow-ups to file (review rounds 1 to 4)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T20:00:00Z |
| Status | active |

These are findings from the independent reviews of the doc-links vehicle (CM-DIR-INDEX-LISTS-EVERY-DOC,
§11.4.212). The vehicle does not fix them. Each one needs its own tracked item, filed through the
workable-items engine (§11.4.202, §11.4.302). No ids are allocated here: the engine assigns them.

**Why none is filed yet (named blocker).** The id allocator these items need has not landed on `main`. Until it does, no item can get a stable id, so the
vehicle's commits keep the trailer `Roadmap-Item: UNFILED - owed` and every entry below stays owed.
Each entry is written so it can be filed as-is once the allocator exists.

## FU-1 (review round 2, N7): 15 documents whose fenced block never closes

- **Scope.** 15 fences never close. In 14 of the documents the fence is "closed" by a line that
  carries an info string, such as ` ```bash `. Under CommonMark, and on GitHub, such a line does not
  close the fence. In 1 document (`docs/scripts/sync_wizard_ui_block.md`, fence at line 57) there is no
  closing line at all. In every case everything after the opening line renders as code, and any link
  there is not a link.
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

## FU-6 (round 1 and 2): link forms the shared reader does not read (closed in round 4)

- **Scope.** Indented (4-space) code blocks are not stripped. A destination containing a balanced
  `(...)` pair is not read. A reference definition with its destination on the next line is not read.
- **Measurement.** The review's census (2026-12-09) found 0 real instances of each, and each zero is
  backed by a control needle.
- **Acceptance.** The forms are read, or a guard refuses them in `docs/`.
- **Status (round 4).** Closed in this vehicle. The round-4 reader (`scripts/lib/md_links.py`, one
  left-to-right pass in CommonMark block and inline order) reads all three forms. Cases
  `c01_indented_code` and `n12_tab_indented_code` (indented code), `c30_paren_dest` and
  `n20_dest_nested_parens` (balanced parentheses) and `c10_refdef_title` (its `[r3]` definition has the
  destination on the next line) in
  `scripts/lib/test_md_links_differential.py` pin each one against pandoc 3.11 `-f gfm`.

## FU-7 (round 3): `--ratchet` erases the baseline file's history comments

- **Scope.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh --ratchet` rewrites the baseline file
  with three fixed comment lines and the new value. Every dated history comment is dropped. On
  2026-12-09 it dropped the 2026-12-07 "207 -> 18" note, which this vehicle restored by hand.
- **Acceptance.** The ratchet keeps the existing comment lines, appends a dated line, and a test
  covers it.
- **Status (round 4).** Fixed in this vehicle. The writer now keeps every comment and blank line,
  drops only the old value line, appends `# <date>: ratchet <old> -> <new> (--ratchet)` and the new
  value, and replaces the file through a temporary file. Case T6 of
  `scripts/gates/cm_readme_doc_entrypoint_complete_mutation_test.sh` covers it: it failed on the old
  writer ("ratchet dropped the first history comment", rc=1) and passes on the new one, twice with
  identical output.

## F8 (round 3): CM-README-DOC-ENTRYPOINT-COMPLETE is too slow for the sweep

- **Scope.** The gate is registered as too slow for the rules sweep in
  `config/constitution_rules_sweep_unregistered.tsv` (line 110), so nothing runs it on a schedule. On
  the base of this vehicle it failed (61 found against a baseline of 18) and nobody noticed.
- **Acceptance.** Either the gate runs on a declared schedule and its result is read, or it is made fast
  enough for the sweep (for example by reading links through `scripts/lib/md_links.py`, which is FU-4)
  and its row moves into the registered sweep.

## Round 4 convergence assessment (§11.4.276(E))

- **Class.** Rounds 2 and 3 each found link forms the reader read differently from CommonMark, and each
  round fixed the reported instances one at a time. The class is "reader rules that diverge from
  CommonMark and GFM".
- **Structural change.** Round 4 replaced the reader instead of adding rules. It is one left-to-right
  pass: block structure first (containers, fences, HTML blocks, indented code, paragraphs), then
  reference definitions, then one inline pass (escapes, code spans, autolinks, raw HTML, the bracket
  stack). A fence inside an HTML comment (F3) falls out of the order and needs no rule of its own.
- **Ground truth.** A differential case set (`scripts/lib/test_md_links_differential.py`, 81 cases)
  stores the link set pandoc 3.11 `-f gfm` and markdown-it-py 3.0.0 produce for each case, checks the
  reader against the stored sets every run, and re-renders with both tools when they are installed
  (it prints `REFERENCE-SKIP` when they are not, never a pass from a stub).
- **Class enumeration.** All 16 F4 divergence classes map to cases. 15 are read as pandoc reads them.
  One (L1, an HTML comment that never closes) is a known limit, pinned by its own case so a change in
  behaviour is seen.
- **Reviewer mutants.** V1 to V12 are in the gate's mutation test: V5, V6, V8 and V12 verbatim, the
  others re-expressed because the code they edited was replaced. Each is killed by a named case.
- **Honest limit.** The new reader was written before the differential test, so this round does not
  show test-first order. The RED was captured afterwards, on the old reader at the vehicle's base: 35 of
  the differential cases fail there.

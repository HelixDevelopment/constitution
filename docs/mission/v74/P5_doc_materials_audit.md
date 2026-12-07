# P5 — Documentation and Materials Audit (machine evidence)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:09:06Z |
| Status | active |

## Table of contents

- [0. Verdict vocabulary used in this document (anti-bluff, §11.4.201)](#0-verdict-vocabulary-used-in-this-document-anti-bluff-114201)
- [1. Method and measurement window](#1-method-and-measurement-window)
- [2. Per-obligation table](#2-per-obligation-table)
- [3. Which obligations FAIL — exact missing artefacts](#3-which-obligations-fail-exact-missing-artefacts)
  - [3.1 §11.4.44 — 5 documents with no canonical revision header (FAIL)](#31-11444-5-documents-with-no-canonical-revision-header-fail)
  - [3.2 §11.4.18 — script documentation debt GREW by 5 (FAIL)](#32-11418-script-documentation-debt-grew-by-5-fail)
  - [3.3 §11.4.257 — three gates assert nothing (PASS-VACUOUS, not PASS)](#33-114257-three-gates-assert-nothing-pass-vacuous-not-pass)
  - [3.4 §11.4.257 — components with no user manual (content gap)](#34-114257-components-with-no-user-manual-content-gap)
  - [3.5 SQL not documented (1 of 5)](#35-sql-not-documented-1-of-5)
  - [3.6 Templates not documented (3 of 6 in `templates/`, no index)](#36-templates-not-documented-3-of-6-in-templates-no-index)
- [4. Obligations that are NOT-RUN (deferred gates) — never counted as PASS](#4-obligations-that-are-not-run-deferred-gates-never-counted-as-pass)
- [5. Cross-check corrections made during this audit (§11.4.273 / §11.4.6)](#5-cross-check-corrections-made-during-this-audit-114273-1146)
  - [5.1 My first revision-header scan reported 314 missing — it was a FALSE POSITIVE](#51-my-first-revision-header-scan-reported-314-missing-it-was-a-false-positive)
  - [5.2 Reachability moved during the window because the mission index landed concurrently](#52-reachability-moved-during-the-window-because-the-mission-index-landed-concurrently)
  - [5.3 The badge-row mismatch was real, then closed concurrently](#53-the-badge-row-mismatch-was-real-then-closed-concurrently)
  - [5.4 My independent `missing_insource` count (198) disagrees with the gate's (19) — the gate is authoritative](#54-my-independent-missing_insource-count-198-disagrees-with-the-gates-19-the-gate-is-authoritative)
- [6. What this means for P5's exit criterion](#6-what-this-means-for-p5s-exit-criterion)
- [7. Recommended next actions, cheapest-first](#7-recommended-next-actions-cheapest-first)

Mission phase: **P5 DOCS** (`MISSION.md`). Anchor scope: §11.4.44 / §11.4.45 /
§11.4.53 / §11.4.56 / §11.4.57 / §11.4.59 / §11.4.60 / §11.4.212 / §11.4.257 /
§11.4.258 / §11.4.227 / §11.4.262.

## 0. Verdict vocabulary used in this document (anti-bluff, §11.4.201)

| Verdict | Meaning |
| --- | --- |
| `PASS` | the gate RAN in this audit window and reported success **on a non-empty, control-proven scope** |
| `FAIL` | the gate RAN and reported failure; the failing artefacts are named |
| `PASS-VACUOUS` | the gate RAN and exited 0 **while asserting nothing** (its manifest is absent, so its declared scope is 0). This is **not** a PASS: an empty corpus is not a clean corpus (§11.4.201(6)). |
| `NOT-RUN` | the gate is **not implemented** (registered as a deferral in `scripts/gates/gate_ledger_deferrals.tsv`), or was not executed in this audit. A gate that was not run is never recorded as PASS. |

## 1. Method and measurement window

Measurement window: **2026-12-05T21:45Z – 2026-12-05T22:12Z** (`date -u` at close:
`2026-12-05T22:08:42Z`). Repo `main` @ `3be2181cc591`, two pre-existing
working-tree modifications (`scripts/hooks/spelling_battery_report.py`,
`scripts/work-items/remint_ids.py`) and in-flight untracked mission artefacts
that are **not** part of this audit's own edits.

Every row below cites the exact command and its own output summary. No gate
verdict in this document is inferred from another gate's verdict, from a
document, or from memory (§11.4.262). Gates whose ledger state is
`DEFERRED` are marked `NOT-RUN` even where the obligation's substance was
cross-checked by hand.

## 2. Per-obligation table

| # | Obligation | Gate (ledger state) | Verdict | Evidence (command → measured output) |
| --- | --- | --- | --- | --- |
| 1 | §11.4.44 revision header on every IN-scope doc | `CM-DOC-REVISION-HEADER-PRESENT` (**DEFERRED**, `OWED-GATE-192`); enforcement tool `scripts/testing/doc_header_scaffold.py --check` | **FAIL** | `total=1835 compliant=1798 missing=5 offset=0 exempt-noh1=32 stale-exempt=0` → `VERDICT: FAIL (§11.4.44 debt remains: 5 document(s))`, exit 1. No commit-seam hook exists: `git config core.hooksPath` empty, `.git/hooks` active hooks = 0. |
| 2 | §11.4.60 composite sync (every md twin fresh) | `cm_docs_composite_sync.sh` = `CM-DOCS-COMPOSITE-SYNC`, `CM-DOCS-EXPORT-SYNC`, `CM-ISSUES-SUMMARY-SYNC`, `CM-FIXED-SUMMARY-SYNC`, `CM-README-EXPORT-SYNC` (all **IMPLEMENTED**) | **PASS** | gate: `fixed-classes 6 present / 0 absent; Status fleet 2 file(s) · 9 check(s)` → PASS. Independent cross-check: 28 md↔sibling pairs on disk, **0 stale**; tracked siblings = 15 `.html`, 14 `.pdf`. |
| 3 | §11.4.45 per-domain integration `Status.md` | `CM-AF-INTEGRATION-STATUS-DOCS` (**DEFERRED**, `OWED-GATE-192`) | **NOT-RUN** | `git ls-files | grep '/Status\(_Summary\)\?\.md$'` = **1 pair** (`docs/codegraph/Status.md`, `docs/codegraph/Status_Summary.md`). Coverage of the 21 components in `docs/services/CAPABILITY_MATRIX.md` by Status docs is therefore 1/21 and is **unmeasured by any gate**. |
| 4 | §11.4.56 `Status_Summary` parity + two-audience | `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS`, `CM-STATUS-SUMMARY-TWO-AUDIENCE`, `CM-STATUS-SUMMARY-REVISION-HEADER` (**all DEFERRED**, `OWED-GATE-192`) | **NOT-RUN** (freshness half covered by row 2) | Only the freshness relation `Status_Summary.md ≥ Status.md` is mechanically checked (row 2, `docs/codegraph/` pair both `Dec 5 10:39`). The exists-for-every-Status, two-audience and revision-header legs have no seam. |
| 5 | §11.4.53 `Fixed_Summary` parity | `CM-FIXED-SUMMARY-SYNC` (**IMPLEMENTED** via `cm_docs_composite_sync.sh`) | **PASS** | `docs/Fixed_Summary.md` + `.html` + `.pdf` all present; composite gate covers the freshness relation (row 2). |
| 6 | §11.4.57 README doc-link section | `CM-README-DOC-LINK-SECTION-PRESENT`, `CM-README-DOC-LINK-ROWS-COMPLETE`, `CM-README-DOC-LINK-FRESHNESS` (**all DEFERRED**, `OWED-GATE-192`) | **NOT-RUN** (independent check below) | Independent: `grep -c doc-link-section README.md` = 2 (both markers present); 201 distinct relative `.md` links resolved from `README.md`, **0 dangling**. Rows-completeness and freshness remain unmeasured. |
| 7 | §11.4.59 README always-sync export | `CM-README-EXPORT-SYNC` (**IMPLEMENTED** via `cm_docs_composite_sync.sh`) | **PASS** | `README.md` mtime `Dec 5 21:19` < `README.html` / `README.pdf` mtime `Dec 5 22:24`. |
| 8 | §11.4.212 README reachability (orphans) | `cm_doc_reachability.sh` = `CM-DOC-REACHABILITY` (**IMPLEMENTED**) | **PASS** | Close measurement `2026-12-05T22:08:05Z`: `1970 in scope, 1970 reached, 0 orphan(s), 4775 edge(s)`, plus the gate's own control-needle statement. **Was 461.** See §5 for the two earlier measurements in the same window. |
| 9 | §11.4.257 user manual per component | `cm_user_manual_per_component.sh` = `CM-USER-MANUAL-PER-COMPONENT` (**IMPLEMENTED**) | **PASS-VACUOUS** | gate: `declared=0 fail=0` — `docs/manuals/MANIFEST.tsv` **does not exist**, so the gate asserts nothing. Independent content: **34** manuals in `docs/manuals/*.md` vs **21** components declared in `docs/services/CAPABILITY_MATRIX.md`; components with **zero** manual mention: `scheduled-work engine`, `label-sync`, `document export` (see §3.4). |
| 10 | §11.4.257 user guide per workflow | `cm_guide_per_user_workflow.sh` = `CM-GUIDE-PER-USER-WORKFLOW` (**IMPLEMENTED**) | **PASS-VACUOUS** | gate: `declared=0 fail=0` — `docs/guides/MANIFEST.tsv` **does not exist**. Independent content: **50** guides in `docs/guides/*.md` (+ `README.md` index = 51 files). |
| 11 | §11.4.257 FAQ per component | `cm_faq_from_real_questions.sh` = `CM-FAQ-FROM-REAL-QUESTIONS` (**IMPLEMENTED**) | **PASS-VACUOUS** | gate: `declared=0 fail=0` — `docs/faq/MANIFEST.tsv` **does not exist**. Independent content: **37** FAQs in `docs/faq/*.md` (+ `README.md` = 38 files). |
| 12 | §11.4.18 script docs ratchet (in-source block + `docs/scripts/<name>.md`) | `cm_script_docs_ratchet.sh` = `CM-SCRIPT-DOCS-RATCHET` (**IMPLEMENTED**) | **FAIL** | `population=1320 scripts`; `missing_insource=19 missing_guide=5 missing_both=0`; `TOTAL live=24 > ceiling=19`; failures: `TOTAL (+5)`, `missing_guide (5 > 0)`, `dir:gates (9 > 5)`, `dir:sync (1 > 0)`. `missing_insource` is exactly at its ceiling (headroom 0). |
| 13 | §11.4.258 diagram embedded-not-orphan | `cm_diagram_embedded_not_orphan.sh` = `CM-DIAGRAM-EMBEDDED-NOT-ORPHAN` (**IMPLEMENTED**) | **PASS** | `manifest=docs/diagrams/MANIFEST.tsv visited=2049 declared=15 fail=0` → PASS. Independent: all 15 declared diagrams are referenced from ≥1 other tracked doc (min refs = 1, `tracker_mirror_sequence` via `docs/diagrams/README.md`); all 15 contain a Mermaid block. |
| 14 | §11.4.258 the four diagram CLASSES (architecture / data-flow / state-machine / sequence) | `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE` (`OWED-GATE-001`), `CM-DATAFLOW-DIAGRAM-PER-SERVICE` (`OWED-GATE-018`), `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY` (`OWED-GATE-051`), `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW` (`OWED-GATE-049`) — **all DEFERRED** | **NOT-RUN** | Class inventory by Mermaid kind (`docs/diagrams/MANIFEST.tsv` ⋈ diagram bodies): architecture **1** (`architecture.md`), data-flow **1** (`data_flow.md`), state-machine **5** files (`extension_lifecycle`, `mode_detection`, `prompt_rotation_state`, `lifecycles`, `release_pipeline`), sequence **4** files (`agent_selection_sequence`, `tracker_mirror_sequence`, `lifecycles`, `release_pipeline`). **Accuracy vs live reality, per-service data flow, per-entity state machine and per-workflow sequence coverage are unmeasured by any gate.** |
| 15 | §11.4.259 badge row machine-derived + fresh | `cm_readme_badge_row_at_top.sh` (**PASS**), `cm_badge_machine_derived_source.sh` (**PASS**), `cm_readme_badges_match_computed.sh` (**PASS at close**) | **PASS** (after a transient **FAIL** in this window — §5.3) | row-at-top: `10 badge(s)`; machine-derived-source: `declared=9 fail=0`; match-computed at `22:09Z`: `README badge row is the computed row`, `source digest e6210185…` recorded by both `constitution_index.yaml` and `progressive/catalog.json`. |
| 16 | §11.4.227 governance gate-ledger custody | `cm_gate_ledger_ratchet.sh` = `CM-GATE-LEDGER-RATCHET` (**IMPLEMENTED**) | **PASS** | `LEDGER: unimplemented=0 baseline=0 fails=0` → `every named CM-* gate is implemented-or-deferred within the checked-in monotone-decrease baseline`. |
| 17 | §11.4.18 SQL definitions documented | no gate exists | **NOT-RUN** | 5 tracked `.sql`; **4** referenced from ≥1 doc; **1 undocumented**: `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` (see §3.5). |
| 18 | templates documented | no gate exists | **NOT-RUN** | 6 files in `templates/` + 12 other `*template*` files. `templates/` has **no `README.md` index**. 3 of the 6 have **zero** references anywhere in docs: `AGENTS.project.md.template`, `CLAUDE.project.md.template`, `Constitution.project.md.template` (`AGENTS.project.md.template` is referenced only by `tests/layout/test_templates_layout.sh`; the other two also by `scripts/install_constitution.sh`). |
| 19 | schemas documented | no gate exists | **NOT-RUN** (material present) | `docs/jev/calibration-state-schema.md` exists; `scripts/workable-items/schema.sql` + `schema_embed.sql` are referenced from `docs/manuals/workable_items_manual.md`, `docs/faq/workable_items_faq.md`. |

## 3. Which obligations FAIL — exact missing artefacts

### 3.1 §11.4.44 — 5 documents with no canonical revision header (FAIL)

Canon form is `**Revision:** N` + `**Last modified:** …Z` (bold). `total=1835,
compliant=1798, missing=5`:

| Document | Measured cause |
| --- | --- |
| `docs/mission/v74/MISSION.md` | header written as **`Revision: 1`** (not bolded) → does not match `^\*\*Revision:\*\*`; same for its `Last modified:` line |
| `docs/mission/v74/P1_prompt_archaeology.md` | same non-bold form (untracked, in flight) |
| `docs/mission/v74/P2_danger_zones.md` | same non-bold form (untracked, in flight) |
| `docs/mission/v74/P7_llm_catalog_integration_plan.md` | same non-bold form (untracked, in flight) |
| `docs/qa/release_gate_hosted_static_2026_12_01/convergence_assessment.md` | no revision block at all (tracked) |

Repair path exists and is unimplemented as a gate: `python3
scripts/testing/doc_header_scaffold.py --apply --root .` creates/normalises
headers; `--check` is the verdict. **No commit-seam hook invokes either**, so
the debt can only grow silently (`core.hooksPath` empty, 0 active hooks).

### 3.2 §11.4.18 — script documentation debt GREW by 5 (FAIL)

The ratchet is monotone-decreasing; live **24** vs checked-in ceiling **19**
(`docs/findings/script_docs_ratchet.tsv`), i.e. 5 new undocumented scripts
since the baseline. The 5 are all `missing_guide` (in-source header present,
no `docs/scripts/<name>.md`) — independently reproduced with the same
exclusion fence (`fixtures|fixture|testdata|golden|third_party`):

| Script | Missing artefact | Directory |
| --- | --- | --- |
| `scripts/gates/cm_covenant_114_303_propagation.sh` | `docs/scripts/cm_covenant_114_303_propagation.md` | gates |
| `scripts/gates/cm_covenant_114_303_propagation_mutation_test.sh` | `docs/scripts/cm_covenant_114_303_propagation_mutation_test.md` | gates |
| `scripts/gates/cm_pi_required_extensions_present_mutation_test.sh` | `docs/scripts/cm_pi_required_extensions_present_mutation_test.md` | gates |
| `scripts/gates/cm_unmerged_have_prs_mutation_test.sh` | `docs/scripts/cm_unmerged_have_prs_mutation_test.md` | gates |
| `scripts/sync/verify_unmerged_have_prs.sh` | `docs/scripts/verify_unmerged_have_prs.md` | sync |

This accounts exactly for the per-directory growth the gate reports:
`dir:gates 5 → 9` (+4) and `dir:sync 0 → 1` (+1).

### 3.3 §11.4.257 — three gates assert nothing (PASS-VACUOUS, not PASS)

`cm_user_manual_per_component.sh`, `cm_guide_per_user_workflow.sh` and
`cm_faq_from_real_questions.sh` all pass with `declared=0` because
`docs/manuals/MANIFEST.tsv`, `docs/guides/MANIFEST.tsv` and
`docs/faq/MANIFEST.tsv` **do not exist**. The content they were built to
police does exist (34 / 50 / 37 files), so the gap is the missing DATA, not
missing prose — and the gates cannot see any of it. The sibling diagram gate
documents this exact failure mode in its own header ("An absent or empty
manifest means 'nothing declared' and the gate passes vacuously — measured
2026-12-05, it was absent, so the gate checked nothing") and the reachability
gate refuses it (exit 2 BLIND on an empty corpus); these three do not.

### 3.4 §11.4.257 — components with no user manual (content gap)

`docs/services/CAPABILITY_MATRIX.md` declares **21** components. Components
with **zero** mentions across all 34 `docs/manuals/*_manual.md`:

- `scheduled-work engine` (`cmd/scheduled-work`, ports/REST/MCP/ACP, `SWQ_*` env)
- `label-sync` (Go + bash)
- `document export` (the `.md`/`.html`/`.pdf`/`.docx` export pipeline)

These have script-level guides at best (`docs/scripts/export_docs_formats.md`,
`docs/scripts/sync_upstreams.md`), which is the §11.4.18 obligation, not the
§11.4.257 user-manual obligation. Note `scheduled-work` is also the component
already tracked as broken on a fresh clone (`CON-643`).

### 3.5 SQL not documented (1 of 5)

`docs/research/improvements/constitution-production-readiness/schemas/programme.sql`
is referenced by no document. The other four are referenced:
`custody_schema.sql` + `custody_triggers.sql` (from
`docs/research/quality/solutions/`), `scripts/workable-items/schema.sql`,
`scripts/workable-items/cmd/workable-items/schema_embed.sql`.

### 3.6 Templates not documented (3 of 6 in `templates/`, no index)

`templates/` ships `AGENTS.project.md.template`,
`CLAUDE.project.md.template`, `Constitution.project.md.template`,
`helix-deps.yaml.template`, `workable-items-sync.yaml.template`, `docs_chain/`
— and **no `README.md`**. Doc-reference counts: `helix-deps.yaml.template` 2,
`workable-items-sync.yaml.template` 6, `docs_chain` 30, but the three
composed-governance templates **0** each. `AGENTS.project.md.template` is
referenced by exactly one file in the whole repo
(`tests/layout/test_templates_layout.sh`) and by no installer — worth
confirming it is still load-bearing (§11.4.124 investigate-before-remove)
rather than dead.

## 4. Obligations that are NOT-RUN (deferred gates) — never counted as PASS

| Gate | Deferral | Obligation it would enforce |
| --- | --- | --- |
| `CM-DOC-REVISION-HEADER-PRESENT` | `OWED-GATE-192` | §11.4.44 at the commit/build seam |
| `CM-AF-INTEGRATION-STATUS-DOCS` | `OWED-GATE-192` | §11.4.45 per-domain Status docs |
| `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` | `OWED-GATE-192` | §11.4.56 parity |
| `CM-STATUS-SUMMARY-TWO-AUDIENCE` | `OWED-GATE-192` | §11.4.56 page-1/page-2 format |
| `CM-STATUS-SUMMARY-REVISION-HEADER` | `OWED-GATE-192` | §11.4.56 revision header |
| `CM-README-DOC-LINK-SECTION-PRESENT` | `OWED-GATE-192` | §11.4.57 section + markers |
| `CM-README-DOC-LINK-ROWS-COMPLETE` | `OWED-GATE-192` | §11.4.57 every doc has a row |
| `CM-README-DOC-LINK-FRESHNESS` | `OWED-GATE-192` | §11.4.57 revision/last-modified freshness |
| `CM-README-DOC-ENTRYPOINT-COMPLETE` | `OWED-GATE-192` | §11.4.212 no-orphan generalisation |
| `CM-SCRIPT-DOCS-SYNC` | `OWED-GATE-192` | §11.4.18 at the commit seam (the ratchet covers growth, not per-commit sync) |
| `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE` | `OWED-GATE-001` | §11.4.258 class 1 accuracy vs live topology |
| `CM-DATAFLOW-DIAGRAM-PER-SERVICE` | `OWED-GATE-018` | §11.4.258 class 2 per-service coverage |
| `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY` | `OWED-GATE-051` | §11.4.258 class 3 per-entity coverage |
| `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW` | `OWED-GATE-049` | §11.4.258 class 4 per-workflow coverage |
| `CM-DOC-COLOR-GROUPING-DISCIPLINE` | `OWED-GATE-192` | §11.4.23 colour grouping |

`CM-GATE-LEDGER-RATCHET` reports `unimplemented=0` and PASS: every gate named
above is *accounted for* (implemented or deferred). Being accounted for is not
being enforced — that distinction is the whole content of rows 3–7 and 14.

## 5. Cross-check corrections made during this audit (§11.4.273 / §11.4.6)

These are recorded because a measurement that was wrong and then corrected is
evidence; a measurement that was never questioned is not.

### 5.1 My first revision-header scan reported 314 missing — it was a FALSE POSITIVE

An independent regex scan accepting only the **bold** form
(`^\*\*Revision:\*\*`) reported `1942 in scope / 1628 ok / 314 missing`. The
canon's own tool accepts **two** sanctioned shapes — bold and the table form
`| Revision | N |` (`doc_header_scaffold.py` `REV_TABLE` / `LM_TABLE`) — and the
tracked tracker files (`docs/Issues.md`, `docs/Fixed.md`,
`docs/CONTINUATION.md`) use the table form. Re-running my scan with BOTH shapes
gave `1785 ok / 34 missing`, and those 34 decompose exactly into the tool's
`missing=5` + `exempt-noh1=32` (minus 3 not-yet-created files) — i.e. the two
instruments now agree. **The authoritative number is 5, not 314.** The
instrument, not the corpus, was at fault.

### 5.2 Reachability moved during the window because the mission index landed concurrently

| Time | Instrument | Result |
| --- | --- | --- |
| ~21:50Z | `cm_doc_reachability.sh` | **FAIL** — 1 orphan (`docs/mission/v74/MISSION.md`) of 1964 in scope |
| ~21:55Z | `doc_reachability_report.py --check` | **FAIL** — 5 orphans, all `docs/mission/v74/` (1968 in scope: it walks the disk and counted the 4 untracked phase docs) |
| 22:08Z | `cm_doc_reachability.sh` | **PASS** — 1970 in scope, 1970 reached, **0 orphans** |

Between the first and last measurement `docs/mission/README.md` (the index the
root `README.md:737` links to) appeared, created by a concurrently running
mission phase. The obligation is satisfied **now**; the earlier FAIL was a real
observation of that moment, not an instrument error. Any future `P5` re-run must
re-measure rather than quote this row.

### 5.3 The badge-row mismatch was real, then closed concurrently

`cm_readme_badges_match_computed.sh` **FAILED** at ~21:45Z: README carried
`gates-227/227` and `mutation__tests-235` while the computed row was
`228/228` and `236`. Re-measured at `22:09Z`: **PASS**, README is the computed
row and both `constitution_index.yaml` and `progressive/catalog.json` record
the same source digest `e6210185…`. Recorded as a transient drift, closed
inside the audit window, not as a standing defect.

### 5.4 My independent `missing_insource` count (198) disagrees with the gate's (19) — the gate is authoritative

My leading-comment-block heuristic counts a different header shape than the
gate's AWK instrument (which has explicit `sh`/`py` modes and blank-line
semantics). The two instruments agree exactly on `missing_guide = 5` and on
the identity of those 5. Where they disagree, the shipped gate's number is
used and my number is not reported as a finding — a second instrument that
disagrees with the canonical one must be shown to be *right* before it can be
a finding, and I did not show that (§11.4.273).

## 6. What this means for P5's exit criterion

P5's exit criterion is "documentation, diagrams, SQL, templates all in sync".
Measured against that:

- **In sync (mechanically proven):** the 6 fixed export classes and the Status
  pair (row 2), the README export (row 7), the badge provenance (row 15), the
  governance gate ledger (row 16), the diagram manifest embedding (row 13),
  reachability (row 8).
- **Not in sync (proven FAIL):** §11.4.44 revision headers (5 documents) and
  the §11.4.18 script-doc ratchet (+5 over ceiling).
- **Unproven because no seam exists (NOT-RUN):** the four §11.4.258 diagram
  classes' *coverage and accuracy*, the §11.4.45/.56 Status-document
  obligations beyond freshness, the §11.4.57 row-completeness/freshness legs,
  and SQL/template documentation.

The honest statement is therefore: **P5 is not complete.** Two obligations are
provably failing and six are unmeasured. The unmeasured six are unmeasured
because their gates are registered deferrals, not because they pass.

## 7. Recommended next actions, cheapest-first

1. **Close the 5 header gaps** (`doc_header_scaffold.py --apply`) — 5 files,
   one command, removes the only §11.4.44 defect; then wire the check into the
   commit path so it cannot regrow (no hook exists today).
2. **Write the 5 missing script guides** — removes the whole §11.4.18 delta and
   returns `TOTAL` to its 19 ceiling without touching the ceiling.
3. **Create the three §11.4.257 manifests** (`docs/manuals/MANIFEST.tsv`,
   `docs/guides/MANIFEST.tsv`, `docs/faq/MANIFEST.tsv`) from the 34/50/37
   existing files, so the three gates stop passing vacuously. Alternatively make
   an absent manifest exit 2 BLIND, as the reachability gate does.
4. **Add manuals for `scheduled-work engine`, `label-sync`, `document export`**
   — the three capability-matrix components with zero manual coverage.
5. **Document `templates/`** — add `templates/README.md`, document the three
   composed-governance templates, and decide whether
   `AGENTS.project.md.template` is still load-bearing or dead.
6. **Document or retire `programme.sql`.**
7. **File the six unmeasured obligations as tracked items** with their deferral
   ids, so "no gate" is visible debt rather than an implied pass.

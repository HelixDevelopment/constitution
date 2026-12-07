# v77 Phase 1 — Documentation and materials completeness

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T12:40:49Z |
| Status | active |
| Status summary | Read-only discovery of what documentation and materials SHOULD exist against §11.4.257 and §11.4.258. 33 material classes measured; 12 have a concrete missing artefact. |
| Authority | §11.4.257 (manual/guide/FAQ per component), §11.4.258 (four diagram classes), §11.4.44 (revision header), §11.4.60/§11.4.65 (exports), §11.4.259 (badges), §11.4.6 (no guessing). |
| Scope | This repository only (`/home/milosvasic/Projects/constitution`), read-only apart from this file and its `.tsv` sibling. |
| Issues | Six blocking findings; see "Findings" below. |

Companion data: [`MATERIALS.tsv`](MATERIALS.tsv) — one row per material class, `kind<TAB>subject<TAB>expected<TAB>present<TAB>in_sync<TAB>evidence`.

Every figure below was measured on this checkout. Gates were RUN, not cited; where a gate passes I say whether it passes on real content or on an empty manifest, because that distinction is the single largest finding here.

## How to read `in_sync`

| Value | Meaning |
| --- | --- |
| `yes` | Present and current. |
| `partial` | Present for some subjects, absent for others; the absent ones are named. |
| `no` | Missing, or present but demonstrably not current. |
| `vacuous` | The gate reports success while asserting nothing real. |
| `draft` | Present and self-declared unverified by its own header. |

## What is in good shape (measured, not assumed)

- **The eight §11.4.60 export classes are genuinely in sync.** All six root classes plus the single Status/Status_Summary pair have `.html` and `.pdf` siblings with mtimes strictly newer than their `.md`; `scripts/gates/cm_docs_composite_sync.sh` returns 0 with `fixed-classes 6 present / 0 absent`.
- **The badge row exists at the top of `README.md`** (line 3, between the H1 and the seal image) and every value in it is computed by `scripts/badges/compute_badges.sh`, with provenance recorded in `docs/BADGES.md`. Badge gates for presence, closed colour vocabulary, machine derivation and self-validation all return 0.
- **Watchable supporting materials exist and are current:** `docs/services/CAPABILITY_MATRIX.md`, `docs/PRODUCTION_READINESS.md`, `docs/CLAIM_REALITY_LEDGER.md`, `docs/requests/history.md`, eight end-to-end tutorials, and an index `README.md` in each of `docs/manuals/`, `docs/guides/`, `docs/faq/`, `docs/diagrams/`.
- **Templates that exist are used.** All six files under `templates/` are referenced by 4–14 scripts/documents; the setup-prompt rotation has a live `latest.md` plus history and a guide describing the rotation.
- **All four §11.4.258 diagram classes exist and none is an orphan.** Architecture, data flow, state machine and sequence diagrams are all present as in-repo Mermaid, listed in `docs/diagrams/MANIFEST.tsv`, indexed by `docs/diagrams/README.md`, and the class gates plus `cm_diagram_embedded_not_orphan.sh` return 0.

## Findings — every missing artefact, concretely

### F1 (blocking) — the three §11.4.257 gates assert nothing: no manifests exist

`CM-USER-MANUAL-PER-COMPONENT`, `CM-GUIDE-PER-USER-WORKFLOW` and `CM-FAQ-FROM-REAL-QUESTIONS` each read a manifest that does not exist:

| Gate | Manifest | Gate result | Real files it asserts |
| --- | --- | --- | --- |
| `cm_user_manual_per_component.sh` | `docs/manuals/MANIFEST.tsv` — **ABSENT** | rc=0, "PASS — 0 declared component(s)" | 33 manuals |
| `cm_guide_per_user_workflow.sh` | `docs/guides/MANIFEST.tsv` — **ABSENT** | rc=0, "PASS — 0 declared workflow(s)" | 51 guides |
| `cm_faq_from_real_questions.sh` | `docs/faq/MANIFEST.tsv` — **ABSENT** | rc=3, "SKIP — 0 declared component FAQ(s)" | 36 FAQs |

This is the §11.4.201(6) FALSE-NULL shape: the instrument reads zero and the zero is reported as satisfaction. Two of the three gates report `PASS` on a repository whose manuals, guides and FAQs are asserted by nothing at all. §11.4.257 has therefore never been enforced here.

**Missing artefacts:** `docs/manuals/MANIFEST.tsv`, `docs/guides/MANIFEST.tsv`, `docs/faq/MANIFEST.tsv`, each declaring the real component/workflow set so the gates bite.

### F2 (blocking) — 10 live components have no manual, guide or FAQ whatsoever

Mapped by name and by synonym against the 56 directories under `scripts/`, these are referenced outside their own directory (3–23 references each) and carry zero operator documentation:

`amendment_log`, `audit`, `bench`, `catalog-engine`, `charts-engine`, `custody`, `doc_integrity`, `fastcycle`, `label-sync`, `scheduled-work-engine`.

**Missing artefacts (30 files):** `<component>_manual.md` under `docs/manuals/`, `<component>_guide.md` (or `_user_guide.md`) under `docs/guides/`, `<component>_faq.md` under `docs/faq/` for each of the ten.

### F3 (blocking) — 33 of 60 documentation subjects are incomplete triples

Only **27 of 60** subjects carry the full manual + guide + FAQ set. Named gaps:

- **Manuals missing (26 subjects that have a guide or FAQ):** `TIERED_CODE_RETRIEVAL_POLICY`, `agent_extensions_installer`, `agent_extensions_wiring`, `agent_stack`, `agent_stack_safe_defaults`, `guard_hook_registration`, `intake_lint`, `multiforge_release`, `pr_delivery`, `pr_delivery_landing`, `pr_delivery_task`, `provisional_verification_line`, `pyrightconfig`, `quick_start`, `release_publishing`, `releasing_a_project`, `remint_ids`, `security_hardening_scripts`, `setup_prompt_versioning`, `setup_script`, `shell_instrument_footguns`, `supported_git_providers`, `troubleshooting`, `update_script`, `validation`, `work_data_and_storage`.
- **Guides missing (9 subjects):** `agent_extensions`, `agent_extensions_wiring`, `agent_stack`, `agent_stack_policy`, `forge_tool`, `mechanical_tools`, `pr_delivery`, `release_engine`, `validation_harness`.
- **FAQs missing (23 subjects):** `TIERED_CODE_RETRIEVAL_POLICY`, `agent_extensions_installer`, `agent_stack_policy`, `agent_stack_safe_defaults`, `intake_lint`, `multiforge_release`, `pr_delivery_engine`, `pr_delivery_landing`, `pr_delivery_task`, `provisional_verification_line`, `pyrightconfig`, `quick_start`, `release_publishing`, `releasing_a_project`, `remint_ids`, `security_hardening_scripts`, `setup_prompt_versioning`, `setup_script`, `shell_instrument_footguns`, `supported_git_providers`, `troubleshooting`, `update_script`, `validation_harness`.

### F4 (blocking) — 70 scripts carry no §11.4.18 documentation, and the debt grew

`scripts/gates/cm_script_docs_ratchet.sh` returns 1:

- population 1635 scripts, fully documented 1565, **not fully documented 70** against a checked-in ceiling of 19;
- `missing_guide=65`, `missing_insource=9`, `missing_both=4`;
- per-directory debt: `gates` 55 of 744, `custody` 11 of 59, `testing` 1 of 23, `full_suite` 1 of 3, `audit` 1 of 2, `agent_extensions` 1 of 7.

The gate's own verdict is `RATCHET_EXCEEDED … §11.4.18 debt GREW`. **Missing artefacts:** 65 `docs/scripts/<name>.md` user guides (≥15 non-blank lines plus an H1), 9 in-source documentation blocks (≥5 header lines), and 4 scripts needing both.

### F5 (blocking) — every one of the 15 diagrams is `Status: draft`

All four §11.4.258 classes exist, and all 15 documents declare themselves unverified in their own header table (`| Status | draft |`). Coverage is also declared-only, not actual:

- **Architecture:** one file, and its `Scope` field limits it to "Helix Constitution installer, updater and extensions". `ARCHITECTURE_MANIFEST.tsv` declares five required elements — the gate verifies those five and nothing else.
- **Data flow:** 7 declared services out of 56 `scripts/` areas. The 49 undeclared areas have no data-flow view at all.
- **State machine:** 3 entities (workable-item, long-op, release) declared, though `extension_lifecycle.md`, `mode_detection.md`, `prompt_rotation_state.md` and `release_pipeline.md` also draw state machines that no manifest maps.
- **Sequence:** 2 workflows declared (agent-selection, tracker-outbound). No sequence diagram for install, update, release publish, PR delivery, Jev bootstrap or the gate sweep.
- **Derived-from-source: 0.** No script generates any diagram; the gates only assert that manifest-declared strings appear inside a Mermaid block, so a diagram cannot be drift-detected against the code it describes. `architecture.md` says so itself: "Reconciled with the scripts on 2026-10-29; not checked against a live run."

**Missing artefacts:** a diagram generator (or a per-diagram source-of-truth assertion) per class; a `docs/diagrams/` document per remaining `scripts/` area for the data-flow and state-machine classes; sequence diagrams for install, update, release publish, PR delivery, Jev bootstrap and the gate sweep; and a `Status: active` promotion for each of the 15 once verified.

### F6 (blocking) — README badges report a state that no longer holds

`scripts/gates/cm_readme_badges_match_computed.sh` returns 1:

| Badge | README says | Computation says |
| --- | --- | --- |
| Twins | `2/7 current` — red | `7/7 current` — green (`TWIN_DOCS=7`, `TWIN_DOCS_STALE=0`) |
| Readiness | `blocked` — red | `ready` — green |

Eight of ten badges are correct (Version, Anchors 316, Groups 12, Gates 347/347, Mutation 356, Progressive 316, Submodules 29/29). The two failure badges are stale in the pessimistic direction, which is still a §11.4.259(C) violation: the row is supposed to be computed, and it is not.

**Missing artefact:** a regenerated badge row — `bash scripts/testing/update_readme_badges.sh` followed by README twin regeneration **in the same commit**, so the Twins badge does not immediately go stale again.

### F7 (medium) — two divergent DDL sources for the workable-items database

- `scripts/workable-items/schema.sql` seeds `meta.schema_version = '4'` (line 379) and omits the `test_diary` table.
- `scripts/workable-items/cmd/workable-items/schema_embed.sql` seeds `'8'` (line 447) and creates `test_diary`.
- The live `docs/workable_items.db` reports `8`.

The manual documents this drift honestly (`docs/manuals/workable_items_manual.md`, lines 44–49: "Read `schema_embed.sql` when you need the truth"), so the divergence is disclosed rather than hidden — but the readable reference DDL is still wrong. **Missing artefacts:** `schema.sql` regenerated from the embedded DDL, or deleted in favour of it; plus an ERD / per-table schema reference document, since no `docs/schema/` tree exists and the only schema prose is one subsection of one manual.

### F8 (medium) — no pull-request or issue templates, while PRs are the declared delivery vehicle

`config/delivery.conf` declares §11.4.297 pull-request delivery for this repository (mode `pr`, author self-review, merge). There is no `.github/` directory at the repository root, therefore no `PULL_REQUEST_TEMPLATE.md` and no `ISSUE_TEMPLATE/`. Only third-party submodules (`submodules/skill-doctor`, `donespec`, `open_design`, `watch-skill`, `claude_toolkit/*`) ship templates, and those are not ours to change.

**Missing artefacts:** `.github/PULL_REQUEST_TEMPLATE.md` carrying at minimum the `Roadmap-Item:` trailer, the `Out-of-scope:` lines and the `Reproduction:` red/green evidence paths that §11.4.293 and §11.4.297 already require; `.github/ISSUE_TEMPLATE/` only if issues are opened on this repository rather than mirrored outward (§11.4.300).

### F9 (low) — only one component ships a Status document

`docs/codegraph/Status.md` (+ its `Status_Summary.md`) is the entire fleet: 1 of 56 live components. §11.4.45 requires a Status doc per non-trivial domain integration. The one instance is in sync, so the composite gate passes (`discovered Status fleet 2 file(s)`), which is again a manifest-shaped vacuity — the gate checks every Status doc that exists and none that should.

**Missing artefacts:** `docs/<domain>/Status.md` + `Status_Summary.md` pairs (with `.html`/`.pdf`) for the remaining non-trivial integrations.

### F10 (low) — wider document exports stay declared-stale

8 of 2300 `.md` documents under `docs/` have an `.html` sibling. `docs/context/doc_export.policy` deliberately scopes the export switch to the eight §11.4.60 classes, and 26 documents (mostly `docs/faq/`) self-declare `Twins | .html / .pdf not regenerated for this revision (honestly stale, §11.4.106(E))`. This is disclosed, not hidden, but it means manuals, guides and FAQs have no rendered twin at all.

**Missing artefact:** an operator decision on whether §11.4.65/§11.4.73 four-format export extends beyond the eight classes here; if it does, the 26 declared-stale twins plus the manuals/guides/FAQs need regeneration.

## Contradictions worth naming

- **A gate that passes and a gate that fails can describe the same repository.** `cm_docs_composite_sync.sh` passes while `cm_script_docs_ratchet.sh` and `cm_readme_badges_match_computed.sh` fail — the passing one is manifest-shaped (checks what exists), the failing two are population-shaped (check what should exist). Any future coverage claim must state which shape it is.
- **Two `PASS` results in this report are vacuous.** `CM-USER-MANUAL-PER-COMPONENT` and `CM-GUIDE-PER-USER-WORKFLOW` return 0 with `declared=0`. They are recorded here as `no`/`vacuous` in the TSV, not as satisfied.

## What a fresh session should do next

1. Create the three missing manifests (F1) — the cheapest change with the largest effect, because it converts two vacuous passes into real, failing gates.
2. Write the ten missing manual/guide/FAQ triples (F2) and the 33 named gaps (F3), manifest-first so the gates track the work.
3. Drain the §11.4.18 ratchet (F4), biggest directory first: `scripts/gates` 55 files.
4. Regenerate the badge row and README twins in one commit (F6).
5. Decide the diagram policy (F5): generate from source, or accept hand-maintenance and promote `draft` → `active` with a recorded reconciliation date.

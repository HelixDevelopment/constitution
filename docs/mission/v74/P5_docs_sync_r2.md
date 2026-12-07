# P5 — Documentation and Materials Sync, round 2 (machine evidence)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:53:18Z |
| Status | active |

## Table of contents

- [0. Verdict vocabulary (unchanged from round 1)](#0-verdict-vocabulary-unchanged-from-round-1)
- [1. Sync producers — measured before and after](#1-sync-producers-measured-before-and-after)
- [2. What was stale, and what regenerated](#2-what-was-stale-and-what-regenerated)
- [3. FINDING — the tracker §11.4.44 header is never bumped, and a manual bump is REGRESSED](#3-finding-the-tracker-11444-header-is-never-bumped-and-a-manual-bump-is-regressed)
- [4. Diagram materials (§11.4.258) — `PASS`](#4-diagram-materials-114258-pass)
- [5. SQL definitions and their doc coverage](#5-sql-definitions-and-their-doc-coverage)
- [6. Templates](#6-templates)
- [7. §11.4.18 script documentation debt — measured FAILING, then PAID](#7-11418-script-documentation-debt-measured-failing-then-paid)
- [8. Round 1's open ledger, re-measured](#8-round-1s-open-ledger-re-measured)
- [9. OUT-OF-SYNC ledger at close — 6 open](#9-out-of-sync-ledger-at-close-6-open)
- [10. Reproduce every number in this record](#10-reproduce-every-number-in-this-record)

Mission phase: **P5 DOCS** (`MISSION.md`), round 2. This record re-runs every sync
producer and every material check, reports what was stale, what was regenerated, and
what remains OUT OF SYNC with the exact fix. It continues
`P5_docs_sync_final.md` (round 1) and re-measures that record's 6-item open ledger.

Anchors in scope: §11.4.44 / §11.4.45 / §11.4.53 / §11.4.56 / §11.4.57 / §11.4.59 /
§11.4.60 / §11.4.212 / §11.4.257 / §11.4.258 / §11.4.18 / §11.4.201 / §11.4.262 /
§11.4.273.

## 0. Verdict vocabulary (unchanged from round 1)

| Verdict | Meaning |
| --- | --- |
| `PASS` | the producer/gate RAN in this window and succeeded on a non-empty, control-proven scope |
| `FAIL` | it RAN and failed; the artefacts are named |
| `PASS-VACUOUS` | it exited 0 **asserting nothing** (declared scope = 0). An empty corpus is not a clean corpus |
| `NOT-RUN` | no seam exists, or it was not executed. Never recorded as PASS |

Measurement window: `2026-12-06T10:35Z`–`10:53Z`. Host: this clone,
`/home/milosvasic/Projects/constitution`, HEAD `6880453a` at start.

**Concurrency disclosure (§11.4.6).** Another track wrote into this same clone while
this run was in flight. Measured, not inferred: `docs/Fixed.md` gained a `CON-037`
section (42 lines), `scripts/gates/lib/gate_env_census.py` (+88/−0) and
`scripts/gates/cm_wizard_ui_block_consistent_mutation_test.sh` changed, an untracked
`docs/mission/v74/P1_prompt_archaeology_r2.md` appeared, `docs/workable_items.db`
changed, and at `10:47:51Z` that track ran its own `sync db-to-md` + export. Two
consequences are reported rather than smoothed over: (a) the summaries advanced
`Issues_Summary 28 → 29` and `Fixed_Summary 21 → 22` **after** my first doc-link
write, so I re-ran the doc-link write and the export; (b) that track's sync
**reverted** my `docs/Issues.md` §11.4.44 revision bump — see §3, which is the
central finding of this record.

## 1. Sync producers — measured before and after

| Producer | Before (this window) | After | Verdict |
| --- | --- | --- | --- |
| `bash scripts/testing/sync_governance_twins.sh --check` | `governance twins current (6 document(s))`, rc 0 | same | `PASS` |
| `bash scripts/testing/sync_readme_export.sh --check` | `README.html is older than README.md` / `README.pdf is older…`, **rc 1** | `README exports current`, rc 0 | **STALE → FIXED** |
| `bash scripts/testing/update_readme_doc_links.sh --check` | `DRIFT: README.md would change (7 documents)`, **rc 1** | rc 0, 7 rows written | **STALE → FIXED** |
| `bash scripts/badges/compute_badges.sh --check` | `README badge row matches the computed row`, rc 0 | same | `PASS` |
| `bash scripts/testing/sync_issues_docs.sh --check` | **rc 1** — `Issues_Summary.md: STALE` (committed `**Revision:** 27`, DB renders `28`) | rc 0 after regeneration | **STALE → FIXED** |
| `bash scripts/gates/cm_docs_composite_sync.sh` | — | `PASS — 9 check(s)` | `PASS` |

Note on ordering, which the round-1 record and this run both confirm: the doc-link
edit rewrites `README.md`, so the **export must run after it**, and the badge row is
judged on **commit** time (`compute_badges.sh` reads `git log -1 --format=%ct`, not
mtime), so the badge row must be written **after** the export. I ran
`sync_issues_docs.sh --skip-formats` (badges → trackers → summaries) first, then the
doc-link write, then the single exporter, then re-verified badges.

## 2. What was stale, and what regenerated

1. **`docs/Issues_Summary.md` was stale versus the database** — one whole item row
   missing. The DB held `CON-653` (`Bug` / `Queued` / `High`, the git-env census
   drift item, written at `10:19:26Z`), while both `docs/Issues.md` and
   `docs/Issues_Summary.md` predated it. The summary's `Bug|Queued` cell read `131`
   where the DB renders `132` and `TOTAL 563` where the DB renders `564`.
   Regenerated: `docs/Issues.md` (the `CON-653` section appended) and
   `docs/Issues_Summary.md` (`263` → now carries the row).
2. **`README.md` doc-link rows were one revision behind** on both summaries
   (`Issues_Summary 26 → 27`, `Fixed_Summary 20 → 21`). Regenerated, then again after
   the concurrent track advanced them to `29` / `22`.
3. **`README.html` / `README.pdf` were older than `README.md`** — partly my own
   doc-link write, partly pre-existing: in `HEAD`, `README.md`'s last commit
   (`ct 1796553561`) is newer than `README.html`'s (`ct 1796550625`), i.e. the Twins
   badge was already reading one document stale. Regenerated both siblings.
4. **Badge row** — stage 0 of `sync_issues_docs.sh` refreshed it legitimately, because
   the item counts moved with `CON-653`. It is machine-derived in both directions and
   was re-verified after the export.

`docs/Fixed.md` and `docs/Fixed_Summary.md` were **up to date** at my first
measurement (`generate_summaries` reported `Fixed_Summary.md: unchanged (header
preserved)`); they changed afterwards only because of the concurrent track's own
`CON-037` closure.

## 3. FINDING — the tracker §11.4.44 header is never bumped, and a manual bump is REGRESSED

This is the most important measurement in this record, because it means the two
tracker documents cannot hold a correct revision header while `sync db-to-md` is the
writer.

- `docs/Issues.md` and `docs/Fixed.md` carry the **table** header form
  (`| Revision | 1 |`, `| Last modified | 2026-12-03T22:26:54Z |`). The §11.4.44
  scaffold accepts both forms (`REV_BOLD` and `REV_TABLE` in
  `scripts/testing/doc_header_scaffold.py`), and `scripts/testing/doc_revision_bump.sh`
  explicitly handles "73 bold, 204 table" documents — so the table form is a
  first-class §11.4.44 header, not an exemption.
- Their **content changed** in this window (`CON-653` appended to `Issues.md`;
  `CON-037` appended to `Fixed.md`) and the header did **not** move: both still read
  `Revision 1` / `2026-12-03T22:26:54Z`.
- I applied the §11.4.44-mandated remedy and it was **undone**:
  `bash scripts/testing/doc_revision_bump.sh docs/Issues.md` →
  `BUMP Issues.md: revision 1 -> 2; last modified '2026-12-03T22:26:54Z' -> '2026-12-06T10:40:49Z'`.
  At `10:47:51Z` the concurrent track's `sync db-to-md` rewrote the file and the
  header is `| Revision | 1 |` / `2026-12-03T22:26:54Z` again. **Measured regression
  2 → 1**, which §11.4.44 forbids in absolute terms ("monotonic positive integer,
  never reset, never skipped").
- **Root cause, located in source.** `reconcileRevisionHeader`
  (`scripts/workable-items/cmd/workable-items/export_revision.go`) is precisely the
  fix for this class — its own header documents a `Revision 8 -> 6` regression — but
  its regexes match only the bold form:
  `revisionLineRe = ^\*\*Revision:\*\*[ \t]*(\d+)[ \t]*$` and
  `lastModifiedLineRe = ^\*\*Last modified:\*\*.*$`. A table-form header matches
  neither, so no reconciliation happens and the frozen `doc_segments` "raw" header is
  replayed over the on-disk one.
- **Exact fix (NOT applied here).** Extend both regexes in `export_revision.go` to
  also accept the table form (`^\|\s*Revision\s*\|\s*(\d+)\s*\|$` and the
  `| Last modified | … |` row), preserving the matched form on write, with a Go test
  that reproduces the table-form regression (`export_revision_test.go` already has
  the bold-form fixture to model it on). This is an engine change and needs its own
  §11.4.224 TDD + §11.4.142 review, so it is reported, not patched here.
- Until it lands, `docs/Issues.md` and `docs/Fixed.md` should be expected to show
  `Revision 1`; re-bumping by hand is futile and produces churn, because the next
  `sync db-to-md` reverts it.

## 4. Diagram materials (§11.4.258) — `PASS`

- `docs/diagrams/MANIFEST.tsv` vs the files on disk: **15 declared / 15 present**,
  bidirectional set difference empty in both directions (`comm -23` and `comm -13`
  both produced no output). `README.md` is the index, not a diagram, and is correctly
  excluded by the manifest's own header.
- `bash scripts/gates/cm_diagram_embedded_not_orphan.sh` →
  `SUMMARY manifest=…/docs/diagrams/MANIFEST.tsv … visited=2098 declared=15 fail=0`
  then `PASS — 15 declared diagram(s) all exist and are embedded in the
  README-reachable doc graph`, **rc 0**, listing every diagram as `OK`.
- Note: the gate takes ~4 minutes (it walks 2098 reachable documents); the first
  invocation exceeded a 120 s bound and was re-run to completion.

## 5. SQL definitions and their doc coverage

**18 `.sql` files exist under the tree; 6 belong to this repository**, the other 12
to submodules (`submodules/anti_bluff`, `submodules/helixqa`,
`submodules/repo-qa`) and are that repository's own §11.4.18 debt, not this one's.
All 6 own files are referenced from documentation — measured with `--include="*.md"`
and a control needle (§11.4.273: a fabricated `custody_schema_FABRICATED_NEEDLE.sql`
returned nothing, so the instrument can report absence):

| File | `*.md` references | Substantive? |
| --- | --- | --- |
| `scripts/workable-items/schema.sql` | 24 | yes — `docs/manuals/workable_items_manual.md`, `docs/faq/…`, `docs/services/CAPABILITY_MATRIX.md`, `docs/diagrams/lifecycles.md`, `docs/diagrams/data_flow.md` |
| `scripts/workable-items/cmd/workable-items/schema_embed.sql` | 6 | yes — `workable_items_manual.md`, `workable_items_faq.md` |
| `scripts/custody/custody_schema.sql` | 9 | yes — `docs/scripts/custody_schema.md`, `apply_custody_schema.md`, `custody_sweep.md` |
| `docs/research/quality/solutions/poc/sol01_status_custody/custody_schema.sql` | 9 | yes — `SOL-01_status_custody.md`, the `docs/scripts/` trio |
| `docs/research/quality/solutions/poc/sol01_status_custody/custody_triggers.sql` | 4 | yes — `SOL-01_status_custody.md`, `PHASE4_REVIEW.md` |
| `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` | 2 | **no** — only the P5 audit-family prose (see §8, item 1) |

## 6. Templates

`docs/templates/` **does not exist** (nothing to audit in that class). The other two
locations hold **11 templates, all 11 referenced** from at least one source or doc, so
**no template is unreferenced**:

| Template | References | Reference kind |
| --- | --- | --- |
| `.specify/templates/tasks-template.md` | 4 | speckit skill + lifecycle material |
| `.specify/templates/plan-template.md` | 3 | speckit skill + lifecycle material |
| `.specify/templates/spec-template.md` | 2 | speckit skill |
| `.specify/templates/checklist-template.md` | 2 | `.claude/skills/speckit-checklist/SKILL.md` + P5 prose |
| `.specify/templates/constitution-template.md` | 1 | **P5 audit prose only** |
| `templates/CLAUDE.project.md.template` | 5 | `scripts/install_constitution.sh`, `tests/install/`, `tests/layout/` |
| `templates/Constitution.project.md.template` | 5 | `scripts/install_constitution.sh`, `tests/install/`, `tests/layout/` |
| `templates/workable-items-sync.yaml.template` | 15 | engine + docs |
| `templates/docs_chain/issues-sync.yaml` | 10 | docs-chain docs + tests |
| `templates/helix-deps.yaml.template` | 5 | manifest gate + guides |
| `templates/AGENTS.project.md.template` | 3 | **`tests/layout/test_templates_layout.sh` only** (+ P5 prose) |

There is still **no `templates/README.md` index** — that is round 1's ledger item 2,
still open (§8).

## 7. §11.4.18 script documentation debt — measured FAILING, then PAID

`bash scripts/gates/cm_script_docs_ratchet.sh` **FAILED** at the start of this window:

```
SUMMARY current=23 baseline=19 delta=4 failures=6
FAIL class='TOTAL'         reason=RATCHET_EXCEEDED (live=23 > ceiling=19)
FAIL class='missing_guide' reason=RATCHET_EXCEEDED (live=4 > ceiling=0)
FAIL class='dir:custody' (1), dir:fastcycle (7>6), dir:gates (6>5), dir:multitrack (1>0)
```

`--census-only` reported `population=1332 scripts | fully-documented=1309 | NOT fully
documented=23 (1.7%)` with `missing_insource=19 missing_guide=4 missing_both=0`, but
it names no files. Re-deriving the `missing_guide=4` set with the gate's own floor
(guide file present, ≥15 non-blank lines, ≥1 `# ` H1; scope = `scripts/**/*.sh|*.py`
minus `fixtures/`+`golden/`) reproduced **exactly 4**, which is the control that the
enumeration matches the instrument:

1. `scripts/custody/record_custody_pairs.sh`
2. `scripts/gates/cm_status_custody_sweep_mutation_test.sh`
3. `scripts/fastcycle/tests/test_replica_for_symlink_guard.sh`
4. `scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh`

All four are now **written** (`docs/scripts/<name>.md`, house shape: Overview /
Prerequisites / Usage examples / Edge cases / Internal behaviour / Exit codes /
Related scripts, each stating facts read from the script's own in-source block, plus
a §11.4.44 header), and all four are **indexed** in `docs/scripts/README.md` so none
is an orphan (§11.4.212).

Re-measured after the write:

```
SUMMARY current=19 baseline=19 delta=0 failures=0      # rc 0
missing_insource=19 <= 19  missing_guide=0 <= 0  missing_both=0
```

**`CM-SCRIPT-DOCS-RATCHET: PASS`.** The debt went DOWN, not into the ratchet file.

## 8. Round 1's open ledger, re-measured

| # | Round-1 item | Status now | Evidence |
| --- | --- | --- | --- |
| 1 | `programme.sql` cited only by audit prose | **OPEN** | its 2 `.md` references are `P5_doc_materials_audit.md` + `P5_docs_sync_final.md` |
| 2 | no `templates/README.md` index | **OPEN** | `ls templates/README.md` → No such file |
| 3 | 3 `templates/*.project.md.template` not cited substantively | **OPEN** | `CLAUDE`/`Constitution` have a real consumer (`install_constitution.sh`); `AGENTS` only `tests/layout/test_templates_layout.sh` |
| 4 | `.specify/templates/{checklist,constitution}-template.md` uncited | **PARTLY CLOSED** | `checklist` is now cited by `.claude/skills/speckit-checklist/SKILL.md`; `constitution-template.md` still P5-prose-only |
| 5 | 3 `MANIFEST.tsv` absent → 3 gates `PASS-VACUOUS` | **OPEN** | see §9 |
| 6 | §11.4.18 missing guides (`missing_guide=2` in round 1) | **CLOSED, and it had GROWN to 4** | §7 — gate now PASS |

Item 5 re-measured in full, because a green gate here is the exact bluff §11.4.201(6)
forbids:

```
CM-USER-MANUAL-PER-COMPONENT: SUMMARY … docs/manuals/MANIFEST.tsv declared=0 fail=0
  → PASS — 0 declared component(s) all have a complete user manual   (rc 0)
CM-GUIDE-PER-USER-WORKFLOW:   SUMMARY … docs/guides/MANIFEST.tsv  declared=0 fail=0  (rc 0)
CM-FAQ-FROM-REAL-QUESTIONS:   SUMMARY … docs/faq/MANIFEST.tsv     declared=0 fail=0  (rc 0)
```

`declared=0` while `docs/manuals/` holds **35**, `docs/guides/` **51** and
`docs/faq/` **38** documents. These are `PASS-VACUOUS`, not `PASS`.

## 9. OUT-OF-SYNC ledger at close — 6 open

| # | Artefact | What is out of sync | Exact fix |
| --- | --- | --- | --- |
| 1 | `docs/Issues.md`, `docs/Fixed.md` §11.4.44 header | table-form header never bumped, and a manual bump is **regressed** by the next `sync db-to-md` (§3) | extend `revisionLineRe` / `lastModifiedLineRe` in `export_revision.go` to the table form + a Go regression test (§11.4.224) |
| 2 | `docs/{manuals,guides,faq}/MANIFEST.tsv` | all three ABSENT → 3 gates `PASS-VACUOUS` over 35/51/38 documents | author the three manifests as DATA (`id<TAB>path`, no `--write` mode). **Warning an operator should weigh:** generating them turns three vacuous green gates into real assertions and will likely go RED on real content gaps — a gate-semantics change, so it is left as an explicit decision rather than done silently here |
| 3 | `templates/` | no `README.md` index for 11 templates | create `templates/README.md`: one row per template, purpose, placeholder list, consumer |
| 4 | `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` | 0 substantive doc references | a schema section in that programme's `README.md` (or a `docs/guides/` doc) describing its tables |
| 5 | `.specify/templates/constitution-template.md`; `templates/AGENTS.project.md.template` | cited only by audit prose, or only by a self-consumer test | cite both from `docs/guides/` (speckit + install); settle `AGENTS.project.md.template` by §11.4.124 if it has no consumer beyond the layout test |
| 6 | `docs/mission/v74/P1_prompt_archaeology_r2.md`, `docs/qa/con037_con038_con041_closure_2026_12_07/README.md` | 2 orphans — `CM-DOC-REACHABILITY` measured `FAIL — 2 orphan document(s) out of 2019 in scope; 2017 reached`. **Both are UNTRACKED files created by the concurrent track**, not by this round (`git status` shows `??` for each) | that track indexes them from a reachable index when its work lands. This record's own doc is NOT an orphan — it is linked from `docs/mission/README.md` |

**Fixed in this round: 4 stale producers/docs + 4 script guides + the ratchet gate.**
**Open at close: 6** (five documentation/material gaps that are this repository's, plus
the concurrent track's 2 unindexed files).

## 10. Reproduce every number in this record

```bash
bash scripts/testing/sync_governance_twins.sh --check                    # twins current (6)
bash scripts/testing/sync_readme_export.sh --check                       # README exports current
bash scripts/testing/update_readme_doc_links.sh --check                  # rc 0
bash scripts/badges/compute_badges.sh --check                            # row matches computed
bash scripts/gates/cm_docs_composite_sync.sh                             # PASS — 9 check(s)
bash scripts/gates/cm_diagram_embedded_not_orphan.sh                     # PASS 15 declared, fail=0
bash scripts/gates/cm_script_docs_ratchet.sh                             # PASS delta=0
bash scripts/gates/cm_script_docs_ratchet.sh --census-only               # population=1332 / 23 -> 19
bash scripts/gates/cm_user_manual_per_component.sh                       # declared=0 (VACUOUS)
bash scripts/gates/cm_doc_reachability.sh                                # 2019 in scope / 2017 reached / 2 orphans
# the §3 regression, in one line:
git diff docs/Issues.md | head -3 ; sed -n '5,6p' docs/Issues.md
```

Cross-references: `docs/mission/v74/P5_docs_sync_final.md` (round 1),
`docs/mission/v74/P5_doc_materials_audit.md` (opening audit),
`docs/mission/README.md` (this record's index entry),
`docs/scripts/README.md` (the 4 new guides are indexed there).

# P1 INTAKE — Workable-Items Census (v74)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:02:36Z |
| Status | active |

## Table of contents

- [1. Method — the project's own engine, not hand-reading](#1-method-the-projects-own-engine-not-hand-reading)
- [2. Control needle (§11.4.201(7)(b), §11.4.273) — the instrument is proven to see items](#2-control-needle-1142017b-114273-the-instrument-is-proven-to-see-items)
- [3. Count tables](#3-count-tables)
  - [3.1 By Status (engine `report --by-status`; identical to the raw dump)](#31-by-status-engine-report---by-status-identical-to-the-raw-dump)
  - [3.2 By Type](#32-by-type)
  - [3.3 By Type × Status (full matrix, raw dump)](#33-by-type-status-full-matrix-raw-dump)
  - [3.4 By Severity (normalised — two spellings `High`/`high` are both in the DB; a §11.4.15 vocabulary drift finding, reported in §8)](#34-by-severity-normalised-two-spellings-highhigh-are-both-in-the-db-a-11415-vocabulary-drift-finding-reported-in-8)
  - [3.5 Owner / actor (created_by, and assigned_to)](#35-owner-actor-created_by-and-assigned_to)
  - [3.6 Reproduction / investigation state (§11.4.294 vocabulary, present in this DB)](#36-reproduction-investigation-state-114294-vocabulary-present-in-this-db)
- [4. Cross-check against the Markdown trackers](#4-cross-check-against-the-markdown-trackers)
- [5. Classification results (headline numbers)](#5-classification-results-headline-numbers)
- [6. Detail lists](#6-detail-lists)
  - [6.1 (b) PROVISIONAL-DONE — 16 items (§11.4.290)](#61-b-provisional-done-16-items-114290)
  - [6.2 (c) + (d) + (e) — Reopened, Operator-blocked, and reopens_count > 0](#62-c-d-e-reopened-operator-blocked-and-reopens_count-0)
  - [6.3 (f) Done-claiming items with no registered guard (§11.4.146(D3) / §11.4.226)](#63-f-done-claiming-items-with-no-registered-guard-114146d3-114226)
- [7. Full not-terminal list — all 564 Issues-located items](#7-full-not-terminal-list-all-564-issues-located-items)
- [7.1 Appendix — complete registry dump, all 616 items](#71-appendix-complete-registry-dump-all-616-items)
- [8. Findings handed to P2 (found during the census; NOT fixed here)](#8-findings-handed-to-p2-found-during-the-census-not-fixed-here)
- [9. Evidence ledger](#9-evidence-ledger)
- [10. Honest boundary (§11.4.6)](#10-honest-boundary-1146)

**Phase:** P1 INTAKE
**Mission:** `docs/mission/v74/MISSION.md` (v74 Production-Readiness)
**Produced by:** P1 census worker (subagent)
**Source of truth:** `docs/workable_items.db` — sha256 `007921a16bc6f6aa5cf04fb9adac161a5ada355ef43d6020272f5497e423e28c`
**Repository HEAD:** `3be2181c`

## 1. Method — the project's own engine, not hand-reading

Per §11.4.93 the SQLite DB `docs/workable_items.db` is the authoritative
registry and every Markdown surface is generator output. The census was
produced with the project's own Go engine (`scripts/workable-items/workable-items`)
and read-only `sqlite3` queries over that same DB. No item was classified by
reading Markdown by hand.

| Step | Command | Result |
| --- | --- | --- |
| Engine integrity gate | `workable-items validate --db docs/workable_items.db` | exit 0 — `validate: OK — 616 items, all invariants satisfied` |
| Engine DB↔MD cross-check | `workable-items diff --db docs/workable_items.db --issues docs/Issues.md --fixed docs/Fixed.md` | exit 0 — `DB and Markdown are in sync (compared 616 Markdown item(s) against 616 DB item(s))` |
| Engine status roll-up | `workable-items report --db docs/workable_items.db --by-status` | TOTAL 616 (see §3) |
| Full row dump | `sqlite3 -separator <TAB> docs/workable_items.db "select atm_id,type,status,severity,<reopen count via item_history>,created_by,assigned_to,current_location,title from items"` | 616 rows |

**Ticket-id key (§11.4.54 EXTENSION land 2026-10-08):** the id key is per-project
DATA. This project's key is `CON` (not the corpus's default notation `ATM`).
Every id below is a real, stable `CON-NNN` workable-item id.

**Reopens count derivation (§11.4.55):** the DB carries no `reopens_count`
column; the count is computed as `count(item_history rows where
event_type='Reopened')` per `atm_id`. That is the only reopen signal the
registry holds.

## 2. Control needle (§11.4.201(7)(b), §11.4.273) — the instrument is proven to see items

No count in this document is asserted without the following needle results.

| Needle | Kind | Expectation | Observed | Verdict |
| --- | --- | --- | --- | --- |
| `CON-001` present in the DB dump | positive control | found | found (row 1 of the 616-row dump, title `speckit F-A: assert the REDUCED label in the PASS verdict line`) | **instrument sees items** |
| `CON-001` present in the rendered tracker | positive control | found | found in `docs/Issues.md` as `## CON-001 — speckit F-A: …` | tracker agrees |
| `CON-616` (highest id) present in the dump | positive control (range end) | found | found | dump is not truncated at the head |
| `CON-999999` (fabricated id) | negative control | not found | 0 rows | no false match |
| Engine `diff` item-pair count | positive control | non-zero, equals DB count | 616 Markdown vs 616 DB | engine's own instrument is not blind |
| Engine `validate` item count | positive control | non-zero | 616 items | registry not empty (an empty registry would be BLIND, never a PASS) |
| Guard-registry probe: `grep -rn guard_registry` | positive control | found where it exists | found at `submodules/anti_bluff/seams/status_custody/custody_schema.sql:29` (`CREATE TABLE guard_registry(`) | the probe CAN see a registry when one exists — so the ABSENT verdict in §6.3 is a real absence, not a blind instrument |

The `CON-999999` negative control and the `guard_registry` positive control are
the two halves required by §11.4.273: the instrument is proven to distinguish
present from absent before any zero is reported.

## 3. Count tables

### 3.1 By Status (engine `report --by-status`; identical to the raw dump)

| Status | Count | Location |
| --- | --- | --- |
| Queued | 503 | Issues |
| In progress | 41 | Issues |
| Completed (→ Fixed.md) | 24 | Fixed |
| Fixed (→ Fixed.md) | 22 | Fixed |
| Ready for testing | 16 | Issues |
| Implemented (→ Fixed.md) | 3 | Fixed |
| Obsolete (→ Fixed.md) | 3 | Fixed |
| Operator-blocked | 2 | Issues |
| Reopened | 2 | Issues |
| **TOTAL** | **616** | — |

### 3.2 By Type

| Type | Count |
| --- | --- |
| Task | 421 |
| Bug | 175 |
| Feature | 20 |

### 3.3 By Type × Status (full matrix, raw dump)

| Status | Type | Count |
| --- | --- | --- |
| Completed (→ Fixed.md) | Task | 24 |
| Fixed (→ Fixed.md) | Bug | 22 |
| Implemented (→ Fixed.md) | Feature | 3 |
| In progress | Bug | 19 |
| In progress | Feature | 1 |
| In progress | Task | 21 |
| Obsolete (→ Fixed.md) | Bug | 1 |
| Obsolete (→ Fixed.md) | Task | 2 |
| Operator-blocked | Task | 2 |
| Queued | Bug | 130 |
| Queued | Feature | 16 |
| Queued | Task | 357 |
| Ready for testing | Bug | 1 |
| Ready for testing | Task | 15 |
| Reopened | Bug | 2 |

### 3.4 By Severity (normalised — two spellings `High`/`high` are both in the DB; a §11.4.15 vocabulary drift finding, reported in §8)

| Severity (lowercased) | Count |
| --- | --- |
| low | 387 |
| medium | 177 |
| high | 43 |
| unset | 9 |

### 3.5 Owner / actor (created_by, and assigned_to)

| created_by | Count |
| --- | --- |
| Conductor | 145 |
| AI | 134 |
| Claude Opus 5.5 (filing subagent) | 86 |
| Claude Opus 5.5 (lander subagent) | 53 |
| (empty) | 52 |
| Claude | 33 |
| Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | 16 |
| Claude Opus 5.5 (fix-vehicle subagent) | 15 |
| AI (Claude Sonnet 5.5, fixu3) | 8 |
| AI (Claude Opus 5.5, fixu landing) | 6 |
| Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | 6 |
| Claude Opus 5.5 (full-suite fix subagent) | 6 |
| AI (Claude Opus 5.5, CON-031 landing) | 5 |
| Claude Sonnet 5.5 (fix-vehicle subagent) | 5 |
| AI (Claude Opus 5.5, CON-031 excluded-list investigation) | 4 |
| AI (Claude Opus 5.5, fixu2) | 4 |
| Claude Opus 5.5 (CON-030 round 8 lander subagent) | 4 |
| Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | 4 |
| Claude Sonnet 5.5 (fsfix6 lander subagent) | 4 |
| Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | 3 |
| Claude Sonnet 5.5 (fixu follow-up subagent) | 3 |
| AI (lander fu_c, Opus 5.5) | 2 |
| Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-minted by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | 2 |
| Claude Opus 5.5 (round-6 structural fixer subagent, vehicle/fix227) | 2 |
| Claude Opus 5.5 (round-7 structural fixer subagent, vehicle/fix227) | 2 |
| Claude Opus 5.5 (sync r11 fixer subagent) | 2 |
| Claude Sonnet 5.5 (lander subagent) | 2 |
| Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-applied by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-applied after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-applied at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | 1 |
| Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | 1 |
| Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | 1 |
| Claude Opus 5.5 (CON-030 round 8 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | 1 |
| Claude Opus 5.5 (cg117 subagent) | 1 |
| Claude Opus 5.5 (custody/host_guard structural round 3 subagent) | 1 |
| Claude Opus 5.5 (landing-preparer subagent) | 1 |
| Claude Sonnet 5.5 (fixer subagent, vehicle/fix227 round 3) | 1 |

`assigned_to` is empty on 585 of 616 items (30 `AI`, 1 named subagent) — the
registry is effectively un-assigned; there is no per-item owner split to report.

### 3.6 Reproduction / investigation state (§11.4.294 vocabulary, present in this DB)

| reproduction_state | Count |
| --- | --- |
| UNSET | 490 |
| reproduced-host-fixture | 64 |
| UNREPRODUCED | 48 |
| reproduced-live | 14 |

| investigation_state | Count |
| --- | --- |
| UNSET | 491 |
| root-cause-found-with-evidence | 68 |
| not-started | 50 |
| root-cause-unconfirmed | 4 |
| in-progress | 3 |

## 4. Cross-check against the Markdown trackers

| Surface | Count | Agreement |
| --- | --- | --- |
| `docs/Issues.md` item headings (`^## CON-NNN`) | 564 | equals DB items with `current_location=Issues` (564) — **MATCH** |
| `docs/Fixed.md` item headings (`^## CON-NNN`) | 52 | equals DB items with `current_location=Fixed` (52) — **MATCH** |
| sum of both trackers | 616 | equals DB total (616) — **MATCH** |

Heading-form note: the trackers use `## CON-NNN — <title>` (em dash, no
bracketed id). A first cross-check using the corpus's bracket form
`[CON-NNN]` returned 0 and was a false-null of my own instrument (§11.4.273);
it was corrected before any count was written here.

## 5. Classification results (headline numbers)

| # | Class | Count | Where |
| --- | --- | --- | --- |
| (a) | Not-terminal (all items whose `current_location=Issues`) | 564 | §7 full list |
| — | of which `Queued` | 503 | |
| — | of which `In progress` | 41 | |
| (b) | PROVISIONAL-DONE (§11.4.290 — `Ready for testing` **and** a `**Verification:** provisional` line) | 16 | §6.1 |
| (c) | `Reopened` status | 2 | §6.2 |
| (d) | `Operator-blocked` status | 2 | §6.2 |
| (e) | `reopens_count > 0` (from `item_history`) | 2 | §6.2 |
| (f) | Done-claiming items with **no registered regression guard** | 65 of 65 | §6.3 |

Definitions used, stated so the numbers are auditable:

- **Not-terminal** = `current_location = Issues`. Invariant verified: every
  Issues-located item carries a non-terminal status (`Queued`, `In progress`,
  `Ready for testing`, `Reopened`, `Operator-blocked`) and every
  Fixed-located item carries a terminal one (`Completed`, `Fixed`,
  `Implemented`, `Obsolete`) — 564 + 52 = 616, zero exceptions.
- **PROVISIONAL-DONE** (§11.4.290) = status `Ready for testing`/`In testing`
  **and** the item body carries the mandated `**Verification:** provisional`
  line. All 16 `Ready for testing` items carry it (verified per item, §6.1), and
  the tracker contains exactly 16 such lines — so PROVISIONAL-DONE = 16 and there
  is no unlabelled `Ready for testing` item.
- **Done-claiming** (for class f) = terminal `Completed`/`Fixed`/`Implemented`
  (49 items) **plus** PROVISIONAL-DONE (16 items) = 65. `Obsolete` (3 items) is
  excluded: obsolete claims supersession/removal, not that a defect was fixed.

## 6. Detail lists

### 6.1 (b) PROVISIONAL-DONE — 16 items (§11.4.290)

| ID | Type | Status | Owner (created_by) | Title |
| --- | --- | --- | --- | --- |
| CON-015 | Task | Ready for testing | Conductor | env census F-EC1: jq detection false negatives (variable, ${X:-jq}, array, function, trailing pipe) (implement |
| CON-016 | Task | Ready for testing | Conductor | env census F-EC2: surviving mutants E1 (yq\|gojq) and E5 ($'...' owner) (implemented, PROVISIONAL-DONE) |
| CON-043 | Task | Ready for testing | Conductor | frozen-evidence exclusion gate for the 64 oracle-baseline entries (implemented, PROVISIONAL-DONE) |
| CON-183 | Task | Ready for testing | Claude Opus 5.5 (lander subagent) | Mutation harness cannot see Part 4: test_consumer_required_helper.sh skips Part 4 when FC_HELPER_UNDER_TEST is |
| CON-184 | Task | Ready for testing | Claude Opus 5.5 (lander subagent) | fc_require_items id contract: a lowercase letter inside the prefix (AtM-5) is a usage error but no fixture ass |
| CON-185 | Task | Ready for testing | Claude Opus 5.5 (lander subagent) | L29 calls bad, not SKIP-with-reason, on a host with no UTF-8 locale that classes A-umlaut as [:upper:] (review |
| CON-186 | Task | Ready for testing | Claude Sonnet 5.5 (fixu follow-up subagent) | fixu landing review follow-ups M1, M2, M3: case 11c closure-by-location, runner guide acceptance wording, trac |
| CON-189 | Task | Ready for testing | Claude Opus 5.5 (lander subagent) | Case 11c pins no unknown-id-only stale row: reviewer mutant Y3 (drop stale += 1 for an unknown id) survives (f |
| CON-211 | Task | Ready for testing |  | Writer default patch set of codegraph_safe.sh follows the fk_index_patch.py registry default (one source of tr |
| CON-222 | Task | Ready for testing |  | CON-185 follow-up: a skipped L29 leg does not change the helper suite's result (reviewer mutants RV-E and RV-F |
| CON-223 | Task | Ready for testing |  | CON-185 follow-up: an ambient FC_L29_CANDIDATES value is honoured silently and can turn L29 into a SKIP |
| CON-224 | Task | Ready for testing |  | CON-183 follow-up: reviewer mutant RV-C (pwd -P in the consumer-root resolution) survives; add a symlinked con |
| CON-226 | Task | Ready for testing | Claude Opus 5.5 (lander subagent) | v73.4 release tooling: tag_and_release, derive release facts, render release entry, killpg guards (vehicle rel |
| CON-235 | Task | Ready for testing | AI (lander fu_c, Opus 5.5) | Full-suite runner: --accept-excluded-change replaces a symlinked excluded-set lock instead of refusing it |
| CON-265 | Task | Ready for testing | Conductor | CON-033 round 4 (structural): path-resolution and store-tier class fixed against a kernel oracle; the R4-CAP l |
| CON-513 | Bug | Ready for testing | AI | render_release_entry.py accepts DRAFT and placeholder text in manual keys (cut_date not checked as YYYY-MM-DD) |

### 6.2 (c) + (d) + (e) — Reopened, Operator-blocked, and reopens_count > 0

| ID | Type | Status | Reopens | Owner | Title |
| --- | --- | --- | --- | --- | --- |
| CON-091 | Task | Operator-blocked | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded X2: two orphan reference copies under scripts/fastcycle/lib/ diverge from the copie |
| CON-255 | Bug | Reopened | 1 | Claude | fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode pr |
| CON-257 | Bug | Reopened | 1 | Claude | review_record suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS (review R2-F3) |
| CON-263 | Task | Operator-blocked | 0 | Claude | CON-033 round 4: accept two excluded-lock rows (review_record_guard_analyzer.py, sweep_review_record |

**Top 10 by reopens_count.** There is no top 10: only **2** items in the entire
616-item registry have any recorded reopen event, each exactly once. The honest
distribution is:

| Rank | ID | reopens_count |
| --- | --- | --- |
| 1 | CON-255 | 1 |
| 1 | CON-257 | 1 |
| 3–616 | all 614 others | 0 |

Both reopen events are `by=AI`, `on_date=2026-12-04`, reason
`captured-evidence-contradicts`. **This is a signal-quality finding, not a
quality result**: §11.4.214 records that recurrences historically re-entered the
tracker as NEW ids, so a reopen counter of 2/616 is the *known-undercounted*
shape, not evidence that 614 items never failed after closure. §6.3 measures the
custody chain that would otherwise corroborate closure.

### 6.3 (f) Done-claiming items with no registered guard (§11.4.146(D3) / §11.4.226)

Measured in three layers, strongest first.

**(f-1) Registered guard registry — ABSENT (BLIND, not "all clear").**
The §11.4.146(D3) chain is: registry row keyed by the item's exact stable id →
executable registered guard → §11.4.115(F) RED+GREEN verdict pair →
class-matched evidence. In this project **no such registry exists**:

| Probe | Result |
| --- | --- |
| `sqlite3 docs/workable_items.db .tables` | `items, item_history, obsolete_details, operator_block_details, firebase_metadata, logic_groups, doc_segments, test_diary, test_diary_summary, repro_gate_exemptions, meta` — **no `guard_registry`, no `verdicts`** |
| `grep -rn "guard_registry"` repo-wide | only the anti_bluff POC schema (`submodules/anti_bluff/seams/status_custody/custody_schema.sql`) and fastcycle test fixtures/config references to a *consumer* path `device/rockchip/rk3588/tests/regression_guard/registry.tsv` that does not exist in this repository |
| a fastcycle/catchset config declaring `guard_registry:` | **none** in this project |

So the registry join yields **0 registered guards for all 616 items**, and
therefore **all 65 done-claiming items are done-without-registered-guard**.
Per §11.4.201(4) an absent registry is reported as BLIND, never as "clean".

**(f-2) Zero-citation bound — 22 of the 65 have their id in NO executable file at all.**
Even ignoring registration, for an item to have any guard its id must appear in
some executable artefact. Scanning every `*.sh *.py *.tsv *.json *.yaml *.yml *.sql *.go`
under `scripts/ tests/ config/ submodules/` yields 386 citing files and 289
distinct `CON-NNN` ids. Of the 65 done-claiming items, **43 are cited somewhere
and 22 are cited nowhere**:

| ID | Status |
| --- | --- |
| CON-116 | Fixed (→ Fixed.md) |
| CON-119 | Fixed (→ Fixed.md) |
| CON-127 | Fixed (→ Fixed.md) |
| CON-186 | Ready for testing |
| CON-213 | Completed (→ Fixed.md) |
| CON-226 | Ready for testing |
| CON-256 | Completed (→ Fixed.md) |
| CON-258 | Completed (→ Fixed.md) |
| CON-259 | Completed (→ Fixed.md) |
| CON-260 | Completed (→ Fixed.md) |
| CON-265 | Ready for testing |
| CON-312 | Fixed (→ Fixed.md) |
| CON-513 | Ready for testing |
| CON-514 | Fixed (→ Fixed.md) |
| CON-515 | Fixed (→ Fixed.md) |
| CON-599 | Completed (→ Fixed.md) |
| CON-612 | Implemented (→ Fixed.md) |
| CON-613 | Implemented (→ Fixed.md) |
| CON-614 | Implemented (→ Fixed.md) |
| CON-615 | Completed (→ Fixed.md) |
| CON-630 | Completed (→ Fixed.md) |
| CON-633 | Completed (→ Fixed.md) |

These 22 cannot have a guard of any kind, registered or not.

**(f-3) The 43 cited items are not thereby guarded.** A citation in a tsv
allowlist, a mutation-test comment, or a provenance note is not a regression
guard; establishing that per item requires reading each citing file, which is a
P2 GAP-phase judgement, not a P1 census count. P1 reports the bound honestly:
**0 registered guards; ≥22 items provably guardless; ≤43 items possibly guarded
and unproven.**

## 7. Full not-terminal list — all 564 Issues-located items

Columns: ID | Type | Status | Severity | Reopens | Owner | Title.
Generated directly from the dump; no row omitted, none reordered.

| ID | Type | Status | Severity | Reopens | Owner | Title |
| --- | --- | --- | --- | --- | --- | --- |
| CON-001 | Task | Queued | Low | 0 | Conductor | speckit F-A: assert the REDUCED label in the PASS verdict line |
| CON-002 | Task | Queued | Low | 0 | Conductor | speckit F-B: net_probe_state must have an undetermined state, plus an up golden-TRUE |
| CON-003 | Task | Queued | Low | 0 | Conductor | speckit F-C: NET-LIVE reduced child must record and assert net_probe_state=down |
| CON-004 | Task | Queued | Low | 0 | Conductor | speckit F-D: classify the network signature only on the failing step's output |
| CON-005 | Task | Queued | Low | 0 | Conductor | speckit F-E: scp-shaped path warning gives advice that does not work |
| CON-006 | Task | Queued | Low | 0 | Conductor | Default ROOT three levels up writes qa-results outside a standalone clone (~40 scripts) |
| CON-007 | Task | Queued | Low | 0 | Conductor | killpg N-1: fixture for the uncommitted git mv (index-only name source) |
| CON-008 | Task | Queued | Low | 0 | Conductor | killpg N-2: gitlink with no recorded name falls to the HEAD rule (documented limit) |
| CON-009 | Task | Queued | Low | 0 | Conductor | atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay trusted parent) |
| CON-010 | Task | Queued | Low | 0 | Conductor | atm1220: group Ctrl-C is delayed by a hung caller-side check (needs timeout -s KILL) |
| CON-011 | Task | Queued | Low | 0 | Conductor | atm1220 N8: census SH_EXEMPT row trusts $BASH without proving it |
| CON-012 | Task | Queued | Low | 0 | Conductor | atm1220 N9 / RW5: the guide and notes under-claim whether RW5 is killed |
| CON-013 | Task | Queued | Low | 0 | Conductor | atm1220: RW6 and RW7 are not registered as r6 rows |
| CON-014 | Task | Queued | Low | 0 | Conductor | atm1220: the full ~100-minute r6 mutation run has not been done |
| CON-015 | Task | Ready for testing | Medium | 0 | Conductor | env census F-EC1: jq detection false negatives (variable, ${X:-jq}, array, function, trailing pipe)  |
| CON-016 | Task | Ready for testing | Low | 0 | Conductor | env census F-EC2: surviving mutants E1 (yq\|gojq) and E5 ($'...' owner) (implemented, PROVISIONAL-DON |
| CON-017 | Task | Queued | Low | 0 | Conductor | codegraph resync F-CG2: surviving mutants A, B, C of the resync tests |
| CON-018 | Task | Queued | Low | 0 | Conductor | codegraph_guard.sh misses a variable subcommand (codegraph "$OP" \|\| true) F-CG3 |
| CON-019 | Task | Queued | Low | 0 | Conductor | label-sync wrapper F-LS3: surviving mutants L1, L2, L4, L6 (no latency or hang assertions) |
| CON-020 | Bug | Queued | Medium | 0 | - | label-sync wrapper F-LS5: a USR1 before traps are installed kills the wrapper (pre-existing) |
| CON-021 | Task | Queued | Low | 0 | Conductor | label-sync lost-status branch untested (R2-1) |
| CON-022 | Task | Queued | Low | 0 | Conductor | jvm-daemons test: missing header cross-reference and evidence dir written under the parent toplevel |
| CON-024 | Task | Queued | Low | 0 | Conductor | full-suite runner R5-3: ignored files can change the code that runs while ident says dirty=clean |
| CON-025 | Task | Queued | Low | 0 | Conductor | full-suite runner R5-4: an orphan gitlink (no .gitmodules entry) is not a topology gap |
| CON-026 | Task | Queued | Low | 0 | Conductor | full-suite runner R5-5: status-model residuals and an inaccurate guide sentence |
| CON-027 | Task | Queued | Low | 0 | Conductor | full-suite runner R5-7: a forged re-chained results.jsonl record is resumed without re-judging its l |
| CON-028 | Task | Queued | Low | 0 | Conductor | full-suite runner R5-8: commit trailers name the wrong model (nit, process-doc) |
| CON-029 | Task | Queued | Low | 0 | Conductor | full-suite runner Q2-Q5: unpinned reviewer mutants need self-test rows |
| CON-030 | Bug | In progress | Medium | 0 | - | full-suite runner: sub_paths splits the status line on whitespace (submodule path with a space) |
| CON-031 | Task | Queued | Medium | 0 | Conductor | OPERATOR ACTION: review the full-suite runner excluded list and run --accept-excluded-change i@mvasi |
| CON-032 | Task | Queued | Low | 0 | Conductor | post_update_hook.sh captures CONST_DIR, _pu_owner and PROJECT_ROOT with plain $(...) (newline class) |
| CON-033 | Task | Queued | Medium | 0 | Conductor | Retire ref atm1220_r9 (13 unique commits incl. the HELD snapshot) after an operator decision |
| CON-034 | Bug | Queued | Medium | 0 | - | atm1217 redirect-target class: appends to /dev/stdin or "$0" are credited by the baseline-delta chec |
| CON-035 | Bug | Queued | Medium | 0 | - | env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false  |
| CON-036 | Bug | Queued | Medium | 0 | - | census blind spots: sed-produced jq program run later; bash -c with inner single quote inside double |
| CON-037 | Bug | Queued | Medium | 0 | - | replica_for lacks a symlink-write guard |
| CON-038 | Bug | Queued | Medium | 0 | - | ownership wave 1 M1: rollback preflight does not check the ledger dir is writable |
| CON-039 | Task | Queued | Medium | 0 | Conductor | ownership wave 1 M2: mutant N9 survives (guard stopping rollback from unlinking json-entry rows) |
| CON-040 | Task | Queued | Low | 0 | Conductor | ownership wave 1 M3: mutants N2, N3, N4, N8, N10, N11 survive |
| CON-041 | Bug | Queued | Medium | 0 | - | ownership wave 1 M4: preflight may create an empty .constitution dir before refusal |
| CON-042 | Task | Queued | Low | 0 | Conductor | ownership wave 1 F6: TOCTOU only narrowed; refs never pruned; gc/doctor handling of X.refs (wave 4) |
| CON-043 | Task | Ready for testing | Medium | 0 | Conductor | frozen-evidence exclusion gate for the 64 oracle-baseline entries (implemented, PROVISIONAL-DONE) |
| CON-044 | Bug | Queued | Medium | 0 | - | the '# basis:' line is not enforced by cm_oracle_strategy_named_and_independent.sh |
| CON-045 | Task | Queued | Medium | 0 | Conductor | re-run Sonnet-reviewed independent reviews on Opus-xhigh (§11.4.209) |
| CON-046 | Bug | Queued | Medium | 0 | - | auto-commit tooling downgraded the Containers submodule pin (724d818); restored in 84084a2 |
| CON-047 | Bug | Queued | Medium | 0 | AI | Env census false positive: awk -f program attributed to jq (closure N3 negative) |
| CON-049 | Task | Queued | Medium | 0 | Conductor | CON-043 FU-1 (NF1): adopt reviewer mutants N1-N4 as killing mut() cases in test_oracle_frozen_exclus |
| CON-050 | Task | Queued | Medium | 0 | Conductor | CON-043 FU-2 (NF2): hash fixtures in the owning repository in test_oracle_frozen_exclusions.sh and a |
| CON-051 | Task | Queued | Low | 0 | Conductor | CON-043 FU-3 (NF3): the RED steps in test_oracle_frozen_exclusions.sh assert the exit code, not the  |
| CON-052 | Task | Queued | Low | 0 | Conductor | CON-043 FU-4 (NF4): print a stderr NOTE when an explicit --exclusions path is not a regular file |
| CON-053 | Task | Queued | Low | 0 | Conductor | CON-043 FU-5 (NF5): report a voided exclusion entry before rule 3 resolves the base |
| CON-054 | Bug | Queued | Medium | 0 | Conductor | five default-tier multitrack guard tests build their RED artifact from 'git show HEAD:' and fail on  |
| CON-055 | Task | Queued | Medium | 0 | Conductor | atm1217-base FU-1 (R2-1): widen the shell= directive value list in precheck_pack_run.py to the table |
| CON-056 | Task | Queued | Medium | 0 | Conductor | atm1217-base FU-2 (R2-2 and R2-5): map shebang ash to dash and busybox sh to busybox, adopt reviewer |
| CON-057 | Task | Queued | Medium | 0 | Conductor | atm1217-base FU-3 (R2-3 and R2-4): adopt reviewer mutants NM1, NM2 and NM3 verbatim as killing cases |
| CON-058 | Task | Queued | Low | 0 | Conductor | atm1217-base FU-4 (R2-6): assert rc == 0 in the D14 RM1 flip of test_precheck_pack_build_red.sh |
| CON-059 | Task | Queued | Low | 0 | Conductor | atm1217-base FU-5 (R2-7 and R2-8): correct the _shell_dialect docstring and decide the unknown shell |
| CON-060 | Task | Queued | Medium | 0 | Conductor | atm1217-base FU-6 (R2-10): route _symlink_is_script and base_is_shell through the main shell detecto |
| CON-061 | Task | Queued | Low | 0 | Conductor | atm1217-base FU-7 (N1, N2, N4 carried from round 1): shellcheck-absent skipped PASS, LOCAL ONLY comm |
| CON-062 | Task | Queued | Low | 0 | Conductor | atm1217-base note (R2-9): Roadmap-Item trailers missing on bc0953e, 3be7f1a, 8ad0e53 and 17dd803 |
| CON-063 | Task | Queued | Low | 0 | Conductor | atm1217-base observation: test_precheck_pack_build_red.sh C2 chmod 000 on the live checkout breaks p |
| CON-064 | Task | Queued | Low | 0 | - | CON-047 census FU-1 (R3-1, R3-2): pin the separator's $'..' member and its neutrality in test_gate_e |
| CON-065 | Task | Queued | Low | 0 | - | CON-047 census FU-2 (R3-4, R3-5): record the known-failure row rule (reason:rc_3) and the no-allowli |
| CON-066 | Bug | Queued | Low | 0 | - | Env census does not report double-quoted jq dump programs (jq -n "env \| keys", jq -n "\$ENV") |
| CON-067 | Task | Queued | Low | 0 | - | CON-047 census FU-3 (R3-7): record the attribution and out-of-scope reasons for the census-safe vehi |
| CON-068 | Task | Queued | Low | 0 | - | CON-047 census FU-4 (R3-12): durable evidence for the census-safe rounds (bundle ref, probe corpora) |
| CON-069 | Task | Queued | Low | 0 | - | CON-047 census FU-5 (R3-8 to R3-11): nits from review round 3 of vehicle/census-safe |
| CON-070 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-applied by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-applied after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-applied at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | CON-030 class follow-up: whitespace and line splitting of git submodule names/paths in validate_subm |
| CON-071 | Bug | Queued | Medium | 0 | Conductor | multitrack_sessions.sh: 'shift 2>/dev/null \|\| true' is fatal under dash on an empty argument list, s |
| CON-072 | Task | Queued | Low | 0 | Conductor | Vendor the RB-05 mock claude into the constitution so the two mock-driven multitrack guards and the  |
| CON-073 | Task | Queued | Low | 0 | Conductor | Census guard tests/test_no_head_red_builder.sh scans its own positive-control copies when TMPDIR is  |
| CON-074 | Task | Queued | Low | 0 | Conductor | Adopt reviewer mutant RM-1 (census file filter drops _mutation_test.sh) as a leg of the census mutat |
| CON-075 | Task | Queued | Low | 0 | Conductor | Census guard scope is narrower than the full-suite runner's census: 18 runner-run sh/py units are ne |
| CON-076 | Task | Queued | Low | 0 | Conductor | HEAD-red builder detector: 25 further blind-spot shapes, header overclaims Python coverage; invert t |
| CON-077 | Task | Queued | Low | 0 | Conductor | Adopt reviewer mutant RM-3 (delete the SKIP-to-77 block) as a leg: the round-1 F4 fix has no regress |
| CON-078 | Task | Queued | Low | 0 | Conductor | CARRIER_IMMUNE comment overclaims: its worker half is an equivalent mutant on this path (review R2-8 |
| CON-079 | Task | Queued | Low | 0 | Conductor | Carrier visibility control needle in the redpin mutation suite is tautological (review R2-9, nit) |
| CON-080 | Task | Queued | Low | 0 | Conductor | Stale 'measured 5.6 s' timing note on the census mutation test manifest row (review R2-10, nit) |
| CON-081 | Task | Queued | Low | 0 | Conductor | Redpin carrier process is visible host-wide for about 40 s and can be counted by other sessions' bar |
| CON-082 | Bug | Queued | Low | 0 | Conductor | tests/layout/test_generator_atomic.sh SIGTERM legs (4) and (10e) give different verdicts on the same |
| CON-085 | Bug | Queued | Medium | 0 | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | parse_mutation.py keeps the trailing double quote of the echo in the description when a mutation ban |
| CON-086 | Bug | In progress | Medium | 0 | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | full-suite manifest lacked rows for 25 census files on main ecfe4325 (26 on 7f72395), so --verify-ma |
| CON-087 | Task | Queued | Low | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-1 (review F5, F6): adopt the 7 surviving reviewer mutants of test_parse_mutation |
| CON-088 | Task | Queued | Low | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-2 (review F1): have a test run render_keys_ref.py against the render_keys key fi |
| CON-089 | Task | In progress | Medium | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-3 (review X1, X4): test_gen_lumenignore.sh prints SKIP but exits 2, cannot find  |
| CON-090 | Task | Queued | Low | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-4 (review X3): workable-items update records an evidence path but no sha256 |
| CON-091 | Task | Operator-blocked | Low | 0 | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded X2: two orphan reference copies under scripts/fastcycle/lib/ diverge from the copie |
| CON-094 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Manifest-triage wording nits: 24 not 26 tests, census 844 not 843, row order (review F10) |
| CON-095 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Bisect escape probe: compute the ../ depth from TMPDIR and use a per-run victim file (review F11) |
| CON-096 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Two multitrack RED tests pinned to history fail when their dependency is present (review F12) |
| CON-098 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Eleven fastcycle tests pass alone but fail in the batch (inventory class B) |
| CON-100 | Bug | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not rep |
| CON-101 | Bug | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_precheck_shellcheck_red.sh times out under load with an M11 mutation-flip traceback (inventory  |
| CON-102 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Fastcycle consumer-data helper test: directory case, absolute-path-with-space, pin commit_stage/preb |
| CON-103 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Superspec exclusion topology guard: add a blinded-gate layout and a missing-carrier failure layout ( |
| CON-104 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_multitrack_sessions_balance_autoselect.sh: align with siblings (mock override, honest SKIP) (re |
| CON-105 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Map reason=rb05_mock_absent to a section 11.4.69 closed reason on main (review R2-6) |
| CON-106 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Tracker hygiene for CON-092..CON-101: split the per-test bundles, correct created_by, parent links ( |
| CON-107 | Task | Queued | Low | 0 | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Clear CDPATH in the consumer-data helper root cd (review R2-5); name more sourcing tests in its mani |
| CON-108 | Bug | Queued | Medium | 0 | Conductor | ownership F1: a byte copy of a checkout can remove the shared extension tree |
| CON-109 | Task | Queued | Medium | 0 | Conductor | WIT-C02 stays open: confirm the hermetic-suite remedy with an independent review and a full-suite ru |
| CON-110 | Task | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4 N1): on budget expiry timeout --foreground signals only the engine, not |
| CON-111 | Task | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4): extensions FAQ item 10 still says the /constitution command is planne |
| CON-112 | Bug | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4 N8): gates run cm_label_sync_render hangs forever at a terminal under u |
| CON-113 | Task | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4 N10): adopt the reviewer's surviving mutants RV4-2, RV4-3, RV4-4, RV4-7 |
| CON-114 | Task | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4 N11): three documentation overclaims about the dispatcher budget and th |
| CON-115 | Task | Queued | Low | 0 | Conductor | ownership wave 2 FU (round 4 N5): make the C02 hermetic property hold by construction (the lint stay |
| CON-123 | Bug | Queued | medium | 0 | AI | label-sync opencode adapter is not loaded by opencode 2.x (plugin path must be a directory; serve ne |
| CON-124 | Bug | Queued | medium | 0 | AI | test_run_all.sh signal cases fail when the test has no controlling terminal (full-suite units run in |
| CON-125 | Bug | Queued | medium | 0 | AI | systemd user-bus callers do not find a live bus when XDG_RUNTIME_DIR is unset (clean environments, f |
| CON-126 | Bug | Queued | medium | 0 | AI | test_precheck_pack_build_red.sh fails when run alone (not only in a batch), and it chmods real repos |
| CON-128 | Bug | In progress | medium | 0 | AI (Claude Opus 5.5, fixu2) | multitrack supervisor watch left its sleep child running after SIGTERM, and its wiring test checked  |
| CON-130 | Bug | Queued | low | 0 | AI (Claude Opus 5.5, fixu2) | test_adapters.sh 'no orphan sleep left' check is vacuous: pgrep -P of a dead parent, global 'sleep 3 |
| CON-131 | Bug | Queued | low | 0 | AI (Claude Opus 5.5, fixu2) | test_select_sample_r5_regression.sh S3, S5 and S6 report NOT ok in a clean clone (live tracker DB /  |
| CON-132 | Bug | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | SQLite readers opened with immutable=1 are blind to rows still in the WAL (F121-1, F047-3, and two o |
| CON-133 | Bug | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | Env-read gate eval pin hashes the first physical line only, so a continuation line of an eval can ch |
| CON-134 | Task | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | Env-read gate documents one row per eval but keys rows by (var, kind), so an identical copy shares a |
| CON-135 | Task | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | Full-suite self-test lets two reviewer mutants survive: foreign-only tracked token and unreadable DB |
| CON-136 | Task | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | user_bus_env.sh unit test lets two helper mutants survive (F117-1) |
| CON-137 | Task | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | Ruler aggregator unstated-reason branch has no discriminating case (F109-4, N109-1) |
| CON-138 | Task | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | Supervisor wiring test sends only SIGTERM, not SIGINT or SIGHUP (F120-1, N120-1..3) |
| CON-139 | Bug | Queued | low | 0 | AI (Claude Sonnet 5.5, fixu3) | test_reopen_rate_red.sh falls back to the canon DB whenever the consumer DB is absent, without sayin |
| CON-140 | Task | Queued | low | 0 | AI (Claude Opus 5.5, fixu landing) | Slicer test C2a parse leg is still a carrier match: any FAIL evidence that contains "syntax error" s |
| CON-141 | Task | Queued | low | 0 | AI (Claude Opus 5.5, fixu landing) | C2a mutants harness lets 7 of 8 reviewer mutants survive and never proves its cases reached their pr |
| CON-142 | Bug | Queued | low | 0 | AI (Claude Opus 5.5, fixu landing) | C2a mutants harness leaks its temp tree on SIGTERM under dash because it traps EXIT only (F099-8, N0 |
| CON-143 | Task | Queued | low | 0 | AI (Claude Opus 5.5, fixu landing) | Slicer test C2a FAIL message does not say BLIND and does not quote the shellcheck check verdict, fil |
| CON-145 | Task | Queued | low | 0 | AI (Claude Opus 5.5, fixu landing) | Full-suite manifest auto note of scripts/fastcycle/tests/run_all.sh says 12 heavy members while 14 a |
| CON-147 | Bug | In progress | Medium | 0 | Claude Opus 5.5 (full-suite fix subagent) | host_guard.sh: live thread limit unreadable under dash (ulimit -u), so every shard plan is clamped t |
| CON-148 | Bug | Queued | Low | 0 | Claude Opus 5.5 (full-suite fix subagent) | test_custody_sweep_r6: guard-viability pattern misses the Python 3.14 TypeError wording |
| CON-149 | Bug | Queued | Low | 0 | Claude Opus 5.5 (full-suite fix subagent) | test_fc_common_run_gate_reaped_r6: dash echo turns the literal backslash-n into a newline |
| CON-150 | Bug | Queued | Low | 0 | Claude Opus 5.5 (full-suite fix subagent) | handoff_i4, handoff_r9, custody_sweep_r17: prose with fail words after the summary line, runner read |
| CON-151 | Bug | Queued | Low | 0 | Claude Opus 5.5 (full-suite fix subagent) | test_gate_shard_r3 B1: the M3c mutant copy cannot import fc_common, never plans, and is misread as n |
| CON-152 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_foundational_mutations.sh spins one CPU after a process-group TERM and leaks its work dir (up t |
| CON-153 | Bug | Queued | Low | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | triple harness fails standalone on the signal-window checks (postwait, postcanary), about 815 s at l |
| CON-154 | Bug | Queued | Low | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_foundational_mutations.sh 900 s bound is too tight on a loaded 16-CPU host |
| CON-155 | Task | Queued | Low | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_host_guard_red.sh no-prlimit branch lowers the limit with sh -c 'ulimit -u', which dash rejects |
| CON-156 | Task | Queued | Low | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | Census gate for test PASS branches that print fail words after the summary line |
| CON-157 | Task | Queued | Low | 0 | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | custody_sweep stash_files_touched lists only the source path of a rename and misses C-quoted paths |
| CON-158 | Bug | In progress | High | 0 | Claude Opus 5.5 (custody/host_guard structural round 3 subagent) | meta_test_verification.sh renamed a submodule and sed -i edited the tracked gate in place, and its m |
| CON-163 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py: REUSED could reuse a damaged runner (whole-tree + launcher check), duplicate list |
| CON-164 | Task | In progress | Medium | 0 | Claude Opus 5.5 (fix-vehicle subagent) | CON-147 decided Option A: default runner patch set of fk_index_patch.py is the tested set fkidx1,res |
| CON-165 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | test_resolve1.sh: R5 probe used a cpp ref the 1.6.2 vue resolver rejects; helper exit statuses were  |
| CON-166 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U01-U46 read the host's real /proc/meminfo and df, so a busy or small host failed  |
| CON-167 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U28 and U35 fail intermittently under host load (newly visible once CON-149 remove |
| CON-168 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U59 fails when TMPDIR is deep: the r1 check greps the full source path the tool tr |
| CON-169 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner: a Go unit whose module dependency is not in the offline module cache was FAIL; no |
| CON-170 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py fkidx1 counts LIST_RE matches, not list openers: a commented opener before the rea |
| CON-171 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py REUSED path removes <dst>.partial without a lock; a concurrent --force build of th |
| CON-173 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner Go units are not fully offline: with GOPROXY=off and no GOSUMDB, a partial go.sum  |
| CON-174 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | fastcycle tests: test_check_deps.sh signal race and cost; test_cycle_report_red/s12 FAIL in canon an |
| CON-175 | Bug | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner Go units: a go.sum with only the zip line plus an empty module cache hides the go. |
| CON-176 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fix-vehicle subagent) | fastcycle tests: patch-machinery whole-tree manifest does not pin the launcher bin/codegraph content |
| CON-177 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fix-vehicle subagent) | fastcycle tests: U65 reads only the first logged df path, so a df on the target followed by a df on  |
| CON-178 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fix-vehicle subagent) | fc_require_items residual nits: NULL-id rows count as items present, LIKE is case-insensitive, a for |
| CON-179 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fix-vehicle subagent) | full-suite runner Go classifier nits: file paths with a space give a false FAIL; the mutation harnes |
| CON-180 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fix-vehicle subagent) | status of items fixed in the full-suite vehicle must be set at landing (CON-146, CON-149, CON-152 an |
| CON-181 | Task | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | cycle_report s12 wrapper: the temp copy of stdout is not removed when the outer process is killed (n |
| CON-182 | Task | Queued | Low | 0 | Claude Opus 5.5 (fix-vehicle subagent) | full-suite vehicle merge messages must say how a census conflict was resolved |
| CON-183 | Task | Ready for testing | Low | 0 | Claude Opus 5.5 (lander subagent) | Mutation harness cannot see Part 4: test_consumer_required_helper.sh skips Part 4 when FC_HELPER_UND |
| CON-184 | Task | Ready for testing | Low | 0 | Claude Opus 5.5 (lander subagent) | fc_require_items id contract: a lowercase letter inside the prefix (AtM-5) is a usage error but no f |
| CON-185 | Task | Ready for testing | Low | 0 | Claude Opus 5.5 (lander subagent) | L29 calls bad, not SKIP-with-reason, on a host with no UTF-8 locale that classes A-umlaut as [:upper |
| CON-186 | Task | Ready for testing | Low | 0 | Claude Sonnet 5.5 (fixu follow-up subagent) | fixu landing review follow-ups M1, M2, M3: case 11c closure-by-location, runner guide acceptance wor |
| CON-187 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fixu follow-up subagent) | CON-099 reached GO-with-follow-ups at round 3 with no section 11.4.276(E) convergence assessment rec |
| CON-188 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fixu follow-up subagent) | fixu landing review notes N1 and N2: no CHANGELOG entry for the landing; main red on the env-reads a |
| CON-189 | Task | Ready for testing | Low | 0 | Claude Opus 5.5 (lander subagent) | Case 11c pins no unknown-id-only stale row: reviewer mutant Y3 (drop stale += 1 for an unknown id) s |
| CON-190 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | Runner guide acceptance paragraph: per-commit relay wording, unsupported instance label, stale 44-ro |
| CON-191 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | Tracked resolve1 proposal says not applied though e6b16598 applied it; CON-187 should cite the track |
| CON-192 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (lander subagent) | Census CLI gate_env_census.py crashes with a traceback on --help; reject unknown options with exit 6 |
| CON-193 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (lander subagent) | Guard test_con144_blk_read_order.sh mutant M1 re-checks the census rather than mutating the gate und |
| CON-211 | Task | Ready for testing | Low | 0 | - | Writer default patch set of codegraph_safe.sh follows the fk_index_patch.py registry default (one so |
| CON-212 | Task | Queued | Low | 0 | Claude Opus 5.5 (cg117 subagent) | test_unit_safe.sh U59 fails when TMPDIR is long: r1 matches the untruncated limits-file path text wh |
| CON-214 | Task | Queued | Low | 0 | - | codegraph_safe.md: refresh or drop the stale line citations in the rows edited by CON-211 (cg117 rev |
| CON-215 | Task | Queued | Low | 0 | - | test_unit_safe.sh U38: add d6 for an empty CG_SAFE_PATCHES="" falling back to the registry default,  |
| CON-221 | Task | Queued | Low | 0 | - | CON-162 n3 own item: stash_index_unpatched uses porcelain git diff --quiet (diff.ignoreSubmodules, e |
| CON-222 | Task | Ready for testing | Low | 0 | - | CON-185 follow-up: a skipped L29 leg does not change the helper suite's result (reviewer mutants RV- |
| CON-223 | Task | Ready for testing | Low | 0 | - | CON-185 follow-up: an ambient FC_L29_CANDIDATES value is honoured silently and can turn L29 into a S |
| CON-224 | Task | Ready for testing | Low | 0 | - | CON-183 follow-up: reviewer mutant RV-C (pwd -P in the consumer-root resolution) survives; add a sym |
| CON-225 | Task | Queued | Low | 0 | - | fu_b review nit N2: the CON-183 evidence file cites 2 failing checks for M4 at 0ca66af7, the vehicle |
| CON-226 | Task | Ready for testing | Medium | 0 | Claude Opus 5.5 (lander subagent) | v73.4 release tooling: tag_and_release, derive release facts, render release entry, killpg guards (v |
| CON-227 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: tests that kill the 7 surviving reviewer mutants T2-T6 (tag_and_release.sh) and D |
| CON-228 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: derive_release_facts.sh exits 0 with a partial set of facts when a tracker column |
| CON-229 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: the v73.4 entry template's waiver wording 'recorded operator override' overclaims |
| CON-230 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: FINAL precondition 2 in the v73.4 template must not accept a section 11.4.271 wai |
| CON-231 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: template fixed status/severity keys let a new value at cut time drop silently fro |
| CON-232 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: the shipped-template smoke case in test_render_release_entry.sh is skipped silent |
| CON-233 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: tag_and_release.sh counts gitea publisher exit code 3 as a gap, but rc 3 also cov |
| CON-234 | Task | In progress | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: review nits n-1 to n-5 (changelog marker count, shellcheck level, --release URL c |
| CON-235 | Task | Ready for testing | Low | 0 | AI (lander fu_c, Opus 5.5) | Full-suite runner: --accept-excluded-change replaces a symlinked excluded-set lock instead of refusi |
| CON-237 | Task | Queued | Low | 0 | - | tests/test_consumer_required_helper.sh fails when run directly under dash (bash shebang, sourced bas |
| CON-238 | Task | Queued | Low | 0 | - | Consumer-required helper: L16 pins a NULL-only id register as SKIP; record the direction under secti |
| CON-239 | Task | Queued | Low | 0 | - | Consumer-required helper: L17 pins a leading-space id (' ATM-953') as SKIP, the non-conservative dir |
| CON-240 | Task | Queued | Low | 0 | - | Apply operator decision 'allow and log' for vendor/ trees of undecidable ownership (G4-1, relayed 20 |
| CON-241 | Task | Queued | Low | 0 | AI | CON-216 follow-up: no test drives the success path of the thread read in _read_ulimit_threads (revie |
| CON-242 | Task | Queued | Low | 0 | AI | CON-218/CON-220 follow-up: the census main() message for a KILLED-TIMEOUT ledger entry overstates (s |
| CON-244 | Task | Queued | Low | 0 | AI | CON-219 follow-up: the census wording guard uses a closed verb list (reviewer RV6b 'exercises all de |
| CON-245 | Task | Queued | Low | 0 | AI | CON-216 follow-up: ps with exit 0 and empty output reads as 0 threads (full headroom) in _read_ulimi |
| CON-246 | Task | Queued | Low | 0 | AI | CON-235 follow-up (review M-1): excl_accept opens its temp file lock_path+'.tmp.<pid>' with a plain  |
| CON-247 | Task | Queued | Low | 0 | AI | CON-235 follow-up (review M-2): a lock reached through a symlinked config/ directory passes the isli |
| CON-248 | Task | Queued | Low | 0 | AI | CON-235 follow-up (review N-1): the full-suite guide should state that a symlink swapped in between  |
| CON-249 | Task | Queued | Low | 0 | Claude | CON-033 M5: owed anchors seam (regenerate_if_stale + index_commit_seam + post_update index freshness |
| CON-250 | Task | Queued | Low | 0 | Claude | CON-033 RM1: land the review-round budget boundary suite |
| CON-251 | Task | Queued | Low | 0 | Claude | CON-033: regenerate the review_record sub-clause kill ledger under the new sweep name, and schedule  |
| CON-252 | Bug | Queued | Medium | 0 | Claude | SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main |
| CON-253 | Task | Queued | Low | 0 | Claude | kedge gitlink removal: operator ratification (section 11.4.122) |
| CON-254 | Bug | Queued | Medium | 0 | Claude | select_sample: stale mutation anchor SS_N3_negative_gap_retroactive |
| CON-255 | Bug | Reopened | Medium | 1 | Claude | fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode pr |
| CON-257 | Bug | Reopened | Medium | 1 | Claude | review_record suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS (review R2-F3) |
| CON-261 | Bug | Queued | Medium | 0 | Claude | test_review_record_backfill_evidence_r2_regression.sh exits 2 when run as sh (its shebang), on main  |
| CON-262 | Task | In progress | Low | 0 | Claude | Wider SKIP class: suites and runners that print SKIP but exit 0, and run_all.sh labels exit 77 FAIL |
| CON-263 | Task | Operator-blocked | Low | 0 | Claude | CON-033 round 4: accept two excluded-lock rows (review_record_guard_analyzer.py, sweep_review_record |
| CON-264 | Task | Queued | Low | 0 | Claude | CON-033: run the review_record R4-CAP proof legs on a schedule (they SKIP when TMPDIR is under a hom |
| CON-265 | Task | Ready for testing | Medium | 0 | Conductor | CON-033 round 4 (structural): path-resolution and store-tier class fixed against a kernel oracle; th |
| CON-266 | Task | Queued | Low | 0 | Claude | CON-033 R7-M1: extend mutate_tier_legs.py to the module constants the tier reads and to cmd_gate's c |
| CON-267 | Task | Queued | Low | 0 | Claude | CON-033 R7-M2: self-test RED for mutate_tier_legs.py (a planted survivor must make it exit 1; a gene |
| CON-268 | Task | Queued | Low | 0 | Claude | CON-033 R7-N1: mutate_tier_legs.py --keys must compute equivalence-key staleness against the full en |
| CON-269 | Task | Queued | Low | 0 | Claude | README-link review F1: 164 docs/*.md are not linked from README, contradicting the R18 'no orphan un |
| CON-271 | Task | Queued | Low | 0 | Claude | README-link review F3: commits carry 'Roadmap-Item: none-doc-only', which is not an item id (section |
| CON-272 | Task | Queued | Low | 0 | Claude | README-link review F4: README Fixed header cell lists revisions only up to R14 (R15 to R23 missing) |
| CON-290 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-minted by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: tree_state hashes ignored files in the root only, so an ignored write inside a su |
| CON-291 | Bug | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-minted by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: tree_ident splits git status and submodule status output with str.splitlines() (C |
| CON-292 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: the resume context omits --timeout and the --env-extra variables, so a changed ti |
| CON-293 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test: one run lost files from its own mktemp tree mid-run (8 FAIL, cause unkn |
| CON-294 | Bug | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 8 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: guide census near-marker test does not cover blank glyphs or look-alike letters t |
| CON-295 | Task | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner guide and test comment overstate the range-drop detection of section 2e (CON-030 r |
| CON-296 | Task | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test oracle shares the engine formula; compare marker_ignorable with the perl |
| CON-297 | Task | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test NEG control does not prove the BAD comparison path can see a dropped ran |
| CON-298 | Task | Queued | Low | 0 | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner mutation table should adopt reviewer mutants M8c and M8b as rows (CON-030 review r |
| CON-299 | Task | Queued | medium | 0 | - | land_vehicle lander: land reviewed vehicle bundles onto main of every upstream (scripts/release/land |
| CON-300 | Task | Queued | Low | 0 | Claude Sonnet 5.5 (fixer subagent, vehicle/fix227 round 3) | CON-234 follow-up: derive_release_facts.sh in a shallow clone prints a silently truncated commit cou |
| CON-301 | Task | Queued | Low | 0 | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: tag_and_release.sh prints the GitHub repository id returned by gh api without che |
| CON-302 | Task | Queued | Low | 0 | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: known limits of the redact-then-cut helper (parameter value with a raw blank or & |
| CON-303 | Task | Queued | Low | 0 | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: the SIGINT trap of the release scripts is not exercised by a test |
| CON-304 | Task | Queued | Medium | 0 | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up (J7): a guard that refuses pkill / killall / pgrep -f driven signals in agent sess |
| CON-305 | Bug | Queued | Low | 0 | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | Incident (J7): unscoped pkill -f "sleep 30" -P 1 run by the round-4 release-tooling fixer; effect UN |
| CON-306 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: release scripts run network commands unbounded when timeout(1) is absent |
| CON-307 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: after SIGKILL the release scripts leave their 0700 run directory (release notes,  |
| CON-308 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-6 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: limits of the round-6 channel census (static instrument; runtime recorders only f |
| CON-309 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-6 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: rc_env_lockdown drops proxy variables, so the release scripts cannot reach a remo |
| CON-310 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-7 structural fixer subagent, vehicle/fix227) | CON-234 follow-up (L7): a remote URL with an ssh user name or a token in its query string is not ref |
| CON-311 | Task | Queued | Low | 0 | Claude Opus 5.5 (round-7 structural fixer subagent, vehicle/fix227) | Follow-up of CON-234 L5: 35 scripts outside tests/release trap INT or TERM with a cleanup handler th |
| CON-313 | Bug | In progress | Medium | 0 | Claude Opus 5.5 (lander subagent) | workable-items engine: close and sync md-to-db rewrite items.created_at; restore-created-at repairs  |
| CON-315 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Follow-up filing wave 2026-11-15: register the approved review follow-ups through the engine (dedupl |
| CON-316 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security scripts R4-1: forge branch-protect keys-file mode check is untested for mode 0604 (reviewer |
| CON-317 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security scripts R4-2: the '.netrc is not used' claim of the forge branch-protect script has no test |
| CON-318 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security scripts R4-3: the test-only loopback exception is wider than documented (mutants V3, V13) |
| CON-319 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security scripts R4-4: mutant V15 is probably equivalent; record the equivalence proof or add a kill |
| CON-320 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security scripts R4-5: re-run part 1 of the round-3 mutant set on the final tree |
| CON-321 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Security apply: record the second evidence leg on the next ordinary push |
| CON-322 | Task | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | Codeberg: force-push blocking cannot be read back (Forgejo 17.0.0 has no enable_force_push field) |
| CON-323 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Terminator: verify the GitHub Actions disable leg and that Dependabot runs stop |
| CON-324 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Terminator Dependabot change: mint a real id for the placeholder trailer CON-PENDING-TERMINATOR-DEPE |
| CON-325 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | Host tmux scope hits pids.max=6000 repeatedly (pids.events max 285 to 380); uutils sort/comm fail wi |
| CON-326 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | llmctl svc_hook gate depends on /dev/shm ownership and leaves a failed unit that does not heal itsel |
| CON-327 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | llmctl-llama@decide-kev-08b: identify the sender of SIGTERM behind the about 82 s start/stop cycles |
| CON-328 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | Jev gate: an uppercase HTTPS:// JEV_BASE_URL sends the decision body without the key pin to an unpin |
| CON-329 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Jev MCP: JEV_MCP_MAX_ATTEMPTS of 0 or less means 1 attempt while the gate maps the same values to 3  |
| CON-330 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Jev toolkit tests: the default-value tests are one-sided, a larger default passes (mutants X03, X07, |
| CON-331 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Jev toolkit CHANGELOG over-claims the round-3 test coverage (request timeouts have no non-integer ca |
| CON-332 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Jev toolkit: the CMA_JEV_LIVE=1 default cites an operator decision of 2026-11-12 that cannot be reso |
| CON-333 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix227 honest limit N-2: under a client 'SendEnv *' the base-list values of the release scripts reac |
| CON-334 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F4: git autostash and rebase --root write commits with the config identity |
| CON-335 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F5: a carried placeholder author passes the PreToolUse mode (git am); only the gi |
| CON-336 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F6: raw object writers (hash-object -t commit, mktag) are not in guide section 8, |
| CON-337 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F7: the guide's 'pull' class row disagrees with the code (--squash, --no-commit,  |
| CON-338 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F8: the class-table ground-truth script cited at guide line 113 is not in the rep |
| CON-339 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F9/F10: conservative-refusal wording; option table version GIT_OPT_VERSION is nev |
| CON-340 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard F11-F13 test gaps: rebase --continue (RV5), am --continue/--skip, tag -s/--sign ( |
| CON-341 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard: the identity source is the hook environment, not the Bash tool shell |
| CON-342 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard survey: the 100-command sample rerun of r5 (64/100) is not reproduced; only 63 re |
| CON-343 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard: a git command assembled from split variables (a=g; b=it; nice $a$b $c$d) is not  |
| CON-344 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Git identity guard: bash 3.2 decodes \c?, \c\\ and a trailing \c differently from the bash-5 value t |
| CON-345 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander round-2 nits: re-verify which of R2-F3, R2-F7 and R2-F10 are still open in scripts/release/la |
| CON-346 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander R2-F12: confirm the lander test's recursive deletes all go through safe_rm_rf (section 11.4.2 |
| CON-347 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander R7-C: LAND_VEHICLE_EXEC=$$ with exec bash -O nocasematch skips the clean re-run; an exported  |
| CON-348 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander R7-M: add probe Q02 (case-insensitive newness check) |
| CON-349 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander R7-S: the static T5 force-push grep misses "+$local_main:..."; add a behavioural push-argv gu |
| CON-350 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander R7-N: newness greps at land_vehicle.sh lines 721, 723 and 813 fail open on grep exit status 2 |
| CON-351 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Lander: a gitlink to a commit that exists on no remote lands (scenario A8); state the limit in the h |
| CON-352 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer timeout census refuses equivalent trap spellings (SIGTTIN SIGTTOU, "", reversed order; mut |
| CON-353 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer timeout census: the evidence tool census_new.py.txt differs from the census in the test; R |
| CON-354 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | scripts/label-sync/render/statusline.sh:91 sets the TTIN/TTOU ignore for head -n 1 too |
| CON-355 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer lock pid read: check-then-open race in hi_lock_pid and up_lock_pid ([ -f ] && [ ! -L ] the |
| CON-356 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | 1972 python3 invocations without -I repo-wide: classify each site and add a census gate |
| CON-357 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | cm_installer_no_push_no_force.sh reports SOURCE-FAILED on a relative --file |
| CON-358 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Timeout sites the installer census cannot see: binaries, submodule installers, run-time names and ex |
| CON-359 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix227 G2: C43b's label 'every caller-started git visible' is stronger than its needle (mutant RM9 s |
| CON-360 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix227 G3: N5b proves final_exit exists, not that the real end path calls it (mutant RM6 survives);  |
| CON-361 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix227 G4: c43 tools hard-code the scratch path; landing_gate14.sh has no standing test (LG2 survive |
| CON-362 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix227 K8 N2 accepts the loop-guard mutant B2 under a soft descriptor limit of 1024; count the passe |
| CON-363 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE scanner false negatives: until read, while read ... && cond, od -N, xxd -l, jq inp |
| CON-364 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer test_round8: the stale index.lock branch (a5ee2ab4) is never exercised (M9 survives); the  |
| CON-365 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer hi_reset_shell_state does not reset globskipdots or varredir_close |
| CON-366 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE round-2 evidence directory is not linked from README or CHANGELOG (section 11.4.21 |
| CON-367 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at applier: a backslash in evidence_file gives a false BLIND (sha256sum escaping plu |
| CON-368 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at: whitespace normalisation differs between the applier and the engine (TrimSpace), |
| CON-369 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Engine created_at round 4 nits: MV12 text wrong, fileSHA256 unnamed, a refusal-table test missing fr |
| CON-370 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at: --root / gives the glob //* and every row reads BLIND |
| CON-371 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at: the plan is read with IFS=$'\t', which collapses empty columns |
| CON-372 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fastcycle_sibling_search_test.go leaves a wi-fastcycle-siblingsearch-bin-* temp dir behind |
| CON-373 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Destructive-path guard allows 'sh -s foo' (code from stdin, P07) |
| CON-374 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Destructive-path guard allows a shell fed from a function body (f() ( sh ); echo P \| f 2>x, S08b) |
| CON-375 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Destructive-path guard: "${x:-'}" is parsed differently than by an outer dash (A01) |
| CON-376 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Retest C-5/C-7: traceability and temp-dir leaks of test_check_deps (leaked=6) and repo_verify (leake |
| CON-377 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | CON-030 merge 66ad6efe follow-ups: M1 run the mutation table on the merged engine, M2 CHANGELOG entr |
| CON-378 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | fix216 follow-ups F2 (CON-185 Verification line expects rc 0 where rc 77 is now by design) and F7 (C |
| CON-380 | Task | In progress | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4 wrap-up: CHANGELOG first heading and release record for the cut (tag_and_release preflight req |
| CON-381 | Task | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4: the section 11.4.40 --include-heavy retest and section 11.4.185 confirmation of the v73.4 can |
| CON-382 | Task | In progress | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4 waiver: record the section 11.4.271 waiver (authoriser, expiry, source) and fix the draft word |
| CON-383 | Task | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4: the release template amendment conflicts with fix227 and is neither landed nor reviewed |
| CON-384 | Task | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4: the vasic-digital GitHub mirror release API returns 404 (record as a GAP and re-check at tag  |
| CON-385 | Task | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | v73.4: register the audit-3 follow-ups M1-M7 and N1-N4 as tracked items |
| CON-386 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | A tests/jev/fixtures/jev_server.py process outlives its test (observed alive for about 4 h under sys |
| CON-387 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Restore CON-308's created_at when the tracker-intake vehicle lands (deliberately not applied with CO |
| CON-388 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Follow-up filing wave 2 2026-11-15: register the follow-ups the audit found missing (installer SIGPI |
| CON-389 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE scanner: a backtick command substitution inside an assignment makes the lexer repo |
| CON-390 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Reviewer-process incident (SIGPIPE r2 F6): a sed range evaluated with empty SB/REPO/INSTALLER variab |
| CON-391 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | workable-items engine: an unchanged sync db-to-md then md-to-db round trip rewrites description on 3 |
| CON-392 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Decide the 226 tracker rows whose created_at is later than their first item_history event (restore w |
| CON-393 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | CON-243 is restored to its Opened time but its same-second siblings CON-242 and CON-244 keep 15:38:5 |
| CON-394 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at: evidence is checked only against the sha256 the caller names; read it from a com |
| CON-395 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | workable-items: group set --item, repair-bodies, version-tags and sync md-to-db write no item_histor |
| CON-396 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (filing subagent) | workable-items: close drops forensic_anchor, closure_criteria, composes_with, parent_atm_id, session |
| CON-397 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | Tracker-intake vehicle b48091ea holds duplicated Obsolete history rows (ids 592/593, 614/615, 616/61 |
| CON-398 | Bug | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | workable-items: subtask add and subtask status are not dispatched by main() |
| CON-399 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | apply_restore_plan.sh applies plan rows one by one, not atomically across rows (documented in its he |
| CON-400 | Task | Queued | Low | 0 | Claude Opus 5.5 (filing subagent) | restore-created-at --dry-run needs write access to the live database (opens it like a real run) |
| CON-401 | Task | In progress | Medium | 0 | Claude Opus 5.5 (lander subagent) | Security hardening scripts: forge branch protection (force-push and deletion of main), GitHub Action |
| CON-402 | Bug | In progress | High | 0 | Claude Opus 5.5 (lander subagent) | Ambient git variables (GIT_DIR, GIT_INDEX_FILE and the rest of the 14-name class) redirect a write i |
| CON-403 | Task | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | git-env census: pinned-fixture rows are not checked against the file (a live gate or a new writer ca |
| CON-404 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | git-env census: placement of an own (LEGACY) scrub is not checked (reviewer mutant R505 survives) |
| CON-405 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | git-env scrub lines moved 4 of 33 shellcheck directives: 3 disables became file-wide (56 findings hi |
| CON-406 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | Stale SHA256SUMS line docs/qa/engine_created_at_2026_11_13/round2 test_apply_restore_plan.sh after t |
| CON-407 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | git-env census: no-git-execution rows are checked for writes only (a git read passes, R508); redact_ |
| CON-408 | Bug | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | workable-items Go reads under an ambient GIT_DIR read the wrong repository (closure_seam.go fingerpr |
| CON-409 | Task | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | Release-tooling mutation suite: about 206 of 383 mutants carry no kill verdict on the merged tree; f |
| CON-410 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | git-env class scope note: GIT_CONFIG_COUNT/KEY/VALUE and GIT_CONFIG_PARAMETERS stay outside the 14-n |
| CON-411 | Bug | In progress | Medium | 0 | Claude Opus 5.5 (lander subagent) | Full-suite manifest lacked rows for the 3 sonarqube registry-login tests on main bd0036bd (recurrenc |
| CON-412 | Feature | In progress | Medium | 0 | Claude Opus 5.5 (landing-preparer subagent) | Multi-forge release tool: one REST-over-curl entry point (scripts/forge/forge.sh) for GitHub, GitLab |
| CON-413 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | forge tests: U3 (fg_scrub multi-line) compares substrings only; reviewer mutants V2 and V3 survive |
| CON-414 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | forge live evidence docs/qa/multiforge_2026_11_12 predates the tool fingerprint: re-run live_probe.s |
| CON-415 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | multiforge landing doc nits: REPLAY GIT_DIR wording, review citation, replay.sh dedupe by title only |
| CON-416 | Bug | In progress | Medium | 0 | Claude Opus 5.5 (lander subagent) | GitLab release of a --prerelease cut looked final: mark it by title and description, --no-update, op |
| CON-417 | Bug | In progress | Medium | 0 | Claude Opus 5.5 (lander subagent) | v73.4 entry template asserted the retest never ran and let (L7) ride open: retest_statement key verd |
| CON-418 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-416 follow-up: the GitLab notes-write failure path (GL_NOTES_OK=0, FAIL 'not attempted') has no  |
| CON-419 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-416 follow-up: read-back parsing guards untested (first-line trim, multi-value JSON, trailing ju |
| CON-420 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-417 follow-up: template wording guards are fixed-phrase greps; '(L7) is waived' (X12) and a fals |
| CON-421 | Bug | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-417 follow-up: retest_statement is checked by verdict token only; a hand-written PASS-FULL with  |
| CON-422 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | CON-416/CON-417 follow-up nits: GL_HOST post-strip check is dead defence (X3), create vs read-back h |
| CON-423 | Bug | In progress | High | 0 | - | history_secret_scan.sh exact-match pass deadlocks on a repository with a few thousand blobs |
| CON-424 | Task | Queued | Medium | 0 | - | history_secret_scan.sh exact-match pass: values shorter than 12 characters are not searched |
| CON-425 | Bug | In progress | High | 0 | AI | history_secret_scan.sh: a refs/replace entry hides a secret blob from the exact-match pass and from  |
| CON-426 | Task | Queued | Low | 0 | AI | CON-423/CON-424: schedule the background verification job and move to the PROVISIONAL-DONE form with |
| CON-427 | Task | Queued | Low | 0 | AI | CON-423 evidence: the reproduction tier and the evidence-class wording do not match (review F3) |
| CON-428 | Task | Queued | Low | 0 | AI | CON-423 evidence README: the RED note (4/16 pass, 16 vs 17 cases) is unclear (review F4) |
| CON-429 | Task | Queued | Low | 0 | AI | CON-423 docs: the deadlock threshold wording (a few thousand blobs) is host-dependent (review F5) |
| CON-430 | Task | In progress | Low | 0 | AI | CON-423 tests: reviewer mutants RV4, RV5, RV6 and RV16 survive the deadlock and history-scan suites  |
| CON-431 | Bug | Queued | Low | 0 | AI | codegraph_mcp_health.py: stderr=PIPE is never read while the session runs (bounded deadlock risk) |
| CON-432 | Bug | Queued | Low | 0 | AI | test_review_record_gate_authority_r3_regression.sh:423 writes ev.bytes into a fifo before the reader |
| CON-433 | Bug | Queued | Low | 0 | AI | scripts/forge/lib/credentials.sh: bracket ranges and classes in bash regexes are locale-dependent (n |
| CON-434 | Bug | Queued | Low | 0 | AI | tests/release/test_tag_and_release.sh C49: a /proc stderr race makes the case output nondeterministi |
| CON-435 | Bug | In progress | medium | 0 | AI | scripts/gitleaks/gitleaks_run_scan.sh: gitleaks detect over the full history never exports GIT_NO_RE |
| CON-436 | Bug | Queued | medium | 0 | AI | history_secret_scan.sh: a ref that two remotes both name under refs/fetched/r1/ is overwritten by th |
| CON-437 | Bug | Queued | medium | 0 | AI | history_secret_scan.sh: a shallow source repository yields a silent clean verdict; add a history-inc |
| CON-438 | Bug | Queued | low | 0 | AI | history_secret_scan.sh: caller global/system git config (for example core.attributesFile with -diff) |
| CON-439 | Task | Queued | low | 0 | AI | CON-425 tests: reviewer mutant RVA6 (replace-ref count by grep instead of wc -l) survives the replac |
| CON-440 | Task | Queued | low | 0 | AI | CON-425 tests: reviewer mutant RVA5 (remote index regex r[0-9]+ narrowed to r[0-9]) survives (review |
| CON-441 | Task | Queued | low | 0 | AI | CON-425 tests: reviewer mutants RVA4 (unanchored refs/replace match) and RVA18 (refs/fetched/ narrow |
| CON-442 | Task | Queued | low | 0 | AI | history_secret_scan.sh: decide whether harmless replace refs need an accept-list (CON-425 review F8, |
| CON-443 | Task | In progress | High | 0 | AI | Drift-seam checks do not run on the pull-request landing path (GitHub PR merges bypass land_vehicle. |
| CON-444 | Task | In progress | Medium | 0 | AI | land_vehicle drift step 6b: untested failure branches (D9 timeout, D10 BLIND exit 2, D11 moved main, |
| CON-445 | Task | Queued | Low | 0 | AI | codegraph test suite: a T4 SKIP is invisible in the SUMMARY line and an unexpected SKIP exits 0 (lib |
| CON-446 | Bug | Queued | Medium | 0 | AI | land_vehicle publish step 6b runs the drift-check scripts from the vehicle head, so a vehicle can we |
| CON-447 | Task | Queued | Low | 0 | AI | drift-seam review nits n1-n3: T4 margin flake, topology_unsupported vs artifact_not_yet_built wordin |
| CON-448 | Bug | In progress | Low | 0 | AI | test_tripwire.sh T4 hard-coded --min-gib 400 and could not trip on a volume with more than 400 GiB f |
| CON-449 | Bug | In progress | Low | 0 | AI | scanner_gate_false_positive_repairs_test.sh e2e canon legs FAILed when superspec/open_design are not |
| CON-450 | Bug | Queued | High | 0 | AI | CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the fastcycle path-operation censu |
| CON-451 | Task | Queued | Medium | 0 | AI | CON-402 made two guard-viability mutants blind: test_repo_verify_red.sh round-5 env strip and test_c |
| CON-452 | Task | Queued | Low | 0 | AI | test_guard_destructive_paths.sh: 4 cases (R4/R6 I1, R6 M2) FAIL under the full-suite runner's fresh  |
| CON-453 | Bug | In progress | High | 0 | AI | gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-diff, binary, any attribute source |
| CON-454 | Bug | Queued | Medium | 0 | AI | gitleaks_run_scan.sh: gitleaks detect reads history without -m, so a secret added only in a merge co |
| CON-455 | Bug | Queued | Medium | 0 | AI | gitleaks_run_scan.sh: .git/info/grafts and .git/shallow in the scanned repository hide history; GIT_ |
| CON-456 | Bug | In progress | Medium | 0 | AI | workable-items add accepts a placeholder id with a second hyphen (CON-PENDING-x2) that the Markdown  |
| CON-457 | Task | Queued | Low | 0 | AI | CON-435 tests: the fake gitleaks scanner ignores --log-opts, so mutant RM6 survives the fake-scanner |
| CON-458 | Task | Queued | Low | 0 | AI | CON-435 tests: no case asserts the scanned repository, refs/replace included, is unchanged after the |
| CON-459 | Task | Queued | Low | 0 | AI | CON-435 class census covers replace refs only, not grafts, shallow, attributes or textconv (CON-435  |
| CON-460 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/continue-20261105/atm1217-replace (class D, work not on mai |
| CON-461 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r3-20261013 (class D, work  |
| CON-462 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r4-20261013 (class D, work  |
| CON-463 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r5-20261013 (class D, work  |
| CON-464 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r6 (class D, work not on ma |
| CON-465 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r7 (class D, work not on ma |
| CON-466 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r8 (class D, work not on ma |
| CON-467 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r9 (class D, work not on ma |
| CON-468 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/continue-20261105/census-followups (class D, work not on ma |
| CON-469 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/evidence-con017-94a1d28 (class D, work not on main) |
| CON-470 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/preserve-20261115/agentlabel_r7 (class D, work not on main) |
| CON-471 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/preserve-20261115/issuerule_r7 (class D, work not on main) |
| CON-472 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/preserve-20261115/stash2_anchors_11_4_205_206 (class D, wor |
| CON-473 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/held_precheck-gate-20261012 (class  |
| CON-474 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1041-v4-r7-20261013 (class D, wo |
| CON-475 | Task | Queued | Medium | 0 | AI | v73.5: land or retire the parked ref wip/continue-20261105b/ownership-wave2-r2 (class D, work not on |
| CON-476 | Task | Queued | Medium | 0 | AI | v73.5: resume or retire the parked guard vehicle case-alt (destructive-path guard) |
| CON-477 | Task | Queued | Medium | 0 | AI | v73.5: resume or retire the parked guard vehicle PE+G1 (destructive-path guard) |
| CON-478 | Task | Queued | Medium | 0 | AI | v73.5: resume or retire the parked guard vehicle idguard (git identity guard) round 9 |
| CON-479 | Bug | In progress | High | 0 | AI | forge.sh GitVerse leg: release-ensure ends UNVERIFIED-COMMIT (exit 5) for every annotated tag; the p |
| CON-480 | Task | Queued | Medium | 0 | AI | CON-479 tests: no assertion that the API token is absent from output on the new GitVerse commits/{ta |
| CON-481 | Task | Queued | Medium | 0 | AI | CON-479 tests: a 422, a 3xx and any other 2xx (201/204) answer carrying a sha in the body are not te |
| CON-482 | Task | Queued | Low | 0 | AI | CON-479 tests: a nested sha (.commit.sha, .parents[0].sha) and a curl failure on the commits call ar |
| CON-483 | Task | Queued | Low | 0 | AI | GitVerse commits/{X} also resolves branch names: a 40-hex branch named like the tag-object sha would |
| CON-484 | Task | Queued | Medium | 0 | AI | Probe whether GitFlic .commitId is the peeled commit for an annotated tag (UNCONFIRMED; CON-479 revi |
| CON-485 | Task | Queued | High | 0 | AI | GitVerse release write path (POST /releases) is LIVE-UNPROVEN and the release list answers 404: prov |
| CON-486 | Task | Queued | Low | 0 | AI | Eight vehicle landings since v73.3 were squashed; the reviewed heads are not ancestors of main (sect |
| CON-487 | Task | Queued | Low | 0 | AI | fastcycle consumer-section tests: reviewer mutants RV4 (sticky section skip) and RV7 (skip count res |
| CON-488 | Bug | Queued | Low | 0 | AI | fastcycle lib/consumer_section.sh reads FC_CONSUMER_SECTIONS_SKIPPED from the caller environment; an |
| CON-489 | Task | Queued | Low | 0 | AI | CON-097 RED test live half resolves the canon from $(pwd): mutant RV8 survives when the test runs wi |
| CON-490 | Task | Queued | Low | 0 | AI | CON-097 census pattern covers only $ROOT/ and $REPO_ROOT/ prefixes; test_render_keys_wiring_red.sh:6 |
| CON-491 | Task | Queued | Low | 0 | AI | full_suite manifest note for scripts/fastcycle/tests/lib/consumer_section.sh names only test_anchor_ |
| CON-492 | Bug | Queued | Low | 0 | AI | test_custody_sweep_red.sh: fixture proposal_golden_good_verified_hash.json derives REFUSED where ALL |
| CON-493 | Task | Queued | Low | 0 | AI | test_consumer_required_mutations.sh helper sweep reports 2 uncovered unset sites in the git-env scru |
| CON-494 | Bug | Queued | Low | 0 | AI | context/governance_subset.py, cycle/collect_baseline.py, gates/batch_bisect.py and orchestration/han |
| CON-495 | Feature | Queued | Low | 0 | AI | workable-items engine: add a note / append-body subcommand so progress paragraphs can be added to an |
| CON-496 | Task | In progress | High | 0 | AI | Declare pull-request delivery (§11.4.297) for this repository and its own submodules (operator decis |
| CON-497 | Bug | In progress | Medium | 0 | AI | CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot serve a repository that is its own consumer: own config not  |
| CON-498 | Task | In progress | High | 0 | AI | Author-only reviewer list under §11.4.297(D)(2): keep the recorded report-and-merge consumer departu |
| CON-499 | Task | Queued | Low | 0 | AI | Section 11.4.297(D)(6) calls the operator quote verbatim, but the conductor relayed it; mark it '(re |
| CON-500 | Task | Queued | Low | 0 | AI | Section 11.4.297 amendment wording nits: report-and-stop vs condition (c), 'quotes the platform's ow |
| CON-501 | Task | Queued | Low | 0 | AI | CM-PR-DELIVERY-ACCOUNT-NAME-FREE tests and coverage: adopt reviewer probes f2_glob_sibling and f1_ne |
| CON-502 | Bug | Queued | Low | 0 | AI | The hub's tracked config/delivery.conf is now read by default in every consumer's post-update run: a |
| CON-503 | Task | Queued | Low | 0 | AI | PR-delivery config, guide and records: pr_repository vs own_repositories names disagree, guide conf( |
| CON-504 | Task | Queued | Low | 0 | AI | Replace the account-name test fixtures (@-fixtures in attribution_test.go and testdata) with a dedic |
| CON-505 | Task | Queued | Low | 0 | AI | Review the personal email-like string in docs/research/quality/CROSS_PROJECT_HELIX_CODE.md (PR-deliv |
| CON-506 | Task | Queued | Low | 0 | AI | config/delivery.conf line 131 says no rulesets were found, while HelixDevelopment/constitution has a |
| CON-507 | Task | Queued | Low | 0 | AI | Jev bootstrap reports endpoints reachable=true from the toolkit cache while claude_toolkit and llmct |
| CON-508 | Task | Queued | Low | 0 | AI | Section 11.4.291 note says llmctl capacity schema 1 does not carry RLIMIT_NPROC headroom, but live l |
| CON-509 | Task | Queued | Low | 0 | AI | Owner action: vasic-digital/HelixConstitution is private and its branch protection and rulesets cann |
| CON-510 | Task | Queued | Low | 0 | AI | test_io_trace_build_map_r6_regression.sh fails on this host because unshare cannot write uid_map; re |
| CON-511 | Task | Queued | Medium | 0 | AI | ATM-1809 audit 3 follow-ups M1 to M7 and N1 to N4 of the section 11.4.297 / 11.4.298 series have no  |
| CON-512 | Bug | Queued | Medium | 0 | AI | Release template paragraph for section 11.4.297 says no config/delivery.conf and no mode: pr exist,  |
| CON-513 | Bug | Ready for testing | Medium | 0 | AI | render_release_entry.py accepts DRAFT and placeholder text in manual keys (cut_date not checked as Y |
| CON-516 | Bug | Queued | Medium | 0 | AI | tag_and_release.sh verifies with git ls-remote, which reads the remote's fetch URL, while git push u |
| CON-517 | Bug | Queued | Medium | 0 | AI | tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub repository-id de-dup and the g |
| CON-518 | Task | Queued | Low | 0 | AI | forge.sh release-ensure cannot be rehearsed before the release tag exists (tag_absent_on_forge, rc 3 |
| CON-519 | Task | Queued | High | 0 | AI | Sync-all-upstreams vehicle (sync_all_upstreams.py, round 11, NO-GO) has no tracker item on main |
| CON-520 | Task | Queued | Low | 0 | AI | Per-unit timeout budget for slow codegraph tests: test_codegraph_mcp_preflight.sh and test_unit_safe |
| CON-521 | Task | Queued | High | 0 | AI | v73.4 rehearsal-fix vehicle (provisional-line checker, round 7): Verification-line checker, dry-run  |
| CON-522 | Task | Queued | Low | 0 | AI | CON-443 review F1: mutant V02 (LDC_REF=HEAD in the lander) is not equivalent; add case D11b (HEAD de |
| CON-523 | Task | Queued | Medium | 0 | AI | CON-443 review F2: drift checks run from the candidate tree, so a pull request that rewrites its own |
| CON-524 | Bug | Queued | Low | 0 | AI | CON-443 review F3: pr_landing_check.sh builds the merge candidate under the caller's git config (sys |
| CON-525 | Task | Queued | Low | 0 | AI | CON-443 review F4: reviewer mutants RM02, RM03, RM04 and RM12 survive the pr_landing_check.sh suite  |
| CON-526 | Task | Queued | Low | 0 | AI | test_land_vehicle.sh case R5-N3b prints a run-varying count (78 vs 77) inside its PASS text, so a li |
| CON-527 | Task | Queued | Low | 0 | AI | CON-513 follow-up (review N1): reviewer mutant MV3 survives, no case puts a placeholder after a vali |
| CON-528 | Task | Queued | Low | 0 | AI | CON-513 follow-up (review N2): reviewer mutant MV11 survives, DRAFT on a non-first line of a multi-l |
| CON-529 | Task | Queued | Low | 0 | AI | CON-514 follow-up (review N3): reviewer mutant MV1 survives, no runner table with one malformed row  |
| CON-530 | Bug | Queued | Low | 0 | AI | rc_gitea_binding treats a host-table row with fewer than four TABs (no note column, or CRLF) as not  |
| CON-531 | Bug | Queued | Low | 0 | AI | render_release_entry.py verdict-word match is a prefix match: 'PASS-FULL<TAB>WITH-KNOWN' and other s |
| CON-532 | Bug | Queued | Low | 0 | AI | render_release_entry.py lets one-word lower-case angle tokens (<sha>, <todo>, <date>) and lookalike  |
| CON-533 | Bug | Queued | Low | 0 | AI | render_release_entry.py: a retest_statement starting with a blank line renders the verdict word on t |
| CON-534 | Task | Queued | Low | 0 | AI | CON-515 follow-up (carried review F5): rc_gitea_binding accepts loopback look-alike forms for the lo |
| CON-535 | Task | Queued | Low | 0 | AI | CON-513 follow-up (carried review F8): UNCONFIRMED-CUT-DATE in a field other than cut_date is not te |
| CON-536 | Task | Queued | Low | 0 | AI | test environment note: test_redact_cut.sh K8 N1 reports BLIND under bwrap --unshare-net because ssh  |
| CON-537 | Task | Queued | Low | 0 | Claude Opus 5.5 (sync r11 fixer subagent) | sync-all-upstreams: tell a failed write that changed only the work tree apart from a user edit (cont |
| CON-538 | Task | Queued | Medium | 0 | Claude Opus 5.5 (sync r11 fixer subagent) | sync-all-upstreams: change the defaults to the 2026-11-14 decision (on, online, bounded fetch-only c |
| CON-539 | Bug | Queued | High | 0 | AI | tests/security: '! grep -v … \| grep -q .' under pipefail false-passes on SIGPIPE, so gh --hostname c |
| CON-540 | Task | Queued | Medium | 0 | Conductor | Tracker intake wave 2026-11-12 (umbrella): operator request, review follow-ups and operator decision |
| CON-541 | Task | Queued | High | 0 | Conductor | Regular recursive fetch and pull of all upstreams and submodules, wired into the interactive first-t |
| CON-542 | Task | Queued | Medium | 0 | Conductor | Retest follow-up F1: leg A of test_consumer_layout_probe_retest_regression.sh accepts rc 0 or 77 for |
| CON-543 | Task | Queued | Medium | 0 | Conductor | Retest follow-up F2: the consumer-layout path (probe=1, data absent, expected FAIL) is guarded only  |
| CON-544 | Task | Queued | Low | 0 | Conductor | Retest follow-up F3: the two section 11.4.201 guards of the anchor_citations 'another consumer' SKIP |
| CON-545 | Task | Queued | Low | 0 | Conductor | Retest follow-up F4: the consumer-layout probe is a 6x copy-paste; move fc_layout_is_consumer into s |
| CON-546 | Task | Queued | Low | 0 | Conductor | Retest follow-up F5: anchor_citations dead fallback block after the new early SKIP and a wrong comme |
| CON-547 | Task | Queued | Low | 0 | Conductor | Retest follow-up F6: in canon alone token_stability skips its GOLDEN and GOLDEN-BAD sections as a wh |
| CON-548 | Task | Queued | Low | 0 | Conductor | Retest follow-up F7 and F8: commit message wording (test_triple_harness_red is an exit-code-only PAS |
| CON-550 | Task | Queued | Low | 0 | Conductor | test_anchor_citations_red: the post-needle synthetic sections never run on canon alone (lander item  |
| CON-551 | Task | Queued | Low | 0 | Conductor | test_custody_sweep_red REAL-STATE block reads stash and worktree state of whatever repository sits a |
| CON-552 | Bug | Queued | Low | 0 | Conductor | test_triple_harness_red leaves a tmp.XXXXXXXXXX harness work dir after a full run (temp-dir leak; la |
| CON-553 | Task | Queued | Low | 0 | Conductor | Multiforge r4 follow-up U3: the fg_scrub multi-line test checks substrings, not the exact output, so |
| CON-554 | Task | Queued | Low | 0 | Conductor | Multiforge r4 follow-up: the three forge docs (guide, manual, FAQ) move 'Last modified' backwards (2 |
| CON-555 | Task | Queued | Medium | 0 | Conductor | Multiforge r4 lander duties: real Roadmap-Item trailers (no placeholder) and correct Sonnet 5.5 attr |
| CON-556 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F1: the read-back glab api call has no --hostname and the tag in the API path is  |
| CON-557 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F2: abort after a failed mktemp for GL_NOTES prints 'aborted before any write' al |
| CON-558 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F3: released_at read back from the server is printed raw and never compared with  |
| CON-559 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F4: a final run over an existing PROVISIONAL-marked GitLab release says 'kept' an |
| CON-560 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F5: --gitlab-released-at without a gitlab spec is accepted silently; the future c |
| CON-561 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F6: --gitlab-released-at needs GNU date -d; BSD and macOS date refuse every value |
| CON-562 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F7: uncovered paths M03, M06, M11, M13, M15, M18, M20 (reviewer mutants survive), |
| CON-563 | Task | Queued | Low | 0 | Conductor | GitLab pre-release F8 and F9: GL_MARK wording ignores the upcoming badge; GL_NOTES created even with |
| CON-564 | Task | Queued | Medium | 0 | Conductor | GitLab pre-release S1: re-application on fix227 would clobber fix227's EXIT trap (trap finish) and l |
| CON-565 | Task | Queued | Medium | 0 | Conductor | GitLab pre-release S2: the new glab api call must go through nt (fix227's network timeout wrapper) |
| CON-566 | Task | Queued | Medium | 0 | Conductor | GitLab pre-release S3: new invocations need rows in tests/release/channels.tsv (glab api, python3, d |
| CON-567 | Task | Queued | Medium | 0 | Conductor | GitLab pre-release S4: server-derived text (read-back result, released_at) must go through fix227's  |
| CON-568 | Task | Queued | Low | 0 | Conductor | GitLab pre-release S5: under rc_env_clean glab sees only allow-listed variables; pass --hostname exp |
| CON-569 | Task | Queued | Medium | 0 | Conductor | GitLab pre-release S6: fix227's test_release_tooling_mutations.sh catalogue has no GitLab pre-releas |
| CON-570 | Task | Queued | Low | 0 | Conductor | fix227 landing note: 9 of 21 vehicle commits (9cd1539a, 66b411ef, 1089054b, 7b42614d, 34bbeb4e, b452 |
| CON-571 | Task | Queued | Low | 0 | Conductor | fix227 CON-310 amendment (vehicle id): add the leading-blanks URL shape to the rc_url_has_userinfo s |
| CON-572 | Task | Queued | Medium | 0 | Conductor | Git identity guard: record the operator decision of 2026-11-12 (night) that the strict stated-identi |
| CON-573 | Task | Queued | Medium | 0 | Conductor | Apply the hardened security scripts after independent review GO, with read-back (authorised scope on |
| CON-574 | Task | Queued | High | 0 | Conductor | Secrets found in other own-org repositories: report only (repository names and key kinds, no values) |
| CON-575 | Task | Queued | Medium | 0 | Claude | claude_toolkit Jev endpoint failover fix is owed: the operator exports CMA_JEV_PREFER=jev-typesafe u |
| CON-576 | Task | Queued | Low | 0 | Claude | Issues_Summary.md and Fixed_Summary.md print the whole description in the Summary column (export.go  |
| CON-577 | Bug | Queued | Low | 0 | Claude | workable-items add records the Opened history row as by=User whatever --created-by says (crud.go rec |
| CON-578 | Bug | Queued | Medium | 0 | Claude | workable-items fail-open: update --status outside the closed set exits 0 and changes nothing; add wi |
| CON-579 | Task | Queued | Medium | 0 | Claude | Content lint for intake batches: wire scripts/workable-items/intake_lint.py into the reporting and l |
| CON-580 | Bug | Queued | Low | 0 | Claude | workable-items reopen leaves the obsolete_details row and the Obsolete-Details body line on a Reopen |
| CON-581 | Bug | Queued | Low | 0 | Claude | workable-items update re-renders the body header and drops the Reopened-Details and Evidence lines t |
| CON-582 | Bug | Queued | Low | 0 | Claude | workable-items obsolete-details and validate accept a superseding item that does not exist (round-2  |
| CON-583 | Bug | Queued | Low | 0 | Claude | workable-items update --severity, --type, --created-by and --assigned-to leave the body's matching l |
| CON-584 | Task | Queued | Low | 0 | Claude | Remove the 154 pre-existing identity strings (home paths and user names) from the tracker database ( |
| CON-585 | Bug | Queued | High | 0 | Claude Opus 5.5 (lander subagent) | Secret scanners skip a tag that points straight at a blob or tree (PR #19 review F3) |
| CON-586 | Bug | Queued | High | 0 | Claude Opus 5.5 (lander subagent) | gitleaks_run_scan.sh: forced log options after the caller's -- and white space in --log-opts give a  |
| CON-587 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | gitleaks pre-flight refuses a clean repository on git's rename-limit warning (PR #19 review F5) |
| CON-588 | Task | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | gitleaks scan tests: kill the six surviving round-1 reviewer mutants (PR #19 review F6) |
| CON-589 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | gitleaks self-check ignores GITLEAKS_CONFIG and may fall back silently when the config file is missi |
| CON-590 | Bug | Queued | High | 0 | Claude Opus 5.5 (lander subagent) | secret_canon.hits() misses credential keys with an unlisted tail word (PR #21 review finding 1) |
| CON-591 | Bug | Queued | High | 0 | Claude Opus 5.5 (lander subagent) | Secret readers miss an unquoted IDENTIFIED BY value, heredoc values and leet or rot13 key names (PR  |
| CON-592 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | git-env census: add a --no-recurse symbolic-ref read needle and kill the SYMREF_READ survivors (PR # |
| CON-593 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | Issues.md export: CON-112 and CON-113 text '</dev/null)' breaks the pandoc render (PR #17 r10 README |
| CON-594 | Task | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | Operator decision: Ready-for-testing items that state no scheduled verification job (PR #17 r3 follo |
| CON-595 | Bug | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | tag_and_release.sh aborts when two remotes name one repository, and the vasic-digital release leg ha |
| CON-596 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | Release tests: pin the Unicode version for the pvl floors; fix the redirect order at test_tag_and_re |
| CON-597 | Task | Queued | Medium | 0 | Claude Opus 5.5 (lander subagent) | Jev decision-layer vehicle: register the round-14 NO-GO findings (PR #20 merged PROVISIONAL at fe8aa |
| CON-598 | Task | Queued | Low | 0 | Claude Opus 5.5 (lander subagent) | workable-items r6 export renders **Severity:** from the column, so a body without the line fails dif |
| CON-600 | Task | Queued | High | 0 | Conductor | Consumer Constitution change requests: tracked backlog document and one workable item per open reque |
| CON-601 | Task | Queued | Medium | 0 | Conductor | Mirror the consumer-request items to the Issues of every declared upstream (section 11.4.300 is defa |
| CON-602 | Feature | Queued | High | 0 | Conductor | Agent concurrency cap engine derived from the Constitution: max/default/min sets, environment overri |
| CON-603 | Feature | Queued | High | 0 | Conductor | Constitution command /deblock (blocker-resolution protocol, aliases /brp and /unblock) |
| CON-604 | Feature | Queued | High | 0 | Conductor | Constitution command /solo (unattended autonomous mode, aliases /afk and /autonomous) |
| CON-605 | Feature | Queued | High | 0 | Conductor | Constitution command /continue (session recovery protocol: respawn dead agents, lose no work) |
| CON-606 | Feature | Queued | High | 0 | Conductor | Constitution command /check_progress (progress tick loop: fan-out, fix pipeline, convergence and bud |
| CON-607 | Feature | Queued | Medium | 0 | Conductor | Constitution command factory /create_command (manufacture a tested, documented, landed and loaded co |
| CON-608 | Feature | Queued | Medium | 0 | Conductor | Constitution command /report_issue (alias /issue): intake, Roadmap-group assignment, item creation,  |
| CON-609 | Task | Queued | Medium | 0 | Conductor | Documentation, help and autocompletion for every Constitution command; the command prompts live in t |
| CON-610 | Feature | Queued | High | 0 | Conductor | Heartbeat as a root mechanism: minimal, event- and callback-driven, still detecting stuck work |
| CON-611 | Feature | Queued | High | 0 | Conductor | Detect endless working loops (runs that never complete or complete after days) in every consuming pr |
| CON-616 | Feature | Queued | Medium | 0 | Conductor | Ship nothing unverified: release quality gate against the union of recent releases, with a coverage  |
| CON-617 | Feature | Queued | Medium | 0 | Conductor | Release progress document mechanism: one generated, always-current progress document per upcoming re |
| CON-618 | Feature | Queued | High | 0 | Conductor | Agent labels print model names only when a switch is on (AGENT_LABEL_MODEL_NAMES, default off) |
| CON-619 | Feature | Queued | High | 0 | Conductor | Bounded sessions and lanes: handoff watchdog, lane length cap and automatic context clearing between |
| CON-620 | Task | Queued | Medium | 0 | Conductor | New version of the Constitution setup prompt (docs/prompts/setup/latest.md) carrying the token-effic |
| CON-621 | Task | Queued | Medium | 0 | Conductor | Lane agent definitions exclude tools no lane uses (Artifact and Claude Docs tools) to shrink every l |
| CON-622 | Task | Queued | High | 0 | Conductor | dispatch_stamp.sh refuses a dispatch without class= so the tier policy applies |
| CON-623 | Task | Queued | Medium | 0 | Conductor | Release and debug build trees split: the Constitution part of operator decision D-OP-4 |
| CON-624 | Task | Queued | High | 0 | Conductor | Open pull requests 48, 49 and 50: anchor 11.4.301 is claimed twice; operator acceptance owed |
| CON-625 | Task | Queued | Medium | 0 | Conductor | Section 11.4.140 amendment: prefix chains keep the inner prefix (clauses H to K), ordered by the ope |
| CON-626 | Task | Queued | Medium | 0 | Conductor | Reconcile root sections 11.4.290, 11.4.292, 11.4.288 and 11.4.156 with a consumer's recorded decisio |
| CON-627 | Task | Queued | Low | 0 | Conductor | Measure mechanical enforcement of the curriculum-derived anchors 11.4.239 to 11.4.262 |
| CON-628 | Task | Queued | Low | 0 | Conductor | Verify the backlog rows marked UNCONFIRMED and set each to landed, open or superseded with evidence |
| CON-629 | Task | Queued | - | 0 | - | Set the §11.4.238 escape-ratchet initial baseline (operator decision) |
| CON-632 | Bug | Queued | - | 0 | - | Go engine tests block over 300s when TMPDIR is on the D17 mount, 9.5s on /tmp |
| CON-634 | Bug | Queued | - | 0 | - | update.sh ap_drop: check-then-drop TOCTOU can drop another process's stash entry |
| CON-635 | Task | Queued | - | 0 | - | update.sh nits from independent review: TMPDIR glob metachars break temp reaping; merge-tree failure |
| CON-638 | Feature | Queued | high | 0 | Conductor | DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution consumer, only when the repo is v |
| CON-639 | Feature | Queued | high | 0 | Conductor | Mandatory PR-driven delivery flow with independent agent review, honouring 'never a stuck PR' |
| CON-640 | Task | Queued | high | 0 | Conductor | Documentation debt: 1283 scripts lack a docs/scripts companion guide, 452 docs lack a revision heade |
| CON-641 | Task | Queued | High | 0 | Conductor | SLSA Build Level 2 is not met: no hosted build platform, no signed provenance, no SBOM |
| CON-642 | Bug | Queued | Medium | 0 | - | No 11.4.40 retest evidence exists for the current tree while v73.4-v73.6 shipped PROVISIONAL on a no |
| CON-643 | Bug | Queued | Medium | 0 | - | scheduled-work MCP registration points at a binary no launcher builds, so the server cannot start on |
| CON-644 | Task | Queued | High | 0 | Conductor | A fresh checkout has 0 of 27 submodules initialised and no gate reports which capabilities that remo |
| CON-645 | Task | Queued | High | 0 | Conductor | The 11.4.210 operator-request auto-capture hook is not wired: no .claude/settings.json and no UserPr |
| CON-646 | Task | Queued | Medium | 0 | Conductor | 11.4.260(B)(2) observability mechanisms are absent: no correlation id across async boundaries and no |
| CON-647 | Task | Queued | Medium | 0 | Conductor | The readiness badge is a composite of the other badges, not the 11.4.260 invariant set, and no machi |
| CON-648 | Task | Queued | High | 0 | Conductor | No machine check binds the four mandated status documents to reality: an absent SLSA record, capabil |
| CON-649 | Task | Queued | Medium | 0 | Conductor | Build toolchain versions are unpinned, so rendered artifacts are not reproducible across hosts |
| CON-650 | Bug | Queued | Medium | 0 | - | install.sh downloads setup.sh from a raw URL and executes it with no digest pin |
| CON-651 | Bug | Queued | Medium | 0 | - | The tracker exporter drops the 11.4.44 revision header from the generated summaries |

## 7.1 Appendix — complete registry dump, all 616 items

The full row dump this census was computed from, in id order: every item, terminal and not-terminal, so nothing is reachable only by trusting a count.
Columns: ID | Type | Status | Severity | Reopens | Location | Owner (created_by) | Title.

| ID | Type | Status | Severity | Reopens | Location | Owner | Title |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CON-001 | Task | Queued | Low | 0 | Issues | Conductor | speckit F-A: assert the REDUCED label in the PASS verdict line |
| CON-002 | Task | Queued | Low | 0 | Issues | Conductor | speckit F-B: net_probe_state must have an undetermined state, plus an up golden-TRUE |
| CON-003 | Task | Queued | Low | 0 | Issues | Conductor | speckit F-C: NET-LIVE reduced child must record and assert net_probe_state=down |
| CON-004 | Task | Queued | Low | 0 | Issues | Conductor | speckit F-D: classify the network signature only on the failing step's output |
| CON-005 | Task | Queued | Low | 0 | Issues | Conductor | speckit F-E: scp-shaped path warning gives advice that does not work |
| CON-006 | Task | Queued | Low | 0 | Issues | Conductor | Default ROOT three levels up writes qa-results outside a standalone clone (~40 scripts) |
| CON-007 | Task | Queued | Low | 0 | Issues | Conductor | killpg N-1: fixture for the uncommitted git mv (index-only name source) |
| CON-008 | Task | Queued | Low | 0 | Issues | Conductor | killpg N-2: gitlink with no recorded name falls to the HEAD rule (documented limit) |
| CON-009 | Task | Queued | Low | 0 | Issues | Conductor | atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay trusted parent) |
| CON-010 | Task | Queued | Low | 0 | Issues | Conductor | atm1220: group Ctrl-C is delayed by a hung caller-side check (needs timeout -s KILL) |
| CON-011 | Task | Queued | Low | 0 | Issues | Conductor | atm1220 N8: census SH_EXEMPT row trusts $BASH without proving it |
| CON-012 | Task | Queued | Low | 0 | Issues | Conductor | atm1220 N9 / RW5: the guide and notes under-claim whether RW5 is killed |
| CON-013 | Task | Queued | Low | 0 | Issues | Conductor | atm1220: RW6 and RW7 are not registered as r6 rows |
| CON-014 | Task | Queued | Low | 0 | Issues | Conductor | atm1220: the full ~100-minute r6 mutation run has not been done |
| CON-015 | Task | Ready for testing | Medium | 0 | Issues | Conductor | env census F-EC1: jq detection false negatives (variable, ${X:-jq}, array, function, trailing pipe) (implemented, PROVIS |
| CON-016 | Task | Ready for testing | Low | 0 | Issues | Conductor | env census F-EC2: surviving mutants E1 (yq\|gojq) and E5 ($'...' owner) (implemented, PROVISIONAL-DONE) |
| CON-017 | Task | Queued | Low | 0 | Issues | Conductor | codegraph resync F-CG2: surviving mutants A, B, C of the resync tests |
| CON-018 | Task | Queued | Low | 0 | Issues | Conductor | codegraph_guard.sh misses a variable subcommand (codegraph "$OP" \|\| true) F-CG3 |
| CON-019 | Task | Queued | Low | 0 | Issues | Conductor | label-sync wrapper F-LS3: surviving mutants L1, L2, L4, L6 (no latency or hang assertions) |
| CON-020 | Bug | Queued | Medium | 0 | Issues | - | label-sync wrapper F-LS5: a USR1 before traps are installed kills the wrapper (pre-existing) |
| CON-021 | Task | Queued | Low | 0 | Issues | Conductor | label-sync lost-status branch untested (R2-1) |
| CON-022 | Task | Queued | Low | 0 | Issues | Conductor | jvm-daemons test: missing header cross-reference and evidence dir written under the parent toplevel |
| CON-023 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | - | test_gate_env_overrides_guarded.sh reports 116 passed / 1 failed |
| CON-024 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner R5-3: ignored files can change the code that runs while ident says dirty=clean |
| CON-025 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner R5-4: an orphan gitlink (no .gitmodules entry) is not a topology gap |
| CON-026 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner R5-5: status-model residuals and an inaccurate guide sentence |
| CON-027 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner R5-7: a forged re-chained results.jsonl record is resumed without re-judging its log |
| CON-028 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner R5-8: commit trailers name the wrong model (nit, process-doc) |
| CON-029 | Task | Queued | Low | 0 | Issues | Conductor | full-suite runner Q2-Q5: unpinned reviewer mutants need self-test rows |
| CON-030 | Bug | In progress | Medium | 0 | Issues | - | full-suite runner: sub_paths splits the status line on whitespace (submodule path with a space) |
| CON-031 | Task | Queued | Medium | 0 | Issues | Conductor | OPERATOR ACTION: review the full-suite runner excluded list and run --accept-excluded-change i@mvasic.ru |
| CON-032 | Task | Queued | Low | 0 | Issues | Conductor | post_update_hook.sh captures CONST_DIR, _pu_owner and PROJECT_ROOT with plain $(...) (newline class) |
| CON-033 | Task | Queued | Medium | 0 | Issues | Conductor | Retire ref atm1220_r9 (13 unique commits incl. the HELD snapshot) after an operator decision |
| CON-034 | Bug | Queued | Medium | 0 | Issues | - | atm1217 redirect-target class: appends to /dev/stdin or "$0" are credited by the baseline-delta check |
| CON-035 | Bug | Queued | Medium | 0 | Issues | - | env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false positives |
| CON-036 | Bug | Queued | Medium | 0 | Issues | - | census blind spots: sed-produced jq program run later; bash -c with inner single quote inside double quotes; per-line in |
| CON-037 | Bug | Queued | Medium | 0 | Issues | - | replica_for lacks a symlink-write guard |
| CON-038 | Bug | Queued | Medium | 0 | Issues | - | ownership wave 1 M1: rollback preflight does not check the ledger dir is writable |
| CON-039 | Task | Queued | Medium | 0 | Issues | Conductor | ownership wave 1 M2: mutant N9 survives (guard stopping rollback from unlinking json-entry rows) |
| CON-040 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 1 M3: mutants N2, N3, N4, N8, N10, N11 survive |
| CON-041 | Bug | Queued | Medium | 0 | Issues | - | ownership wave 1 M4: preflight may create an empty .constitution dir before refusal |
| CON-042 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 1 F6: TOCTOU only narrowed; refs never pruned; gc/doctor handling of X.refs (wave 4) |
| CON-043 | Task | Ready for testing | Medium | 0 | Issues | Conductor | frozen-evidence exclusion gate for the 64 oracle-baseline entries (implemented, PROVISIONAL-DONE) |
| CON-044 | Bug | Queued | Medium | 0 | Issues | - | the '# basis:' line is not enforced by cm_oracle_strategy_named_and_independent.sh |
| CON-045 | Task | Queued | Medium | 0 | Issues | Conductor | re-run Sonnet-reviewed independent reviews on Opus-xhigh (§11.4.209) |
| CON-046 | Bug | Queued | Medium | 0 | Issues | - | auto-commit tooling downgraded the Containers submodule pin (724d818); restored in 84084a2 |
| CON-047 | Bug | Queued | Medium | 0 | Issues | AI | Env census false positive: awk -f program attributed to jq (closure N3 negative) |
| CON-049 | Task | Queued | Medium | 0 | Issues | Conductor | CON-043 FU-1 (NF1): adopt reviewer mutants N1-N4 as killing mut() cases in test_oracle_frozen_exclusions.sh |
| CON-050 | Task | Queued | Medium | 0 | Issues | Conductor | CON-043 FU-2 (NF2): hash fixtures in the owning repository in test_oracle_frozen_exclusions.sh and add a run-from-sha256 |
| CON-051 | Task | Queued | Low | 0 | Issues | Conductor | CON-043 FU-3 (NF3): the RED steps in test_oracle_frozen_exclusions.sh assert the exit code, not the reason |
| CON-052 | Task | Queued | Low | 0 | Issues | Conductor | CON-043 FU-4 (NF4): print a stderr NOTE when an explicit --exclusions path is not a regular file |
| CON-053 | Task | Queued | Low | 0 | Issues | Conductor | CON-043 FU-5 (NF5): report a voided exclusion entry before rule 3 resolves the base |
| CON-054 | Bug | Queued | Medium | 0 | Issues | Conductor | five default-tier multitrack guard tests build their RED artifact from 'git show HEAD:' and fail on main |
| CON-055 | Task | Queued | Medium | 0 | Issues | Conductor | atm1217-base FU-1 (R2-1): widen the shell= directive value list in precheck_pack_run.py to the table measured against sh |
| CON-056 | Task | Queued | Medium | 0 | Issues | Conductor | atm1217-base FU-2 (R2-2 and R2-5): map shebang ash to dash and busybox sh to busybox, adopt reviewer mutant NM5 |
| CON-057 | Task | Queued | Medium | 0 | Issues | Conductor | atm1217-base FU-3 (R2-3 and R2-4): adopt reviewer mutants NM1, NM2 and NM3 verbatim as killing cases |
| CON-058 | Task | Queued | Low | 0 | Issues | Conductor | atm1217-base FU-4 (R2-6): assert rc == 0 in the D14 RM1 flip of test_precheck_pack_build_red.sh |
| CON-059 | Task | Queued | Low | 0 | Issues | Conductor | atm1217-base FU-5 (R2-7 and R2-8): correct the _shell_dialect docstring and decide the unknown shell= directive fall-thr |
| CON-060 | Task | Queued | Medium | 0 | Issues | Conductor | atm1217-base FU-6 (R2-10): route _symlink_is_script and base_is_shell through the main shell detector |
| CON-061 | Task | Queued | Low | 0 | Issues | Conductor | atm1217-base FU-7 (N1, N2, N4 carried from round 1): shellcheck-absent skipped PASS, LOCAL ONLY commit subject, accepted |
| CON-062 | Task | Queued | Low | 0 | Issues | Conductor | atm1217-base note (R2-9): Roadmap-Item trailers missing on bc0953e, 3be7f1a, 8ad0e53 and 17dd803 |
| CON-063 | Task | Queued | Low | 0 | Issues | Conductor | atm1217-base observation: test_precheck_pack_build_red.sh C2 chmod 000 on the live checkout breaks parallel suites |
| CON-064 | Task | Queued | Low | 0 | Issues | - | CON-047 census FU-1 (R3-1, R3-2): pin the separator's $'..' member and its neutrality in test_gate_env_census_jq_regions |
| CON-065 | Task | Queued | Low | 0 | Issues | - | CON-047 census FU-2 (R3-4, R3-5): record the known-failure row rule (reason:rc_3) and the no-allowlist-cure rule for cen |
| CON-066 | Bug | Queued | Low | 0 | Issues | - | Env census does not report double-quoted jq dump programs (jq -n "env \| keys", jq -n "\$ENV") |
| CON-067 | Task | Queued | Low | 0 | Issues | - | CON-047 census FU-3 (R3-7): record the attribution and out-of-scope reasons for the census-safe vehicle commits |
| CON-068 | Task | Queued | Low | 0 | Issues | - | CON-047 census FU-4 (R3-12): durable evidence for the census-safe rounds (bundle ref, probe corpora) |
| CON-069 | Task | Queued | Low | 0 | Issues | - | CON-047 census FU-5 (R3-8 to R3-11): nits from review round 3 of vehicle/census-safe |
| CON-070 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-applied by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-applied after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-applied after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-applied at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | CON-030 class follow-up: whitespace and line splitting of git submodule names/paths in validate_submodule.py, three gate |
| CON-071 | Bug | Queued | Medium | 0 | Issues | Conductor | multitrack_sessions.sh: 'shift 2>/dev/null \|\| true' is fatal under dash on an empty argument list, so the no-argument  |
| CON-072 | Task | Queued | Low | 0 | Issues | Conductor | Vendor the RB-05 mock claude into the constitution so the two mock-driven multitrack guards and the redpin carrier legs  |
| CON-073 | Task | Queued | Low | 0 | Issues | Conductor | Census guard tests/test_no_head_red_builder.sh scans its own positive-control copies when TMPDIR is inside tests/ (third |
| CON-074 | Task | Queued | Low | 0 | Issues | Conductor | Adopt reviewer mutant RM-1 (census file filter drops _mutation_test.sh) as a leg of the census mutation test (review R2- |
| CON-075 | Task | Queued | Low | 0 | Issues | Conductor | Census guard scope is narrower than the full-suite runner's census: 18 runner-run sh/py units are never scanned (review  |
| CON-076 | Task | Queued | Low | 0 | Issues | Conductor | HEAD-red builder detector: 25 further blind-spot shapes, header overclaims Python coverage; invert the default instead o |
| CON-077 | Task | Queued | Low | 0 | Issues | Conductor | Adopt reviewer mutant RM-3 (delete the SKIP-to-77 block) as a leg: the round-1 F4 fix has no regression guard (review R2 |
| CON-078 | Task | Queued | Low | 0 | Issues | Conductor | CARRIER_IMMUNE comment overclaims: its worker half is an equivalent mutant on this path (review R2-8, nit) |
| CON-079 | Task | Queued | Low | 0 | Issues | Conductor | Carrier visibility control needle in the redpin mutation suite is tautological (review R2-9, nit) |
| CON-080 | Task | Queued | Low | 0 | Issues | Conductor | Stale 'measured 5.6 s' timing note on the census mutation test manifest row (review R2-10, nit) |
| CON-081 | Task | Queued | Low | 0 | Issues | Conductor | Redpin carrier process is visible host-wide for about 40 s and can be counted by other sessions' bare-pgrep guards (revi |
| CON-082 | Bug | Queued | Low | 0 | Issues | Conductor | tests/layout/test_generator_atomic.sh SIGTERM legs (4) and (10e) give different verdicts on the same committed file (non |
| CON-083 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | parse_mutation.py had no test; its full-suite excluded note named the wrong importer and a test that does not cover it |
| CON-084 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | capture_fc_timer_triplet.sh checks the consumer pre-build file before refusing the stand-in-only override, so test (H15) |
| CON-085 | Bug | Queued | Medium | 0 | Issues | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | parse_mutation.py keeps the trailing double quote of the echo in the description when a mutation banner has no closing e |
| CON-086 | Bug | In progress | Medium | 0 | Issues | AI (Claude Opus 5.5, CON-031 excluded-list investigation) | full-suite manifest lacked rows for 25 census files on main ecfe4325 (26 on 7f72395), so --verify-manifest ended MANIFES |
| CON-087 | Task | Queued | Low | 0 | Issues | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-1 (review F5, F6): adopt the 7 surviving reviewer mutants of test_parse_mutation.sh and report LOAD- |
| CON-088 | Task | Queued | Low | 0 | Issues | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-2 (review F1): have a test run render_keys_ref.py against the render_keys key fixtures |
| CON-089 | Task | In progress | Medium | 0 | Issues | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-3 (review X1, X4): test_gen_lumenignore.sh prints SKIP but exits 2, cannot find lumen under the runn |
| CON-090 | Task | Queued | Low | 0 | Issues | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded FU-4 (review X3): workable-items update records an evidence path but no sha256 |
| CON-091 | Task | Operator-blocked | Low | 0 | Issues | AI (Claude Opus 5.5, CON-031 landing) | CON-031 excluded X2: two orphan reference copies under scripts/fastcycle/lib/ diverge from the copies the test uses (awa |
| CON-092 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Fastcycle consumer-data guard: skip per section, not the whole test (review F3) |
| CON-093 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Nine more fastcycle tests fail on canon alone for missing consumer data, not converted (review F13) |
| CON-094 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Manifest-triage wording nits: 24 not 26 tests, census 844 not 843, row order (review F10) |
| CON-095 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Bisect escape probe: compute the ../ depth from TMPDIR and use a per-run victim file (review F11) |
| CON-096 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Two multitrack RED tests pinned to history fail when their dependency is present (review F12) |
| CON-097 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | 62 fastcycle tests hard-code $ROOT/constitution/, so they run only when the canon directory is named constitution (inven |
| CON-098 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Eleven fastcycle tests pass alone but fail in the batch (inventory class B) |
| CON-099 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Eleven fastcycle tests show behaviour mismatches that need a root cause (inventory class C) |
| CON-100 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) (inventory  |
| CON-101 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_precheck_shellcheck_red.sh times out under load with an M11 mutation-flip traceback (inventory class D2) |
| CON-102 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Fastcycle consumer-data helper test: directory case, absolute-path-with-space, pin commit_stage/prebuild_tsv/metatest_r4 |
| CON-103 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Superspec exclusion topology guard: add a blinded-gate layout and a missing-carrier failure layout (review R2-3) |
| CON-104 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | test_multitrack_sessions_balance_autoselect.sh: align with siblings (mock override, honest SKIP) (review R2-4) |
| CON-105 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Map reason=rb05_mock_absent to a section 11.4.69 closed reason on main (review R2-6) |
| CON-106 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Tracker hygiene for CON-092..CON-101: split the per-test bundles, correct created_by, parent links (review R2-7) |
| CON-107 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (author subagent, landed by Claude Sonnet 5.5) | Clear CDPATH in the consumer-data helper root cd (review R2-5); name more sourcing tests in its manifest note (R2-8) |
| CON-108 | Bug | Queued | Medium | 0 | Issues | Conductor | ownership F1: a byte copy of a checkout can remove the shared extension tree |
| CON-109 | Task | Queued | Medium | 0 | Issues | Conductor | WIT-C02 stays open: confirm the hermetic-suite remedy with an independent review and a full-suite run |
| CON-110 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4 N1): on budget expiry timeout --foreground signals only the engine, not its git children |
| CON-111 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4): extensions FAQ item 10 still says the /constitution command is planned, not landed |
| CON-112 | Bug | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4 N8): gates run cm_label_sync_render hangs forever at a terminal under uutils timeout; struc |
| CON-113 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4 N10): adopt the reviewer's surviving mutants RV4-2, RV4-3, RV4-4, RV4-7, RV4-8 as killing l |
| CON-114 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4 N11): three documentation overclaims about the dispatcher budget and the pty test coverage |
| CON-115 | Task | Queued | Low | 0 | Issues | Conductor | ownership wave 2 FU (round 4 N5): make the C02 hermetic property hold by construction (the lint stays advisory) |
| CON-116 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI | review_record_genuine.sh used a bash array while sourced by /bin/sh tests (dash syntax error) |
| CON-117 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI | multitrack ruler suite discovered zero tests on a standalone canon, and leaked RED_MODE=0 into redpin's children |
| CON-118 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI | persistent-launch test read a present systemd user bus as absent under a clean environment and exited 2 |
| CON-119 | Bug | Fixed (→ Fixed.md) | low | 0 | Fixed | AI | fc_supervisor_unit spy socket bound a full path and failed with AF_UNIX path too long under a deep TMPDIR |
| CON-120 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI | select_sample.py lost the retroactive_state tri-state (unparseable history) when f77a7851 replaced the file from a held  |
| CON-121 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI | env-read census reported cm_github_issues_source_anchor_wired.sh:334 eval as UNCOVERED since 090e8062 |
| CON-122 | Bug | Fixed (→ Fixed.md) | high | 0 | Fixed | AI | skill-activation liveness probe read a live session as dead under pipefail, so a skill another session held could be str |
| CON-123 | Bug | Queued | medium | 0 | Issues | AI | label-sync opencode adapter is not loaded by opencode 2.x (plugin path must be a directory; serve needs auth) |
| CON-124 | Bug | Queued | medium | 0 | Issues | AI | test_run_all.sh signal cases fail when the test has no controlling terminal (full-suite units run in a new session) |
| CON-125 | Bug | Queued | medium | 0 | Issues | AI | systemd user-bus callers do not find a live bus when XDG_RUNTIME_DIR is unset (clean environments, full-suite units) |
| CON-126 | Bug | Queued | medium | 0 | Issues | AI | test_precheck_pack_build_red.sh fails when run alone (not only in a batch), and it chmods real repository files during i |
| CON-127 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | AI | test_round8_git_env CM-2/CM-3 fail: fixture copy lacks .gitignore, hook leaves scripts/deps_manifest/__pycache__ untrack |
| CON-128 | Bug | In progress | medium | 0 | Issues | AI (Claude Opus 5.5, fixu2) | multitrack supervisor watch left its sleep child running after SIGTERM, and its wiring test checked orphans by the paren |
| CON-129 | Bug | Fixed (→ Fixed.md) | low | 0 | Fixed | AI (Claude Opus 5.5, fixu2) | test_reopen_rate_red.sh needle #2 needed the sqlite3 CLI and the vendored DB path, so it failed (rc 1) in a clean enviro |
| CON-130 | Bug | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu2) | test_adapters.sh 'no orphan sleep left' check is vacuous: pgrep -P of a dead parent, global 'sleep 30' token |
| CON-131 | Bug | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu2) | test_select_sample_r5_regression.sh S3, S5 and S6 report NOT ok in a clean clone (live tracker DB / live snapshot unavai |
| CON-132 | Bug | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | SQLite readers opened with immutable=1 are blind to rows still in the WAL (F121-1, F047-3, and two older codegraph reade |
| CON-133 | Bug | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | Env-read gate eval pin hashes the first physical line only, so a continuation line of an eval can change unseen (F113-2) |
| CON-134 | Task | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | Env-read gate documents one row per eval but keys rows by (var, kind), so an identical copy shares a row (F113-3, N113-1 |
| CON-135 | Task | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | Full-suite self-test lets two reviewer mutants survive: foreign-only tracked token and unreadable DB (F047-4) |
| CON-136 | Task | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | user_bus_env.sh unit test lets two helper mutants survive (F117-1) |
| CON-137 | Task | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | Ruler aggregator unstated-reason branch has no discriminating case (F109-4, N109-1) |
| CON-138 | Task | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | Supervisor wiring test sends only SIGTERM, not SIGINT or SIGHUP (F120-1, N120-1..3) |
| CON-139 | Bug | Queued | low | 0 | Issues | AI (Claude Sonnet 5.5, fixu3) | test_reopen_rate_red.sh falls back to the canon DB whenever the consumer DB is absent, without saying so (F121-2) |
| CON-140 | Task | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu landing) | Slicer test C2a parse leg is still a carrier match: any FAIL evidence that contains "syntax error" satisfies it (F099-4, |
| CON-141 | Task | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu landing) | C2a mutants harness lets 7 of 8 reviewer mutants survive and never proves its cases reached their precondition (F099-5,  |
| CON-142 | Bug | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu landing) | C2a mutants harness leaks its temp tree on SIGTERM under dash because it traps EXIT only (F099-8, N099-2, N099-4) |
| CON-143 | Task | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu landing) | Slicer test C2a FAIL message does not say BLIND and does not quote the shellcheck check verdict, files_linted or the pac |
| CON-144 | Bug | Fixed (→ Fixed.md) | medium | 0 | Fixed | AI (Claude Opus 5.5, fixu landing) | Env-read gate CM-GATE-ENV-READS-ALLOWLISTED fails on main: BLK read-before-assign in the PR-delivery and release-gate an |
| CON-145 | Task | Queued | low | 0 | Issues | AI (Claude Opus 5.5, fixu landing) | Full-suite manifest auto note of scripts/fastcycle/tests/run_all.sh says 12 heavy members while 14 are listed (N099-7) |
| CON-146 | Bug | Fixed (→ Fixed.md) | High | 0 | Fixed | Claude Opus 5.5 (full-suite fix subagent) | custody_sweep.py: stash patch from git stash show -p is garbled on git 2.53.0, so every stash land is refused |
| CON-147 | Bug | In progress | Medium | 0 | Issues | Claude Opus 5.5 (full-suite fix subagent) | host_guard.sh: live thread limit unreadable under dash (ulimit -u), so every shard plan is clamped to N=1 |
| CON-148 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (full-suite fix subagent) | test_custody_sweep_r6: guard-viability pattern misses the Python 3.14 TypeError wording |
| CON-149 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (full-suite fix subagent) | test_fc_common_run_gate_reaped_r6: dash echo turns the literal backslash-n into a newline |
| CON-150 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (full-suite fix subagent) | handoff_i4, handoff_r9, custody_sweep_r17: prose with fail words after the summary line, runner reads ERROR |
| CON-151 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (full-suite fix subagent) | test_gate_shard_r3 B1: the M3c mutant copy cannot import fc_common, never plans, and is misread as not flipped |
| CON-152 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_foundational_mutations.sh spins one CPU after a process-group TERM and leaks its work dir (up to 334 MB) on KILL |
| CON-153 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | triple harness fails standalone on the signal-window checks (postwait, postcanary), about 815 s at load about 30 |
| CON-154 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_foundational_mutations.sh 900 s bound is too tight on a loaded 16-CPU host |
| CON-155 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | test_host_guard_red.sh no-prlimit branch lowers the limit with sh -c 'ulimit -u', which dash rejects |
| CON-156 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | Census gate for test PASS branches that print fail words after the summary line |
| CON-157 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (custody/host_guard fix round 2 subagent) | custody_sweep stash_files_touched lists only the source path of a rename and misses C-quoted paths |
| CON-158 | Bug | In progress | High | 0 | Issues | Claude Opus 5.5 (custody/host_guard structural round 3 subagent) | meta_test_verification.sh renamed a submodule and sed -i edited the tracked gate in place, and its mutation 2 was a synt |
| CON-159 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude Sonnet 5.5 (fsfix6 lander subagent) | CON-158 census wording overstates coverage: every decision point matched by the closed operator list, not every decision |
| CON-160 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude Sonnet 5.5 (fsfix6 lander subagent) | EP2V does not pin stash_index_unpatched True vs None and no fixture makes git fail (reviewer mutants Y12, Y14 survive) |
| CON-161 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude Sonnet 5.5 (fsfix6 lander subagent) | host_report probe_thread_headroom arithmetic and thr-is-None guard have no canon-runnable test (reviewer mutants Y4, Y5, |
| CON-162 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude Sonnet 5.5 (fsfix6 lander subagent) | fsfix6 review nits: census timeout kill misses timeout's process groups, ledger KILLED-key staleness, porcelain git diff |
| CON-163 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py: REUSED could reuse a damaged runner (whole-tree + launcher check), duplicate list anchors were not re |
| CON-164 | Task | In progress | Medium | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | CON-147 decided Option A: default runner patch set of fk_index_patch.py is the tested set fkidx1,resolve1,resolve2 (lock |
| CON-165 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | test_resolve1.sh: R5 probe used a cpp ref the 1.6.2 vue resolver rejects; helper exit statuses were discarded (P5 ran te |
| CON-166 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U01-U46 read the host's real /proc/meminfo and df, so a busy or small host failed ~32 cases |
| CON-167 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U28 and U35 fail intermittently under host load (newly visible once CON-149 removed the preflight fail |
| CON-168 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | test_unit_safe.sh U59 fails when TMPDIR is deep: the r1 check greps the full source path the tool truncates to 200 chara |
| CON-169 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner: a Go unit whose module dependency is not in the offline module cache was FAIL; now a named SKIP (clos |
| CON-170 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py fkidx1 counts LIST_RE matches, not list openers: a commented opener before the real list merges into o |
| CON-171 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | fk_index_patch.py REUSED path removes <dst>.partial without a lock; a concurrent --force build of the same key could los |
| CON-172 | Task | Obsolete (→ Fixed.md) | Low | 0 | Fixed | Claude Opus 5.5 (fix-vehicle subagent) | Operator question: should the codegraph_safe.sh writer default (fkidx1,resolve1) follow the CON-147 Option A runner defa |
| CON-173 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner Go units are not fully offline: with GOPROXY=off and no GOSUMDB, a partial go.sum made Go contact sum. |
| CON-174 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | fastcycle tests: test_check_deps.sh signal race and cost; test_cycle_report_red/s12 FAIL in canon and give empty mutatio |
| CON-175 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | full-suite runner Go units: a go.sum with only the zip line plus an empty module cache hides the go.sum gap (SKIP where  |
| CON-176 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fix-vehicle subagent) | fastcycle tests: patch-machinery whole-tree manifest does not pin the launcher bin/codegraph content (reviewer mutant RP |
| CON-177 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fix-vehicle subagent) | fastcycle tests: U65 reads only the first logged df path, so a df on the target followed by a df on HOME survives (revie |
| CON-178 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fix-vehicle subagent) | fc_require_items residual nits: NULL-id rows count as items present, LIKE is case-insensitive, a foreign register with a |
| CON-179 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fix-vehicle subagent) | full-suite runner Go classifier nits: file paths with a space give a false FAIL; the mutation harness decodes anchors wi |
| CON-180 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fix-vehicle subagent) | status of items fixed in the full-suite vehicle must be set at landing (CON-146, CON-149, CON-152 and others stay Queued |
| CON-181 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | cycle_report s12 wrapper: the temp copy of stdout is not removed when the outer process is killed (no trap) |
| CON-182 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (fix-vehicle subagent) | full-suite vehicle merge messages must say how a census conflict was resolved |
| CON-183 | Task | Ready for testing | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Mutation harness cannot see Part 4: test_consumer_required_helper.sh skips Part 4 when FC_HELPER_UNDER_TEST is set, so a |
| CON-184 | Task | Ready for testing | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | fc_require_items id contract: a lowercase letter inside the prefix (AtM-5) is a usage error but no fixture asserts it; m |
| CON-185 | Task | Ready for testing | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | L29 calls bad, not SKIP-with-reason, on a host with no UTF-8 locale that classes A-umlaut as [:upper:] (review round 8 N |
| CON-186 | Task | Ready for testing | Low | 0 | Issues | Claude Sonnet 5.5 (fixu follow-up subagent) | fixu landing review follow-ups M1, M2, M3: case 11c closure-by-location, runner guide acceptance wording, tracked resolv |
| CON-187 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fixu follow-up subagent) | CON-099 reached GO-with-follow-ups at round 3 with no section 11.4.276(E) convergence assessment recorded (fixu landing  |
| CON-188 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fixu follow-up subagent) | fixu landing review notes N1 and N2: no CHANGELOG entry for the landing; main red on the env-reads allowlist gate until  |
| CON-189 | Task | Ready for testing | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Case 11c pins no unknown-id-only stale row: reviewer mutant Y3 (drop stale += 1 for an unknown id) survives (fixu follow |
| CON-190 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Runner guide acceptance paragraph: per-commit relay wording, unsupported instance label, stale 44-row opening, undersold |
| CON-191 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Tracked resolve1 proposal says not applied though e6b16598 applied it; CON-187 should cite the tracked round-3 inputs (f |
| CON-192 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (lander subagent) | Census CLI gate_env_census.py crashes with a traceback on --help; reject unknown options with exit 64 and a test (CON-14 |
| CON-193 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (lander subagent) | Guard test_con144_blk_read_order.sh mutant M1 re-checks the census rather than mutating the gate under test (CON-144 rev |
| CON-211 | Task | Ready for testing | Low | 0 | Issues | - | Writer default patch set of codegraph_safe.sh follows the fk_index_patch.py registry default (one source of truth: fkidx |
| CON-212 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (cg117 subagent) | test_unit_safe.sh U59 fails when TMPDIR is long: r1 matches the untruncated limits-file path text while codegraph_safe.s |
| CON-213 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | - | Link CON-172 to CON-211 (same review question I6-2) and close CON-172 once the operator decision record is confirmed (cg |
| CON-214 | Task | Queued | Low | 0 | Issues | - | codegraph_safe.md: refresh or drop the stale line citations in the rows edited by CON-211 (cg117 review M2) |
| CON-215 | Task | Queued | Low | 0 | Issues | - | test_unit_safe.sh U38: add d6 for an empty CG_SAFE_PATCHES="" falling back to the registry default, plus the matching mu |
| CON-216 | Bug | Fixed (→ Fixed.md) | Low | 0 | Fixed | - | CON-161 follow-up: pin reason=unmeasured when FC_GUARD_THREADS is unset and ps fails (reviewer mutant RD survives) |
| CON-217 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | - | CON-162 follow-up: pin the section 11.4.263 refusal of kill_session for sid 0, 1, negative and non-int (reviewer mutant  |
| CON-218 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | - | CON-162 follow-up: test the STALE-on-KILLED wiring in main() of the decision-mutant census (reviewer mutant RI survives) |
| CON-219 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | - | CON-159 follow-up: the census wording guard only matches the three historical phrases (reviewer mutant RH survives) |
| CON-220 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | - | CON-162 follow-up: decide whether a ledger key whose mutant is KILLED-TIMEOUT is flagged STALE |
| CON-221 | Task | Queued | Low | 0 | Issues | - | CON-162 n3 own item: stash_index_unpatched uses porcelain git diff --quiet (diff.ignoreSubmodules, external drivers) ins |
| CON-222 | Task | Ready for testing | Low | 0 | Issues | - | CON-185 follow-up: a skipped L29 leg does not change the helper suite's result (reviewer mutants RV-E and RV-F survive) |
| CON-223 | Task | Ready for testing | Low | 0 | Issues | - | CON-185 follow-up: an ambient FC_L29_CANDIDATES value is honoured silently and can turn L29 into a SKIP |
| CON-224 | Task | Ready for testing | Low | 0 | Issues | - | CON-183 follow-up: reviewer mutant RV-C (pwd -P in the consumer-root resolution) survives; add a symlinked consumer-root |
| CON-225 | Task | Queued | Low | 0 | Issues | - | fu_b review nit N2: the CON-183 evidence file cites 2 failing checks for M4 at 0ca66af7, the vehicle head gives 6; the b |
| CON-226 | Task | Ready for testing | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | v73.4 release tooling: tag_and_release, derive release facts, render release entry, killpg guards (vehicle rel734) |
| CON-227 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: tests that kill the 7 surviving reviewer mutants T2-T6 (tag_and_release.sh) and D1, D5 (derive_releas |
| CON-228 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: derive_release_facts.sh exits 0 with a partial set of facts when a tracker column is missing |
| CON-229 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: the v73.4 entry template's waiver wording 'recorded operator override' overclaims a decision that may |
| CON-230 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: FINAL precondition 2 in the v73.4 template must not accept a section 11.4.271 waiver in place of the  |
| CON-231 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: template fixed status/severity keys let a new value at cut time drop silently from the release entry |
| CON-232 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: the shipped-template smoke case in test_render_release_entry.sh is skipped silently unless RRE_FACTS  |
| CON-233 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: tag_and_release.sh counts gitea publisher exit code 3 as a gap, but rc 3 also covers configuration fa |
| CON-234 | Task | In progress | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-226 follow-up: review nits n-1 to n-5 (changelog marker count, shellcheck level, --release URL check, fetch stderr,  |
| CON-235 | Task | Ready for testing | Low | 0 | Issues | AI (lander fu_c, Opus 5.5) | Full-suite runner: --accept-excluded-change replaces a symlinked excluded-set lock instead of refusing it |
| CON-236 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | AI (lander fu_c, Opus 5.5) | Full-suite mutation harness runs a duplicate mutant id twice instead of refusing it |
| CON-237 | Task | Queued | Low | 0 | Issues | - | tests/test_consumer_required_helper.sh fails when run directly under dash (bash shebang, sourced bash library scripts/li |
| CON-238 | Task | Queued | Low | 0 | Issues | - | Consumer-required helper: L16 pins a NULL-only id register as SKIP; record the direction under section 11.4.201(4) (revi |
| CON-239 | Task | Queued | Low | 0 | Issues | - | Consumer-required helper: L17 pins a leading-space id (' ATM-953') as SKIP, the non-conservative direction under section |
| CON-240 | Task | Queued | Low | 0 | Issues | - | Apply operator decision 'allow and log' for vendor/ trees of undecidable ownership (G4-1, relayed 2026-11-11): treat as  |
| CON-241 | Task | Queued | Low | 0 | Issues | AI | CON-216 follow-up: no test drives the success path of the thread read in _read_ulimit_threads (reviewer mutants RV2 and  |
| CON-242 | Task | Queued | Low | 0 | Issues | AI | CON-218/CON-220 follow-up: the census main() message for a KILLED-TIMEOUT ledger entry overstates (says the equivalence  |
| CON-243 | Task | Obsolete (→ Fixed.md) | Low | 0 | Fixed | AI | CON-222 follow-up: run_all.sh counts the new exit 77 of the helper test as FAIL and has no tier awareness for the heavy  |
| CON-244 | Task | Queued | Low | 0 | Issues | AI | CON-219 follow-up: the census wording guard uses a closed verb list (reviewer RV6b 'exercises all decision points' passe |
| CON-245 | Task | Queued | Low | 0 | Issues | AI | CON-216 follow-up: ps with exit 0 and empty output reads as 0 threads (full headroom) in _read_ulimit_threads; optional  |
| CON-246 | Task | Queued | Low | 0 | Issues | AI | CON-235 follow-up (review M-1): excl_accept opens its temp file lock_path+'.tmp.<pid>' with a plain open that follows a  |
| CON-247 | Task | Queued | Low | 0 | Issues | AI | CON-235 follow-up (review M-2): a lock reached through a symlinked config/ directory passes the islink check and the loc |
| CON-248 | Task | Queued | Low | 0 | Issues | AI | CON-235 follow-up (review N-1): the full-suite guide should state that a symlink swapped in between the islink check and |
| CON-249 | Task | Queued | Low | 0 | Issues | Claude | CON-033 M5: owed anchors seam (regenerate_if_stale + index_commit_seam + post_update index freshness) |
| CON-250 | Task | Queued | Low | 0 | Issues | Claude | CON-033 RM1: land the review-round budget boundary suite |
| CON-251 | Task | Queued | Low | 0 | Issues | Claude | CON-033: regenerate the review_record sub-clause kill ledger under the new sweep name, and schedule the sweep |
| CON-252 | Bug | Queued | Medium | 0 | Issues | Claude | SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main |
| CON-253 | Task | Queued | Low | 0 | Issues | Claude | kedge gitlink removal: operator ratification (section 11.4.122) |
| CON-254 | Bug | Queued | Medium | 0 | Issues | Claude | select_sample: stale mutation anchor SS_N3_negative_gap_retroactive |
| CON-255 | Bug | Reopened | Medium | 1 | Issues | Claude | fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode prints 'INT' (review R |
| CON-256 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | Claude | store tier: no case kills reviewer mutant RVM-B (ledger_path dropped from _store_tier's paths) (review R2-F2) |
| CON-257 | Bug | Reopened | Medium | 1 | Issues | Claude | review_record suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS (review R2-F3) |
| CON-258 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude | fc_timer mutation FTM-3 is killed by the SigIgn check only on bash 5.2: record it (review R2-F4) |
| CON-259 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude | sweep red test: no HUP/INT exit case, no N_ROWS != N_TODO refusal case; two suites missing from SUITES (review R2-F5) |
| CON-260 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude | dispatch stamp: reviewer mutant DSM-B (policy precedence swapped) survives all five suites (review R2-F6) |
| CON-261 | Bug | Queued | Medium | 0 | Issues | Claude | test_review_record_backfill_evidence_r2_regression.sh exits 2 when run as sh (its shebang), on main 9eea893 too |
| CON-262 | Task | In progress | Low | 0 | Issues | Claude | Wider SKIP class: suites and runners that print SKIP but exit 0, and run_all.sh labels exit 77 FAIL |
| CON-263 | Task | Operator-blocked | Low | 0 | Issues | Claude | CON-033 round 4: accept two excluded-lock rows (review_record_guard_analyzer.py, sweep_review_record_subclauses.sh) |
| CON-264 | Task | Queued | Low | 0 | Issues | Claude | CON-033: run the review_record R4-CAP proof legs on a schedule (they SKIP when TMPDIR is under a home directory) |
| CON-265 | Task | Ready for testing | Medium | 0 | Issues | Conductor | CON-033 round 4 (structural): path-resolution and store-tier class fixed against a kernel oracle; the R4-CAP legs run on |
| CON-266 | Task | Queued | Low | 0 | Issues | Claude | CON-033 R7-M1: extend mutate_tier_legs.py to the module constants the tier reads and to cmd_gate's consumption of the ti |
| CON-267 | Task | Queued | Low | 0 | Issues | Claude | CON-033 R7-M2: self-test RED for mutate_tier_legs.py (a planted survivor must make it exit 1; a generator that drops mut |
| CON-268 | Task | Queued | Low | 0 | Issues | Claude | CON-033 R7-N1: mutate_tier_legs.py --keys must compute equivalence-key staleness against the full enumeration, not the f |
| CON-269 | Task | Queued | Low | 0 | Issues | Claude | README-link review F1: 164 docs/*.md are not linked from README, contradicting the R18 'no orphan under docs/' claim (se |
| CON-270 | Task | Completed (→ Fixed.md) | Low | 0 | Fixed | Claude | README-link review F2: no gate CM-README-DOC-ENTRYPOINT-COMPLETE (silent gate debt, section 11.4.227(A)) |
| CON-271 | Task | Queued | Low | 0 | Issues | Claude | README-link review F3: commits carry 'Roadmap-Item: none-doc-only', which is not an item id (section 11.4.293(A)) |
| CON-272 | Task | Queued | Low | 0 | Issues | Claude | README-link review F4: README Fixed header cell lists revisions only up to R14 (R15 to R23 missing) |
| CON-290 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-minted by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: tree_state hashes ignored files in the root only, so an ignored write inside a submodule is not detec |
| CON-291 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 4 fixer subagent); re-minted by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: tree_ident splits git status and submodule status output with str.splitlines() (CON-030 round 4 class |
| CON-292 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 2e8cfb90 merge by Claude Opus 5.5 (CON-030 round 5 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: the resume context omits --timeout and the --env-extra variables, so a changed timeout or variable va |
| CON-293 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 27dcf518 merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 9cd7cacd merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the 64ac151d merge by Claude Opus 5.5 (CON-030 round 6 fixer subagent); re-minted after the fc57ad0c merge by Claude Opus 5.5 (CON-030 round 7 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test: one run lost files from its own mktemp tree mid-run (8 FAIL, cause unknown, re-run passed) |
| CON-294 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 8 fixer subagent); re-minted at the landing on main f25acdee by Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner: guide census near-marker test does not cover blank glyphs or look-alike letters that are not Default_ |
| CON-295 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner guide and test comment overstate the range-drop detection of section 2e (CON-030 review r8 N1) |
| CON-296 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test oracle shares the engine formula; compare marker_ignorable with the perl-derived set (CON-03 |
| CON-297 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner self-test NEG control does not prove the BAD comparison path can see a dropped range (CON-030 review r |
| CON-298 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (CON-030 round 8 lander subagent) | full-suite runner mutation table should adopt reviewer mutants M8c and M8b as rows (CON-030 review r8 N4) |
| CON-299 | Task | Queued | medium | 0 | Issues | - | land_vehicle lander: land reviewed vehicle bundles onto main of every upstream (scripts/release/land_vehicle.sh) |
| CON-300 | Task | Queued | Low | 0 | Issues | Claude Sonnet 5.5 (fixer subagent, vehicle/fix227 round 3) | CON-234 follow-up: derive_release_facts.sh in a shallow clone prints a silently truncated commit count (G6 of review fix |
| CON-301 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: tag_and_release.sh prints the GitHub repository id returned by gh api without checking that it is a n |
| CON-302 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: known limits of the redact-then-cut helper (parameter value with a raw blank or & # ; quote < >, a cr |
| CON-303 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (fresh-instance structural fixer subagent, vehicle/fix227 round 4) | CON-234 follow-up: the SIGINT trap of the release scripts is not exercised by a test |
| CON-304 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up (J7): a guard that refuses pkill / killall / pgrep -f driven signals in agent sessions |
| CON-305 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | Incident (J7): unscoped pkill -f "sleep 30" -P 1 run by the round-4 release-tooling fixer; effect UNKNOWN |
| CON-306 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: release scripts run network commands unbounded when timeout(1) is absent |
| CON-307 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-5 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: after SIGKILL the release scripts leave their 0700 run directory (release notes, local stderr) |
| CON-308 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-6 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: limits of the round-6 channel census (static instrument; runtime recorders only for the publisher) |
| CON-309 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-6 structural fixer subagent, vehicle/fix227) | CON-234 follow-up: rc_env_lockdown drops proxy variables, so the release scripts cannot reach a remote through a proxy |
| CON-310 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-7 structural fixer subagent, vehicle/fix227) | CON-234 follow-up (L7): a remote URL with an ssh user name or a token in its query string is not refused by the release  |
| CON-311 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (round-7 structural fixer subagent, vehicle/fix227) | Follow-up of CON-234 L5: 35 scripts outside tests/release trap INT or TERM with a cleanup handler that does not exit, so |
| CON-312 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (lander subagent) | Installer SIGPIPE under pipefail: a pipe into an early-exit reader (grep -q) reads a match as no match |
| CON-313 | Bug | In progress | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | workable-items engine: close and sync md-to-db rewrite items.created_at; restore-created-at repairs rewritten rows |
| CON-314 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (lander subagent) | Installer timeouts hang under uutils timeout when the command touches the terminal (SIGTTIN/SIGTTOU not ignored at every |
| CON-315 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Follow-up filing wave 2026-11-15: register the approved review follow-ups through the engine (deduplicated per section 1 |
| CON-316 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security scripts R4-1: forge branch-protect keys-file mode check is untested for mode 0604 (reviewer mutant V9 survives) |
| CON-317 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security scripts R4-2: the '.netrc is not used' claim of the forge branch-protect script has no test (mutant V7 survives |
| CON-318 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security scripts R4-3: the test-only loopback exception is wider than documented (mutants V3, V13) |
| CON-319 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security scripts R4-4: mutant V15 is probably equivalent; record the equivalence proof or add a killing test |
| CON-320 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security scripts R4-5: re-run part 1 of the round-3 mutant set on the final tree |
| CON-321 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Security apply: record the second evidence leg on the next ordinary push |
| CON-322 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | Codeberg: force-push blocking cannot be read back (Forgejo 17.0.0 has no enable_force_push field) |
| CON-323 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Terminator: verify the GitHub Actions disable leg and that Dependabot runs stop |
| CON-324 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Terminator Dependabot change: mint a real id for the placeholder trailer CON-PENDING-TERMINATOR-DEPENDABOT (commits 347d |
| CON-325 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | Host tmux scope hits pids.max=6000 repeatedly (pids.events max 285 to 380); uutils sort/comm fail with EAGAIN |
| CON-326 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | llmctl svc_hook gate depends on /dev/shm ownership and leaves a failed unit that does not heal itself |
| CON-327 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | llmctl-llama@decide-kev-08b: identify the sender of SIGTERM behind the about 82 s start/stop cycles |
| CON-328 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | Jev gate: an uppercase HTTPS:// JEV_BASE_URL sends the decision body without the key pin to an unpinned origin (jev-gate |
| CON-329 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Jev MCP: JEV_MCP_MAX_ATTEMPTS of 0 or less means 1 attempt while the gate maps the same values to 3 (jev_mcp.py:452 vs j |
| CON-330 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Jev toolkit tests: the default-value tests are one-sided, a larger default passes (mutants X03, X07, X09 survive) |
| CON-331 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Jev toolkit CHANGELOG over-claims the round-3 test coverage (request timeouts have no non-integer case) |
| CON-332 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Jev toolkit: the CMA_JEV_LIVE=1 default cites an operator decision of 2026-11-12 that cannot be resolved |
| CON-333 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix227 honest limit N-2: under a client 'SendEnv *' the base-list values of the release scripts reach the network child  |
| CON-334 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F4: git autostash and rebase --root write commits with the config identity |
| CON-335 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F5: a carried placeholder author passes the PreToolUse mode (git am); only the git hooks catch it |
| CON-336 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F6: raw object writers (hash-object -t commit, mktag) are not in guide section 8, and the tag tagger  |
| CON-337 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F7: the guide's 'pull' class row disagrees with the code (--squash, --no-commit, pull.rebase) |
| CON-338 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F8: the class-table ground-truth script cited at guide line 113 is not in the repository |
| CON-339 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F9/F10: conservative-refusal wording; option table version GIT_OPT_VERSION is never compared with the |
| CON-340 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard F11-F13 test gaps: rebase --continue (RV5), am --continue/--skip, tag -s/--sign (RV8), fallback word  |
| CON-341 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard: the identity source is the hook environment, not the Bash tool shell |
| CON-342 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard survey: the 100-command sample rerun of r5 (64/100) is not reproduced; only 63 refusals were kept |
| CON-343 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard: a git command assembled from split variables (a=g; b=it; nice $a$b $c$d) is not recognised |
| CON-344 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Git identity guard: bash 3.2 decodes \c?, \c\\ and a trailing \c differently from the bash-5 value the guard uses |
| CON-345 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander round-2 nits: re-verify which of R2-F3, R2-F7 and R2-F10 are still open in scripts/release/land_vehicle.sh |
| CON-346 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander R2-F12: confirm the lander test's recursive deletes all go through safe_rm_rf (section 11.4.287(B)) |
| CON-347 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander R7-C: LAND_VEHICLE_EXEC=$$ with exec bash -O nocasematch skips the clean re-run; an exported function 'env' blind |
| CON-348 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander R7-M: add probe Q02 (case-insensitive newness check) |
| CON-349 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander R7-S: the static T5 force-push grep misses "+$local_main:..."; add a behavioural push-argv guard (also round-2 R2 |
| CON-350 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander R7-N: newness greps at land_vehicle.sh lines 721, 723 and 813 fail open on grep exit status 2 |
| CON-351 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Lander: a gitlink to a commit that exists on no remote lands (scenario A8); state the limit in the header |
| CON-352 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer timeout census refuses equivalent trap spellings (SIGTTIN SIGTTOU, "", reversed order; mutant RM-6) |
| CON-353 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer timeout census: the evidence tool census_new.py.txt differs from the census in the test; README sections 1 and |
| CON-354 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | scripts/label-sync/render/statusline.sh:91 sets the TTIN/TTOU ignore for head -n 1 too |
| CON-355 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer lock pid read: check-then-open race in hi_lock_pid and up_lock_pid ([ -f ] && [ ! -L ] then timeout 5 head -c  |
| CON-356 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | 1972 python3 invocations without -I repo-wide: classify each site and add a census gate |
| CON-357 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | cm_installer_no_push_no_force.sh reports SOURCE-FAILED on a relative --file |
| CON-358 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Timeout sites the installer census cannot see: binaries, submodule installers, run-time names and extensionless scripts |
| CON-359 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix227 G2: C43b's label 'every caller-started git visible' is stronger than its needle (mutant RM9 survives C43b) |
| CON-360 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix227 G3: N5b proves final_exit exists, not that the real end path calls it (mutant RM6 survives); RTM_EXIT_SELFTEST sh |
| CON-361 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix227 G4: c43 tools hard-code the scratch path; landing_gate14.sh has no standing test (LG2 survives); landing output o |
| CON-362 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix227 K8 N2 accepts the loop-guard mutant B2 under a soft descriptor limit of 1024; count the passes |
| CON-363 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE scanner false negatives: until read, while read ... && cond, od -N, xxd -l, jq input, tee >(early-exit |
| CON-364 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer test_round8: the stale index.lock branch (a5ee2ab4) is never exercised (M9 survives); the pgid==pid guard has  |
| CON-365 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer hi_reset_shell_state does not reset globskipdots or varredir_close |
| CON-366 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE round-2 evidence directory is not linked from README or CHANGELOG (section 11.4.212) |
| CON-367 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at applier: a backslash in evidence_file gives a false BLIND (sha256sum escaping plus cut -c1-64) |
| CON-368 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at: whitespace normalisation differs between the applier and the engine (TrimSpace), giving exit 1 inste |
| CON-369 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Engine created_at round 4 nits: MV12 text wrong, fileSHA256 unnamed, a refusal-table test missing from CENSUS_TESTS, tai |
| CON-370 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at: --root / gives the glob //* and every row reads BLIND |
| CON-371 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at: the plan is read with IFS=$'\t', which collapses empty columns |
| CON-372 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fastcycle_sibling_search_test.go leaves a wi-fastcycle-siblingsearch-bin-* temp dir behind |
| CON-373 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Destructive-path guard allows 'sh -s foo' (code from stdin, P07) |
| CON-374 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Destructive-path guard allows a shell fed from a function body (f() ( sh ); echo P \| f 2>x, S08b) |
| CON-375 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Destructive-path guard: "${x:-'}" is parsed differently than by an outer dash (A01) |
| CON-376 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Retest C-5/C-7: traceability and temp-dir leaks of test_check_deps (leaked=6) and repo_verify (leaked=2) |
| CON-377 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | CON-030 merge 66ad6efe follow-ups: M1 run the mutation table on the merged engine, M2 CHANGELOG entry and re-mint map, N |
| CON-378 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | fix216 follow-ups F2 (CON-185 Verification line expects rc 0 where rc 77 is now by design) and F7 (CON-216 is Type Task  |
| CON-379 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | Claude Opus 5.5 (filing subagent) | v73.4 wrap-up: README.md and docs/CONTINUATION.md are stale (badge row, latest tag, remotes, pin table, release table, r |
| CON-380 | Task | In progress | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4 wrap-up: CHANGELOG first heading and release record for the cut (tag_and_release preflight requires the heading) |
| CON-381 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4: the section 11.4.40 --include-heavy retest and section 11.4.185 confirmation of the v73.4 candidate are owed (ret |
| CON-382 | Task | In progress | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4 waiver: record the section 11.4.271 waiver (authoriser, expiry, source) and fix the draft wording 'relaxes (L7)' |
| CON-383 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4: the release template amendment conflicts with fix227 and is neither landed nor reviewed |
| CON-384 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4: the vasic-digital GitHub mirror release API returns 404 (record as a GAP and re-check at tag time) |
| CON-385 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | v73.4: register the audit-3 follow-ups M1-M7 and N1-N4 as tracked items |
| CON-386 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | A tests/jev/fixtures/jev_server.py process outlives its test (observed alive for about 4 h under systemd --user) |
| CON-387 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Restore CON-308's created_at when the tracker-intake vehicle lands (deliberately not applied with CON-243 in 464cd498) |
| CON-388 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Follow-up filing wave 2 2026-11-15: register the follow-ups the audit found missing (installer SIGPIPE r2 F2/F6, engine  |
| CON-389 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Installer SIGPIPE scanner: a backtick command substitution inside an assignment makes the lexer report 'cannot lex' (rc  |
| CON-390 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Reviewer-process incident (SIGPIPE r2 F6): a sed range evaluated with empty SB/REPO/INSTALLER variables wrote to / (ever |
| CON-391 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | workable-items engine: an unchanged sync db-to-md then md-to-db round trip rewrites description on 38 rows and sets seve |
| CON-392 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Decide the 226 tracker rows whose created_at is later than their first item_history event (restore with restore-created- |
| CON-393 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | CON-243 is restored to its Opened time but its same-second siblings CON-242 and CON-244 keep 15:38:57 (created_at non-un |
| CON-394 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at: evidence is checked only against the sha256 the caller names; read it from a committed git blob so a |
| CON-395 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | workable-items: group set --item, repair-bodies, version-tags and sync md-to-db write no item_history rows |
| CON-396 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (filing subagent) | workable-items: close drops forensic_anchor, closure_criteria, composes_with, parent_atm_id, session_ref, version_tags;  |
| CON-397 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | Tracker-intake vehicle b48091ea holds duplicated Obsolete history rows (ids 592/593, 614/615, 616/617); dedupe before or |
| CON-398 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | workable-items: subtask add and subtask status are not dispatched by main() |
| CON-399 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | apply_restore_plan.sh applies plan rows one by one, not atomically across rows (documented in its header) |
| CON-400 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (filing subagent) | restore-created-at --dry-run needs write access to the live database (opens it like a real run) |
| CON-401 | Task | In progress | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Security hardening scripts: forge branch protection (force-push and deletion of main), GitHub Actions inventory and pinn |
| CON-402 | Bug | In progress | High | 0 | Issues | Claude Opus 5.5 (lander subagent) | Ambient git variables (GIT_DIR, GIT_INDEX_FILE and the rest of the 14-name class) redirect a write into a foreign reposi |
| CON-403 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env census: pinned-fixture rows are not checked against the file (a live gate or a new writer can be exempted by a r |
| CON-404 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env census: placement of an own (LEGACY) scrub is not checked (reviewer mutant R505 survives) |
| CON-405 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env scrub lines moved 4 of 33 shellcheck directives: 3 disables became file-wide (56 findings hidden), 1 source= dir |
| CON-406 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Stale SHA256SUMS line docs/qa/engine_created_at_2026_11_13/round2 test_apply_restore_plan.sh after the git-env scrub |
| CON-407 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env census: no-git-execution rows are checked for writes only (a git read passes, R508); redact_cut.sh row wording i |
| CON-408 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | workable-items Go reads under an ambient GIT_DIR read the wrong repository (closure_seam.go fingerprint, db.go timer fin |
| CON-409 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Release-tooling mutation suite: about 206 of 383 mutants carry no kill verdict on the merged tree; full run owed before  |
| CON-410 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env class scope note: GIT_CONFIG_COUNT/KEY/VALUE and GIT_CONFIG_PARAMETERS stay outside the 14-name class; core.hook |
| CON-411 | Bug | In progress | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Full-suite manifest lacked rows for the 3 sonarqube registry-login tests on main bd0036bd (recurrence of the CON-086 cla |
| CON-412 | Feature | In progress | Medium | 0 | Issues | Claude Opus 5.5 (landing-preparer subagent) | Multi-forge release tool: one REST-over-curl entry point (scripts/forge/forge.sh) for GitHub, GitLab, Codeberg, git.m3w. |
| CON-413 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | forge tests: U3 (fg_scrub multi-line) compares substrings only; reviewer mutants V2 and V3 survive |
| CON-414 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | forge live evidence docs/qa/multiforge_2026_11_12 predates the tool fingerprint: re-run live_probe.sh on the landed main |
| CON-415 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | multiforge landing doc nits: REPLAY GIT_DIR wording, review citation, replay.sh dedupe by title only, guide/manual/FAQ L |
| CON-416 | Bug | In progress | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | GitLab release of a --prerelease cut looked final: mark it by title and description, --no-update, optional released_at,  |
| CON-417 | Bug | In progress | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | v73.4 entry template asserted the retest never ran and let (L7) ride open: retest_statement key verdict-checked by the r |
| CON-418 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-416 follow-up: the GitLab notes-write failure path (GL_NOTES_OK=0, FAIL 'not attempted') has no test; reviewer mutan |
| CON-419 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-416 follow-up: read-back parsing guards untested (first-line trim, multi-value JSON, trailing junk after an ISO rele |
| CON-420 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-417 follow-up: template wording guards are fixed-phrase greps; '(L7) is waived' (X12) and a false 'manual-QA confirm |
| CON-421 | Bug | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-417 follow-up: retest_statement is checked by verdict token only; a hand-written PASS-FULL with no log makes the ent |
| CON-422 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | CON-416/CON-417 follow-up nits: GL_HOST post-strip check is dead defence (X3), create vs read-back host resolution, lead |
| CON-423 | Bug | In progress | High | 0 | Issues | - | history_secret_scan.sh exact-match pass deadlocks on a repository with a few thousand blobs |
| CON-424 | Task | Queued | Medium | 0 | Issues | - | history_secret_scan.sh exact-match pass: values shorter than 12 characters are not searched |
| CON-425 | Bug | In progress | High | 0 | Issues | AI | history_secret_scan.sh: a refs/replace entry hides a secret blob from the exact-match pass and from gitleaks (CON-423 re |
| CON-426 | Task | Queued | Low | 0 | Issues | AI | CON-423/CON-424: schedule the background verification job and move to the PROVISIONAL-DONE form with a Verification line |
| CON-427 | Task | Queued | Low | 0 | Issues | AI | CON-423 evidence: the reproduction tier and the evidence-class wording do not match (review F3) |
| CON-428 | Task | Queued | Low | 0 | Issues | AI | CON-423 evidence README: the RED note (4/16 pass, 16 vs 17 cases) is unclear (review F4) |
| CON-429 | Task | Queued | Low | 0 | Issues | AI | CON-423 docs: the deadlock threshold wording (a few thousand blobs) is host-dependent (review F5) |
| CON-430 | Task | In progress | Low | 0 | Issues | AI | CON-423 tests: reviewer mutants RV4, RV5, RV6 and RV16 survive the deadlock and history-scan suites (review F6/F7) |
| CON-431 | Bug | Queued | Low | 0 | Issues | AI | codegraph_mcp_health.py: stderr=PIPE is never read while the session runs (bounded deadlock risk) |
| CON-432 | Bug | Queued | Low | 0 | Issues | AI | test_review_record_gate_authority_r3_regression.sh:423 writes ev.bytes into a fifo before the reader starts (bounded dea |
| CON-433 | Bug | Queued | Low | 0 | Issues | AI | scripts/forge/lib/credentials.sh: bracket ranges and classes in bash regexes are locale-dependent (no LC_ALL=C) (review  |
| CON-434 | Bug | Queued | Low | 0 | Issues | AI | tests/release/test_tag_and_release.sh C49: a /proc stderr race makes the case output nondeterministic (review) |
| CON-435 | Bug | In progress | medium | 0 | Issues | AI | scripts/gitleaks/gitleaks_run_scan.sh: gitleaks detect over the full history never exports GIT_NO_REPLACE_OBJECTS, so a  |
| CON-436 | Bug | Queued | medium | 0 | Issues | AI | history_secret_scan.sh: a ref that two remotes both name under refs/fetched/r1/ is overwritten by the second forced fetc |
| CON-437 | Bug | Queued | medium | 0 | Issues | AI | history_secret_scan.sh: a shallow source repository yields a silent clean verdict; add a history-incomplete signal (CON- |
| CON-438 | Bug | Queued | low | 0 | Issues | AI | history_secret_scan.sh: caller global/system git config (for example core.attributesFile with -diff) is not neutralised  |
| CON-439 | Task | Queued | low | 0 | Issues | AI | CON-425 tests: reviewer mutant RVA6 (replace-ref count by grep instead of wc -l) survives the replace suites (review F5) |
| CON-440 | Task | Queued | low | 0 | Issues | AI | CON-425 tests: reviewer mutant RVA5 (remote index regex r[0-9]+ narrowed to r[0-9]) survives (review F6) |
| CON-441 | Task | Queued | low | 0 | Issues | AI | CON-425 tests: reviewer mutants RVA4 (unanchored refs/replace match) and RVA18 (refs/fetched/ narrowed to refs/fetched/r |
| CON-442 | Task | Queued | low | 0 | Issues | AI | history_secret_scan.sh: decide whether harmless replace refs need an accept-list (CON-425 review F8, operator decision) |
| CON-443 | Task | In progress | High | 0 | Issues | AI | Drift-seam checks do not run on the pull-request landing path (GitHub PR merges bypass land_vehicle.sh publish step 6b) |
| CON-444 | Task | In progress | Medium | 0 | Issues | AI | land_vehicle drift step 6b: untested failure branches (D9 timeout, D10 BLIND exit 2, D11 moved main, D12 log present) an |
| CON-445 | Task | Queued | Low | 0 | Issues | AI | codegraph test suite: a T4 SKIP is invisible in the SUMMARY line and an unexpected SKIP exits 0 (lib_test t_finish has n |
| CON-446 | Bug | Queued | Medium | 0 | Issues | AI | land_vehicle publish step 6b runs the drift-check scripts from the vehicle head, so a vehicle can weaken the check it is |
| CON-447 | Task | Queued | Low | 0 | Issues | AI | drift-seam review nits n1-n3: T4 margin flake, topology_unsupported vs artifact_not_yet_built wording, undocumented FAIL |
| CON-448 | Bug | In progress | Low | 0 | Issues | AI | test_tripwire.sh T4 hard-coded --min-gib 400 and could not trip on a volume with more than 400 GiB free (audit F7) |
| CON-449 | Bug | In progress | Low | 0 | Issues | AI | scanner_gate_false_positive_repairs_test.sh e2e canon legs FAILed when superspec/open_design are not checked out (audit  |
| CON-450 | Bug | Queued | High | 0 | Issues | AI | CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the fastcycle path-operation census; test_fc_safepath_ |
| CON-451 | Task | Queued | Medium | 0 | Issues | AI | CON-402 made two guard-viability mutants blind: test_repo_verify_red.sh round-5 env strip and test_custody_sweep_r8_regr |
| CON-452 | Task | Queued | Low | 0 | Issues | AI | test_guard_destructive_paths.sh: 4 cases (R4/R6 I1, R6 M2) FAIL under the full-suite runner's fresh HOME, PASS with the  |
| CON-453 | Bug | In progress | High | 0 | Issues | AI | gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-diff, binary, any attribute source) and textconv hide  |
| CON-454 | Bug | Queued | Medium | 0 | Issues | AI | gitleaks_run_scan.sh: gitleaks detect reads history without -m, so a secret added only in a merge commit (evil merge) is |
| CON-455 | Bug | Queued | Medium | 0 | Issues | AI | gitleaks_run_scan.sh: .git/info/grafts and .git/shallow in the scanned repository hide history; GIT_NO_REPLACE_OBJECTS d |
| CON-456 | Bug | In progress | Medium | 0 | Issues | AI | workable-items add accepts a placeholder id with a second hyphen (CON-PENDING-x2) that the Markdown round trip drops (he |
| CON-457 | Task | Queued | Low | 0 | Issues | AI | CON-435 tests: the fake gitleaks scanner ignores --log-opts, so mutant RM6 survives the fake-scanner suite (CON-435 revi |
| CON-458 | Task | Queued | Low | 0 | Issues | AI | CON-435 tests: no case asserts the scanned repository, refs/replace included, is unchanged after the scan (mutant RM15 s |
| CON-459 | Task | Queued | Low | 0 | Issues | AI | CON-435 class census covers replace refs only, not grafts, shallow, attributes or textconv (CON-435 review F6) |
| CON-460 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/continue-20261105/atm1217-replace (class D, work not on main) |
| CON-461 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r3-20261013 (class D, work not on main) |
| CON-462 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r4-20261013 (class D, work not on main) |
| CON-463 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217-r5-20261013 (class D, work not on main) |
| CON-464 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r6 (class D, work not on main) |
| CON-465 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r7 (class D, work not on main) |
| CON-466 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r8 (class D, work not on main) |
| CON-467 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1217_r9 (class D, work not on main) |
| CON-468 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/continue-20261105/census-followups (class D, work not on main) |
| CON-469 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/evidence-con017-94a1d28 (class D, work not on main) |
| CON-470 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/preserve-20261115/agentlabel_r7 (class D, work not on main) |
| CON-471 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/preserve-20261115/issuerule_r7 (class D, work not on main) |
| CON-472 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/preserve-20261115/stash2_anchors_11_4_205_206 (class D, work not on main) |
| CON-473 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/held_precheck-gate-20261012 (class D, work not on main) |
| CON-474 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/review-pending-20261014/atm1041-v4-r7-20261013 (class D, work not on main) |
| CON-475 | Task | Queued | Medium | 0 | Issues | AI | v73.5: land or retire the parked ref wip/continue-20261105b/ownership-wave2-r2 (class D, work not on main) |
| CON-476 | Task | Queued | Medium | 0 | Issues | AI | v73.5: resume or retire the parked guard vehicle case-alt (destructive-path guard) |
| CON-477 | Task | Queued | Medium | 0 | Issues | AI | v73.5: resume or retire the parked guard vehicle PE+G1 (destructive-path guard) |
| CON-478 | Task | Queued | Medium | 0 | Issues | AI | v73.5: resume or retire the parked guard vehicle idguard (git identity guard) round 9 |
| CON-479 | Bug | In progress | High | 0 | Issues | AI | forge.sh GitVerse leg: release-ensure ends UNVERIFIED-COMMIT (exit 5) for every annotated tag; the provider never reads  |
| CON-480 | Task | Queued | Medium | 0 | Issues | AI | CON-479 tests: no assertion that the API token is absent from output on the new GitVerse commits/{tag-object-sha} fallba |
| CON-481 | Task | Queued | Medium | 0 | Issues | AI | CON-479 tests: a 422, a 3xx and any other 2xx (201/204) answer carrying a sha in the body are not tested on the GitVerse |
| CON-482 | Task | Queued | Low | 0 | Issues | AI | CON-479 tests: a nested sha (.commit.sha, .parents[0].sha) and a curl failure on the commits call are not tested (review |
| CON-483 | Task | Queued | Low | 0 | Issues | AI | GitVerse commits/{X} also resolves branch names: a 40-hex branch named like the tag-object sha would answer the fallback |
| CON-484 | Task | Queued | Medium | 0 | Issues | AI | Probe whether GitFlic .commitId is the peeled commit for an annotated tag (UNCONFIRMED; CON-479 review) |
| CON-485 | Task | Queued | High | 0 | Issues | AI | GitVerse release write path (POST /releases) is LIVE-UNPROVEN and the release list answers 404: prove it or SKIP it hone |
| CON-486 | Task | Queued | Low | 0 | Issues | AI | Eight vehicle landings since v73.3 were squashed; the reviewed heads are not ancestors of main (sections 11.4.288(B)(3), |
| CON-487 | Task | Queued | Low | 0 | Issues | AI | fastcycle consumer-section tests: reviewer mutants RV4 (sticky section skip) and RV7 (skip count reset by a later presen |
| CON-488 | Bug | Queued | Low | 0 | Issues | AI | fastcycle lib/consumer_section.sh reads FC_CONSUMER_SECTIONS_SKIPPED from the caller environment; an inherited -1 plus o |
| CON-489 | Task | Queued | Low | 0 | Issues | AI | CON-097 RED test live half resolves the canon from $(pwd): mutant RV8 survives when the test runs with cwd = canon root; |
| CON-490 | Task | Queued | Low | 0 | Issues | AI | CON-097 census pattern covers only $ROOT/ and $REPO_ROOT/ prefixes; test_render_keys_wiring_red.sh:62 uses $REPO_ROOT_RE |
| CON-491 | Task | Queued | Low | 0 | Issues | AI | full_suite manifest note for scripts/fastcycle/tests/lib/consumer_section.sh names only test_anchor_citations_red.sh; ab |
| CON-492 | Bug | Queued | Low | 0 | Issues | AI | test_custody_sweep_red.sh: fixture proposal_golden_good_verified_hash.json derives REFUSED where ALLOWED is expected; al |
| CON-493 | Task | Queued | Low | 0 | Issues | AI | test_consumer_required_mutations.sh helper sweep reports 2 uncovered unset sites in the git-env scrub line of lib/consum |
| CON-494 | Bug | Queued | Low | 0 | Issues | AI | context/governance_subset.py, cycle/collect_baseline.py, gates/batch_bisect.py and orchestration/handoff.py default the  |
| CON-495 | Feature | Queued | Low | 0 | Issues | AI | workable-items engine: add a note / append-body subcommand so progress paragraphs can be added to an item body without t |
| CON-496 | Task | In progress | High | 0 | Issues | AI | Declare pull-request delivery (§11.4.297) for this repository and its own submodules (operator decision 2026-11-16) |
| CON-497 | Bug | In progress | Medium | 0 | Issues | AI | CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot serve a repository that is its own consumer: own config not found by default, -- |
| CON-498 | Task | In progress | High | 0 | Issues | AI | Author-only reviewer list under §11.4.297(D)(2): keep the recorded report-and-merge consumer departure, amend the anchor |
| CON-499 | Task | Queued | Low | 0 | Issues | AI | Section 11.4.297(D)(6) calls the operator quote verbatim, but the conductor relayed it; mark it '(relayed)' (PR-delivery |
| CON-500 | Task | Queued | Low | 0 | Issues | AI | Section 11.4.297 amendment wording nits: report-and-stop vs condition (c), 'quotes the platform's own text' with no revi |
| CON-501 | Task | Queued | Low | 0 | Issues | AI | CM-PR-DELIVERY-ACCOUNT-NAME-FREE tests and coverage: adopt reviewer probes f2_glob_sibling and f1_newline_content_record |
| CON-502 | Bug | Queued | Low | 0 | Issues | AI | The hub's tracked config/delivery.conf is now read by default in every consumer's post-update run: a consumer with no de |
| CON-503 | Task | Queued | Low | 0 | Issues | AI | PR-delivery config, guide and records: pr_repository vs own_repositories names disagree, guide conf() truncates values w |
| CON-504 | Task | Queued | Low | 0 | Issues | AI | Replace the account-name test fixtures (@-fixtures in attribution_test.go and testdata) with a dedicated fixture account |
| CON-505 | Task | Queued | Low | 0 | Issues | AI | Review the personal email-like string in docs/research/quality/CROSS_PROJECT_HELIX_CODE.md (PR-delivery r3 review F4; fi |
| CON-506 | Task | Queued | Low | 0 | Issues | AI | config/delivery.conf line 131 says no rulesets were found, while HelixDevelopment/constitution has an active ruleset pro |
| CON-507 | Task | Queued | Low | 0 | Issues | AI | Jev bootstrap reports endpoints reachable=true from the toolkit cache while claude_toolkit and llmctl are unavailable; r |
| CON-508 | Task | Queued | Low | 0 | Issues | AI | Section 11.4.291 note says llmctl capacity schema 1 does not carry RLIMIT_NPROC headroom, but live llmctl.capacity/1 out |
| CON-509 | Task | Queued | Low | 0 | Issues | AI | Owner action: vasic-digital/HelixConstitution is private and its branch protection and rulesets cannot be read or set (H |
| CON-510 | Task | Queued | Low | 0 | Issues | AI | test_io_trace_build_map_r6_regression.sh fails on this host because unshare cannot write uid_map; report SKIP-with-reaso |
| CON-511 | Task | Queued | Medium | 0 | Issues | AI | ATM-1809 audit 3 follow-ups M1 to M7 and N1 to N4 of the section 11.4.297 / 11.4.298 series have no tracker item |
| CON-512 | Bug | Queued | Medium | 0 | Issues | AI | Release template paragraph for section 11.4.297 says no config/delivery.conf and no mode: pr exist, but main declares mo |
| CON-513 | Bug | Ready for testing | Medium | 0 | Issues | AI | render_release_entry.py accepts DRAFT and placeholder text in manual keys (cut_date not checked as YYYY-MM-DD) and exits |
| CON-514 | Bug | Fixed (→ Fixed.md) | Medium | 0 | Fixed | AI | render_release_entry.py retest verdict vocabulary (PASS-FULL, PARTIAL-TOPOLOGY, FAIL, NOT RUN) differs from run_full_sui |
| CON-515 | Bug | Fixed (→ Fixed.md) | High | 0 | Fixed | AI | tag_and_release.sh gitea leg passes no --token-var, so the m3w token is sent to whatever https host a gitea spec names ( |
| CON-516 | Bug | Queued | Medium | 0 | Issues | AI | tag_and_release.sh verifies with git ls-remote, which reads the remote's fetch URL, while git push uses its push URL; a  |
| CON-517 | Bug | Queued | Medium | 0 | Issues | AI | tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub repository-id de-dup and the gitea token check, so |
| CON-518 | Task | Queued | Low | 0 | Issues | AI | forge.sh release-ensure cannot be rehearsed before the release tag exists (tag_absent_on_forge, rc 3 on every forge), so |
| CON-519 | Task | Queued | High | 0 | Issues | AI | Sync-all-upstreams vehicle (sync_all_upstreams.py, round 11, NO-GO) has no tracker item on main |
| CON-520 | Task | Queued | Low | 0 | Issues | AI | Per-unit timeout budget for slow codegraph tests: test_codegraph_mcp_preflight.sh and test_unit_safe.sh hit the runner's |
| CON-521 | Task | Queued | High | 0 | Issues | AI | v73.4 rehearsal-fix vehicle (provisional-line checker, round 7): Verification-line checker, dry-run platform checks, DRA |
| CON-522 | Task | Queued | Low | 0 | Issues | AI | CON-443 review F1: mutant V02 (LDC_REF=HEAD in the lander) is not equivalent; add case D11b (HEAD detached at the same c |
| CON-523 | Task | Queued | Medium | 0 | Issues | AI | CON-443 review F2: drift checks run from the candidate tree, so a pull request that rewrites its own check passes while  |
| CON-524 | Bug | Queued | Low | 0 | Issues | AI | CON-443 review F3: pr_landing_check.sh builds the merge candidate under the caller's git config (system, global, GIT_CON |
| CON-525 | Task | Queued | Low | 0 | Issues | AI | CON-443 review F4: reviewer mutants RM02, RM03, RM04 and RM12 survive the pr_landing_check.sh suite (merge-tree error ma |
| CON-526 | Task | Queued | Low | 0 | Issues | AI | test_land_vehicle.sh case R5-N3b prints a run-varying count (78 vs 77) inside its PASS text, so a line-hash determinism  |
| CON-527 | Task | Queued | Low | 0 | Issues | AI | CON-513 follow-up (review N1): reviewer mutant MV3 survives, no case puts a placeholder after a valid autolink or HTML t |
| CON-528 | Task | Queued | Low | 0 | Issues | AI | CON-513 follow-up (review N2): reviewer mutant MV11 survives, DRAFT on a non-first line of a multi-line MANUAL block is  |
| CON-529 | Task | Queued | Low | 0 | Issues | AI | CON-514 follow-up (review N3): reviewer mutant MV1 survives, no runner table with one malformed row among good rows |
| CON-530 | Bug | Queued | Low | 0 | Issues | AI | rc_gitea_binding treats a host-table row with fewer than four TABs (no note column, or CRLF) as not a row, while forge.s |
| CON-531 | Bug | Queued | Low | 0 | Issues | AI | render_release_entry.py verdict-word match is a prefix match: 'PASS-FULL<TAB>WITH-KNOWN' and other separators render as  |
| CON-532 | Bug | Queued | Low | 0 | Issues | AI | render_release_entry.py lets one-word lower-case angle tokens (<sha>, <todo>, <date>) and lookalike placeholders render  |
| CON-533 | Bug | Queued | Low | 0 | Issues | AI | render_release_entry.py: a retest_statement starting with a blank line renders the verdict word on the next line (review |
| CON-534 | Task | Queued | Low | 0 | Issues | AI | CON-515 follow-up (carried review F5): rc_gitea_binding accepts loopback look-alike forms for the loopback test token at |
| CON-535 | Task | Queued | Low | 0 | Issues | AI | CON-513 follow-up (carried review F8): UNCONFIRMED-CUT-DATE in a field other than cut_date is not tested (prior mutant R |
| CON-536 | Task | Queued | Low | 0 | Issues | AI | test environment note: test_redact_cut.sh K8 N1 reports BLIND under bwrap --unshare-net because ssh -G rejects root-owne |
| CON-537 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (sync r11 fixer subagent) | sync-all-upstreams: tell a failed write that changed only the work tree apart from a user edit (content compare with the |
| CON-538 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (sync r11 fixer subagent) | sync-all-upstreams: change the defaults to the 2026-11-14 decision (on, online, bounded fetch-only check; ff merges only |
| CON-539 | Bug | Queued | High | 0 | Issues | AI | tests/security: '! grep -v … \| grep -q .' under pipefail false-passes on SIGPIPE, so gh --hostname checks pass intermit |
| CON-540 | Task | Queued | Medium | 0 | Issues | Conductor | Tracker intake wave 2026-11-12 (umbrella): operator request, review follow-ups and operator decisions registered in one  |
| CON-541 | Task | Queued | High | 0 | Issues | Conductor | Regular recursive fetch and pull of all upstreams and submodules, wired into the interactive first-time init, setup and  |
| CON-542 | Task | Queued | Medium | 0 | Issues | Conductor | Retest follow-up F1: leg A of test_consumer_layout_probe_retest_regression.sh accepts rc 0 or 77 for every unit, so a SK |
| CON-543 | Task | Queued | Medium | 0 | Issues | Conductor | Retest follow-up F2: the consumer-layout path (probe=1, data absent, expected FAIL) is guarded only for the token_stabil |
| CON-544 | Task | Queued | Low | 0 | Issues | Conductor | Retest follow-up F3: the two section 11.4.201 guards of the anchor_citations 'another consumer' SKIP (is-shallow-reposit |
| CON-545 | Task | Queued | Low | 0 | Issues | Conductor | Retest follow-up F4: the consumer-layout probe is a 6x copy-paste; move fc_layout_is_consumer into scripts/fastcycle/tes |
| CON-546 | Task | Queued | Low | 0 | Issues | Conductor | Retest follow-up F5: anchor_citations dead fallback block after the new early SKIP and a wrong comment ('kept for an exp |
| CON-547 | Task | Queued | Low | 0 | Issues | Conductor | Retest follow-up F6: in canon alone token_stability skips its GOLDEN and GOLDEN-BAD sections as a whole although fixture |
| CON-548 | Task | Queued | Low | 0 | Issues | Conductor | Retest follow-up F7 and F8: commit message wording (test_triple_harness_red is an exit-code-only PASS on a dirty tree) a |
| CON-549 | Bug | Obsolete (→ Fixed.md) | Medium | 0 | Fixed | Conductor | run_all.sh counts rc 77 (SKIP) as FAIL while run_full_suite.sh reports SKIP (lander item C-2) |
| CON-550 | Task | Queued | Low | 0 | Issues | Conductor | test_anchor_citations_red: the post-needle synthetic sections never run on canon alone (lander item C-3) |
| CON-551 | Task | Queued | Low | 0 | Issues | Conductor | test_custody_sweep_red REAL-STATE block reads stash and worktree state of whatever repository sits above the clone (land |
| CON-552 | Bug | Queued | Low | 0 | Issues | Conductor | test_triple_harness_red leaves a tmp.XXXXXXXXXX harness work dir after a full run (temp-dir leak; lander item C-6) |
| CON-553 | Task | Queued | Low | 0 | Issues | Conductor | Multiforge r4 follow-up U3: the fg_scrub multi-line test checks substrings, not the exact output, so reviewer mutants V2 |
| CON-554 | Task | Queued | Low | 0 | Issues | Conductor | Multiforge r4 follow-up: the three forge docs (guide, manual, FAQ) move 'Last modified' backwards (23:30:00Z in revision |
| CON-555 | Task | Queued | Medium | 0 | Issues | Conductor | Multiforge r4 lander duties: real Roadmap-Item trailers (no placeholder) and correct Sonnet 5.5 attribution on the landi |
| CON-556 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F1: the read-back glab api call has no --hostname and the tag in the API path is not URL-encoded |
| CON-557 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F2: abort after a failed mktemp for GL_NOTES prints 'aborted before any write' although pushes alread |
| CON-558 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F3: released_at read back from the server is printed raw and never compared with the requested time |
| CON-559 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F4: a final run over an existing PROVISIONAL-marked GitLab release says 'kept' and OK with no notice; |
| CON-560 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F5: --gitlab-released-at without a gitlab spec is accepted silently; the future check runs at parse t |
| CON-561 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F6: --gitlab-released-at needs GNU date -d; BSD and macOS date refuse every value (fails safe) |
| CON-562 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F7: uncovered paths M03, M06, M11, M13, M15, M18, M20 (reviewer mutants survive), including the fail- |
| CON-563 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release F8 and F9: GL_MARK wording ignores the upcoming badge; GL_NOTES created even without a gitlab spec |
| CON-564 | Task | Queued | Medium | 0 | Issues | Conductor | GitLab pre-release S1: re-application on fix227 would clobber fix227's EXIT trap (trap finish) and lose the EXTERR redac |
| CON-565 | Task | Queued | Medium | 0 | Issues | Conductor | GitLab pre-release S2: the new glab api call must go through nt (fix227's network timeout wrapper) |
| CON-566 | Task | Queued | Medium | 0 | Issues | Conductor | GitLab pre-release S3: new invocations need rows in tests/release/channels.tsv (glab api, python3, date, grep -Eq, cut,  |
| CON-567 | Task | Queued | Medium | 0 | Issues | Conductor | GitLab pre-release S4: server-derived text (read-back result, released_at) must go through fix227's redaction helpers (o |
| CON-568 | Task | Queued | Low | 0 | Issues | Conductor | GitLab pre-release S5: under rc_env_clean glab sees only allow-listed variables; pass --hostname explicitly (GITLAB_HOST |
| CON-569 | Task | Queued | Medium | 0 | Issues | Conductor | GitLab pre-release S6: fix227's test_release_tooling_mutations.sh catalogue has no GitLab pre-release mutants |
| CON-570 | Task | Queued | Low | 0 | Issues | Conductor | fix227 landing note: 9 of 21 vehicle commits (9cd1539a, 66b411ef, 1089054b, 7b42614d, 34bbeb4e, b4526da6, 858a47e2, 23c3 |
| CON-571 | Task | Queued | Low | 0 | Issues | Conductor | fix227 CON-310 amendment (vehicle id): add the leading-blanks URL shape to the rc_url_has_userinfo scope and an acceptan |
| CON-572 | Task | Queued | Medium | 0 | Issues | Conductor | Git identity guard: record the operator decision of 2026-11-12 (night) that the strict stated-identity model is accepted |
| CON-573 | Task | Queued | Medium | 0 | Issues | Conductor | Apply the hardened security scripts after independent review GO, with read-back (authorised scope only) |
| CON-574 | Task | Queued | High | 0 | Issues | Conductor | Secrets found in other own-org repositories: report only (repository names and key kinds, no values); the operator rotat |
| CON-575 | Task | Queued | Medium | 0 | Issues | Claude | claude_toolkit Jev endpoint failover fix is owed: the operator exports CMA_JEV_PREFER=jev-typesafe until it lands |
| CON-576 | Task | Queued | Low | 0 | Issues | Claude | Issues_Summary.md and Fixed_Summary.md print the whole description in the Summary column (export.go summaryDescription), |
| CON-577 | Bug | Queued | Low | 0 | Issues | Claude | workable-items add records the Opened history row as by=User whatever --created-by says (crud.go recordHistory call) |
| CON-578 | Bug | Queued | Medium | 0 | Issues | Claude | workable-items fail-open: update --status outside the closed set exits 0 and changes nothing; add with an unknown type c |
| CON-579 | Task | Queued | Medium | 0 | Issues | Claude | Content lint for intake batches: wire scripts/workable-items/intake_lint.py into the reporting and landing paths and the |
| CON-580 | Bug | Queued | Low | 0 | Issues | Claude | workable-items reopen leaves the obsolete_details row and the Obsolete-Details body line on a Reopened item, and validat |
| CON-581 | Bug | Queued | Low | 0 | Issues | Claude | workable-items update re-renders the body header and drops the Reopened-Details and Evidence lines that reopen wrote |
| CON-582 | Bug | Queued | Low | 0 | Issues | Claude | workable-items obsolete-details and validate accept a superseding item that does not exist (round-2 review R2-6, D7a) |
| CON-583 | Bug | Queued | Low | 0 | Issues | Claude | workable-items update --severity, --type, --created-by and --assigned-to leave the body's matching lines stale (round-5  |
| CON-584 | Task | Queued | Low | 0 | Issues | Claude | Remove the 154 pre-existing identity strings (home paths and user names) from the tracker database (round-5 review owed  |
| CON-585 | Bug | Queued | High | 0 | Issues | Claude Opus 5.5 (lander subagent) | Secret scanners skip a tag that points straight at a blob or tree (PR #19 review F3) |
| CON-586 | Bug | Queued | High | 0 | Issues | Claude Opus 5.5 (lander subagent) | gitleaks_run_scan.sh: forced log options after the caller's -- and white space in --log-opts give a false PASS (PR #19 r |
| CON-587 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | gitleaks pre-flight refuses a clean repository on git's rename-limit warning (PR #19 review F5) |
| CON-588 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | gitleaks scan tests: kill the six surviving round-1 reviewer mutants (PR #19 review F6) |
| CON-589 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | gitleaks self-check ignores GITLEAKS_CONFIG and may fall back silently when the config file is missing (PR #19 review it |
| CON-590 | Bug | Queued | High | 0 | Issues | Claude Opus 5.5 (lander subagent) | secret_canon.hits() misses credential keys with an unlisted tail word (PR #21 review finding 1) |
| CON-591 | Bug | Queued | High | 0 | Issues | Claude Opus 5.5 (lander subagent) | Secret readers miss an unquoted IDENTIFIED BY value, heredoc values and leet or rot13 key names (PR #21 review finding 2 |
| CON-592 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | git-env census: add a --no-recurse symbolic-ref read needle and kill the SYMREF_READ survivors (PR #22 review item 3) |
| CON-593 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Issues.md export: CON-112 and CON-113 text '</dev/null)' breaks the pandoc render (PR #17 r10 README) |
| CON-594 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Operator decision: Ready-for-testing items that state no scheduled verification job (PR #17 r3 follow-up F1) |
| CON-595 | Bug | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | tag_and_release.sh aborts when two remotes name one repository, and the vasic-digital release leg has no flag (relprep c |
| CON-596 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | Release tests: pin the Unicode version for the pvl floors; fix the redirect order at test_tag_and_release.sh:706 (PR #17 |
| CON-597 | Task | Queued | Medium | 0 | Issues | Claude Opus 5.5 (lander subagent) | Jev decision-layer vehicle: register the round-14 NO-GO findings (PR #20 merged PROVISIONAL at fe8aad96) |
| CON-598 | Task | Queued | Low | 0 | Issues | Claude Opus 5.5 (lander subagent) | workable-items r6 export renders **Severity:** from the column, so a body without the line fails diff until repair-bodie |
| CON-599 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | - | Two ratchet gates FAIL for missing consumer data: CM-ZERO-FINDINGS-MONOTONE-RATCHET (no docs/findings/zero_findings_ratc |
| CON-600 | Task | Queued | High | 0 | Issues | Conductor | Consumer Constitution change requests: tracked backlog document and one workable item per open request |
| CON-601 | Task | Queued | Medium | 0 | Issues | Conductor | Mirror the consumer-request items to the Issues of every declared upstream (section 11.4.300 is default OFF here) |
| CON-602 | Feature | Queued | High | 0 | Issues | Conductor | Agent concurrency cap engine derived from the Constitution: max/default/min sets, environment override, automatic fallba |
| CON-603 | Feature | Queued | High | 0 | Issues | Conductor | Constitution command /deblock (blocker-resolution protocol, aliases /brp and /unblock) |
| CON-604 | Feature | Queued | High | 0 | Issues | Conductor | Constitution command /solo (unattended autonomous mode, aliases /afk and /autonomous) |
| CON-605 | Feature | Queued | High | 0 | Issues | Conductor | Constitution command /continue (session recovery protocol: respawn dead agents, lose no work) |
| CON-606 | Feature | Queued | High | 0 | Issues | Conductor | Constitution command /check_progress (progress tick loop: fan-out, fix pipeline, convergence and budget) |
| CON-607 | Feature | Queued | Medium | 0 | Issues | Conductor | Constitution command factory /create_command (manufacture a tested, documented, landed and loaded command from name, mat |
| CON-608 | Feature | Queued | Medium | 0 | Issues | Conductor | Constitution command /report_issue (alias /issue): intake, Roadmap-group assignment, item creation, investigation and tr |
| CON-609 | Task | Queued | Medium | 0 | Issues | Conductor | Documentation, help and autocompletion for every Constitution command; the command prompts live in this repository |
| CON-610 | Feature | Queued | High | 0 | Issues | Conductor | Heartbeat as a root mechanism: minimal, event- and callback-driven, still detecting stuck work |
| CON-611 | Feature | Queued | High | 0 | Issues | Conductor | Detect endless working loops (runs that never complete or complete after days) in every consuming project, before and du |
| CON-612 | Feature | Implemented (→ Fixed.md) | High | 0 | Fixed | Conductor | Convergence program: pre-build and every later delivery step converge in about one run; delivery cycle of 2 to 3 days pe |
| CON-613 | Feature | Implemented (→ Fixed.md) | Medium | 0 | Fixed | Conductor | Real-time pull-request and Issue event watch across every supported forge |
| CON-614 | Feature | Implemented (→ Fixed.md) | Medium | 0 | Fixed | Conductor | Toolkit aliases as one system: cluster of Claude Toolkit aliases, Kimi Code and llmctl integration, and honest alias lab |
| CON-615 | Task | Completed (→ Fixed.md) | Medium | 0 | Fixed | Conductor | Universal storage-safety and never-stuck rules (free-space floors, scratch byte budgets, no full clones in scratch, wait |
| CON-616 | Feature | Queued | Medium | 0 | Issues | Conductor | Ship nothing unverified: release quality gate against the union of recent releases, with a coverage matrix |
| CON-617 | Feature | Queued | Medium | 0 | Issues | Conductor | Release progress document mechanism: one generated, always-current progress document per upcoming release |
| CON-618 | Feature | Queued | High | 0 | Issues | Conductor | Agent labels print model names only when a switch is on (AGENT_LABEL_MODEL_NAMES, default off) |
| CON-619 | Feature | Queued | High | 0 | Issues | Conductor | Bounded sessions and lanes: handoff watchdog, lane length cap and automatic context clearing between tasks |
| CON-620 | Task | Queued | Medium | 0 | Issues | Conductor | New version of the Constitution setup prompt (docs/prompts/setup/latest.md) carrying the token-efficiency rules |
| CON-621 | Task | Queued | Medium | 0 | Issues | Conductor | Lane agent definitions exclude tools no lane uses (Artifact and Claude Docs tools) to shrink every lane request |
| CON-622 | Task | Queued | High | 0 | Issues | Conductor | dispatch_stamp.sh refuses a dispatch without class= so the tier policy applies |
| CON-623 | Task | Queued | Medium | 0 | Issues | Conductor | Release and debug build trees split: the Constitution part of operator decision D-OP-4 |
| CON-624 | Task | Queued | High | 0 | Issues | Conductor | Open pull requests 48, 49 and 50: anchor 11.4.301 is claimed twice; operator acceptance owed |
| CON-625 | Task | Queued | Medium | 0 | Issues | Conductor | Section 11.4.140 amendment: prefix chains keep the inner prefix (clauses H to K), ordered by the operator |
| CON-626 | Task | Queued | Medium | 0 | Issues | Conductor | Reconcile root sections 11.4.290, 11.4.292, 11.4.288 and 11.4.156 with a consumer's recorded decisions (amendment or nar |
| CON-627 | Task | Queued | Low | 0 | Issues | Conductor | Measure mechanical enforcement of the curriculum-derived anchors 11.4.239 to 11.4.262 |
| CON-628 | Task | Queued | Low | 0 | Issues | Conductor | Verify the backlog rows marked UNCONFIRMED and set each to landed, open or superseded with evidence |
| CON-629 | Task | Queued | - | 0 | Issues | - | Set the §11.4.238 escape-ratchet initial baseline (operator decision) |
| CON-630 | Task | Completed (→ Fixed.md) | - | 0 | Fixed | - | Record the duplicate badge tool in the discovery-channel ledger from the verifier seam |
| CON-631 | Bug | Fixed (→ Fixed.md) | - | 0 | Fixed | - | env-read census is still red for two gates after CON-121 was fixed |
| CON-632 | Bug | Queued | - | 0 | Issues | - | Go engine tests block over 300s when TMPDIR is on the D17 mount, 9.5s on /tmp |
| CON-633 | Task | Completed (→ Fixed.md) | - | 0 | Fixed | - | Agent-label switch: the two guide updates lost in the reset are owed (11.4.18 doc sync) |
| CON-634 | Bug | Queued | - | 0 | Issues | - | update.sh ap_drop: check-then-drop TOCTOU can drop another process's stash entry |
| CON-635 | Task | Queued | - | 0 | Issues | - | update.sh nits from independent review: TMPDIR glob metachars break temp reaping; merge-tree failure misattributed |
| CON-636 | Bug | Fixed (→ Fixed.md) | - | 0 | Fixed | - | Three codegraph suite entries FAIL in a pristine runner copy because they need a prepared DB/index (must SKIP-with-reaso |
| CON-637 | Bug | Fixed (→ Fixed.md) | - | 0 | Fixed | - | mcpro1 runner receipt is stale: its patch anchor no longer exists in the codegraph upstream |
| CON-638 | Feature | Queued | high | 0 | Issues | Conductor | DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution consumer, only when the repo is verified indexed |
| CON-639 | Feature | Queued | high | 0 | Issues | Conductor | Mandatory PR-driven delivery flow with independent agent review, honouring 'never a stuck PR' |
| CON-640 | Task | Queued | high | 0 | Issues | Conductor | Documentation debt: 1283 scripts lack a docs/scripts companion guide, 452 docs lack a revision header, 461 docs orphaned |
| CON-641 | Task | Queued | High | 0 | Issues | Conductor | SLSA Build Level 2 is not met: no hosted build platform, no signed provenance, no SBOM |
| CON-642 | Bug | Queued | Medium | 0 | Issues | - | No 11.4.40 retest evidence exists for the current tree while v73.4-v73.6 shipped PROVISIONAL on a non-green retest |
| CON-643 | Bug | Queued | Medium | 0 | Issues | - | scheduled-work MCP registration points at a binary no launcher builds, so the server cannot start on a fresh clone |
| CON-644 | Task | Queued | High | 0 | Issues | Conductor | A fresh checkout has 0 of 27 submodules initialised and no gate reports which capabilities that removes |
| CON-645 | Task | Queued | High | 0 | Issues | Conductor | The 11.4.210 operator-request auto-capture hook is not wired: no .claude/settings.json and no UserPromptSubmit writer fo |
| CON-646 | Task | Queued | Medium | 0 | Issues | Conductor | 11.4.260(B)(2) observability mechanisms are absent: no correlation id across async boundaries and no crash-free release  |
| CON-647 | Task | Queued | Medium | 0 | Issues | Conductor | The readiness badge is a composite of the other badges, not the 11.4.260 invariant set, and no machine gate reads the co |
| CON-648 | Task | Queued | High | 0 | Issues | Conductor | No machine check binds the four mandated status documents to reality: an absent SLSA record, capability matrix, readines |
| CON-649 | Task | Queued | Medium | 0 | Issues | Conductor | Build toolchain versions are unpinned, so rendered artifacts are not reproducible across hosts |
| CON-650 | Bug | Queued | Medium | 0 | Issues | - | install.sh downloads setup.sh from a raw URL and executes it with no digest pin |
| CON-651 | Bug | Queued | Medium | 0 | Issues | - | The tracker exporter drops the 11.4.44 revision header from the generated summaries |

## 8. Findings handed to P2 (found during the census; NOT fixed here)

Each is a real observation made by the instrument, recorded so P2 can decide.

1. **Custody chain absent (§11.4.146(D3), §11.4.226).** No guard registry, no
   verdict store, no per-item join. 65 done-claiming items sit on no evidence
   chain. Severity: highest of this census.
2. **Reopen signal near-zero (§11.4.55, §11.4.214).** 2/616 items carry a reopen
   event; recurrence-as-new-id is the known cause of exactly this shape. The
   §11.4.55 `Reopens` column has no source column in the DB.
3. **No `docs/issues/<ID>/Reopens.md` for either reopened item (§11.4.55).**
   `docs/issues/` does not exist; §11.4.55 requires the document for every item
   with `reopens_count > 0`.
4. **Severity vocabulary drift.** `High/high`, `Medium/medium`, `Low/low` are
   stored in both cases (43/387/177 after normalisation, plus 9 unset). A closed
   lowercase set (§11.4.29 discipline) is not enforced at write time.
5. **`test_diary` is empty (0 rows) and `logic_groups` is empty (0 rows).** No
   item carries testing-diary evidence and no logic group is declared, so
   §11.4.185 testing history and the §11.4.176/§11.4.191 group binding are both
   unpopulated. §11.4.191's canonical-destination mechanism has nothing to join
   against.
6. **585/616 items are unassigned.** `assigned_to` is empty on all but 31, so
   "owner" in this census is `created_by` (the filer), not the accountable actor.
7. **49 terminal items carry no `closure_date`-based ordering guarantee** — see
   §3.1: terminal states are split across four literals (`Completed`,
   `Fixed`, `Implemented`, `Obsolete`). This is type-aware closure vocabulary
   (§11.4.33) working as designed; noted so P2 does not read the split as drift.
8. **One transient instrument false-null of my own** (§11.4.273): the first
   tracker cross-check used the `[CON-NNN]` bracket form and returned 0 matches
   against 564 real headings. It was caught by a positive control before any
   count was published; recorded here because it is the same class of error the
   census is meant to detect in others.

## 9. Evidence ledger

| Artefact | Value |
| --- | --- |
| DB | `docs/workable_items.db` — sha256 `007921a16bc6f6aa5cf04fb9adac161a5ada355ef43d6020272f5497e423e28c` |
| Repo HEAD | `3be2181c` |
| Item count (engine `validate`) | 616 |
| Item count (engine `diff` Markdown side) | 616 |
| Item count (Markdown headings) | 564 (Issues) + 52 (Fixed) = 616 |
| Item count (raw dump rows) | 616 |
| Engine exit codes | `validate` 0, `diff` 0 |
| Negative control | `CON-999999` → 0 rows |
| Positive control | `CON-001` → found in DB and in `docs/Issues.md` |
| Item rows in this document | 1222 = 16 (§6.1) + 4 (§6.2) + 22 (§6.3) + 564 (§7 not-terminal) + 616 (§7.1 appendix) — **no row is counted twice inside the same list, and the §7 + §7.1 union is exactly the 616-item registry** |

## 10. Honest boundary (§11.4.6)

This census counts what the registry records. It does not prove any of the 65
done claims correct — §11.4.108/§11.4.235 evidence for them is exactly what §6.3
shows to be missing. It does not prove the 564 not-terminal items are all real
work (duplicate or superseded items may exist; §11.4.214 dedup has not been run
against the register). And it does not prove the reopen count of 2 is the true
recurrence rate — §11.4.214 records that the true rate is higher than the
counter, and finding 2 says so explicitly rather than publishing 2/616 as a
quality result.

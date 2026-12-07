# Consolidated issue ledger — phase 1 discovery (v77)

**Revision:** 1
**Last modified:** 2026-12-07T12:37:14Z

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T12:37:14Z |
| Status | active |
| Scope | read-only discovery. The only writes are this file and `ISSUES_LEDGER.tsv` |
| Machine ledger | [`ISSUES_LEDGER.tsv`](ISSUES_LEDGER.tsv) — 989 rows, nine columns |
| Tree measured | `main` at `59b50c77` (the `v76/RISK_AUDIT.md` rows cite `a1aaee5e`) |
| Rows | 989 total · 978 issue rows · 11 conflict rows |
| Anchors | §11.4.261 (zero findings) · §11.4.202 (a report becomes a tracked item) · §11.4.214 (recurrence links, never a new mint) · §11.4.273 (control-needled measurement) · §11.4.6 (no guessing) |

## Table of contents

- [1. What this file is, and what it is not](#1-what-this-file-is-and-what-it-is-not)
- [2. Identity and deduplication rules](#2-identity-and-deduplication-rules)
- [3. Counts](#3-counts)
- [4. The eleven conflicts — two documents disagreeing about the same thing](#4-the-eleven-conflicts--two-documents-disagreeing-about-the-same-thing)
- [5. What phase 1 re-verified, and what it only carried forward](#5-what-phase-1-re-verified-and-what-it-only-carried-forward)
- [6. The twelve critical rows](#6-the-twelve-critical-rows)
- [7. Coverage of this discovery pass, and what it did not reach](#7-coverage-of-this-discovery-pass-and-what-it-did-not-reach)
- [8. Reproduction](#8-reproduction)

## 1. What this file is, and what it is not

One deduplicated ledger of every defect, gap, weak spot and danger zone this repository has already
recorded somewhere, gathered from every source the phase-1 brief named:

- `docs/findings/*.md` and the machine companions beside them (`zero_findings_ledger.jsonl`,
  `zero_findings_ratchet.tsv`, `gate_triage_522.tsv`, the four per-identity/count debt ratchets besides
  `zero_findings_ratchet.tsv`: `python_lint`, `unchecked_throwing_call`, `script_docs`, `md_db_sync`,
  `reopens_docs`);
- `docs/qa/**/VERIFICATION.md` (16 documents);
- `docs/research/*.md` (7 documents);
- `docs/mission/v74/*.md`, `v75/PHASE2_FINDINGS.md`, `v76/*.md` and their `.tsv` indexes;
- `docs/CLAIM_REALITY_LEDGER.md`;
- `scripts/gates/gate_ledger_deferrals.tsv` (§11.4.227(A) registered deferrals);
- `config/full_suite_known_failures.tsv`;
- every `Bug`-type row of `docs/workable_items.db` (180 rows).

**What it is not.** It is not a new tracker. §11.4.93/§11.4.95 make the SQLite DB the single source of
truth for *work*, and this file does not compete with it: every row that has a tracker identity names
it in `tracked_item` (678 of 989 rows do), and no row here may be closed here. It is a **consolidated
view** whose value is that it (a) puts the 451 registered gate deferrals, the 615-row sweep ledger, the
180 tracked Bug items and 63 hand-curated narrative findings on one identity scheme, and (b) surfaces
the eleven places where two documents disagree — which the individual sources cannot do, because each
one only sees itself.

**No row was created from a guess** (§11.4.6). A row exists because a source file states it, and the
`evidence` column names where. Where a source emits no severity, the row says `unassigned` rather than
inventing one — see §3.

## 2. Identity and deduplication rules

The brief is explicit that a prior attempt wrongly merged siblings by title **prefix**. This pass
therefore deduplicates on **subject + scope**, never on a title substring, and applies these rules:

| # | Rule | Effect |
| --- | --- | --- |
| R1 | Identity is `(subject, scope)`, compared exactly | 0 duplicate `(subject, scope)` pairs survive; a repeated subject with a different scope is kept as a distinct row |
| R2 | A sweep finding whose `file` is `scripts/gates/gate_ledger_deferrals.tsv` is the **same issue** as that gate's deferral row | the `GATE` row wins; 615 sweep rows collapse to 219 + the deferral set |
| R3 | A `docs/qa/**/VERIFICATION.md` that verifies a closed item contributes **no new row**: the issue *is* the item | 13 of the 16 QA docs are absorbed into their `ATG` row |
| R4 | `docs/owed_gate_implementations.md` is a rendered mirror of the deferral registry (its own header defers to it) | not double-counted |
| R5 | A `config/full_suite_known_failures.tsv` row is kept **as well as** its tracked item: the item and the tolerance are two facts | 2 rows, both pointing at `CON-047` |
| R6 | A per-identity debt row (a closed item missing from its rendered doc; a `Reopens.md` missing) is **distinct** from that item's own defect | 16 tracked ids therefore appear in more than one row; each pair is defect + debt-of-defect, never a duplicate |
| R7 | A class the §11.4.261 ratchet narrowed to a ceiling of 0 is **not** re-imported finding-by-finding from the stale JSONL ledger. It is reported as ONE `CARRIER` row per class, naming both numbers | 396 ledger rows accounted for in 4 rows instead of importing known-false findings |
| R8 | A row whose two sources disagree is not merged: it becomes a `CONFLICT` row carrying **both** sides | 11 rows, §4 |

The one place two rows deliberately describe the same *number* is `C-01`: that is the point of the row.

## 3. Counts

### 3.1 By §11.4.261 class

| Class | Rows |
| --- | --- |
| unresolved_197 | 460 |
| weak_spot | 252 |
| shortcoming | 113 |
| divergent_stale_orphan | 54 |
| danger_zone | 51 |
| bluff | 22 |
| gap | 21 |
| skipped_test | 12 |
| uncatalogued_antipattern | 3 |
| todo_fixme_placeholder | 1 |
| **total** | **989** |

`unresolved_197` dominates because 451 of those rows are §11.4.227(A) registered gate deferrals — a gate
whose name and contract exist, whose implementation does not. That is the single largest body of known
debt in this repository and it is concentrated: **317 of the 451 rows sit on two bucket ids**
(`OWED-GATE-192` 186, `OWED-GATE-191` 131), which is exactly the defect `R-04` describes.

The three `uncatalogued_antipattern` rows are **not** imported sweep findings: two are the lint-debt
ratchet totals (`ruff` 2980, `unchecked-throwing-call` 1395), which are uncatalogued antipatterns by
construction, and the third is the `CARRIER` row of rule R7. The single `todo_fixme_placeholder` row is
likewise the R7 `CARRIER` row: the class itself sits at a ceiling of 0, with no live finding.

### 3.2 By severity

| Severity | Rows | Where it comes from |
| --- | --- | --- |
| critical | 12 | measured: `risk.tsv`, `P2_danger_zones.md` D1, the v75/v76 audits, the claim ledger |
| high | 48 | measured by the source |
| medium | 150 | measured by the source |
| low | 90 | measured by the source |
| **unassigned** | **689** | the instrument emits no severity |
| **total** | **989** | |

**`unassigned` is a finding, not a formatting artefact.** Neither the §11.4.261 sweep (615 findings,
219 of them still live) nor the §11.4.227(A) deferral registry (451 rows) records a severity. So
**70 % of the known issues cannot be triaged by severity from their own records** — a triage pass has to
read all 689 rows to find the ones that matter. Recorded rather than papered over (§11.4.6); assigning a
per-class default severity would have been a guess dressed as a measurement (§11.4.273).

### 3.3 By status

| Status | Rows |
| --- | --- |
| open | 936 |
| fixed | 48 |
| stale | 5 |
| **total** | **989** |

`fixed` = the tracker's own terminal status (`Fixed`/`Implemented`/`Completed`/`Obsolete`) for the 48
closed Bug items, plus one narrative row whose repair is evidenced (`gate_triage_522` parse artefacts).
`stale` = 4 `CARRIER` rows and `R-02`; see §5.

### 3.4 By source document

| Source | Rows |
| --- | --- |
| `scripts/gates/gate_ledger_deferrals.tsv` | 451 |
| `docs/findings/zero_findings_ledger.jsonl` | 219 |
| `docs/workable_items.db` (Bug items) | 180 |
| `docs/findings/md_db_sync_ratchet.tsv` | 37 |
| `docs/mission/v76/RISK_AUDIT.md` (+ `risk.tsv`) | 14 |
| `docs/mission/v76/TEST_TYPE_AUDIT.md` | 10 |
| `docs/CLAIM_REALITY_LEDGER.md` | 9 |
| `docs/mission/v75/PHASE2_FINDINGS.md` | 7 |
| `docs/mission/v74/P2_danger_zones.md` | 6 |
| `docs/findings/zero_findings_ratchet.tsv` | 5 |
| `docs/mission/v74/P2_anchor_enforcement_gap.md` | 4 |
| `docs/findings/wave_gate_audit_2026-12-03.md` | 4 |
| `docs/findings/helixqa_gap.md` | 3 |
| `docs/findings/verification_v76.md` | 3 |
| `docs/findings/reopens_docs_ratchet.tsv` | 3 |
| `docs/findings/payg_remediation.md` | 2 |
| `docs/mission/v76/DOC_AUDIT.md` | 2 |
| `config/full_suite_known_failures.tsv` | 2 |
| 17 further documents, one row each (see §3.5) | 17 |
| conflict rows (this file, §4) | 11 |
| **total** | **989** |

### 3.5 The seventeen single-row documents

Each contributes exactly one row: `docs/findings/covenant_propagation_divergence_2026-12-03.md`,
`docs/findings/phantom_clause_citations_2026-12-03.md`, `docs/findings/gitverse_415_root_cause.md`,
`docs/findings/gate_triage_522.tsv`, `docs/findings/lens_known_false_positives.md`,
`docs/findings/python_lint_ratchet.tsv`, `docs/findings/script_docs_ratchet.tsv`,
`docs/findings/unchecked_throwing_call_ratchet.tsv`, `docs/mission/v76/UNFINISHED_CODE.md`,
`docs/mission/v76/SPECKIT_STATE.md`, `docs/research/root_cause_mistake_pattern.md`,
`docs/research/pi_tui_slowdown_root_cause.md`, `docs/research/tui_glitch_root_cause.md`,
`docs/research/P2_astgrep_rule_scope.md`, `docs/qa/bug-audit-2026-12-03/VERIFICATION.md`,
`docs/qa/retest-partial-2026-12-04/VERIFICATION.md`, `docs/qa/repro-gate-unset-2026-12-04/VERIFICATION.md`.

## 4. The eleven conflicts — two documents disagreeing about the same thing

Each is a finding in its own right: at least one of the two sides is wrong, and which one is wrong
changes what the remaining work is.

| Id | Severity | The disagreement |
| --- | --- | --- |
| **C-01** | critical | **Zero-findings: 615 open, or four classes at zero?** `docs/findings/zero_findings_ledger.jsonl` still records 615 findings OPEN, including 138 `todo_fixme_placeholder`, 231 `uncatalogued_antipattern`, 22 `divergent_stale_orphan` and 5 `shortcoming`. `docs/findings/zero_findings_ratchet.tsv` records those four classes narrowed to a CEILING OF 0 at the root cause on 2026-12-06..08 (`CODE_TOTAL` 1003→863→841), each with a paired mutation. The JSONL was never regenerated after the detector fixes, so the two files disagree about the same number — and any consumer of the ledger over-counts the tree by 396 findings. |
| **C-02** | high | **README: computed, or hand-typed?** `README.md`'s "Facts at a glance" states every number is computed from the repository; `v75/PHASE2_FINDINGS.md` §2 measured 9 of 11 rows wrong. `docs/CLAIM_REALITY_LEDGER.md` then scopes the advertised surface to the **badge row only**, so the wrong facts table falls outside the claim set and no gate covers it. |
| **C-03** | medium | **HelixQA: 6 missing replace targets or 7?** `v76/TEST_TYPE_AUDIT.md` §9 row 5 says "gap doc says 7 — correct it"; the gap doc states 6 of 8 and explicitly rules out a seventh ("are not a seventh gap", line 79), and `verification_v76.md` claim 4 plus the test's own SKIP line both say 6. The audit is on the wrong side here. |
| **C-04** | high | **UNIMPLEMENTED gates: 9 or 18?** `v74/P2_anchor_enforcement_gap.md` (2026-12-05) reads IMPLEMENTED 303 / DEFERRED 420 / **UNIMPLEMENTED 9** from the §11.4.227(A) engine; `v76/RISK_AUDIT.md` R-04 (2026-12-08) reports **`unimplemented=18` vs baseline=0** from the same engine and the same file. |
| **C-05** | high | **Bucket count drift.** R-04 records 420 deferrals with 302 on two bucket ids (`OWED-GATE-191` 127, `OWED-GATE-192` 175). The file at HEAD has **451 rows with 317 on those two ids** (192: 186, 191: 131). The bulk-bucket defect R-04 describes is still live; neither published number is current. |
| **C-06** | high | **Is the `danger_zone` detector blind, or was its 172→30 drop real?** `v74/P2_danger_zones.md` D1 says a file-level exemption makes the detector blind to 84 % of the corpus; `zero_findings_ratchet.tsv` records `danger_zone` 172→30 "after real `${VAR:?}` guards at the delete sites, confirmed instrument-independently". Both describe the same detector; only one can be right about whether it can see. |
| **C-07** | high | **R-02 is a CRITICAL that is no longer true.** R-02 states known-failure rows match on a bare log substring; at HEAD the free-text branch is **removed** and a non-`reason:` signature **raises** (`scripts/full_suite/run_full_suite.py:4572-4596`), and the TSV's own header records the removal. The audit predates the fix and was never re-issued — which is why `R-02` carries status `stale` in the ledger. |
| **C-08** | high | **Is the §11.4.27 type-coverage gate a bluff, and does Challenges have zero tests?** `v75/PHASE2_FINDINGS.md` §1b–1c says the gate is a proven bluff and Challenges has ZERO tests; `v76/TEST_TYPE_AUDIT.md` §1 says the gate passes, all 15 types have real executable implementations, and Challenges is "genuinely exercised". Opposite verdicts on the same gate and the same type. |
| **C-09** | medium | **The GitHub fine-grained-PAT policy: blocking or not?** `docs/research/root_cause_mistake_pattern.md` §5 lists "the GitHub org fine-grained-PAT policy blocking `gh`-mediated work" among the open, owed items; the later `docs/findings/github_release_blocker.md` measures that the 366-day policy constrains *creating* a credential, not *using* the ones this host holds, and concludes it does not block. |
| **C-10** | medium | **CON-631 is closed while its own title asserts the census is still red.** `CON-631` reads "env-read census is still red for two gates after CON-121 was fixed" and its status is `Fixed`; the bug audit's note on `CON-121` says the census "still FAILs for two DIFFERENT gates". Either the census was repaired and the title is stale, or the closure is unsupported by the title's own claim. |
| **C-11** | medium | **CON-314 is `Fixed` in the tracker but NOT REPRODUCIBLE on this host.** The audit records non-reproduction against uutils 0.10.0 and says honestly that non-reproduction is not "was never real"; `docs/qa/repro-gate-unset-2026-12-04` adds that 6 Bug items were closed with `reproduction_state = UNSET`, which §11.4.294(D) forbids for a VERIFIED-DONE claim. |

## 5. What phase 1 re-verified, and what it only carried forward

Five rows are marked `stale` because phase 1 checked the tree and the claim no longer holds, or the
source contradicts a later measurement:

| Row | Why it is `stale` |
| --- | --- |
| `R-02` (+ `C-07`) | the bare-substring known-failure match is gone at HEAD; the code now raises on a non-`reason:` signature |
| `CARRIER/todo_fixme_placeholder` (138 open in the JSONL) | the ratchet measured 140 → 0 at the root cause on the same tree, with the detector change pinned by tests T28–T30 |
| `CARRIER/uncatalogued_antipattern` (231 open in the JSONL) | measured 69 → 0 at the root cause (structural-condition detector, T34–T38) |
| `CARRIER/divergent_stale_orphan` (22 open in the JSONL) | measured 22 → 0 (3 tracked symlinks + 19 byte-identical-by-construction copies) |
| `CARRIER/shortcoming` (5 open in the JSONL) | the last live one was a false positive of a 3-line owner window; measured 1 → 0 with all 1100 other findings byte-identical |

`R-01` and `R-04` were re-measured and stand: the suite manifest still carries **508 heavy of 1419
rows**, and the deferral file still concentrates **317 of 451 rows on two ids**.

Everything else is **carried forward at the status its own source records**. Phase 1 did not re-run 989
findings: re-running the multi-hour heavy suite, 451 gate probes and 219 sweep findings is phase-2 work.
A row marked `open` therefore means "the source that owns it records it as open", never "phase 1
reproduced it". That distinction is the honest boundary of a discovery pass (§11.4.6).

## 6. The twelve critical rows

| Ledger id | Class | Subject |
| --- | --- | --- |
| ISS-0181 | bluff | `R-01` — 352 of 353 gate mutation proofs (508 units overall) are `tier=heavy`, so the DEFAULT `run_full_suite.sh` executes the mutation proof for **1 gate of 353**; no gate references `--include-heavy` |
| ISS-0182 | bluff | `R-02` — known-failure rows match on a bare log substring (**stale at HEAD**, see `C-07`) |
| ISS-0199 | unresolved_197 | 19 class-(a) genuine unfinished implementations, **2 release-blocking** (the doc-integrity validator fails its own selfcheck; §11.4.294(I) is unimplemented) |
| ISS-0207 | danger_zone | `D1` — the `danger_zone` detector exempts 84 % of the corpus **by file, not by site** |
| ISS-0214 | bluff | Five instruments reported a proxy as the condition and were believed for weeks; the session's stated pattern: *an assertion made where a measurement was available, by the party that benefits from the answer* |
| ISS-0234 | bluff | The zero-findings ratchet was breached by **602** findings and was never wired into any run |
| ISS-0235 | bluff | The §11.4.27 test-type coverage gate reads the manifest's **text**, so a type counts COVERED with no executed proof |
| ISS-0251 | bluff | Advertised `Gates` badge — `coverage-theater`, no fresh candidate-fingerprinted PASS verdict per §11.4.266(D) |
| ISS-0253 | bluff | Advertised `Mutation` badge — same |
| ISS-0255 | bluff | Advertised `Readiness` badge — `green-but-broken`, same |
| ISS-0256 | bluff | Advertised `Submodules` badge — `green-but-broken`; measured: 0 of 27 submodules initialised while the badge is green (the §11.4.196(F) configured-≠-in-use shape) |
| ISS-0979 | divergent_stale_orphan | `C-01` — the ledger and the ratchet disagree about the same measurement |

## 7. Coverage of this discovery pass, and what it did not reach

**Read and folded in:** all 12 `docs/findings/*.md`, all 9 machine companions there, all 16
`docs/qa/**/VERIFICATION.md`, all 7 `docs/research/*.md`, `docs/mission/v74/P2_danger_zones.md` +
`P2_anchor_enforcement_gap.md`, `v75/PHASE2_FINDINGS.md`, `v76/{RISK_AUDIT,TEST_TYPE_AUDIT,DOC_AUDIT,
UNFINISHED_CODE,SPECKIT_STATE}.md` + `risk.tsv`, `docs/CLAIM_REALITY_LEDGER.md`,
`scripts/gates/gate_ledger_deferrals.tsv`, `config/full_suite_known_failures.tsv`, and the Bug rows of
`docs/workable_items.db`.

**Deliberately not given their own rows, with the reason:**

- `docs/mission/v74/*` beyond the two files above (`P1_*`, `P3_*`, `P4_*`, `P5_*`, `P6_*`, `P7_*`,
  `P8_*`, 25 documents) — their findings either became tracked items (deduped into the `ATG` row) or were
  superseded by the v75/v76 audits; folding them in would re-import closed history at scale. **This is
  the largest uncovered surface of this pass.**
- `docs/mission/v76/{PROMPT_RECOVERY,WORK_INVENTORY,TRIAGE}.md` — the inventory/triage files are keyed on
  the DB (deduped); `PROMPT_RECOVERY` states no distinct defect.
- 13 of the 16 QA verification documents verify a closed item and contribute no issue of their own
  (`con-270`, `con-312`, `con-314`, `con-379`, `con-599`, `con-615`, `con-636`, `con-637`,
  `env-read-census`, `fastcycle-audit`, `ready-for-testing`, `setup-rev4`, `update-rev3`); the other three
  raise findings of their own and are rows (`bug-audit`, `retest-partial`, `repro-gate-unset`).
- `docs/gate_coverage_11_4_239_262.md`, `docs/PRODUCTION_READINESS.md`, `docs/owed_gate_implementations.md`
  — the first two are status documents whose claims are already represented by the `CLAIM` and `RISK`
  rows; the third is the rendered twin of the deferral registry (rule R4).
- `docs/workable_items.db` `Feature`/`Task` rows (413 open) — out of scope for a *defect* ledger; they are
  work, not known issues, and the DB is their source of truth.

**Not attempted:** re-running any gate, suite or probe (that is phase 2), and closing anything (a
ledger row is not a closure — §11.4.146(D3) custody still applies).

## 8. Reproduction

The §11.4.44 revision header of this file is at the top; the ledger is generated, not hand-typed
(§11.4.274): one Python driver reads every source above, applies rules R1–R8 and emits
`ISSUES_LEDGER.tsv`. Regenerate rather than hand-edit; the driver is deterministic (subject+scope sort
inside each source family, so ids are stable for an unchanged tree).

Structural checks that were run on the emitted file:

- every one of the 989 data rows has exactly **9 TAB-separated fields**;
- **0** duplicate `(subject, scope)` pairs;
- class and severity values are inside their closed sets (severity extended by the single honest value
  `unassigned`, explained in §3.2);
- no field contains a TAB or a newline — implied by the field-count check, and quotes are normalised to
  `'` so the file needs no quoting convention.

## 9. Sibling phase-1 outputs this ledger does not duplicate

The v77 phase-1 brief was split across workers; these files landed beside this one and cover different
axes, deliberately without overlap:

| File | What it holds | Relation to this ledger |
| --- | --- | --- |
| [`WORK_INVENTORY.md`](WORK_INVENTORY.md) / `.tsv` | every NON-TERMINAL row of the DB (546 rows), with a verdict per row | breadth of *work*; this ledger is breadth of *defects* and keeps only the 180 `Bug` rows plus the non-DB sources |
| [`ANCHOR_GAPS.tsv`](ANCHOR_GAPS.tsv) | per-anchor enforcement inventory from the single anchor parser + the §11.4.227(A) gate ledger | granularity of §11.4.227; this ledger carries only the v74 five-state aggregate (rows `ISS-0190`–`ISS-0193`) |
| [`UNBUILT_PROMISES.tsv`](UNBUILT_PROMISES.tsv) | documentation claims pointing at deliverables that do not exist | a distinct discovery class; where such a claim is already a tracked defect it appears here too (`CON-643`) |

None of the three is re-derived here, and nothing in this ledger contradicts them: they read different
axes of the same tree on the same day.

**Reachability (§11.4.212), stated honestly:** this pair of files is not yet linked from
`docs/mission/README.md`, so until that index is updated it is an orphan — an owed one-line edit, not a
claim that the link exists.

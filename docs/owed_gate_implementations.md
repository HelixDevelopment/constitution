# Owed gate implementations — §11.4.227(A) deferral registry

| Field | Value |
| --- | --- |
| Revision | 38 |
| Created | 2026-08-20 |
| Last modified | 2026-12-25T21:00:00Z |
| Status | active |

## Table of contents

- [Why this document exists](#why-this-document-exists)
- [Acceptance criteria (apply to every `OWED-GATE-*` item)](#acceptance-criteria-apply-to-every-owed-gate--item)
- [A. Owed gate implementations](#a-owed-gate-implementations)
  - [§11.4.27](#11427)
  - [§11.4.33](#11433)
  - [§11.4.148](#114148)
  - [§11.4.169](#114169)
  - [§11.4.233](#114233)
  - [§11.4.234](#114234)
  - [§11.4.236](#114236)
  - [§11.4.237](#114237)
  - [§11.4.238](#114238)
  - [§11.4.239](#114239)
  - [§11.4.240](#114240)
  - [§11.4.241](#114241)
  - [§11.4.242](#114242)
  - [§11.4.243](#114243)
  - [§11.4.244](#114244)
  - [§11.4.245](#114245)
  - [§11.4.246](#114246)
  - [§11.4.247](#114247)
  - [§11.4.248](#114248)
  - [§11.4.249](#114249)
  - [§11.4.250](#114250)
  - [§11.4.251](#114251)
  - [§11.4.252](#114252)
  - [§11.4.253](#114253)
  - [§11.4.254](#114254)
  - [§11.4.257](#114257)
  - [§11.4.258](#114258)
  - [§11.4.259](#114259)
  - [§11.4.260](#114260)
  - [§11.4.261](#114261)
  - [§11.4.262](#114262)
  - [§11.4.264](#114264)
  - [§11.4.265](#114265)
  - [§11.4.266](#114266)
  - [§11.4.267](#114267)
- [B. Token-extraction artifacts — not real gate names](#b-token-extraction-artifacts-not-real-gate-names)
  - [B.1 Prose-range artifacts (Constitution.md line 9)](#b1-prose-range-artifacts-constitutionmd-line-9)
  - [B.2 Hyphen line-wrap artifacts (mirror files)](#b2-hyphen-line-wrap-artifacts-mirror-files)
- [Note on `CM-COVENANT-114-27-PROPAGATION`](#note-on-cm-covenant-114-27-propagation)
- [B. Landed-but-not-wired: the 29 engine-driven propagation gates](#b-landed-but-not-wired-the-29-engine-driven-propagation-gates)
  - [B.1 Findings from the independent adversarial verification (2026-08-20)](#b1-findings-from-the-independent-adversarial-verification-2026-08-20)
- [C. Merge-introduced deferrals (§11.4.263, arrived 2026-08-20 via upstream 502586c)](#c-merge-introduced-deferrals-114263-arrived-2026-08-20-via-upstream-502586c)
- [D. Deferrals registered 2026-08-26 — the 15 `OWED-GATE-*` ids that pointed at no tracked item](#d-deferrals-registered-2026-08-26-the-15-owed-gate--ids-that-pointed-at-no-tracked-item)
  - [§11.4.176](#114176)
  - [§11.4.269](#114269)
  - [§11.4.270](#114270)
  - [§11.4.238](#114238)
  - [§11.4.268](#114268)
  - [§11.4.115](#114115)
  - [§11.4.240](#114240)
  - [§11.4.271](#114271)
  - [§11.4.275 (registered 2026-09-28 — the 10 recommended gates the anchor's own landing left named-but-undeferred, discovered by CM-GATE-LEDGER-RATCHET going 403→412 with zero rows added to `gate_ledger_deferrals.tsv` for the new names)](#114275-registered-2026-09-28-the-10-recommended-gates-the-anchors-own-landing-left-named-but-undeferred-discovered-by-cm-gate-ledger-ratchet-going-403412-with-zero-rows-added-to-gate_ledger_deferralstsv-for-the-new-names)
  - [§11.4.235(D) (registered 2026-10-03 — added 2026-10-05, currency check: this row existed in `gate_ledger_deferrals.tsv` but was never documented here)](#114235d-registered-2026-10-03-added-2026-10-05-currency-check-this-row-existed-in-gate_ledger_deferralstsv-but-was-never-documented-here)
  - [§11.4.230(D) (registered 2026-10-04 — added 2026-10-05, currency check: these four rows existed in `gate_ledger_deferrals.tsv` but were never documented here)](#114230d-registered-2026-10-04-added-2026-10-05-currency-check-these-four-rows-existed-in-gate_ledger_deferralstsv-but-were-never-documented-here)
  - [§11.4.276 (registered 2026-10-05 — landed the SAME session as this currency check, per the operator CRITICAL mandate on excessive review-round counts)](#114276-registered-2026-10-05-landed-the-same-session-as-this-currency-check-per-the-operator-critical-mandate-on-excessive-review-round-counts)
  - [§11.4.235(E) (registered 2026-10-09 — documented here 2026-10-12 as a currency fix; the TSV row predated this entry)](#114235e-registered-2026-10-09-documented-here-2026-10-12-as-a-currency-fix-the-tsv-row-predated-this-entry)
  - [§11.4.230(E) (registered 2026-10-12 — operator CRITICAL mandate: quick visible results, hardening tracked to production readiness)](#114230e-registered-2026-10-12-operator-critical-mandate-quick-visible-results-hardening-tracked-to-production-readiness)
  - [§11.4.277 (registered 2026-10-13 — landed with the anchor; gate code is a separate work item)](#114277-registered-2026-10-13-landed-with-the-anchor-gate-code-is-a-separate-work-item)
  - [§11.4.278 (registered 2026-10-13 — landed with the anchor; gate code is a separate work item)](#114278-registered-2026-10-13-landed-with-the-anchor-gate-code-is-a-separate-work-item)
  - [§11.4.278(L) (registered 2026-10-21 — landed with the Vision model identity and tiers clause; gate code is a separate work item)](#114278l-registered-2026-10-21-landed-with-the-vision-model-identity-and-tiers-clause-gate-code-is-a-separate-work-item)
  - [§11.4.141 M2/M3 (named 2026-10-17 in f9290df without deferral rows; registered 2026-10-21 to restore the §11.4.227(A) ratchet)](#114141-m2m3-named-2026-10-17-in-f9290df-without-deferral-rows-registered-2026-10-21-to-restore-the-114227a-ratchet)
  - [§11.4.287 destructive-path safeguard (registered 2026-10-24 — checks owed; no gate name is minted until its seam exists)](#114287-destructive-path-safeguard-registered-2026-10-24-checks-owed-no-gate-name-is-minted-until-its-seam-exists)
  - [§11.4.288 all work on `main`, recursively (registered 2026-10-26)](#114288-all-work-on-main-recursively-registered-2026-10-26)
  - [§11.4.288 fix round: default destination and citation gates (registered 2026-10-26)](#114288-fix-round-default-destination-and-citation-gates-registered-2026-10-26)
  - [§11.4.289 no stubs or mocks as evidence (registered 2026-10-26)](#114289-no-stubs-or-mocks-as-evidence-registered-2026-10-26)
  - [§11.4.291 capacity-aware decision-model placement (registered 2026-10-28)](#114291-capacity-aware-decision-model-placement-registered-2026-10-28)
  - [§11.4.230(F) continuous release train and §11.4.276(G) round cap (registered 2026-10-30)](#114230f-continuous-release-train-and-114276g-round-cap-registered-2026-10-30)
  - [§11.4.292 reproduce first (registered 2026-11-03)](#114292-reproduce-first-registered-2026-11-03)
  - [§11.4.293 scope discipline and image no-worse proof (registered 2026-11-03)](#114293-scope-discipline-and-image-no-worse-proof-registered-2026-11-03)
  - [§11.4.294 reproduction and investigation states as workable-item fields (registered 2026-11-03)](#114294-reproduction-and-investigation-states-as-workable-item-fields-registered-2026-11-03)
  - [§11.4.295 substitute app, same verdict (registered 2026-11-03)](#114295-substitute-app-same-verdict-registered-2026-11-03)
  - [§11.4.296 GitHub Issues as a source of workable items (registered 2026-11-05)](#114296-github-issues-as-a-source-of-workable-items-registered-2026-11-05)
  - [§11.4.297 Pull-request delivery (registered 2026-11-07)](#114297-pull-request-delivery-registered-2026-11-07)
  - [§11.4.298 Release gate per product (registered 2026-11-07)](#114298-release-gate-per-product-registered-2026-11-07)
  - [§11.4.298(H), hosted static files (registered 2026-12-01)](#114298h-hosted-static-files-registered-2026-12-01)
  - [§11.4.288 amendment note, landing parity on every upstream (registered 2026-11-24)](#114288-amendment-note-landing-parity-on-every-upstream-registered-2026-11-24)
  - [§11.4.302 every spotted issue is fixed, never left behind (registered 2026-12-01)](#114302-every-spotted-issue-is-fixed-never-left-behind-registered-2026-12-01)
  - [§11.4.303 sensitive data in a private nested submodule (registered 2026-11-30)](#114303-sensitive-data-in-a-private-nested-submodule-registered-2026-11-30)
  - [Follow-up: duplicate deferral IDs accepted by the ledger ratchet (recorded 2026-10-28, not a gate)](#follow-up-duplicate-deferral-ids-accepted-by-the-ledger-ratchet-recorded-2026-10-28-not-a-gate)
  - [Follow-up: a recovered `stopping` set can stay running with no owner (recorded 2026-10-28, round-4 review U1, not a gate)](#follow-up-a-recovered-stopping-set-can-stay-running-with-no-owner-recorded-2026-10-28-round-4-review-u1-not-a-gate)
  - [v74 / P4 — the 19 anchor-level silent-debt anchors (registered 2026-12-05)](#v74-p4-the-19-anchor-level-silent-debt-anchors-registered-2026-12-05)
- [OWED-GATE-191 — §11.4.* propagation gates with no generated wrapper (137 gates)](#owed-gate-191-114-propagation-gates-with-no-generated-wrapper-137-gates)
- [OWED-GATE-192 — named gates with no executable seam (266 gates)](#owed-gate-192-named-gates-with-no-executable-seam-266-gates)
- [R20 (2026-12-06) — five custody-store gates IMPLEMENTED, deferral rows removed](#r20-2026-12-06-five-custody-store-gates-implemented-deferral-rows-removed)
- [R21 (2026-12-07) — three gate names IMPLEMENTED, deferral rows removed](#r21-2026-12-07-three-gate-names-implemented-deferral-rows-removed)
- [R22 (2026-12-18, triage group 6) — four names formerly under OWED-GATE-192 retired](#r22-2026-12-18-triage-group-6--four-names-formerly-under-owed-gate-192-retired)
- [R28 (2026-12-24, context-efficiency WP7) — `CM-SKILL-SURFACE-BUDGET` retired from OWED-GATE-192](#r28-2026-12-24-context-efficiency-wp7--cm-skill-surface-budget-retired-from-owed-gate-192)
- [R29 (2026-12-25, context-efficiency WP2) — `CM-CONTEXT-FOOTPRINT-BUDGET` IMPLEMENTED for the generated layers, OWED-GATE-144 retired, carrier half re-registered as OWED-GATE-213](#r29-2026-12-25-context-efficiency-wp2--cm-context-footprint-budget-implemented-for-the-generated-layers-owed-gate-144-retired-carrier-half-re-registered-as-owed-gate-213)

**Description:** The tracked work items every row of `scripts/gates/gate_ledger_deferrals.tsv` points at.
**Authority:** §11.4.227(A) (named-gate ledger + monotone-decrease ratchet), §11.4.197 (started work reaches a terminal state), §11.4.6 (no-guessing).

**R6 (2026-10-05, currency check):** this document had fallen 8 rows behind `gate_ledger_deferrals.tsv` — `OWED-GATE-106` (§11.4.235(D), registered 2026-10-03) and `OWED-GATE-107` through `OWED-GATE-110` (§11.4.230(D), registered 2026-10-04) were both already in the TSV but documented nowhere in this file; `OWED-GATE-111` through `OWED-GATE-113` (§11.4.276, registered the same session as this currency check) were likewise TSV-only. All 8 are now documented in Section A below (new `### §11.4.235(D)`, `### §11.4.230(D)`, and `### §11.4.276` subsections). Verified by direct diff against the live TSV (`grep -E "OWED-GATE-10[6-9]|OWED-GATE-11[0-3]"`), not assumed.

**R10 (2026-10-21, currency check):** `OWED-GATE-143` (`CM-VISION-MODEL-IDENTITY-RECORDED`, §11.4.278(L)) and `OWED-GATE-144`/`OWED-GATE-145` (§11.4.141 M2/M3) were registered in `gate_ledger_deferrals.tsv` on 2026-10-21; all three are now documented in Section A (new `### §11.4.278(L)` and `### §11.4.141 M2/M3` subsections). Verified by matching every `OWED-GATE-NNN` row of the TSV against a `- **OWED-GATE-NNN** — \`GATE\`` entry here, with a positive and a negative control needle. That check still reports one PRE-EXISTING mismatch it did not introduce: the TSV binds `OWED-GATE-076` to `CM-DEVICE-LOCK-DEADLOCK-FREE`, while this document's `OWED-GATE-076` entry names `CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`; it is left for the owner of those rows to reconcile (§11.4.6, not guessed here).

**R11 (2026-10-26, §11.4.288):** `OWED-GATE-150` to `OWED-GATE-152` (`CM-ALL-WORK-ON-MAIN`, `CM-SUBMODULE-POINTER-ON-MAIN`, `CM-VEHICLE-MERGED-AND-RETIRED`) were registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.288; the section below lists them. The ledger stayed at unimplemented 394 = baseline 394 (measured before and after).

**R13 (2026-10-26, §11.4.289):** `OWED-GATE-161` to `OWED-GATE-164` registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.289; section at the end of this file.

**R14 (2026-10-28, §11.4.291):** `OWED-GATE-165` to `OWED-GATE-168` registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.291; section at the end of this file.

**R16 (2026-11-03, §11.4.292):** `OWED-GATE-174` (`CM-REPRODUCTION-RECORD-BEFORE-FIX`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.292; section after the §11.4.230(F) section.

**R17 (2026-11-03, §11.4.293):** `OWED-GATE-175` (`CM-COMMIT-NAMES-ROADMAP-ITEM`) and `OWED-GATE-176` (`CM-IMAGE-NO-WORSE-PROVEN`) registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.293; section after the §11.4.292 section.

**R18 (2026-11-03, §11.4.294):** `OWED-GATE-177` (`CM-STATE-FIELDS-LIFECYCLE`), `OWED-GATE-178` (`CM-STATE-PROPAGATION`) and `OWED-GATE-179` (`CM-STATE-TRACKER-MIRROR`) registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.294; section after the §11.4.293 section.

**R19 (2026-11-03, §11.4.295):** `OWED-GATE-180` (`CM-GEO-SUBSTITUTE-SAME-VERDICT`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.295; section after the §11.4.294 section.

**R20 (2026-11-05, §11.4.296):** `OWED-GATE-181` (`CM-GITHUB-ISSUES-SYNC-EVIDENCE`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.296; section after the §11.4.295 section.

**R21 (2026-11-07, §11.4.297):** `OWED-GATE-182` (`CM-PR-LANDING-READBACK`), `OWED-GATE-183` (`CM-PR-EVIDENCE-RESOLVES-FROM-TIP`) and `OWED-GATE-184` (`CM-SUBMODULE-PIN-MIRROR-PARITY`) registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.297; section after the §11.4.296 section.

**R22 (2026-11-07, §11.4.298):** `OWED-GATE-185` (`CM-RELEASE-GATE-PER-PRODUCT`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.298; section after the §11.4.297 section.
**R26 (2026-11-30, §11.4.303):** `OWED-GATE-197` (`CM-SENSITIVE-DATA-IN-PRIVATE-SUBMODULE`), `OWED-GATE-197` (`CM-PRIVATE-SUBMODULE-VISIBILITY-READBACK`), `OWED-GATE-197` (`CM-SECRETS-ABSENT-FAILS-CLOSED`) and `OWED-GATE-197` (`CM-SENSITIVE-INVENTORY-BY-NAME-ONLY`) registered in `gate_ledger_deferrals.tsv` in the same change that named them in §11.4.303.

**R25 (2026-12-01, §11.4.298(H)):** `OWED-GATE-193` (`CM-RELEASE-GATE-HOSTED-STATIC`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.298(H); section after the `OWED-GATE-185` entry.

**R24 (2026-11-24, §11.4.299):** `OWED-GATE-187` (`CM-UPSTREAM-PARITY-AFTER-MERGE`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.299.
**R25 (2026-12-01, §11.4.301):** `OWED-GATE-189` (`CM-EVERY-SPOTTED-ISSUE-FIXED`) registered in `gate_ledger_deferrals.tsv` in the same change that named it in §11.4.301; section after the `OWED-GATE-188` entry.

**R23 (2026-11-07, §11.4.297 audit fixes):** the `OWED-GATE-182` contract now also requires a source-correctness GO recorded for the merged head and the remote base tip, fetched right before the merge, to be an ancestor of the merged head (§11.4.297(C)(2)(a) and (g)); two paired mutations added to match. No row added or removed.

**R12 (2026-10-26, §11.4.288 fix round):** `OWED-GATE-153` to `OWED-GATE-155` (`CM-WORK-TRACK-BINDING-REGISTRY-MAIN-DEFAULT`, `CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED`, `CM-PHANTOM-CLAUSE-CITATION-RESOLVES`) were registered in `gate_ledger_deferrals.tsv` after the independent review of the §11.4.288 change; the section below lists them. The ledger stayed at unimplemented 394 = baseline 394. Also tracked, not done here: the progressive layer (`progressive/rules/` lacks 11.4.285 to 11.4.288 and serves unamended 11.4.195, 11.4.188, 11.4.211 text), `CLAUDE_ANCHORS_FULL.md` (no 11.4.288, still cites the phantom `167(I)`), and the stale html/pdf/docx twins; none regenerated, and the index-freshness gate does not cover progressive output.

**R27 (2026-12-06, gate-debt paydown — four mechanism gates LANDED):** four registered deferrals were paid off and their rows REMOVED from `scripts/gates/gate_ledger_deferrals.tsv` in the same change that landed each gate, its paired §1.1 mutation test (measured green, `MUTATION PAIR VALID`), its §11.4.18 guide, and its row in `config/constitution_rules_sweep.tsv`: `CM-ITEM-TYPE-TRACKING` (§11.4.16, was OWED-GATE-192 → `scripts/gates/cm_item_type_tracking.sh`), `CM-CLOSURE-VOCAB-TYPE-AWARE` (§11.4.33, was OWED-GATE-012 → `scripts/gates/cm_closure_vocab_type_aware.sh`), `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` (§11.4.56, was OWED-GATE-192 → `scripts/gates/cm_status_summary_exists_for_every_status.sh`) and `CM-ITEM-REOPENED-DETAILS` (§11.4.34, was OWED-GATE-192 → `scripts/gates/cm_item_reopened_details.sh`). All four delegate tracker item-block parsing to ONE extractor, `scripts/gates/lib/issues_item_blocks.py` (§11.4.227 — no second parser). The §11.4.33 blocker recorded below ("the Issues/Fixed tracker DATA is consumer-owned and absent from this project-agnostic repo") turned out NOT to bite: the extractor takes the tracker path as consumer DATA with the corpus's own default, so the gates run here AND in a consumer tree.

## Why this document exists

§11.4.227(A) requires every `CM-*` gate named in the governance corpus to be **either**
implemented in an executable gate site **or** covered by a **registered deferral pointing at a
tracked item**. Silent gate debt is forbidden, and so is deleting a name to lower the count.

**64 of this document's then-76 `OWED-GATE-NNN` entries are still genuinely owed**
*(figure predates Section D, which registered 15 further ids on 2026-08-26 — re-derive per the
instruction below rather than adding to this number)* — confirmed
2026-08-20T15:32:40Z by diffing every `OWED-GATE-NNN` entry's backtick-quoted gate name (Sections A
+ C, numeric ids only — the non-numeric `OWED-GATE-ADV-F*` findings in Section B.1 are review
findings, not gates, and are excluded) against the first column of
`scripts/gates/gate_ledger_deferrals.tsv` (72 rows total; a control-needle overlap check confirmed
the diff instrument is not blind, §11.4.201(7)(b)). The remaining 12 entries already resolve to a
landed gate-site file under `constitution/scripts/gates/` — they are IMPLEMENTED, not yet pruned
from this list, and their discharge is a *different* stream's call, backed by a passing §1.1
mutation test (§11.4.227(A) Acceptance Criterion 5). **This count is a live snapshot, not a fixed
figure** — the TSV is under active concurrent implementation and the number moves; re-derive it
by re-running the same diff rather than trusting this sentence after the fact. *(Historical note:
an earlier draft of this sentence read "66" — no interpretation checked against evidence at the
time this note was written [Section A entry count, this document's total `OWED-GATE-NNN` count,
the TSV's row count, or the ledger's own live `unimplemented=` figure per §11.4.227(A), which reads
420 and matches the checked-in `gate_ledger_baseline.txt`] equalled 66 under any of those readings,
so the figure has been replaced with the one above rather than guessed at, §11.4.6.)* Each
still-owed gate needs a genuine per-domain harness (a build-reproducibility comparison, a SLSA
attestation verifier, a contract broker, a diagram-accuracy oracle, …). **Implementing them as
stubs that cannot FAIL would be the exact §11.4 bluff this corpus forbids** — a gate that cannot
refuse is decoration, and per §11.4.115(F) a guard never observed FAILing on a genuinely-broken
artifact is unvalidated instrumentation that mints nothing. So they are registered as **owed
debt**, visibly counted and monotone-decreasing, rather than faked green.

**Honest boundary (§11.4.6):** registering a deferral proves the debt is *tracked*, not that the
gate *works*. Each item is discharged only when its executable site lands with a paired §1.1
mutation observed to make it FAIL.

## Acceptance criteria (apply to every `OWED-GATE-*` item)

An item is discharged when **all** hold:

1. An executable gate site exists under `scripts/` carrying the gate's literal name structurally
   (§11.4.201(7)(a) — a prose carrier never counts).
2. A paired §1.1 mutation exists and was **observed** to make the gate FAIL before the gate is
   trusted (§11.4.115(F) observation-before-trust).
3. Golden-good **and** golden-bad fixtures are wired, plus a negative control where a
   false-positive refusal is possible (§11.4.107(10), §11.4.201(1)).
4. Any absence the gate reports is control-needle-proven (§11.4.201(7)(b)).
5. The gate's row moves out of `gate_ledger_deferrals.tsv`, and the ledger baseline in
   `scripts/gates/gate_ledger_baseline.txt` ratchets **down**, never up (§11.4.227(A)).

## A. Owed gate implementations


### §11.4.27

- **OWED-GATE-053** — `CM-TEST-TYPE-BREADTH-SEVEN-CANONICAL`
  - **Must assert:** asserts a consuming project's suite covers all seven canonical test types where applicable with honest SKIP-with-reason where not
  - **Blocked on:** needs the canonical type list and per-type detector as consumer DATA

### §11.4.33

- **OWED-GATE-012** — `CM-CLOSURE-VOCAB-TYPE-AWARE` — **LANDED 2026-12-06, row removed from `gate_ledger_deferrals.tsv`**
  - **Landed as:** `scripts/gates/cm_closure_vocab_type_aware.sh` + `..._mutation_test.sh` + `docs/scripts/cm_closure_vocab_type_aware.md`; registered in `config/constitution_rules_sweep.tsv`.
  - **Must assert:** asserts every closed item Status matches its Type - Bug to Fixed, Feature to Implemented, Task to Completed
  - **Blocked on:** nothing — the tracker path is consumer DATA with the corpus default (the earlier "tracker DATA is absent from this repository" blocker did not apply).

### §11.4.148

- **OWED-GATE-071** — `CM-ITEM-SLICED-SMALL-AND-TESTABLE`
  - **Must assert:** asserts every item carries acceptance criteria whose satisfaction is decidable from that item's own evidence and is a vertical slice - a thin end-to-end capability a user can observe; a horizontal-layer item, or one whose criteria depend on a sibling item landing, FAILs naming the item
  - **Blocked on:** the workable-items tracker DATA is consumer-owned and absent from this project-agnostic repo, the same blocker class as OWED-GATE-012
  - **Paired 1.1 mutation:** re-shape one item into a horizontal layer whose criteria cannot be met alone and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a legitimately-dependent item that is nonetheless independently testable once its dependency is met MUST NOT fire it

### §11.4.169

- **OWED-GATE-075** — `CM-SUITE-SHAPE-DECLARED-AND-PUSHED-DOWN`
  - **Must assert:** asserts the project declares its chosen suite shape together with the risk-location justification that selected it, and that a high-level test failing with no lower-level counterpart opens a tracked 11.4.197 item to add the lower-level test
  - **Blocked on:** needs a consumer suite-shape declaration plus a test-level classifier able to tell high-level from low-level tests, neither adopted
  - **Paired 1.1 mutation:** remove the shape declaration, or record a high-level-only failure with no tracked lower-level follow-up, and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a declared trophy shape on a genuinely I/O-heavy system MUST NOT fire it merely for having few unit tests

### §11.4.233

- **OWED-GATE-069** — `CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED`
  - **Must assert:** asserts the preflight resolves every submodule pointer, verifies it matches the intended ref, fails closed on a missing checkout, and for the truly load-bearing components asserts a runtime signature on the flashed or deployed artifact - closing all three mess classes stale, absent-uninitialised and unfetchable
  - **Blocked on:** separating the unfetchable class from the merely-absent class requires probing configured remotes, and the hermetic pre-build gate run has no guaranteed network reach
  - **Paired 1.1 mutation:** de-initialise one submodule and the gate MUST FAIL; point one gitlink at a commit no configured remote serves and it MUST FAIL; golden-FALSE - a fully-initialised tree at its intended refs MUST NOT fire it

### §11.4.234

- **OWED-GATE-013** — `CM-COMMIT-PUSH-ALWAYS-UNBLOCKED`
  - **Must assert:** asserts a failing validation yields a clear per-check report and a documented remediation path, never an opaque hung or rejected push
  - **Blocked on:** the consumer binds its own commit/push script path as DATA per 11.4.35
- **OWED-GATE-019** — `CM-DEDICATED-HOOK-VALIDATION-SCRIPT`
  - **Must assert:** asserts hook validations run as an explicit named stage of a dedicated idempotent commit/push script
  - **Blocked on:** the consumer binds the script path as DATA per 11.4.35
- **OWED-GATE-029** — `CM-HOOKS-NEVER-BLOCK-PUSH`
  - **Must assert:** asserts core.hooksPath does not gate routine commit/push while the hook file itself stays preserved and unmodified
  - **Blocked on:** the consumer binds its repo and hook paths as DATA
- **OWED-GATE-038** — `CM-NO-GATE-LOST-ON-HOOK-DISCONNECT`
  - **Must assert:** asserts every check a disconnected hook performed still executes at a named script stage or release gate
  - **Blocked on:** needs the consumer-owned stage list and deferral registry

### §11.4.236

- **OWED-GATE-045** — `CM-QA-DEPLOY-READINESS-GATE`
  - **Must assert:** asserts no manual-QA hand-off occurs without a machine-written PASS verdict whose artifact fingerprint equals the candidate
  - **Blocked on:** requires a verdict store keyed on artifact fingerprint

### §11.4.237

- **OWED-GATE-054** — `CM-TRANSLATION-CONTEXT-SPIRIT-REVIEW`
  - **Must assert:** asserts each localized artifact carries an independent review verdict with per-dimension rationale across the six dimensions
  - **Blocked on:** requires a translation-review verdict store and a reviewer substrate

### §11.4.238

- **OWED-GATE-036** — `CM-MANUAL-QA-FINDS-NOTHING-NEW`
  - **Must assert:** asserts a manual QA pass discovered zero previously-unknown defects
  - **Blocked on:** requires a discovery-channel ledger recording each defect's origin channel
- **OWED-GATE-046** — `CM-QA-IS-THE-DISCOVERER`
  - **Must assert:** asserts every out-of-band discovery triggers a coverage-escape audit and registers a new automated check that would have caught it
  - **Blocked on:** requires the discovery-channel ledger

### §11.4.239

- **OWED-GATE-015** — `CM-CRITICAL-INVARIANT-FAILURE-PATH-DOD`
  - **Must assert:** asserts every change touching money, safety, availability or integrity carries explicit failure-path scenarios as passing tests mapped to verdict pairs
  - **Blocked on:** needs a consumer criticality classification and wiring into the 11.4.146(D3) status-custody chain

### §11.4.240

- **OWED-GATE-034** — `CM-LEAST-PRIVILEGE-CAPABILITY-NOT-INSTRUCTION`
  - **Must assert:** asserts producer-versus-gate separation is enforced by capability - filesystem scope, branch protection, store isolation - never by prompt or policy text
  - **Blocked on:** requires CI permission-model introspection
- **OWED-GATE-041** — `CM-PRODUCER-NOT-VERIFIER-SCOPE-SPLIT`
  - **Must assert:** asserts producer, oracle, gate and verifier resolve to distinct actors with no collapse involving the producer
  - **Blocked on:** requires an actor-scope registry

### §11.4.241

- **OWED-GATE-032** — `CM-ILLEGAL-STATE-LADDER-PREFERENCE`
  - **Must assert:** asserts each load-bearing invariant lands at the strongest rung the toolchain supports - types over API-shape over lint over property-test over runtime-assert
  - **Blocked on:** needs per-language toolchain capability detection and a rung classifier

### §11.4.242

- **OWED-GATE-005** — `CM-BISECTION-BEFORE-BLAME`
  - **Must assert:** asserts regression localisation used bisection from the last known-good tag with a monotone-observable precheck rather than blame-log walking
  - **Blocked on:** needs a per-investigation evidence record format, none adopted yet
- **OWED-GATE-068** — `CM-DELTA-DEBUG-MINIMAL-CASE`
  - **Must assert:** asserts an investigation of a non-monotone or non-commit-discriminated failure records the narrowed axis and its minimal failing case, and that this case is the 11.4.115 RED test's input; a fix designed against an un-narrowed failing input FAILs
  - **Blocked on:** needs the same per-investigation evidence record format still owed by OWED-GATE-005, none adopted yet
  - **Paired 1.1 mutation:** strip the minimal-case record so the fix is designed against the full unreduced input and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a genuine monotone commit-range regression localised by git bisect alone MUST NOT fire it

### §11.4.243

- **OWED-GATE-011** — `CM-CHARACTERIZATION-BEFORE-LEGACY-MODIFICATION`
  - **Must assert:** asserts behaviour-changing edits to legacy code are preceded by a landed green characterization baseline
  - **Blocked on:** needs a legacy-classification rule and a baseline-precedence record

### §11.4.244

- **OWED-GATE-009** — `CM-CAN-I-DEPLOY-GATE-WIRED`
  - **Must assert:** asserts deploy is blocked unless the provider-by-consumer compatibility matrix is all-green, with a missing contract treated as a first-class refusal
  - **Blocked on:** requires a contract broker holding deployed-version state
- **OWED-GATE-014** — `CM-CONTRACT-TESTS-BOTH-SIDES`
  - **Must assert:** asserts each changed cross-boundary carries consumer-published and provider-verified contract tests on both sides
  - **Blocked on:** requires a contract broker and a boundary inventory

### §11.4.245

- **OWED-GATE-040** — `CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT`
  - **Must assert:** asserts each test names its oracle strategy from the closed seven-member set and that the oracle is structurally independent of the code under test
  - **Blocked on:** requires an oracle-annotation convention and parser, none adopted

### §11.4.246

- **OWED-GATE-007** — `CM-BUILD-HERMETICITY`
  - **Must assert:** asserts no undeclared build inputs - every dependency version-pinned and lockfile-hashed, no unpinned network reach, no host-env leakage
  - **Blocked on:** requires a sandboxed no-network build harness that does not exist here
- **OWED-GATE-008** — `CM-BUILD-REPRODUCIBILITY`
  - **Must assert:** asserts two independent builds of identical source yield byte-identical artifacts or a diff-set fully accounted for by declared non-determinisms
  - **Blocked on:** requires building real artifacts twice on conformant hosts - this repo has no build pipeline
- **OWED-GATE-050** — `CM-SLSA-L2-PROVENANCE-VERIFIED`
  - **Must assert:** asserts signed SLSA Build Level 2 provenance - source URI, commit hash, builder identity, invocation, artifact hash - verifies against the artifact
  - **Blocked on:** requires a hosted tamper-resistant build platform emitting attestations
- **OWED-GATE-052** — `CM-SUPPLY-CHAIN-DEPS-PROVENANCE-ATTESTED`
  - **Must assert:** asserts dependencies are vendored hash-verified, provenance-attested at source, or mirrored through a hash-pinning registry
  - **Blocked on:** requires a dependency inventory and an attestation verifier

### §11.4.247

- **OWED-GATE-033** — `CM-LAYER-MOVE-COMPLETENESS-CHECK`
  - **Must assert:** asserts a boundary move leaves zero residual references across all seven layers or an explicit tracked compatibility window per residual
  - **Blocked on:** requires the consumer layer-taxonomy audit script and a layer inventory

### §11.4.248

- **OWED-GATE-025** — `CM-FLAKY-TEST-QUARANTINE-WIRED`
  - **Must assert:** asserts a test-history aggregator detects flakes, moves them to quarantine and opens a deadlined stabilisation item
  - **Blocked on:** requires multi-run test-history storage
- **OWED-GATE-044** — `CM-PROTECTED-REGRESSION-SPEC-GATE`
  - **Must assert:** asserts tests tagged PROTECTED-SPEC require the designated CODEOWNERS reviewer before merge
  - **Blocked on:** requires forge branch-protection and CODEOWNERS introspection

### §11.4.249

- **OWED-GATE-026** — `CM-FLIGHT-RECORDER-CAPTURED`
  - **Must assert:** asserts producer inputs, oracle verdict, gate decision and verifier audit are captured as a durable replayable artifact
  - **Blocked on:** requires an event-stream recorder
- **OWED-GATE-048** — `CM-ROLE-SEPARATION-DECLARED`
  - **Must assert:** asserts each load-bearing quality mechanism declares its four roles with no forbidden collapse
  - **Blocked on:** requires a role-declaration convention

### §11.4.250

- **OWED-GATE-028** — `CM-HEURISTIC-TOWER-TRIGGERS-PRIMITIVE-DEBUG`
  - **Must assert:** asserts a stack of two or more compensating heuristics triggers a primitive systematic-debug instead of adding layer N+1
  - **Blocked on:** needs a tower detector that distinguishes accreted mitigation from deliberate defense-in-depth

### §11.4.251

- **OWED-GATE-037** — `CM-NO-BYTE-IDENTICAL-FORK`
  - **Must assert:** asserts no two near-identical trees exist differing only by configuration values
  - **Blocked on:** requires a cross-tree similarity analyzer plus consumer-owned threshold DATA

### §11.4.252

- **OWED-GATE-017** — `CM-DANGEROUS-COMBINATION-FAIL-CLOSED`
  - **Must assert:** asserts every path combining two or more dangerous capabilities refuses on any unverifiable precondition and never fails open
  - **Blocked on:** needs a capability-taxonomy static analyzer, none exists

### §11.4.253

- **OWED-GATE-030** — `CM-IDEMPOTENCY-CHAOS-VERIFIED`
  - **Must assert:** asserts simultaneous-retry, mid-operation-crash and retry-after-apparent-success chaos cases all pass
  - **Blocked on:** requires a live database plus a fault-injection harness
- **OWED-GATE-031** — `CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD`
  - **Must assert:** asserts every retryable operation carries an idempotency key guarded by a database UNIQUE constraint rather than an application-level check-then-insert
  - **Blocked on:** requires schema introspection of a real database

### §11.4.254

- **OWED-GATE-006** — `CM-BOOT-TIME-INVARIANT-ASSERTED`
  - **Must assert:** asserts each service asserts env, config, dependency, credential, schema and host invariants at boot and exits non-zero rather than serving
  - **Blocked on:** this repo ships no services, so it needs a consumer service inventory as DATA
- **OWED-GATE-010** — `CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC`
  - **Must assert:** asserts the capability matrix declares boot invariants plus offered and required capabilities and stays fingerprint-fresh
  - **Blocked on:** needs a service inventory and an emitted-endpoint extractor

### §11.4.257

- **OWED-GATE-024** — `CM-FAQ-FROM-REAL-QUESTIONS`
  - **Must assert:** asserts a FAQ exists per component, derived from real operator, QA and end-user questions rather than invented
  - **Blocked on:** needs a component inventory and a captured question corpus
- **OWED-GATE-027** — `CM-GUIDE-PER-USER-WORKFLOW`
  - **Must assert:** asserts a task-oriented guide exists for every user-facing workflow
  - **Blocked on:** needs a workflow inventory as consumer DATA
- **OWED-GATE-055** — `CM-USER-MANUAL-PER-COMPONENT`
  - **Must assert:** asserts a complete user manual exists per component, service and product
  - **Blocked on:** needs a component inventory as consumer DATA

### §11.4.258

- **OWED-GATE-001** — `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE`
  - **Must assert:** asserts a system-architecture diagram exists in an open diffable format, renders non-blank, and matches the live deployed topology
  - **Blocked on:** needs a diagram renderer plus a topology-extraction oracle able to prove diagram-vs-reality accuracy - neither exists in-repo
- **OWED-GATE-018** — `CM-DATAFLOW-DIAGRAM-PER-SERVICE`
  - **Must assert:** asserts a data-flow diagram per service, accurate against real data movement and embedded at its point of use
  - **Blocked on:** same renderer and accuracy-oracle gap as the architecture diagram gate
- **OWED-GATE-020** — `CM-DIAGRAM-EMBEDDED-NOT-ORPHAN`
  - **Must assert:** asserts every diagram is referenced from a README-reachable document rather than living in an orphan gallery
  - **Blocked on:** depends on the diagram inventory the other 11.4.258 gates establish
- **OWED-GATE-049** — `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW`
  - **Must assert:** asserts a sequence diagram per critical user workflow and per critical cross-component protocol
  - **Blocked on:** needs a workflow inventory and a renderer
- **OWED-GATE-051** — `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY`
  - **Must assert:** asserts a state-machine diagram per stateful entity matching that entity's real transitions
  - **Blocked on:** needs an entity inventory and a transition extractor

### §11.4.259

- **OWED-GATE-002** — `CM-BADGE-CLOSED-COLOR-VOCABULARY`
  - **Must assert:** asserts every README badge colour is drawn from the closed set green/amber/red/gray with every gray carrying an explicit reason
  - **Blocked on:** needs a badge-row parser and a consumer-owned badge set defined as DATA per 11.4.35
- **OWED-GATE-003** — `CM-BADGE-MACHINE-DERIVED-SOURCE`
  - **Must assert:** asserts each badge value traces to a machine-derived provenance source and is never hand-typed
  - **Blocked on:** requires a per-badge provenance computer wired to build, test, coverage and security sources that do not yet exist
- **OWED-GATE-004** — `CM-BADGE-SELF-VALIDATED`
  - **Must assert:** asserts the badge computer passes golden-good, golden-bad and negative-control fixtures per 11.4.107(10)
  - **Blocked on:** depends on the badge computer landing first
- **OWED-GATE-042** — `CM-PRODUCTION-READINESS-GAUGE`
  - **Must assert:** asserts the composite readiness gauge reads green only when every invariant and every blocker is clear
  - **Blocked on:** depends on the readiness tracker and the badge computer
- **OWED-GATE-047** — `CM-README-BADGE-ROW-AT-TOP`
  - **Must assert:** asserts the badge row sits directly below the H1 and above the introduction
  - **Blocked on:** the consumer badge set is undefined and a README structural parser is needed

### §11.4.260

- **OWED-GATE-066** — `CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES` — **LANDED 2026-12-08**
  - **Landed as:** `scripts/gates/cm_correlation_id_threaded_across_boundaries.sh` (+ paired mutation test), registered in `config/constitution_rules_sweep.tsv`; the deferral row was removed from `scripts/gates/gate_ledger_deferrals.tsv` ONCE the gate file was TRACKED (measured: `IMPLEMENTED`).
  - **Decided condition:** for every surface in the consumer-declared inventory, a correlation-id FIELD is declared and every declared async hop carries it. A hop declaring `survives=no` FAILs — declaring the defect is not fixing it. `na` is legal only for a surface with no async hop.
  - **Deliberately NOT asserted (declared gap):** that the declaration matches the running system. The inventory is consumer DATA (`config/observability_signals.tsv`); an undeclared surface, or a queue that drops the id in practise while the inventory says `yes`, is a §11.4.226 evidence-class matter.
  - **Measured 2026-12-08:** exit 3 SKIP on this repository (no inventory declared — honest absence, never a PASS); exit 0 with a valid inventory on a scratch root, exit 1 for `survives=no` and for a blank id field; mutation suite `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID` (both SKIP paths proven load-bearing by GM2/GM5).
  - **Must assert:** asserts a declared request or trace id is emitted by every signal and survives every async hop - queue, worker and scheduled sweep; a hop that drops it FAILs
  - **Blocked on:** this repo ships no running services emitting signals across async hops, so it needs a consumer service and signal inventory as DATA
  - **Paired 1.1 mutation:** drop the correlation id at the queue boundary and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a surface with genuinely no async hop and no crash-reporting channel, honestly 11.4.3 SKIP-with-reason, MUST NOT fire it
- **OWED-GATE-067** — `CM-CRASH-FREE-RELEASE-GATE` — **IMPLEMENTED 2026-12-08, AWAITING COMMIT**
  - **Implemented as:** `scripts/gates/cm_crash_free_release_gate.sh` (+ paired mutation test), guide `docs/scripts/cm_crash_free_release_gate.md`, registered in `config/constitution_rules_sweep.tsv`.
  - **NOT yet a deferral removal, and the reason is MEASURED:** the gate file is still UNTRACKED in the index, and `gate_ledger.sh` counts only TRACKED `*.sh` as an implementation site (a fresh clone would not have it). Measured 2026-12-08: with no deferral row the ledger reports `CM-CRASH-FREE-RELEASE-GATE UNIMPLEMENTED`; the name is therefore registered as DEFERRED against this item until the file is committed.
  - **Decided condition:** the declared gate must be COMPLETE and UNSOFTENED — `new_signature_blocks=yes` is unconditional (a new signature after a deploy blocks at ANY volume), `threshold_pct` must be numeric, and `calibration_record` must cite the local calibration, because §11.4.260(B)(2) forbids a constitutional numeric.
  - **Deliberately NOT asserted (declared gap):** reads no crash data, computes no crash-free percentage, and does not verify the calibration's fitness for the product.
  - **Measured 2026-12-08:** exit 3 SKIP here (no config declared); exit 0 valid, exit 1 for `new_signature_blocks=no`, exit 1 for a missing calibration record, exit 1 for a non-numeric threshold; mutation suite `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID`.
  - **Must assert:** asserts a crash-free users or sessions gate exists with a declared, locally-calibrated threshold, and that a crash signature new at the release boundary blocks regardless of volume
  - **Blocked on:** requires a crash-reporting backend and a calibrated per-project threshold, neither available in this project-agnostic repo; the anchor mandates that the gate exists and that its threshold is declared locally, never a constitutional numeric value
  - **Paired 1.1 mutation:** admit a release carrying a new crash signature at low volume and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a surface with no crash-reporting channel, honestly 11.4.3 SKIP-with-reason, MUST NOT fire it
- **OWED-GATE-016** — `CM-CUTTING-EDGE-POSTURE-ALWAYS-ON` — **LANDED 2026-12-08**
  - **Landed as:** `scripts/gates/cm_cutting_edge_posture_always_on.sh` (+ paired mutation test), registered in `config/constitution_rules_sweep.tsv`; the deferral row was removed from `scripts/gates/gate_ledger_deferrals.tsv` ONCE the gate file was TRACKED (measured: `gate_ledger.sh generate` reports it `IMPLEMENTED`).
  - **Blocker expired, measured:** the original blocker was "depends on the production-readiness tracker landing first". `CM-PRODUCTION-READINESS-TRACKER-PRESENT` landed, so the blocker no longer holds.
  - **Decided condition:** every declared component has EVALUATED all ten closed invariants — C2 requires the matrix header to declare all ten tokens; C3/C4 require a legal symbol `{G,A,R,N/A,UNK}` in every invariant column of every component row. A BLANK cell is an unexamined invariant and FAILs. Zero declared components ⇒ SKIP (exit 3), never a PASS on absence.
  - **Deliberately NOT asserted (declared gap):** that any cell's claim is TRUE. A `G` citing evidence that does not exist, or a stale cell, is §11.4.262 / §11.4.226 and is not caught here.
  - **Measured 2026-12-08:** gate exit 0 on this repository (21 component rows, ten legal invariants each); mutation suite `SUMMARY pass=11 fail=0`, `MUTATION PAIR VALID`, including one EQUIVALENT mutant recorded by measurement (disabling C1's absence test does not change the exit code because C2 independently rejects a tracker with no declaring header).
  - **Must assert:** asserts the ten production-readiness invariants are evaluated for every change
  - **Blocked on:** depends on the production-readiness tracker landing first
- **OWED-GATE-043** — `CM-PRODUCTION-READINESS-TRACKER-PRESENT` — **LANDED 2026-12-06**
  - **Landed as:** `scripts/gates/cm_production_readiness_tracker_present.sh` (+ paired mutation test), registered in `config/constitution_rules_sweep.tsv`; the deferral row is removed from `scripts/gates/gate_ledger_deferrals.tsv`.
  - **Must assert:** the per-component × invariant × evidence readiness tracker exists and is fresh — landed checks: present at its declared path, tracked in the index, §11.4.44 header, the CLOSED ten-invariant legend, and at least one MULTI-COLUMN matrix row.
  - **Deliberately NOT asserted (declared gap):** the "is fresh" / "no green cell without evidence" half — that is a per-cell claim check (§11.4.262 / §11.4.226) and is not implemented; do not read this gate as covering it.
- **OWED-GATE-058** — `CM-ZERO-NASTY-SURPRISES-AUDIT`
  - **Must assert:** asserts no known-broken code ships, no gate is silenced and no test is disabled without a tracked follow-up
  - **Blocked on:** depends on the findings sweep and a tracker

### §11.4.261

- **OWED-GATE-021** — `CM-EVERY-FINDING-CLOSED-OR-TRACKED`
  - **Must assert:** asserts each audit-sweep finding is either closed with defect-layer evidence or carries a tracked item plus a regression guard
  - **Blocked on:** depends on the findings sweep and a tracker
- **OWED-GATE-056** — `CM-ZERO-FINDINGS-AUDIT-SWEEP`
  - **Must assert:** asserts the ten-class findings sweep runs and emits a machine-readable findings ledger
  - **Blocked on:** requires the sweep script plus per-class golden-good and golden-bad fixtures
- **OWED-GATE-057** — `CM-ZERO-FINDINGS-MONOTONE-RATCHET`
  - **Must assert:** asserts per-class and total findings counts never increase
  - **Blocked on:** depends on the sweep and an operator-owned brownfield baseline decision per 11.4.66

### §11.4.262

- **OWED-GATE-022** — `CM-EVIDENCE-ANALYZER-SELF-VALIDATED`
  - **Must assert:** asserts every evidence analyzer passes golden-good, golden-bad and negative-control fixtures
  - **Blocked on:** requires the analyzer fleet to exist before it can be validated
- **OWED-GATE-023** — `CM-EVIDENCE-LAYER-MATCH-108`
  - **Must assert:** asserts each 11.4.108 layer PASS cites evidence produced AT that layer, rejecting wrong-layer echo
  - **Blocked on:** requires a four-layer verdict store
- **OWED-GATE-035** — `CM-MACHINE-EVIDENCE-AT-EVERY-GATE`
  - **Must assert:** asserts every works, passes or verified claim cites machine-created evidence by path, sha256 and timestamp
  - **Blocked on:** requires a content-addressed evidence store
- **OWED-GATE-039** — `CM-NO-NARRATIVE-ONLY-PASS`
  - **Must assert:** asserts no PASS rests on prose, operator eyeballing or an absence-of-error observation
  - **Blocked on:** requires the evidence store to mechanically distinguish narrative from artifact

### §11.4.264

- **OWED-GATE-063** — `CM-BUILD-ONCE-PROMOTE-DIGEST`
  - **Must assert:** asserts the pipeline's build step is invoked at most once per release candidate and that every post-build environment stage references a pinned content-addressed digest and NOT a rebuild target; a stage that re-invokes the build FAILs
  - **Blocked on:** this project-agnostic repo ships no deployment pipeline, so the gate needs a consumer pipeline definition as DATA per 11.4.35
  - **Paired 1.1 mutation:** add a second per-environment build invocation and the gate MUST FAIL; replace a promoted digest reference with a mutable tag and it MUST FAIL; golden-FALSE per 11.4.201(1) - a single build followed by N digest-referencing promotion stages MUST NOT fire it
- **OWED-GATE-070** — `CM-DEPLOY-CONFIG-INJECTED-NOT-BAKED`
  - **Must assert:** asserts no environment-specific endpoint, secret or flag is materialised into the artifact at build time; a per-environment build argument that changes artifact bytes FAILs
  - **Blocked on:** proving byte-equality across two environment configurations requires a real build pipeline able to produce artifacts twice, which this repo does not have
  - **Paired 1.1 mutation:** bake an environment endpoint into the build and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a single build followed by N digest-referencing promotion stages MUST NOT fire it

### §11.4.265

- **OWED-GATE-064** — `CM-CANARY-ANALYSIS-INCLUDES-BUSINESS-METRIC`
  - **Must assert:** asserts the declared metric set contains at least one business or domain outcome metric and not exclusively infrastructure metrics; an infra-only analysis on a 11.4.239 critical-invariant surface FAILs
  - **Blocked on:** depends on the progressive-delivery strategy declaration landing first, since the metric set is a field of that declaration
  - **Paired 1.1 mutation:** strip every business metric from the analysis set leaving only error-rate and latency and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a genuinely non-routable artifact carrying an honest SKIP-with-reason MUST NOT fire it
- **OWED-GATE-073** — `CM-PROGRESSIVE-DELIVERY-STRATEGY-DECLARED`
  - **Must assert:** asserts a user-facing release either declares a bounded-blast-radius strategy with an automated analysis step, or carries an honest 11.4.3 SKIP-with-reason naming the absent traffic surface; an ungated full cutover with neither FAILs
  - **Blocked on:** needs a consumer release-strategy declaration format and a traffic-surface inventory, neither adopted
  - **Paired 1.1 mutation:** replace the automated abort with a manual approval step and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a genuinely non-routable artifact carrying an honest SKIP-with-reason MUST NOT fire it

### §11.4.266

- **OWED-GATE-065** — `CM-CLAIM-REALITY-LEDGER-COMPLETE`
  - **Must assert:** asserts every advertised capability on every declared advertised surface resolves to exactly one ledger row; an advertised capability with no row FAILs naming the capability and the surface it was advertised on
  - **Blocked on:** needs a consumer advertised-surface inventory plus a capability extractor, neither of which exists in-repo
  - **Paired 1.1 mutation:** add a README capability with no ledger row and the completeness gate MUST FAIL; golden-FALSE per 11.4.201(1) - a fully-populated ledger whose every row has a fresh candidate-fingerprinted PASS verdict MUST NOT fire it
- **OWED-GATE-072** — `CM-LEDGER-ROW-TYPED-FROM-CLOSED-VOCABULARY`
  - **Must assert:** asserts every ledger row carries a bluff type drawn from the seven-member closed set green-but-broken, coverage-theater, rubber-stamp-verified, stubbed-core, doc-vs-code-drift, config-present-but-unwired and byte-identical-fork; an ad-hoc type FAILs
  - **Blocked on:** depends on the claim-vs-reality ledger schema landing first, there is no ledger to type-check yet
  - **Paired 1.1 mutation:** retype a row to an invented type and the vocabulary gate MUST FAIL; golden-FALSE per 11.4.201(1) - a fully-populated ledger whose every row has a fresh candidate-fingerprinted PASS verdict MUST NOT fire it
- **OWED-GATE-076** — `CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`
  - **Must assert:** asserts a ledger row whose challenge is absent, never executed, or has no verdict for the release-candidate artifact fingerprint blocks the release exactly as a FAIL does
  - **Blocked on:** depends on the claim-vs-reality ledger of OWED-GATE-065 plus a verdict store keyed by candidate fingerprint
  - **Paired 1.1 mutation:** blank a row's challenge reference and the blocking gate MUST FAIL; golden-FALSE per 11.4.201(1) - a fully-populated ledger whose every row has a fresh candidate-fingerprinted PASS verdict MUST NOT fire it

### §11.4.267

- **OWED-GATE-062** — `CM-ATTEMPT-RECORD-SHARED-AND-CONSULTED`
  - **Must assert:** asserts every multi-attempt effort writes each attempt and its outcome to the declared shared record, and that the record is read before the next attempt is dispatched; a second attempt duplicating a recorded-failed approach with no recorded material difference FAILs
  - **Blocked on:** no shared attempt-record store is declared or adopted in-repo, and the consumer binds its store path as DATA per 11.4.35
  - **Paired 1.1 mutation:** strip the record-read step so the loop dispatches blind and the gate MUST FAIL; golden-FALSE per 11.4.201(1) - a loop that converges on attempt 2 with both attempts recorded and no bound exceeded MUST NOT fire it
- **OWED-GATE-074** — `CM-STALL-BOUNDED-AND-ESCALATED`
  - **Must assert:** asserts a declared retry bound exists and that a loop exceeding it without a recorded escalation to a terminal disposition FAILs
  - **Blocked on:** depends on the shared attempt record of OWED-GATE-062 landing, plus a declared per-effort-class retry bound that no consumer has supplied
  - **Paired 1.1 mutation:** remove the retry bound leaving an unbounded loop and the gate MUST FAIL; record an escalation with no terminal disposition and it MUST FAIL; golden-FALSE per 11.4.201(1) - a loop that converges on attempt 2 with both attempts recorded and no bound exceeded MUST NOT fire it

## B. Token-extraction artifacts — not real gate names

These eight tokens are **not** gates. They are artifacts of the ledger's per-line token
extractor. They are **deferred rather than removed** because `gate_ledger_removals.tsv` is only
consulted in `check` mode for names **absent** from the ledger — these tokens are still present
in the corpus, so a removal citation never fires for them (proven empirically, not assumed).
Per §11.4.227(A) a name is never deleted to lower the count; the fix is a **naming/wrap cleanup
in the corpus prose**, after which these tokens stop being extracted and the ratchet drops by 8.

**Acceptance criteria for every `OWED-NAMING-*` item:** the producing prose is rewritten so the
token is no longer emitted — range endpoints written with their full `-PROPAGATION` suffix, and
hyphen-wrapped names re-flowed so no line ends mid-name — verified by re-running
`gate_ledger.sh generate` and confirming the bare token no longer appears in the ledger.

### B.1 Prose-range artifacts (Constitution.md line 9)

The sentence *"Propagation gates CM-COVENANT-114-239 through CM-COVENANT-114-254 +
CM-COVENANT-114-257 through CM-COVENANT-114-262"* writes each range endpoint **without** the
`-PROPAGATION` suffix the group shares. The extractor stops at the space, emitting a bare token.
Each real gate (`CM-COVENANT-114-NNN-PROPAGATION`) is present in all five governance files.

- **OWED-NAMING-003** — `CM-COVENANT-114-239` → real gate `CM-COVENANT-114-239-PROPAGATION`
- **OWED-NAMING-004** — `CM-COVENANT-114-254` → real gate `CM-COVENANT-114-254-PROPAGATION`
- **OWED-NAMING-005** — `CM-COVENANT-114-257` → real gate `CM-COVENANT-114-257-PROPAGATION`
- **OWED-NAMING-006** — `CM-COVENANT-114-262` → real gate `CM-COVENANT-114-262-PROPAGATION`

### B.2 Hyphen line-wrap artifacts (mirror files)

A gate name hyphen-wrapped across a line break yields a prefix ending in `-`, which the
extractor's trailing-punctuation stripper (`sed -E 's/[-.,:;)]+$//'`) turns into a bare token.
**All four have zero standalone occurrences corpus-wide** (boundary-anchored check, control-needle
verified) — they exist only as wrapped prefixes.

- **OWED-NAMING-001** — `CM-AF-KINOPOISK-5-1-DUAL` → real gate `CM-AF-KINOPOISK-5-1-DUAL-COVERAGE` (wrap at `AGENTS.md:960`)
- **OWED-NAMING-002** — `CM-AF-UI-DRIVEN-VIDEO` → real gate `CM-AF-UI-DRIVEN-VIDEO-COVERAGE` (wrap at `AGENTS.md:927`)
- **OWED-NAMING-007** — `CM-OPERATOR-BLOCKED-SELF` → real gate `CM-OPERATOR-BLOCKED-SELF-RESOLUTION-AUDIT` (wrap at `AGENTS.md:306`)
- **OWED-NAMING-008** — `CM-OPERATOR-BLOCKED-SELF-RESOLUTION` → same real gate, wrapped at a different point (`CLAUDE.md:440`)

## Note on `CM-COVENANT-114-27-PROPAGATION`

Investigated and **refuted as an artifact**. `Constitution.md:2645` reads *"existing
`CM-COVENANT-114-27-PROPAGATION` stays unchanged (literal `11.4.27` unchanged, stays GREEN)"* —
a deliberate reference to the real propagation gate for anchor §11.4.27, which exists as a real
anchor heading. It is a genuine gate name, not a range truncation, and it falls in the
`*-PROPAGATION` scope rather than the mechanism-gate scope covered here.

---

## B. Landed-but-not-wired: the 29 engine-driven propagation gates

**Status (§11.4.6 honest, measured 2026-08-20):** 29 `cm_covenant_114_*_propagation.sh`
gates (§11.4.27, §11.4.234, §11.4.236–§11.4.262) are IMPLEMENTED as executable gate
sites driven by `scripts/gates/lib/covenant_propagation_engine.sh` plus a 29-row data
pack, each with a paired `*_mutation_test.sh`. Measured facts, not claims:

- `bash -n` / `sh -n`: 83/83 clean.
- §1.1 mutations: 29 × 8 fixtures → `29 entries, 29 exit-0`. Every defect class
  (MISSING / DUPLICATED / DIVERGENT-HEAD / DIVERGENT-BODY / FENCE-MISSING) FAILs;
  every clean fixture (POINTER-OK / CLEAN control / ANCHOR-BOUNDARY) PASSes.
- Ledger delta, proven on a control scratch tree:
  `BEFORE IMPLEMENTED=36 UNIMPL=449` → `AFTER IMPLEMENTED=65 UNIMPL=420`.
  The §11.4.227(A) ratchet moved from **violated** (`449>420 fails=1`) to
  **satisfied** (`420==420 fails=0`) *because of these files*.

**They are NOT yet wired.** No runner, hook, or pre-build stage invokes them.
Per §11.4.227(A) an anchor's done-state is its SEAM landing, not its TEXT landing;
per §11.4.201(8) the ledger's 420 is a metric on a PROXY, and it reaches its true
target only when these gates are implemented **and wired and un-holed**. The GREEN
ratchet must not be read as "§11.4.227(A) satisfied in substance."

### B.1 Findings from the independent adversarial verification (2026-08-20)

Report: `adversarial-review.md` (session scratch). Findings F1–F3 are **defects in the
shared engine**, a faithful port of the already-landed 230-template — they therefore
exist in `main` today via the 5 pre-existing standalone gates, independent of this
batch. These 29 widen the surface; they did not create the hole.

- **OWED-GATE-ADV-F1 (CRITICAL)** — pointer carve-out swallows real propagation loss.
  All four project-root consumer carriers are `is_pointer_carrier`-true yet restate
  anchors; deleting a whole anchor block from all four still exits 0
  (`4 POINTER-INHERITANCE-SKIP, 0 MISSING`). The entire consumer layer can lose any
  anchor with all gates green.
- **OWED-GATE-ADV-F2 (CRITICAL)** — one-line permanent exemption. Adding an
  `## INHERITED FROM …` line to a carrier and deleting its block → exit 0. Any carrier
  can be silently removed from the lockstep set by one documentation-looking line.
- **OWED-GATE-ADV-F3 (CRITICAL)** — lockstep hash truncatable by the corpus's own
  convention. A compact `- §11.4.N — …` citation inside a block collapses the hashed
  region to the heading; 17 of 18 body lines replaced with filler in one carrier → exit 0.
- **OWED-GATE-ADV-F4 (HIGH)** — 29/29 red on the clean tree (55 MISSING each, of which
  18 are vendored third-party trees the prune list does not exclude) → a §11.4.201(1)
  FAIL-bluff surface and §11.4.248 flake-decay risk. §11.4.255/§11.4.256 red is a
  **real** defect: the canonical constitution mirrors lack the re-minted blocks.
- **OWED-GATE-ADV-F5 (HIGH)** — verdict is a function of cwd; nothing pins the root.
  From the repo root the scan reaches outside the repository.
- **OWED-GATE-ADV-F6 (HIGH)** — three false-positive refusals of legitimate corpora
  (sanctioned cross-layer compact summary; §11.4.141 compact index bullet read as
  DUPLICATED; unrelated EOF appendix marking the last anchor DIVERGENT).
- **OWED-GATE-ADV-F7 (MEDIUM)** — 29 names, zero enforcement (the wiring gap above).
- **OWED-GATE-ADV-F8 (LOW)** — a real `### … (§11.4.27, …)` heading the regex misses;
  DIVERGENT lines print ambiguous basenames.

**Acceptance for F1–F6:** each fix is a change to the SHARED engine and therefore
alters the 5 already-landed gates' behaviour — a §11.4.120 reconciliation, with the
golden-FALSE fixture set extended per §11.4.201(1) so the corrected engine still does
not refuse a legitimately-compliant corpus. Not attempted in this batch: the operator's
implementation lock is in force, and engine surgery under a lock is exactly the
unreviewed-change class §11.4.142 forbids.

**Acceptance for F7:** wire the suite into a runner/pre-build stage, at which point the
420 ledger figure stops being a proxy and starts being enforcement.

---

## C. Merge-introduced deferrals (§11.4.263, arrived 2026-08-20 via upstream 502586c)

Upstream commit `502586c` ("anchor(§11.4.263): process-group signal-safety mandate")
named three CM-* gates with neither an implementation nor a registered deferral. The
§11.4.227(A) ratchet caught it correctly on the post-merge re-run — `unimplemented=423
baseline=420 fails=1` — which is the mechanism working, not a false positive.

Remediation taken: register the three against tracked items (the sanctioned §11.4.227(A)
path). The baseline was NOT raised: raising it is the ratchet-gaming channel the anchor
explicitly closes, and these gates remain OWED, not satisfied. Post-registration the
canonical wrapper returns `unimplemented=420 baseline=420 fails=0`.

- **OWED-GATE-059** — `CM-COVENANT-114-263-PROPAGATION`. Asserts the §11.4.263 anchor
  block-start is present exactly once per governance file and lockstep-identical across
  the mirror set. **Blocked on:** the shared propagation engine carries
  OWED-GATE-ADV-F1..F3 (Section B); landing a 30th gate on a holed engine widens the
  surface again. Reconcile the engine first per §11.4.120, then land this gate.
- **OWED-GATE-060** — `CM-KILLPG-PGID-GUARD`. Asserts every `killpg` / `kill(-pid)` call
  site in production code carries the `pid > 1 && pgid > 1` guard. **Blocked on:** needs a
  per-language call-site scanner plus its paired §1.1 mutation (remove the guard → the
  regression test must FAIL, per §11.4.115 observation-before-trust).
- **OWED-GATE-061** — `CM-TEST-MOCK-PID-EXPLICIT-INT`. Asserts every subprocess mock in
  test code sets `mock.pid` explicitly as `int` with `killpg` patched. **Blocked on:**
  needs a test-corpus scanner plus its paired §1.1 mutation (unset `mock.pid` → the
  assertion must catch the `pgid <= 1` attempt).

Honest boundary (§11.4.6): a DEFERRED gate is owed work that is tracked and visible — it
is NOT a gate that runs. §11.4.263's signal-safety mandate is therefore **unenforced
mechanically** in this repository today; only its anchor text binds.

---

## D. Deferrals registered 2026-08-26 — the 15 `OWED-GATE-*` ids that pointed at no tracked item

These 15 ids appeared in the first column's partner field of
`scripts/gates/gate_ledger_deferrals.tsv` with **no corresponding entry in this document** —
a DANGLING pointer: the TSV header states every row "is registered as owed debt against a
tracked item in docs/owed_gate_implementations.md", and for these fifteen that item did not
exist. `gate_ledger.sh` never caught it because the ledger checks only that a deferral ROW
exists for the gate name, never that the row's id RESOLVES — an honest instrument gap, not a
miscount. Registering them here is the sanctioned §11.4.227(A) path (never renumbering, per
§11.4.54 id stability, and never deleting a row, per §11.4.227(A)).

**Measurement (§11.4.201(7)(b)):** the dangling set was derived by diffing every
`OWED-GATE-NNN` id in the TSV's field 2 against every such id in this document; the diff
instrument was control-needle-proven (a KNOWN-tracked id already registered in Section A
returned 1 hit in this document by the same `/usr/bin/grep` invocation, and an id whose
three-digit suffix appears nowhere returned 0). Ids in the **080-083 suffix range** were
checked and exist NOWHERE in the tree (same instrument, control-needle-proven against the
suffix-084 id registered below), so no entry is minted for them — inventing an id for a row that does not exist would be the §11.4.6 guess this
registry forbids.

**Honest boundary (§11.4.6):** registering a deferral proves the debt is *tracked*, not that
the gate *works*. Every entry below is still OWED; the §11.4.227(A) acceptance criteria at the
top of this document apply unchanged. The baseline in `gate_ledger_baseline.txt` was NOT
raised — these rows were already DEFERRED in the ledger's eyes; only their tracked item was
missing.

### §11.4.176

- **OWED-GATE-077** — `CM-LOGICAL-GROUP-COHESION`
  - **Must assert:** asserts every workable item in a logic group resolves to that group's single canonical (track, branch) destination per §11.4.176(A)/§11.4.191
  - **Blocked on:** needs the group→destination registry join wired as a checkable seam. Named ONLY in a prose comment at cm_covenant_114_176_propagation.sh:20; zero executable sites.
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-078** — `CM-NO-CROSS-TRACK-SCOPE-OVERLAP`
  - **Must assert:** asserts two concurrently-claimed work units never share a file-scope path per §11.4.176(A) disjoint-scope + §11.4.58 L3
  - **Blocked on:** needs a live cross-track claim registry to diff scopes against — the per-repo claim registries are empty. Named ONLY in a prose comment at cm_covenant_114_176_propagation.sh:20; zero executable sites.
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-079** — `CM-WORK-DIVISION-EXCLUSIVE-CLAIM`
  - **Must assert:** asserts the §11.4.176(A) exactly-once claim registry admits one and only one claimant per workable item, refusing a second claim
  - **Blocked on:** needs a shared cross-track claim store — not adopted in-repo. Named ONLY in a prose comment at cm_covenant_114_176_propagation.sh:19; zero executable sites.
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.269

- **OWED-GATE-084** — `CM-CRITIC-CONSENSUS-ADVISORY-ONLY`
  - **Must assert:** asserts a claim supported only by an ungoverned critic/consensus/confidence signal is refused, the accept/refuse outcome is identical whether the ungoverned critic step ran or was skipped, every stored critic output carries role advisory and enters no evidence chain, and a mandatory 11.4.125/.134/.142/.165/.209/.237/.256 review verdict is never downgraded to advisory
  - **Blocked on:** no critic/consensus mechanism and no advisory store are wired in-repo, and the consumer binds both as DATA per 11.4.35
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.270

- **OWED-GATE-085** — `CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER`
  - **Must assert:** asserts every claimed dependency has a register row carrying a closed-set {VERIFIED,AMBIGUOUS,UNVERIFIED} verdict plus an evidence field, a name collision resolves AMBIGUOUS never VERIFIED, adoption on an UNVERIFIED/AMBIGUOUS row is refused, and adoption neither precedes its wiring-sweep result nor targets an already-covered capability
  - **Blocked on:** no dependency-existence register exists in-repo, and the consumer supplies the register location plus its recorded uncovered-gap set as DATA per 11.4.35
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.238

- **OWED-GATE-086** — `CM-DISCOVERY-CHANNEL-RECORD-COMPLETE`
  - **Must assert:** asserts every recorded defect carries a closed-set discovery channel plus a should_have_been_caught_by seam-name or a justified none, verifier-seam-written and never producer-authored
  - **Blocked on:** the defect records carry no discovery-channel field today and no verifier-seam writer exists, so the gate has no field to read (11.4.238 EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-087** — `CM-ESCAPE-RATCHET-NO-DATA-POINT-HONEST`
  - **Must assert:** asserts a cycle whose escape count exceeds the recorded baseline refuses the release seam, a cycle with manual_qa_ran false contributes no data point and cannot lower the baseline, and none-tagged records are tallied separately
  - **Blocked on:** no escape-count baseline and no manual_qa_ran flag are recorded today, so the ratchet has no baseline to compare against (11.4.238 EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.268

- **OWED-GATE-088** — `CM-EVIDENCE-CHAIN-ANCHOR-CATCHES-RECOMPUTE-AND-TRUNCATION`
  - **Must assert:** asserts a periodic anchor record exists on the declared interval carrying head-digest plus entry-count plus an honest mechanism/policy strength, and that anchor cross-check detects a recomputed-forward deletion and a tail truncation that chain-alone verification passes cleanly on
  - **Blocked on:** no evidence chain and no anchor store exist in-repo, and the consumer binds the anchor location plus interval as DATA per 11.4.35
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-089** — `CM-EVIDENCE-CHAIN-DELETE-REORDER-DETECTED`
  - **Must assert:** asserts full forward chain-walk verification reports a deleted or reordered entry left internally inconsistent, recomputing every link rather than spot-checking one entry content
  - **Blocked on:** no evidence chain implementation exists in-repo, and 11.4.268 requires reusing an existing content-addressed store rather than standing up a rival one
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-090** — `CM-EVIDENCE-CHAIN-INCOMPLETE-VERIFICATION-REFUSES`
  - **Must assert:** asserts a chain truncated mid-verification or an anchor location unreachable at verification time yields UNVERIFIED refusal per 11.4.201 conservative-safe default, never a clean pass by default
  - **Blocked on:** depends on the chain and anchor stores landing first, since there is no verification path to make refuse
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.115

- **OWED-GATE-091** — `CM-EVIDENCE-RECORDER-RECONCILED`
  - **Must assert:** asserts every evidence-bearing claim citing a specific command output has a matching recorder entry for the exact command cited, refused at the same status-write seam 11.4.146(D3) already enforces
  - **Blocked on:** no command-execution recorder exists in-repo, so there is no entry set to reconcile citations against (11.4.115(H) EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-092** — `CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE`
  - **Must assert:** asserts every command-execution evidence entry carries start-timestamp, working directory, argument list as a genuine list never a shell-joined string, exit status and duration, refusing the write on a missing or unparseable field
  - **Blocked on:** no command-execution recorder with this schema exists in-repo (11.4.115(H) EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-093** — `CM-EVIDENCE-STREAM-DIGEST-PRE-TRUNCATION`
  - **Must assert:** asserts a truncated or redacted stream entry carries a full-stream digest, byte count and an outside-VCS reference all computed BEFORE truncation, with truncation recorded as a fact rather than silent
  - **Blocked on:** depends on the command-execution recorder landing first, since there is no stream-capture path to digest (11.4.115(H) EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.240

- **OWED-GATE-094** — `CM-INDEPENDENCE-TIER-HONESTLY-RECORDED`
  - **Must assert:** asserts every accepted verdict carries an independence_tier field within the closed {instance,model,capability} set, never capability at a Tier-C-triggered seam lacking a mechanically-verified host boundary, while a same-model independent verdict at an ordinary seam is accepted without a capability check
  - **Blocked on:** verdicts carry no independence_tier field today, and 11.4.240(F) records that capability tier is unestablishable on a single-uid host until an operator takes the host-boundary action (11.4.240(F) EXTENSION, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.271

- **OWED-GATE-095** — `CM-WAIVER-ROSTERED-EXPIRY-TRACKED` — **LANDED 2026-12-05 (CON-675)**
  - **Must assert (as originally recorded):** every active waiver resolves to a genuinely rostered non-producer authoriser identity, a future unelapsed expiry and a named stable-id tracked item, with any one of the three missing invalidating the waiver and reverting its gate to blocking
  - **Blocked on (now resolved):** the blocker recorded that no authoriser roster and no waiver store existed in-repo and that the consumer binds both as DATA per §11.4.35. That is still true of the DATA — and it is no longer a blocker, because the mechanism is now the ENGINE and the roster/register/store are the consumer's binding:
      - `scripts/lib/critical_blocker_gate.sh` — the classifier (`cbg_validate_waiver`) and CLI: rostered non-producer authoriser, unelapsed parseable expiry, named `<KEY>-NNN` tracked item, each refused separately with a closed reason code; control needles on every absent conclusion; exit 0/1/2/4.
      - `scripts/gates/cm_waiver_rostered_expiry_tracked.sh` — the gate (binding discovery, `--require-register` release-seam strictness, single `VERDICT:` line), wired into `scripts/post_update_hook.sh` STEP 5b against the consumer project root.
      - Paired §1.1 mutation: `scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh` — 16 arms, including every one-condition-missing refusal for its OWN reason and the §11.4.201(1) false-positive guard (a fully valid waiver MUST pass, so the gate cannot become a deadlock). The classifier's own 19-arm corpus runs inside it.
  - **Evidence:** `bash scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh` → META PASS, 16 arms; `bash scripts/lib/critical_blocker_gate.sh --selftest` → 19 arms, 0 failures. The row has left `gate_ledger_deferrals.tsv` and `gate_ledger.sh` classifies the token IMPLEMENTED; the baseline stayed at 0 because the ledger now counts the implementation rather than the deferral.

### §11.4.275 (registered 2026-09-28 — the 10 recommended gates the anchor's own landing left named-but-undeferred, discovered by CM-GATE-LEDGER-RATCHET going 403→412 with zero rows added to `gate_ledger_deferrals.tsv` for the new names)

- **OWED-GATE-096** — `CM-CODE-INDEX-AGENT-ACCESSIBLE`
  - **Must assert:** asserts every indexed space (structural CodeGraph + semantic Lumen + any future code index) answers an unforgeable challenge issued from a genuinely DISPATCHED subagent, per agent, and that an enabled-but-undeclared server (no resolvable definition where the agent/subagent runs) FAILs rather than reading as configured
  - **Blocked on:** no per-agent/per-subagent accessibility-challenge harness exists in-repo today (§11.4.275(A), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-097** — `CM-CODE-INDEX-COMPLETE-BEFORE-READY`
  - **Must assert:** asserts an index is called ready only when its pending backlog is zero, its state reports complete, its file count is within the consumer-declared tolerance of the accepted expected count, and its required schema indexes exist, with every count and every empty result control-needled per §11.4.273
  - **Blocked on:** no readiness-verdict harness reads the index's pending/state/count/schema fields today (§11.4.275(C), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
  - **RETIRED 2026-12-18 (triage group 6):** implemented as `scripts/gates/cm_code_index_complete_before_ready.sh` with its paired mutation test; deferral row removed from `scripts/gates/gate_ledger_deferrals.tsv`. Bound to the sweep since commit `1aabae51` (`config/constitution_rules_sweep.tsv`, census BOUND-DATA-DISPATCH).
- **OWED-GATE-098** — `CM-LUMEN-MODEL-PROVEN`
  - **Must assert:** asserts the semantic index's embedding model is provisioned rootless (§11.4.161) and proven by a real embed call returning the declared dimensionality — a model listing alone is refused as insufficient evidence
  - **Blocked on:** no embed-call proof harness exists in-repo today (§11.4.275(B), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-099** — `CM-LUMEN-SCOPED-FRESH`
  - **Must assert:** asserts the semantic index's scope is GENERATED from the same class source as the structural CodeGraph scope (§11.4.78(7)–(8), `scripts/lumen/gen_lumenignore.py`) so third-party and secret classes are excluded identically, and that health = files AND chunks non-zero + a known-symbol search hit + a negative control + freshness within the consumer-declared TTL
  - **Blocked on:** no scope-provenance-plus-health harness exists in-repo today (§11.4.275(B), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
  - **RETIRED 2026-12-18 (triage group 6):** implemented as `scripts/gates/cm_lumen_scoped_fresh.sh`; deferral row removed. KNOWN DEFECT, OWED - UNFILED: the gate PASSes only in the main checkout and FAILs in a fresh non-worktree clone, because `scripts/lumen/gen_lumenignore.py` lists the real children of the ancestors of the allowed roots, so the committed `.lumenignore` names host-only untracked dirs (`/.claude/`, `/.fc_worktrees/`, `/.pytest_cache/`, `/.remember/`, `/.ruff_cache/`, `/qa-results/`); a host-state-dependent false FAIL (§11.4.201(1)).
- **OWED-GATE-100** — `CM-CODE-INDEX-BENCH`
  - **Must assert:** asserts a fixed golden-answer query set is run N≥3 times against the index route AND a grep+read baseline with an identical canonical result hash (§11.4.50), token reduction computed ONLY over queries BOTH routes answered correctly, wrong answers reported separately BY QUERY ID and never averaged away, and thresholds sourced from consumer DATA never constitutional literals — the sanctioned `constitution/scripts/lumen/lumen_verify.sh` harness already exists and has been run live (see the §11.4.275 EXTENSION, 2026-09-25); only THIS recommended gate wiring it into the pre-build/pre-commit seam remains owed
  - **Blocked on:** the harness is landed (`constitution/scripts/lumen/lumen_verify.sh` + `constitution/scripts/lumen/tests/test_lumen_verify.sh`); the gate-code that WIRES its exit status into a pre-build/pre-commit CM-* check is the sole remaining piece (§11.4.275(D), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-101** — `CM-CODEGRAPH-SCOPE-PROOF`
  - **Must assert:** asserts the structural CodeGraph index's effective scope is enumerated through the runner's own discovery code and the resulting count is within tolerance of the accepted expected count, with zero third-party files, zero secret-class files, and at least one file per own-org root — every count control-needled per §11.4.273
  - **Blocked on:** no scope-enumeration-proof harness exists in-repo today (§11.4.78(7) cross-referenced by §11.4.275, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-102** — `CM-CODEGRAPH-UPGRADE-PROBE-GATED`
  - **Must assert:** asserts a CodeGraph runner upgrade is gated on a compatibility probe (loader config filename/keys, bulk-window hazard probe, runner-patch applicability) and refuses loudly, keeping the prior version, when the patched runner cannot be re-proven
  - **Blocked on:** no upgrade-compatibility-probe harness exists in-repo today (§11.4.80(4) cross-referenced by §11.4.275, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-103** — `CM-CODEGRAPH-WRITER-EXCLUSIVE`
  - **Must assert:** asserts every init/index/sync write goes through the single sanctioned writer entry, which refuses while any live process targets the same root (real cmdline per §11.4.196(D), regardless of lock age — never age-based lock deletion)
  - **Blocked on:** no single-writer-exclusivity proof harness exists in-repo today (§11.4.80(5) cross-referenced by §11.4.275(G), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-104** — `CM-CODEGRAPH-BULK-BY-BACKLOG`
  - **Must assert:** asserts a bulk re-index/re-sync classification is derived from PENDING backlog (unresolved-reference count, files still to parse), never from rows already stored — the exact launcher defect the §11.4.275 forensic anchor clause (5) captured (tens of millions of references bulk-run foreground and unsupervised because `sync` was classified by stored rows)
  - **Blocked on:** no backlog-classification proof harness exists in-repo today (§11.4.275 forensic anchor clause (5), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
  - **RETIRED 2026-12-18 (triage group 6):** implemented as `scripts/gates/cm_codegraph_bulk_by_backlog.sh` with its paired mutation test; deferral row removed.
- **OWED-GATE-105** — `CM-CODEGRAPH-STALL-WATCHDOG`
  - **Must assert:** asserts a long-running CodeGraph bulk operation emits a monotonic progress signal and a watchdog flags HUNG on no-advance past a declared no-progress budget — `kill -0`/process-alive is a necessary-not-sufficient pre-filter, never sufficient proof of progress (§11.4.201(6)–(7), §11.4.232(C))
  - **Blocked on:** no progress-heartbeat-plus-watchdog harness exists in-repo today (§11.4.232(C) cross-referenced by §11.4.275, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.235(D) (registered 2026-10-03 — added 2026-10-05, currency check: this row existed in `gate_ledger_deferrals.tsv` but was never documented here)

- **OWED-GATE-106** — `CM-REVIEW-FINDING-CLASS-RECORDED`
  - **Must assert:** asserts a batched-review verdict covering more than one slice/file records a per-slice verdict AND a per-finding `finding_layer` from the closed set `{source-defect|test-instrumentation|process-doc}`; FAILs if a slice is marked build-eligible while any `source-defect` finding in it has not reached GO, or if a `finding_layer` is lowered by the producer without a fresh review round; binds ADDITIVELY by computing whether the existing `source_review_go` marker (consumed by `cm_build_on_source_proven_not_test_side.sh`) may be written — never by modifying that gate's own tested logic
  - **Blocked on:** no per-finding `finding_layer` recording/consuming harness exists in-repo yet (§11.4.235(D), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.230(D) (registered 2026-10-04 — added 2026-10-05, currency check: these four rows existed in `gate_ledger_deferrals.tsv` but were never documented here)

- **OWED-GATE-107** — `CM-INCREMENT-DELIVERED-NOT-SPEC-WITHHELD`
  - **Must assert:** asserts every increment holding its own source-correctness GO (§11.4.235(A)/(D)) appears in a completed-and-handed-to-QA or in-flight QA build from its integration branch once the declared trigger has fired (coalescing per (D.3): an in-flight build covers prior increments, later ones roll into the next build; a build that fails or is refused at §11.4.236 covers nothing and does not satisfy this gate), and that NO increment lacking that GO appears in any QA build (the §11.4.201(1) dual guard)
  - **Blocked on:** no increment-to-QA-build membership harness exists in-repo (§11.4.230(D.1), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-108** — `CM-QA-BUILD-CADENCE-DECLARED`
  - **Must assert:** asserts a consumer QA-build trigger `{per-increment|periodic|whichever-first}` resolves (absent declaration ⇒ `per-increment`, never "no cadence") and that no integration branch (D.1) holds build-eligible content past a fired trigger uncovered by any completed-and-handed-to-QA or in-flight QA build (the same (D.3) coalescing rule as OWED-GATE-107)
  - **Blocked on:** no QA-build-cadence evaluation harness exists in-repo (§11.4.230(D.3), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-109** — `CM-RELEASE-TOGGLE-TRACKED-EXPIRY`
  - **Must assert:** asserts every release toggle hiding an incomplete increment carries a tracked §11.4.197 removal item and a consumer-declared expiry, and FAILs on a toggle past its expiry
  - **Blocked on:** no release-toggle inventory harness exists in-repo (§11.4.230(D.2), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-110** — `CM-QA-HANDOFF-TRACKER-IN-SYNC`
  - **Must assert:** asserts each QA hand-off record names the deliverable fingerprint and an item set that matches the deliverable contents (no done-marked item whose fix is absent; no shipped fix without an item)
  - **Blocked on:** no hand-off-record-vs-deliverable reconciliation harness exists in-repo (§11.4.230(D.5), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.276 (registered 2026-10-05 — landed the SAME session as this currency check, per the operator CRITICAL mandate on excessive review-round counts)

- **OWED-GATE-111** — `CM-REVIEW-ROUND-BUDGET`
  - **Must assert:** (contract amended 2026-10-30 by §11.4.276(G)) asserts every independently-reviewed work item has a round budget `R_max` of 5 (6 or 7 only with a recorded operator decision naming the item) and a round count derived from its own review record; FAILs if a round `R_max`+1 to `R_max`+`E_ext` runs with no declared `E_ext` > 0 (consumer DATA by recorded operator decision, default 0) or no recorded (G.3) extension trigger, if any later round or a second extension cycle runs with no recorded operator decision (§11.4.276(E)(3)/(G.4)), or if an item is closed without a GO or `GO-with-follow-ups` verdict
  - **Blocked on:** no review-round-counting harness exists in-repo yet (§11.4.276(A), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-112** — `CM-REVIEW-ROUND3-CONVERGENCE-ASSESSMENT`
  - **Must assert:** asserts every review round ≥ 3 carries a recorded convergence classification (new-class / same-class-as-earlier / regression-introduced-by-a-fix / wrong-layer-evidence) per finding; FAILs if a structural-round trigger per (E)(1) is followed by a non-structural point-fix round, or if an adversarial/security review proceeds with no pre-round-1 declared scope/threat boundary
  - **Blocked on:** no convergence-assessment recording/consuming harness exists in-repo yet (§11.4.276(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.
- **OWED-GATE-113** — `CM-FIX-GROUND-TRUTH-AND-CLASS-INVENTORY`
  - **Must assert:** asserts a fix touching a declared external-system surface (build tool / compiler / interpreter / shell semantics / kernel / runtime / third-party library / protocol) carries a recorded ground-truth probe (authoritative source + real-composition-path fixture + behavioural model) before its first fix attempt, and a class-shaped finding's "closed" claim cites a control-needled whole-scope inventory artifact per §11.4.201(7)(b); FAILs on either absence
  - **Blocked on:** no probe-record or class-inventory harness exists in-repo yet (§11.4.276(B)/(C), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down only then.

### §11.4.235(E) (registered 2026-10-09 — documented here 2026-10-12 as a currency fix; the TSV row predated this entry)

- **OWED-GATE-114** — `CM-GROUP-DEPLOY-FLASH-ALL-AND-LIVE-VERIFIED`
  - **Must assert:** see the TSV row (per-group flash of every available, eligible, leased target with §11.4.200 read-back, sanity and per-item live verdicts; DEFERRED for leased devices; zero-device run never PASS)
  - **Blocked on:** no deploy-record/enumeration reconciliation harness exists in-repo (§11.4.235(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL.

**Ratchet baseline policy (round 3 of §11.4.230(E), 2026-10-12; review finding N7).** `scripts/gates/gate_ledger_baseline.txt` was lowered from 402 to 394, the measured unimplemented count, in the same change that registered OWED-GATE-115..120 (the 8 points of headroom predated that change; §11.4.227(A) is monotone, so lowering is always allowed). Sub-case T6 of `scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh` runs the ratchet on the REAL corpus, deferrals and checked-in baseline, deletes one real deferral row, and requires `ratchet violated`. T6 therefore enforces ZERO HEADROOM: the checked-in baseline must equal the measured count. This is stricter than §11.4.227(A)'s monotone rule, on purpose: with any headroom, deleting a deferral row (silent gate debt) passes the ratchet. The consequence for every later change: whoever implements a gate, or retires a deferral row, MUST lower the baseline in the same commit, or T6 fails.

### §11.4.230(E) (registered 2026-10-12 — operator CRITICAL mandate: quick visible results, hardening tracked to production readiness)

- **OWED-GATE-115** — `CM-DELIVERY-HARDENING-STATUS-COMPUTED`
  - **Must assert:** every QA hand-off record carries a hardening status from the closed set {delivered-unhardened|delivered-hardened-awaiting-qa|production-ready} and a pending field from its closed set, both equal to the first-match transition-table value recomputed from the read-only open-hardening-ledger join (inputs: unresolvable input, open count, §11.4.185 confirmation, release-seam record, not-fingerprint-bound store); production-ready never without the release-seam record, the §11.4.185 confirmation, zero open entries and no not-fingerprint-bound input; the release seam never records a pass while entries are open or before the confirmation; unresolvable input resolved downward; a §11.4.185 confirmation counted only if its stream sequence number exceeds that of every ledger record for the fingerprint and a release-seam record only if its sequence number exceeds that of the latest confirmation (round 3: a reopen-then-re-close replay after the seam record MUST NOT reach production-ready without a new confirmation and seam record); pending computed from the inputs (never naming an act whose valid record exists); the status independent of record storage order; (round 4) the entry set is the ledger join over every declared owning store UNION every entry id named by any disposition record for the fingerprint, so an entry whose store row was deleted while its latest record is open MUST NOT reach production-ready; any unreadable declared owning store, required or not, is an unresolvable input; a record counts only for the one fingerprint it carries, never inherited; (round 5) the status reads only the FIELD TABLE fields (F1)-(F12): an entry id matched in more than one row, or in rows of different classes, is an unresolvable input and is never resolved by store declaration order or by a record, the status is unchanged when the owning stores are declared in another order, the inputs are the records carrying the fingerprint except the whole-stream sequence-number check of X, and only an entry's latest record can open it; (round 6) the gate's status function takes ONE typed input record whose field-by-field projection is byte-identical to the clause's FIELD TABLE, reads nothing that is not a field of it, and reads every field of it; a matched row with no `birth` write-log entry for the fingerprint, or a write-log entry whose mirror record is missing, is an unresolvable input; a status counting a `waived` entry carries the earliest such waiver expiry as its VALID-UNTIL and is recomputed at it; a sequence defect holds only the fingerprints of the records involved in it, and a quarantine without a recorded §11.4.66 decision quarantines nothing; (round 7) every field of that input record may be absent and each absence takes exactly the outcome its ABSENT cell names, proven field by field (a missing write-log fingerprint, required flag, store declaration list or log entry id is an unresolvable input; a decided repair with no positions quarantines nothing; a `disposition` record with no entry names no entry); a write-log mirror is accepted only when it is an in-scope record (a mirror of another fingerprint, or a quarantined one, is an unresolvable input); the closure test that binds the gate's status function resolves names per scope, admits only literal rule tables and `def status` at module level, refuses a rebound builtin, a default value or a closure over a non-parameter, and probes a fresh import with the clock, environment and builtins instrumented; and the §11.4.259 gauge never GREEN over an unhardened/stale/unknown newest deliverable
  - **Blocked on:** no hand-off-record status recomputation harness exists in-repo (§11.4.230(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV only when the gate is implemented.
- **OWED-GATE-116** — `CM-DELIVERY-STATUS-FRESH`
  - **Must assert:** every announced delivery status carries its fingerprint and ledger-snapshot time and was computed after the latest write to every matching record of every owning store (fingerprint-keyed stores: records for the fingerprint; scope-keyed stores: records for the contained items and code paths), and every owning store declares its keying class, a store that can supply neither carrying an explicit not-fingerprint-bound label; FAILs on a missing fingerprint/snapshot time, a fingerprint mismatch, a snapshot older than a matching write, an undeclared keying class, or (round 4) a scope-keyed write not mirrored to every already-delivered fingerprint whose hand-off record names a matching contained item or code path
  - **Blocked on:** no owning-store write-time index exists in-repo (§11.4.230(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV only when the gate is implemented.
- **OWED-GATE-117** — `CM-HARDENING-LEDGER-TRACKED`
  - **Must assert:** the open hardening ledger is a read-only join over the owning stores (never a hand-maintained store) over the closed entry classes L1..L8 of §11.4.230(E.3)(b), every entry carries a tracked §11.4.197 item id and a disposition from {open|closed|skipped|not-applicable|waived} that is inside its class's permitted-disposition row of §11.4.230(E.3)(b) (round 3: L7 and L6 never skipped or waived, L3/L4/L5 never skipped), every non-open disposition record carries writer role verifier-seam (producer≠verifier §11.4.240/§11.4.249), skipped reasons are only hardware_not_present or topology_unsupported, (round 4) every reason code is inside its disposition's closed permitted-code row (open: open-debt; closed: closing-evidence with an evidence reference; skipped: the two topology-absent codes; not-applicable: feature_disabled_by_config; waived: waiver with an evidence reference naming the waiver), every validity check uses the entry's class from its owning-store row and a record whose class label differs from it is invalid, (round 5) every absence-defined (L1, L2, L6, L7) and polish (L5) entry has its tracked-item row, created when the join first matches it and never removed, so a valid skipped or not-applicable record resolves it, (round 6) creating an entry's row and every hand-off are mirrored as `open` birth records so a later row deletion never drops the entry, (round 7) a scope-keyed row's scope and every contained path are compared in the (V3a) normalised form, segment by segment and case-sensitively, and the row joins a contained path it equals, is an ancestor of or is a descendant of, while a scope or contained path that does not normalise is an unresolvable input and never silently left out of the join, waived entries hold a valid §11.4.271 waiver, resolved-but-disclosed entries appear in every announcement's counts, and every contained item without a passing §11.4.235(E.3) live verdict on the fingerprint appears in it
  - **Blocked on:** no ledger-join implementation exists in-repo (§11.4.230(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV only when the gate is implemented.
- **OWED-GATE-118** — `CM-HARDENING-CONVERGENCE-MONOTONE`
  - **Must assert:** per-scope convergence records exist per cadence build; FAILs on open-count growth not explained by new increments, N consecutive no-new-increment deliverables without decrease and without a §11.4.267(D) escalation record, a bound scope with no declared N, open entries with zero live hardening streams while host headroom exists, or a §11.4.126 loop reported done while a delivered scope of the current release has open entries and no recorded external block (a scope at delivered-hardened-awaiting-qa pending only manual-qa or release-seam is a recorded external block that never idles the loop)
  - **Blocked on:** no convergence-record consumer exists in-repo (§11.4.230(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV only when the gate is implemented.
- **OWED-GATE-119** — `CM-QUICK-DELIVERY-EVIDENCE-UNWEAKENED`
  - **Must assert:** every quick hand-off carries the §11.4.236 candidate-fingerprinted verdict, a source GO recorded on the §11.4.209 substrate or its sanctioned recorded fallback, machine §11.4.235(E) per-item verdicts (never narrative), a status and ledger, and a first deliverable containing a source-GO'd increment exercising a user-visible behaviour
  - **Blocked on:** no hand-off evidence-completeness harness exists in-repo (§11.4.230(E), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV only when the gate is implemented.
- **OWED-GATE-120** — `CM-CANONICAL-MIRROR-BODY-LOCKSTEP`
  - **Must assert:** for every anchor whose mirrors carry the FULL block (not a compact or pointer form), the canonical `Constitution.md` block body, heading marker normalised, is byte-identical to every full-block mirror body; compact/pointer mirrors are legitimate cross-layer variance (§11.4.227(B)) and never fire. Named golden-BAD fixtures (round 3): (i) a canonical-only edit followed by regeneration (round-1 mutation 7; round-2 D2, D3, D8) and (ii) the same edit applied consistently to every full-block mirror while `Constitution.md` is untouched (round-2 D6); both pass every existing gate today and MUST FAIL this one.
  - **Blocked on:** the shared `covenant_propagation_engine.sh` compares carriers with each other only; widening it touches every anchor's propagation gate and needs its own review (§11.4.230(E), gate-code declared a separate work item). Found by the round-1 independent review (mutation 7: a canonical-only edit followed by regeneration passed every gate).
  - **Paired §1.1 mutation:** owed together with the gate — edit the §11.4.230 body in `Constitution.md` only, regenerate, and the gate MUST FAIL; edit it in every full-block mirror only, and the gate MUST FAIL; per §11.4.227(A) the row leaves the TSV only when the gate is implemented.

### §11.4.277 (registered 2026-10-13 — landed with the anchor; gate code is a separate work item)

- **OWED-GATE-121** — `CM-LLMCTL-VALIDATED-BEFORE-DECISION-USE`
  - **Must assert:** every decision-bearing use of a model is preceded by `llmctl require-validated <profile>` exit 0 and ran with `LLMCTL_VALIDATE_STRICT=1`; use with a missing/stale/refused record or with `LLMCTL_VALIDATE_ON_START=0` FAILs (fail-closed)
  - **Blocked on:** no use-site inventory / require-validated call-record harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-122** — `CM-VISION-KNOWN-ANSWER-FIXTURES`
  - **Must assert:** fixture corpus + expectation manifest exist, the manifest commit predates the first validation run, every fixture hash matches, the declared classes are covered and negative controls are present; a manifest edited after a failing run FAILs
  - **Blocked on:** no manifest-vs-run-history harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-123** — `CM-MODEL-ANSWER-COMPARATOR-SELF-VALIDATED`
  - **Must assert:** the judge accepts known-good and REJECTS known-bad canned answers; a judge that is itself a model FAILs
  - **Blocked on:** no judge self-test consumer exists in-repo (llmctl ships its own, which this gate would re-run) (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-124** — `CM-MODEL-DETERMINISM-PINNED`
  - **Must assert:** a validation run uses temperature 0, a fixed seed, top-k 1 and a pinned engine build and the declared repeats are identical; a differing repeat FAILs
  - **Blocked on:** no run-record consumer exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-125** — `CM-MODEL-WRONG-ANSWER-NOT-RETRIED`
  - **Must assert:** a failed validation followed by a passing one without a recorded §11.4.102 root cause and a changed key FAILs; threshold/fixture/seed changes between the runs FAIL
  - **Blocked on:** no validation-history harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-126** — `CM-LLMCTL-ONLY-ACQUISITION`
  - **Must assert:** static + runtime scan: no `llama-server`/`llama-cli`/model download is invoked outside the vendored llmctl and no hand-written model unit files exist
  - **Blocked on:** no scan harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-127** — `CM-LLMCTL-UNIT-HOST-SAFE`
  - **Must assert:** every llmctl-managed unit has bounded `Restart=on-failure`, StartLimit* in [Unit], `RestartPreventExitStatus` covering SIGKILL/SIGTERM/98, `MemorySwapMax=0` and MemoryHigh < MemoryMax strictly below host RAM; `Restart=always` or MemoryMax >= MemTotal FAILs
  - **Blocked on:** no unit-file scanner harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-128** — `CM-LLMCTL-PREFLIGHT-PRESSURE-ABORT`
  - **Must assert:** a start or validation refuses (exit 75, recorded, no partial start) when PSI / MemAvailable exceed the thresholds; a start under injected pressure that proceeds FAILs
  - **Blocked on:** no pressure-injection harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-129** — `CM-MODEL-VALIDATION-KEY-COMPLETE`
  - **Must assert:** the consumer's record binds model identity, mmproj, engine build, launch fingerprint, suite hash AND the host-class fingerprint per host, and a change of any voids it; the elements llmctl v3.2.2 does not bind are checked consumer-side
  - **Blocked on:** no consumer record-schema harness exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-130** — `CM-MODEL-VALIDATION-EVIDENCE`
  - **Must assert:** the §11.4.277(F) artifact set is present and independently re-verifiable; where a hash chain (§11.4.268) is claimed it verifies
  - **Blocked on:** no evidence-set verifier exists in-repo (§11.4.277, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.

### §11.4.278 (registered 2026-10-13 — landed with the anchor; gate code is a separate work item)

- **OWED-GATE-131** — `CM-HELIXQA-UI-SUITE-PER-PLATFORM`
  - **Must assert:** every UI surface/platform the project ships has a HelixQA full-suite run record; a shipped platform with none FAILs
  - **Blocked on:** no per-platform run-record harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-132** — `CM-UI-CATALOGUE-COVERAGE-100`
  - **Must assert:** catalogue entries with a read-verified PASS divided by non-waived entries is 100 %; PASS count != entries minus recorded non-PASS FAILs
  - **Blocked on:** no coverage-ledger harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-133** — `CM-UI-CATALOGUE-MATCHES-BUILD-INVENTORY`
  - **Must assert:** the catalogue equals the build's real route/activity/view/window inventory; an undeclared screen or phantom entry FAILs (control-needled per §11.4.201(7)(b))
  - **Blocked on:** no build-inventory extractor exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-134** — `CM-HELIXQA-VISION-VALIDATED`
  - **Must assert:** the vision step runs only with a fresh `llmctl require-validated` PASS under STRICT; running without one FAILs
  - **Blocked on:** no HelixQA run-record harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-135** — `CM-UI-EXPECTED-CONTENT-SPEC-BEFORE-RUN`
  - **Must assert:** every catalogue entry has an expected-content spec whose commit predates the run; a spec edited after a failing run FAILs
  - **Blocked on:** no spec-vs-run-history harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-136** — `CM-UI-VERDICT-PER-FRAME-EVIDENCE`
  - **Must assert:** every verdict cites raw frame + SHA256 + OCR + Vision record + spec + validation-record id + analyzer version; a missing/dangling evidence path FAILs
  - **Blocked on:** no verdict-evidence verifier exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-137** — `CM-UI-SCREEN-IDENTITY-NOT-PLAUSIBILITY`
  - **Must assert:** identity/content assertions are decided by a deterministic oracle where one exists; a `model-decided` assertion without a corroborating second angle FAILs
  - **Blocked on:** no assertion-provenance harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-138** — `CM-UI-NO-SKIP-FLAGS`
  - **Must assert:** static + runtime scan for the forbidden flags/env/config/skip markers; any skip outside the closed outcome set FAILs
  - **Blocked on:** no UI-suite skip scanner exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-139** — `CM-UI-EDGE-CASE-MATRIX-COVERED`
  - **Must assert:** each catalogue entry's declared edge-case dimensions each have a verdict
  - **Blocked on:** no edge-case matrix harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-140** — `CM-UI-ESCAPE-TRIGGERS-REVALIDATION`
  - **Must assert:** an operator-escape on a UI defect triggers the §11.4.138 audit and a §11.4.277(H) re-validation review record
  - **Blocked on:** no escape-record harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-141** — `CM-UI-QA-DOCS-DIAGRAMS-SYNC`
  - **Must assert:** every catalogued screen/flow has its manual/guide/FAQ entry and diagram; a change adding a screen without them FAILs
  - **Blocked on:** no doc-vs-catalogue harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-142** — `CM-UI-QA-READINESS-GATE`
  - **Must assert:** manual-QA hand-off is blocked until the coverage gates above are GREEN (§11.4.236)
  - **Blocked on:** no hand-off gate input harness exists in-repo (§11.4.278, gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.

### §11.4.278(L) (registered 2026-10-21 — landed with the Vision model identity and tiers clause; gate code is a separate work item)

- **OWED-GATE-143** — `CM-VISION-MODEL-IDENTITY-RECORDED`
  - **Must assert:** every Vision verdict, per-frame record and run summary carries the full model identity (llmctl profile, tier from the consumer's declared ladder of at least two validated tiers, model + `mmproj` sha256, quantisation, engine and version, launch fingerprint, validation-record id and age); a lower-tier PASS presented as a higher-tier one FAILs (§11.4.278(L))
  - **Blocked on:** no Vision-verdict record harness exists in-repo (§11.4.278(L), gate-code declared a separate work item)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.

### §11.4.141 M2/M3 (named 2026-10-17 in f9290df without deferral rows; registered 2026-10-21 to restore the §11.4.227(A) ratchet)

- **OWED-GATE-144** — `CM-CONTEXT-FOOTPRINT-BUDGET` — **IMPLEMENTED 2026-12-25, row removed (see R29)**
  - **Must assert:** a declared always-loaded byte budget exists, is mechanically enforced, and its measuring instrument is control-needled (§11.4.141 M2, §11.4.273)
  - **Blocked on:** no always-loaded-footprint harness exists in-repo (§11.4.141, gate-code declared a separate work item; named in f9290df on 2026-10-17 without a deferral row, registered 2026-10-21)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.
- **OWED-GATE-213** — `CM-CONTEXT-CARRIER-FOOTPRINT-CEILING` (registered 2026-12-25, PR 146 review F6)
  - **Must assert:** every always-loaded root carrier has a declared byte ceiling for its declared form, its as-shipped bytes are inside it, and an absent carrier FAILs (the carrier half of §11.4.141 M2)
  - **Blocked on:** the carriers are still `full` and WP9 flips them; `scripts/context/footprint.py` measures and prints the four carriers (739,353 to 809,130 B) without judging them
  - **Paired §1.1 mutation:** owed with the gate: carrier over its ceiling, carrier deleted, no ceiling declared -> FAIL; every carrier present and inside its ceiling must not fire.
- **OWED-GATE-145** — `CM-NO-INLINED-GOVERNANCE-IN-ALWAYS-LOADED-FILE`
  - **Must assert:** an always-loaded agent instruction file that restates anchor bodies beyond the declared budget FAILs (§11.4.141 M3)
  - **Blocked on:** no inlined-anchor-body detector exists in-repo (§11.4.141, gate-code declared a separate work item; named in f9290df on 2026-10-17 without a deferral row, registered 2026-10-21)
  - **Paired §1.1 mutation:** owed together with the harness — per §11.4.115(F) observation-before-trust the gate is not trusted until a paired mutation has been OBSERVED to make it FAIL, and per §11.4.227(A) the row leaves the TSV and the baseline ratchets down once it is implemented.

### §11.4.287 destructive-path safeguard (registered 2026-10-24 — checks owed; no gate name is minted until its seam exists)

These three checks are intentionally NOT named as `CM-*` gates yet: naming them would add unimplemented names to the §11.4.227(A) ratchet (baseline 394, monotone-decreasing). They become gates, with a paired §1.1 mutation each, when their harness exists.

- **Guard registered in the live hook path.** Must assert: `scripts/hooks/guard-destructive-paths.py` is registered as a PreToolUse hook for Bash/Write/Edit/MultiEdit in the consumer's settings and answers a class-P probe with exit 2. Blocked on: the consumer settings file location and the operator's consent to register the hook (§11.4.287).
- **`safe_rm_rf` used for deleting scripts.** Must assert: every shipped script with a recursive delete of a variable uses `safe_rm_rf` or `${VAR:?}`. Blocked on: a classifier over shipped scripts with a ratchet baseline.
- **Delete-safety text in dispatch briefs.** Must assert: dispatch briefs for script-writing agents carry the §11.4.287(D) text. Blocked on: a dispatch-brief hook and a corpus of briefs to scan.

### §11.4.288 all work on `main`, recursively (registered 2026-10-26)

Unlike the §11.4.287 checks above, the brief that landed §11.4.288 asked for named gates; each name is registered here as a deferral in the same change, so the §11.4.227(A) unimplemented count does not rise (measured: 394 before, 394 after).

- **OWED-GATE-150** — `CM-ALL-WORK-ON-MAIN`
  - **Must assert:** at release time no ref other than `main` in the project root or in any own repository holds unique commits (`git rev-list --count origin/main..<ref>` greater than 0), except a live vehicle that records its necessity under §11.4.288(B)(2); FAIL lists each ref and its count; golden-FALSE: a third-party submodule's own branches and a fully merged, not yet deleted ref do not fire
  - **Blocked on:** no own-repository ref walker with an own-org classifier (§11.4.31) and a vehicle-necessity record exists in-repo
  - **Paired §1.1 mutation:** leave one unique commit on a side branch, the gate MUST FAIL; owed together with the harness (§11.4.115(F) observation-before-trust)
- **OWED-GATE-151** — `CM-SUBMODULE-POINTER-ON-MAIN`
  - **Must assert:** every recorded own-org gitlink is reachable from that submodule's upstream `main` on every upstream (§11.4.288(D)); FAIL names the path, the gitlink and the upstream; golden-FALSE: a detached checkout at a commit on `main`, and a third-party pin, do not fire
  - **Blocked on:** offline-capable remote-ref data for every upstream wired to the §11.4.31 own-org classifier; pointer drift, absence and unfetchability stay `CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED` (§11.4.233(G))
  - **Paired §1.1 mutation:** point a gitlink at a vehicle-only commit, the gate MUST FAIL
- **OWED-GATE-152** — `CM-VEHICLE-MERGED-AND-RETIRED`
  - **Must assert:** a work item reported done whose recorded vehicle (branch, worktree, scratch clone) still exists or still holds unique commits FAILs (§11.4.288(B)(4)/(6)); golden-FALSE: a vehicle landed, confirmed on every upstream and removed
  - **Blocked on:** no vehicle registry linking work items to their vehicles exists in-repo
  - **Paired §1.1 mutation:** report done with the vehicle still present, the gate MUST FAIL

### §11.4.288 fix round: default destination and citation gates (registered 2026-10-26)

- **OWED-GATE-153** — `CM-WORK-TRACK-BINDING-REGISTRY-MAIN-DEFAULT`
  - **Must assert:** the work-binding registry's default destination for a logic group is `main` (§11.4.191 as amended by §11.4.288); a group recorded with a non-`main` destination carries a recorded vehicle-necessity reason.
  - **Blocked on:** the registry migration (DB `logic_groups.destination`) is a consumer data change not made in this repository
  - **Paired §1.1 mutation:** record a non-`main` default with no reason, the gate MUST FAIL
- **OWED-GATE-154** — `CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED`
  - **Must assert:** `scripts/hooks/guard-work-track-binding.sh` accepts a commit on `main` for a group whose destination is the `main` default and keeps refusing wrong-track dispatch; a test drives the real hook.
  - **Blocked on:** the hook change needs its own test-first round and independent review; the hook is unchanged (known gap, interim precedence note in §11.4.191)
  - **Paired §1.1 mutation:** revert the hook to branch-equals-destination only, the test MUST FAIL
- **OWED-GATE-155** — `CM-PHANTOM-CLAUSE-CITATION-RESOLVES`
  - **Must assert:** every `§X(clause)` citation resolves to a clause letter that exists in the cited anchor (the phantom `§11.4.167(I)` class).
  - **Blocked on:** no clause-letter extractor per anchor exists in-repo
  - **Paired §1.1 mutation:** cite a nonexistent clause, the gate MUST FAIL

### §11.4.289 no stubs or mocks as evidence (registered 2026-10-26)

The four gates named in §11.4.289 are registered as deferrals in the same change, so the §11.4.227(A) unimplemented count does not rise (baseline 394). `CM-NO-FAKES-BEYOND-UNIT-TESTS` (§11.4.27(A)) is not re-minted; its contract is widened by §11.4.289(F).

- **OWED-GATE-161** — `CM-NO-STUB-IN-LIVE-EVIDENCE`
  - **Must assert:** (per §11.4.289(B)/(D), added 2026-10-26) that no record labelled live has a test double in its path (loopback fixture server, patched client or base URL, recorded replay, canned-answer mode); golden-FALSE: a unit test with a mock and a gate-logic golden-bad fixture do not fire
  - **Paired §1.1 mutation:** point a live run at a loopback fixture server, drop the target-fingerprint field, turn a missing-credential SKIP into a PASS, or cite a Jev fixture as decision-layer proof; the gate MUST FAIL
- **OWED-GATE-162** — `CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS`
  - **Must assert:** (per §11.4.289(D), added 2026-10-26) that a live-labelled record carries the target fingerprint read from the target, the resolved endpoint identity, provider response ids where a provider is involved, a timestamp and the producing command, and, for an endpoint on loopback, a bridge or a socket, the identity of what answered (pid, executable hash, image digest), the record being reclassified unit-class only when that identity is a registered double, does not match the real artifact or pinned image, is canned or recorded, or is absent (loopback and test-started alone never disqualify); golden-FALSE: a live run against a provider documented test mode with all fields, and a test-booted real container or gateway on loopback with its image digest or executable hash recorded, do not fire
  - **Paired §1.1 mutation:** point a live run at a loopback fixture server, drop the target-fingerprint field, turn a missing-credential SKIP into a PASS, or cite a Jev fixture as decision-layer proof; the gate MUST FAIL
- **OWED-GATE-163** — `CM-LIVE-DEPENDENCY-ABSENT-IS-SKIP-NOT-STUB`
  - **Must assert:** (per §11.4.289(E), added 2026-10-26) that a missing real dependency (device, credential, model, quota, network) yields SKIP or not_validated with a closed reason code and a tracked item, never a PASS and never a double; golden-FALSE: an honest SKIP does not fire
  - **Paired §1.1 mutation:** point a live run at a loopback fixture server, drop the target-fingerprint field, turn a missing-credential SKIP into a PASS, or cite a Jev fixture as decision-layer proof; the gate MUST FAIL
- **OWED-GATE-164** — `CM-FIXTURE-SERVER-CLASSIFIED-UNIT`
  - **Must assert:** (per §11.4.289(C)/(I), added 2026-10-26) that every fixture server, recorded-replay asset and fixture binary is registered as unit or gate-logic class and is not cited by any live-labelled record or by any decision-layer behaviour claim; golden-FALSE: tests/jev fixtures cited only by gate-logic tests do not fire
  - **Paired §1.1 mutation:** point a live run at a loopback fixture server, drop the target-fingerprint field, turn a missing-credential SKIP into a PASS, or cite a Jev fixture as decision-layer proof; the gate MUST FAIL

### §11.4.291 capacity-aware decision-model placement (registered 2026-10-28)

The four recommended gates named in §11.4.291 are registered as deferrals in the same change that names them, so the §11.4.227(A) unimplemented count does not rise. No producer of the `placement` record exists yet, and the canonical capacity source (`llmctl capacity --json`, llmctl 3.4.0) is not in the vendored pin (llmctl 3.3.2).

- **OWED-GATE-165** — `CM-DECISION-PLACEMENT-VERDICT-RECORDED`
  - **Must assert:** (per §11.4.291(A)/(C)/(F)) every evaluated decision profile has a `placement` entry in `jev-detection.json` with a closed-set verdict (`fits`, `fits_with_reduced_threads`, `does_not_fit`, `undetermined`) and clause (C) inputs carrying source and timestamp, and no start under `undetermined` lacks a resolvable unexpired (A.1) override id; golden-FALSE: an honest `undetermined` naming the unreadable input, and a start under a recorded override
  - **Blocked on:** no placement producer; no live capacity source in the vendored llmctl
  - **Paired §1.1 mutation:** make `undetermined` read as `fits`; the gate MUST FAIL
- **OWED-GATE-166** — `CM-DECISION-FALLBACK-ON-NO-FIT`
  - **Must assert:** (per §11.4.291(E)/(F)) no local start after `does_not_fit`, or after `undetermined` without an (A.1) override; no `local` route taken from `fallback.recommended` when no candidate of the session fits; no route to a `degraded` unit; no local route or start without a held lease (a lease lock timeout means fallback with reason `lease_lock_timeout`); every route change has a notice and a record; a `cloud` route never enforces and never follows a placeholder key; no key value in the record or logs; golden-FALSE: a `cloud` route recorded with the key's variable name only
  - **Blocked on:** no placement producer or route switch in-repo
  - **Paired §1.1 mutation:** drop the notice, or let a hosted route enforce; the gate MUST FAIL
- **OWED-GATE-167** — `CM-CONSTITUTION-NEVER-ENABLES-LLMCTL`
  - **Must assert:** (per §11.4.291(G)) constitution automation never calls `llmctl enable` / `disable`, `switch` or an evicting `auto`, never enables a boot unit for a model, and bounds every llmctl call with a timeout; golden-FALSE: a comment or document naming `llmctl enable` as the operator's own act
  - **Blocked on:** a call-site extractor that tells executable calls from carriers (§11.4.201(7)(a)); a bare grep would be the carrier-match bluff
  - **Paired §1.1 mutation:** add an `llmctl enable` call to the bootstrap; the gate MUST FAIL
- **OWED-GATE-168** — `CM-DECISION-MODEL-DEGRADATION-REEVALUATED`
  - **Must assert:** (per §11.4.291(D)) with injected pressure inputs, a running constitution-started model whose verdict turns `does_not_fit` is stopped with `llmctl stop` only after the route switched, the bounded drain ended and the last lease was released with the set marked `stopping` under the lock (never while another live lease exists; an acquisition on a `stopping` set is refused; a lease held by a short-lived pid or an expired heartbeat is not live, and a reap alone never stops the model; a `stopping` mark whose stopper is dead or whose stop timeout passed is cleared under the lock, returning the set to normal if the unit still runs and removing it if the unit is gone; a heartbeat TTL not greater than the re-evaluation cadence plus the llmctl call timeout is refused as a config error); an operator-started model is never stopped; an endpoint gone moves every route to the fallback with reason `endpoint_gone`; the return to local waits for the hold window; golden case: a stopper killed mid-stop leaves the mark cleared, not stuck; golden-FALSE: steady `fits` changes nothing
  - **Blocked on:** no re-evaluation loop and no lease registry in-repo
  - **Paired §1.1 mutation:** stop the model before switching the route, or while another live lease exists; the gate MUST FAIL

### §11.4.230(F) continuous release train and §11.4.276(G) round cap (registered 2026-10-30)

The five recommended gates named in §11.4.230(F) and §11.4.276(G) are registered as deferrals in the same change that names them, so the §11.4.227(A) unimplemented count does not rise. No release record, release-trigger declaration, review-round harness or review-record schema with finding layer and severity exists in-repo yet.

- **OWED-GATE-169** — `CM-RELEASE-TRAIN-HANDOVER-NO-GAP`
  - **Must assert:** (per §11.4.230(F.4)/(F.5)) every recorded release of N opens candidate N+1 in the same write; FAIL on zero live streams while N+1 holds actionable items and headroom exists, or on the loop reported stopped after a release with a non-empty N+1 scope; golden-FALSE: a genuinely empty N+1 scope recorded with tracker evidence
  - **Blocked on:** no release-record or candidate producer in-repo
  - **Paired §1.1 mutation:** record a release without opening candidate N+1; the gate MUST FAIL
- **OWED-GATE-170** — `CM-RELEASE-LEDGER-CARRIED-FORWARD`
  - **Must assert:** (per §11.4.230(F.4)(2)) every ledger entry open at N's release instant, and every `waived` entry with unpaid debt, is in N+1's scope under its own tracked id, linked to N; N's announced status is never raised by later work; golden-FALSE: every carried entry present and linked
  - **Blocked on:** the hardening-ledger join (OWED-GATE-117) does not exist yet
  - **Paired §1.1 mutation:** drop one carried entry, or carry it under a new id; the gate MUST FAIL
- **OWED-GATE-171** — `CM-RELEASE-NOT-WITHHELD-AND-CLASS-HONEST`
  - **Must assert:** (per §11.4.230(F.2)/(F.3)) no candidate that passed every seam is held past its declared trigger; no production-class release ships with a contained scope not `production-ready`; no release of any class ships with an open (L1), (L6) or (L7) entry; a provisional-eligible release lists every open entry in its changelog; golden-FALSE: a pre-release shipped on its trigger with every open entry listed and none of class (L1), (L6) or (L7)
  - **Blocked on:** no release-trigger declaration or release record in-repo
  - **Paired §1.1 mutation:** ship a production-class release with O > 0, or a pre-release with one open (L1) or (L7) entry; the gate MUST FAIL
- **OWED-GATE-172** — `CM-REVIEW-EXTENSION-CYCLE-JUSTIFIED`
  - **Must assert:** (per §11.4.276(G.3)) every round past `R_max` runs only under a declared `E_ext` > 0 and carries a recorded trigger citing an open `critical` `source-defect` or a broken proof-of-batch stack (never an `important` or minor-class finding, never a gate that guards only future regressions); the first extension round is structural; no second extension cycle; golden-FALSE: with `E_ext` > 0 declared, a trigger citing a `critical` `source-defect`
  - **Blocked on:** no review-round harness (OWED-GATE-111)
  - **Paired §1.1 mutation:** open an extension cycle for a nit or an `important` finding, or with `E_ext` 0; the gate MUST FAIL
- **OWED-GATE-173** — `CM-REVIEW-FOLLOW-UPS-REGISTERED`
  - **Must assert:** (per §11.4.276(G.2)) every finding named by a `GO-with-follow-ups` verdict is a tracked item linked to its parent and assigned to the next iteration; no finding in an excluded surface carries a minor-class label; no finding with no recorded severity, or a severity lowered by the producer, counts as minor-class; no `GO-with-follow-ups` is reported as a zero-finding GO; golden-FALSE: every follow-up present, linked and assigned
  - **Blocked on:** no review-record schema carrying finding layer and severity in-repo
  - **Paired §1.1 mutation:** drop one follow-up item, or label a security finding minor; the gate MUST FAIL

### §11.4.292 reproduce first (registered 2026-11-03)

The item-level gate named in §11.4.292 is registered as a deferral in the same change that names it, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_repro_first_anchor_wired.sh` with its paired mutation test); this row is the item-level seam that checks real items.

- **OWED-GATE-174** — `CM-REPRODUCTION-RECORD-BEFORE-FIX`
  - **Must assert:** (per §11.4.292(B)/(C)/(D)/(E)/(F)) every item being fixed carries a `**Reproduction:**` line before its first fix commit; the result is one of `reproduced-live`, `reproduced-host-fixture`, `not-reproducible-with-evidence`, `blocked-no-device-with-recorded-blocker`; a `REPRODUCED` label has every required field (surface, exact command, RED evidence path + sha256 + timestamp + ids, build and artifact fingerprint, target identity, symptom signature) and no `UNCONFIRMED:` field; no `UNREPRODUCED` item carries a §11.4.33 closure value or sits in a verified count; the promoting GREEN has the same command, target identity and signature as the RED; a not-reproducible record has a positive control needle; a blocked record has a resolvable blocker record; golden-FALSE: an honest PROVISIONAL-DONE item labelled `UNREPRODUCED` with its verification job scheduled, and a `host-only` reproduction of a gate-script defect
  - **Blocked on:** the workable-items engine does not parse the `Reproduction:` line, and no item-level evidence store layout is defined in-repo
  - **Paired §1.1 mutation:** delete the RED path from a `reproduced-live` record, promote an `UNREPRODUCED` item to a closure value, swap the GREEN's signature, or drop the control needle from a non-reproduction; the gate MUST FAIL

### §11.4.293 scope discipline and image no-worse proof (registered 2026-11-03)

The two item-level gates named in §11.4.293 are registered as deferrals in the same change that names them, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh` with its paired mutation test); the comparator itself is consuming-project work.

- **OWED-GATE-175** — `CM-COMMIT-NAMES-ROADMAP-ITEM`
  - **Must assert:** (per §11.4.293(A)) every commit carries a `Roadmap-Item:` trailer naming an id that is a Roadmap item; every touched path outside that item's context carries an `Out-of-scope: <path> — <reason> — <justification>` trailer whose reason is one of `fix-gate-or-test`, `generated-regeneration`, `upstream-merge`, `operator-order`; golden-FALSE: a commit whose only out-of-scope paths are regenerated generated files listed with `generated-regeneration`
  - **Blocked on:** no machine-readable Roadmap or per-item context manifest is defined in-repo, so "outside the item's context" has no computable input yet
  - **Paired §1.1 mutation:** remove the `Roadmap-Item:` trailer, or use a fifth out-of-scope reason; the gate MUST FAIL
- **OWED-GATE-176** — `CM-IMAGE-NO-WORSE-PROVEN`
  - **Must assert:** (per §11.4.293(B)-(F)) no release or non-dev tag of a flashing image without a machine-written comparison record whose verdict is `NO-WORSE-PROVEN`; the record's two runs share board serial, harness fingerprint, suite definition and command and carry both image identities; a baseline-`PASS` test that is `INCONCLUSIVE`, `SKIPPED`, `BLIND`, `ERROR` or absent on the new image is counted as `baseline-pass-lost`; every targeted issue has its RED-to-GREEN flip; golden-FALSE: a purely new-feature image with every pre-existing test unchanged and new tests reported separately
  - **Blocked on:** the constitution ships no flashing tool and no per-test verdict schema; the comparator is the consuming project's work
  - **Paired §1.1 mutation:** flip one baseline-`PASS` test to `INCONCLUSIVE` in the new set, delete the baseline, or drop a targeted flip; the gate MUST FAIL

### §11.4.294 reproduction and investigation states as workable-item fields (registered 2026-11-03)

The three item-level gates named in §11.4.294 are registered as deferrals in the same change that names them, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_state_fields_anchor_wired.sh` with its paired mutation test); the two database columns, the transition validator and the tracker mirror are engine and consuming-project work.

- **OWED-GATE-177** — `CM-STATE-FIELDS-LIFECYCLE`
  - **Must assert:** (per §11.4.294(A)/(C)/(D)/(E)/(F)) both states from the closed vocabularies on every defect item; a body line that disagrees with its column fails; a state above the defaults has a resolving evidence path with a matching sha256; no fix commit and no closure value on an item that does not meet its transition row (T3, T5); a regressed reproduction reopens the item; golden-FALSE: a non-defect item with both states `UNSET`
  - **Blocked on:** the workable-items engine does not implement the two columns and no state validator exists in-repo
  - **Paired §1.1 mutation:** set `reproduction_state` to `UNREPRODUCED` on a closed item, set `investigation_state` to `root-cause-unconfirmed` on a closed item, change a body token without the column, or point an evidence path at a missing file; the gate MUST FAIL
- **OWED-GATE-178** — `CM-STATE-PROPAGATION`
  - **Must assert:** (per §11.4.294(H)) every derived document class of the clause carries the parent item's two states as plain trailing columns read from the database, never a sort key, never in a numbers-only count cell, and an independent oracle sharing no code with the generator agrees; golden-FALSE: a numbers-only count cell with no state column
  - **Blocked on:** the derived-document list is consuming-project DATA and the engine columns do not exist in-repo
  - **Paired §1.1 mutation:** alter one state cell, alter a summary count, or remove a details block; the gate MUST FAIL
- **OWED-GATE-179** — `CM-STATE-TRACKER-MIRROR`
  - **Must assert:** (per §11.4.294(I)) the mirror's description header lines and tags match the database for a sample of at least three items that differ in state; the fingerprint includes both values; a tracker-side edit is reported as drift and never flows back; an offline run is `UNCONFIRMED`, never `PASS`; golden-FALSE: an offline run reported `UNCONFIRMED`
  - **Blocked on:** no tracker credential or network is available to the constitution and the engine mirror is not implemented in-repo
  - **Paired §1.1 mutation:** change a state in the database without pushing, or push a state different from the database; the gate MUST FAIL

### §11.4.295 substitute app, same verdict (registered 2026-11-03)

The item-level gate named in §11.4.295 is registered as a deferral in the same change that names it, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_geo_substitute_anchor_wired.sh` with its paired mutation test); the content-test harness, the substitute-chain registry and the criteria-set schema are consuming-project work.

- **OWED-GATE-180** — `CM-GEO-SUBSTITUTE-SAME-VERDICT`
  - **Must assert:** (per §11.4.295(A)/(B)/(C)/(D)/(E)) every `GEO_RESTRICTED` outcome carries a probe record with a refusal signature from the declared list and a successful control probe from the same egress; a geo-restricted test is never reported as a FAIL and is not ended as a SKIP while a probed-reachable substitute is declared; the substitute chain was declared before the run; the substituted run carries the same criteria-set sha256 as the original; the report line names both apps; golden-FALSE: an exhausted chain reported as SKIP-with-reason `geo_restricted` with the chain listed, and an app-specific test left SKIPPED and tracked
  - **Blocked on:** the constitution ships no content-test harness, no substitute-chain registry and no criteria-set schema
  - **Paired §1.1 mutation:** delete the control probe from a record, lower one threshold in the substituted run, end a restricted test as a SKIP while a substitute is declared, or report the restriction as a FAIL; the gate MUST FAIL

### §11.4.296 GitHub Issues as a source of workable items (registered 2026-11-05)

The item-level gate named in §11.4.296 is registered as a deferral in the same change that names it, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_github_issues_source_anchor_wired.sh` with its paired mutation test); the sync engine, the platform client, the snapshot and the run-record store are consuming-project work.

- **OWED-GATE-181** — `CM-GITHUB-ISSUES-SYNC-EVIDENCE`
  - **Must assert:** (per §11.4.296(B)/(C)/(D)/(E)/(F)/(H)/(J)) from a snapshot of the platform issues assigned to a declared account, a read-only copy of the workable-items database and the run records: every issue has exactly one item carrying the marker line `GitHub-Issue` exactly once; no marker is duplicated or points at another repository; the content hash stored in each item equals the hash recomputed from the snapshot; consecutive run starts are at most the interval plus the grace apart; every created item has a first-response comment posted or planned in its run; the derived documents are recorded fresh after a changing run; an external-tracker leg configured as blocked is never recorded synced; the sync tooling holds no issue-creating command and no write-back path for an unmarked item; the verdict is INCONCLUSIVE (exit 3) when offline or when no snapshot or database is supplied, never a PASS without evidence; golden-FALSE: an unchanged snapshot imported twice leaves exactly one item per issue
  - **Blocked on:** the constitution ships no sync engine, no platform client and no run-record store; the consuming project implements the gate
  - **Paired §1.1 mutation:** duplicate a marker, drop an item, edit the issue body without re-importing, widen the run gap, add an issue-creating command or a write-back for an unmarked item to the tooling; the gate MUST FAIL (a footer-marked mirror issue created by the §11.4.300 engine `scripts/issue_sync/` is exempt per §11.4.300(H) and MUST NOT fail the issue-creation check; anything without the footer still fails it)

### §11.4.297 Pull-request delivery (registered 2026-11-07)

The item-level gates named in §11.4.297 are registered as deferrals in the same change that names them, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_pr_delivery_anchor_wired.sh` and `scripts/gates/cm_pr_delivery_account_name_free.sh`, each with its paired mutation test); the delivery tooling, the hosting-platform client and the read-back records are consuming-project work.

- **OWED-GATE-182** — `CM-PR-LANDING-READBACK`
  - **Must assert:** (per §11.4.297(A.3)/(C)/(D)(3)) every pull request reported as landed has a read-back from the hosting platform (state merged, merge commit id) and passes the form check (merge commit with the reviewed head as second parent, or a fast-forward to it); the merged head carries a source-correctness GO recorded for exactly that head, and the remote base tip fetched right before the merge was an ancestor of it; every reviewer counted as assigned is shown by the platform; the merged head carries the author agent's self-review read back from the platform with every finding answered, and no agent merged under a human merge gate; no task branch was deleted before its head was on `main` on every declared upstream
  - **Blocked on:** the constitution ships no delivery tool and no hosting-platform client; the consuming project implements the gate against its platform interface
  - **Paired §1.1 mutation:** report a squash landing as landed, merge without a recorded GO for the merged head, merge on a stale base (the remote base tip not an ancestor of the merged head), merge with no self-review on the platform, count a reviewer without the read-back, delete the task branch while one upstream lacks its head; the gate MUST FAIL
- **OWED-GATE-183** — `CM-PR-EVIDENCE-RESOLVES-FROM-TIP`
  - **Must assert:** (per §11.4.297(E)) every evidence path a commit of a pull request cites is repository-relative and resolves in the head tree with the cited sha256; every tool-written ledger path is on the project's list with the `generated-regeneration` reason naming its tool
  - **Blocked on:** the evidence directory, the trailer field names and the tool-written path list are consuming-project DATA
  - **Paired §1.1 mutation:** move an evidence path outside the repository, change one byte of the cited file, add an unlisted ledger path; the gate MUST FAIL
- **OWED-GATE-184** — `CM-SUBMODULE-PIN-MIRROR-PARITY`
  - **Must assert:** (per §11.4.297(F)(3)/(4)) a parent pin bump follows the submodule pull request's merge read-back, records a gitlink reachable from the submodule's `main`, and is reported ready to land only when `git ls-remote` of every declared upstream shows the pinned commit (`PRESENT`)
  - **Blocked on:** the upstream list, the sanctioned push path and network access belong to the consuming project
  - **Paired §1.1 mutation:** mark a pin bump ready while one mirror lags, or while one upstream was not read; the gate MUST FAIL

### §11.4.298 Release gate per product (registered 2026-11-07)

The item-level gate named in §11.4.298 is registered as a deferral in the same change that names it, so the §11.4.227(A) unimplemented count does not rise. The anchor-level wiring is implemented (`scripts/gates/cm_release_gate_anchor_wired.sh` with its paired mutation test); the live runs, the comparison records, the gate records and the deployment and tag tooling are consuming-project work.

- **OWED-GATE-185** — `CM-RELEASE-GATE-PER-PRODUCT`
  - **Must assert:** (per §11.4.298(A) to (F)) every deployment and every tag of a deployable build carries one machine-written gate record per covered product; each state is computed from the live-run record and the §11.4.293 comparison record it names; the live run re-ran every baseline test on connected hardware of that product identified from the target; only `RELEASABLE` products are deployed or released; no `BLOCKED-NO-HARDWARE` build carries a tag of any class; a multi-product release reports no blocked or refused product as covered
  - **Blocked on:** the products, artifact kinds, hardware, harness, suites and records are consuming-project DATA; the constitution ships no flashing, deployment or comparison tool
  - **Paired §1.1 mutation:** an emulator run in place of the connected target, one baseline test dropped from the new run, one product's verdict reused for another, a `BLOCKED-NO-BASELINE` build deployed, a build tagged with no live run; the gate MUST FAIL

### §11.4.298(H), hosted static files (registered 2026-12-01)

- **OWED-GATE-193** — `CM-RELEASE-GATE-HOSTED-STATIC`
  - **Must assert:** the full contract of §11.4.298(H14): class membership (H3), one unchanged build (H4), the qualification runs (H5), the baseline, the test ledger, the comparison and admission (H6), identity and parity read-backs and the live non-destructive run (H7), the three allowed uploads and tags only after `RELEASABLE` (H8), the closed table of open uploads with restoration and withdrawal (H9), and a check that cannot run never counted as passed (H11)
  - **Blocked on:** the class declaration, qualification machine, suite, hosting target, deployment tool and records are consuming-project DATA; the constitution ships no deployment or comparison tool
  - **Paired §1.1 mutation:** server-side code, a package, image, binary or archive classed as hosted static; a second build or one changed byte; one deployed file different or missing; the live run absent or one non-destructive test not `PASS`; a hidden payload, provider-side logic or an app feed passing the class; a file uploaded outside the manifest; an empty live run; a dropped test vanishing from the comparison; an admission with a record missing; deployment without `NO-WORSE-PROVEN`; a failed candidate left in production; a wrong, repeated or late restoration; a withdrawal without a recorded decision; an undeclared production target; a passed ledger test deleted so that the fresh baseline run omits it too; a `non-destructive` ledger id reclassified; the ledger emptied or a lost baseline kept across a withdrawal, new host or new name; a baseline accepted on a record older than its loss; a first-baseline record used while the product has a baseline; a first-baseline upload without a complete run or with a test not `PASS` beyond the reviewed provider exception; a failed upload repeated without a named, established cause fixed outside the tree; a `FAIL` of a stopped run dropped by starting again; two admissions at once; a repeated or fourth kind of upload; live tests before identity and parity passed; an upload closed as unchanged while its new file is still served; a failed candidate later `RELEASABLE`; a qualification result shown as a production or hardware result; a load test aimed at the production host; a tag before `RELEASABLE`; an unrunnable check counted as passed; the gate MUST FAIL

### §11.4.288 amendment note, landing parity on every upstream (registered 2026-11-24)

- **OWED-GATE-186** — `CM-LANDING-ALL-UPSTREAMS-READBACK`
  - **Must assert:** (per the §11.4.288 amendment note of 2026-11-24, with §11.4.297(A.2)/(C)/(F)(4)) after every landing on main the landed tip is equal to or an ancestor of main on every upstream and mirror in the declared upstream set of the project root and each own submodule touched, including parent pin-bump commits (ancestry after a fetch); a non-containing upstream is reported MIRROR-LAG, an unread one UNREACHABLE, with error text, tracked retry, bound and escalation; leaving the declared set only by recorded operator decision
  - **Blocked on:** the declared upstream list, the sanctioned push path and network access are consuming-project DATA
  - **Paired §1.1 mutation:** one upstream left behind the tip and the landing reported complete; an upstream silently dropped from the set; the gate MUST FAIL

- **OWED-GATE-187** — `CM-UPSTREAM-PARITY-AFTER-MERGE`
  - **Must assert:** (per §11.4.299(A) to (D)) every pull request or merge a consuming project reports as landed or done carries a per-upstream `git ls-remote` read-back whose tip equals or contains the merged sha for every declared upstream; a submodule pin bump follows the submodule's own read-back; a BLOCKED or UNREACHABLE upstream is reported and never counted done
  - **Blocked on:** the delivery tooling, the upstream declarations and the exemption data are consuming-project DATA; the constitution ships the read-only instruments `scripts/sync/verify_upstream_parity.sh` and `scripts/sync/verify_constitution_latest.sh` and the guarded helper `scripts/sync/push_all_upstreams.sh`, not the project's delivery hook
  - **Paired §1.1 mutation:** a behind upstream, a diverged upstream, a recipe-only upstream, a second push URL of one remote, an unreachable upstream, an empty declaration, an exemption without a reason and a not-latest constitution each MUST make the verifier non-zero (`scripts/gates/cm_upstream_parity_mutation_test.sh`, cases M1 to M20 and L1 to L5)

- **OWED-GATE-188** — `CM-ISSUE-SYNC-VERIFIED`
  - **Must assert:** (per §11.4.300(C)/(D)/(E)) every mapped workable item exists on every derived tracker with matching hash, label and state; no private item maps to a public or undetermined tracker; no duplicate key; an unverified leg is UNCONFIRMED; verdict 0/1/2 with 2 never a pass
  - **Blocked on:** the engine, adapters, verifier and CLI are delivered (`scripts/issue_sync/`, `scripts/verify_issues_sync.sh`; the anchor-level gate `CM-ISSUE-SYNC-VERIFIER-PROOF` proves the verifier logic on a test double and is NOT this gate); what remains is the per-consumer declaration (consumer DATA) and a recorded live create plus read-back per host (`config/forge/issue_sync_proven.tsv` is empty until then)
  - **Paired §1.1 mutation:** deleted tracker issue, edited title, wrongly closed issue, duplicate key, private-to-public mapping, stripped footer, unset token, 429 everywhere, corrupt hash each MUST flip the verdict

- **OWED-GATE-189** — `CM-MANDATORY-HELIXTRANSLATE-PIPELINE` (registered 2026-12-03, CON-627; §11.4.255)
  - **Must assert:** every translated string in a consuming project's declared content set was produced by the HelixTranslate engine through `scripts/translation/translate-pipeline.sh`; no hand-translation, no other engine and no silent fallback (source substitution, empty or partial output, swallowed engine error); the recorded provider/model of each output matches the declared canonical routing (`groq`/`llama-3.3-70b-versatile`, documented failover `mistral`/`mistral-large-latest`) with any deviation stated explicitly in configuration; the per-file run log (provider, byte counts, retries, success/failure) exists as the evidence artifact, and an unvalidated or unevidenced translation is treated as ABSENT
  - **Golden-FALSE:** an untouched project that declares no translated content
  - **Blocked on:** a built `HELIX_TRANSLATE_BIN` and a consumer source/target-language declaration — neither exists in this project-agnostic repo, so the engine cannot be invoked here and no seam can be minted without a fabricated PASS (§11.4/§11.4.1)
  - **Tracked item:** no translation-specific tracked item exists in `docs/workable_items.db` (queried on title, description and closure criteria for `translat`/`localiz`/`i18n` and for the §11.4.255/§11.4.256 refs: 0 rows). The closest real item is CON-270, the standing §11.4.227(A) silent-gate-debt custody item. An owning item is OWED; recorded honestly rather than pointed at a fabricated id (§11.4.6)
  - **Paired §1.1 mutation:** a hand-translated string, a second-engine output, a swallowed engine failure passed off as a translation, a provider/model outside the declared routing, a stripped run log each MUST make the gate FAIL

- **OWED-GATE-190** — `CM-MANDATORY-TRANSLATION-REVIEW` (registered 2026-12-03, CON-627; §11.4.256)
  - **Must assert:** every translated artifact carries a persisted machine-readable per-language review verdict produced by a reviewer model DIFFERENT from the translator, judging that language's grammar, orthography and correct script on the five §11.4.256(c) criteria (accuracy/fidelity, fluency/naturalness, completeness, script + orthography, absence of untranslated source leftovers); a FAIL, an ERROR or an unavailable reviewer BLOCKS the content so only a real PASS ships; no metadata-only or absence-of-error PASS is accepted; a self-reviewed artifact (reviewer identity equal to translator identity) and an artifact with no verdict at all both FAIL
  - **Golden-FALSE:** an untouched project that declares no translated content
  - **Blocked on:** two distinct reviewer and translator providers plus a built engine from `scripts/translation/` — no reviewer provider is declared in this project-agnostic repo, so no seam can be minted without a fabricated PASS (§11.4/§11.4.1)
  - **Tracked item:** same query as OWED-GATE-189 — no translation-review tracked item exists (0 rows); closest real item is CON-270; an owning item is OWED (§11.4.6)
  - **Paired §1.1 mutation:** a self-reviewed artifact, a missing verdict, an ERROR verdict treated as PASS, a failing criterion ignored, an untranslated source leftover left in place each MUST make the gate FAIL

### §11.4.302 every spotted issue is fixed, never left behind (registered 2026-12-01)

- **OWED-GATE-193** — `CM-EVERY-SPOTTED-ISSUE-FIXED`
  - **Must assert:** (per §11.4.302(B)/(C)/(E)) every hand-back, review, audit and session report ends with a findings list whose every entry names an existing workable-item id; no item spotted under §11.4.302 is closed in a state outside the closed list of §11.4.302(C); `scripts/sync/verify_unmerged_have_prs.sh` exits 0 for the root and every own-org submodule of the fleet at the release seam
  - **Blocked on:** the report formats, the tracker, the fleet list and the open pull-request source are consuming-project DATA; the constitution ships the read-only instrument `scripts/sync/verify_unmerged_have_prs.sh` and its paired test, not the project's report parser or tracker hook
  - **Paired §1.1 mutation:** a findings entry without an item id, an item closed as `tracked` or `out of scope`, and a remote branch outside `main` with no open pull request and no exemption each MUST make the gate FAIL (the instrument's own cases: `scripts/gates/cm_unmerged_have_prs_mutation_test.sh`, U1 to U21)

### §11.4.303 sensitive data in a private nested submodule (registered 2026-11-30)

- **OWED-GATE-197** — `CM-SENSITIVE-DATA-IN-PRIVATE-SUBMODULE`
  - **Must assert:** (per §11.4.303(A)/(E)/(G)) no item of a declared sensitive-data class in the tracked tree of any public repository or in history about to be pushed to a non-private upstream; the scan is control-needled (§11.4.273); local-only commits cleaned per §11.4.303(H)(2) before a push; the public repository holds the gitlink, `.gitmodules` entry, `helix-deps.yaml` entry and declaration, never the data; reports carry names, never values
  - **Blocked on:** the sensitive-data classes, the declaration and the scanner are consuming-project DATA
  - **Paired §1.1 mutation:** a synthetic secret placed in the public tree; the gate MUST FAIL

- **OWED-GATE-197** — `CM-PRIVATE-SUBMODULE-VISIBILITY-READBACK`
  - **Must assert:** (per §11.4.303(B)/(F)) every declared upstream of the private submodule read back `PRIVATE` from its platform before the first add and before and after every push, recorded with platform, repository, answer and time; `NOT-PRIVATE` and `UNKNOWN` before a push refuse; a non-`PRIVATE` reading after a push opens a §11.4.303(H) incident; local and offline steps report the last reading and never refuse on it
  - **Blocked on:** the platform queries and credentials are consuming-project DATA; per-platform support for a read-only visibility query is UNCONFIRMED
  - **Paired §1.1 mutation:** one upstream answering public, or not answering, before or after a push; the gate MUST FAIL; golden-FALSE: an offline local build with no fresh reading

- **OWED-GATE-197** — `CM-SECRETS-ABSENT-FAILS-CLOSED`
  - **Must assert:** (per §11.4.303(C)/(D)) every declared step that needs sensitive data refuses non-zero with a named reason when the private submodule is absent or a key cannot be decrypted, and never succeeds on a fallback (plaintext copy, public-tree value, default, debug key, stub); decrypted material only in memory or a 0600 tmpfs file removed after the step; a clone without access recognised as absent by access, so §11.4.233(G), §11.4.299(F)/(H) and §11.4.31 name the declared private submodule instead of failing the whole clone; SKIP recorded outside any enforcing closed-set helper with marker `no-closed-set-code` and cause `credentials_absent` (not a §11.4.69 code), never a PASS, or a non-zero exit where the runner cannot record it
  - **Blocked on:** the steps are consuming-project DATA; the absent-by-access state needs changes to the §11.4.233(G), §11.4.299(F)/(H) and §11.4.31 instruments
  - **Paired §1.1 mutation:** the private submodule removed before a signing step that then succeeds on a fallback key, or decrypted key material left on persistent disk; the gate MUST FAIL; golden-FALSE: a clone without access that refuses only the declared sensitive steps and names them

- **OWED-GATE-197** — `CM-SENSITIVE-INVENTORY-BY-NAME-ONLY`
  - **Must assert:** (per §11.4.303(E)/(G)) the inventory and every report, gate output and evidence file carry names, classes, paths and commit ranges only, never a value, and each inventoried item has a tracked migration item
  - **Blocked on:** the inventory location and format are consuming-project DATA
  - **Paired §1.1 mutation:** a value written into the inventory; the gate MUST FAIL

### §11.4.305 upstream fork-fix-contribute-return (registered 2026-12-07)

Moved here on 2026-12-07 from the v74 / P4 list further down, which covers the 19 anchors of that wave and not §11.4.305; contract of OWED-GATE-210 amended and OWED-GATE-212 added after the independent review of §11.4.305; contracts of OWED-GATE-210, -211 and -212 aligned with the canonical gate paragraph after the round-3 review (2026-12-07); contracts of all four aligned again on 2026-12-08 with the round-5 text (one register row per fix and the pin set, an expiry for every row from `forked` on, the unreadable window and `abandoned-unreadable`); contracts of OWED-GATE-209, -210 and -211 aligned on 2026-12-08 with the structural re-scope (pin set over every state, fix commits, expiry for open rows only, branch-only escalation on terminal rows); contracts of all four aligned again on 2026-12-08 with the second structural round (a justified/unjustified fork pin and the clause (D)(6) return of an unjustified pin, revert commits recorded on the row and the integrity-defect resolution that replaced the old "contradiction" refusal, the reopen of a returned row on a RED re-run, decision (3) taken per dependency, decision (4) needing a GREEN re-run with the workaround). Each bullet below summarises its row of `scripts/gates/gate_ledger_deferrals.tsv`, which is the authority where the two differ.

- **OWED-GATE-209** — `CM-UPSTREAM-FORK-REGISTER-COMPLETE`
  - **Must assert:** (per the Terms and §11.4.305(B)(6)/(D)(6)/(E)/(F)) every dependency reference that points at a fork has a fork-register row for every fix the pin carries (one row per fix), each carrying every §11.4.305(F) field, and a §11.4.270 existence-verdict row at the pin; every register row in an open lifecycle state, `forked` included, has an unexpired expiry or a §11.4.305(E) decision (a terminal row carries no expiry); every row records its fix commits and its revert commits, which together decide which rows a pin carries (computed from commits, never typed); a fork pin that is UNJUSTIFIED (clause (D)(6): no row in an open lifecycle state and no `operator-retained-fork` row in its pin set) and has not returned fails
  - **Blocked on:** the fork register, the pin mechanisms and the expiry windows are consuming-project DATA (§11.4.35); this governance repo pins no dependency to a fork, so there is no register to read
  - **Golden-FALSE:** a project with no fork pins; a terminal row with no expiry
  - **Paired §1.1 mutation:** a fork pin with no register row, a pin carrying two fixes with a row for only one, a row missing a clause (F) field (fix or revert commits included), an open row (`forked` included) past its expiry with no decision, or an unjustified pin still on the fork; the gate MUST FAIL

- **OWED-GATE-210** — `CM-UPSTREAM-FORK-RETURN-PROVEN`
  - **Must assert:** (per §11.4.305(D)) a row closed `returned-to-mainstream` cites, as its DECIDING evidence, a GREEN re-run of the original §11.4.292(E) reproduction and of the §11.4.135 guard on the mainstream pin; the platform merge state, `git merge-base --is-ancestor` and `git cherry` are recorded as supporting signals only; the return basis is `our-change-merged` or `fixed-upstream-differently` (GREEN with a failing ancestry check; a return basis, never a lifecycle state); a RED re-run for any row of the pin set keeps the pin on the fork; a row closed while its upstream contribution still reads `open`, `review-open`, `patch-posted`, `changes-requested` or `stale` fails (it is withdrawn and read back `closed-unmerged` first); a return decided without the re-run of every row of the pin set, whatever its lifecycle state, fails; a return that changes the state of a row already in a terminal state, other than a released `operator-retained-fork` row, fails; a pin that carries an `operator-replaced-dependency` or `operator-workaround` row fails until it is moved to a fork commit that contains a revert commit of the row (an integrity defect, no longer a refusal with no way out); a RED re-run of a `returned-to-mainstream` row that does not reopen the row in state `fork-pinned` with its recurrence-linked tracked item (§11.4.214) fails; a pin with no `operator-retained-fork` row whose candidate mainstream ref re-runs GREEN for every row of its pin set but that is still on the fork fails
  - **Blocked on:** needs a live hosting-platform read-back and a real fork pin, neither present in this governance repo
  - **Golden-FALSE:** a row still `fork-pinned` with its upstream contribution open; a row closed `returned-to-mainstream` with return basis `fixed-upstream-differently`, a GREEN re-run, a failing ancestry check and its withdrawn contribution read back `closed-unmerged`
  - **Paired §1.1 mutation:** closing a row on an ancestry check alone, without the re-run evidence, closing it while its contribution still reads open, or returning a pin that still carries an `operator-workaround` row; the gate MUST FAIL

- **OWED-GATE-211** — `CM-UPSTREAM-FORK-NO-SILENT-PERMANENT`
  - **Must assert:** (per §11.4.305(E)) a register row in an open lifecycle state past its expiry (`forked` included), or whose upstream contribution reads `closed-unmerged` or `stale` with no §11.4.305(D) return, or has been read back `unreadable` past the declared unreadable window, carries a recorded operator decision naming one of the four §11.4.305(E) outcomes and what happens to a still-open or `unreadable` contribution (withdrawn and read back `closed-unmerged`; recorded `abandoned-unreadable`, its branch retiring after its `+` commits are bundled; or kept open under a tracked item that owns the contribution branch); a project with register rows declares its expiry, stale and unreadable windows (else the clause (E) CONFIG ERROR); an escalation about the contribution of a row already in a terminal state is branch-only (it neither changes the row's state nor offers decisions (1) to (4)); a decision (3) that leaves an open or `operator-retained-fork` row of the same dependency open fails; a decision (4) that leaves a pin carrying the row, or has no GREEN re-run of the original reproduction with the workaround, fails
  - **Blocked on:** the register, the windows and the decision records are consuming-project DATA; this repo has no fork pin
  - **Golden-FALSE:** a terminal row with no expiry; an unexpired fork pin with an open contribution; a contribution `closed-unmerged` because upstream fixed the defect another way, whose row returned to mainstream under §11.4.305(D) with a GREEN re-run and no decision
  - **Paired §1.1 mutation:** an expiry passing with no decision record (a row still `forked` included), a contribution `unreadable` past the window with no decision, a decision (3) that leaves a row of the dependency open, or the declared windows deleted; the gate MUST FAIL

- **OWED-GATE-212** — `CM-UPSTREAM-CONTRIBUTION-READBACK`
  - **Must assert:** (per §11.4.305(B)/(C)/(F) and the §11.4.302(E) amendment note of 2026-12-07) every contribution branch in a fork, and every register row whose recorded contribution state is `open`, `review-open`, `patch-posted` or `changes-requested`, names a contribution URL on the declared channel (`fork-pull-request`, `review-ref` or `mailing-list-patch`) and is read back from the hosting platform or list archive within the declared cadence; a contribution branch whose contribution has been read back `unreadable` past the declared unreadable window with no §11.4.305(E) decision recording it `abandoned-unreadable`, or reads `merged` or `closed-unmerged` while the row's recorded contribution state is still one of those four, fails; an unreadable read-back is recorded `unreadable`, never `merged`; a row in lifecycle state `upstream-pr-prepared` (no contribution opened yet) appears in the latest §11.4.97 progress report
  - **Blocked on:** the read-back needs the upstream hosting platform or list archive and the declared contribution account, which are consuming-project DATA (§11.4.35); this governance repo has no fork and no contribution. Until it lands, a contribution branch run through `scripts/sync/verify_unmerged_have_prs.sh` on a fork is recorded with the instrument's existing `--exempt` row, which is a recorded disposition, not this read-back
  - **Golden-FALSE:** a project with no fork pins; a row whose read-back is fresh and matches
  - **Paired §1.1 mutation:** a row recording `merged` while the read-back says open or is unreadable; the gate MUST FAIL

### Follow-up: duplicate deferral IDs accepted by the ledger ratchet (recorded 2026-10-28, not a gate)

The independent review of §11.4.291 (round 2) found that `scripts/gates/cm_gate_ledger_ratchet.sh` does not refuse two rows of `gate_ledger_deferrals.tsv` that carry the same `OWED-GATE-NNN` id: the reviewer's mutant M4 (a duplicated deferral id) survived the ratchet's mutation test. Not fixed in that change and no gate name is minted for it here (minting one would add a named gate to the corpus without its seam, §11.4.227(A)). The round-2 review of the fix also found that a renumbered deferral id (reviewer mutant N3: a row's `OWED-GATE-NNN` changed to another value) is not refused either, and neither is a swap of two existing ids (reviewer mutant P4: the ids of `OWED-GATE-165` and `OWED-GATE-166` exchanged between their rows). Owed work: make the ratchet FAIL on a duplicated deferral id, on a duplicated gate name and on a deferral id that changed for an existing gate name without a recorded renumbering, add M4, N3 and P4 to `cm_gate_ledger_ratchet_mutation_test.sh` as killed mutants, and keep a golden-FALSE with all ids unique and stable. The round-4 review also found that the contract text of a deferral row is not checked against the gate wording in its anchor (reviewer mutant Q4: a TSV contract edited away from the anchor's FAIL/golden-FALSE wording survived every gate); owed work: a check that a deferral row's contract still matches its anchor's recommended-gate text, with Q4 added as a killed mutant beside M4, N3 and P4. Tracked as a follow-up of the §11.4.291 change, per §11.4.197.

### Follow-up: a recovered `stopping` set can stay running with no owner (recorded 2026-10-28, round-4 review U1, not a gate)

The round-4 review of §11.4.291 (commit 0e45906) returned GO with follow-ups. Finding U1 (LOW, source-defect, tracked): when the clause (J)(3) recovery clears a `stopping` mark and the unit is still running, a constitution-started model can be left with ZERO leases and nobody who will stop it; it keeps using host memory until the operator notices. Fix direction (not decided, not landed): either the recovering session retries the stop itself as the new last holder after the (D)(2) hold window, or the recovered set is handed to the clause (G) idle-stop timeout ("when idle past a consumer-declared timeout") so the existing idle path stops it. When fixed, the OWED-GATE-168 contract gains the case "a recovered, running, constitution-started, zero-lease set is stopped by the chosen path", with a paired §1.1 mutation that leaves it running. Landed per the operator's review-budget policy (small leftovers at round 5: land and document). Tracked per §11.4.197.

### v74 / P4 — the 19 anchor-level silent-debt anchors (registered 2026-12-05)

The v74 P2 audit (`docs/mission/v74/P2_anchor_enforcement_gap.md`) measured 19 anchors that NAME no gate token at all, so the §11.4.227(A) ledger — which binds named TOKENS — could not see them: §11.4.1, .2, .4, .7, .8, .9, .11, .13, .14, .15, .25, .29, .32, .38, .39, .72, .79, .80, .83. Each was re-decided honestly in `docs/mission/v74/P4_silent_debt_anchors.md`: seven are ALREADY COVERED under a different name and are now MAPPED (not re-minted), one is implemented with this change, and the ten below are genuine deferrals — each registered here AND in `scripts/gates/gate_ledger_deferrals.tsv` on its own new tracked id (deliberately NOT piled onto `OWED-GATE-191`/`OWED-GATE-192`, which already carry 402 of the 584 rows). The map that makes all nineteen verdicts machine-checked is `scripts/gates/anchor_seam_coverage.tsv`, enforced by `scripts/gates/cm_anchor_seam_coverage.sh` with its paired mutation test.

- **OWED-GATE-199** — `CM-RECORDED-EVIDENCE-INFRA-PRESENT` (§11.4.2)
  - **Must assert:** a PASS on a declared user-visible feature carries a time-synchronised recording of the screen the user would see, a structured action-timeline emission at every user-visible transition, and an analyzer finding matched against that timeline
  - **Blocked on:** the recording wrapper, timeline emitter and analyzer are device-and-media harness surfaces; measured 2026-12-05 this governance repo ships no timeline emitter and no recording wrapper, and the analyzer-trust half IS implemented as `CM-EVIDENCE-ANALYZER-SELF-VALIDATED`, which cannot assert a recording exists
  - **Golden-FALSE:** a project declaring no user-visible media surface
  - **Paired §1.1 mutation:** the timeline event matched to a recorded PASS stripped, or a PASS accepted whose analyzer findings match no timeline event; the gate MUST FAIL

- **OWED-GATE-200** — `CM-TEST-CYCLE-INTERRUPT-DISCIPLINE` (§11.4.4)
  - **Must assert:** a cycle that hits a freshly discovered defect STOPS and is recorded as contaminated, and the next cycle is a from-clean-baseline rerun (steps 6–8), never a partial rerun
  - **Blocked on:** the constitution ships no device test-cycle runner — measured 2026-12-05 `scripts/fastcycle` is a replay/efficiency bench with no cycle-abort record — so no cycle artefact exists to assert against; the four-layer leg is owned by `CM-GUARD-VERDICT-MACHINE-WRITTEN` (OWED-GATE-192) and the full-retest leg by `scripts/full_suite/run_full_suite.sh` (§11.4.40)
  - **Golden-FALSE:** a cycle that discovers nothing
  - **Paired §1.1 mutation:** a cycle continuing past a discovered defect and reporting green, or a "full rerun" skipping a target; the gate MUST FAIL

- **OWED-GATE-201** — `CM-FIX-CITES-RESEARCH-SOURCE` (§11.4.8)
  - **Must assert:** every non-trivial fix's commit message or tracker entry cites at least one external research source, or carries the literal `NO external solution found — original work`
  - **Blocked on:** meaningful only at a commit-range or pull-request seam, and no seam carries a citation field yet; measured 2026-12-05 the tracked corpus contains ZERO occurrences of the mandated literal, so a history-wide gate lands RED rather than green; the seam is owed with the §11.4.293 commit-trailer family (`CM-COMMIT-NAMES-ROADMAP-ITEM`, OWED-GATE-175)
  - **Golden-FALSE:** a documentation-only commit
  - **Paired §1.1 mutation:** a fix commit with neither a source citation nor the mandated literal; the gate MUST FAIL

- **OWED-GATE-202** — `CM-FILE-LAYOUT-CANONICAL` (§11.4.11)
  - **Must assert:** no tracked file sits at the repository root outside a declared allowlist (governance trinity, their exports, declared tool/config manifests), and no log or forensic artefact is tracked inside a working source tree
  - **Blocked on:** the gate would land RED today — measured 2026-12-05 a tracked 20,338,618-byte ImageMagick PostScript file named `re` sits at the repository root (commit `d602abed`), and the pattern-based §11.4.30 / CONST-053 audit misses it because it carries no forbidden extension; relocating or removing that artefact is a separate removal decision (§11.4.122)
  - **Golden-FALSE:** a repository whose root holds only allowlisted files
  - **Paired §1.1 mutation:** a stray rendered artefact added at the root; the gate MUST FAIL

- **OWED-GATE-203** — `CM-SINK-SIDE-EVIDENCE-CONSUMED` (§11.4.13)
  - **Must assert:** every test asserting end-to-end delivery consumes the downstream consumer's own introspection report, identity-verified (MAC/serial/UUID) and cross-referenced with on-source state at a matching wall-clock instant, with an unreachable sink recorded as SKIP and never FAIL
  - **Blocked on:** needs a real downstream consumer with a reachable introspection API; this governance repo declares no such topology and ships no sink probe
  - **Golden-FALSE:** a project declaring no downstream sink
  - **Paired §1.1 mutation:** a delivery PASS supported only by the on-source view, or a sink report consumed without identity verification; the gate MUST FAIL

- **OWED-GATE-204** — `CM-TEST-CLEANUP-TRAP-EXIT` (§11.4.14)
  - **Must assert:** every test that starts a playback, capture or background process carries cleanup on EVERY exit path (`trap … EXIT` / try-finally), verifies the cleanup with positive evidence, and the orchestrator's between-test sanity check blames the leaker
  - **Blocked on:** a hard gate would land RED today — measured 2026-12-05 over the first 400 tracked test scripts, 320 launch a background process and 115 of those carry no `trap … EXIT`; the honest landing shape is a monotone-decreasing ratchet over that measured baseline (§11.4.135 pattern)
  - **Golden-FALSE:** a test that starts nothing
  - **Paired §1.1 mutation:** a background process with no exit-path cleanup, or an orphaned capture left on the target; the gate MUST FAIL

- **OWED-GATE-205** — `CM-FEATURE-COVERAGE-LEDGER-PRESENT` (§11.4.25)
  - **Must assert:** the project publishes a coverage ledger keyed feature × platform × invariant-1..6 × status, regenerated at the release-gate sweep, in which every UNCONFIRMED/PENDING/BLOCKED cell cites a tracked item and no row silently omits a declared platform
  - **Blocked on:** the feature inventory, platform inventory and invariant evidence are consuming-project DATA (§11.4.35); the claim-keyed complement that IS implemented (`CM-CLAIM-REALITY-LEDGER-COMPLETE`, `CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`) is keyed on ADVERTISED capabilities, not shipped features, and cannot substitute
  - **Golden-FALSE:** a project declaring no shipped feature
  - **Paired §1.1 mutation:** a ledger row omitting a declared platform, or a gap cell with no tracked id; the gate MUST FAIL

- **OWED-GATE-206** — `CM-ARTIFACT-ASSET-OPENED-AND-VERIFIED` (§11.4.38)
  - **Must assert:** the challenge for each user-distributable artifact type OPENS the produced artifact and emits a per-asset PASS/FAIL line proving the entry exists in the package listing, is non-degenerate (size floor or format validation), and walks any indirection chain to the final rendered resource
  - **Blocked on:** needs a produced installable artifact and a declared asset-tier set; this governance repo produces no package, bundle, installer or image and declares no density/icon tiers; `CM-DOCS-COMPOSITE-SYNC` export freshness proves a document export was regenerated, never that a packaged icon resolves
  - **Golden-FALSE:** a project declaring no installable artifact
  - **Paired §1.1 mutation:** an artifact whose declared icon is stripped or zero-length passing because only source files were checked; the gate MUST FAIL

- **OWED-GATE-207** — `CM-FEATURE-ON-DEVICE-SCENARIO-PRESENT` (§11.4.39)
  - **Must assert:** a feature-coverage scenario bank exists whose non-retired scenario count is at least the user-facing feature count in the coverage matrix, every scenario carries an `evidence_type` assertion and an `evidence_required` step, no prior scenario was deleted (retirement is marked, not removed), and every non-retired scenario re-ran and PASSed on the current release candidate
  - **Blocked on:** the banks, matrix and device topology are a HelixQA consuming project's DATA; this governance repo ships no banks directory, no feature-coverage matrix and no device target
  - **Golden-FALSE:** a project declaring no device platform
  - **Paired §1.1 mutation:** a new feature with no scenario, a deleted scenario, or a scenario authored but never re-run; the gate MUST FAIL

- **OWED-GATE-208** — `CM-AUDIO-FIX-PRIORITY-DISPATCH` (§11.4.72)
  - **Must assert:** when the conductor faces a choice between an audio fix and a non-audio task on the same serial resource, the audio fix was dispatched first, recorded with the competing task named
  - **Blocked on:** orders a serial dispatch queue this tree does not own — no queue artefact exists to assert an ordering against, and a gate over a plan rather than a product is a proxy-signal guard, which §11.4.201 forbids; the priority order is already carried by §11.4.42's selection step and checked in review
  - **Golden-FALSE:** a working set with no audio item
  - **Paired §1.1 mutation:** a non-audio item dispatched ahead of a ready audio fix on the same serial resource; the gate MUST FAIL

## OWED-GATE-191 — §11.4.* propagation gates with no generated wrapper (137 gates)

**Type:** Task · **Status:** Queued · **Found:** 2026-12-04 by the §11.4.227 ledger
(`scripts/gates/gate_ledger.sh generate scripts/gates …`), which reported 719 named gates, 176 implemented,
157 registered deferrals and 403 with NEITHER.

Every gate named `CM-COVENANT-114-NNN-PROPAGATION` asserts that anchor §11.4.NNN is present as exactly one
block in every governance file. 110 of them already have a generated wrapper (`scripts/gates/
cm_covenant_114_NNN_propagation.sh`) and its paired mutation test; these 137 do not.

**Why this is registered rather than implemented silently:** generating 137 wrappers in one pass
without running each against its anchor would create 137 gates that have never been observed to FAIL,
which §11.4.115(F) calls unvalidated instrumentation. The remediation is mechanical and must be proven per
gate.

**Acceptance:** for each name below, a `scripts/gates/cm_covenant_114_NNN_propagation.sh` that exits 0 when
the anchor block is present exactly once in every governance file, a paired `_mutation_test.sh` that strips
the block and MUST make the gate FAIL, and a ledger row moving from DEFERRED to IMPLEMENTED. As each lands,
delete its row from `scripts/gates/gate_ledger_deferrals.tsv`; the ratchet baseline may then fall.

<details><summary>Catalogue (137 gates)</summary>

- `CM-COVENANT-114-101-PROPAGATION`
- `CM-COVENANT-114-102-PROPAGATION`
- `CM-COVENANT-114-103-PROPAGATION`
- `CM-COVENANT-114-104-PROPAGATION`
- `CM-COVENANT-114-105-PROPAGATION`
- `CM-COVENANT-114-106-PROPAGATION`
- `CM-COVENANT-114-107-PROPAGATION`
- `CM-COVENANT-114-108-PROPAGATION`
- `CM-COVENANT-114-110-PROPAGATION`
- `CM-COVENANT-114-111-PROPAGATION`
- `CM-COVENANT-114-112-PROPAGATION`
- `CM-COVENANT-114-113-PROPAGATION`
- `CM-COVENANT-114-114-PROPAGATION`
- `CM-COVENANT-114-115-PROPAGATION`
- `CM-COVENANT-114-116-PROPAGATION`
- `CM-COVENANT-114-117-PROPAGATION`
- `CM-COVENANT-114-118-PROPAGATION`
- `CM-COVENANT-114-119-PROPAGATION`
- `CM-COVENANT-114-120-PROPAGATION`
- `CM-COVENANT-114-121-PROPAGATION`
- `CM-COVENANT-114-122-PROPAGATION`
- `CM-COVENANT-114-123-PROPAGATION`
- `CM-COVENANT-114-124-PROPAGATION`
- `CM-COVENANT-114-125-PROPAGATION`
- `CM-COVENANT-114-126-PROPAGATION`
- `CM-COVENANT-114-127-PROPAGATION`
- `CM-COVENANT-114-128-PROPAGATION`
- `CM-COVENANT-114-129-PROPAGATION`
- `CM-COVENANT-114-130-PROPAGATION`
- `CM-COVENANT-114-131-PROPAGATION`
- `CM-COVENANT-114-132-PROPAGATION`
- `CM-COVENANT-114-133-PROPAGATION`
- `CM-COVENANT-114-134-PROPAGATION`
- `CM-COVENANT-114-135-PROPAGATION`
- `CM-COVENANT-114-136-PROPAGATION`
- `CM-COVENANT-114-137-PROPAGATION`
- `CM-COVENANT-114-138-PROPAGATION`
- `CM-COVENANT-114-139-PROPAGATION`
- `CM-COVENANT-114-140-PROPAGATION`
- `CM-COVENANT-114-141-PROPAGATION`
- `CM-COVENANT-114-142-PROPAGATION`
- `CM-COVENANT-114-143-PROPAGATION`
- `CM-COVENANT-114-144-PROPAGATION`
- `CM-COVENANT-114-145-PROPAGATION`
- `CM-COVENANT-114-146-PROPAGATION`
- `CM-COVENANT-114-147-PROPAGATION`
- `CM-COVENANT-114-148-PROPAGATION`
- `CM-COVENANT-114-149-PROPAGATION`
- `CM-COVENANT-114-150-PROPAGATION`
- `CM-COVENANT-114-151-PROPAGATION`
- `CM-COVENANT-114-152-PROPAGATION`
- `CM-COVENANT-114-153-PROPAGATION`
- `CM-COVENANT-114-154-PROPAGATION`
- `CM-COVENANT-114-155-PROPAGATION`
- `CM-COVENANT-114-156-PROPAGATION`
- `CM-COVENANT-114-157-PROPAGATION`
- `CM-COVENANT-114-158-PROPAGATION`
- `CM-COVENANT-114-159-PROPAGATION`
- `CM-COVENANT-114-160-PROPAGATION`
- `CM-COVENANT-114-161-PROPAGATION`
- `CM-COVENANT-114-163`
- `CM-COVENANT-114-163-PROPAGATION`
- `CM-COVENANT-114-164-PROPAGATION`
- `CM-COVENANT-114-165-PROPAGATION`
- `CM-COVENANT-114-166-PROPAGATION`
- `CM-COVENANT-114-168-PROPAGATION`
- `CM-COVENANT-114-169-PROPAGATION`
- `CM-COVENANT-114-16-PROPAGATION`
- `CM-COVENANT-114-170-PROPAGATION`
- `CM-COVENANT-114-171-PROPAGATION`
- `CM-COVENANT-114-172-PROPAGATION`
- `CM-COVENANT-114-173-PROPAGATION`
- `CM-COVENANT-114-174-PROPAGATION`
- `CM-COVENANT-114-177`
- `CM-COVENANT-114-177-PROPAGATION`
- `CM-COVENANT-114-178-PROPAGATION`
- `CM-COVENANT-114-179-PROPAGATION`
- `CM-COVENANT-114-180-PROPAGATION`
- `CM-COVENANT-114-181-PROPAGATION`
- `CM-COVENANT-114-182-PROPAGATION`
- `CM-COVENANT-114-183-PROPAGATION`
- `CM-COVENANT-114-184-PROPAGATION`
- `CM-COVENANT-114-185-PROPAGATION`
- `CM-COVENANT-114-186-PROPAGATION`
- `CM-COVENANT-114-188-PROPAGATION`
- `CM-COVENANT-114-189-PROPAGATION`
- `CM-COVENANT-114-194-PROPAGATION`
- `CM-COVENANT-114-19-PROPAGATION`
- `CM-COVENANT-114-214`
- `CM-COVENANT-114-216`
- `CM-COVENANT-114-21-PROPAGATION`
- `CM-COVENANT-114-230`
- `CM-COVENANT-114-40-PROPAGATION`
- `CM-COVENANT-114-42-PROPAGATION`
- `CM-COVENANT-114-43-PROPAGATION`
- `CM-COVENANT-114-44-PROPAGATION`
- `CM-COVENANT-114-45-PROPAGATION`
- `CM-COVENANT-114-46-PROPAGATION`
- `CM-COVENANT-114-47-PROPAGATION`
- `CM-COVENANT-114-48-PROPAGATION`
- `CM-COVENANT-114-49-PROPAGATION`
- `CM-COVENANT-114-50`
- `CM-COVENANT-114-50-PROPAGATION`
- `CM-COVENANT-114-51-PROPAGATION`
- `CM-COVENANT-114-52-PROPAGATION`
- `CM-COVENANT-114-53-PROPAGATION`
- `CM-COVENANT-114-54-PROPAGATION`
- `CM-COVENANT-114-55-PROPAGATION`
- `CM-COVENANT-114-56-PROPAGATION`
- `CM-COVENANT-114-57-PROPAGATION`
- `CM-COVENANT-114-58-PROPAGATION`
- `CM-COVENANT-114-60-PROPAGATION`
- `CM-COVENANT-114-63-PROPAGATION`
- `CM-COVENANT-114-65-PROPAGATION`
- `CM-COVENANT-114-66-PROPAGATION`
- `CM-COVENANT-114-67-PROPAGATION`
- `CM-COVENANT-114-68-PROPAGATION`
- `CM-COVENANT-114-69-PROPAGATION`
- `CM-COVENANT-114-70-SUBAGENT-DEFAULT-PROPAGATION`
- `CM-COVENANT-114-71-PROPAGATION`
- `CM-COVENANT-114-75-PROPAGATION`
- `CM-COVENANT-114-87-PROPAGATION`
- `CM-COVENANT-114-88-PROPAGATION`
- `CM-COVENANT-114-89-PROPAGATION`
- `CM-COVENANT-114-90-PROPAGATION`
- `CM-COVENANT-114-92-PROPAGATION`
- `CM-COVENANT-114-93-PROPAGATION`
- `CM-COVENANT-114-94-PROPAGATION`
- `CM-COVENANT-114-95-PROPAGATION`
- `CM-COVENANT-114-96-PROPAGATION`
- `CM-COVENANT-114-97-PROPAGATION`
- `CM-COVENANT-114-98-PROPAGATION`
- `CM-COVENANT-114-99-PROPAGATION`
- `CM-COVENANT-114-N-PROPAGATION`
- `CM-COVENANT-12-11-PROPAGATION`
- `CM-COVENANT-12-12-PROPAGATION`
- `CM-COVENANT-PROPAGATION`

</details>

## OWED-GATE-192 — named gates with no executable seam (266 gates)

> **Amendment 2026-12-05 (CON-675).** `CM-AF-FIREBASE-REVIEW-CADENCE` has LANDED and left
> `gate_ledger_deferrals.tsv`: `scripts/firebase/review_round.sh` is the §11.4.47 review pass (seven
> stages, the three-tier dedup, the severity table, a documented fetch seam, and an honest
> closed-reason SKIP when the project/credential/seam are absent), and
> `scripts/gates/cm_firebase_review_cadence.sh` is the gate that asserts it exists, is complete, is
> behaviourally proven and satisfies the trigger's freshness window — wired into
> `scripts/post_update_hook.sh` STEP 5b. Paired §1.1 mutation:
> `scripts/gates/cm_firebase_review_cadence_mutation_test.sh`, 13 arms.
> `CM-AF-FIREBASE-ISSUE-XREF` remains owed (it asserts the tracker's own Firebase metadata fields and
> needs a tracker corpus to assert against); its deferral row is unchanged, so the remaining count
> below is 265 for THIS registry section.

**Type:** Task · **Status:** Queued · **Found:** 2026-12-04 (same ledger run).

These are named in the governance corpus (`Constitution.md`, `AGENTS.md`, their archives) but have neither an
executable implementation nor a registered deferral. They were INVISIBLE debt: the ledger's monotone ratchet
passed only because its baseline (394) sat ABOVE the true count (403), so it could detect an
increase but never expose the standing backlog. They are registered here so the debt is visible, owned and
auditable, and so the baseline can be lowered to 0 — after which ANY new unregistered name fails the ratchet
immediately (§11.4.227(A)).

**Why not implemented in bulk:** each of these names a distinct property that must be asserted against a real
source of truth. Implementing one without a detector that can genuinely FAIL is the bluff §11.4/§11.4.201
forbids, so each is a small, separate, test-first item.

**Acceptance (per gate):** a real detector, a passing run on the current tree, a paired §1.1 mutation that
makes it FAIL, and removal of its deferral row.

<details><summary>Catalogue (266 gates)</summary>

- `CM-AB-PASS-WITH-EVIDENCE-EVERYWHERE`
- `CM-ACTION-PREFIX-SYSTEM`
- `CM-AF-AUTONOMOUS-PATH-PER-FEATURE`
- `CM-AF-CLASSIFY-FIX-HELPER-EXISTS`
- `CM-AF-DUAL-APPROACH-COVERAGE`
- `CM-AF-FEATURE-COVERAGE-MATRIX`
- `CM-AF-FIREBASE-ISSUE-XREF`
- `CM-AF-FIREBASE-REVIEW-CADENCE`
- `CM-AF-INTEGRATION-STATUS-DOCS`
- `CM-AF-KINOPOISK-5-1-DUAL-COVERAGE`
- `CM-AF-LIVE-ADB-FIRST-COMMIT-MARKER`
- `CM-AF-RECENT-WORK-VALIDATION-GATE`
- `CM-AF-RELIABILITY-CHECK`
- `CM-AF-RELIABILITY-CHECK-WIRED`
- `CM-AF-UI-DRIVEN`
- `CM-AF-UI-DRIVEN-VIDEO-COVERAGE`
- `CM-AF-VALIDATION-ARTIFACT-FILE`
- `CM-ALIAS-PRIORITY-LIMIT-TRACKING`
- `CM-ANCHOR-BLOCK-INTEGRITY`
- `CM-ANTI-FORGETTING-ENFORCEMENT`
- `CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT`
- `CM-ANTIMESS-INVARIANT-CATALOGUE`
- `CM-ANTIMESS-LEVEL-TRIGGERED-LOOP`
- `CM-ANTIMESS-LOOP-IS-A-GUARD`
- `CM-ANTIMESS-RECONCILE-OR-REFUSE`
- `CM-ANTIMESS-SAGA-FORWARD-NO-LOSS`
- `CM-ATM-TICKET-IDS-COMPLETE`
- `CM-ATM-TICKET-IDS-MONOTONIC`
- `CM-ATM-TICKET-IDS-UNIQUE`
- `CM-AUTONOMOUS-FRAMEWORK-SYNC-CHANNEL`
- `CM-AV-LIVENESS-NO-FROZEN-FRAME`
- `CM-BACKGROUND-PUSH-WIRED`
- `CM-BACKGROUND-TEST-EXECUTION-WIRED`
- `CM-BINDING-DOC-IN-REPO`
- `CM-BLOCKED-UNBLOCK-CHOICES`
- `CM-BRANCH-NAME-CONSISTENCY`
- `CM-BRANCH-TAXONOMY-CLASS`
- `CM-BUILDGRAPH-DRYRUN-WIRED`
- `CM-BUILD-RESOURCE-STATS-TRACKER`
- `CM-CENSUS-CONTROL-NEEDLED`
- `CM-CHANGE-IMPACT-CLASH-DETECTOR`
- `CM-CI-WORKFLOW-PRESENT`
- `CM-CLEAN-ARTIFACT-RUNTIME-SIGNATURE`
- `CM-CLOSURE`
- `CM-CODEGRAPH-WIRED`
- `CM-CODE-REVIEW-GATE-BEFORE-BUILD`
- `CM-CODE-REVIEW-ITERATE-UNTIL-GO`
- `CM-CODE-REVIEW-OPUS-XHIGH`
- `CM-COMMIT-ALL-SIBLING-CHECK`
- `CM-COMMIT-DOCS-EXISTS`
- `CM-CONSTITUTION-AUTO-PROPAGATION`
- `CM-CONSTITUTION-EXTENSIONS-AUTO-WIRED`
- `CM-CONTAINERIZED-DISTRIBUTED-BUILD`
- `CM-CONTAINERS-USED`
- `CM-CONTINUATION-DOC-INSYNC`
- `CM-CONTINUOUS-MULTITRACK-BACKFILL`
- `CM-COVERAGE-COMPLETENESS-GATE`
- `CM-COVERAGE-FLOOR`
- `CM-CRASHED-AGENT-RESPAWN-TRACKED`
- `CM-CRASHLYTICS-ISSUE-FULLY-COVERED`
- `CM-CROSS-PLATFORM-PARITY`
- `CM-CV-OCR-PIXEL-ORACLE-FALLBACK`
- `CM-DEAD-CODE-INVESTIGATE-BEFORE-REMOVE`
- `CM-DEEP-RESEARCH-PER-ISSUE`
- `CM-DEFAULT-MECHANISMS-ALWAYS-ON`
- `CM-DEPLOY-TARGET-ISOLATED-AND-VERIFIED`
- `CM-DESIGN-DOC-PROVENANCE-MARKERS`
- `CM-DESIGN-EXPORT-WAVE-COMPLETE`
- `CM-DESIGN-LIBRARY-LIVING-CATALOGUE`
- `CM-DESIGN-TOKEN-SINGLE-SOURCE`
- `CM-DEVICE-AVAILABILITY-FOLLOWED`
- `CM-DEVICE-RECORDING-ALWAYS-ON`
- `CM-DIARY-PASS-REQUIRES-EVIDENCE`
- `CM-DISCOVERY-COVERAGE-ENUMERATED`
- `CM-DOC-COLOR-GROUPING-DISCIPLINE`
- `CM-DOC-INTEGRITY-VALIDATION`
- `CM-DOC-REVISION-HEADER-PRESENT`
- `CM-DOCS-COMPOSITE-SYNC`
- `CM-DOCS-EXPORT-SYNC`
- `CM-EVERY-CHANGE-REVIEWED`
- `CM-EVIDENCE-CLASS-AT-CLOSURE`
- `CM-EXACT-REPRO-SEQUENCE`
- `CM-EXHAUSTIVE-REVIEW-ALL-SCENARIOS`
- `CM-EXPORTED-DOC-VISUALLY-VALIDATED`
- `CM-EXTENSION-CATALOG-DOCUMENTED`
- `CM-EXTENSION-PER-PLATFORM-COMPAT`
- `CM-EXTENSION-SOURCE-TRACKED`
- `CM-EXTRACTED-TOOL-DOCUMENTED-AND-TESTED`
- `CM-FAN-OUT-SUBAGENTS-DEFAULT`
- `CM-FEATURE-STATUS-COMPLETE`
- `CM-FEATURE-STATUS-VIDEO-CONFIRMED`
- `CM-FEATURE-WORKSTREAM-COW-CLONE`
- `CM-FEATURE-WORKSTREAM-NO-MERGE-UNTIL-APPROVED`
- `CM-FEATURE-WORKSTREAM-SUBMODULE-CASCADE`
- `CM-FEATURE-WORKSTREAM-TRUNK-SYNC-CADENCE`
- `CM-FETCH-BEFORE-EDIT-AUDIT`
- `CM-FIXED-COLUMN-ALIGNMENT`
- `CM-FIXED-SUMMARY-SYNC`
- `CM-FIX-FIRST-AFTER-REDEPLOY`
- `CM-FORCE-PUSH-MERGE-FIRST`
- `CM-FULL-SUITE-RETEST-MANDATE`
- `CM-GATE-RECONCILED-NOT-FAKE-PASSED`
- `CM-GEMINI-MD-LOCKSTEP`
- `CM-GIT-HOOKS-INSTALL-SCRIPT`
- `CM-GIT-HOOKS-SOURCE-DIR`
- `CM-GITIGNORE-PRECOMMIT-AUDIT`
- `CM-GITIGNORE-REGEN-MECHANISM`
- `CM-GITLEAKS-INSTALLED`
- `CM-GIT-STREAMS-OWN-COMMON-DIR`
- `CM-GUARD-ASSERTS-REAL-CONDITION`
- `CM-GUARD-FRESHNESS-SCHEDULER`
- `CM-GUARD-VERDICT-MACHINE-WRITTEN`
- `CM-HANDOFF-RESUMPTION-PROMPT-PRESENT`
- `CM-HAWKSCAN-SCAFFOLDED`
- `CM-HOST-RENDERED-UI-VISUAL-PROOF`
- `CM-HUGE-BLOCKER-FULL-RESTART`
- `CM-HUMAN-READABLE-DESCRIPTION`
- `CM-IDLE-TIME-AUDIT`
- `CM-IMPACT-RESEARCH-PER-CHANGE`
- `CM-INDEPENDENT-VERIFICATION-AGENT`
- `CM-INTENSIVE-RECORDING-COVERAGE`
- `CM-INTERACTIVE-SCOPE-NOT-QUOTA-STARVED`
- `CM-ISSUES-SUMMARY-SYNC`
- `CM-ITEM-COMPREHENSIVE-DESCRIPTION`
- `CM-ITEM-INTEGRITY-STATUS-TYPE-ID`
- `CM-ITEM-OBSOLETE-DETAILS`
- `CM-ITEM-OPERATOR-BLOCKED-DETAILS`
- `CM-ITERATION-SPEEDUP-DISCIPLINE`
- `CM-LIVE-TASK-TRACKER-IN-SYNC`
- `CM-LONGOP-LIVENESS-HEARTBEAT`
- `CM-LONGOP-OWNERSHIP-HANDOFF-ON-STOP`
- `CM-LONGOP-REGISTRY-SINGLE-SOURCE`
- `CM-LONGOP-SAFE-REAP-PROVEN-STALE`
- `CM-LONGOP-SINGLE-OWNER-PER-PURPOSE`
- `CM-MANDATORY-TEST-TYPES-COVERED`
- `CM-MANUAL-QA-FINAL-CONFIRMATION`
- `CM-MAX-AGENTS-PER-TRACK`
- `CM-MAXRES-DYNAMIC-BUILD`
- `CM-MD-METADATA-PRESENT`
- `CM-MD-TOC-PARITY`
- `CM-MECHANICAL-WORK-EXTRACTED`
- `CM-MEDIA-VALIDATION-PIPELINE`
- `CM-MERGE-CONFLICT-OPUS-XHIGH`
- `CM-METRIC-VALIDATED-AGAINST-DONE`
- `CM-MODEL-TIER-LIGHTEST-CAPABLE`
- `CM-MOST-REOPENED-EXTRA-DEPTH-LIVE-TEST`
- `CM-MOTION-TOKEN-BOUND-REDUCED-FALLBACK`
- `CM-MULTI-PASS-EVALUATION-EVIDENCE`
- `CM-MULTITRACK-AUTOINSTALL-WIRED`
- `CM-MULTITRACK-BIND-ON-START`
- `CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT`
- `CM-MULTITRACK-FALLBACK-MONITOR`
- `CM-MULTITRACK-HEADLESS-SPAWN`
- `CM-MULTITRACK-RULER-SUPERVISOR`
- `CM-NO-ACTIVE-CI`
- `CM-NO-BLIND-TYPING`
- `CM-NO-COMMIT-DURING-ARTIFACT-WRITE`
- `CM-NO-FAIL-OPEN-SKIP`
- `CM-NO-FAKES-BEYOND-UNIT-TESTS`
- `CM-NO-FORCE-PUSH-ABSOLUTE`
- `CM-NO-GUESSING-MANDATE`
- `CM-NO-SILENT-COMPONENT-REMOVAL`
- `CM-NPROC-HEADROOM-CHECK`
- `CM-OBSOLETE-COLORIZER-WIRED`
- `CM-OPENDESIGN-BRAND-CONTRACT`
- `CM-OPEN-DESIGN-TOOLING-PRIMARY`
- `CM-OPERATOR-BLOCKED-SELF-RESOLUTION-AUDIT`
- `CM-OPERATOR-ESCAPE-BLUFF-AUDIT`
- `CM-ORCHESTRATION-CONSISTENCY-SWEEP`
- `CM-OWNED-SUBMODULE-DECOUPLING`
- `CM-OWNED-SUBMODULE-EQUAL-ENGINEERING`
- `CM-OWNED-SUBMODULE-LAYOUT`
- `CM-PARALLEL-DEVICE-WORKER-POOL`
- `CM-PARALLEL-WORK-AUDIT`
- `CM-PARALLEL-WORK-DURING-BUILD-AUDIT`
- `CM-PIPELINE-OVERLAP-VALIDATION`
- `CM-POSITIVE-SINK-EVIDENCE-PER-AUDIO-TEST`
- `CM-PRE-STORE-CREDENTIAL-AUDIT`
- `CM-PROCEDURES-DOCS-PRESENT`
- `CM-PROCESS-OWNERSHIP-VERIFIED`
- `CM-PWU-ANTI-BLUFF-COVERAGE`
- `CM-PWU-LOCK-HIERARCHY`
- `CM-PWU-MERGE-QUEUE-DISCIPLINE`
- `CM-PWU-PARALLEL-AGENT-LIMIT`
- `CM-QUOTA-THROTTLE-TELEMETRY`
- `CM-README-DOC-ENTRYPOINT-COMPLETE`
- `CM-README-DOC-LINK-FRESHNESS`
- `CM-README-DOC-LINK-ROWS-COMPLETE`
- `CM-README-DOC-LINK-SECTION-PRESENT`
- `CM-README-EXPORT-SYNC`
- `CM-READY-FOR-BUILD-VERDICT`
- `CM-REAL-CONTENT-PLAYBACK-TEST`
- `CM-RECORDING-CONTENT-READ-VERIFIED`
- `CM-RECORDING-PROJECT-NAME-PREFIX`
- `CM-RECURRENCE-LINKS-NOT-MINTS`
- `CM-RED-POLARITY-SWITCH-PRESENT`
- `CM-RED-PRECONDITION-DEFECT-TRACEABLE`
- `CM-REGRESSION-GUARD-REGISTERED`
- `CM-REGRESSION-GUARD-SUITE-WIRED`
- `CM-REGRESSION-ISOLATED-AGAINST-KNOWN-GOOD`
- `CM-REGULAR-MAIN-MERGE-INTO-FEATURE`
- `CM-RELEASE-VERDICT-COVERAGE`
- `CM-REOPENS-COL-IN-SUMMARIES`
- `CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO`
- `CM-REOPENS-DOC-REVISION-HEADER`
- `CM-REPRODUCE-FIRST-THEN-EXTEND`
- `CM-REQUEST-CAPTURE-HOOK-WIRED`
- `CM-RESEARCH-COMPLETION-TRACKED`
- `CM-RESOLVE-BY-NAME-NOT-INDEX`
- `CM-RISK-ORDERED-VALIDATION-PRIORITY`
- `CM-ROCK-SOLID-PROOF-OR-RESEARCH`
- `CM-ROOTLESS-CONTAINER-RUNTIME`
- `CM-RUNTIME-SIGNATURE-REGISTRY`
- `CM-SCREEN-CATALOGUE-FULL-IA`
- `CM-SCRIPT-DOCS-SYNC`
- `CM-SEMGREP-WIRED`
- `CM-SEPOLICY-NEVERALLOW-WIRED`
- `CM-SESSION-RESUMPTION-FILE-PRESENT`
- `CM-SHELL-EXEC-REDIRECTION-SCOPED`
- `CM-SINGLE-RESOURCE-OWNER-PARTITION`
- `CM-SINK-EVIDENCE-PER-FEATURE`
- `CM-SKILL-ACTIVATION-FAIL-SAFE`
- `CM-SKILL-PRUNE-PRESERVES-CONTENT`
- `CM-SKILL-SURFACE-BUDGET`
- `CM-SONARQUBE-CLI-INSTALLED`
- `CM-SPEC-VERSION-DISCIPLINE`
- `CM-STATUS-CUSTODY`
- `CM-STATUS-SUMMARY-REVISION-HEADER`
- `CM-STATUS-SUMMARY-TWO-AUDIENCE`
- `CM-SUBAGENT-DELEGATION-AUDIT`
- `CM-SUBMODULE-CATALOGUE-CHECK`
- `CM-SUBTITLE-CONTENT-CORRECTNESS-ORACLE`
- `CM-SUMMARY-CLARITY-DESCRIPTIONS`
- `CM-TARGET-HARDWARE-SAFETY`
- `CM-TEST-DIARY-SYNC`
- `CM-TEST-FIRST-ALL-WORK`
- `CM-TOKEN-EFFICIENCY`
- `CM-TOOLING-PROJECT-DECOUPLED`
- `CM-TRACKER-SYNC-IDEMPOTENT`
- `CM-TRACK-QUALIFIED-IDENTITY`
- `CM-TRIVY-INSTALLED`
- `CM-UNCOMPLETABLE-BLOCKER-ESCAPE`
- `CM-UNIVERSAL-MARKDOWN`
- `CM-UNIVERSAL-MARKDOWN-EXPORT`
- `CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC`
- `CM-UNIVERSAL-VS-PROJECT-CLASSIFICATION`
- `CM-VIDEO-REAL-JOURNEY-TEST`
- `CM-VISION-VERIFIED-RECORDING-BRIDGE`
- `CM-WEBSITE-OPENDESIGN-UNIQUE`
- `CM-WEBSITE-RESPONSIVE-PROVEN`
- `CM-WEBSITE-SEO-OPTIMIZED`
- `CM-WINDOW-SCOPED-FRESH-CORPUS-RECORDING`
- `CM-WINDOW-VIDEO-VALIDATED`
- `CM-WONT-FIX-STRUCTURAL-IMPOSSIBILITY`
- `CM-WORKABLE-ITEMS-DB-PRESENT`
- `CM-WORKABLE-ITEMS-DB-TRACKED`
- `CM-WORKABLE-ITEMS-MD-DB-IN-SYNC`
- `CM-WORK-TRACK-BINDING-ENFORCED`
- `CM-WRAPPER-STALE-LOCK-AUTO-REAP`
- `CM-ZAP-CONTAINER-AVAILABLE`

</details>


## R20 (2026-12-06) — five custody-store gates IMPLEMENTED, deferral rows removed

Landed with executable seams, paired §1.1 mutation tests (each **run**, `MUTATION-TEST: PASS`), a
`docs/scripts/<gate>.md` guide and a 7-column `config/constitution_rules_sweep.tsv` row; each produces
`VERDICT: PASS` on the live store `docs/custody.db` measured 2026-12-06:

- **OWED-GATE-091** — `CM-EVIDENCE-RECORDER-RECONCILED` — `scripts/gates/cm_evidence_recorder_reconciled.sh` (68 verdicts, 34 guards: PASS).
- **OWED-GATE-092** — `CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE` — `scripts/gates/cm_evidence_record_field_set_complete.sh` (PASS).
- **OWED-GATE-162** — `CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS` — `scripts/gates/cm_live_evidence_has_real_target_fields.sh` (60 runtime-class verdicts: PASS).
- **OWED-GATE-192** — `CM-GUARD-VERDICT-MACHINE-WRITTEN` — `scripts/gates/cm_guard_verdict_machine_written.sh` (structural refusal proven on a store copy: PASS).
- **OWED-GATE-192** — `CM-REGRESSION-GUARD-REGISTERED` — `scripts/gates/cm_regression_guard_registered.sh` (34 guards, all executable and observed: PASS).

Each carries a control needle (a planted violation per check through the same code path) so a null is
never read as cleanliness (§11.4.201(6)/(7)(b), §11.4.273). Honest boundaries are stated per gate in
its guide rather than implied: these gates prove record COMPLETENESS, REGISTRATION and STREAM
CONSISTENCY; they do not prove a verdict is TRUE, that the target was the intended one, or that the
artifact was read at run time — those stay with §11.4.200, §11.4.226 and the still-deferred
`CM-NO-STUB-IN-LIVE-EVIDENCE`.

## R21 (2026-12-07) — three gate names IMPLEMENTED, deferral rows removed

Landed with executable seams, paired §1.1 mutation tests (each **run**, `MUTATION-TEST: PASS`), a
`docs/scripts/<gate>.md` guide and a 7-column `config/constitution_rules_sweep.tsv` row; each produces
`VERDICT: PASS` on the live tree measured 2026-12-07:

- **OWED-GATE-192** — `CM-GIT-HOOKS-SOURCE-DIR` — `scripts/gates/cm_git_hooks_source_dir.sh` (22 tracked hook
  bodies, all parse-clean: PASS).
- **OWED-GATE-192** — `CM-DOC-INTEGRITY-VALIDATION` — `scripts/gates/cm_doc_integrity_validation.sh` (5,571
  in-scope tracked files, 0 conflict markers, 0 CRLF in executable source: PASS).
- **OWED-GATE-154** — `CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED` —
  `scripts/gates/cm_work_track_binding_hook_main_default_tested.sh` (both main-default assertions present with
  the right polarity: PASS).

Each carries control needles (§11.4.201(7)(b), §11.4.273) proving the instrument can see a planted positive
AND a planted negative through the same code path it uses on the real tree, and each keeps the honest
three-valued tail: exit 3 SKIP when the subject is legitimately absent (never a PASS) and exit 2 BLIND with
**no** verdict line when an instrument cannot see. Their deferral rows left `scripts/gates/gate_ledger_deferrals.tsv`
and each is recorded in `scripts/gates/gate_ledger_removals.tsv` with the change-set citation.

Honest boundaries are stated per gate in its guide rather than implied: hook SOURCE presence/trackedness/parse
cleanliness is not proof that a hook is installed or correct; marker/CRLF absence in a DECLARED scope is not a
correctness proof of the documents themselves; and assertion presence with the right polarity is not proof the
assertions pass — that stays the hook test's own execution (§11.4.115(F)).

## R22 (2026-12-18, triage group 6) — four names formerly under OWED-GATE-192 retired

`CM-EXPORTED-DOC-VISUALLY-VALIDATED`, `CM-README-DOC-ENTRYPOINT-COMPLETE`, `CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO` and `CM-WORKABLE-ITEMS-MD-DB-IN-SYNC` each have a declaring script in `scripts/gates/` plus a paired mutation test; their `OWED-GATE-192` rows were removed from `scripts/gates/gate_ledger_deferrals.tsv`. The first two are slow and are bound to the on-demand registry `config/constitution_rules_sweep_ondemand.tsv` (run with `scripts/verify-all-constitution-rules.sh --registry config/constitution_rules_sweep_ondemand.tsv`; operator decision 2026-12-18), so each still has a running seam. `CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO` currently FAILs on a live data defect (CON-651 has reopen history and no `Reopens.md`): UNFILED - owed (CON-651 Reopens.md). The OWED-GATE-192 count in this document's heading is not re-derived by this change.

**Owed after review of PR #140 (round 2), tracked under placeholder `CON-PENDING-CTXOPT-WP7-SEAM` (no real item id exists yet; the id is a placeholder and no gate name is invented):**
(1) a running seam for the gate: it is in `config/constitution_rules_sweep_unregistered.tsv` (`needs-runtime-topology`) and no default sweep calls it, so it only runs when a consumer project wires `.claude/skills` and calls `scripts/gates/cm_skill_surface_budget.sh` itself; a consumer-side seam, or an on-demand registry row once the sweep runner's handling of a SKIP (3) verdict is confirmed, is owed;
(2) the plan step "compare the counted list with a session's own list" and the plan step "count the plugin skills a session adds" were not done (no model call, no session started; the plugin skill count is UNKNOWN);
(3) the plan's change to `skill-manifest.default.yaml` was NOT made by this PR;
(4) nothing applies `scripts/skill_activation/settings.session-init.fragment.json` to a project's `.claude/settings.json`.


## R28 (2026-12-24, context-efficiency WP7) — `CM-SKILL-SURFACE-BUDGET` retired from OWED-GATE-192

`CM-SKILL-SURFACE-BUDGET` now has a gate site in `scripts/gates/cm_skill_surface_budget.sh` plus a paired mutation test; its `OWED-GATE-192` row was removed from `scripts/gates/gate_ledger_deferrals.tsv`. The measuring engine is `scripts/skill_activation/skill_budget_gate.sh`, which now exits 2 (BLIND) when it cannot see `.claude/skills` or its own counter fails a control needle. The gate needs a consumer project with a wired skills directory (`.claude/` is gitignored here), so it is listed in `config/constitution_rules_sweep_unregistered.tsv` as `needs-runtime-topology`, and exits SKIP (3) on this repository. The OWED-GATE-192 count in this document's heading is not re-derived by this change.


## R29 (2026-12-25, context-efficiency WP2) — `CM-CONTEXT-FOOTPRINT-BUDGET` IMPLEMENTED for the generated layers, OWED-GATE-144 retired, carrier half re-registered as OWED-GATE-213

`CM-CONTEXT-FOOTPRINT-BUDGET` has a gate site in `scripts/gates/cm_context_footprint_budget.sh` (engine `scripts/context/footprint.py`) plus a paired mutation test; its `OWED-GATE-144` row was removed from `scripts/gates/gate_ledger_deferrals.tsv`. It judges the GENERATED layers only: the declared budgets (L0 core 6,144 B, L1 6,144 B, core form L0 + L1 12,288 B, cards form measured + 10 %), the presence of every rule named in the independent oracle `config/context/core_required.json` with its required phrases, the absence of a date or host path in the core, and freshness of every layer versus canon. The four root carriers (739,353 to 809,130 B, all still `full`) are measured and printed, NOT judged: there is no per-carrier ceiling and a missing carrier does not FAIL. That carrier half of §11.4.141 M2 is NOT done and stays owed as `OWED-GATE-213` (`CM-CONTEXT-CARRIER-FOOTPRINT-CEILING`) until WP9 flips the carriers. Its measurement is machine-written and control-needled, and BLIND (exit 2) is never a pass. `OWED-GATE-145` (`CM-NO-INLINED-GOVERNANCE-IN-ALWAYS-LOADED-FILE`) is unchanged and still owed.

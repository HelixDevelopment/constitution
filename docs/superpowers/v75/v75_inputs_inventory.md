# V75 inputs inventory — every carried-over owed, unfiled, deferred and stopped item

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — planning input, PROVISIONAL, not independently reviewed |
| Base measured | `github/main` = `a420d8c7` (merge of PR #68), fetched 2026-12-15 |
| Roadmap item | UNFILED - owed (V75 planning package) |
| Labels | `V75-I-NNN` are PLANNING-LOCAL row labels of this file. They are NOT tracker ids, are never filed under these labels and are never written into a commit trailer. Every row is filed through the id allocator at kickoff (see [`v75_kickoff_checklist.md`](v75_kickoff_checklist.md)). |

## Table of contents

- [0. How this inventory was measured](#0-how-this-inventory-was-measured)
- [1. Summary](#1-summary)
- [2. Class A — owed items with no tracker row (UNFILED - owed)](#2-class-a--owed-items-with-no-tracker-row-unfiled---owed)
- [3. Class B — vehicles stopped at NO-GO, R_max, or with an owed review](#3-class-b--vehicles-stopped-at-no-go-r_max-or-with-an-owed-review)
- [4. Class C — the v74 tag bar items still open (a dependency, not v75 scope)](#4-class-c--the-v74-tag-bar-items-still-open-a-dependency-not-v75-scope)
- [5. Class D — the 502 tracker rows deferred to v75 by the v74 scope decision](#5-class-d--the-502-tracker-rows-deferred-to-v75-by-the-v74-scope-decision)
- [6. Class E — OWED-GATE deferrals, grouped by class and value](#6-class-e--owed-gate-deferrals-grouped-by-class-and-value)
- [7. Class F — risk audits whose rows have no confirmed disposition](#7-class-f--risk-audits-whose-rows-have-no-confirmed-disposition)
- [8. Class G — unbuilt promises, operator-blocked, reopened and stale in-progress items](#8-class-g--unbuilt-promises-operator-blocked-reopened-and-stale-in-progress-items)
- [9. Open operator questions (deduplicated)](#9-open-operator-questions-deduplicated)
- [10. Deduplication record](#10-deduplication-record)

## 0. How this inventory was measured

Every count below was taken on 2026-12-15 between 16:40 and 17:20 UTC with the commands named here.
A count is a lead; the rows are the finding (§11.4.201(6), §11.4.273). Where a value came from a source
document and was not re-run, it is marked **relayed (source)**.

```bash
git fetch github && git rev-parse --short github/main                         # a420d8c7
sqlite3 -readonly docs/workable_items.db "select status,count(*) from items group by status;"
awk -F'\t' 'NR>1 && $9==0{print $10"\t"$4}' docs/mission/v74/v74_scope.tsv | sort | uniq -c
awk -F'\t' 'NF==3{print $2}' scripts/gates/gate_ledger_deferrals.tsv | sed -E 's/[0-9]+$//' | sort | uniq -c
for b in <vehicle list of section 3>; do git rev-parse --short "$b"; git rev-list --count github/main.."$b"; \
  git log --oneline github/main.."$b" | grep -c 'wip(recovery)'; git ls-remote --heads github "$b" | wc -l; done
```

Control needles used: the tracker query on `atm_id in ('CON-669','CON-674',…)` returned the known
closed rows (`Obsolete`, `Fixed`), so the instrument can see closed rows; a fabricated id returned
nothing. The deferral-row census was checked against the file's own comment header (5 retired names
excluded, `NF==3` rows only).

Tracker state at `a420d8c7` (read-only): Queued 496 · In progress 31 · Ready for testing 16 ·
Operator-blocked 5 · Reopened 3 · closed classes (`→ Fixed.md`) 115. Highest `CON` id with a row on
`main`: 2019.

## 1. Summary

| Class | What it is | Count | Where the full list lives |
| --- | --- | --- | --- |
| A | Owed items with no tracker row | 20 rows (`V75-I-001`..`020`) | §2 below |
| B | Vehicles with unique commits and no landing | 20 branches | §3 below |
| C | v74 tag-bar items still open | 24 of 34 | §4 below (dependency only) |
| D | Tracker rows deferred to v75 | 502 | `docs/mission/v74/v74_scope.tsv` (`defer_class` field) |
| E | Registered gate deferrals | 456 rows on 3 kinds of bucket | `scripts/gates/gate_ledger_deferrals.tsv` |
| F | Risk-audit rows, disposition unconfirmed | 28 (14 + 14) | `docs/mission/v76/risk.tsv`, `docs/mission/v77/RISKS_NEW.tsv` |
| G | Unbuilt promises / blocked / reopened / stale in-progress | 25 + 5 + 3 + 31 | §8 below |

Severity in this file is a PROPOSAL where the source carries none (marked *proposed*). Nothing here
changes a tracker severity.

## 2. Class A — owed items with no tracker row (UNFILED - owed)

| Label | Proposed title | Type | Severity | Source | Blocks / blocked by |
| --- | --- | --- | --- | --- | --- |
| V75-I-001 | Link the id collisions `CON-2021`..`CON-2026` and the older `CON-047`, `CON-381`, `CON-624`, `CON-652` with `duplicate-of` / recurrence links; never renumber | Bug | high (*proposed*) | `docs/findings/id_collisions_con_2021_2026.md` on `vehicle/id-allocator-structural` (not on `main`) | blocks every filing below; blocked by the allocator landing |
| V75-I-002 | File the S1 retest-evidence item whose fix landed in PR #68 under the provisional, colliding label `CON-2022`; also file S3 (fixed by `eb3cfda7` under the same label) | Bug | medium (*proposed*) | `docs/findings/v74_wrapup_unfiled_items_2026-12-09.md` U1 | filing only; the fix is on `main` |
| V75-I-003 | Land the `<release>-pre-<N>` tag grammar (`task/release-accept-pre-n`, review r5 GO-with-follow-ups at R_max) | Task | high (source: blocks the production tag) | same file U2; `/mnt/DATA7TB/claude-tmp/reviews/review_pre_grammar_r5.md` (outside the repo) | **v74 work**: blocks `helixconstitution-v74` |
| V75-I-004 | Pre-N review r5 follow-ups: F1, F2, F3, F12 (surviving reviewer mutants / grep-only assertion), F4 (`VER_RE` ends in `$` with `re.match`, accepts a trailing newline), F5 (two tag readers missed by the inventory, incl. `version_tags.go` `deriveFixedInTags` unscoped `git tag --contains`), F11 (`check-explicit` accepts ids outside the `code` domain) | Task (+1 minor Bug) | minor (source) | commit `1fb87408` on `task/release-accept-pre-n` | after V75-I-003 lands |
| V75-I-005 | `--record-retest-evidence` reads a FAILING `git status --porcelain` as a clean tree (fail-open) | Bug | medium (*proposed*) | `docs/findings/s1_retest_evidence_unfiled_2026-12-15.md` U1 | UNREPRODUCED — live RED owed (§11.4.292) |
| V75-I-006 | `--record-retest-evidence` writes the log path into `retest-latest.json` unescaped | Bug | medium (*proposed*) | same file U2 | UNREPRODUCED — live RED owed |
| V75-I-007 | `docs/findings/README.md` does not link 13 of its documents | Task | low (*proposed*) | same file U3; duplicate of O1 in the id-collisions record | §11.4.212; UNCONFIRMED that they are orphans |
| V75-I-008 | CodeGraph single-writer limits computed from the host: re-merge current `vehicle/dynamic-limits`, then review `vehicle/cg-writer-limits` | Task | medium (*proposed*) | wrap-up file U3 | blocked by dynamic-limits (§3) |
| V75-I-009 | Respawn and review every agent killed by the 2026-12-09 weekly limit (§11.4.147(e)); 11 local branches still carry an unreviewed `wip(recovery)` commit (measured today) | Task | high (*proposed*) | wrap-up file U4; §3 table | each listed vehicle |
| V75-I-010 | Detached worktree `wt-gates-base` still holds unreviewed `11034c69` on no branch (re-measured today: `HEAD` detached) | Task | high (data-loss risk on prune, §9.2) | wrap-up file U5 | none; do first |
| V75-I-011 | Decide local tag `recovery/autocommit-a927038f` (older `live_model_matrix.py`) | Task | low | wrap-up file U7 | none |
| V75-I-012 | Pi live matrix: sandbox cases blocked by a foreign `fuse.portal` mount; the mutation driver has never run | Bug | medium | wrap-up file U8 | Pi matrix review |
| V75-I-013 | Kimi live matrix r5 follow-ups F5-A..E and three surviving reviewer mutants | Task | minor | wrap-up file U9 | Kimi matrix landing |
| V75-I-014 | Retire zero-unique-commit worktrees after a check; keep `wt-pi-matrix`, `wt-pi-matrix2`, `wt-lumen` | Task | low | wrap-up file U10 | operator decision 2026-12-09 (cleanup) |
| V75-I-015 | `docs/CONTINUATION.html` / `.pdf` have no generator and are stale | Bug | low | wrap-up file U12 | §11.4.65 |
| V75-I-016 | **Spotted 2026-12-15 (§11.4.302(B)):** commits titled `Auto-commit <n>` reach `main` outside the pull-request flow. Measured: 55 such commits in `github/main` history (2 dated 2026-12-09, `8605976d` and `53807a3d`); `53807a3d` added three 0-byte files to the repository root (`paired_red.norm`, `paired_run1.norm`, `paired_run2.norm`, present at `a420d8c7`) and the v74 plan document. The producing mechanism is UNKNOWN. | Bug | high (*proposed*: §11.4.297 / §11.4.142 bypass) | `git log github/main --grep='^Auto-commit'`; `ls -la paired_*.norm` | none; root-cause first (§11.4.102) |
| V75-I-017 | **Spotted 2026-12-15:** the first-parent merges `eb9b54ff` and `a24125de` (wrap-up state) reached `main` as local merges, not as PR merges. Whether `pr` delivery mode (§11.4.297(A)) was declared for this repository at that time is UNCONFIRMED. | Task | medium (*proposed*) | `git log --first-parent 5cb2370a..a420d8c7` | answer OQ-07 first |
| V75-I-018 | **Spotted 2026-12-15:** `docs/mission/v75/` … `v78/` are MISSION ROUND labels inside the v74 cycle, not release versions; "v75" in this package means the release `helixconstitution-v75`. The collision invites mis-filing. | Task (process-doc) | low | `docs/mission/README.md` | none |
| V75-I-019 | `docs/mission/v74/SCOPE_DECISION.md` Status still reads `PROPOSED — awaiting operator approval` although CONTINUATION records the operator's approval of the 34-item bar | Task (process-doc) | low | CONTINUATION "The v74 tag bar" | OQ-02 |
| V75-I-020 | `docs/CONTINUATION.md` revision 22 (2026-12-09) predates the 2026-12-15 landings (PR #67 QA catalogue, PR #68 S1) and the id-allocator revision 9 | Task | low | `git log` vs CONTINUATION header | refresh at kickoff |

## 3. Class B — vehicles stopped at NO-GO, R_max, or with an owed review

Measured 2026-12-15 on the primary checkout's local branches. `uniq` = commits not on `github/main`;
`wip` = unreviewed `wip(recovery)` commits; every branch below also exists on the `github` remote.
Review states come from the review reports held outside the repository
(`/mnt/DATA7TB/claude-tmp/reviews/`) or are **relayed** from CONTINUATION revision 22.

| Label | Branch | Tip | uniq | wip | Review state | v74 or v75 |
| --- | --- | --- | --- | --- | --- | --- |
| V75-I-021 | `vehicle/id-allocator-structural` | `882ae75e` | 16 | 0 | revision 9; review r4 of revision 8 NO-GO; the review of revision 9 is round 5, the LAST of its budget (`id_allocator_convergence_round9.md`) | needed before any filing; target v74, else kickoff step 1 |
| V75-I-022 | `task/release-accept-pre-n` | `1898dcee` | 12 | 1 | r5 GO-with-follow-ups (V75-I-003/004) | v74 |
| V75-I-023 | `vehicle/dynamic-limits` | `b05c78e5` | 9 | 0 | r3 NO-GO (`review_dynamic_limits_r3.md`); r4 answered 2026-12-15, review owed | v74 per resume plan (blocks CodeGraph rebuild) |
| V75-I-024 | `vehicle/cg-writer-limits` | `85207539` | 4 | 0 | review owed after re-merge | v75 |
| V75-I-025 | `vehicle/jev-calib-adaptive` | `c6e7a532` | 4 | 1 | r1 NO-GO; r3 run artefacts exist (`reviews/jev_calib_r3/`), verdict UNKNOWN | v75 |
| V75-I-026 | `vehicle/gates-main` | `6f216480` | 3 | 1 | r2 artefacts exist (`reviews/gates_main_r2/`), verdict UNKNOWN | v75 unless it is one of the 34 |
| V75-I-027 | `vehicle/mask-local-paths` (`CON-584`) | `d750c836` | 5 | 1 | r4 NO-GO; r5 owed — at R_max: structural replacement automatic (decision 2026-12-09) | v75 |
| V75-I-028 | `vehicle/live-harness-structural` | `6d874eff` | 2 | 1 | structural, review owed | v74 (live matrices) |
| V75-I-029 | `vehicle/lumen-mcp-writer-wait-structural` | `b5ace869` | 2 | 1 | structural, review owed | v75 |
| V75-I-030 | `vehicle/skill-frontmatter-v3` | `a8f41f0b` | 3 | 1 | structural, review owed | v75 |
| V75-I-031 | `vehicle/third-party-register-structural2` | `812c0d11` | 3 | 1 | round 7 structural, review owed | v75 |
| V75-I-032 | `vehicle/anchor-structural-v2` (§11.4.305 structural) | `3befd06d` | 6 | 1 | structural r1 + wip, review owed | v75 (anchor already on `main`; this is its structural follow-up — UNCONFIRMED) |
| V75-I-033 | `vehicle/claude-live-matrix-structural` | `0de73682` | 5 | 1 | D20 structural r2, review owed | v74 plan Task 2.2 |
| V75-I-034 | `vehicle/kimi-live-matrix2` | `67f1e934` | 1 | 0 | r5 GO-with-follow-ups, not landed | v74 plan Task 2.3 |
| V75-I-035 | `vehicle/opencode-live-matrix2` | `3a8c6861` | 3 | 1 | round 4 structural + wip | v74 plan Task 2.4 |
| V75-I-036 | `vehicle/pi-live-matrix3` | `e6bb53ce` | 5 | 0 | r4 WIP; mutation driver never run | v74 plan Task 2.1 |
| V75-I-037 | `vehicle/pi-walkup-structural-v3` | `40e3262a` | 3 | 0 | r2 review owed | v74 plan Task 0.1 |
| V75-I-038 | `task/nocodeberg-followups` | `073bb94a` | 3 | 0 | r3 NO-GO; structural r4 owed | v75 |
| V75-I-039 | `task/con653-git-env-scrub` (`CON-653`) | `2d691b82` | 4 | 0 | r3 committed, review owed | v74 bar item |
| V75-I-040 | `doc-links` | `09443f07` | 4 | 0 | r4 committed, review owed | v75 |

Plus the three worktrees that hold commits no successor holds (`wt-pi-matrix` `78c15b1f`,
`wt-pi-matrix2` `f18c15fe`, `wt-lumen` `ac25d38d` — **relayed** from CONTINUATION rev 22, not re-measured).

## 4. Class C — the v74 tag bar items still open (a dependency, not v75 scope)

The v74 tag bar is 34 rows (`tag_bar == 1` in `v74_scope.tsv`). Tracker status at `a420d8c7`:
10 closed (8 Fixed, 1 Completed, 1 Obsolete), **24 open** — 16 Queued, 3 In progress, 3
Operator-blocked, 2 Reopened. The tracker may lag the code (§11.4.6: UNCONFIRMED until each row's
evidence is read).

Open: `CON-158`, `CON-255`, `CON-257`, `CON-402`, `CON-479`, `CON-485`, `CON-498`, `CON-517`,
`CON-519`, `CON-521`, `CON-541`, `CON-574`, `CON-585`, `CON-586`, `CON-600`, `CON-622`, `CON-641`,
`CON-642`, `CON-645`, `CON-653`, `CON-654`, `CON-665`, `CON-667`, `CON-668`.

Consequence for V75: kickoff cannot start while any of these is open **if** v74 is a production-class
release (operator decision 2026-12-08). `CON-641` (SLSA Build Level 2 not met) is in the bar; if it
stays a production-class precondition it alone can hold v74 for an unbounded time (OQ-03).

## 5. Class D — the 502 tracker rows deferred to v75 by the v74 scope decision

Source: `docs/mission/v74/SCOPE_DECISION.md` §6 and `v74_scope.tsv`. Measured class × severity:

| Defer class | high | medium | low | null | Total |
| --- | --- | --- | --- | --- | --- |
| `DEFER-V75-TASK` | 0 | 61 | 135 | 2 | 198 |
| `DEFER-V75-INSTRUMENTATION` | 0 | 19 | 95 | 0 | 114 |
| `DEFER-V75-BACKLOG` | 0 | 44 | 16 | 3 | 63 |
| `DEFER-V75-SURFACE-NIT` | 0 | 11 | 49 | 0 | 60 |
| `DEFER-V75-LOW-DEFECT` | 0 | 0 | 47 | 0 | 47 |
| `DEFER-V75-NEW-CAPABILITY` | 11 | 7 | 1 | 0 | 19 |
| `DEFER-RECORDED-RESCOPE` | 1 | 0 | 0 | 0 | 1 |
| **Total** | 12 | 141 | 343 | 5 | **502** |

By type: 371 Task · 112 Bug · 19 Feature. The `reopens` field is 0 on every deferred row.

The 12 high-severity deferred rows: `CON-602` concurrency-cap engine · `CON-603` `/deblock` ·
`CON-604` `/solo` · `CON-605` `/continue` · `CON-606` `/check_progress` · `CON-610` event-driven
heartbeat · `CON-611` endless-loop detection · `CON-618` model names in labels behind a switch ·
`CON-619` bounded sessions and lanes · `CON-639` mandatory PR-driven delivery flow · `CON-659`
`jev-place.sh` has no §11.4.291(A.1) override path · `CON-640` documentation debt (re-scoped by its own
recorded decision).

**Two warnings that bind the whole class.**
1. **Premises rot.** `docs/mission/v77/WORK_INVENTORY.md` re-checked 57 priority items and found 70 %
   whose premise was unusable as written or never executed; magnitudes and line numbers rotted fastest.
   Every Class D row must have its premise re-verified before it is planned (§11.4.199, §11.4.292).
2. **The 63 `DEFER-V75-BACKLOG` rows may not be v75 at all.** `SCOPE_DECISION.md` §7 states that a
   production-class v74 needs the N_BAR of 98 rows, i.e. these 63 as well. The operator chose
   production class for v74 on 2026-12-08 (memory note, relayed). Until OQ-02 is answered the 63 rows
   are listed here but treated as **possibly v74**.

## 6. Class E — OWED-GATE deferrals, grouped by class and value

`scripts/gates/gate_ledger_deferrals.tsv` holds 456 deferral rows (three-field rows; every one points at
an `OWED-GATE-*` id). Grouping:

| Group | Rows | Tracked id | What it is | Value per cost (*proposed*) |
| --- | --- | --- | --- | --- |
| E1 Propagation wrappers | 129 | `OWED-GATE-191` (one bucket row) | `CM-COVENANT-114-NNN-PROPAGATION` gates whose generated wrapper was never emitted; remediation is "run the generator" | **highest**: mechanical, test-shaped, retires ~28 % of the ledger; each still needs its paired mutation run |
| E2 Named gates with no detector | 186 | `OWED-GATE-192` (one bucket row) | gate names in the corpus with no executable seam; "each needs a real detector" | mixed: needs triage per name — many may be restatements of other gates (§11.4.227 duplication) |
| E3 Individually registered | 141 | `OWED-GATE-001`..`OWED-GATE-212` range | one row per gate with a `blocked:` reason | see sub-classes |

E3 sub-classes by a keyword heuristic over the `blocked:` reason (the heuristic is this file's, not a
recorded classification; UNCONFIRMED per row): missing infrastructure (a store, registry, harness,
recorder or broker that does not exist) 52 · consumer DATA required 28 · no subject in this repository
("this repo ships no services / no build pipeline / no flashing") 13 · destructive-guard structural
replacements (`OWED-GATE-156`..`160`) 8 · other 40.

Value ranking proposal for v75 (Epic E6 in the roadmap):
1. **Safety first:** the destructive-guard structural replacements (`CM-GUARD-GLOB-BASH-SEMANTICS`,
   `CM-GUARD-UNCOMPUTABLE-VALUE-IS-V`, `CM-GUARD-WRAPPER-AGNOSTIC-EMBEDDED-COMMAND`,
   `CM-GUARD-DEEP-DOTDOT-AND-SYMLINK-GLOB`, `CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD`) — the §11.4.287
   guard is documented as a best-effort tripwire with seven bypass classes.
2. **Release and evidence seams:** `OWED-GATE-115`..`120` (§11.4.230(E) hardening status),
   `169`..`171` (§11.4.230(F) release train), `172`/`173` (§11.4.276(G) follow-ups), `182`..`186`
   (PR landing read-back, mirror parity), `174` (reproduction record before fix).
3. **E1 wrappers** in one generated batch.
4. **E2 triage**: decompose the 186-name bucket so each name has its own row, its own disposition and
   — where it duplicates another gate — a removal citation (§11.4.227(A)).
5. **No-subject / consumer-DATA rows (41)**: ask whether §11.4.227 admits an explicit
   "not applicable to the canon repository" disposition instead of counting them as debt (OQ-05).

Note from `docs/mission/v76/RISK_AUDIT.md` (HIGH, relayed): two bucket rows hold most of the debt, so
"registered deferral" hides the count; v76 measured 302 of 420 rows on them, today it is 315 of 456.

## 7. Class F — risk audits whose rows have no confirmed disposition

Both audits list positions, not verdicts. Whether each row has since been fixed or filed was NOT
checked for this inventory (UNCONFIRMED); kickoff must map each row to a tracker id or a fix commit.

| Source | CRITICAL | HIGH | MEDIUM | LOW | Headline rows |
| --- | --- | --- | --- | --- | --- |
| `docs/mission/v76/risk.tsv` (2026-12-08) | 2 | 4 | 6 | 2 | default suite runs the mutation proof of 1 of 353 gates; known-failure rows match on a bare substring; seam paths always unreadable in canon (gate always BLIND); deferral buckets; excluded-lock self-acceptance (44 → 66); `HELIX_TEST_MODE=1` ambient unlock in 103 gates |
| `docs/mission/v77/RISKS_NEW.tsv` | 2 | 5 | 5 | 1 | default run writes an untracked cursor into ROOT; wiring gate cannot decide; 116 of 350 gates in the sweep registry; two PreToolUse hooks fail open on an extraction failure; ambient `CONSTITUTION_RULES_SWEEP=off`; release handover commit failure swallowed (`release_all.sh` handover) |

## 8. Class G — unbuilt promises, operator-blocked, reopened and stale in-progress items

- **Unbuilt promises:** 25 rows in `docs/mission/v77/UNBUILT_PROMISES.tsv` — documented entry points
  that do not exist (e.g. `scripts/fastcycle/verify/baseline_replay.sh`, the scheduled-work MCP
  binary, doubled `.sh.sh` invocations in four guides, spec 001 tasks never built). Each is a
  §11.4.266 claim-vs-reality exposure; disposition UNCONFIRMED per row.
- **Operator-blocked (5):** `CON-091`, `CON-263`, `CON-498`, `CON-574`, `CON-645`.
- **Reopened (3):** `CON-255`, `CON-257`, `CON-651`.
- **In progress (31):** several date from October/November (e.g. `CON-030`, `CON-086`, `CON-089`,
  `CON-158`, `CON-164`, `CON-190`..`CON-234`, `CON-380`, `CON-382`). No owner or live vehicle was
  checked for each; an "In progress" row without a live vehicle is a §11.4.229 / §11.4.15 drift
  candidate.
- **SpecKit spec 002 (v77):** 33 task lines, 0 checked; the wave queue (`docs/mission/v77/wave_queue.tsv`)
  has 13 pending + 2 running rows (relayed from CONTINUATION, re-read today: `T036`, `T047` running;
  `T049`..`T061` pending). `T049`/`T050` are operator-only logins; `T053`..`T061` are the v74 release
  and the Phase 7 LLM Catalog loop.

## 9. Open operator questions (deduplicated)

| Id | Question | Why it matters | Source |
| --- | --- | --- | --- |
| OQ-01 | Does the id allocator land as part of v74, or is it kickoff step 1 of v75? | every filing in §2 waits on it | CONTINUATION rev 22; allocator round 5 is its last budget round |
| OQ-02 | Is v74 production class with the 34-row bar, or does production class pull the 63 `DEFER-V75-BACKLOG` rows into v74 (N_BAR 98)? Update `SCOPE_DECISION.md` Status either way. | decides whether 63 rows belong in this package | `SCOPE_DECISION.md` §7; memory 2026-12-08 |
| OQ-03 | `CON-641` (SLSA Build Level 2) is in the v74 bar: precondition of production v74, or re-scoped with a recorded decision? | can hold v74 indefinitely | §4 |
| OQ-04 | Is decision D20 (no native `claude*` aliases outside a named window) still in force for v75 live work, and will there be a standing test window and budget? | every live-matrix epic | memory 2026-12-08 addendum |
| OQ-05 | May a gate deferral whose subject does not exist in the canon repository carry an explicit not-applicable disposition instead of counting as debt? | 41 E3 rows | §6 |
| OQ-06 | Should the 19 `DEFER-V75-NEW-CAPABILITY` features (six commands, cap engine, heartbeat) stay in v75 or move to v76 so v75 is a hardening release? | scope size | §5 |
| OQ-07 | Is this repository in `pr` delivery mode (§11.4.297(A)) for every landing, including CONTINUATION wrap-ups? What produces the `Auto-commit` commits, and should it be disabled on `main`? | V75-I-016/017 | §2 |
| OQ-08 | The three root `paired_*.norm` 0-byte files on `main`: remove forward through a PR? (§11.4.122 needs your keep-or-remove decision) | V75-I-016 | §2 |
| OQ-09 | The 31 long-running In-progress rows: re-verify and demote to Queued where no live vehicle exists? | tracker truth | §8 |
| OQ-10 | Release cadence for v75 (§11.4.230(F.2) trigger: `per-ready-candidate`, `periodic`, `whichever-first`) | release train epic | §11.4.230(F) |

## 10. Deduplication record

- `docs/findings/README.md` orphans: S1-file U3 and the id-collision record O1 are the same item →
  V75-I-007.
- S1 / S3 retest evidence: wrap-up U1, the PR #68 commits and the QA catalogue round 3 → V75-I-002
  (filing only; the fix landed).
- `-pre-N` grammar: wrap-up U2, CONTINUATION resume step 2, vehicle row → V75-I-003 / V75-I-022.
- `CON-2022` names up to four different items (id-collision record); V75-I-001 owns the linking, the
  other rows only reference it.
- Class B rows that are v74 plan tasks (live matrices, walk-up) are listed so the dependency is
  visible; they are not v75 scope unless v74 ships without them (then they carry under §11.4.230(F.4)).
- Class F rows were not de-duplicated against Class D; some are likely already tracker rows
  (UNCONFIRMED). Kickoff step 6 does that mapping.

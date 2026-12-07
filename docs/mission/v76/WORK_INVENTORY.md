# WORK INVENTORY — every open workable item, classified (v76)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Source of truth | `docs/workable_items.db`, table `items` |
| Machine-readable companion | [`work_inventory.tsv`](work_inventory.tsv) (546 rows + header) |

## Table of contents

- [1. Method and control needles](#1-method-and-control-needles)
- [2. What the database itself measures — five findings that bound this evidence](#2-what-the-database-itself-measures--five-findings-that-bound-this-evidence)
- [3. (a) Status × Type matrix](#3-a-status--type-matrix)
- [4. (b) Per-bucket verdicts with counts](#4-b-per-bucket-verdicts-with-counts)
  - [4.1 Verdict vocabulary (closed set)](#41-verdict-vocabulary-closed-set)
  - [4.2 Bucket: Queued — 489 items](#42-bucket-queued--489-items)
  - [4.3 Bucket: In progress — 37 items](#43-bucket-in-progress--37-items)
  - [4.4 Bucket: Ready for testing — 16 items](#44-bucket-ready-for-testing--16-items)
  - [4.5 Bucket: Operator-blocked — 2 items](#45-bucket-operator-blocked--2-items)
  - [4.6 Bucket: Reopened — 2 items](#46-bucket-reopened--2-items)
  - [4.7 Totals](#47-totals)
- [5. (c) The 30 highest-value genuinely-open items](#5-c-the-30-highest-value-genuinely-open-items)
- [6. (d) Duplicates found](#6-d-duplicates-found)
- [7. Cohorts that should be batched, not worked one by one](#7-cohorts-that-should-be-batched-not-worked-one-by-one)
- [8. Honest boundaries](#8-honest-boundaries)
- [9. Reproduction commands](#9-reproduction-commands)

---

## 1. Method and control needles

### 1.1 Scope correction made before counting

The brief says "~549 rows not in a terminal state". The raw filter that yields 549 is
`status NOT LIKE 'Fixed%' AND NOT LIKE 'Implemented%' AND NOT LIKE 'Completed%'`. That filter
is **wrong**: it lets `Obsolete (→ Fixed.md)` through, and §11.4.90 makes `Obsolete` a
**terminal** closure word alongside the three §11.4.33 words.

Measured (§11.4.273 control-needled: `select status,count(*) from items group by 1` returns
all nine values, so the vocabulary is fully visible):

| Status | Count | Terminal? |
| --- | --- | --- |
| Queued | 489 | no |
| In progress | 37 | no |
| Ready for testing | 16 | no |
| Operator-blocked | 2 | no |
| Reopened | 2 | no |
| Fixed (→ Fixed.md) | 46 | yes |
| Completed (→ Fixed.md) | 40 | yes |
| Implemented (→ Fixed.md) | 3 | yes |
| Obsolete (→ Fixed.md) | 3 | yes — **excluded by this inventory** |

**Open population = 546**, not 549. The three `Obsolete` rows are `CON-549`, `CON-172`,
`CON-243`; they are correctly closed and are not counted as work.

### 1.2 A false-null I caught and corrected mid-inventory

An early check of the parked-ref items ran `git rev-parse --verify refs/heads/<ref>` for each
of the 16 refs named by `CON-460`…`CON-475` and reported all 16 **GONE**. That was a
**§11.4.201(6) false-null**: the instrument could not see the namespace that held the truth.
The refs exist as **remote-tracking** refs (`refs/remotes/*/wip/...`). Re-measured against
`main`, every one still holds unique commits (§7.1). The corrected reading reverses the
verdict for 16 items from "obsolete" to "verified open with unmerged work at risk".

### 1.3 Evidence tiers actually used

| Tier | What was read | Coverage | Weight |
| --- | --- | --- | --- |
| A | Item body `body_md` read in full **and** the claimed gap probed live, or the landing artefact opened | 27 probed + 6 artefact-checked = 33 items | decisive |
| B | Item body read in full, verdict from its own recorded text | 37 In progress + 16 Ready-for-testing + 19 Queued/Feature + 12 Queued/Task high-severity + 18 Queued/Bug = 102 items | strong |
| C | Structured extraction over **all** 546 `body_md` (Reproduction/Investigation state, landing-claim patterns, cited-evidence resolution) + the body's forward-looking `What`/`Acceptance` structure | 546 items | weakest; stated as such |

Every row in `work_inventory.tsv` carries the item id and the specific text or probe behind
its verdict. No verdict in this report rests on a title alone.

### 1.4 Control needles (§11.4.201(7)(b), §11.4.273)

Three instruments were proved able to see a positive before any zero was believed:

| Instrument | Positive control | Result |
| --- | --- | --- |
| Guard probe (used for CON-373/374) | `rm -rf /home` | **rc=2 BLOCKED** — instrument works |
| Landing-claim extractor | `CON-226` body says "landed on main 2026-11-11 by a merge commit" | found; commit verified on `main` |
| Cited-path resolver | `docs/qa/con227_234_2026_11_11/red_all.txt` | **PRESENT** — resolver is not blind |
| Submodule-state reader (used for CON-644) | `git submodule status` on the live tree | 29 rows returned — reader works |

---

## 2. What the database itself measures — five findings that bound this evidence

These are measured, not inferred, and they change how the numbers below should be read.

**2.1 `description` is a duplicate of `title` for 509 of 546 open items (93%).**
`select count(*) from items where <non-terminal> and description=title` → **509**; only 37
differ. The brief's "title + description" therefore adds almost nothing. The real text is
`body_md` (1,024,993 bytes total, mean 1867 chars, max 15,185) — which is what this inventory
read.

**2.2 `closure_criteria` is empty for all 546 open items.** Under §11.4.148 / §11.4.239 an
item's acceptance criteria are what makes its "done" provable. Not one open item carries them
in the column; they live as prose inside `body_md` ("Acceptance: …") when they exist at all.
A machine cannot gate on that.

**2.3 `last_modified` is useless as a staleness signal.** Every one of the 546 rows reads
`2026-12`. A bulk rewrite touched them all, so the field measures the last bulk pass, not the
item's activity. This inventory therefore uses `item_history` instead.

**2.4 389 of 546 open items have never been touched since filing** — one `Opened` event and
nothing else (measured against `item_history`, 1241 rows). That is 71% of the backlog with
zero recorded activity. It does not make them wrong; it does mean the queue is not being
triaged.

**2.5 55 open items have lost their evidence.** 159 open items cite an out-of-repo path
(`/mnt/DATA1TB/claude-work/scratch/...` or `session-… scratchpad (outside the repository)/…`).
Of those, **67** have their *first* cited path missing and **63** have all of their first three
missing; 55 carry the `open-evidence-lost` verdict, the remaining 8 of the 63 having already been
classified `verified-live`/`stale`/`pending` on stronger evidence. Under §11.4.215 a binding
artefact that lives nowhere is a rumour — these items can no longer be verified, only re-derived.

---

## 3. (a) Status × Type matrix

| Status | Bug | Feature | Task | Total |
| --- | --- | --- | --- | --- |
| Queued | 115 | 19 | 355 | 489 |
| In progress | 15 | 1 | 21 | 37 |
| Ready for testing | 1 | 0 | 15 | 16 |
| Operator-blocked | 0 | 0 | 2 | 2 |
| Reopened | 2 | 0 | 0 | 2 |
| **Total** | **133** | **20** | **393** | **546** |

Severity across the 461 genuinely-open items (`open-actionable` + `open-verified-live`):
**high 43 · medium 132 · low 281 · unset 5.**

---

## 4. (b) Per-bucket verdicts with counts

### 4.1 Verdict vocabulary (closed set)

| Verdict | Meaning | Bar it must clear |
| --- | --- | --- |
| `open-actionable` | Body states outstanding work; no landing claim | body `What`/`Acceptance`, no "landed" claim |
| `open-verified-live` | **Probed 2026-12-07 and the claimed gap still exists**, or the named ref still holds unmerged work | live probe with a control needle |
| `open-evidence-lost` | Open, but every cited evidence path is gone | resolver returned absent on all cited paths |
| `pending-verification` | Implemented; §11.4.290 verification owed (PROVISIONAL-DONE) | body/status says implemented |
| `already-done` | The described change is present/landed; status never advanced | landing artefact opened |
| `stale-superseded` | Premise no longer holds, or another item carries the live obligation | premise measured false, or superseding item named |
| `duplicate` | Same subject as another open item | `duplicate_of` filled |
| `blocked-operator` | §11.4.21 `Operator-blocked` with its details present | status + details line |

### 4.2 Bucket: Queued — 489 items

| Verdict | Count |
| --- | --- |
| `open-actionable` | 402 |
| `open-verified-live` | 27 |
| `open-evidence-lost` | 54 |
| `stale-superseded` | 6 |
| **Total** | **489** |

**Read in full (12 sampled Task + all 19 Feature): the top of this bucket is substantive, measured
backlog, not noise.** Evidence from the text I read:

- `CON-641` — "This repository has NO build platform at all: no .github/workflows, no
  .gitlab-ci.yml … Every gate … execute[s] on a developer workstation". **I re-verified this
  2026-12-07**: all five CI paths are still absent. Genuinely open.
- `CON-645` — "This repository has no .claude/ directory at all". **Premise now partly false**
  (`.claude/settings.json` exists) but the requirement is not met: the wired
  `UserPromptSubmit` hook runs `scripts/label-sync/hooks/label-sync-prompt.sh`, which does not
  write `docs/requests/history.md`. Verdict `open-verified-live` for the actual §11.4.210 gap.
- `CON-622` — "0 of 400 lane dispatches carried class=; scripts/fastcycle/tokens/dispatch_stamp.sh
  line 889 returns 0 when no class= is present, so the tier caps never applied; Opus carried
  91.7 % of the weighted spend". A measured cost leak. Open.
- `CON-574` — "1082 [finding rows], each one unique (repository, kind, path); … 27 repositories
  have findings". Secrets in sibling own-org repos awaiting operator rotation. Open.
- `CON-519`, `CON-521` — "has no item on main" administrative items describing vehicles whose
  latest review was **NO-GO** / "round 7 under review". Open, and blocking their vehicles.
- `CON-541` — operator request "regularly fetch and pull the latest from all upstreams and all
  submodules fully recursively … 7+ test types". Open.
- All 19 `Queued/Feature` rows are operator-requested capabilities with a quoted source request
  (e.g. `CON-603` `/deblock`, `CON-604` `/solo`, `CON-605` `/continue`, `CON-606`
  `/check_progress`, `CON-610` heartbeat, `CON-619` bounded lanes). **I verified 602–608 are
  genuinely absent**: `actions/registry.yaml` carries 23 actions and none of
  `deblock`/`solo`/`continue`/`check_progress`/`create_command`/`report_issue` is among them.

**Stale (6), each with the premise measured false:**

| Item | Verdict basis |
| --- | --- |
| `CON-381` | "the section 11.4.40 --include-heavy retest … of the v73.4 candidate are owed". v73.4 shipped 2026-11-18; the release template records the retest as waived by operator decision; the live obligation is `CON-642` |
| `CON-383` | premise names vehicle `fix227`; no such ref exists any more, and v73.4 was already cut |
| `CON-384` | acceptance is "re-checked at tag time"; the v73.4 tag time passed 2026-11-18 |
| `CON-385` | its own text says the finding text "is not in the sources read for this filing (UNKNOWN)"; cites an out-of-repo scratchpad that no longer resolves |
| `CON-640` | headline measurement **refuted**: claims "of 1353 scripts, only 56 (4%) have … docs/scripts/<name>.md"; measured 2026-12-07: 1763 scripts, **1582 have a companion guide**, 181 do not. Its other sub-claims need re-measurement before it is actionable |
| `CON-644` | headline measurement **refuted**: claims "all 27 declared submodules are uninitialised (every row carries the '-' prefix)"; measured: `git submodule status` returns 29 rows, **all initialised** |

`CON-640` and `CON-644` are the two most important findings in this bucket: both are large,
plausible, recent, High-severity items whose **central measurement no longer holds**. They
would have absorbed days of work chasing a gap that has closed.

### 4.3 Bucket: In progress — 37 items

| Verdict | Count |
| --- | --- |
| `open-actionable` | 30 |
| `already-done` | 6 |
| `open-evidence-lost` | 1 |
| **Total** | **37** |

**The 6 `already-done` items are the cleanest waste in the tracker** — real work, landed, never
closed, still consuming "In progress" attention:

| Item | Proof the described change is present |
| --- | --- |
| `CON-234` | "CON-226 follow-up: review nits n-1 to n-5 …" — commit `763726e0` **on main**: "fix(release): CON-234 release-tooling hardening, rounds 1-14 squashed" |
| `CON-380` | "v73.4 wrap-up: CHANGELOG first heading and release record for the cut" — `CHANGELOG.md:1206` carries the v73.4 heading **and** `docs/changelogs/helixconstitution-v73.4.md` exists |
| `CON-382` | "v73.4 waiver: record the section 11.4.271 waiver" — `docs/operator_decisions/2026-11-18_waiver_v73.4.md` present; commit `7ab49ca9` records `W-v73.4-01` |
| `CON-416` | "GitLab release of a --prerelease cut looked final" — body records "**Landed on main as 5296e74d. Follow-ups filed: CON-418…**"; all five follow-ups `CON-418`…`CON-422` exist as separate Queued items, and `scripts/forge/forge.sh` carries the `--title/--prerelease` flags |
| `CON-417` | "v73.4 entry template asserted the retest never ran and let (L7) ride open" — body records "Landed on main as 3f37d8d6"; the new `{{MANUAL:retest_statement}}` key **is present** in `docs/release/*.template.md` |
| `CON-164` | "CON-147 decided Option A: default runner patch set … is the tested set fkidx1,resolve1,resolve2" — `scripts/codegraph/fk_index_patch.py:44-50` now reads "default: the TESTED set fkidx1,resolve1,resolve2" |

**Important negative result.** I expected a large `already-done` class, because 152 items carry
a "landed" phrase and 84 have a `fix`/`feat`/`merge: land` commit naming them. **Almost all of
it is a false signal.** The dominant phrase is *"Source: independent review of the <X> vehicle
(bundle …, landed as <SHA>), verdict GO-with-follow-ups"* — that describes the item's **origin**
(the vehicle that was reviewed), not that the item is done. `CON-435`, `CON-439`…`CON-447`,
`CON-454`…`CON-459`, `CON-480`…`CON-485`, `CON-489`…`CON-495`, `CON-499`…`CON-505`,
`CON-522`…`CON-536` are all genuine **review follow-ups**. Treating their "landed" phrase as a
done-claim would have wrongly closed live work: **68** open items open their body with that exact
"Source: independent review …" provenance phrase, and the wider follow-up tranche (§7.2) is larger
still. Only 6 items survived as genuinely `already-done` once the artefact was opened.

A second contamination: **commit-id matching is unreliable here because ids collide.** `CON-521`
says so in its own text — *"Its commit subjects name it CON-423, which on main is the
history_secret_scan.sh deadlock item, so that id collides and is re-minted to this item at
landing"* — and `CON-624` names the same class at the anchor level ("anchor 11.4.301 is claimed
twice"). This inventory therefore did **not** use commit-subject matching as a done verdict.

### 4.4 Bucket: Ready for testing — 16 items

| Verdict | Count |
| --- | --- |
| `pending-verification` | 15 |
| `duplicate` | 1 (`CON-211`) |
| **Total** | **16** |

All 16 are **implemented, not open development**. Sampled in full: `CON-015` and `CON-016` are
labelled "(implemented, PROVISIONAL-DONE)" in their own titles; `CON-183`…`CON-235` carry
`**Reproduction:** reproduced-host-fixture — REPRODUCED` with a red-command and a green-command;
`CON-226` records "landed on main 2026-11-11 by a merge commit that carries the Roadmap-Item
trailer for this item". Their cited evidence is real — 7 of 7 sampled evidence files resolve
(`docs/qa/con183_reproduction_2026_11_11.txt`, `con184…`, `con185…`,
`con222_224_fu_b_followups_2026_11_11.txt`, `fix235/con235_repro_red_green_2026_11_11.txt`,
`con033_review/review_con033_r3.md`, `fixu_review/landing/review_fixu_fu.md` — all PRESENT).

**This bucket is §11.4.290 verification debt, not backlog.** Its cost is a verification job per
item, and per §11.4.290 they must stay labelled PROVISIONAL-DONE until a job runs — they must
not be reported as verified.

### 4.5 Bucket: Operator-blocked — 2 items

| Item | Verdict | Evidence read |
| --- | --- | --- |
| `CON-091` | `blocked-operator` | "CON-031 excluded X2: two orphan reference copies under scripts/fastcycle/lib/ diverge from the copies the test uses (**awaiting operator decision O2**)" |
| `CON-263` | `blocked-operator` | "CON-033 round 4: **accept** two excluded-lock rows (review_record_guard_analyzer.py, sweep_review_record_subclauses.sh)" |

Both are genuinely blocked on an operator decision, not on engineering. They are correctly
classified under §11.4.21 and need no work until the decision lands.

### 4.6 Bucket: Reopened — 2 items

| Item | Verdict | Evidence read |
| --- | --- | --- |
| `CON-255` | `open-actionable` | "fc_timer_run keeps a caller's ignored INT/QUIT only for the 'SIGINT' trap -p spelling; posix mode prints 'INT' (review R2-F1)" — a real, narrow behaviour defect |
| `CON-257` | `open-actionable` | "review_record suites that skip proof legs print NOTE SKIPPED and exit 0, **read as PASS**" — a §11.4 PASS-bluff surface |

These are the two highest-signal items in the tracker by provenance: they were **reopened**,
meaning a closure was demoted. §11.4.189 ranks most-reopened-first; both also belong in the top
30 (§5).

### 4.7 Totals

| Verdict | Count | Share |
| --- | --- | --- |
| `open-actionable` | 434 | 79.5% |
| `open-evidence-lost` | 55 | 10.1% |
| `open-verified-live` | 27 | 4.9% |
| `pending-verification` | 15 | 2.7% |
| `already-done` | 6 | 1.1% |
| `stale-superseded` | 6 | 1.1% |
| `blocked-operator` | 2 | 0.4% |
| `duplicate` | 1 | 0.2% |
| **Total** | **546** | 100% |

**Headline: the queue is overwhelmingly real.** 461 items (84%) are genuine actionable work.
Only 13 (2.4%) are already-done/stale/duplicate. The problem is not that the backlog is
padding — it is that it is **un-triaged** (389 never touched), **un-measured** (no
`closure_criteria`), and in 55 cases **no longer evidenced**.

---

## 5. (c) The 30 highest-value genuinely-open items

Ranked by consequence-if-ignored, safety and requirement-integrity first. "Verified" means
probed on 2026-12-07.

| # | ID | Type/Sev | Title | Why it matters |
| --- | --- | --- | --- | --- |
| 1 | `CON-373` | Bug/Low | Destructive-path guard allows `sh -s foo` | **Verified**: `echo 'rm -rf /home' \| sh -s foo` → guard rc=0 while the control `rm -rf /home` → rc=2. The §11.4.287 guard that exists because an empty variable wiped `/home` can still be walked past |
| 2 | `CON-374` | Bug/Low | Destructive-path guard allows a shell fed from a function body | **Verified**: `f() ( sh ); echo 'rm -rf /home' \| f` → rc=0. Same class as #1, different syntax — a second open door in the same guard |
| 3 | `CON-257` | Bug/Med | `review_record` suites that skip proof legs print NOTE SKIPPED and exit 0, read as PASS | A **reopened** PASS-bluff: a skipped proof reads as green, which is the exact failure §11.4 forbids |
| 4 | `CON-453` | Bug/High | gitleaks/`history_secret_scan.sh`: git attributes and textconv hide secrets, false PASS | A secret-scan that returns green while attributes hide the blob is a §11.4.10 credential leak with a PASS receipt |
| 5 | `CON-423` | Bug/High | `history_secret_scan.sh` exact-match pass deadlocks on a few thousand blobs | The scanner that guards §11.4.10 hangs on realistic repositories, so it silently does not run |
| 6 | `CON-158` | Bug/High | `meta_test_verification.sh` renamed a submodule and `sed -i` edited the tracked gate in place | The meta-test **mutated the real tree** instead of a copy — it can corrupt the gate it is proving |
| 7 | `CON-402` | Bug/High | Ambient git variables (`GIT_DIR`, `GIT_INDEX_FILE`, 14-name class) redirect a write into a foreign repository | A write intended for this repo can land in another one; blast radius is unrecoverable without history rewrite |
| 8 | `CON-645` | Task/High | §11.4.210 operator-request auto-capture hook is not wired | **Verified**: the wired `UserPromptSubmit` hook writes label-sync state, not `docs/requests/history.md`. Every operator prompt is at risk of being lost — the §11.4.197 requirement-loss failure at its entry point |
| 9 | `CON-641` | Task/High | SLSA Build Level 2 not met: no hosted build platform, no signed provenance, no SBOM | **Verified**: all five CI paths absent. §11.4.246 makes L2 the fleet-wide minimum; nothing here is attestable |
| 10 | `CON-642` | Bug/Med | No §11.4.40 retest evidence for the current tree while v73.4–v73.6 shipped PROVISIONAL on a non-green retest | Five releases went out on a non-green retest; nothing on the current tree proves it is better |
| 11 | `CON-574` | Task/High | Secrets in other own-org repositories: report only; operator rotates | 1082 unique findings across **27** repositories awaiting an operator action that is not queued anywhere else |
| 12 | `CON-622` | Task/High | `dispatch_stamp.sh` refuses a dispatch without `class=` so the tier policy applies | 0/400 dispatches carried `class=`; §11.4.231 tier caps never applied; Opus carried 91.7% of weighted spend — an un-capped cost leak |
| 13 | `CON-605` | Feature/High | `/continue` — session recovery that respawns dead agents and loses no work | **Verified absent** from `actions/registry.yaml`; without it §11.4.147/§11.4.207 resumption is manual |
| 14 | `CON-604` | Feature/High | `/solo` — unattended autonomous mode | **Verified absent**; §11.4.126 default-autonomous-loop has no entry point |
| 15 | `CON-603` | Feature/High | `/deblock` — blocker-resolution protocol | **Verified absent**; blockers currently have no systematic resolver |
| 16 | `CON-606` | Feature/High | `/check_progress` — progress tick loop | **Verified absent**; §11.4.97 progress cadence has no mechanism |
| 17 | `CON-602` | Feature/High | Agent concurrency-cap engine derived from the Constitution | **Verified absent** — no `concurrency_cap`/`AGENT_CONCURRENCY` anywhere in `scripts/`. §12.6/§12.12 caps are advisory only |
| 18 | `CON-616` | Feature/Med | Ship nothing unverified: release gate against the union of recent releases | Without it, "shipped" and "verified" stay decoupled — the §11.4.135/§11.4.236 gap |
| 19 | `CON-610` | Feature/High | Heartbeat as a root mechanism | §11.4.232(C) liveness truth-source has no shared implementation, so hung work still looks alive |
| 20 | `CON-611` | Feature/High | Detect endless working loops before and during execution | The runaway-loop failure mode is currently undetected until a human notices |
| 21 | `CON-619` | Feature/High | Bounded sessions and lanes: handoff watchdog, lane cap, context clearing | Directly bounds §11.4.141 token burn and the "session dies mid-work" loss |
| 22 | `CON-485` | Task/High | GitVerse release write path (`POST /releases`) is LIVE-UNPROVEN; list answers 404 | The release channel is claimed but never proven; §11.4.289 forbids shipping it as working |
| 23 | `CON-541` | Task/High | Regular recursive fetch+pull of all upstreams and submodules, wired into init/setup | §11.4.37 fetch-before-edit is per-session discipline with no enforced mechanism |
| 24 | `CON-624` | Task/High | PRs 48/49/50 open; anchor §11.4.301 claimed twice | Two mandates on one anchor number, and three PRs whose acceptance is owed — a numbering collision that breaks citation resolution |
| 25 | `CON-255` | Bug/Med | `fc_timer_run` keeps an ignored INT/QUIT only for the `'SIGINT'` `trap -p` spelling | A **reopened** signal-handling defect in the timer used by the fastcycle supervisor |
| 26 | `CON-456` | Bug/Med | `workable-items add` accepts a placeholder id the Markdown round trip drops | **Silent item loss** — exactly the class this inventory had to work around |
| 27 | `CON-030` | Bug/Med | full-suite runner `sub_paths` splits the status line on whitespace | A submodule path containing a space is mis-parsed, so the full-suite result is wrong for those paths |
| 28 | `CON-618` | Feature/High | Agent labels print model names only when `AGENT_LABEL_MODEL_NAMES` is on | §11.4.182 model-in-label is currently degraded by default |
| 29 | `CON-519` | Task/High | Sync-all-upstreams vehicle (round 11, **NO-GO**) has no tracker item on main | Reviewed work in NO-GO state with no item tracking its disposition — it can be lost (§11.4.197) |
| 30 | `CON-600` | Task/High | Consumer Constitution change-request backlog document + one item per open request | The umbrella without which consumer requests (this file's own neighbours) have no landing zone |

**Cohort note.** 19 further high-value items exist but are better worked as one batch than
individually — see §7.1 and §7.2. They are excluded from the 30 only because batching them is
the correct shape, not because they matter less.

---

## 6. (d) Duplicates found

The tracker is **far cleaner on duplication than expected**. Measured:

- **0** pairs of open items share a normalised title (`norm()` strips case, punctuation,
  backticked tokens and stop-words).
- **0** open items' titles match a **closed** item's title at ≥0.90 similarity — so there is no
  "already fixed but re-filed under a new number" class here.
- 42 open pairs reach ≥0.55 token-Jaccard on title+body; on inspection these are **families**
  (same code area, distinct defects), not duplicates.

### 6.1 Real duplicate (1)

| Duplicate | Duplicates | Evidence |
| --- | --- | --- |
| `CON-211` | `CON-164` | Both are the same decision — "one source of truth: `fkidx1,resolve1,resolve2`". `CON-164` states it on the registry side ("default runner patch set of `fk_index_patch.py` is the tested set"); `CON-211` on the writer side ("Writer default patch set of `codegraph_safe.sh` follows the `fk_index_patch.py` registry default"). Both are already satisfied in code: `scripts/codegraph/fk_index_patch.py:44-50` says "default: the TESTED set fkidx1,resolve1,resolve2" and `codegraph_safe.sh` says "one source of truth … today fkidx1,resolve1,resolve2". `CON-164` should carry the pair; `CON-211` is its duplicate |

### 6.2 Duplicate already resolved to a terminal item (recorded, not counted)

| Closed item | Superseded by | Evidence |
| --- | --- | --- |
| `CON-172` (`Obsolete (→ Fixed.md)`) | `CON-211` / `CON-164` | `CON-172` asked "should the `codegraph_safe.sh` writer default (`fkidx1,resolve1`) follow the CON-147 Option A runner default?" — the same question, answered and carried by `CON-164`/`CON-211` |

### 6.3 Duplicate family handled correctly — worth naming as the model

`CON-243` and `CON-549` (both `Obsolete`) and `CON-262` (open) are the same `run_all.sh`
rc-77-counted-as-FAIL subject. The two narrow instances were closed `Obsolete` while the wider
class stayed open in `CON-262` ("Wider SKIP class: suites and runners that print SKIP but exit 0,
and run_all.sh labels exit 77 FAIL"). That is the right shape. `scripts/run_all.sh` no longer
exists at the root (superseded by `run_full_suite.sh`, which documents rc 77 at line 82), so
`CON-262`'s remaining scope is the *wider* class only.

### 6.4 Near-duplicates that are NOT duplicates (do not merge)

| Pair | Why distinct |
| --- | --- |
| `CON-460`…`CON-475` (16 items) | Identical phrasing, **different refs**. Each names a different parked ref; each ref holds its own unique commits (§7.1). Merging them would lose per-ref accounting |
| `CON-373` / `CON-374` | Same class (code the guard cannot read), different syntactic form (`sh -s` vs function-body `sh`). Both independently **verified still broken** |
| `CON-238` / `CON-239` | L16 (NULL-only id register) vs L17 (leading-space id) — different fixtures |
| `CON-439` / `CON-440` / `CON-441` | Different surviving mutants (`RVA6` / `RVA5` / `RVA4`+`RVA18`) |
| `CON-530` / `CON-534` | `rc_gitea_binding`: too-few-columns vs loopback look-alike |

---

## 7. Cohorts that should be batched, not worked one by one

### 7.1 Parked refs — 16 items, **69 unique commits not on `main`** (`CON-460`…`CON-475`)

Every ref still resolves as a remote-tracking ref and still holds commits that are not on
`main` — measured with `git rev-list --count main..<ref>`:

| Ref named by | Unique commits vs `main` |
| --- | --- |
| `CON-460` `wip/continue-20261105/atm1217-replace` | 15 |
| `CON-474` `…/atm1041-v4-r7-20261013` | 9 |
| `CON-469` `wip/evidence-con017-94a1d28` | 7 |
| `CON-467` `…/atm1217_r9` | 5 |
| `CON-468` `wip/continue-20261105/census-followups` | 5 |
| `CON-466` `…/atm1217_r8` | 4 |
| `CON-473` `…/held_precheck-gate-20261012` | 4 |
| `CON-461`/`462`/`463` `…/atm1217-r3/r4/r5-20261013` | 3 each |
| `CON-464`/`465` `…/atm1217_r6/r7` | 3 each |
| `CON-472` `…/stash2_anchors_11_4_205_206` | 2 |
| `CON-470`/`471` `…/agentlabel_r7`, `…/issuerule_r7` | 1 each |
| `CON-475` `wip/continue-20261105b/ownership-wave2-r2` | 1 |

**69 commits of reviewed work sit off `main`.** Under §11.4.288(B)(4) a vehicle must land
ff-only or be retired with an explicit reason; these are neither. This is the single largest
concrete risk in the inventory, and it is one batch: triage each ref (land / supersede / retire
with a recorded reason), not 16 independent tasks. A related 3 items (`CON-476`/`477`/`478`)
cover "parked guard vehicle" worktrees; no worktree by those names is currently registered, so
their state was not established and they stay `open-actionable`.

### 7.2 Review follow-ups — the dominant production mode of the backlog

By far the largest structural class: items whose body opens *"Source: independent review of the
<X> vehicle … verdict GO-with-follow-ups"*. Clusters by parent: `CON-418`–`CON-422` (CON-416/417),
`CON-435`–`CON-459` (CON-425/CON-435), `CON-480`–`CON-485` (CON-479), `CON-489`–`CON-495`
(CON-097/CON-391), `CON-499`–`CON-505` (CON-496), `CON-522`–`CON-526` (CON-443/444),
`CON-527`–`CON-536` (CON-513/514/515), `CON-227`–`CON-234`, `CON-303`–`CON-310`.

This is healthy in origin — §11.4.276(G.2) *requires* minor findings to become tracked
follow-ups — but it means the queue is **structurally self-feeding**: each landed vehicle
manufactures a tranche of follow-ups. Any throughput plan has to budget for it explicitly.

### 7.3 Surviving-mutant test gaps

A distinct sub-class: `CON-439`, `CON-440`, `CON-441`, `CON-457`, `CON-458`, `CON-525`,
`CON-527`, `CON-528`, `CON-529`, `CON-017`, `CON-087`, `CON-113`, `CON-189`, `CON-224`,
`CON-430`, `CON-588`, `CON-227`. Each says "reviewer mutant X survives". They are cheap,
mechanical, and batch well (one harness change often kills several).

---

## 8. Honest boundaries

1. **Tier C is the weakest tier in this report.** ~430 items are `open-actionable` on the
   strength of the body's forward-looking `What`/`Acceptance` text plus the absence of any
   landing claim — not on an individual live probe. That is real evidence, but it is *not* the
   same evidence as the 27 probed items (§4.1). The TSV distinguishes the two.
2. **No item was closed or modified.** This is an inventory. Every DB write path was read-only.
3. **"already-done" is deliberately conservative.** I required the landing artefact to be
   opened. Where a "landed" phrase was only the item's *provenance* (§4.3), the item stays open.
   The true already-done count may be somewhat higher than 6, but not on the evidence available.
4. **`CON-640` and `CON-644` are not "wrong" — they are stale measurements.** Their remaining
   sub-claims (revision headers, README orphans; the badge-vs-initialisation distinction) may
   well still hold. They need one re-measurement each, then either re-scope or close.
5. **Not established:** whether the 55 `open-evidence-lost` items are still valid work. Their
   evidence is gone on this host; it may exist on another. They are neither condemned nor cleared.
6. **Not established:** the state of the three "parked guard vehicle" worktrees
   (`CON-476`/`477`/`478`) — no matching worktree is registered, so no verdict was reached.
7. **This inventory cannot tell you what to build first.** It can tell you what is real, what is
   already done, and what has lost its proof. Priority remains an operator decision.

---

## 9. Reproduction commands

```bash
cd /home/milosvasic/Projects/constitution

# The number this inventory answers to (546, not 549)
sqlite3 docs/workable_items.db "select count(*) from items
  where status not in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)',
                       'Completed (→ Fixed.md)','Obsolete (→ Fixed.md)');"

# The status x type matrix (§3)
sqlite3 docs/workable_items.db "select status,type,count(*) from items
  where status not in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)',
                       'Completed (→ Fixed.md)','Obsolete (→ Fixed.md)')
  group by status,type order by status,type;"

# Verdicts (§4)
awk -F'\t' 'NR>1{print $4}' docs/mission/v76/work_inventory.tsv | sort | uniq -c | sort -rn

# Finding 2.1 (description duplicates title), 2.2 (no criteria), 2.4 (never touched)
sqlite3 docs/workable_items.db "select count(*) from items where description=title
  and status not in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)',
                     'Completed (→ Fixed.md)','Obsolete (→ Fixed.md)');"
sqlite3 docs/workable_items.db "select count(*) from items where ifnull(closure_criteria,'')=''
  and status not in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)',
                     'Completed (→ Fixed.md)','Obsolete (→ Fixed.md)');"
sqlite3 docs/workable_items.db "select count(*) from items i
  where i.status not in ('Fixed (→ Fixed.md)','Implemented (→ Fixed.md)',
                         'Completed (→ Fixed.md)','Obsolete (→ Fixed.md)')
    and (select count(*) from item_history h where h.atm_id=i.atm_id and h.event_type<>'Opened')=0;"

# §7.1 the 69 unmerged commits (control needle: a ref that IS merged must print 0)
for r in wip/continue-20261105/atm1217-replace wip/review-pending-20261014/atm1217_r9; do
  ref=$(git for-each-ref --format='%(refname)' "refs/remotes/*/$r" | head -1)
  echo "$r unique=$(git rev-list --count main.."$ref")"
done

# §5 #1/#2 the guard bypass, with its control needle
python3 - <<'PY'
import json,subprocess
for cmd in ["rm -rf /home",                                   # control: must block
            "echo 'rm -rf /home' | sh -s foo",                # CON-373
            "f() ( sh ); echo 'rm -rf /home' | f"]:           # CON-374
    p=subprocess.run(['python3','scripts/hooks/guard-destructive-paths.py'],
        input=json.dumps({"hook_event_name":"PreToolUse","tool_name":"Bash",
                          "tool_input":{"command":cmd},
                          "cwd":"/home/milosvasic/Projects/constitution"}),
        capture_output=True,text=True)
    print(p.returncode, cmd[:40])
PY

# §4.4 Ready-for-testing evidence resolves (control: an absent path must print MISSING)
for f in docs/qa/con183_reproduction_2026_11_11.txt docs/qa/fixu_review/landing/review_fixu_fu.md; do
  [ -e "$f" ] && echo "PRESENT $f" || echo "MISSING $f"; done
```

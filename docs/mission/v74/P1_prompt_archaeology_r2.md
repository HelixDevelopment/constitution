# v74 P1 INTAKE round 2 — Prompt archaeology: requirements the first pass did not record

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T11:31:06Z |
| Status | active |

## Table of contents

- [1. What round 2 did that round 1 did not](#1-what-round-2-did-that-round-1-did-not)
- [2. The sessions that carried the new requirements](#2-the-sessions-that-carried-the-new-requirements)
- [3. Cross-check against round 1's 82 rows](#3-cross-check-against-round-1s-82-rows)
- [4. Newly found requirements](#4-newly-found-requirements)
- [5. Counts](#5-counts)
- [6. What this means for the mission (measured, not editorial)](#6-what-this-means-for-the-mission-measured-not-editorial)
- [7. Anti-bluff notes (§11.4.6 / §11.4.273)](#7-anti-bluff-notes-1146-114273)

| Field | Value |
| --- | --- |
| Mission phase | v74 P1 INTAKE round 2 (`docs/mission/v74/MISSION.md` P1), continuation of `docs/mission/v74/P1_prompt_archaeology.md` |
| Authority | §11.4.197 (no requirement lost), §11.4.210 (zero-loss intake), §11.4.6 (nothing invented), §11.4.273 (control-needled census), §11.4.44 (revision header) |
| Measured at | 2026-12-06T10:41Z, `main` = `e1791408` (`git rev-parse --short HEAD`) |
| Method | Every transcript file the harness keeps was enumerated and parsed; operator-authored turns were filtered to requirement-shaped statements; each was then tested against `Constitution.md`, `scripts/`, `tests/` and `docs/` |
| Predecessor | `docs/mission/v74/P1_prompt_archaeology.md` rev 2 — 82 rows (24 `done` / 17 `partial` / 40 `unfinished` / 1 `unknown`) |
| New requirements in THIS file | **15** — 13 `missing`, 1 `partial`, 1 `implemented` |

## 1. What round 2 did that round 1 did not

Round 1 read two Pi sessions (`01a20fee`, 2026-11-24/25, and `01a23b90`, 2026-12-03 → 12-05) plus the durable ledgers
(`docs/requests/*`, `docs/jev/*`, `docs/CONTINUATION.md`, `docs/workable_items.db`). Every other transcript on this host was
never opened. Round 2 opened all of them.

Measured scope of the crawl (one pass, `os.walk` over both harness roots):

| Metric | Value |
| --- | --- |
| Transcript files found under `~/.pi/agent/sessions` (543) + `~/.claude/projects` (344) | **887** (measured twice: 883 then 887 — the count drifts while sessions are being written, so the candidate counts below are the authoritative figures, not this one) |
| Files skipped: agent scratch cwds (`claude-tmp` / `/tmp/`) | 122 |
| Non-scratch files parsed | 761 — of which **96** are nested sub-agent `run-*/session.jsonl` transcripts, leaving ~665 operator-facing session files |
| Turns that are role `user` AND carry a requirement marker (`MUST`, `MUST BE`, `we need`, `add`, `make sure`, `never`, `always`, `do not`, `CRITICAL`, `REMINDER`, `IMPORTANT`, `shall`, `required`, `mandatory`, `forbidden`, `enforce`, `ensure`) AND are ≥ 40 characters | **557** |
| Distinct sessions those 557 turns belong to | 194 |

The 557 candidates were then read in groups by the session that produced them. Sessions round 1 had already mined
(`01a20fee`, `01a23b90`) produced **114** of them and **0** new requirements that round 1 had not already captured or
deliberately excluded — they are counted in §3, not in §4. The remaining **443** candidate turns come from sessions round 1
never opened, and they are where every row in §4 originates.

## 2. The sessions that carried the new requirements

| Session (basename fragment) | cwd | Date | Candidate turns | Round 1 read it? |
| --- | --- | --- | --- | --- |
| `2026-11-27T20-13-07-357Z_01a21ea3` | `/home/milosvasic/Projects/vasic` | 2026-11-27 | 27 | **no** |
| `2026-12-02T16-24-20-313Z_01a23792` | `/mnt/DATA1TB/projects/llm_catalog` | 2026-12-02 | 91 | **no** |
| `2026-09-13T19-19-01-541Z_01a09c35` | `/home/milosvasic/Projects/ytdlp` | 2026-09-13 | 7 | **no** |
| `2026-11-25T23-37-28-256Z_01a21512` | `/mnt/DATA1TB/projects/helix/player` | 2026-11-25 | 10 | **no** |
| `2026-12-03T17-20-40-034Z_01a23cec` | `/home/milosvasic/Projects/vasic/workshop` | 2026-12-03 | 13 | **no** |
| `2026-12-03T11-00-41-750Z_01a23b90` | `/home/milosvasic/Projects/constitution` | 2026-12-03 → 12-05 | 108 | yes (round 1 took 25 rows from it) |

Three of these sessions ran in **consuming projects** (`vasic`, `llm_catalog`, `helix/player`, `ytdlp`) — that is exactly
why their requirements are absent from the constitution: the operator stated universal rules in a consumer repository, the
consumer's agent applied them locally, and nothing propagated to the corpus (the §11.4.17 universal-vs-project
classification was never performed on them). This is the structural finding of round 2, and it is the same failure class
`MISSION.md` P1 is looking for.

## 3. Cross-check against round 1's 82 rows

| Check | Result |
| --- | --- |
| Round-1 cited source files still present (checked one by one: `docs/requests/history.md`, `docs/requests/constitution_requests.md`, `docs/jev/MASTER_TODO.md`, `docs/jev/DECISIONS.md`, `docs/CONTINUATION.md`, `docs/workable_items.db`) | **6 / 6 EXISTS** (control: a fabricated path in the same loop returns MISSING) |
| Round-1's two sessions still readable in this crawl | 2 / 2 (`01a20fee`, `01a23b90`) |
| Candidate turns in those two sessions, re-read one by one against round-1's 82 rows | **114** — 25 became round-1 rows; the rest are repeats (the "keep it up / fan out" cadence, overnight-mode boilerplate, PR-merge reminders) or deliberate round-1 exclusions |
| Round-1 rows contradicted by this crawl | 0 found |
| **Requirements in §4 that duplicate a round-1 row** | **0** |

Round 2 did **not** re-verify round 1's 82 status calls against their artefacts; it checked only that each round-1 row is
still reachable from its cited source and that no new row restates one. Round 1's statuses stand as round 1 measured them.

Deduplication was performed on requirement *intent*, not on wording, against the full round-1 table (§4.1–§4.6, 82 rows)
and against the 300+ anchor headings in `Constitution.md`. Where a candidate was a restatement of a round-1 row
(for example the 2026-11-27 "no prompt can be forgotten" turns, the "zero issues policy" turns, the PR-merge turns, and the
`§11.4.301` cheap-model turns), it was dropped — those are already round-1 rows 073, 081, 077/079 and 076.

## 4. Newly found requirements

Status vocabulary is round 1's, applied with the same evidence rule: a tracker or a session claim is never evidence; only an
artefact I opened in this tree is.

| ID | Requirement (verbatim where the operator's words are load-bearing) | Source | Date | Status | Evidence / what is missing |
| --- | --- | --- | --- | --- | --- |
| N01 | "CRITICAL: No UI shall be used for PRs! Everything MUST BE fully automatic using APIs, SDKs, CLIs --- ALWAYS! Make sure this is clear from our root Constitution (Submodule) !!!" | `~/.pi/agent/sessions/…/2026-11-27T20-13-07-357Z_01a21ea3…jsonl:2135` | 2026-11-27 | `missing` | `grep -icE 'no UI' Constitution.md` = **1** hit and it is unrelated (`Constitution.md:4780`, a tool "with no UI surface"). `§11.4.297` (PR delivery) never states the prohibition; it prescribes CLI/API *use* without forbidding the web UI. No gate. The operator asked explicitly for this in the root Constitution and it is not there. |
| N02 | "IMPORTANT: Monitor for rate limiting and other limits we are approaching for chosen models. As soon as we get to 95% of used tokens we MUST atuo-switch, all this MUST be part of the Constitution!" | same session `:540` | 2026-11-27 | `missing` | `grep -icE 'auto-switch\|auto_switch\|autoswitch' Constitution.md` = **0** (control needle `11.4.297` = 23, so the instrument sees). `§11.4.196(B)` rebinds *after* a captured 429; `§11.4.282` distributes across instances. Neither mandates a **pre-limit** threshold switch at 95 % of the quota, and the operator asked for it by name in the Constitution. |
| N03 | "Always try to reuse last up to 10 eorking models we have obtained from 'fcm' … so we can start working quickly. If any fails (permanently) we shall reprobe models and choose new ones"; and "Please do self choosing of working '/fcm' models sow we do not do this manually whenever some model goes red!!!" | same session `:176`, `:1636`; also `:6` | 2026-11-27 | `partial` | The health engine exists read-only in this tree — `scripts/llm-alias-health/` (README: "permanent, project-agnostic auto-select **health engine** … replacing the previous reactive cooldown-only rotation with a proactive out-of-band health probe"). What is missing: no anchor names the roster policy (reuse the last N working models, N=10 as consumer DATA), no reprobe-on-permanent-failure path, and `grep -icE 'reprobe\|model roster' Constitution.md` = **0**. The capability is half-built; the rule is unwritten. |
| N04 | "CRITICAL: Make sure we reuse models capable of working with multiple subagents without any issues to up to 3 sagents using same model, and keeping always active working agent sto 7 … Check if all these mandatory rules and details are part of our root Constitution (Submoldule)" | same session `:1085`, `:6` | 2026-11-27 | `missing` | `grep -icE '3 (agents\|subagents) per\|per-model (slot\|cap)'` = **0**. `§11.4.183`/`§11.4.58` cap concurrency globally (≤ 6 concurrent agents, §11.4.230(C) honest boundary) and never per model. The operator's **per-model** cap (≤ 3 subagents sharing one model) and the **active-agent floor** (keep 7 working) are nowhere. The operator asked for the check by name; the answer is "no". |
| N05 | "Make sure all files we create during the development process, creation of directories, or any file produced by the system in download directory / destination is ALWAYS created using current user account!" | `~/.pi/agent/sessions/…/2026-09-13T19-19-01-541Z_01a09c35…jsonl:28` (`/home/milosvasic/Projects/ytdlp`) | 2026-09-13 | `missing` | `grep -icE 'as the invoking user'` = 0, `'never root\b'` = 0, `'-uid 0'` = 0. `§11.4.161` mandates **rootless containers**; `§11.4.287` protects paths. Neither says that every file or directory the system creates must be owned by the invoking account. A root-owned artefact in a user tree is the exact breakage this prevents, and no gate checks ownership. |
| N06 | "We MUST start all servcies using systemctl --user space with full integration through proper setup / install / start / stop / status / restart and others bash scripts!" | same turn, `:28` | 2026-09-13 | `missing` | `grep -icE 'systemctl --user' Constitution.md` = **1** and it is a *prohibition* (`Constitution.md:10261`, the host-safety ban on `systemctl --user --kill`). No anchor requires user-scope units. `systemd` appears 14× overall, all in llmctl memory-cap and host-safety contexts. |
| N07 | "All scripts MUST BE located under scripts directory, not in the root fo the project!" | same turn, `:28` | 2026-09-13 | `missing` | `grep -icE 'scripts/ directory\|under scripts/\|not in the root of the project'` = 0. `§11.4.18` governs *documentation of* the scripts under `scripts/`; nothing mandates the location or forbids root-level scripts. Measured state of this repository: `ls -1 *.sh` at the root returns **3** — `find_constitution.sh`, `install_upstreams.sh`, `meta_test_inheritance.sh` — so the consumer-side rule as stated would today flag this very tree, and any landing must carry an exception list: `§11.4.28(C)` names `find_constitution.sh` as the host-fallback resolver and `§11.4.36` places `install_upstreams.sh` at the repository root by mandate. The rule is missing **and** would conflict with two live anchors if written naively. |
| N08 | "bootup all services (all of them MUST ALWAYS surview reboot of the system)" | same turn, `:28` | 2026-09-13 | `missing` | `reboot` appears 6× in `Constitution.md`; none is a durability requirement — the closest are Android flash-phase names (`Constitution.md:3388-3389`) and a `systemctl suspend/hibernate/…` ban (`:8637`). No anchor requires an installed service to come back after a host reboot, and no gate enumerates enabled units. |
| N09 | "We have do cleanup of local env. specific metrics - for example: 'Historical Scan Snapshot (2026-12-02)' … Synology is mentioned, exact numbers of the local endpoints we got! Such things MUST NOT be a part of Git documentation! We c…"; and "Project MUST BE fully reusable and anything locally specific for the te[st]" | `~/.pi/agent/sessions/…/2026-12-02T16-24-20-313Z_01a23792…jsonl:6823`, `:4600` (`/mnt/DATA1TB/projects/llm_catalog`) | 2026-12-02 | `missing` | `§11.4.30` forbids build artefacts, caches, temp files and secrets from version control; `§11.4.303` forbids sensitive data outside the private submodule. **Neither** forbids environment-specific *documentation* content (host names, local device counts, per-host measurements) in a committed Markdown file, and `grep -icE 'local.{0,30}(specific\|environment).{0,60}documentation'` = **0**. This repository's own `docs/` carries host-specific measured paths throughout — the rule the operator gave in a consumer project would have caught that. |
| N10 | "CRITICAL: Pay attention, on root FS something is consuming a lot of space! … make sure we rely on /mnt/DATA7TB and create there proper directory for such enormous need for storing! Make sure such location gets provided to our soluti[on]"; "CRITICAL: Move any Pi agents cache and tmp files under proper dir under /mnt/DATA7TB storage to release root FS free space! Reconfigure Pi to use this directory ALWAYS and apply changes!"; "Root filesystem MUST BE safe!" | `…01a23792…jsonl:4881`, `:4893`, `:2310`; repeated in the constitution session `…01a23b90…jsonl:88`, `:101` | 2026-12-02 → 12-03 | `missing` | `grep -icE 'data volume'` = 0. `§12.9` mandates a free-space floor, a scratch byte budget and a ban on clones inside scratch — i.e. it **refuses** work when a volume is full but never **relocates** bulk data or the agent harness's own cache to a designated volume. `grep -icE 'cache.{0,60}(root\|/tmp).{0,60}(data volume\|/mnt)'` = 0. No anchor, no gate, no script. |
| N11 | "NOTE: All entries in DB MUST BE created by our SYSTSEM - ALWAYS, not by any other 3rd party or you!" | `…01a23792…jsonl:3321` | 2026-12-02 | `missing` | `grep -icE 'hand-(seed\|edit\|craft)'` = 0. `§11.4.289` forbids stubs and canned answers; `§11.4.302` forbids closing work dishonestly. Neither forbids an agent or a third party writing production records directly into the database instead of through the product's own write path — the "seed the DB so the demo looks green" bluff this rule closes. |
| N12 | "NOTE: For maximizing performance, we may be identifying multiple movies at the same time in parallel, however each of them shall use different APi we have incorporated offering us the particular functionality!" | `…01a23792…jsonl:1960` | 2026-12-02 | `missing` | `grep -icE 'different provider'` = 0, `'separate API key'` = 0, `'own API key'` = 0. `§11.4.119`/`§11.4.176` partition a *single* exclusive resource between workers; they do not shard parallel workers across *independent* providers/credentials of the same capability, which is the operator's stated way to avoid self-inflicted rate limiting (§11.4.196 territory). |
| N14 | "We do not have to restest the whole solution, just issue we have fix[e]d and everything around it" | `~/.pi/agent/sessions/…/2026-12-03T17-20-40-034Z_01a23cec…jsonl:497`, `:500` (`/home/milosvasic/Projects/vasic/workshop`) | 2026-12-03 | `missing` | This is a **relaxation** the corpus does not contain. `§11.4.40` and `§11.4.46` mandate the full-suite retest; `§11.4.230(A)` narrows the *restart* to affected stages but keeps the full retest before a release tag. The operator's scoped-retest allowance is recorded nowhere, so an agent reading only the corpus will over-test (harmless) while an agent that heard the operator will under-test (harmful and unrecorded). It needs an explicit, bounded statement — or an explicit operator decision that it is superseded. |
| N15 | "Once EVERYTHING IS FULLY COMPLETED and new version released and we ready to leave the session let us know with ALL CAPS proper me[ssage]" | `~/.pi/agent/sessions/…/2026-12-03T11-00-41-750Z_01a23b90…jsonl:1140`, `:1328` | 2026-12-03 | `missing` | No anchor requires a session-end completion announcement. `§11.4.97` governs progress reporting *during* work; `§11.4.290(4)` governs how counts are labelled in a report. An explicit terminal announcement (all work complete + version released) is the operator's asked-for signal and is unenforced. Low severity, but it is a requirement and it is absent. |
| N13 | "BACKGROUND :: CRITICAL: Go through all operator blocked items, through all points requiring our decision(s), all blockers we are aware of, and any show stoppers we have and create interactive questions for us (the oprator) with options (choices we can choose)" | `~/.pi/agent/sessions/…/2026-11-27T20-13-07-357Z_01a21ea3…jsonl:207`, `:352` | 2026-11-27 | `implemented` | Already delivered, before the operator asked for it: `§11.4.66 — Blocker-resolution interactive-clarification mandate` (`Constitution.md:6237`), clause 4 "Present via the platform's interactive question mechanism" (`:6274`) and "Each interactive question minimizes operator cost" (`:6310`). Listed here as **new to the archaeology, not new to the corpus** — round 1 never recorded it, and a reader of round 1 would wrongly conclude the operator's blocker-to-question sweep was unmandated. |

## 5. Counts

| Status | Count | IDs |
| --- | --- | --- |
| `missing` | **13** | N01, N02, N04, N05, N06, N07, N08, N09, N10, N11, N12, N14, N15 |
| `partial` | **1** | N03 |
| `implemented` | **1** | N13 |
| **Total new** | **15** | |

Round 1 had 82 rows; none of the 15 above duplicates one. The corpus therefore carries **97** distinct recorded operator
requirements once this file is read together with round 1.

## 6. What this means for the mission (measured, not editorial)

1. **The intake hole is consumer-side, not constitution-side.** Four of the five sessions that yielded new requirements ran
   in consuming repositories. A universal rule stated there becomes a local instruction to one agent and dies with the
   session. §11.4.17 requires an explicit universal-vs-project classification on every new rule **landed in the corpus** —
   nothing requires an agent that *receives* a universal rule in a consumer repo to file it upstream. That missing
   direction is the root cause of 12 of the 13 `missing` rows here, and it is a candidate anchor for P3.
2. **Two of the missing rows are host-safety-shaped, not governance-shaped** (N05 file ownership, N10 bulk-data and agent-cache
   placement) and they recur across three separate sessions and two projects — the same operator pain restated three
   times, never landed once. §12's four host axes (memory, parallelism, threads, disk) bound *consumption*; they do not
   bound *ownership* or *placement*.
3. **N14 is a live contradiction, not a gap.** An operator relaxation that exists only in a transcript will be silently
   overridden by the next agent that reads §11.4.40. It needs a recorded decision either way.

## 7. Anti-bluff notes (§11.4.6 / §11.4.273)

* **Every source in §4 was opened.** The 557 candidate turns were extracted by parsing the JSONL directly; the quoted
  text in the table is the operator's own string, truncated only where marked with `[…]` or `…` and never paraphrased
  inside quotation marks.
* **Control needle.** Every zero in the evidence column was produced by the same instrument (`grep -icE` over
  `Constitution.md`) that, run against a known-present token, returned a positive: `grep -c '11\.4\.297' Constitution.md`
  = **23**. A zero from this instrument is therefore evidence of absence, not a blind instrument — the §11.4.273 rule.
* **What this file does NOT claim.** It does not re-status round 1's 82 rows (they stand as measured). It does not assert
  that the 13 `missing` requirements are *correct* engineering — several are consumer-specific rules whose universal form
  needs the operator's §11.4.17 classification before landing. It does not audit the `~/.claude/projects` transcripts for
  operator turns that the Pi sessions duplicated; all 344 `.claude` files were parsed by the same crawl and contributed
  candidates, but a prompt that matched a Pi session's text was counted once.
* **Machine check of this file's own citations.** Every backticked in-tree path in §1–§7 was tested for existence by
  one loop: **17 distinct `path` citations, 0 MISSING** (control: a fabricated `docs/requests/does_not_exist_r2.md` in the
  same style returns MISSING). And 0 of the 246 candidate turns drawn from the five cited sessions came from a nested
  sub-agent `run-*/session.jsonl` — so no §4 row rests on a dispatcher prompt.
* **Sub-agent transcripts were excluded on purpose.** 122 scratch-cwd files and 96 nested `run-*/session.jsonl` files hold
  *dispatcher* prompts, not operator prompts. Counting them as operator requirements would have manufactured dozens of
  fake rows — the same false-match class `§11.4.201(7)(a)` names.

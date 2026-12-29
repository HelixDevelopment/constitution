# Operator request history — this repository

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-05 |
| Last modified | 2026-12-29T17:45:00Z |
| Status | active; **reconstruction** for requests before 2026-12-05 (§1); **measured capture** from 2026-12-07 onward (§1.1) |
| Anchor | §11.4.208 (project-local, append-only, newest-first operator-request ledger) with §11.4.210 (capture must be mechanical) |
| Scope | Requests the operator made **to this repository** (HelixDevelopment/HelixConstitution, the helix constitution canon). Requests the operator made to a *consuming* project about this repository are recorded by that project and summarised here only where this repository's own record cites them |
| Tracked items | `CON-645` (the capture hook is not wired, which is why §1 exists) — refined by §1.1: the `UserPromptSubmit` hook is still owed, but the harness transcript does record prompts, timestamps and the model in force, so rows can be populated from a primary record without inventing anything |

## Table of contents

- [1. What this file is, and the boundary of the reconstruction](#1-what-this-file-is-and-the-boundary-of-the-reconstruction)
- [1.1 The capture source that exists from 2026-12-07 onward (measured)](#11-the-capture-source-that-exists-from-2026-12-07-onward-measured)
- [1.2 Backfill of 2026-12-09 to 2026-12-27 (reconstruction boundary)](#12-backfill-of-2026-12-09-to-2026-12-27-reconstruction-boundary-written-2026-12-27)
- [1.3 Backfill of 2026-12-27 to 2026-12-29](#13-backfill-of-2026-12-27-to-2026-12-29-written-2026-12-29-revised-after-review-round-1)
- [2. The ledger (newest first)](#2-the-ledger-newest-first)
- [3. What this ledger proves about the project](#3-what-this-ledger-proves-about-the-project)
- [4. Append protocol (for the next row)](#4-append-protocol-for-the-next-row)


## 1. What this file is, and the boundary of the reconstruction

This file is the operator-request ledger for this repository: one row per operator request, newest
first, with the request's content, the timestamp **including an explicit timezone**, the track that
processed it, the alias that took the work, and the model + effort used. `[VERIFIED]`

**It is a reconstruction, written 2026-12-05, and its boundary is this:** before this date no ledger
existed. `docs/requests/history.md` was absent from the tree, there is no `.claude/settings.json` in
this repository, and no `UserPromptSubmit` writer anywhere appends operator prompts — grepping
`UserPromptSubmit` across `scripts/` returns only `action_prefix_expand.sh`, `credscan_hook.py`,
`cm_label_sync_hooks.sh` and their tests, none of which writes a request row. So for the whole history
of this project the operator's prompts were captured only **indirectly**: as verbatim quotations inside
anchor text, as quoted mandates in `CHANGELOG.md`, as relayed-decision records under
`docs/operator_decisions/`, as request-ids inside `docs/requests/constitution_requests.md`, and as
commit messages. `CON-645` tracks the wiring; this file records what those secondary sources prove and
marks everything else `UNKNOWN`. `[VERIFIED]`

**Consequently, most rows below have `track`, `alias`, `model` and `effort` = `UNKNOWN`.** That is not
laziness and it is not a placeholder: those fields were never recorded at the time, and §11.4.6 forbids
inventing a timestamp, an alias or a model. Where a source states a time *with* a zone, the zone is
quoted; where a source states only a date, the time is `UNKNOWN`; where a source says a request was
relayed from an interactive answer, it is marked **relayed, not verbatim**.

Expectation for the reader: a ledger that is honest about a systematic capture gap is worth more than
one that back-fills plausible values. `[VERIFIED]`

## 1.1 The capture source that exists from 2026-12-07 onward (measured)

Section §1's premise — "no prompt is captured anywhere" — is true for a `UserPromptSubmit` hook and
**false for the harness**, and that distinction changes what this ledger can honestly claim. Measured
on 2026-12-07: the runtime is **Pi**, not Claude Code, and Pi writes a full session transcript at
`~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/` (the live file while these rows were
written: `2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl`, 50.4 MB, still being
appended). Each line is a JSON envelope with a `timestamp` in **UTC** (`Z`) and a `type`, and three of
those types are exactly the fields §11.4.208 asks for, measured rather than recollected: `[VERIFIED]`

| Envelope `type` | Fields | Supplies |
| --- | --- | --- |
| `message` with `message.role = "user"` | `timestamp`, `message.content[].text` | the request **content verbatim** and its **accepted time** |
| `model_change` | `timestamp`, `provider`, `modelId` | the **alias/provider and model in force** at that moment |
| `thinking_level_change` | `timestamp`, `thinkingLevel` | the **effort** the runtime recorded (`off` / `low` / `high`) |

**Coverage, measured on 2026-12-07 (UTC).** 66 `role=user` envelopes exist for that day. Ten of them
are injected skill blocks (`<skill name=…>` preamble, harness detail, **not** operator prompts). Of the
56 operator-authored messages, the **8 distinct substantive requests are rowed in §2 below**; the rest
of that day's operator messages are **not yet rowed** — they are recoverable with the extractor in
§4 step 0 and that gap is owed as tracked work, not passed over in silence. Across the whole transcript
(2026-12-03 → 2026-12-07) there are **295** `role=user` envelopes of which **18** are injected skill blocks,
leaving **277** operator-authored messages; §1's reconstruction remains the primary source for everything
before 2026-12-05. `[VERIFIED]`

**Two field caveats, stated so no reader over-reads a value.**

1. **Alias.** Pi exposes *providers* (`deepseek`, `anthropic`, `fcm-openrouter`), not Claude Toolkit
aliases. The Alias column below records the **provider measured in force** at each request, which is the
alias-layer fact that actually exists in this runtime. Which **account slot** within a provider was in
force is `UNKNOWN`: `~/.pi/agent/msub-slots/` holds one OAuth entry per provider (`anthropic`,
`kimi-coding`) and the transcript records no slot selection (measured 2026-12-07).
2. **Effort.** The runtime records `thinkingLevel` (`off` / `low` / `high`), **not** the §11.4.231(F.2)
ladder (`low` < `medium` < `high` < `xhigh` < `max`). The column quotes the measured thinking level and
never maps it onto the ladder; per §11.4.231(F.2) the harness reports what it reports, and a `?`-grade
value is never upgraded by inference.

**No request in §2 is dated 2026-12-08.** Every row's time is read from the transcript or from git, and
both read **2026-12-07** (UTC, with local CET equivalents). Measured, not asserted: the pre-revision
file carried 0 occurrences of `2026-12-08`
(`git show 318e1ec5:docs/requests/history.md | grep -c 2026-12-08` → `0`), and this revision introduces
the phrase only in this paragraph to say so. `[VERIFIED]`

## 1.2 Backfill of 2026-12-09 to 2026-12-27 (reconstruction boundary, written 2026-12-27)

Revision 6 adds one row per day or per group of asks for **2026-12-09 to 2026-12-26**. Sources, all read-only: the
prompt-history audit reports (parts 2 to 4, kept outside the repository under the audit working directory), the
genuine user messages extracted from the Claude Code transcripts (UTC timestamps; CET is UTC+1 in December), and
the auto-memory decision notes. **This is a reconstruction, not mechanical capture**: the `UserPromptSubmit` capture hook
(`CON-645`, §11.4.210) is still not wired, so track, alias, model and effort are literally `UNKNOWN` unless a source
states them. Request text is paraphrased unless the row says **verbatim**. Repeated nudges ("fan out subagents",
"keep it up, check progress") are folded into one row per day. No credential, password, host login or account name
appears in any row, and none may be added: one operator message of 2026-12-02 and one of 2026-12-18 contained
credentials in plain text; those values are in the transcripts only and their rotation is not recorded (gap
`W3-07`/`A49`, §11.4.10). Rows of 2026-12-10 to 2026-12-12, 2026-12-17 and 2026-12-25 are absent: no source read by the audit covered them, although the memory notes show operator activity on 2026-12-17 and 2026-12-25
(**UNKNOWN**, not "no requests"). Coverage after this revision is still far below the roughly 400 operator prompts of
2026-12-03 to 2026-12-09 and the 222 genuine messages of 2026-12-15 to 2026-12-26 that the audit counted.


## 1.3 Backfill of 2026-12-27 to 2026-12-29 (written 2026-12-29, revised after review round 1)

Revision 7 adds rows for 2026-12-27 to 2026-12-29, read from the Claude Code transcript of the conductor session (UTC timestamps; CET is UTC+1 in December). Genuine operator turns are plain user entries, queued messages stored as queue attachments, and answers to the question dialog; task notifications, subagent hand-backs, cross-session messages and system reminders are not counted. The model is the one the transcript reports for that session; effort, track and alias are not recorded there and stay `UNKNOWN`. Texts are condensed paraphrases unless a row quotes with quotation marks; typos are not reproduced as quotes. Dialog answers are relayed, not verbatim. Known gaps (UNCONFIRMED, not "no requests"): a `19:12Z` 2026-12-27 message named by the reviewer was not found by the extractor; same-day plain nudges of 2026-12-27 and 2026-12-28 are folded into fewer rows. No credential or account name appears.

## 2. The ledger (newest first)

Columns: **ID** · **Request** (content, with the verbatim excerpt where one survives and its source) ·
**Accepted** (date, time, zone) · **Track** · **Alias** · **Model / effort** · **Where it went**.

| ID | Request | Accepted | Track | Alias | Model / effort | Where it went |
| --- | --- | --- | --- | --- | --- | --- |
| `R-2026-12-29T13-36Z` | CRITICAL reminder: take care not to break the proper use and the real-time calibration of the TypeSafe.ai Jev model and the other decision models the project supports (the operator typed "preoper use"; read as "proper use", UNCONFIRMED but the operator's later reminder of the same day spells "proper use"). They were used regularly, must stay in regular use and be fully calibrated in real time and finely tuned; nothing of those features may be broken, corrupted or lost (paraphrase) | `2026-12-29T13:36Z` **UTC** (= 14:36 CET); reminder repeated later that day | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Applied as a constraint on the speed-plan work (PR #165 cache-adapter review, PR #164); no separate tracker item known (`UNKNOWN`) |
| `R-2026-12-29T13-23Z` | Dialog decision (relayed, not verbatim): PR 164 (S3 precheck) used its 3 review rounds; answer "One narrow confirmation round" | `2026-12-29T13:23Z` **UTC** (= 14:23 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #164 round 4 narrow check (GO-with-follow-ups) |
| `R-2026-12-29T12-19Z` | Dialog decision (relayed, not verbatim): PR 164 round 2 finding N3 (hard-coded 1500 changed-line limit); answer "Config key + per-PR recorded exception" | `2026-12-29T12:19Z` **UTC** (= 13:19 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #164 round-2 fixes |
| `R-2026-12-29T09-29Z` | "ask us NOW any open questions to unblock" (verbatim). Answers in the question dialog (relayed, not verbatim): drop S5 and close PR 163; redesign S3 (PR 164) now; close PR 147 as superseded; after the V74 tag stop and wait for V75 materials; then close PR 148 as superseded, fix PR 135 with a small structural fix, regenerate the docs-sync PR (old PR 100) from current main; at `10:35Z` confirm staging `.claude/settings.json` for WP10 in its own worktree and running that suite | `2026-12-29T09:29Z` **UTC** (= 10:29 CET); answers `09:30Z`, `09:31Z`, `10:35Z` | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | This branch regenerates the docs-sync PR; PRs 163, 147, 148 closed by the conductor |
| `R-2026-12-29T09-28Z` | "fan out dedicated skilled subagents! rise all caps as much as needed! keep it up! keep it up to the finalizations we wait!!!" (verbatim; same wording sent at `19:34Z` and `22:23Z` on 2026-12-28 and folded here) | `2026-12-29T09:28Z` **UTC** (= 10:28 CET); earlier sends `2026-12-28T19:34Z` and `22:23Z` (= 23:23 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Standing default (§11.4.230(C), §11.4.183); no item |
| `R-2026-12-28T21-58Z` | Dialog decisions on the speed plan v3 (relayed, not verbatim): run the safe three packages now and the rest after the V74 tag; a structural replacement after the round-3 cap inherits the used rounds; a mid-risk (T2) change may land while its long mutation families run in the background, never for tags; reviewers per tier reduced to 1 for T0-T2 and 2 only for T3, and a GO kept across a clean base merge for non-T3 (the last two answered "Yes to both") | `2026-12-28T21:58Z` **UTC** (= 22:58 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Speed plan v3 and `docs/guides/review_speed_process.md`; a keyword search of `docs/` on main found no record of the inherit-rounds answer (UNCONFIRMED) |
| `R-2026-12-28T21-49Z` | Dialog decisions after the five speed-study reports (relayed, not verbatim): take the full speed package; use one Sonnet-class review instead of Opus xhigh for the T0 (doc-only) tier | `2026-12-28T21:49Z` **UTC** (= 22:49 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Speed plan v3; the Sonnet-for-T0 answer was not found recorded in `docs/` (UNCONFIRMED) |
| `R-2026-12-28T21-32Z` | "keep it up! do not stop until full delivery of everything we expect to have!!!" (paraphrase of a message with typos) | `2026-12-28T21:32Z` **UTC** (= 22:32 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Loop done-condition (§11.4.126); no item |
| `R-2026-12-28T21-31Z` | IMPORTANT: fan out more independent specialised agents; run exhaustive deep (web) research rounds with exhaustive analysis and planning for the most proper solutions (paraphrased) | `2026-12-28T21:31Z` **UTC** (= 22:31 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Speed-study audit and speed waves S0 to S14 (PR #162, #164) |
| `R-2026-12-28T21-30Z` | CRITICAL: the development process is absolutely inefficient, with endless rounds in a loop with many gates and mutation checks; this MUST be solved and delivery times cut at least 10 times (paraphrased from a message with typos; repeats the 2026-12-24 order) | `2026-12-28T21:30Z` **UTC** (= 22:30 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Speed plan PRs #162, #164 and `docs/guides/review_speed_process.md`; measured gain is not 10x (UNCONFIRMED, gap W3-21) |
| `R-2026-12-28T20-13Z` | Dialog decision (relayed, not verbatim): PR 161 narrow check found one small finding (R1, tools creating state files on first use); answer "Text-only commit, then land" | `2026-12-28T20:13Z` **UTC** (= 21:13 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #161 landed |
| `R-2026-12-28T18-33Z` | Dialog decision (relayed, not verbatim): PR 161 narrow check NO-GO on two small gaps; answer "One more tiny fix round". Same minute: "fan out dedicated skilled subagents! rise all caps as much as needed! keep it up!" | `2026-12-28T18:33Z` **UTC** (= 19:33 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #161 |
| `R-2026-12-28T15-34Z` | Dialog decision (relayed, not verbatim): PR 161 (allow-list shadow router, replacing PR 152) hit the round cap with two important findings; answer "One narrow repair round" | `2026-12-28T15:34Z` **UTC** (= 16:34 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #161 |
| `R-2026-12-28T10-27Z` | Status and finalisation nudges of the day (paraphrase; the operator's typos are not reproduced and no text here is a verbatim quote): a question how progress stands and how close everything is to being merged to main so finalisation work on production V74 can start (`10:27Z`, repeated `11:38Z`); "keep it up" (`10:27Z`, `11:38Z`); fan out dedicated skilled subagents and raise the all-caps as needed (`10:26Z` queued, `11:39Z`); keep going, do not stop (`18:34Z`) | `2026-12-28T10:26Z` to `18:34Z` **UTC** (= 11:26 to 19:34 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Progress answers only; no item |
| `R-2026-12-28T10-26Z` | Dialog decision (relayed, not verbatim): PR 152 (shadow context router) NO-GO in its final round 3; answer "Structural replacement" | `2026-12-28T10:26Z` **UTC** (= 11:26 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #161 replaced PR 152 |
| `R-2026-12-27T22-57Z` | Pasted instruction "autonomous overnight development mode" (queued): the operator is away 10+ hours; work fully autonomously without stopping or blocking, with maximal efficiency and quality (paraphrase of the pasted text; its details are not reproduced). An earlier send at `19:12Z` named in the review could not be found by my extractor (UNCONFIRMED); the same text also appears on 2026-12-23 and 2026-12-25 (not rowed here) | `2026-12-27T22:57Z` **UTC** (= 23:57 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Standing loop mode (§11.4.126) |
| `R-2026-12-27T21-18Z` | Dialog decision (relayed, not verbatim): PR 155 NO-GO in round 2 for a one-cell line number; answer "One-cell fix, narrow check". Queued the same minute: fan out more subagents. A further fan-out message at `22:56Z` (paraphrase) | `2026-12-27T21:18Z` **UTC** (= 22:18 CET); `22:56Z` | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PR #155 |
| `R-2026-12-27T18-06Z` | Dialog decision (relayed, not verbatim): PR 148 (live A/B harness) NO-GO in final round 5; answer "Structural replacement" | `2026-12-27T18:06Z` **UTC** (= 19:06 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Later superseded by merged PR 156 |
| `R-2026-12-27T14-49Z` | "fan out more subagents" (paraphrase) | `2026-12-27T14:49Z` **UTC** (= 15:49 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Standing default; no item |
| `R-2026-12-27T13-44Z` | Go through the whole history of prompts of the last two months about the Constitution project and every aspect of it, gather every detail and make sure each is incorporated fully; everything deterministically tested, validated and verified against machine-produced evidence; plus (`13:45Z`) fan out dedicated skilled subagents and raise the all-caps as needed (paraphrase) | `2026-12-27T13:44Z` **UTC** (= 14:44 CET); `13:45Z` | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | The prompt-history audit, `docs/audit/prompt_history_gaps_2026_12_27.md` |
| `R-2026-12-27T13-32Z` | Question: are all optimizations requested before V74 finalisation merged to main yet? (paraphrase). Same period: keep going toward V74 finalisation with maximal fan-out (`13:28Z`, `09:35Z`, `10:46Z` queued) | `2026-12-27T13:32Z` **UTC** (= 14:32 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | Answered "no" in `docs/CONTINUATION.md` rev 24 (see the 2026-12-26 row) |
| `R-2026-12-27T12-34Z` | Dialog decisions (relayed, not verbatim): PR 151 (thin carriers) NO-GO at the cap, answer "Structural fix, fresh budget" (`12:34Z`); PR 149 NO-GO in round 4, answer "Structural fix, fresh budget" (`10:46Z`); PR 148 round 4, answer "One extra round" (`10:47Z`); PR 147 round 4, answer "Structural replacement" (`09:35Z`) | `2026-12-27T09:35Z` to `12:34Z` **UTC** (= 10:35 to 13:34 CET) | `UNKNOWN` | `UNKNOWN` | claude-sonnet-5-5 (as the transcript reports it for the conductor session); effort `UNKNOWN` | PRs #147, #148, #149, #151 |
| `R-2026-12-26T12-13Z` | "Are all pre-V74 optimizations merged to main yet?" plus keep going and raise the agent caps (asked again at `17:07Z`; paraphrased from the audit extract, not verbatim) | `2026-12-26T12:13Z` **UTC** (= 13:13 CET); second ask `17:07Z` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | Honest answer at the time: no (context-efficiency WP3, WP4, WP5b, WP8, WP9, WP10 not on `main`). Recorded in `docs/CONTINUATION.md` rev 24 and `docs/audit/prompt_history_gaps_2026_12_27.md` (W3-25) |
| `R-2026-12-24T16-57Z` | Context efficiency: send only the context each turn needs, no redundancy, prevent token burn; deep research; live deterministic validation; deliver via PRs; give a clear ALL-CAPS notice when it is on `main`; finish ALL FOUR carrier documents before V74; "everything fully smart and dynamic" (paraphrased; the earlier ask at `13:56Z` for the ALL-CAPS notice is folded in) | `2026-12-24T16:57Z` **UTC** (= 17:57 CET); notice order first at `13:56Z` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | Plan `docs/superpowers/plans/2026-12-24-context-efficiency.md` (PR #137); landed WP0 #139, WP6 #138, WP7 #140, WP5a #141, WP1 #142, WP12 #143, f7 #144, WP11 #145, WP2 #146. Open: #147 (NO-GO, superseded by #152), #148, #149, #150, #151. ALL-CAPS notice still OWED. Decisions Q1..Q7 in `docs/operator_decisions/2026-12-24_speedup_and_context_efficiency.md` |
| `R-2026-12-24T13-04Z` | Make dev and delivery cycles at least 10x faster: research, bottleneck analysis, heavy optimisation, deterministic evidence, fan out subagents, apply the new rules to deliver V74, merge via PRs (paraphrased) | `2026-12-24T13:04Z` **UTC** (= 14:04 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | PRs #133, #134, #136; `docs/guides/review_speed_process.md`. Measured combined estimate was 2-2.5x, not 10x (UNCONFIRMED); gap W3-21 |
| `R-2026-12-23` (time `UNKNOWN`) | Answers on the 800 B2 test, env pass-through for the retest, CON-668 class, and the empty huge-blockers file (**relayed, not verbatim**) | `2026-12-23` ~16:20 CET (memory note; zone as stated there) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-12-23_retest_unblock_answers.md` |
| `R-2026-12-22T20-46Z` | After V74 is fully released, STOP and wait for the operator's V75 materials; do no V75 work unprompted (paraphrased; memory dates it 21:46 CET) | `2026-12-22T20:46Z` **UTC** (= 21:46 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | Memory-only until this revision; now in `docs/CONTINUATION.md` rev 24 and `docs/operator_decisions/2026-12-21_decisions.md` |
| `R-2026-12-22T13-15Z` | Keep all docs, workable items, Issues, continuation docs and memory current; tell the operator as soon as V74 is fully released to production (paraphrased) | `2026-12-22T13:15Z` **UTC** (= 14:15 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | This documentation PR (Roadmap-Item `CON-PENDING-AUDIT-DOCS`); the release notice is owed at release (clause in `docs/CONTINUATION.md` rev 24) |
| `R-2026-12-21` (three asks, `14:12Z`, `18:41Z`, `22:15Z`) | Stay focused on V74; too many gates and processes make cycles very long; make room for optimisation (paraphrased); also pasted an AFK overnight template whose goal placeholders were never filled | `2026-12-21T14:12Z` **UTC** (first of three) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/guides/review_speed_process.md`; §11.4.276(J); `docs/operator_decisions/2026-12-21_decisions.md` |
| `R-2026-12-20T11-50Z` | "You can release full prod. version as soon as version is fully manual qa ready!" (quoted in the memory note, **verbatim there**; transcript not re-read) | `2026-12-20T11:50Z` **UTC** (= 12:50 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-12-20_release_when_qa_ready.md`; tag not yet cut |
| `R-2026-12-19T12-53Z` | Round 8 of a review seen: fix endless review rounds with exhaustive research, ABSOLUTE PRIORITY; same treatment for the number and efficiency of gates (`12:54Z`); apply efficiency optimisations at once and make them available to other projects via PRs, say when safe to pick up (`13:01Z`, `13:06Z`, `14:29Z`) (paraphrased) | `2026-12-19T12:53Z` **UTC** (= 13:53 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.276(H)(I)(J); PRs #71, #72, #134, #136. The "safe to pick up" notice was never recorded (gap W3-14) |
| `R-2026-12-18` (nine asks, `08:05Z` to `20:45Z`) | Pasted swarm-orchestration directive; fix the user-scope `CLAUDE.md` load warning; all full LIVE testing against the LLM Catalog project on this host and an external macOS host; Helix Terminator live install, update and validation; all work merged to `main` via PRs after a positive review; Naked But as a fourth live-test project and plan everything in advance; Firebase release program with private submodule configs, debug and production variants, invitations to five listed accounts; Codeberg removed everywhere; both consumer projects released to production with the Constitution as core (paraphrased; host credentials pasted in chat are NOT reproduced anywhere in this repository) | `2026-12-18T08:05Z` **UTC** (first of nine) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-12-18_unblock_answers.md`; Phase 7 in `docs/CONTINUATION.md`. Helix Terminator, Naked But and Firebase programs have NO tracked plan or item: gaps W3-08, W3-10, W3-11 in `docs/audit/prompt_history_gaps_2026_12_27.md` |
| `R-2026-12-16` (time `UNKNOWN`) | Answers that unblock V74: allocator in V74, 98-item bar, SLSA L2 precondition, memory-pressure policy, calibration promotion rule, PR delivery, cleanup of two kinds of tracked leftovers; evening answers on masking, binary rebuild, commit guard, scheduler exit code, version floors (**relayed, not verbatim**) | `2026-12-16` (morning answers; evening answers 23:15 CET per the memory note) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-12-16_unblock_answers.md`. The cleanup was NOT executed: `paired_red.norm`, `paired_run1.norm`, `paired_run2.norm` and `docs/workable_items.db.bak-con678` are still tracked (gap W3-28) |
| `R-2026-12-15T15-45Z` | Can SpecKit planning materials for V75 be prepared in the background in parallel with V74 so V75 is ready for kickoff as soon as V74 is released (paraphrased); the operator answered at `15:46Z` that V75 materials and details would come soon | `2026-12-15T15:45Z` **UTC** (= 16:45 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/mission/v75/` (dated 2026-12-06); no record that the materials arrived (gap W3-02) |
| `R-2026-12-15T11-47Z` | "continue" at `11:31Z`; then keep checking progress regularly, fan out subagents as much as possible, get a pre-release ASAP then a full production-grade v74, and stop once released (paraphrased from the verbatim extract; repeated nudges "fan out subagents" / "keep it up, check progress" at `12:45Z`, `13:43Z`, `15:25Z`, `15:26Z`, `15:57Z`, `21:39Z`, `23:58Z` are folded into this row) | `2026-12-15T11:47Z` **UTC** (= 12:47 CET) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | Standing rules: §11.4.126, §11.4.230(C); STOP-after-V74 in `docs/CONTINUATION.md` |
| `R-2026-12-13` and `R-2026-12-14` | **No operator prompts could be extracted** for these two days from the transcripts the audit read (earlier sessions in other alias directories and Pi were not read) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | Recorded as a gap (W3-30), not as "no requests were made" |
| `R-2026-12-09` (about eight asks) | Pre-release ASAP and it must appear on GitHub Releases and every provider (Codeberg skipped); no issue passes through to the final V74; remove the Codeberg mirror for the Constitution's own set while keeping consumer support; support weaker and stronger hosts with dynamic limits (approve the writer limits and the reindex); the release engine must accept `<release>-pre-<N>` tags; id allocator first, then re-mint above the highest id; respawn killed agents, nothing lost after the limit reset (**relayed, not verbatim**, from the memory notes of 2026-12-09) | `2026-12-09` (answers at about 15:30 CET and 15:55 CET; first asks earlier that day) | `UNKNOWN` | `UNKNOWN` (the weekly limit on one alias killed about 20 agents that evening, relayed) | `UNKNOWN` | `docs/operator_decisions/2026-12-09_pre_release_and_ids.md`; tags `helixconstitution-v74-pre-1` and `-pre-2`; PR #64 (Codeberg removal); the existing row `R-2026-12-09T20-37-00Z` below |
| `R-2026-12-09T20-37-00Z` | Wrap up so a fresh session resumes with just `continue`: all docs, workable items, CONTINUATION docs, memory, `.remember` and this ledger fully current and in sync; nothing forgotten or lost (**relayed, not verbatim** — passed to the wrap-up subagent by the conductor; the verbatim prompt is in the conductor's transcript, not read here). Context: the weekly limit on alias `claude3` had killed about 20 agents (relayed). | `2026-12-09` `21:37` **CET** (= 20:37Z); time as relayed, not read from a transcript | `UNKNOWN` (conductor session); executed on vehicle `task/v74-wrapup-state` | `UNKNOWN` | wrap-up subagent: model `claude-opus-5-5` (reported by the harness); effort `UNKNOWN` (§11.4.231(F.2)) | `docs/CONTINUATION.md` rev 22; `docs/findings/v74_wrapup_unfiled_items_2026-12-09.md` (U1–U12, UNFILED until the id allocator lands); memory `project_session_state_2026_12_09_night.md`; `.remember/now.md` |
| `R-2026-12-07T18-47-39Z` | "CRITICAL: Fix everything and make it work properly! Introduce another critical rule / constraint in Constitution we are going to start following - once we sport issues in components, we determine its root GitHub (or other Git providers) repo, we do fork it, apply all fixes - following our constitution rules, and once we confirm fixes working we contribute and create offical PR! After PR gets merged and new version containing it released (or merged to main) we switch to mainstream again! Make this regular part of development practices we are going to follow! We MUST HAVE no issues in our or 3rd party dependency codebases!" (**verbatim**, the complete message, operator's typos kept: "sport" for "spot", "offical" for "official"). Follow-up at `18:48:15Z`, verbatim: "NOTE: Do it all in ENGLISH" | `2026-12-07T18:47:39Z` **UTC** (= 19:47:39 CET) | `UNKNOWN` — no track id is recorded (same reason as the rows below) | `deepseek` (Pi provider) | model `deepseek-flash`; effort `low` (`thinkingLevel` in force at that message, read from the transcript with the §4 extractor) | Anchor **§11.4.305** (upstream fork-fix-contribute-return): commit `31c5cb2c` on vehicle branch `vehicle/anchor-upstream-fork`, then the round-2 commit on the same branch after the independent review returned NO-GO (quote restored with [sic], compact text pinned to the canonical clauses (A)/(D) by `scripts/gates/covenant_clause_assertions.tsv`, dated amendment notes in §11.4.288 and §11.4.302, deferrals OWED-GATE-209 to 212). Not landed on `main` at write time. The first sentence ("Fix everything …") directs the work in progress of the session, not the rule |
| `R-2026-12-07T18-22-09Z` | "fan out more subagents now!" (**verbatim**). The same request, verbatim, three more times this session: `18:21:06Z` "fan out subagents!", `18:16:58Z` "fan out subagents", `00:21:03Z` "fan out MORE subagents to cover all issues we are working on efficently and improve the delivery qaulity maximally!" (operator's typos kept) | `2026-12-07T18:22:09Z` **UTC** (= 19:22:09 CET) | `UNKNOWN` — no track id is recorded, and `config/multitrack/` is empty in this repository (measured 2026-12-07) | `deepseek` (Pi provider; account slot `UNKNOWN`, see §1.1) | model `deepseek-flash`; effort `off` (`thinkingLevel`, set 18:19:49Z) | The subagent fan-out of this session; the round's delivered work is commits `294f2f7d`…`e61cf1d9`. No item records the fan-out itself — it is a dispatch instruction, not a work item |
| `R-2026-12-07T18-22-01Z` | "IMPORTANT: Make sure all work we do and which ahs been reuested is fully covered in workabl items system, though the continuation docs, history md(s), memory and knowledge system(s) !!! They MUST ALL be fully up to datae and in sync ALWAYS! We MUST BE able to switch coding agent if needed and continue all work we are doing now!" (**verbatim**, operator's typos kept) | `2026-12-07T18:22:01Z` **UTC** (= 19:22:01 CET) | `UNKNOWN` (same reason as above) | `deepseek` | model `deepseek-flash`; effort `off` | This file: the 2026-12-07 rows below are its first deliverable, and §1.1 records the remaining capture gap. The drift it names is measurable: `docs/CONTINUATION.md` stood at Revision 17, last modified `2026-12-07T01:42:31Z` — 16 h stale at the moment of the request |
| `R-2026-12-07T18-19-56Z` | "We have tried to use Claude model(s) and API is failing! Investigate and fix it all!" (**verbatim**) | `2026-12-07T18:19:56Z` **UTC** (= 19:19:56 CET) | Stream 2 — Claude Code + Kimi Code multi-account support (the finding's own classification: "BLOCKER for Stream 2") | `fcm-openrouter` (Pi provider; the operator had switched off `deepseek` at 18:19:34Z and off `anthropic` at 18:19:49Z) | model `nvidia/nemotron-3.5-super-vl:free`; effort `off` | `docs/findings/claude-api-failure-root-cause.md` (Revision 1, `2026-12-07T18:21:49Z`) recorded the **first** diagnosis, and commit `e61cf1d9` landed it. **That diagnosis was superseded 65 minutes later**, and the ledger says so rather than leaving a corrected claim standing: commit `f2255467` (`19:26:54Z`) proves the 401 was the refusal of an **unauthenticated probe** — sent without an auth header, so the admission check correctly refused — **not** an empty pool. With the published placeholder the route reaches Anthropic (a real `request_id`), `claude-haiku-4-5` returned HTTP 200 on 3/3 deterministic runs (§11.4.50), so **Claude is usable now** (switch to `claude-haiku-4-5`); **Kimi is authenticated but unprovisioned** (no provider entry in `models.json`, no proxy route, 404) — a different defect needing provisioning, not a login. Measured at write time: **no `CON-…` item matches** this subject in `docs/workable_items.db` (queried by title for `slot` / `401` / `Claude API`), so it is documented and corrected but not yet rowed as a workable item — a gap recorded here rather than papered over |
| `R-2026-12-07T18-19-21Z` | "Is Claude Sonnet now active model? Confirm!" (**verbatim**; sent twice, first at `18:18:39Z`, same text) | `2026-12-07T18:19:21Z` **UTC** (= 19:19:21 CET) | `UNKNOWN` — the transcript records the model, not a track | `anthropic` (Pi provider) | model `claude-sonnet-5-5`; effort `low` (`thinkingLevel`, set 18:18:39Z) | Answered from the transcript, not from memory: `model_change` at `18:18:09.264Z` put **`anthropic`/`claude-sonnet-5-5`** in force (so the answer was **yes**), and `model_change` at `18:19:34.580Z` replaced it with `deepseek`/`deepseek-flash` — Sonnet was the serving model for **85 seconds**. No document was created for this answer. Follow-on, from the later LIVE proof (`f2255467`): the model the route actually serves deterministically is `claude-haiku-4-5` (3/3 HTTP 200), so Sonnet was active but not the one proven to work |
| `R-2026-12-07T18-15-48Z` | "Are we finished with it all ? Can we login now Claude Code and Kimi Code accounts and start using models from them?" (**verbatim**; sent twice, first at `18:14:28Z`) | `2026-12-07T18:15:48Z` **UTC** (= 19:15:48 CET) | Stream 2 (the operator names the stream two hours earlier, `18:00:09Z`; no track **id** is recorded) | `deepseek` | model `deepseek-flash`; effort `low` (`thinkingLevel`, set 14:48:00Z) | `docs/multi_subscription/POOL_READINESS.md` (Revision 1, `2026-12-07T15:44:40Z`). Answer given: the Stream-2 machinery is complete, but the pool is **NOT READY** — 1 usable Claude (of 5 expected) and **0** usable Kimi (the Kimi refresh token expired 19.9 days before measurement, so it cannot heal). Logins are operator-only acts the agent cannot perform. Refined by the later LIVE proof (`f2255467`): Claude needs **no** logins to serve (`claude-haiku-4-5` passes 3/3), and Kimi's gap is **provisioning**, not a login |
| `R-2026-12-07T18-00-09Z` | "REMINDER: We have at least 2 main work streams - work on issues, support for claude code and kimi code multi-accounts <--- And all this MUST BE fully production ready for V74 when completed!" (**verbatim**; the same text was sent at `15:32:12Z`) | `2026-12-07T18:00:09Z` **UTC** (= 19:00:09 CET) | Both streams, as named by the operator: Stream 1 issues work; Stream 2 Claude Code + Kimi Code multi-accounts | `deepseek` | model `deepseek-flash`; effort `low` | Stream 2 → `docs/multi_subscription/POOL_READINESS.md`; Stream 1 → the `CON-…` queue in `docs/workable_items.db` (e.g. `CON-673`…`CON-677` created that day). **V74 readiness was not reached** at write time |
| `R-2026-12-07T17-00-11Z` | "Such issues are happening more and more, We jave extreme instability! All this MUST BE identified, fixed, prevented and polsihed!!!" (**verbatim**, operator's typos kept) | `2026-12-07T17:00:11Z` **UTC** (= 18:00:11 CET) | `UNKNOWN` | `deepseek` | model `deepseek-flash`; effort `low` | `scripts/agent_extensions/wave_supervisor.py` — its `WHY THIS EXISTS` block quotes this request's "extreme instability" and records the measured cause: a census over **296 subagent runs found 77 TIMEOUTs**, every symptom reducing to one missing component (nothing owned the loop except the conductor's attention) |
| `R-2026-12-07T00-21-36Z` | "Stay in loop until all rounds and phases are done and everything finished what can be finished!" (**verbatim**) | `2026-12-07T00:21:36Z` **UTC** (= 01:21:36 CET) | `UNKNOWN` | `deepseek` | model `deepseek-flash`; effort `high` (`thinkingLevel`, set 00:20:49Z) | The session's autonomous loop; no item and no document, which is why the request is recorded here |
| `R-2026-12-05` (time unknown) | Create the four mandated-but-absent artefacts — the SLSA level record, the capability matrix, the production-readiness tracker and this ledger — honestly, with measured facts, `UNKNOWN` where a fact cannot be established, and a tracked item for every gap. Roadmap item `CON-670`. (Relayed brief to a dispatch agent; the operator's own wording is not in this repository — **relayed, not verbatim**) | `2026-12-05`, time `UNKNOWN` (the dispatch time was not recorded; the measuring clock read `2026-12-05T09:23:34+01:00`, zone `Europe/Belgrade`) | `UNKNOWN` (no track recorded for the dispatch) | `UNKNOWN` (agent dispatch; the alias in force was not reported to the agent) | `UNKNOWN` model; effort `UNKNOWN` — the Agent-tool dispatch path could not set or report effort (§11.4.231(F.2)) | `CON-641`–`CON-650`; the four documents themselves |
| `R-2026-12-03-175939` | "write every such request down in durable form, as workable items of this repository, so the work can continue here without the consumer's conductor" — asked again after the 2026-11-25 row, per the backlog's own account | `2026-12-03T17:59:39` **MSK (Moscow, UTC+3)** — the id encodes local time in the consumer's zone | consumer conductor lane; this repository's intake (`CON-600`, `CON-601`–`CON-628`) | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` (Revision 1); items `CON-600`–`CON-628` |
| `R-2026-11-25-222334` | First request that consumer-side requests about this repository be recorded durably as items here (same backlog, cited as the earlier of the two) | `2026-11-25T22:23:34` **MSK (UTC+3)** | consumer conductor lane | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` |
| `R-2026-11-17-210500` (id approximate, see note) | "merge every open pull request as PROVISIONAL with findings filed, then cut" — one of the four relayed release answers recorded in the v73.4 waiver | `2026-11-17` about `21:05` **CET (UTC+1)** (the record says "about") | release vehicle (`CON-PENDINGrel2`) | `UNKNOWN` | `UNKNOWN` (relayed answers do not record the recipient's model) | `docs/operator_decisions/2026-11-18_waiver_v73.4.md` |
| `R-2026-11-17` (evening, time unknown) | Cut v73.4 PROVISIONAL from current `main`; an agent review comment with GO for the exact head is the pull-request gate (GitHub refuses an approval by the author); merge commits only; §11.4.40 retest listed as **owed** | `2026-11-17` evening, time `UNKNOWN` (`UNKNOWN` zone in the record; the operator's zone that week was CET per the neighbouring row) | release vehicle | `UNKNOWN` | `UNKNOWN` | same waiver record |
| `R-2026-11-16-235000` (id approximate) | "manual QA after the release" for v73.4 and, separately, the landing mode for the rest of the queue: **fast-forward push to every upstream, no pull requests**; pull-request mode applies after the release | `2026-11-16` about `23:50` **CET (UTC+1)** | release queue | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-11-16_release_landing.md` (`OPD-2026-11-16-PR-DELIVERY`) |
| `R-2026-11-11` | Thirteen decisions in one relayed answer set, including: review rounds continue until GO with every round past `R_max` 5 structural; the v73.4 release; and a §11.4.271 waiver for the agent-roster QA with authoriser `milosvasic` and a 30-day expiry | `2026-11-11T14:49:17Z` (record's own `Last modified`; **UTC**) | `UNKNOWN` | `UNKNOWN` | the **recorder** was a "lander subagent (Opus 5.5)" — the answering model is `UNKNOWN` | `docs/operator_decisions/2026-11-11_relayed_decisions.md`; items `CON-030`, `CON-033`, `CON-046`, `CON-146`…`CON-240` |
| `R-2026-10-26` | (a) every format-export decision delegated to one switch, default **off**, because exports were being produced and demanded inconsistently; (b) all work on `main`, recursively, for the root and every own-org submodule | `2026-10-26`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | (a) `config/formats_export.conf` + `scripts/formats_export_lib.sh` (their headers name the order); (b) §11.4.288 |
| `R-2026-10-13` | Ship the HelixQA/Vision UI-QA mandate as **PROPOSED** with evidence pending rather than claiming it proven | `2026-10-13`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.278 status line |
| `R-2026-10-12-195857` | "We MUST ALWAYS HAVE QUICK VISIBLE RESUTLS!" — deliver flashable images as fast as possible, keep testing/fixing/polishing in parallel, track progress to full production readiness; every check deterministic, no bluff (verbatim, with the operator's own typos preserved in the anchor) | `2026-10-12T19:58:57` (the id encodes local time; **zone `UNKNOWN`** — the anchor quotes the id, not the zone) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.230(E) (verbatim excerpt), `CON-`items of that round |
| `R-2026-10-09` | "As group by group of tasks from issues_01 gets done, we MUST create flashing image in the background, flash it to all available … devices … and perform LIVE testing … We MUST after each flashing image we build and deploy … regularly increase version or version code! Remember that once we get to 9 at some position we switch it to 0 and first left one we increse by one!" (verbatim) | `2026-10-09`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.235(E) |
| `R-2026-10-05` | "Make sure we never ever get to such extremely high never ending review rounds count! Determine exact causes …" — the 5–7 round review budget (verbatim; later tightened to 5 by the 2026-10-30 mandate) | `2026-10-05`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.276, §11.4.276(G) |
| `R-2026-10-04` | "If we do not have access to Opus model for some reason but only to Sonnet, we MUST USE what we have! … We MUST BE maximally efficient! Work MUST BE performed with all means we have at particular moment!" — the sanctioned Sonnet review fallback (verbatim) | `2026-10-04`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.209(A), §11.4.211(A), §11.4.231(E) |
| `R-2026-09-26` | "Main model to use is Sonet, reviews and other heavy stuff have to be done by Opus instead of Fable!!! Fix this permanently on all levels!" (verbatim, `CRITICAL`) — withdrew Fable from every role | `2026-09-26`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.209, §11.4.211, §11.4.231(A) |
| `R-2026-07-15-223759` | The earliest request in the consumer backlog that names this repository; content of the specific ask is `UNKNOWN` here (the backlog lists the id; its row text is in the consumer's ledger, not this repository) | `2026-07-15T22:37:59` **MSK (UTC+3)** (id-encoded) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` row list only |

**Note on the two approximate ids.** `§11.4.54` requires a stable id per row. Rows marked *approximate*
have no id in any source; the form `R-<date>-<HHMMSS>` was minted here from the time the source states,
and is marked approximate so no reader mistakes it for a recorded capture. Every other id is copied
from its source verbatim. `UNKNOWN` never stands for "not checked" — for every `UNKNOWN` above, the
sources named in the row were read and do not contain the value.

## 3. What this ledger proves about the project

1. **The operator's words survive in the anchors, not in a ledger.** Fourteen rows could be
   reconstructed because a mandate was quoted verbatim into an anchor, a changelog or a decision
   record. That is a form of capture, but a lossy one: the 98 request-ids in
   `docs/requests/constitution_requests.md` are consumer-side ids, and most of the operator's prompts to
   this repository have no row anywhere.
2. **Every row's `track`, `alias`, `model` and `effort` is `UNKNOWN`.** The §11.4.182 label discipline
   and the §11.4.196 alias policy are well specified in the corpus, but for this repository's own
   operator intake there is no record of which stream took the work. That is the same systematic
   absence `CON-645` records.
3. **The times are mostly date-only.** Nine of fourteen rows have no time-of-day anywhere in the
   sources, and only three carry an explicit zone (MSK ×3, CET ×2, Z ×2 across the set). §11.4.208
   requires the zone to be explicit *on the row*; it is explicit here because it was explicit in the
   source, and it says `UNKNOWN` where the source was silent.
4. **From 2026-12-07 the ledger stops guessing, because the harness records the facts.** The eight
   `R-2026-12-07…` rows above carry a second-precision timestamp in UTC, the provider and model in
   force measured from `model_change` envelopes, and the thinking level from
   `thinking_level_change` — none of them recalled (§1.1). The reconstructable-vs-unreconstructable
   line is therefore a **date**, not a principle: before 2026-12-05 the record is secondary (anchors,
   changelogs, decision files, commit messages); from 2026-12-07 it is primary. What stays owed is the
   *mechanical append* into this file (`CON-645`), and the 48 operator messages of that day not yet
   rowed (§1.1).

## 4. Append protocol (for the next row)

Add a row at the **top** of §2, never rewrite an existing row, and fill it in this order of preference:

0. **Read the primary record first (from 2026-12-07 onward).** The Pi transcript is the capture of
   record (§1.1). This extractor prints one line per operator message with the model and thinking level
   in force at that moment — run it before writing any row, so the row is populated from the record
   rather than from memory:

   ```bash
   F=~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl
   python3 - "$F" <<'PY'
   import json,sys
   m=t=None
   for line in open(sys.argv[1], errors='replace'):
       try: d=json.loads(line)
       except Exception: continue
       if d.get('type')=='model_change': m=(d.get('provider'),d.get('modelId'))
       elif d.get('type')=='thinking_level_change': t=d.get('thinkingLevel')
       elif d.get('type')=='message' and (d.get('message') or {}).get('role')=='user':
           txt=''.join(c.get('text','') for c in (d['message'].get('content') or []) if isinstance(c,dict))
           if txt.strip(): print(d['timestamp'], m, t, ' '.join(txt.split())[:400])
   PY
   ```

   Skip the envelopes whose text starts with `<skill` — those are injected skill preambles, not operator
   prompts (10 of 66 on 2026-12-07).
1. **Content** — the operator prompt verbatim if captured; otherwise the relayed meaning marked
   **relayed, not verbatim**; otherwise a faithful summary plus the source pointer.
2. **Accepted** — ISO date, time, and an **explicit zone** every time. If any part is unrecorded, write
   `time UNKNOWN` / `zone UNKNOWN` for that part. A date-only source yields `time UNKNOWN`, never a
   guessed time.
3. **Track** — the track id/name that processed it, or `UNKNOWN`.
4. **Alias** — the alias in force (§11.4.196), or `UNKNOWN`.
5. **Model / effort** — the model actually reported by the dispatch path and the effort if the path can
   set it (§11.4.231(F.2)); `UNKNOWN` otherwise, never a recollection.
6. **Where it went** — the item ids and the documents the request landed in.

**When `CON-645` lands**, rows 2–5 are populated mechanically at capture time by a `UserPromptSubmit`
hook and this manual protocol becomes the fallback for back-fill only. Until then, the manual step is
the only capture there is — and a manual step is exactly what §11.4.210 forbids as the primary
mechanism, which is why the item exists. `[VERIFIED]`

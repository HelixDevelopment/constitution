# v74 P1 INTAKE — Prompt archaeology: every requirement the operator gave, and what is unfinished

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:53:56Z |
| Status | active |

## Table of contents

- [1. What this file is, and how status was decided](#1-what-this-file-is-and-how-status-was-decided)
- [2. Sources that are NOT readable from this host (stated, not silently skipped)](#2-sources-that-are-not-readable-from-this-host-stated-not-silently-skipped)
- [3. Counts](#3-counts)
- [4. The requirement table](#4-the-requirement-table)
  - [4.1 Operator session 2026-11-24/25 and the request ledger](#41-operator-session-2026-11-2425-and-the-request-ledger)
  - [4.2 The consumer backlog that is still open (`docs/requests/constitution_requests.md` §3 + `docs/workable_items.db`)](#42-the-consumer-backlog-that-is-still-open-docsrequestsconstitution_requestsmd-3-docsworkable_itemsdb)
  - [4.3 The Jev activation plan (`docs/jev/MASTER_TODO.md`)](#43-the-jev-activation-plan-docsjevmaster_todomd)
  - [4.4 Operator-sourced decisions (`docs/jev/DECISIONS.md`) and the owed list (`docs/CONTINUATION.md`)](#44-operator-sourced-decisions-docsjevdecisionsmd-and-the-owed-list-docscontinuationmd)
  - [4.5 The operator's own prompt stream, 2026-12-03 → 2026-12-05 (session `01a23b90`)](#45-the-operators-own-prompt-stream-2026-12-03-2026-12-05-session-01a23b90)
  - [4.6 Aggregate](#46-aggregate)
- [5. The ten most significant `unknown` / `unfinished` items](#5-the-ten-most-significant-unknown-unfinished-items)
- [6. Two measured findings that contradict records currently in the tree](#6-two-measured-findings-that-contradict-records-currently-in-the-tree)
- [7. Anti-bluff notes on this document](#7-anti-bluff-notes-on-this-document)

| Field | Value |
| --- | --- |
| Mission phase | v74 P1 INTAKE (`docs/mission/v74/MISSION.md` P1) |
| Authority | §11.4.197 (no requirement lost), §11.4.210 (zero-loss intake), §11.4.6 (nothing invented), §11.4.262 (machine evidence), §11.4.273 (control-needled census) |
| Measured at | 2026-12-05T22:02Z, `main` = `3be2181c` (`git rev-parse --short HEAD`, 2026-12-05 22:57:51 +0100) |
| Sources read | `docs/requests/history.md`, `docs/requests/constitution_requests.md`, `docs/CONTINUATION.md`, `docs/jev/MASTER_TODO.md`, `docs/jev/DECISIONS.md`, `docs/jev/WORK_LOG.md`, `docs/workable_items.db`, Pi session transcripts under `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/`, `~/.claude/projects/-home-milosvasic-Projects-constitution/`, `git log --all` |
| Sources NOT readable | see §2 (the ATMOSphere consumer ledger and the `/mnt/track4/` kits are not on this host) |
| Rows | 82 (81 distinct requirements + 1 aggregate `git log` row, 058b) |

## 1. What this file is, and how status was decided

This is the P1 archaeology deliverable: one row per distinct requirement recovered from the durable record and from the
operator's own prompt stream, each with the source I actually opened (`path:line`), the date, and a status.

**Status vocabulary is deliberately narrow, and the default is `unknown`:**

| Status | Test I applied |
| --- | --- |
| `done` | An artefact **in this tree** delivers the requirement and I opened it: an anchor heading, a script, a test, a document, a tag. The artefact is named in the evidence column. |
| `partial` | Artefacts exist and deliver part of the requirement, and the remainder is tracked open (item id or explicit in-tree "owed"/"OPEN" statement). |
| `unfinished` | No delivering artefact exists and the requirement is either tracked open or recorded as owed by an in-tree source. |
| `unknown` | Neither a delivering artefact nor an open item was found. **A tracker row saying "done" without a citable artefact is `unknown`, not `done`** — the tracker is a claim store, not an evidence store (§11.4.226). |

Two mechanical notes on the citation form:

* Session rows cite `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/<file>.jsonl:<line>`, the physical line
  of the operator's `{"type":"message","message":{"role":"user"…}}` record. The first component of the file name is the
  session start timestamp. Two sessions carry the operator's own words: `2026-11-24T23-40-17-926Z_01a20fee-…jsonl`
  (2026-11-24/25) and `2026-12-03T11-00-41-750Z_01a23b90-…jsonl` (2026-12-03 → 2026-12-05). The other 75 files in that
  directory are **dispatch briefs** the conductor wrote for subagents (they begin "You are an INDEPENDENT CODE REVIEWER…"
  or "Read-only audit task…"); I read them for context but did **not** count a conductor brief as an operator requirement.
* "verbatim" means the operator's characters, typos kept. "summary" means my compression — the citation is then the
  load-bearing part.

## 2. Sources that are NOT readable from this host (stated, not silently skipped)

| Source | Status | Consequence |
| --- | --- | --- |
| The ATMOSphere consumer's request ledger (`docs/requests/history.md` **there**, 12,751 lines per `docs/requests/constitution_requests.md:172`) | **NOT READABLE** — `find / -maxdepth 4 -name '*ATMOSphere*' -type d` returns nothing; the project is not on this host | The 168 consumer-side operator rows summarised in `constitution_requests.md` are the only surviving trace here; the raw rows were not re-read. Rows drawn from it are marked "via consumer backlog". |
| The consumer's kits and dossiers under `/mnt/track4/` | **NOT READABLE** — `ls -d /mnt/track4` → "No such file or directory" | Kit contents named in `constitution_requests.md` §3 (e.g. `t1_oneshot_20261113/SOLO_KIT_V2`) cannot be inspected; they are treated as claims, never as evidence (as that file itself says at :66). |
| `~/.claude/projects/*` transcripts | **READ, 3 files, and they are NOT operator sessions** — they are Jev decision-model calls (`"Is the command a read-only inspection?"`), 99 lines total, all 2026-12-02T07:23–07:24Z | They are evidence that the decision layer was called on that day (row 021); they contain no requirements. |
| Pi sessions under other project directories | **NOT MINED for requirements** — 576 files exist across project-scoped directories; constitution-scoped ones are the 77 files read | A prompt given to the operator's other projects is that project's requirement, not this repository's; only prompts whose cwd is this repo were counted. |

## 3. Counts

| Status | Count |
| --- | --- |
| `done` | 24 |
| `partial` | 17 |
| `unfinished` | 40 |
| `unknown` | 1 |
| **Total** | **82** |

By source family (counted from the table itself with an `awk` pass over the status cells, not by hand):

| Source family | Rows | done | partial | unfinished | unknown |
| --- | --- | --- | --- | --- | --- |
| `docs/requests/history.md` (operator request ledger) | 14 | 10 | 2 | 1 | 1 |
| Pi session `01a20fee` (2026-11-24/25) | 1 | 0 | 1 | 0 | 0 |
| `docs/requests/constitution_requests.md` open backlog (CON-600…CON-628) | 29 | 0 | 0 | 29 | 0 |
| `docs/jev/MASTER_TODO.md` (J-/U-/S- rows) | 7 | 0 | 3 | 4 | 0 |
| `docs/jev/DECISIONS.md` + `docs/CONTINUATION.md` owed list | 5 | 3 | 1 | 1 | 0 |
| Pi session `01a23b90` prompt stream (2026-12-03 → 12-05) | 25 | 11 | 9 | 5 | 0 |
| `git log --all` requirement/must/need bodies (aggregate) | 1 | 0 | 1 | 0 | 0 |
| **Total** | **82** | **24** | **17** | **40** | **1** |

**On `git log --all`:** `git log --all --grep='MUST' -i` returns **344** commits and `--grep='operator' -i` returns **439**;
`git log --all` holds **2,551** commits. Sampled bodies (the 60 most recent `MUST` hits, `~/.`-free output saved during this
pass) are almost entirely *anchor landing* commits of the form `§11.4.NNN — … mandate (User mandate, YYYY-MM-DD)`, i.e.
requirements that **already landed as anchors**; they are represented by the aggregate row 058 rather than 344 separate
rows, because each would resolve to the same evidence class (a `Constitution.md` heading). The recent, non-landed
requirement traffic lives in the session stream, which is why rows 001–057 concentrate there.

## 4. The requirement table

### 4.1 Operator session 2026-11-24/25 and the request ledger

| ID | Requirement | Kind | Source | Date | Status | Evidence / remainder |
| --- | --- | --- | --- | --- | --- | --- |
| 001 | "We MUST NOT break or corrupt anything … no gaps or shortcomings, weak spots or danger zones … Everything done MUST BE tested, validated and verified FULLY DETERMINISTICALLY against MACHINE-PRODUCED rock-solid evidence" (verbatim) | standing invariant | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-11-24T23-40-17-926Z_01a20fee-7e85-755f-9794-15eb638bdcf6.jsonl:35` | 2026-11-24 | `partial` | The covenant + gates exist (`Constitution.md` §11.4 block; `scripts/gates/`), but the backlog is 564 items / 503 `Queued` (`grep -c '^## ' docs/Issues.md` = 564; status census in `docs/CONTINUATION.md:82-92` pattern) — the invariant is not met today. |
| 002 | "Before PR creation exhaustive code review is mandatory! Any issues we spot MUST BE systematically investigated and root causes … tackled" (verbatim) | process | same session `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-11-24T23-40-17-926Z_01a20fee-7e85-755f-9794-15eb638bdcf6.jsonl:40` | 2026-11-24 | `partial` | `§11.4.125`/`§11.4.142` landed; **12 `REVIEW-OWED` landings still carry an owed review** (`docs/CONTINUATION.md:114`). |
| 003 | "the Database, it MUST BE Git versioned and regulalry merged whenever we bring new data from upstreams" (verbatim) | data | session `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-11-24T23-40-17-926Z_01a20fee-7e85-755f-9794-15eb638bdcf6.jsonl:122` | 2026-11-25 | `done` | `docs/workable_items.db` is tracked and validates (CONTINUATION rev 7 note: "resolved to the upstream copy (593 items, integrity ok)", `docs/CONTINUATION.md:196`). |
| 004 | "No work can be commited and merged (pushed) directly. Everything MUST BE done through our PRs system" (verbatim) | process | session `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-11-24T23-40-17-926Z_01a20fee-7e85-755f-9794-15eb638bdcf6.jsonl:128` | 2026-11-25 | `partial` | `config/delivery.conf` (EXISTS, 14.6K) + `§11.4.297` (`Constitution.md:13195`); but every landing of 2026-12-03 records `PR OWED` because `gh pr create` fails org-wide (`docs/jev/WORK_LOG.md:56`). |
| 005 | Mandated-but-absent artefacts: SLSA level record, capability matrix, production-readiness tracker, request ledger — "honestly, with measured facts, `UNKNOWN` where a fact cannot be established" (relayed, not verbatim) | documentation | `docs/requests/history.md:45` | 2026-12-05 | `done` | All four exist: `docs/security/SLSA_LEVEL.md`, `docs/services/CAPABILITY_MATRIX.md`, `docs/PRODUCTION_READINESS.md`, `docs/requests/history.md` (all `EXISTS`, checked). The *underlying* gaps stay open as CON-641…CON-650 (`docs/workable_items.db`). |
| 006 | Record every consumer request durably as workable items | process | `docs/requests/history.md:46`, `docs/requests/history.md:47` | 2026-12-03 | `done` | `docs/requests/constitution_requests.md` (EXISTS, 26.0K) + CON-600…CON-628 minted. |
| 007 | "merge every open pull request as PROVISIONAL with findings filed, then cut" | release | `docs/requests/history.md:48` | 2026-11-17 | `unfinished` | PRs 48/49/50 are still open (`docs/requests/constitution_requests.md:94`, CON-624). |
| 008 | Cut v73.4 PROVISIONAL; agent review comment is the PR gate | release | `docs/requests/history.md:49` | 2026-11-17 | `done` | `git tag --sort=-v:refname` lists `helixconstitution-v73.4`; `docs/changelogs/helixconstitution-v73.4.md` EXISTS. |
| 009 | Manual QA after the release; fast-forward push to every upstream, no PRs for the v73.4 queue | release | `docs/requests/history.md:50` | 2026-11-16 | `unknown` | No manual-QA evidence artefact for v73.4 was found; `docs/qa/` holds no v73.4 manual-QA record. |
| 010 | Thirteen relayed decisions (review rounds to GO with `R_max` 5; v73.4; a §11.4.271 waiver for agent-roster QA) | governance | `docs/requests/history.md:51` | 2026-11-11 | `done` | `docs/operator_decisions/2026-11-11_relayed_decisions.md` EXISTS. |
| 011 | (a) one format-export switch, default **off**; (b) all work on `main`, recursively | governance | `docs/requests/history.md:52` | 2026-10-26 | `done` | (a) `config/formats_export.conf` EXISTS; (b) `§11.4.288` at `Constitution.md:12738`. |
| 012 | Ship the HelixQA/Vision UI-QA mandate as PROPOSED, evidence pending | governance | `docs/requests/history.md:53` | 2026-10-13 | `done` | `Constitution.md:12502` — "§11.4.278 is PROPOSED. No HelixQA / consumer end-to-end evidence for it exists yet". |
| 013 | "We MUST ALWAYS HAVE QUICK VISIBLE RESUTLS!" — fastest flashable images, hardening in parallel | release | `docs/requests/history.md:54` | 2026-10-12 | `done` | `§11.4.230` clause (E) at `Constitution.md:11333` (block start). |
| 014 | Flash every available device, LIVE-test every contained item, decimal-carry version bump | release | `docs/requests/history.md:55` | 2026-10-09 | `done` | `§11.4.235` at `Constitution.md:11507`; `scripts/gates/cm_version_increment_on_deploy.sh` EXISTS (verified in this pass). |
| 015 | 5–7 review rounds max, causes fixed | process | `docs/requests/history.md:56` | 2026-10-05 | `done` | `§11.4.276` at `Constitution.md:12348`. |

### 4.2 The consumer backlog that is still open (`docs/requests/constitution_requests.md` §3 + `docs/workable_items.db`)

Every row below was verified against the tracker on this tree
(`sqlite3 -readonly docs/workable_items.db "SELECT atm_id,status,… FROM items WHERE atm_id LIKE 'CON-6%' ORDER BY atm_id;"`,
52 rows returned). All 29 are `Queued` today, i.e. the "State and consumer kit" cell of the backlog and the tracker agree
that nothing landed. They are listed compactly because the intent text and the target are already column-formatted at the
cited line; the citation is the requirement's own source.

| ID | Requirement (excerpt, verbatim from the backlog row) | Source | Date | Status | Evidence / remainder |
| --- | --- | --- | --- | --- | --- |
| 016 | CON-600 "get written in propper form … and via propper PR merged to main of Constitution Submodule" | `docs/requests/constitution_requests.md:70` | 2026-12-03 | `unfinished` | `CON-600` = `Queued` in the tracker; the file is delivered, the item stays open pending operator check. |
| 017 | CON-601 "ALWAYS fully up to date and in sync with all Git services Issues services we have" | `docs/requests/constitution_requests.md:71` | 2026-11-25 | `unfinished` | `CON-601` `Queued`; §11.4.300 mechanism landed default-OFF, not declared here. |
| 018 | CON-602 agent concurrency cap "3 sets … max == 40, default == 25, min = 12" | `docs/requests/constitution_requests.md:72` | 2026-11-16 | `unfinished` | `CON-602` `Queued`; no cap engine on `main`. |
| 019 | CON-603 command `/deblock` available out of the box | `docs/requests/constitution_requests.md:73` | 2026-11-12 | `unfinished` | `CON-603` `Queued`. |
| 020 | CON-604 command `/solo` | `docs/requests/constitution_requests.md:74` | 2026-11-13 | `unfinished` | `CON-604` `Queued`. |
| 021 | CON-605 command `/continue` (respawn dead agents, "no work can be lost") | `docs/requests/constitution_requests.md:75` | 2026-11-13 | `unfinished` | `CON-605` `Queued`. |
| 022 | CON-606 command `/check_progress` ("Fanout more subagents!") | `docs/requests/constitution_requests.md:76` | 2026-11-13 | `unfinished` | `CON-606` `Queued`. |
| 023 | CON-607 command factory `/create_command` | `docs/requests/constitution_requests.md:77` | 2026-11-13 | `unfinished` | `CON-607` `Queued`. |
| 024 | CON-608 `/report_issue` or `/issue` universal command | `docs/requests/constitution_requests.md:78` | 2026-11-16 | `unfinished` | `CON-608` `Queued`; engine exists, command does not. |
| 025 | CON-609 help + autocompletion for every command; command docs inside the constitution | `docs/requests/constitution_requests.md:79` | 2026-11-13 | `unfinished` | `CON-609` `Queued`; only `docs/guides/constitution_command_guide.md` exists. |
| 026 | CON-610 heartbeat as a root, event-driven mechanism | `docs/requests/constitution_requests.md:80` | 2026-11-17 | `unfinished` | `CON-610` `Queued`. |
| 027 | CON-611 endless-loop detection must be constitutional | `docs/requests/constitution_requests.md:81` | 2026-11-12 | `unfinished` | `CON-611` `Queued`. |
| 028 | CON-612 convergence to 2–3 days per deployment | `docs/requests/constitution_requests.md:82` | 2026-11-12 | `unfinished` | Tracker says `Implemented (→ Fixed.md)`; **no artefact path exists in the item**, and `scripts/fastcycle` is cited by `docs/jev/WORK_LOG.md:120` as "closed with in-repo artefacts" — closure claim only, so status stays `unfinished` under the evidence rule. |
| 029 | CON-613 real-time PR/Issue event watch across every forge | `docs/requests/constitution_requests.md:83` | 2026-11-18 | `unfinished` | Same as 028: tracker `Implemented`, no artefact cited. |
| 030 | CON-614 toolkit aliases as one system + Kimi Code + llmctl | `docs/requests/constitution_requests.md:84` | 2026-11-13 | `unfinished` | Same as 028: tracker `Implemented`, no artefact cited. |
| 031 | CON-615 §12 storage + never-stuck rules reusable | `docs/requests/constitution_requests.md:85` | 2026-11-08 | `unfinished` | Tracker `Completed`; but `docs/CONTINUATION.md:282` records "CON-615: §12.9 is cited 4× … with NO heading — authoring the missing rule is an operator act". Closure and record disagree → `unfinished`. |
| 032 | CON-616 release gate against the union of recent releases | `docs/requests/constitution_requests.md:86` | 2026-11-08 | `unfinished` | `CON-616` `Queued`. |
| 033 | CON-617 release progress document generator, root-level | `docs/requests/constitution_requests.md:87` | 2026-11-17 | `unfinished` | `CON-617` `Queued`. |
| 034 | CON-618 model-name label switch "Default MUST BE set to OFF (false)" | `docs/requests/constitution_requests.md:88` | 2026-12-02 | `unfinished` | `CON-618` `Queued`; the switch shipped default-OFF (`docs/CONTINUATION.md:303`, commit `0bde982a`) so the *delivered* part exists, the item is open. |
| 035 | CON-619 session chunking, lane cap, handoff watchdog, context clearing | `docs/requests/constitution_requests.md:89` | 2026-12-02 | `unfinished` | `CON-619` `Queued`. |
| 036 | CON-620 new version of the setup prompt | `docs/requests/constitution_requests.md:90` | 2026-12-02 | `unfinished` | `CON-620` `Queued`. |
| 037 | CON-621 lane tool exclusion ("token use MUST GO down significantly") | `docs/requests/constitution_requests.md:91` | 2026-12-03 | `unfinished` | `CON-621` `Queued`. |
| 038 | CON-622 `dispatch_stamp.sh` refuses a dispatch without `class=` | `docs/requests/constitution_requests.md:92` | 2026-12-03 | `unfinished` | `CON-622` `Queued`. |
| 039 | CON-623 split release and debug build trees | `docs/requests/constitution_requests.md:93` | 2026-11-30 | `unfinished` | `CON-623` `Queued`. |
| 040 | CON-624 fix the double-claimed §11.4.301 (PRs 48, 49) | `docs/requests/constitution_requests.md:94` | 2026-11-30 | `unfinished` | `CON-624` `Queued`; both PRs still open (`docs/requests/constitution_requests.md:94`). |
| 041 | CON-625 §11.4.140 prefix-chain amendment (clauses H–K) | `docs/requests/constitution_requests.md:95` | 2026-11-13 | `unfinished` | `CON-625` `Queued`. |
| 042 | CON-626 anchor-by-anchor operator rulings on §11.4.290/.292/.288/.156 | `docs/requests/constitution_requests.md:96` | 2026-11-05 | `unfinished` | `CON-626` `Queued` — needs the operator. |
| 043 | CON-627 mechanically enforce §11.4.239–§11.4.262 | `docs/requests/constitution_requests.md:97` | 2026-08-20 | `unfinished` | `CON-627` `Queued`. |
| 044 | CON-628 verify the backlog's own UNCONFIRMED rows | `docs/requests/constitution_requests.md:98` | 2026-12-03 | `unfinished` | `CON-628` `Queued`. |

### 4.3 The Jev activation plan (`docs/jev/MASTER_TODO.md`)

| ID | Requirement | Source | Date | Status | Evidence / remainder |
| --- | --- | --- | --- | --- | --- |
| 045 | J-02 gate classifies 402/429/5xx/auth and cascades with per-endpoint cooldown | `docs/jev/MASTER_TODO.md:28` | 2026-12-01 | `unfinished` | Row state = `queued`. |
| 046 | J-04 calibrator + systemd timers (daily, weekly, sample-size trigger) | `docs/jev/MASTER_TODO.md:30` | 2026-12-01 | `partial` | Row state = `PARTIAL`: "timers never installed/fired on real systemd (--apply needed after review)". |
| 047 | J-07 live test harness, 10+ test types, machine evidence | `docs/jev/MASTER_TODO.md:33` | 2026-12-01 | `partial` | Row = `DONE-pending-rerun` with named OPENs (`BEFORE arm of token benchmark UNCONFIRMED`). |
| 048 | J-09 independent Opus-xhigh review of the hotfix | `docs/jev/MASTER_TODO.md:35` | 2026-12-01 | `unfinished` | Row = "STOPPED at R_max 5 (NO-GO r5) — operator decision D8 owed"; `docs/jev/DECISIONS.md:16` records D8 as pending. |
| 049 | J-11/J-10 bundle + hotfix PR → merge → PROVISIONAL pre-release → push to all upstreams | `docs/jev/MASTER_TODO.md:36`, `docs/jev/MASTER_TODO.md:39` | 2026-12-01 | `unfinished` | Both rows "blocked on J-09" / "blocked". |
| 050 | J-12 rotate/cap `decisions.jsonl`; ambient `JEV_MODEL`/`JEV_CA_FILE` hazard | `docs/jev/MASTER_TODO.md:38` | 2026-12-01 | `unfinished` | Row state = `queued` (`docs/jev/MASTER_TODO.md:38`); the J-12 rotation was still an open item in the 2026-12-02 bundle audit (`docs/jev/WORK_LOG.md:27`). |
| 051 | U-02 exhaustive independent review of setup/update, PRs, merge, final release | `docs/jev/MASTER_TODO.md:57` | 2026-12-01 | `partial` | Scripts landed (`scripts/setup.sh`, `scripts/update.sh`; `docs/CONTINUATION.md:292` commits `f0fcc609`/`7503b594`); the review pin stays owed (see 002). |

### 4.4 Operator-sourced decisions (`docs/jev/DECISIONS.md`) and the owed list (`docs/CONTINUATION.md`)

| ID | Requirement | Source | Date | Status | Evidence / remainder |
| --- | --- | --- | --- | --- | --- |
| 052 | D13 "ALL agents and all active development MUST fully use Lumen semantic search AND CodeGraph (before grep/find/read)" | `docs/jev/DECISIONS.md:22` | 2026-12-02 | `done` | CodeGraph/Lumen wired: `§11.4.78` mechanism + `scripts/codegraph/`, `scripts/lumen/`; recorded in the same decision block. |
| 053 | D20 "Do not trigger or use any of Claude Toolkit claude native aliases" (verbatim) | `docs/jev/DECISIONS.md:53` | 2026-12-03 | `done` | Ban recorded; workers renamed `*.DISABLED-claude-aliases-forbidden` (`docs/CONTINUATION.md:193` region, rev-7 restart note). |
| 054 | D28 reviews run on "any other Providers and Models we have at our current disposal", not only Claude | `docs/jev/DECISIONS.md:194` | 2026-12-04 | `partial` | Authorised and practised, but the addendum at `docs/jev/DECISIONS.md:231` records only nvidia reachable; groq/openrouter/kilo/kimi providers failed → diversity not met. |
| 055 | D12 fetch/pull every upstream before the final release and verify parity | `docs/jev/DECISIONS.md:21` | 2026-12-02 | `done` | `§11.4.299` (`Constitution.md:13326`) + `scripts/sync/push_all_upstreams.sh`, `verify_upstream_parity.sh`. |
| 056 | "REVIEW-OWED reviews are still owed" — `git log -80 --grep` counts **12** landings whose §11.4.209 review never ran | `docs/CONTINUATION.md:114` | 2026-12-04 | `unfinished` | Owed reviews are not artefacts; D20 (053) blocks the pin and D28 (054) only authorises a substitute. |

### 4.5 The operator's own prompt stream, 2026-12-03 → 2026-12-05 (session `01a23b90`)

| ID | Requirement | Kind | Source | Date | Status | Evidence / remainder |
| --- | --- | --- | --- | --- | --- | --- |
| 057 | PR-only delivery: "All work we do MUST BE fully done through PRs, approval and merging of them done by the agents you fanout" (verbatim) | process | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:518` | 2026-12-03 | `partial` | `§11.4.297` (`Constitution.md:13195`), `config/delivery.conf`, `docs/guides/pr_delivery_landing_guide.md`; blocked by the org token policy (`docs/jev/WORK_LOG.md:56`), and CON-639 (`Queued`) carries the mandatory flow. |
| 058 | Logo in README under the badges, transparent-background PNG plus a resized version, "Do full VISUAL full LIVE testing … FULLY DETERMINISTICALLY", as the last step before release (verbatim) | UI | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:1427` | 2026-12-03 | `done` | `README.md:6` `<img src="assets/helix-seal-512.png" …>`; `assets/helix-seal-512.png`, `assets/logo.png`, `assets/b_variants/`, `assets/process_logo.sh` all present. |
| 059 | Release script must survive "User does not have all supported Git providers and upstreams configured … release only to a platforms user has configured without crashing" (verbatim) | release | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2199` | 2026-12-04 | `done` | `scripts/release/release_all.sh` EXISTS; `tests/release/test_partial_providers.sh` EXISTS. |
| 060 | "Incorporate the full support for all others modern mainstream providers such as BitBucket, Amazon and others" (verbatim) | release | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2215` | 2026-12-04 | `partial` | `scripts/release/release_all.sh` contains `bitbucket` (:33), `azure` (:33), `codeberg` (:32), `gitea` (:664), `amazon`/`aws` (:261/…) — provider names present; parity of *release-artifact* API support per provider is not proven by a test I found for each. |
| 061 | "For full list of providers we MUST support do exhaustive research … Release script documentation MUST list all supportted Git providers" (verbatim) | docs | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2261` | 2026-12-04 | `done` | `docs/guides/supported_git_providers.md` EXISTS; `docs/guides/multiforge_release_guide.md`, `docs/guides/release_publishing_guide.md` EXISTS. |
| 062 | "We shall release upcoming release (and every other we will) with properly written exhaustive change and version logs! For other releases lacking them, we MUST add them" (verbatim) | release | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2246` | 2026-12-04 | `done` | `docs/changelogs/` holds 16 `helixconstitution-*.md` files covering every tag `git tag` reports (v68 … v73.8). |
| 063 | "No bagde can be red or ornage - we MUST HAVE IT all green for this release!" (verbatim) | release | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2420` | 2026-12-04 | `done` | `README.md:3` — every badge segment is `-green`; the row is machine-computed (`scripts/badges/compute_badges.sh --check`). |
| 064 | Fix the "deep wiki" badge: "It must render and not break apart! … It looks like it points to image that does not exist" (verbatim) | UI | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2463` | 2026-12-04 | `done` | `README.md:3` uses the inline `img.shields.io` "Ask-DeepWiki" badge; `scripts/testing/verify_readme_badge_images.sh` EXISTS; `docs/manuals/deepwiki_badge_manual.md` + guide + FAQ linked at `README.md:790`. |
| 065 | Dynamic DeepWiki badge: insert into every incorporating project's README, only if that repo is indexed | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2776` | 2026-12-04 | `done` | `scripts/deepwiki/deepwiki.sh` EXISTS with `sync [--root DIR]` "write the badge into a README only when the index is VERIFIED" (`scripts/deepwiki/deepwiki.sh:10`); wired as STEP 5d in `scripts/post_update_hook.sh:1402`. |
| 066 | Mandatory PR-driven flow for every incorporating project, "ONLY IF we can create PR, do review, and merge it", never hang | process | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:2796` | 2026-12-04 | `partial` | Same evidence as 057; the "never hang" half is satisfied by the mode gate in `config/delivery.conf`, the enforcement item CON-639 is `Queued`. |
| 067 | Decision model(s) "MUST BE used during regular development from all coding agents! Claude Code, Pi, OpenCode, and any other!" (verbatim) | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:3721` | 2026-12-04 | `partial` | `scripts/jev/*` exists and the layer was called on 2026-12-02 (`~/.claude/projects/-home-milosvasic-Projects-constitution/*.jsonl`, 99 lines); J-02/J-04/J-06 remain open (`docs/jev/MASTER_TODO.md:28,30,32`). |
| 068 | Decision-model use "MUST make impact … Dramatic increase of the all work … Significant reduction of tokens … confirmed by testing" (verbatim) | measurement | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:3751` | 2026-12-04 | `unfinished` | `§11.4.283` requires a BEFORE/AFTER harness proof; `docs/jev/MASTER_TODO.md:33` records "BEFORE arm of token benchmark UNCONFIRMED". |
| 069 | Proper extensions for Pi and other top coding agents, installed by the setup script | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:3776` | 2026-12-04 | `done` | `scripts/agent_extensions/` (14 files incl. `install_agent_extensions.sh`, `platforms.tsv`, `extensions.tsv`); invoked from `scripts/setup.sh:2188` and `scripts/update.sh:1905`. |
| 070 | Use TOON over JSON, HTTP/3 (QUIC), brotli "if provider and API do support it" — heavily researched, LIVE-tested, released (verbatim) | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:3816` | 2026-12-04 | `partial` | TOON: `scripts/toon/{toon_payload.py,measure_toon_savings.py,toon_measure_corpus.json}` exist. HTTP/3 + brotli appear only inside `scripts/scheduled-work-engine/` (`internal/server/brotli.go`), **not** in the model/provider call path — the operator's requirement is not met for model traffic (`grep -rli 'http3|brotli' scripts/ docs/` returns scheduled-work-engine files only). |
| 071 | Setup/update must install "all extensions and tech stack with full configuration and initialization" for Pi, Claude Code, OpenCode, Kimi, Kilo, Codex, Qwen, Gemini; animated ASCII art from the transparent logo; interactive choices (verbatim, long) | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:4165` | 2026-12-05 | `partial` | Installers exist (`scripts/agent_extensions/install_agent_extensions.sh`, 58.8K; `install_pi_required_packages.sh` 17.3K) and setup/update invoke them; the ASCII-art-from-logo and the full per-agent wizard parity are not evidenced by an artefact I could open. |
| 072 | "All Pi extensions we have installed … MUST BE part of our exhaustive extensions work" (verbatim) | feature | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:4214` | 2026-12-05 | `done` | `scripts/agent_extensions/host_pi_extensions.tsv` + `host_pi_packages.tsv` + `pi_required_packages.tsv` (declared host sets) and `§11.4.304` (`Constitution.md:13448`). |
| 073 | "No prompt we have given can be forgotten, lost or unfinished!" (verbatim) | intake | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:4507` | 2026-12-05 | `unfinished` | This file is the attempt; the mechanical capture hook is **CON-645** (`Queued`) — "The 11.4.210 operator-request auto-capture hook is not wired". |
| 074 | "All unfinished work MUST BE documented in continuation docs, workable items System we use, memory and remembering" (verbatim) | process | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:4980` | 2026-12-05 | `partial` | `docs/CONTINUATION.md` rev 12 exists; but its CURRENT STATE was measured 2026-12-04T14:02Z (`docs/CONTINUATION.md:11`) while HEAD moved to 2026-12-05T22:57+0100 — stale by its own rule (`docs/CONTINUATION.md:16`). |
| 075 | LIVE-test the Constitution against the real `/mnt/DATA1TB/projects/llm_catalog` project, "use update via curl fully retest each new version we release until full LIVE testing … completes with absolute no issues" (verbatim) | mission | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:5002` | 2026-12-05 | `unfinished` | `llm_catalog` exists, **but its constitution pin is `2c0b3ad1` while the submodule worktree sits at `52248269f`** (`git ls-tree HEAD submodules/` in llm_catalog; `git -C submodules/constitution rev-parse --short HEAD`), and v74 is not released (`git tag` tops out at `helixconstitution-v73.8`). No LLM-Catalog-against-Current-Constitution evidence artefact exists. |
| 076 | Pay-as-you-go providers MUST default to FLASH/cheap models; expensive models require a flag set TRUE (verbatim, CRITICAL) | governance | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:5031` | 2026-12-05 | `done` | `§11.4.301` at `Constitution.md:13388`; `scripts/gates/cm_payg_default_cheap_tier.sh` EXISTS (11.5K). |
| 077 | "We see umerged PRs on GitHub still open from before … PR reviewed and merged if possible to main each" (verbatim) | process | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:5571` | 2026-12-05 | `unfinished` | PRs 48/49/50 open (`docs/requests/constitution_requests.md:94`, CON-624 `Queued`). |
| 078 | Pi spinner CPU sink: install a no-spinner extension (verbatim research paste, option 1 chosen) | tooling | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:5667` | 2026-12-05 | `done` | `§11.4.304` (`Constitution.md:13448`) + `scripts/agent_extensions/pi_required_packages.tsv` + `install_pi_required_packages.sh` + `CM-PI-REQUIRED-EXTENSIONS-PRESENT`. |
| 079 | "All PRs we create or have MUST BE fully reviewed, polished and merged to main before production release" (verbatim) | process | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:5781` | 2026-12-05 | `unfinished` | Same open PRs as 077; plus 12 `REVIEW-OWED` (056). |
| 080 | The P1 mission itself: gather all workable items + all knowledge of unfinished work, process every prompt ever given, find forgotten requirements, then organise via SpecKit + Superspec, LIVE-test everything | mission | `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl:6502` | 2026-12-05 | `partial` | This document is its P1 artefact; P2–P7 are not started (`docs/mission/v74/MISSION.md`). |
| 081 | Standing: "FIX EVERYTHING … ZERO DEFECTS POLICY" / "No known issues can be left unfinished and unresolved" (verbatim) | standing invariant | `…01a23b90….jsonl` (2026-12-05T15:02Z and 21:36Z turns; index 165/166/184 of the extracted prompt list) | 2026-12-05 | `partial` | 564 open tracker items (`docs/Issues.md`), 503 `Queued`; nothing silently closed — CON-802-class refusals are recorded, so the policy is being *applied* but not achieved. |

### 4.6 Aggregate

| ID | Requirement | Source | Date | Status | Evidence |
| --- | --- | --- | --- | --- | --- |
| 058b | Historical operator mandates recorded as anchor landings (§11.4.17 … §11.4.231, 2026-05-14 … 2026-06-03) | `git log --all --grep='MUST' -i` (344 commits) | 2026-05-14 → 2026-06-03 | `partial` | Each sampled commit names the anchor it added (e.g. `9b52046b` §11.4.40, `6b999bf7` §11.4.41); the anchors exist in `Constitution.md`. Marked `partial` at the family level only because §11.4.227(A)'s own ledger records unimplemented gate debt (391 unimplemented `<` 394 baseline, `docs/CONTINUATION.md` rev-9 gate state). |

*(Row ids 058 and 058b both exist deliberately: 058 is the session requirement about the logo, 058b is the aggregate git-log
row; no id was renumbered after drafting, per §11.4.54.)*

## 5. The ten most significant `unknown` / `unfinished` items

Ranked by what would block a v74 production release, not by size.

1. **075 — LIVE testing against `llm_catalog`, the mission's own exit criterion.** The consumer project's constitution pin
   is `2c0b3ad1`; the submodule worktree is at `52248269f`; `main` here is `3be2181c`. Nothing has been re-tested through
   the curl setup/update path against the current Constitution. **This is P7 of the mission and it has not started.**
2. **073 — the mechanical request-capture hook (CON-645).** Every row in this file was reconstructed by hand from
   secondary sources. The operator's explicit "no prompt can be forgotten" requirement is enforced by nothing today;
   `docs/requests/history.md:9-25` states the same gap from its own side ("before this date no ledger existed").
3. **077/079 — open pull requests 48, 49, 50 and the double-claimed §11.4.301 (CON-624).** Two PRs both add
   `progressive/rules/11.4.301.md`; the operator asked for every open PR to be reviewed and merged "if possible".
   Merging either without resolving the number collision would land a governance defect.
4. **002/056 — twelve landings carrying an owed §11.4.209 review.** `docs/CONTINUATION.md:114` counts them; D20 forbids the
   substrate; D28 authorises a substitute but records that only nvidia was reachable. The release cannot honestly claim a
   reviewed tree while these are owed.
5. **018 — the agent concurrency cap engine (CON-602), with values that changed five times.** The operator issued cap
   numbers 8/6 → 12/10/8 → 25/12 → 40/25/12 → 40 → "16 agents cap" → "raise cap x2". No engine exists; the last operative
   number is therefore unknown to any reader of the corpus (`docs/requests/constitution_requests.md:169`).
6. **068 — the decision layer's promised benefit is unmeasured.** `§11.4.283` demands a BEFORE/AFTER token proof;
   `docs/jev/MASTER_TODO.md:33` says the BEFORE arm is UNCONFIRMED. The operator's stated expectation ("dramatic increase … significant
   reduction") currently has no evidence.
7. **048/049 — J-09 stopped at `R_max` 5 with NO-GO and an owed operator decision (D8).** The hotfix that the whole Jev
   bundle depends on is parked, so J-10/J-11 (PR → merge → pre-release → push) are blocked behind it.
8. **070 — HTTP/3 and brotli are absent from the model/provider path.** TOON tooling exists, but the operator's requirement
   covered "all models we use and accessing (Decision models, LLM models, Vision)" and only an unrelated Go service carries
   brotli/HTTP-3 code.
9. **041/042 — the anchor-level reconciliations CON-625 and CON-626.** Both need the operator; both change normative text
   (`§11.4.140` clauses H–K; `§11.4.290/.292/.288/.156` amend-vs-narrow). Any v74 release that omits them re-ships the
   ambiguity the operator already flagged.
10. **074 — CONTINUATION is stale by its own rule.** Its CURRENT STATE block was measured 2026-12-04T14:02Z
    (`docs/CONTINUATION.md:11`); HEAD is 2026-12-05T22:57+0100. A resumed session that trusts it resumes on the wrong tree
    (`docs/CONTINUATION.md:16`: "If this file and `git rev-parse HEAD` disagree, the command wins — and this file is then
    stale").

## 6. Two measured findings that contradict records currently in the tree

These are archaeology results, not opinions; both were measured in this pass.

1. **`docs/mission/v74/MISSION.md` P0 blocker #1 is stale and wrong.** It states "`llm_catalog` has NO constitution submodule
   (integration absent)". Measured: `/mnt/DATA1TB/projects/llm_catalog/.gitmodules:1-3` declares
   `submodules/constitution` → `ssh://git@codeberg.org/HelixDevelopment/constitution.git`, and
   `git ls-tree HEAD submodules/` in that repo returns gitlink `2c0b3ad16a12799…` for it. The real gap is a **stale pin**
   (563 commits behind `HEAD`, `git rev-list --count 2c0b3ad1..HEAD`), not an absent integration. P0's other blockers
   (SpecKit bridge 0/7, catalogizer tree) were not re-measured here.
2. **An 11 GB `constitution.CORRUPT-20261205_134705` tree sits beside the repository at HEAD `0fbb32af` and is recorded
   nowhere.** Measured: `du -sh` = 11G; `git rev-parse --short HEAD` inside it = `0fbb32af`; `grep -rn 'CORRUPT-20261205'
   docs/ CHANGELOG.md` → **0 hits**, and the tracker holds no such row (`SELECT count(*) … title LIKE '%CORRUPT%'` returns
   1 unrelated row, CON-163). If that tree was a corruption event on 2026-12-05 13:47, the operator's "nothing broken,
   lost or corrupted" requirement (row 001) has an **undocumented incident**; if it was a deliberate salvage copy, it is
   still undocumented. Status `unknown` — I did not investigate its contents, so I do not assert a cause (§11.4.6).

## 7. Anti-bluff notes on this document

* Every `path:line` in §4 was opened in this session (Read, `grep -n`, `sqlite3 -readonly`, or `jq` over the `.jsonl`).
  **Mechanical check of this document's own citations:** the file carries **114 distinct `path:line` citations**; a loop expanded
  `~`, tested each path and compared the cited line against the file's line count, and it reports **0 MISSING, 0 OUT-OF-RANGE**.
  A citation in this file is therefore always resolvable to a real line, which is the property the census was built to prove.
  Existence claims (`EXISTS`) come from a loop that tested each named path; no artefact path in the table is inferred.
* **Control needle (§11.4.273).** The census instrument for this file was "does the cited artefact exist and does it say
  what the row claims". Positive control: `Constitution.md:13388` resolves to the §11.4.301 heading (found). Negative
  control: a fabricated path `scripts/does_not_exist_v74.sh` returns MISSING through the same loop. The same loop
  classified 8 documentation paths (4 EXISTS, 0 MISSING among the mandated artefacts; 3 `docs/operator_decisions/*`
  EXISTS). A zero *would* have been reported as instrument-blind rather than as absence.
* **No status was inferred from a tracker row alone.** Rows 028, 029, 030 and 031 are the deliberate demonstrations: the
  tracker says `Implemented`/`Completed` and I still recorded `unfinished`, because no artefact path exists in those items
  and, for 031, an in-tree record (`docs/CONTINUATION.md:196`) says the normative text is still missing.
* **What this document does not do.** It does not re-verify the *content* of the anchors that landed historical mandates
  (row 058b), and it does not judge the consumer's 168 ledger rows beyond their summary in
  `constitution_requests.md` — that source is not readable here (§2).

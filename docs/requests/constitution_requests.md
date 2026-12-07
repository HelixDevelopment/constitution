# Consumer Constitution change requests (backlog)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-03 |
| Last modified | 2026-12-07T17:09:02Z |
| Status | active |
| Scope | Every request one consuming project's operator made about changing or extending this repository, from 2026-07-15 to 2026-12-03, with its status on `main` 2c0b3ad1 and the tracker item that carries each open one. |
| Consumer | The ATMOSphere Android 15 project (a private repository). Its request ledger is `docs/requests/history.md` there; row ids `R-YYYY-MM-DD-HHMMSS` are Moscow time. `D-ALX-*` and `C-*` ids are its `docs/constitution/DECISIONS.md` and `PRECEDENCE.md`; `D-OP-*` and `D-TOK-*` ids are its conductor's off-tree ledger. |
| Recorded by | Consumer conductor lane (Opus 5.5), task BGQ-20261203-2000, scratch clone on base 2c0b3ad1 |
| Items created | CON-600 (this backlog) and CON-601 to CON-628 (one per open request family); existing items cited: CON-470, CON-471, CON-472 |
| Authority | §11.4.197 (no requirement lost), §11.4.210 (zero-loss intake), §11.4.202 (items through `scripts/reporting/report_item.sh`), §11.4.214 (an id minted on a base may be re-minted by the lander), §11.4.6 (anything not proven is marked UNCONFIRMED) |
| Generated twins | .html / .pdf / .docx not generated (Markdown-only policy) |

## Table of contents

- [Contents](#contents)
- [1. What this record is](#1-what-this-record-is)
- [2. How another session continues](#2-how-another-session-continues)
- [3. Open requests](#3-open-requests)
- [4. Landed requests](#4-landed-requests)
- [5. Superseded, not a root change, or otherwise resolved](#5-superseded-not-a-root-change-or-otherwise-resolved)
- [6. Consumer-side asks that are not changes of this repository](#6-consumer-side-asks-that-are-not-changes-of-this-repository)
- [7. Method, sources and limits](#7-method-sources-and-limits)


## Contents

- [1. What this record is](#1-what-this-record-is)
- [2. How another session continues](#2-how-another-session-continues)
- [3. Open requests](#3-open-requests)
- [4. Landed requests](#4-landed-requests)
- [5. Superseded, not a root change, or otherwise resolved](#5-superseded-not-a-root-change-or-otherwise-resolved)
- [6. Consumer-side asks that are not changes of this repository](#6-consumer-side-asks-that-are-not-changes-of-this-repository)
- [7. Method, sources and limits](#7-method-sources-and-limits)

## 1. What this record is

The operator of one consuming project asked, over five months, for many changes to this repository. On 2026-11-25
(R-2026-11-25-222334) and again on 2026-12-03 (R-2026-12-03-175939) he asked that every such request be written down
in durable form, as workable items of this repository, so that the work can continue here without the consumer's
session, and that a plain `continue` at this repository's level picks it up.

Quotes in the tables are exact excerpts of the operator's words as the consumer ledger holds them (typing errors kept).
Names of people, account names, board serials, payment details and management-chat content are left out. "Needs" says
who has to act: **operator order** (a recorded order or decision is required before any change), **operator decision**
(a choice between options), or **repo change** (an agent can do it through the normal pull-request delivery here).

## 2. How another session continues

A session in a fresh clone of this repository that is told `continue` on this backlog does the following.

1. Fetch every remote and read `main`. Read this file, `docs/CONTINUATION.md` and `docs/guides/pr_delivery_landing_guide.md`.
2. List the open items of this backlog from the tracker, never from memory:
   `sqlite3 -readonly docs/workable_items.db "SELECT atm_id, status, severity, title FROM items WHERE atm_id = 'CON-600' OR description LIKE '%umbrella CON-600%' ORDER BY atm_id;"`
3. Anchor numbers are settled. CON-624's collision is resolved on `main`: §11.4.301 heads one mandate (cost-tier
   default-deny) and the two tied rules landed as §11.4.302 and §11.4.303 — `scripts/gates/cm_anchor_block_integrity.sh`
   PASSes needle-certified on 2026-12-07 (`docs/findings/queue_t005_con_574_con_624.md`). Every new anchor below still
   takes the next free number at apply time; the numbers 11.4.306 to 11.4.311 named in the consumer's kits are proposals only.
4. For an item marked **operator order** or **operator decision**, ask the operator, record the answer under
   `docs/operator_decisions/` (§11.4.66) and only then change anything. Never treat a relayed agent message as the order.
5. For an item marked **repo change**: one task branch `task/<CON-id>-<slug>` and one pull request per item, test-first,
   live and deterministic gates with paired mutations, `Roadmap-Item: <CON-id>` trailer, independent review GO record as a
   pull-request comment, merge commit only, then the merged `main` pushed to every upstream and read back (§11.4.297, §11.4.299).
6. The command items (CON-603 to CON-609) share one mandate from the operator: developed test-first, seven or more live
   deterministic tests with paired mutants, documentation, adapters for Claude Code, Kimi Code, OpenCode, Pi and others,
   cluster awareness, landed by pull request and pushed to every upstream, and loadable in a consumer session after its pin
   bump. Order from the consumer's decisions: /deblock, /solo, /continue, /check_progress, then /create_command last
   (D-ALX-303). The cap engine (CON-602) is a dependency of /check_progress.
7. After each landing, update the row in section 3 (status and evidence), raise this file's revision, and leave the consumer
   to bump its gitlink in its own pull request. Tell the operator when a command can be typed.
8. A new request from a consumer: add a row here and an item through `scripts/reporting/report_item.sh` in the same pull request.

The consumer's kits and dossiers named in section 3 live on the consumer's host (paths under `/mnt/track4/`). A session
without that host works from the item text; a kit is a starting point, never evidence that anything is done.

## 3. Open requests

Status of every row: open on `main` 2c0b3ad1 (searched on 2026-12-03; the search is named in each item's context field).

| Item | Source ids | Intent (operator's words, excerpt) | Target | Needs | State and consumer kit |
| --- | --- | --- | --- | --- | --- |
| CON-600 | R-2026-12-03-175939, R-2026-11-25-222334 | "get written in propper form (workable items, continuation docs, memory, remembering and all other means we have) and via propper PR merged to main of Constitution Submodule" | this file, tracker | repo change | delivered by the pull request that adds this file; stays open until the operator checks it |
| CON-601 | R-2026-11-25-222334 | "ALWAYS fully up to date and in sync with all Git services Issues services we have" | §11.4.300 switch for this repository | operator decision (public repository, redaction), then repo change | §11.4.300 mechanism landed, default OFF, not declared for this repository |
| CON-602 | R-2026-11-16-134235, R-2026-11-16-171534, R-2026-11-17-161854, R-2026-11-18-195936, R-2026-11-23-212259, R-2026-11-23-223113; D-ALX-189 | "3 sets in our root Cosntitution (Submodule) max == 40, default == 25, min = 12"; "derrived and driven directly from / by our Constitution" | cap engine and data | operator decision (which defaults ship; the numbers changed across orders), then repo change | no cap engine on main; kit `t1_oneshot_20261113/CAP12_UPDATE_PREP` never landed |
| CON-603 | R-2026-11-12-215823 | "made available out of the box to all Projects who incorporate the constitution Submodule" | command /deblock | repo change | kit `t1_oneshot_20261112/DEBLOCK`; dossier parked in `t1_parked_deblocking_20261113` |
| CON-604 | R-2026-11-13-024543; D-ALX-185, D-ALX-195 | "incorporate new power-feature into our Constitution ... new command with it: \"/solo\"" | command /solo | repo change | kit `t1_fixwave_20261113/SOLO_KIT_V2` |
| CON-605 | R-2026-11-13-142427, R-2026-11-13-144729 | "respawn all agents who died ... no work can be lost, forgotten, unfinished or corrupted!" | command /continue | repo change (name-clash check owed) | dossier `t1_oneshot_20261113/CONTINUE/SRP_MASTER_001.md` |
| CON-606 | R-2026-11-13-164433, R-2026-11-13-163210 | "Check the progress and keep going! Fanout more subagents!" | command /check_progress | operator answers on three design conflicts, then repo change | dossier `t1_oneshot_20261113/CHECK_PROGRESS/CPQL_MASTER_001.md` |
| CON-607 | R-2026-11-13-174149; D-ALX-303 | "the CLI agents do create new command by the same principle the 4 attached commands have been created" | command factory /create_command | repo change, after the four commands | `t1_oneshot_20261113/CREATE_COMMAND`, `CREATE_COMMAND_DESIGN` |
| CON-608 | R-2026-11-16-135011 | "\"/report_issue or /issue\" ... UNIVERSAL reusable command" | command on top of `scripts/reporting/report_item.sh` | repo change | engine exists; command does not |
| CON-609 | R-2026-11-13-165826, R-2026-11-13-172809, R-2026-11-23-200542 | "Help MUST existi for exach command and be presented in CLI agents as soon as user is auto-completing them"; "docs/prompts/commands included shall be part of the Constitution" | `docs/prompts/commands`, guides, README section | repo change | only `docs/guides/constitution_command_guide.md` exists |
| CON-610 | R-2026-11-17-015510, R-2026-11-17-142227, R-2026-12-02-120814 (point 4) | "MUST BE part of the root Constitution (Submodule)"; "callback / events driven so Heartbean becomes irrelevant as much as possible" | heartbeat mechanism | repo change | kits `t1_oneshot_20261113/INV_HEARTBEAT_CONSTITUTION` to `_v5`; `t1_d30_tokens/HEARTBEAT_DESIGN.md` |
| CON-611 | R-2026-11-12-150506; D-ALX-147 | "Such patterns MUST BE detectable by the System and derrived by the constitution Submodule" | endless-loop detector | repo change | §11.4.267 and §11.4.276 do not cover it (UNCONFIRMED coverage) |
| CON-612 | R-2026-11-12-145012, R-2026-11-23-200558, R-2026-11-16-050842; D-ALX-146 | "2 - 3 days time frame per expected deployment" | convergence rule and measurement | repo change | `scripts/fastcycle` exists; no target or measurement |
| CON-613 | R-2026-11-18-130702 | "relatime monitoring for PRs and GitHub Issues ... MUST WORK with all Git services we support" | event watcher | operator plan approval, then repo change | kit `t1_oneshot_20261113/GIT_EVENT_WATCH_v1` (proposals only) |
| CON-614 | R-2026-11-13-010829; token audit 2026-12-03 (K7, alias-label finding) | "constitution HAS ALWAYS the latest up to date versions of the Claude Toolkit ... + full integration of it with Kimi Code, llmctl" | alias cluster, Kimi Code integration, honest alias labels | operator answer (terms question for multi-account automation) and operator order (separate sessions per alias), then repo change | §11.4.299(H) covers "always latest" for nested pins; kit `t1_oneshot_20261113/CLUSTER` |
| CON-615 | R-2026-11-08-152018 | "extend the constitution properly for full reusability" | §12 storage and never-stuck rules | repo change | §12 host safety and a §12.9 free-space minimum exist; budgets and no-full-clone rules are consumer-only |
| CON-616 | R-2026-11-08-232229; D-ALX-55 | "Extend the constitution properly as much as needed and fill the gaps if any" | release gate against the union of recent releases | repo change | §11.4.298 landed; the union rule is consumer-only |
| CON-617 | R-2026-11-17-132542, R-2026-11-17-142240 | "MUST BE a apart of our root Constitution (Submodule) and used / respected / applied right away by any of the projects" | release progress document generator | repo change | none on main |
| CON-618 | R-2026-12-02-120814 (point 1); D-TOK-1 | "Default MUST BE set to OFF (false)" | switch `AGENT_LABEL_MODEL_NAMES` | repo change | kit `t1_d30_tokens/kits/KA_model_names` (sealed, not landed) |
| CON-619 | R-2026-12-02-120814 (points 2, 3); token audit 2026-12-03 | "split session work into sub-sessions (chunks)"; "fully automatic and process driven context triggering cleanup" | lane cap, handoff watchdog, context clearing | repo change | kit `t1_d30_tokens/kits/KB_handoff_watchdog`; `t1_d30_tokens/CHUNKING_DESIGN.md` |
| CON-620 | R-2026-12-02-120814 | "create new version of Constitution setup rpompt" | `docs/prompts/setup/latest.md` | repo change, after CON-618 and CON-619 | latest.md last changed 2026-10-31 (a0609ec2) |
| CON-621 | token audit 2026-12-03 (K1) under R-2026-12-02-120814 | the order: token use "MUST GO down significantly" | `scripts/multitrack/gen_agent_label_defs.sh` tool exclusion | repo change (frontmatter key UNCONFIRMED until a fixture run) | `t1_d30_tokens/kits/K1_lane_tool_exclusion.md` |
| CON-622 | token audit 2026-12-03 (K2) | as CON-621 | `scripts/fastcycle/tokens/dispatch_stamp.sh` refuses a dispatch without `class=` | operator approval (guard change), then repo change | line 889 returns 0 without `class=`; `t1_d30_tokens/kits/K2_class_mandatory.md` |
| CON-623 | D-OP-4, D-OP-5 | "Split releases into two properly named directories. Adjust all related bash scripts, Constitution as well" | release naming scripts | repo change with `Operator-Order: D-OP-4` | not on main |
| CON-624 | R-2026-11-30-232920, R-2026-10-15-200727; operator mandate 2026-11-30; relayed decision 2026-12-01 | "Do FIX any issues we spot! ... Add this very point into our root Constitution (Submodule) if there is no any!" | pull requests 48, 49, 50 | operator decision to close 48 and 49 as superseded (their rules are on `main` as §11.4.302 and §11.4.303) | renumbering DONE, no collision on `main` (measured 2026-12-07); three promises are on `main`, both branches `CONFLICTING`; 50 MERGED — `docs/findings/queue_t005_con_574_con_624.md` |
| CON-625 | D-ALX-248 (OD-81); C-37 | "the prefix-chain fix amends root anchor 11.4.140 (clauses H to K)" | §11.4.140 | repo change with the Operator-Order of OD-81 | §11.4.140 (line 9339) has no lettered clauses; kit `t1_oneshot_20261113/PREFIX_COMMANDS_V3` |
| CON-626 | C-26, C-05, C-03; D-ALX-1 | "The operator decides, anchor by anchor, between an amendment and a narrower reading" | §11.4.290, §11.4.292, §11.4.288, §11.4.156 | operator decision per anchor; an amendment needs an Operator-Order | anchors unchanged on main |
| CON-627 | R-2026-08-20-141225, R-2026-08-18-222439, R-2026-08-16-204330 | "it is not yet mechanically enforced" | enforcement of §11.4.239 to §11.4.262 | repo change | text landed 2026-08-15; gate coverage not measured |
| CON-628 | rows marked UNCONFIRMED in section 5 | (verification) | this file | repo change | see section 5 |
| CON-470 | R-2026-10-14-222201, R-2026-10-14-231157 | "It is missing all desired data - track number, branch, model used, effort!!!" | agent label effort field | existing item | parked ref `wip/preserve-20261115/agentlabel_r7` |
| CON-471 | D-ALX-322, D-ALX-323, D-ALX-334 (OD-155, OD-156, OD-167) | clause (E) of §11.4.102 "is still wanted and lands" | §11.4.102 | existing item | parked ref `wip/preserve-20261115/issuerule_r7` |
| CON-472 | D-ALX-325 (OD-158) | anchors 11.4.205 and 11.4.206 "land with the stash text as recovered" | §11.4.205, §11.4.206 | existing item | parked ref `wip/preserve-20261115/stash2_anchors_11_4_205_206` |

## 4. Landed requests

Evidence is `Constitution.md` line numbers on `main` 2c0b3ad1, or a path or pull request on `main`.

| Source ids | Intent (excerpt or summary) | Landed as | Evidence |
| --- | --- | --- | --- |
| R-2026-07-15-18 | "everything we have been requesting in this big session MUST BE added into constitution Submodule" | §11.4.197 to §11.4.202, §11.4.207 | lines 10628 to 10756 |
| R-2026-07-15-19 | the request-history rule is universal | §11.4.208 | line 10764 |
| R-2026-07-15-30 | zero-loss request intake | §11.4.210 | line 10794 |
| R-2026-07-15-223759, R-2026-07-16-ms05 | every doc reachable from the README; scripts documented | §11.4.212, §11.4.18 | line 10826 |
| R-2026-07-16-ms03 | merge-conflict resolution on the strongest model | §11.4.211 | line 10810 |
| R-2026-07-16-ms04, R-2026-09-25-162748 | partition the constitution, YAML index for quick access | index and progressive disclosure | `constitution_index.yaml`, `progressive/`, `groups/` |
| R-2026-07-19-163527, R-2026-09-24-125952 | semantic index in active use by every agent | §11.4.275 | line 12160 |
| R-2026-07-22-171835 | "Any work we do MUST START by writing the test" | §11.4.224 | line 11010 |
| R-2026-07-22-173335 | quality research as a reusable submodule | anti-bluff submodule | `own_repositories` in `config/delivery.conf` |
| R-2026-07-26-095838 | "all work is done is parallelized for maximal efficiency" | §11.4.230 (and §11.4.231 to §11.4.233, model-in-label extension) | lines 11177, 11254, 11281, 11306 |
| R-2026-08-21-014243 | anti-slop and anti-bluff defence with full enforcement | §11.4.268 to §11.4.271 | lines 12008 to 12053 |
| R-2026-08-16-204330, R-2026-08-18-222439 | curriculum modules 27 to 35 as rules | §11.4.239 to §11.4.262 (text; enforcement open as CON-627) | lines 11442 to 11784 |
| R-2026-09-27-202244, R-2026-09-28-191612 | SpecKit and Superpowers analysis under `docs/optimization/` | analysis document | `docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md` |
| R-2026-10-03-130100, R-2026-10-04-115224 | faster first dev releases for any project | fast development cycles | `scripts/fastcycle/` |
| BG-20261004-1614 (consumer queue) | review fallback when the strongest model is unavailable | §11.4.209 | line 10776 |
| R-2026-10-05-102546, R-2026-10-12-165607, R-2026-11-05-202051, R-2026-11-05-222824, R-2026-11-14-223212 | "All constitution changes MUST BE fully commited and pushed to all upstreams" | §11.4.299 | line 13114; pull request 31 |
| R-2026-11-05-134549, R-2026-11-05-160859, R-2026-11-12-144548, R-2026-11-15-005059 | fetch and pull the latest constitution recursively before work | §11.4.299(H) | `scripts/sync/verify_constitution_latest.sh` |
| R-2026-10-05-124823 | tag and release a new constitution version | releases cut (v69 recorded done in the consumer ledger, R-2026-10-05-152000; latest `helixconstitution-v73.4`) | `docs/CONTINUATION.md` revision 4 |
| R-2026-10-09-115751 | decimal-carry version bump | §11.4.151 decimal-carry clause | pull request 47 |
| R-2026-10-09-170140, R-2026-10-09-173819 | a nested submodule points at an unreachable repository | the submodule was removed | `.gitmodules` on main has no such entry |
| R-2026-10-12-171132 | llmctl Vision support usable by other projects | §11.4.277 | line 12245 |
| R-2026-10-16-140552, R-2026-10-16-162800 | commit documentation without the heavy gates, bound to the docs chain | §11.4.22 docs-only flag | line 1466 (anchor line 1405) |
| R-2026-10-26-141853, R-2026-10-26-170728 | "formats export flag ... default set to false" | formats-export switch | `config/formats_export.conf`, `scripts/formats_export_lib.sh` |
| R-2026-10-26-225009, R-2026-10-26-230356 | "Codegraph MCP not connected with error -32000" never again | health gate | `scripts/gates/cm_codegraph_mcp_health.sh` |
| R-2026-10-26-191903, R-2026-10-26-193442 | use the decision models derived from the constitution | §11.4.279 to §11.4.286, §11.4.291 | lines 12374 to 12702 |
| R-2026-10-27-131341 | "Until it is proved not done, consider it done!" | §11.4.290 (consumer later narrowed it, see CON-626) | line 12658 |
| R-2026-10-28-181846 | every image verified on live boards, generic rule plus project extensions | §11.4.298, §11.4.293 | lines 13075, 12807 |
| R-2026-11-03-143742, R-2026-11-05-005809 | "REPRODUCE REPORTED ISSUES FIRST" | §11.4.292 | line 12758 |
| R-2026-11-03-144558, R-2026-11-05-005803 | work stays in the issue's context; every image no worse than the previous | §11.4.293 | line 12807 |
| R-2026-11-03-153345, R-2026-11-04-194950 | reproduction and investigation states on every item | §11.4.294 | line 12851 |
| operator mandate 2026-11-03 (consumer rulings section 19) | substitute app, same verdict | §11.4.295 | line 12965 |
| R-2026-11-05-201805, R-2026-11-05-222719 | rules for acting on GitHub Issues as soon as they appear | §11.4.296 | line 12995 |
| R-2026-11-07-140425, R-2026-11-06-143706, R-2026-11-07-125414, R-2026-11-12-172211; D-ALX-66, D-ALX-67 | "all our PR related rules and mandatory constraints get into the root constitution Submodule excpet the project specific parts" | §11.4.297 and `config/delivery.conf` (a mode a project declares; R-2026-11-12-172211 asked for it as the default, which §11.4.297 does not make it) | line 13035; pull requests 5 and 6 |
| R-2026-11-25-222334 (in part) | items in sync with every Git service's Issues | §11.4.300 mechanism (switch for this repository open: CON-601) | line 13146; pull requests 35 to 46 |

## 5. Superseded, not a root change, or otherwise resolved

Every row here now carries a resolved state — `not a root change`, `superseded`, `landed` with a `file:line` citation, or `open → <tracked item>`. CON-628 closed out the four rows that previously had no matching anchor.

| Source ids | Intent | Status | Reason and evidence |
| --- | --- | --- | --- |
| R-2026-11-06-140658, R-2026-11-06-162035 | "Assignment for PRs MUST BE only on this project level! Not the universal on root constitution level" | not a root change | account names stay in the consumer's configuration (§11.4.297(D)(1)) |
| D-ALX-189, R-2026-11-16-134235, R-2026-11-17-161854, R-2026-11-18-195936, R-2026-11-23-212259 | cap values 8/6, 12/10/8, 25/12, 40/25/12, 40 | superseded values | later order R-2026-11-23-223113 ("16 agents cap"); the consumer recorded on 2026-12-01 a request to stay at 8. The mechanism stays open as CON-602 |
| R-2026-07-22-174531 | quality work on one named model | superseded | the consumer's later standing rule fixes the model tiers (main work on the mid tier, reviews on the strongest) |
| R-2026-10-27-131341 (for that consumer) | optimistic done | superseded for the consumer only | D-ALX-1 (2026-11-05) retired PROVISIONAL-DONE as a done label there; the root anchor is unchanged (CON-626) |
| R-2026-11-26-020147 | which session owns the issue-sync engine | coordination, not a change request | no item |
| R-2026-07-28-100931 | release-cycle version bump on every QA deployment ("Extend the constitution!") | landed | `Constitution.md:11355` — §11.4.235(B) "POST-DEPLOY VERSION INCREMENT + MANUAL-QA-DEPLOY CYCLE BOUNDARY (extended 2026-07-28 — operator mandate …)"; the mandate phrase `0.1.5 since new cycle` occurs 1 time (`grep -c` = 1) |
| R-2026-07-18-040008 | session-limit preservation, lay-low and alias-switch mandate | landed | `Constitution.md:10618` — §11.4.196: per-alias `{session / weekly / subscription}` limit preservation and the operational-again epoch at `:10620` clause (B); the alias switch (rebind upward on recovery) at `:10620` clause (C) and `:9615` §11.4.147(e) API-quota-exhaustion-first-class-crash-class (rebind + resume from the killed agent's exact last point). "Lay-low" has NO dedicated anchor: it maps onto the bounded-park behaviour of §11.4.101, cited in the same block at `:10620` — recorded here as a mapping, not a separate landing |
| R-2026-10-02-185346 | a light-model tier for the lightest work | landed | `Constitution.md:11254` — §11.4.231 "lightest-capable-model-first with dynamic mid-task escalation"; the requested tier is bounded by clause (D.1), the `haiku` prohibition, present once (the consumer standing rule that forbids that tier is therefore consistent with the root anchor, not in conflict with it) |
| R-2026-10-17-01 | apply the token-exhaustion advice to the constitution | landed in part → open → CON-618, CON-619, CON-620, CON-621, CON-622 | landed: `scripts/token_efficiency/` exists (tracked) and `Constitution.md:10650` §11.4.198 (heavy token-optimization as an always-on default). Still open: CON-618 to CON-622, all five `Queued` in `docs/workable_items.db`; the 2026-12-03 consumer audit found measures M2 to M4 not in effect |

## 6. Consumer-side asks that are not changes of this repository

Listed so that nothing is lost; they are done in the consumer repository or by the operator, not here.

| Source | Ask | Needs |
| --- | --- | --- |
| token audit 2026-12-03, K3 | consumer CLAUDE.md and AGENTS.md under 16,384 bytes so its N-INV1 gate passes | operator order (its section 1e change control) and a consumer repo change |
| token audit, K4 | the semantic-search hint fires once per session or not in subagents (injected 86,159 times in 72 hours, used 0 times) | operator (user-scope plugin) |
| token audit, K5 | recapture the token-efficiency evidence files (45 days old; M2, M3, M4 and the gate are MISSING) and add a runtime gate row | consumer repo change |
| token audit, K6 | restart the conductor so the plugin allow-list loads | operator (timing) |
| token audit, K7 | separate top-level sessions per alias for load spreading | operator order (terms question first); see CON-614 |
| token audit, K8 | record the vendor PDF that fails the consumer's O-INV2 gate | consumer record (that work area is postponed) |
| token audit, K9 | trim the auto-memory index to at most 6 KB | operator or conductor |
| token audit findings | 0 of 400 dispatches declared `class=`; lanes to hand back at about 150 calls | conductor practice now; root parts are CON-622 and CON-619 |
| consumer CLAUDE.md section 7 rule 8 | the cap literal (8, 6 on API problems) against later cap orders | consumer change once CON-602 lands |
| D-OP-29 | three consumer CLAUDE.md/AGENTS.md amendments (U-Boot wording, the scratch-volume rule, enforcing versus permissive image) | operator order row in the consumer |
| R-2026-11-09-161308 | every image changelog carries a regulation-compliance section ("Project level constitution") | consumer |
| R-2026-11-05-133914, R-2026-11-05-160917 | the consumer's own project constitution extension | consumer |
| D-OP-5 point 3 | the consumer's gitlink of this repository moves from 90efceb8 to a newer `main` | consumer pull request |

## 7. Method, sources and limits

- Request ledger: 12,751 lines. A filter kept rows that name the constitution and dropped agent hand-backs and system
  notifications (3,534 rows), set aside four automated prompt variants (worker, heartbeat and progress-check prompts:
  3,299 rows whose constitution text is standing boilerplate), and left 168 unique operator rows, each read for its constitution sentences.
- Consumer decisions: 44 decisions of D-ALX-1 to D-ALX-348 name the root; the conflict register C-01 to C-37 was read for
  conflicts that touch root anchors (C-01, C-03, C-05, C-19, C-26, C-30, C-35, C-36, C-37).
- Consumer conductor ledger and task list of 2026-12-01 to 2026-12-03 (D-OP-4, D-OP-5, D-TOK-1 to D-TOK-5, D-OP-29).
- Consumer token audit of 2026-12-03 (`t1_d30_tokens/TOKEN_ACTIVATION_PLAN.md`, sha256
  666be69e1d9498f57b8d76fb790a665fa97032dd990463481ffb430d8bc06a41) and its kits K1 to K9.
- This repository: `Constitution.md` anchor headings on 2c0b3ad1 (275 headings with dates), pull requests 1 to 50, the
  tracker (CON-001 to CON-599) searched by keyword for overlap.
- Limits: the landed status in section 4 is a match by date and topic to an anchor heading or a path; whether every detail
  of a request is in the anchor text was not checked request by request. Rows without such a match are UNCONFIRMED (section 5).
  The consumer's queue file stops in mid-October; later queue rows were taken from the request ledger, which is complete.

# Prompt-history audit: gap register (2026-12-27)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **measured by an audit, not re-measured here**; every row is a lead until its pointer is re-run |
| Roadmap item | `CON-PENDING-AUDIT-DOCS` (placeholder; a real id is minted only by the id allocator or the sanctioned report path, never by hand) |

## Table of contents

- [What this is and its boundary](#what-this-is-and-its-boundary)
- [Top gaps, ranked](#top-gaps-ranked)
- [Requests 2026-11-21 to 2026-12-12 (part 2): PARTIAL, MISSING, UNKNOWN, DEFERRED-TRACKED rows](#requests-2026-11-21-to-2026-12-12-part-2-partial-missing-unknown-deferred-tracked-rows)
- [Requests 2026-12-13 to 2026-12-27 (part 3): PARTIAL, MISSING, UNKNOWN, DEFERRED-TRACKED rows](#requests-2026-12-13-to-2026-12-27-part-3-partial-missing-unknown-deferred-tracked-rows)
- [Mechanism and documentation gaps (part 4)](#mechanism-and-documentation-gaps-part-4)
- [Proposed tracker entries (placeholders, not filed)](#proposed-tracker-entries-placeholders-not-filed)

## What this is and its boundary

A read-only audit compared every operator request found in the transcripts and memory notes with what the repository
actually holds. This file records the rows that are **not fully incorporated**, with a pointer each that a person or a
gate can re-run. Sources: the audit reports for parts 2, 3 and 4 (kept outside the repository, under the audit working
directory; part 1, the first window, was still being written when this file was produced and is NOT covered here), measured on
`github/main` = `bbb73a91e` (2026-12-26); freshness against the live remote is `UNCONFIRMED` (a live fetch hung
in the audit sandbox). A status word is the audit's reading; `UNCONFIRMED` marks what the repository could not prove.
No credential appears here: two operator messages (2026-12-02 and 2026-12-18) carried credentials in plain text; the
values live only in session transcripts, and the rows only say so (rotation: `CON-PENDING-AUDIT-CREDENTIAL-ROTATION`).

## Top gaps, ranked

Ranked by user-visible bluff risk (part 4 ranking) and by operator-repeated asks (parts 2 and 3):

1. Request ledger dead since 2026-12-09 (A32, W3-18): the capture hook (CON-645) is not wired; this PR backfills rows by reconstruction only.
2. Decisions of 2026-12-01 to 2026-12-24 lived only in auto-memory (W3-03, A39): backfilled in `docs/operator_decisions/` by this PR.
3. 36 done-claiming items with no guard (part 4 rank 1) and 81 of 131 done-claims without a complete custody chain (rank 2).
4. TOON, HTTP/3 and Brotli mandate (A22): untracked in the tracker, not wired into provider calls, HTTP/3 absent.
5. Firebase release program (W3-11), Helix Terminator live program (W3-08), Naked But plan (W3-10): no tracked plan or item.
6. Context-efficiency program about half landed (W3-23, W3-24): WP3, WP4, WP5b, WP8, WP9, WP10 not on `main`; the four carriers are still 740 to 810 KB each.
7. Decision-layer token proof and automatic calibration (A19, A20, A05): no measured before/after, calibrator refuses, enforce mode unreachable.
8. 10x speed-up not measured (W3-21); the ALL-CAPS notice and the "safe to pick up" notice were never recorded (W3-22, W3-14).
9. The 2026-12-16 cleanup was not executed (W3-28): `paired_red.norm`, `paired_run1.norm`, `paired_run2.norm` and `docs/workable_items.db.bak-con678` are still tracked on `main`.
10. Gate and anchor mechanism debt (part 4 ranks 3 to 13): 429 named gates with no executable site, 9 of them silent; 135 individually registered owed ids without tracker links; 53 plus 129 anchors without a live mechanism gate.
11. Documentation: 10 script components with no manual, guide or FAQ reference, and 13 of 15 research units with no tracker reference.


## Requests 2026-11-21 to 2026-12-12 (part 2): PARTIAL, MISSING, UNKNOWN, DEFERRED-TRACKED rows

| id | date | request | pointer (re-runnable where marked) | status | gap | proposed placeholder |
| --- | --- | --- | --- | --- | --- | --- |
| A01 | 2026-11-24 | Break nothing, zero bugs/gaps; all verified deterministically on machine evidence + git status | §11.4.261/.262; docs/PRODUCTION_READINESS.md; items DB (496 Queued, 31 In progress) | PARTIAL | Standing invariant; zero-findings ratchet not at zero (Queued 496) |  |
| A03 | 2026-11-24/25 | Workable-items DB git-versioned and safely merged from upstreams, no loss/corruption | docs/workable_items.db tracked (git ls-files); git grep for a merge driver / .gitattributes entry for the DB = none | PARTIAL | No merge driver or documented DB-merge procedure found for the tracked binary DB; concurrent-branch DB merge safety UNCONFIRMED |  |
| A04 | 2026-11-25 / 12-04 / 12-07 | All work via PR: review, approval, merge by independent agents; for every incorporating project | §11.4.297 (opt-in by recorded decision), config/delivery.conf, scripts/pr/, PR #64 merge 7d2677ed3 | PARTIAL | Mandate is project-opt-in (default mode direct); 'every incorporating project' not enforced by default; independent-agent merge not machine-evidenced per PR |  |
| A05 | 2026-12-01 | TypeSafe.ai as main Jev provider must work; status banner/report; 402 handling; ranking | docs/jev/DECISIONS.md, scripts/jev/{jev-banner,jev-report,jev-status}.sh, memory project_jev_activation_decisions | PARTIAL | Live use unproven in window: docs/mission/v74/P4_jev_calibration.md shows only 1 question type, 0 calibrated |  |
| A07 | 2026-12-02 / 12-07 / 12-09 | Use Lumen + CodeGraph always, maximally, by all agents; keep Lumen running; max efficiency | §11.4.275, memory feedback_use_lumen_codegraph_always, P4_codegraph_lumen_efficiency.md, P4_lumen_zero_files.md | PARTIAL | Index health issues (zero files, CodeGraph full rebuild deferred 12-09 until low load); 'all agents' use not machine-proven |  |
| A08 | 2026-12-02 | Deep web research for missing tools; track root repos as submodules for user-space builds | no traceable artefact found | UNKNOWN | No tracker item/doc cites this order; UNCONFIRMED whether any submodule resulted | CON-PENDING-AUDIT-ROOT-REPO-SUBMODULES |
| A11 | 2026-12-03 | Fix recurring false alarm 'Constitution submodule missing' in Pi extension | plugins/pi-constitution (README/SPEC/TROUBLESHOOTING mention only) | UNKNOWN | Root-cause fix + regression test not located by pointer; only docs mention it | CON-PENDING-AUDIT-PI-FALSE-ALARM |
| A13 | 2026-12-03 | Fix 'Warning: lumen exited with status 1' | CHANGELOG mention only | PARTIAL | No gate/test pointer; recurrence UNCONFIRMED |  |
| A14 | 2026-12-03 / 12-05 | Raise max agents cap x2 | CON-602 Queued (cap engine absent); memory: cap raised to 12 (12-08 addendum) | PARTIAL | No cap engine; value lives in memory not in canon/config |  |
| A15 | 2026-12-03 / 12-04 | Release new version with README/docs/changelogs pushed to ALL upstreams; changelog for every release | docs/changelogs (v73.x, v74-pre-1/2), README | PARTIAL | Prod v74 not tagged (only -pre-1/-pre-2); per-upstream read-back of pre-releases (esp. GitHub Releases objects, 12-09 10:35 complaint) UNCONFIRMED |  |
| A16 | 2026-12-04 | Release script: all providers, safe when some unconfigured; BitBucket/Amazon/others; docs list all | scripts/release/release_all.sh, docs/guides/supported_git_providers.md | PARTIAL | No live proof for non-GitHub/GitLab providers recorded (P1 row 060 partial) |  |
| A19 | 2026-12-04 / 12-05 | Decision models used by all agents (Claude Code, Pi, OpenCode); measurable token reduction and speed-up | §11.4.279-.285, scripts/jev/jev-token-proof.sh, plugins/pi-jev-gate | PARTIAL | No measured BEFORE/AFTER token proof recorded (CM-JEV-TOKEN-REDUCTION); only 'gate' type ever traffic | CON-PENDING-AUDIT-JEV-TOKEN-PROOF |
| A20 | 2026-12-05 | Calibration/tuning must be fully automatic, out of the box, no user involvement (asked 'many times') | scripts/jev/systemd/*.timer.in, jev-calibrate*.sh | PARTIAL | P4_jev_calibration: calibrator ran and refused (nothing-calibratable); no thresholds file ever written; enforce mode unreachable | CON-PENDING-AUDIT-JEV-CALIBRATION-AUTO |
| A22 | 2026-12-04 | Use TOON over JSON, HTTP/3, Brotli wherever provider/API supports; research, live test, release | scripts/toon/*, scripts/net/lib_encoding.sh (cites 'CON-646'); docs/operator_decisions/2026-12-05_d15_toon_prerequisite_decision.md Part 2 OPEN | PARTIAL | Tracker id mismatch: CON-646 is the observability item, not this mandate (0 items mention TOON/brotli); no wiring into provider calls found; toon tests fail without toon_format (Part 2 open operator decision); HTTP/3 absent | CON-PENDING-AUDIT-TOON-HTTP3-BROTLI |
| A23 | 2026-12-04 | Research further tech to cut tokens multiple-fold, increase speed/quality | docs/optimization/README.md only | UNKNOWN | No tracked outcome list traced |  |
| A24 | 2026-12-04/05 | Setup/update: install all stack for Pi, Claude, OpenCode, Kimi, Kilo, Codex, Qwen, Gemini; animated ASCII art from logo; interactive choices | docs/guides/setup_script.md (ascii mentioned) | UNKNOWN | P1 row 071 status truncated; per-agent live install proof and ASCII-art animation not located by test pointer |  |
| A25 | 2026-12-05 | Live-test Constitution on /mnt/DATA1TB/projects/llm_catalog via curl update, repeat per release until zero issues; keep LLM-Catalog role in testing | docs/mission/v74/{P7_llm_catalog_live_test,LLM_CATALOG_LOOP,P7_llm_catalog_integration_plan}.md; memory 12-09pm: after v74 tag | DEFERRED-TRACKED | Zero workable items mention llm_catalog (DB search); P7 verdict 12-06 = gates FAIL at new pin; loop not yet run; tracked only by mission docs | CON-PENDING-AUDIT-LLM-CATALOG-LOOP |
| A27 | 2026-12-05 | setup/update must see latest changes before release/merge | scripts/setup.sh --ref / upstream-main logic | PARTIAL | Live proof against unmerged main UNCONFIRMED |  |
| A28 | 2026-12-05 | Zero-defects policy; no known issue unresolved; fix everything | §11.4.302, §11.4.261 | PARTIAL | 564 open items, Queued 496; v74 bar later reduced (A44) |  |
| A31 | 2026-12-05/06/07 | MISSION: gather all items + every prompt ever given, find forgotten/lost requirements, up to smallest details | docs/mission/v74/P1_prompt_archaeology{,_r2}.md, P1_items_census.md | PARTIAL | Archaeology stops 2026-12-06; prompts 12-07..12-09 (about 60 requirement-shaped) and Claude Code-session prompts not covered; this audit supplies them |  |
| A32 | 2026-12-05 / 11-17 | Every prompt captured mechanically (no loss) | §11.4.210; CON-645 Operator-blocked; history.md has 13 R-2026-12 rows, last edit 2026-12-09 | MISSING | UserPromptSubmit capture hook not wired (no .claude hook for it); ledger covers <5% of the ~400 operator prompts of 12-03..12-09; no rows for 12-08/12-09 prompts | CON-PENDING-AUDIT-REQUEST-CAPTURE-HOOK (existing CON-645) |
| A33 | 2026-12-06 | Investigate why so many mistakes/shortfalls; prevent recurrence; 'why STILL so many violations' (12-07) | none located (no findings doc by that name) | UNKNOWN | No root-cause analysis document traced for the 12-06/12-07 order | CON-PENDING-AUDIT-WHY-MISTAKES-ANALYSIS |
| A34 | 2026-12-06/07 | TUI glitching/stuck: investigate, disable animations, no stuck sessions | scripts/agent_extensions/{disable_pi_animations,apply_pi_render_budget}.sh, wave_supervisor.py | PARTIAL | Mechanisms exist; tracker has no TUI item (CON-617 is unrelated); fix not evidenced live; recurrence UNCONFIRMED |  |
| A35 | 2026-12-06 | All fixes must work in every consumer project out of the box | §11.4.28/.177 general | UNKNOWN | No mechanism/gate specific to this order |  |
| A36 | 2026-12-07 | Multi-account Claude Code (5) + Kimi Code (2) in Pi, guide, auto-switch on limits; must LIVE-test | scripts/agent_extensions/pi-msub, docs/multi_subscription/* | PARTIAL | Live proof blocked (D20/no-spend; window 12-09 closed without run); CON-2002/2003/2010 open; operator Claude login works not demonstrated |  |
| A37 | 2026-12-07 | Claude: Sonnet default, Opus complex+reviews; Kimi 2.7+ flash | docs/multi_subscription/MODEL_POLICY.md, §11.4.231 | PARTIAL | Enforcement items CON-622 (class mandatory) Queued |  |
| A38 | 2026-12-07 | New rule: fork third-party, fix, contribute PR, return to mainstream | §11.4.305 (anchor), CON-681, CON-2012 Queued | PARTIAL | Fork register + checker not landed; mechanism gates owed (OWED-GATE-212) |  |
| A39 | 2026-12-07 | Everything in items/continuation/history/memory always in sync to switch agents | CONTINUATION rev 22, history.md | PARTIAL | CONTINUATION and history.md last edited 12-09 while main moved to 12-21 and operator decisions 12-16..12-24 exist; decisions 12-01/12-08/12-09 live only in memory (docs/operator_decisions has nothing after 12-05) |  |
| A43 | 2026-12-09 | Pre-release ASAP; must appear on GitHub releases and all providers (Codeberg skipped) | tags helixconstitution-v74-pre-1/-pre-2 (2026-12-09), changelog v74-pre-2 commit 7b4566fde | PARTIAL | Release objects per provider not verified here (operator reported none on GitHub 10:35); pre-2 provider read-back UNCONFIRMED |  |
| A44 | 2026-12-09 | No issue passes through to final V74 | memory 12-20 'reduced v74 bar'; CONTINUATION: 34 in / 502 deferred | PARTIAL | Later operator decision narrowed bar; the 12-09 absolute order and the 12-20 reduction are not reconciled in a tracked doc |  |
| A46 | 2026-12-09 | Support weaker/stronger hosts (dynamic limits); approve writer_limits (min_mem_avail 20) + reindex | config/host_limits/baseline.tsv, docs/host_limits | PARTIAL | Reindex/CodeGraph rebuild deferred; weak-host proof UNCONFIRMED |  |
| A48 | 2026-12-09 | ID allocator first, re-mint above highest id; link collisions | CON-2001 Queued | DEFERRED-TRACKED | Allocator not built; collisions persist (items CON-681/CON-652) |  |
| A49 | 2026-12-02 | Credential given in prompt text (su/sudo) for scripts | session transcripts of 2026-12-02 hold it in clear | UNKNOWN | Secret exposure in transcripts; rotation not recorded (§11.4.10). Value not reproduced here | CON-PENDING-AUDIT-CREDENTIAL-ROTATION |
| A50 | 2026-12-07 | Check all warnings we get | none | UNKNOWN | No mechanism traced |  |
| A51 | 2026-12-04 | Fallback mechanisms and error handling critical for everything requested | general | UNKNOWN | No specific verification pointer |  |

## Requests 2026-12-13 to 2026-12-27 (part 3): PARTIAL, MISSING, UNKNOWN, DEFERRED-TRACKED rows

| id | date | request | pointer (re-runnable where marked) | status | gap | proposed placeholder |
| --- | --- | --- | --- | --- | --- | --- |
| W3-01 | 2026-12-15 11:47 | Pre-release ASAP then full production V74; once released stop | docs/CONTINUATION.md:136 (tag helixconstitution-v74 step 6); memory project_stop_after_v74 | PARTIAL | V74 not tagged at github/main bbb73a91e (2026-12-26); tag step still future |  |
| W3-02 | 2026-12-15 15:45 | Provide SpecKit planning materials for V75 in background in parallel with V74 | docs/mission/v75/MISSION.md (dated 2026-12-06), docs/mission/v75/spec001/ | DEFERRED-TRACKED | Operator replied 15:46 'will provide V75 materials soon'; no record that materials arrived or that background planning started after 12-15; no tracker item (DB has 0 title hits for V75) | CON-PENDING-AUDIT-V75-MATERIALS |
| W3-03 | 2026-12-16..24 (recurring) | 'Ask now all open questions' with options so everything unblocks; decisions 12-16,18,20,21,22,23,24 | memory project_operator_decisions_2026_12_16..24 (outside repo) | PARTIAL | Decisions exist ONLY in auto-memory. docs/operator_decisions/ newest file is 2026-12-05; §11.4.215/§11.4.66 want binding decision docs tracked in repo. 7 decision days unrecorded in repo |  |
| W3-06 | 2026-12-18 08:22 + 12:26 | Fix '~/.claude/CLAUDE.md no longer loads because CLAUDE_CONFIG_DIR is set' warning; Constitution work must not be broken | memory 2026-12-18 ('shared CLAUDE.md fix stays for all 5 aliases; no duplicate import'); user-scope <home>/.claude-claude5/CLAUDE.md (present) | PARTIAL | Fix lives in operator config outside repo; no tracker item, no gate asserting the import for all aliases; UNCONFIRMED warning is gone on all 5 aliases |  |
| W3-07 | 2026-12-18 16:24 | All full LIVE testing against LLM Catalog (this host) + external macOS host | docs/mission/v74/P7_llm_catalog_live_test.md, LLM_CATALOG_LOOP.md, P7_llm_catalog_integration_plan.md; CONTINUATION.md:137 (Phase 7) | DEFERRED-TRACKED | Phase 7 is post-release; no tracker item (DB 'LLM Catalog' 0 hits); live run not executed. Operator pasted host credentials in plain chat: not in tracked tree (git grep 0 for the value) but present in session transcript jsonl; rotation/handling not recorded (UNCONFIRMED) | CON-PENDING-AUDIT-LLM-CATALOG-LOOP |
| W3-08 | 2026-12-18 16:53 | Helix Terminator: full install+update of Constitution submodule and exhaustive LIVE validation, deterministic | memory only; CONTINUATION.md:137 mentions 'both'; CON-323/CON-324 (unrelated Dependabot items) | MISSING | No tracked doc/plan/item for Helix Terminator live program in repo (git grep helix_terminator in docs/scripts = 0; DB 'Helix Terminator' 0) | CON-PENDING-AUDIT-HELIX-TERMINATOR-LIVE |
| W3-10 | 2026-12-18 17:13 | Naked But as 4th live-test project; plan all live work in advance for all four projects | memory (path /mnt/DATA1TB/projects/naked_but) | MISSING | No plan/doc/item in repo mentioning Naked But live plan (DB 0 hits); the 'plan in advance' deliverable is absent | CON-PENDING-AUDIT-NAKED-BUT-PLAN |
| W3-11 | 2026-12-18 17:26 | Release all services/APIs/apps via Firebase; private submodule configs; debug+production variants; invites to 5 listed accounts | memory 2026-12-18 (two private repos per consumer, after v74 tag) | MISSING | Zero tracked docs/items for Firebase release (DB 0 hits; git grep only anchor text). Deferred by operator to after tag, but untracked => §11.4.197/.210 loss risk | CON-PENDING-AUDIT-FIREBASE-RELEASE |
| W3-13 | 2026-12-19 12:54 | Same exhaustive research+fix for the number/efficiency of gates | §11.4.276(I) gate budget; PR #72 gate-timing-store; triage G* PRs #73-#83 | PARTIAL | Memory 12-21 lists 'gate retirements' and 'D-3 propagation wrappers' as still-open operator decisions; no recorded gate-count/T0-time ratchet result |  |
| W3-14 | 2026-12-19 13:01/13:06/14:29 | Apply efficiency optimizations immediately; make them available to other projects via PRs; tell us when safe to pick up | PRs #71,#72,#134,#136; CONTINUATION rev 23 | PARTIAL | No 'safe to pick up' notice/record for other projects (asked 12-19 14:29, 18:00, 12-20 08:21); consumer pickup path unverified | CON-PENDING-AUDIT-PICKUP-NOTICE |
| W3-15 | 2026-12-20 11:50 | Release full prod as soon as fully manual-QA-ready; do not wait for QA | memory project_operator_decision_2026_12_20..; CONTINUATION.md:136 | PARTIAL | Decision recorded only in memory; tag not cut; qa-after-tag default flip pending per memory; operator-only files (huge_blockers.tsv, QA approval) status UNKNOWN |  |
| W3-16 | 2026-12-21 14:12/18:41/22:15 | Stay focused on V74; too many gates/processes make cycles insanely long; make room for optimization | docs/guides/review_speed_process.md; §11.4.276(J); PRs #134,#136 | PARTIAL | See W3-21: target not met |  |
| W3-17 | 2026-12-21 22:15, 12-25 01:40 | Pasted AFK overnight autonomous template (DECISIONS.md log; goals placeholders '[Insert specific goal]') | none | UNKNOWN | Template placeholders were never filled; it demands a DECISIONS.md which does not exist at repo root (only docs/jev/DECISIONS.md, unrelated). Intent (autonomy) covered by §11.4.101 |  |
| W3-18 | 2026-12-22 13:15 | Keep all docs, workable items, Issues, continuation docs, memory current | docs/CONTINUATION.md rev 23 (2026-12-24T14:10Z); docs/workable_items.db (666 items, max CON-682); docs/requests/history.md last modified 2026-12-09 | PARTIAL | CONTINUATION has no mention of context-efficiency work landed 12-24..26 (PRs #137-146); history.md has 0 rows after 12-09 (§11.4.208/.210 breach, gate CM-REQUEST-HISTORY-DOC-PRESENT passes anyway); no tracker items for any window request except decision-derived ones | CON-PENDING-AUDIT-REQUEST-CAPTURE-HOOK (existing CON-645) |
| W3-19 | 2026-12-22 13:15 | Tell us as soon as V74 is fully released to production | memory project_operator_decisions_2026_12_21 | DEFERRED-TRACKED | Not yet applicable (no release); only memory carries it |  |
| W3-20 | 2026-12-22 20:46 | After V74 release STOP and wait for V75 materials | memory project_stop_after_v74 | PARTIAL | Memory-only; no repo doc/CONTINUATION statement; docs/mission/v76,v77,v78 directories exist (pre-existing 12-07 audit work) so 'no V75 work unprompted' is not machine-checkable |  |
| W3-21 | 2026-12-24 13:04 | Make dev/delivery cycles at least 10x faster: research, bottleneck analysis, heavy optimization, deterministic evidence, fan out, merge via PRs | docs/guides/review_speed_process.md:38; /mnt/DATA7TB/claude-tmp/reviews/speedup/measure.md; PRs #133,#134,#136; §11.4.276(J) | PARTIAL | Own analysis states combined estimate 2-2.5x, NOT 10x (UNCONFIRMED); no machine-evidenced 10x measurement; reports live outside repo (/mnt/.../claude-tmp) | CON-PENDING-AUDIT-10X-MEASUREMENT |
| W3-22 | 2026-12-24 13:56 + 16:57 | Clear ALL-CAPS notice when optimizations are on main, before V74 finalization continues | none found | UNKNOWN | No all-caps notice found in assistant messages 12-24..12-27 (instrument blindness possible; UNCONFIRMED); operator re-asked 12-26 12:13 and 17:07 'merged to main yet?' implying notice not given | CON-PENDING-AUDIT-ALLCAPS-NOTICE |
| W3-23 | 2026-12-24 16:57 | Context-efficiency: only required context each turn, no redundancy, prevent token burn; deep research; LIVE deterministic validation; via PRs; then all-caps notice; Q7 finish ALL FOUR carriers before V74 | docs/superpowers/plans/2026-12-24-context-efficiency.md (PR #137); landed WP0 #139, WP1 #142, WP2 #146, WP5a #141, WP6 #138, WP7 #140, WP11 #145, WP12 #143, f7 #144 | PARTIAL | Not on main: WP3 router, WP4 hooks/ledger, WP5b carrier generator, WP8 live comparison, WP9 flip, WP10 hook registration (git log: 0 commits for wp3/wp4/wp8/wp10). Carriers still full-size: CLAUDE.md 746803 B, AGENTS.md 809130 B, GEMINI.md 746264 B, QWEN.md 739353 B. Live before/after untested. Coordinator reports PRs #147-151 NO-GO (not verified by me). Q6 launcher preflight open | CON-PENDING-AUDIT-CTX-REMAINING-WPS |
| W3-24 | 2026-12-24 16:58 | Everything fully smart and dynamic | plan WP3 router (not landed) | PARTIAL | Depends on WP3/WP4; static carriers remain |  |
| W3-25 | 2026-12-26 12:13/17:07 | Are all pre-V74 optimizations merged to main yet? + keep going, rise caps | CONTINUATION rev 23 stale | PARTIAL | Honest answer = no (W3-23); no status record in repo |  |
| W3-28 | 2026-12-16 (decisions) | Allocator in v74; 98-item bar; SLSA L2 precondition; PSI fail-closed; P1 calibration promotion rule critical in v74; PR delivery; delete 3 empty paired_*.norm and docs/workable_items.db.bak-con678; demote 31 stale In-progress rows | repo files still present at gh_main: paired_red.norm, paired_run1.norm, paired_run2.norm (0 bytes), docs/workable_items.db.bak-con678; tracker: 0 allocator items, 0 calibration-promotion item | PARTIAL | Cleanup NOT done (all 4 files tracked & present); allocator superseded (parked 12-22, one-line confirm pending); bar superseded 12-20; P1 calibration rule has no tracked item (CON-559 'promotion' unrelated?, UNCONFIRMED); SLSA/CON-641 replaced then dropped but CON-641 still Queued | CON-PENDING-AUDIT-1216-CLEANUP |
| W3-29 | 2026-12-18 (decisions) | Codeberg removed everywhere via PR; Firebase/consumer repos PRIVATE; poppler setup dep; remove token mask USER; g1/g6 gate overlap | PR #73 poppler; PR #83 g6; upstreams/codeberg.sh absent | PARTIAL | Codeberg: tracker still has CON-322 (Queued) and CON-412 refs; 12-22 note says 'local stale remote' so repo-side OK (UNCONFIRMED); Firebase private repos not created/recorded |  |
| W3-30 | 2026-12-13..14 | Any operator prompts on 12-13 and 12-14 | none extractable | UNKNOWN | No genuine user message in the sampled Claude Code transcripts earlier than 2026-12-15T11:31Z; earlier sessions (other alias dirs / Pi) not read |  |

## Mechanism and documentation gaps (part 4)

Pointers are the audit working files and the commands that regenerate them; re-run on the current `main` before relying on a count.

| rank | gap | count | class | pointer | status |
| --- | --- | --- | --- | --- | --- |
| 1 | done-claiming tracker items with NO guard_registry row and not in ratchet (RATCHET-GROWTH + L2-NO-GUARD) | 36 | custody | python3 -I scripts/custody/custody_sweep.py --config config/custody.conf --root . ; ids in new36.txt; sweep.json | CONFIRMED (ran sweep, fake HOME; VERDICT: FAIL) |
| 2 | done-claiming items total without complete chain (incomplete 81 of done=131; 45 ratcheted brownfield + 36 new) | 81 | custody | sweep.json last CUSTODY line | CONFIRMED |
| 3 | anchors with propagation wrapper but ZERO live mechanism gate (mechanism named, only deferred or absent) | 53 | anchor-gate | anchor_gap_broad.tsv (mech_live=0, wrapper=Y) | CONFIRMED-as-measured; instrument = gate token in scripts gate sites minus tsv; script-level tools not counted -> UNCONFIRMED per-anchor |
| 4 | anchors with NEITHER generated propagation wrapper NOR live mechanism gate | 129 | anchor-gate | anchor_gap_broad.tsv (wrapper=N, mech_live=0) | as above |
| 5 | named CM-* gates in Constitution.md with no executable site (registered deferral 420 + silent 9) | 429 | gate-ledger | named_noimpl.txt, tsv_gates.txt, silent.txt | CONFIRMED |
| 6 | named gates with NO gate site AND NO deferral row (silent gate debt, §11.4.227(A)) | 9 | gate-ledger | silent.txt: CM-AF-RELIABILITY-CHECK CM-AF-UI-DRIVEN CM-CODEGRAPH-WRITER-EXCLUSIVE CM-COVENANT-114-50 CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER CM-REOPENS-DOC-REVISION-HEADER CM-SCRIPT-DOCS-SYNC CM-UNIVERSAL-MARKDOWN CM-UNIVERSAL-MARKDOWN-EXPORT | CONFIRMED (token search; 2 may be legacy pre_build names -> check) |
| 7 | OWED-GATE-191 propagation wrappers never emitted (mechanical) | 131 | owed | rows.tsv col2=OWED-GATE-191 | CONFIRMED |
| 8 | OWED-GATE-192 named gates with no executable seam | 181 | owed | rows.tsv col2=OWED-GATE-192 | CONFIRMED |
| 9 | individually registered OWED ids (non-bulk) | 135 rows / 135 ids | owed | rows.tsv excluding 191/192 | CONFIRMED |
| 10 | OWED rows carrying a tracked-item id (CON/ATM) in the ledger row: 0 of 447; OWED ids referenced from Issues.md: 2 (175,209); 135 ids absent from Issues.md | 445 | owed-tracking | issues_ids.txt vs tsv_ids.txt | CONFIRMED; tracking may live in docs/owed_gate_implementations.md instead (4 CON ids cited there) -> docs-only tracking, not DB |
| 11 | OWED ids in ledger with no section in docs/owed_gate_implementations.md | 8 | owed | OWED-GATE-156..159,194,195,196,198 (CM-GUARD-GLOB-BASH-SEMANTICS, ...-UNCOMPUTABLE-VALUE-IS-V, ...-WRAPPER-AGNOSTIC-EMBEDDED-COMMAND, ...-DEEP-DOTDOT-AND-SYMLINK-GLOB, CM-SENSITIVE-DATA-IN-PRIVATE-SUBMODULE, CM-PRIVATE-SUBMODULE-VISIBILITY-READBACK, CM-SECRETS-ABSENT-FAILS-CLOSED, CM-EVERY-SPOTTED-ISSUE-FIXED) | CONFIRMED |
| 12 | deferral gate names in ledger not named in Constitution.md (stale/unanchored) | 11 | owed | tsv_gates minus named_gates (e.g. CM-FILE-LAYOUT-CANONICAL, CM-AUDIO-FIX-PRIORITY-DISPATCH) | CONFIRMED |
| 13 | owed doc lists gates neither in ledger nor as gate file | 3 | owed | owed_doc_orphans.tsv: CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER CM-CODEGRAPH-WRITER-EXCLUSIVE CM-ISSUE-SYNC-VERIFIED | CONFIRMED |
| 14 | scripts/ components with zero reference in docs/manuals/guides/faq (§11.4.257) | 10 | docs | nodoc_refined.tsv refs=0: amendment_log bench catalog-engine charts-engine firebase host_limits net scheduled-work-engine toon upstream_forks | CONFIRMED by path-reference search; name-heuristic gave 28 none-by-filename |
| 15 | components with no diagram by name (§11.4.258): 57 of 59; manifests list 87 rows total | 57 | docs | component_docs.tsv col5=0 | UNCONFIRMED (name heuristic; diagrams are system-level, not per-component) |
| 16 | docs/research units with zero tracker (DB) reference by path/name | 13 of 15 units | research | research_units.tsv items_ref=0 (only quality, root_cause_mistake_pattern referenced); docs/research/quality 88 files hold SOL POCs stated "proven, NOT wired" | CONFIRMED path search; implementing item may exist under other wording -> UNCONFIRMED |
| 17 | tracker export staleness: Issues.md/Fixed.md revision stamped 2026-12-09 while clone is 2026-12-26 | 2 | tracker | docs/Issues.md header; wi_copy.db counts equal export (551 open/115 fixed) | CONFIRMED stamps; DB freshness UNCONFIRMED |
| 18 | README badge anchors=317 vs 299 block-start anchors measured in Constitution.md (298 unique ids by heading regex) | 18 | badge | README.md line 3 vs anchors.txt | UNCONFIRMED (badge may count sub-anchors) |

Machine-checkable commands behind the headline numbers (run from a throwaway `--no-local` clone with a fake `HOME`):

- Custody: `python3 -I scripts/custody/custody_sweep.py --config config/custody.conf --root .` (the 36 ids are CON-008, 009, 046, 096, 158, 171, 176, 252, 271, 313, 373, 399, 402, 423, 436, 443, 446, 450, 453, 496, 516, 517, 539, 585, 586, 589, 590, 591, 624, 638, 647, 652, 653, 673, 674, 675).
- Silent gate names (named in `Constitution.md`, no gate site, no deferral row): `CM-AF-RELIABILITY-CHECK`, `CM-AF-UI-DRIVEN`, `CM-CODEGRAPH-WRITER-EXCLUSIVE`, `CM-COVENANT-114-50`, `CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER`, `CM-REOPENS-DOC-REVISION-HEADER`, `CM-SCRIPT-DOCS-SYNC`, `CM-UNIVERSAL-MARKDOWN`, `CM-UNIVERSAL-MARKDOWN-EXPORT` (two may be legacy pre-build names, `UNCONFIRMED`).
- Script components with zero reference in manuals, guides and FAQs: `scripts/amendment_log`, `bench`, `catalog-engine`, `charts-engine`, `firebase`, `host_limits`, `net`, `scheduled-work-engine`, `toon`, `upstream_forks`.
- `docs/research` units with no tracker reference: `P2_astgrep_rule_scope.md`, `README.md`, `action_prefix_system`, `extensions`, `git_providers_support_matrix.md`, `improvements`, `lens_known_false_positives.md`, `pi_tui_slowdown_root_cause.md`, `reactive_submodule_sync`, `reporting_actions`, `speckit_lifecycle`, `token_efficiency`, `tui_glitch_root_cause.md` (13 units; the audit counts `quality` and `root_cause_mistake_pattern.md` as referenced).
- Owed ledger ids with no section in `docs/owed_gate_implementations.md`: OWED-GATE-156 to 159, 194 to 196, 198.

## Proposed tracker entries (placeholders, not filed)

These names are **placeholders**. No `CON` id is minted here, and the real tracker database was not touched (the sanctioned
report path would write to it; filing waits for the id allocator or an operator-run report). Each line names what a filed
item must carry.

| placeholder | covers | evidence to carry |
| --- | --- | --- |

| CON-PENDING-AUDIT-10X-MEASUREMENT | W3-21 | rows above |
| CON-PENDING-AUDIT-1216-CLEANUP | W3-28 | rows above |
| CON-PENDING-AUDIT-ALLCAPS-NOTICE | W3-22 | rows above |
| CON-PENDING-AUDIT-CREDENTIAL-ROTATION | A49 | rows above |
| CON-PENDING-AUDIT-CTX-REMAINING-WPS | W3-23 | rows above |
| CON-PENDING-AUDIT-FIREBASE-RELEASE | W3-11 | rows above |
| CON-PENDING-AUDIT-HELIX-TERMINATOR-LIVE | W3-08 | rows above |
| CON-PENDING-AUDIT-JEV-CALIBRATION-AUTO | A20 | rows above |
| CON-PENDING-AUDIT-JEV-TOKEN-PROOF | A19 | rows above |
| CON-PENDING-AUDIT-LLM-CATALOG-LOOP | A25, W3-07 | rows above |
| CON-PENDING-AUDIT-NAKED-BUT-PLAN | W3-10 | rows above |
| CON-PENDING-AUDIT-PI-FALSE-ALARM | A11 | rows above |
| CON-PENDING-AUDIT-PICKUP-NOTICE | W3-14 | rows above |
| CON-PENDING-AUDIT-REQUEST-CAPTURE-HOOK (existing CON-645) | A32, W3-18 | rows above |
| CON-PENDING-AUDIT-ROOT-REPO-SUBMODULES | A08 | rows above |
| CON-PENDING-AUDIT-TOON-HTTP3-BROTLI | A22 | rows above |
| CON-PENDING-AUDIT-V75-MATERIALS | W3-02 | rows above |
| CON-PENDING-AUDIT-WHY-MISTAKES-ANALYSIS | A33 | rows above |
| CON-PENDING-AUDIT-OWED-LEDGER-TRACKING | part 4 ranks 7 to 11 | OWED ledger rows (447) cite no tracked item; 8 ids lack a section |
| CON-PENDING-AUDIT-SILENT-GATE-NAMES | part 4 rank 6 | the 9 silent gate names above |
| CON-PENDING-AUDIT-ANCHOR-MECHANISM-GATES | part 4 ranks 3 and 4 | 53 plus 129 anchors, `anchor_gap_broad.tsv` |
| CON-PENDING-AUDIT-UNDOCUMENTED-COMPONENTS | part 4 rank 14 | 10 components above |
| CON-PENDING-AUDIT-RESEARCH-UNITS | part 4 rank 16 | 13 research units above |
| CON-PENDING-AUDIT-UNGUARDED-DONE-CLAIMS | part 4 ranks 1 and 2 | 36 ids above |
| CON-PENDING-AUDIT-TRACKER-EXPORT-STALE | part 4 rank 17 | `docs/Issues.md` and `Fixed.md` stamped 2026-12-09 |

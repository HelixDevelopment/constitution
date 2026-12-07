# Release log — helixconstitution-v70

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (2)](#features-2)
  - [Fixes (11)](#fixes-11)
  - [Documentation (4)](#documentation-4)
  - [Chores and maintenance (6)](#chores-and-maintenance-6)
  - [Other changes (47)](#other-changes-47)
- [Full commit list (70 commits, newest first)](#full-commit-list-70-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v70` |
| Commit | `b95b853cc5c1eb61e6b5b7098026cf2b82c0605f` |
| Date | 2026-10-19T18:53:52+05:00 |
| Previous release | `helixconstitution-v69` |
| Commits in range | 70 |
| Footprint | 605 files changed, 108109 insertions(+), 19654 deletions(-) |

## Changes by type

### Features (2)

- **governance**: add §11.4.277 llmctl model validation gate + §11.4.278 HelixQA UI QA with Vision eyes (`4bcc95b3d9`)
- **submodule**: vendor llmctl v3.2.1 at submodules/llmctl (§11.4.28/§11.4.31) (`411389f715`)

### Fixes (11)

- **governance**: second-review fixes — hardened non-recursive gate, §11.4.278 status PROPOSED, headers (`83ca50395a`)
- **governance**: review fixes for §11.4.277 + non-recursive llmctl hub entry gate (`a890f608e2`)
- **fastcycle**: T048 round-3 structural remediation — review_record gate (record-as-pointer, guard table, capability from principals), sampling boundary matrix (single window rule, BLIND loaders), anchor_citations error-site inventory + index checksum, timing/golden/commit-stage test hardening (`ef82977bc8`)
- **fastcycle**: T048 round-2 structural remediation — tokens (atomic ingest, canonical order), sampling (single classifier, instant ordering), review-record binding to batch/change/round/base/head + all-batch coverage, baseline (session-kill, lock, protocol honesty) (`3e8e85556b`)
- **anchors**: recognise bare '### N.M Title' headings (1.1, 2.1), assign 11.4.276 to a group, regenerate constitution_index.yaml (`45df76bec7`)
- **fastcycle**: T048 round-1/2 remediation — timing/golden evidence binding (F-E), anchor_citations v3 + plan_struct causes (F-F2) (`70ae9f819a`)
- **fastcycle**: T048 restart round-1 structural remediation — token ingest, sampling as-of, review-record gate authority, baseline replay, anchor/plan-struct (R3-R8 NO-GO classes) (`30b2dd1648`)
- **hooks**: carrier-strip #35 — bounded-3-pass iterative entity-decode (`a71b1767b4`)
- **hooks**: carrier-strip #34 extended to detector-1 — double-escaped HTML tag FP (`7a422e00d6`)
- **hooks**: carrier-strips #32-#34 — AKIA doc-placeholder + HTML-rendering FPs (`60e1f42107`)
- **hooks**: carrier-strip #31 — ssh:// URL-form git remote email-adjacency FP (`a174007d08`)

### Documentation (4)

- **11.4.141**: extend token-efficiency mandate in place with measures M2-M9 (`f9290df111`)
- **11.4.54/.248**: per-project ticket-id key extension + codegraph_safe MemAvailable-floor knob (`50823897f0`)
- **11.4.277**: re-read clause against llmctl v3.2.2 (section 11.4.26) (`2e70099e26`)
- regenerate remaining doc twins (README/CHANGELOG/AGENT_GUARDRAILS/codegraph-Status/owed-gates) (`a398270979`)

### Chores and maintenance (6)

- **submodule**: bump llmctl pin v3.2.1 -> v3.2.2 (5c3dea57) (`b25497c210`)
- **submodules**: re-sync 5 submodule pointers to published upstream tips (`fc42f9d9f4`)
- **fastcycle**: justify SC2016 in commit-stage timer test (precheck gate) (`853fa64f1a`)
- **fastcycle**: justify SC1091 in r1restart golden regression (precheck gate) (`d1bb3bf4ba`)
- **fastcycle**: clear 24 shellcheck findings in round-1 fix delta (pre-review precheck gate) (`fd6785277f`)
- **fastcycle**: clear shellcheck findings in US1 review subject (pre-review precheck gate) (`1634b0353a`)

### Other changes (47)

- release(helixconstitution-v70): exhaustive README rewrite (rev 7) with machine-derived quality-badge row, CHANGELOG v70 entry, helix-deps pin re-sync (`b95b853cc5`)
- cascade: fix(optimizations): independent audit + remediation of packs 01-03 — real measurements replace false 'host cannot' claims (T-INV1..5 now PASS on provider usage objects: AFTER/BEFORE 0.19 workload, 0.178 constitution harness, tier cost ratio 0.059, cache-collapse proof), content-based gates for account stores/ccusage/O-INV2/M-INV2/build-cache (+8 token and +11 speed paired mutations: 61/61 and 24/24), ccache root cause fixed (image lacked ccache, CCACHE_EXEC never set), post-commit hook now honours doc_export.policy, constitution evidence artifacts + token_harness + slim catalog (20/20 mutations), docs corrected; open items recorded honestly (shared account stores, branch protection 403, image rebuild) (`4ca3208096`)
- cascade: feat(constitution): incorporate optimization pack 02 — progressive-disclosure layer in the constitution submodule: deterministic splitter (289 anchors -> catalog.json + rules/, byte-reproducible), 999-token lean core, real stdio MCP server (search/load/list/verify + per-call accounting), skill+plugin+LSP+codegraph+mcp surfaces with double-load guard, four validators (structure/behavior/tokens/submodule) and a 12/12 mutation matrix, docs (plan/harness/matrix/rollout/risk/evidence index), REPORT+HANDOFF with 6 DoD items honestly UNCONFIRMED/MISSING (no provider usage object, no AOSP build, no independent reviewer), measured discrepancies recorded (twin/undefined-anchor debt; literal 5000-token catalog target arithmetically impossible with per-entry sha256); pack 02 moved to completed/ with progress.md updated (`87e72cc50d`)
- cascade: chore(perf+gov): credential scan now OPT-IN (ATMOSPHERE_CREDSCAN=1; shared switch scripts/lib/credscan_switch.sh wired into pre-commit, commit_all and commit_docs_all; both directions proven 16/16) + scanner carrier-strips #36/#37 kill the synthetic-PEM and reserved-doc-TLD false positives (101/101 lib suite) + docs/context §11.4.141 M2-M9 budget set with context_footprint.sh + doc-export opt-in policy M7 + QA evidence (speaker-adb r2/r3, shellcheck deltas r3-r9, ATM-1176) + tracker/docs sync; constitution gitlink -> regenerated index (drift fix); optimization prompt packs 01-03 staged (`077ce4cb53`)
- cascade: docs(context): §11.4.141 M2-M9 always-loaded context budget (AGENTS/CLAUDE/GEMINI/QWEN slimmed, docs/context progressive-disclosure set, context_footprint.sh instrument + controls) + doc-export opt-in policy M7 wired into sync_issues_docs and the pre-build composite gate; QA evidence (ATM-1075 r2/r3, shellcheck-delta r3-r9, ATM-1176), tracker + docs sync; constitution gitlink -> regenerated index/group (drift fix) (`acd6261586`)
- gates: clear the 5 blocking shellcheck findings in the touched llmctl gate files (precheck sigpipe_fix_r2) (`01568c6eac`)
- gates: close the SIGPIPE x pipefail class across scripts/gates (review sigpipe_fix_r1 F1, F4) (`efc40b6cef`)
- suite_verdict_set_check_mutation_test: remove SIGPIPE-class site (printf | grep -q under pipefail) — second landing of the remedy batch, operator decision 19 (`36eda364a7`)
- regenerate constitution index after merging 5082389 (upstream left it stale) (`c28bacb188`)
- Merge remote main 5082389 into the reviewed pre-build remedy batch (round 6) (`2a6d6d52f4`)
- verdict-set checker: one rule id per rule, each pinned by an isolating fixture and a switch-off mutant; named entries always required; inner modes announced and refused (`a36722911a`)
- core-literal test: consumer literal tokens as data, present-means-mandatory, fixture-consumer pair (`58d579ae69`)
- gates: consumer-side verdict-set checker for the covenant and credscan suites; (z) needs PAIR VALID (`e438ee45a1`)
- core-literal test: the class is built from the consumer's own regexes read at test time; tracker prefixes as a word (`81a07cef0e`)
- credscan suite: sub-suite verdict reads two channels; paired wiring mutation test as sub-case (z) (`ae8562c2b8`)
- gates(propagation): pair the suite's failure accounting with a mutation test, wired as a gates-mode entry (`00b75aa500`)
- gates(index-fresh): drop the untested regenerate_if_stale.sh; the gate header states the only landed stage (`cf710b20ce`)
- credscan suite: run the AKIA-literal-free and core-literal sub-suites; widen the literal class; genericise its remaining members (`00f7d33f3c`)
- gates(propagation): test the compact-index / H2 engine branches — fixtures 9-18, six engine-mutant pairs wired into the suite, carrier-target restriction (`0e839b79ce`)
- credential_scan_lib: drop contiguous AKIA-shaped placeholder literals from the scanner's own source (carrier value unchanged); add test_credential_scan_lib_akia_literal_free.sh (`1f8ae934b2`)
- gates(propagation): compact-index equivalence + H2 block boundary in covenant_propagation_engine.sh (`0b689d47a6`)
- genericise project literals in 3 constitution scripts + SIGPIPE-safe here-strings in 4 test files; add cm_core_scripts_project_literal_free_mutation_test.sh (`3f9aa6c342`)
- gates: land CM-CONSTITUTION-INDEX-FRESH (gate + paired mutation + first-refusal row + regenerate_if_stale.sh) and bump submodules/continuum d88a007 -> 4639347 (pkg/chain + pkg/anchor) (`427cc34b5e`)
- merge: latest main (9b79553) into feat/llmctl-vision-helixqa-ui (`da6b6ec167`)
- merge: integrate upstream main (4091798) into the HXC-159 line (`9b79553412`)
- docs(§11.4.230(E)): regenerate .html/.pdf/.docx twins for the 7 Markdown files touched by 02587b9 (`4091798af4`)
- §11.4.230(E): quick visible first deliverable, hardening status + ledger tracked to production readiness (operator CRITICAL mandate 2026-10-12) (`02587b961f`)
- cascade: issues_01: Group A source fixes AU-01..08/12/13 + hardening gates, atmosphere 1.2.1-dev-0.2.9 and speaker mistiq_vader 1.0.0-dev-0.0.1 images flashed (D1/D2), speaker board bring-up fixes, pre-build triage 70->12 FAIL, Group B patch prep, V4/V5/V6 reworks, tracker ATM-1187..1197, progress docs W42; constitution gitlink -> 33ff52e (amendment 11.4.235(E) + kedge removal landed on all 8 remotes) (`f5224a8c0a`)
- REHEARSAL: remove orphan root design-toolkit gitlink (no .gitmodules mapping; re-introduced by e563fa8 after b9096ac removed it) (`33ff52ef7b`)
- REHEARSAL: remove kedge submodule (.gitmodules stanza, gitlink, run_verification.sh), merged with upstream design-toolkit .gitmodules relocation (`fa3a9cb664`)
- REHEARSAL: §11.4.235(E) amendment (10 paths, index regenerated on github/main 1c89813) (`1be1941b8b`)
- Fix design-toolkit submodule path in .gitmodules (`1c89813a86`)
- Auto-commit (`1d0485f552`)
- Auto-commit (`e563fa8d6a`)
- cascade: docs(mistiq-vader): close ATM-1117 round-4 scope + file ATM-1121 follow-up (`ac5d70df75`)
- HXC-159 F-13: extend skill frontmatter to a superset schema (Option C) (`e72175f905`)
- HXC-159 F-17: add real YAML frontmatter to 3 nameless constitution skills (`35413ac216`)
- HXC-159 F-19: promote nested-Markdown-fence auditor to a permanent CM-NO-NESTED-MARKDOWN-FENCE-LEAK gate (`24ae4264e6`)
- HXC-159 F-10: retire stale SuperBridge MCP references with local markers (`b1303c2642`)
- HXC-159 T-P8.04.2/.5: fix residual §11.4.168 nested-fence leaks in B.1/B.2 + add missing README cross-links (`9277b2be86`)
- HXC-159 T-P8.01.4/T-P8.03.5: fix nested-Mermaid-fence §11.4.168 defect + add Bridge layer-health diagram (`d0bb59838d`)
- HXC-159 T-B3.01/T-B3.02/T-B3.03: delete phantom L5, record 6-layer architecture (`31d079bc50`)
- HXC-159 T-B2.02: fix unquoted SUPERSPEC_PIN word-splitting risk in the never-yet-exercised L3-fresh-install path; mark path honestly UNTESTED (`ac46a03c2b`)
- HXC-159 T-B2.02/T-B2.03: fix probe-report race + add validate_bridge.sh paired mutation test (`b8eb42c582`)
- HXC-159 T-B2.02/T-B2.03: L3/L4 Bridge installer + honest validator (`b43a2a8b98`)
- HXC-159 T-B1.01/T-B1.02/T-B1.03: Bridge layer-presence probe + gate + supply-chain check (`96fb65b233`)
- HXC-159 T-P1.01/T-P1.02: normalise SKILL.md case + author multitrack manifest (`92986f836d`)

## Full commit list (70 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `b95b853cc5` | 2026-10-19 | release(helixconstitution-v70): exhaustive README rewrite (rev 7) with machine-derived quality-badge row, CHANGELOG v70 entry, helix-deps pin re-sync |
| `4ca3208096` | 2026-10-19 | cascade: fix(optimizations): independent audit + remediation of packs 01-03 — real measurements replace false 'host cannot' claims (T-INV1..5 now PASS on provider usage objects: AFTER/BEFORE 0.19 workload, 0.178 constitution harness, tier cost ratio 0.059, cache-collapse proof), content-based gates for account stores/ccusage/O-INV2/M-INV2/build-cache (+8 token and +11 speed paired mutations: 61/61 and 24/24), ccache root cause fixed (image lacked ccache, CCACHE_EXEC never set), post-commit hook now honours doc_export.policy, constitution evidence artifacts + token_harness + slim catalog (20/20 mutations), docs corrected; open items recorded honestly (shared account stores, branch protection 403, image rebuild) |
| `87e72cc50d` | 2026-10-18 | cascade: feat(constitution): incorporate optimization pack 02 — progressive-disclosure layer in the constitution submodule: deterministic splitter (289 anchors -> catalog.json + rules/, byte-reproducible), 999-token lean core, real stdio MCP server (search/load/list/verify + per-call accounting), skill+plugin+LSP+codegraph+mcp surfaces with double-load guard, four validators (structure/behavior/tokens/submodule) and a 12/12 mutation matrix, docs (plan/harness/matrix/rollout/risk/evidence index), REPORT+HANDOFF with 6 DoD items honestly UNCONFIRMED/MISSING (no provider usage object, no AOSP build, no independent reviewer), measured discrepancies recorded (twin/undefined-anchor debt; literal 5000-token catalog target arithmetically impossible with per-entry sha256); pack 02 moved to completed/ with progress.md updated |
| `077ce4cb53` | 2026-10-18 | cascade: chore(perf+gov): credential scan now OPT-IN (ATMOSPHERE_CREDSCAN=1; shared switch scripts/lib/credscan_switch.sh wired into pre-commit, commit_all and commit_docs_all; both directions proven 16/16) + scanner carrier-strips #36/#37 kill the synthetic-PEM and reserved-doc-TLD false positives (101/101 lib suite) + docs/context §11.4.141 M2-M9 budget set with context_footprint.sh + doc-export opt-in policy M7 + QA evidence (speaker-adb r2/r3, shellcheck deltas r3-r9, ATM-1176) + tracker/docs sync; constitution gitlink -> regenerated index (drift fix); optimization prompt packs 01-03 staged |
| `acd6261586` | 2026-10-17 | cascade: docs(context): §11.4.141 M2-M9 always-loaded context budget (AGENTS/CLAUDE/GEMINI/QWEN slimmed, docs/context progressive-disclosure set, context_footprint.sh instrument + controls) + doc-export opt-in policy M7 wired into sync_issues_docs and the pre-build composite gate; QA evidence (ATM-1075 r2/r3, shellcheck-delta r3-r9, ATM-1176), tracker + docs sync; constitution gitlink -> regenerated index/group (drift fix) |
| `f9290df111` | 2026-10-17 | docs(11.4.141): extend token-efficiency mandate in place with measures M2-M9 |
| `01568c6eac` | 2026-10-15 | gates: clear the 5 blocking shellcheck findings in the touched llmctl gate files (precheck sigpipe_fix_r2) |
| `efc40b6cef` | 2026-10-15 | gates: close the SIGPIPE x pipefail class across scripts/gates (review sigpipe_fix_r1 F1, F4) |
| `36eda364a7` | 2026-10-15 | suite_verdict_set_check_mutation_test: remove SIGPIPE-class site (printf \| grep -q under pipefail) — second landing of the remedy batch, operator decision 19 |
| `c28bacb188` | 2026-10-14 | regenerate constitution index after merging 5082389 (upstream left it stale) |
| `2a6d6d52f4` | 2026-10-14 | Merge remote main 5082389 into the reviewed pre-build remedy batch (round 6) |
| `a36722911a` | 2026-10-14 | verdict-set checker: one rule id per rule, each pinned by an isolating fixture and a switch-off mutant; named entries always required; inner modes announced and refused |
| `58d579ae69` | 2026-10-14 | core-literal test: consumer literal tokens as data, present-means-mandatory, fixture-consumer pair |
| `e438ee45a1` | 2026-10-14 | gates: consumer-side verdict-set checker for the covenant and credscan suites; (z) needs PAIR VALID |
| `50823897f0` | 2026-10-14 | docs(11.4.54/.248): per-project ticket-id key extension + codegraph_safe MemAvailable-floor knob |
| `81a07cef0e` | 2026-10-14 | core-literal test: the class is built from the consumer's own regexes read at test time; tracker prefixes as a word |
| `ae8562c2b8` | 2026-10-14 | credscan suite: sub-suite verdict reads two channels; paired wiring mutation test as sub-case (z) |
| `00b75aa500` | 2026-10-14 | gates(propagation): pair the suite's failure accounting with a mutation test, wired as a gates-mode entry |
| `cf710b20ce` | 2026-10-14 | gates(index-fresh): drop the untested regenerate_if_stale.sh; the gate header states the only landed stage |
| `00f7d33f3c` | 2026-10-14 | credscan suite: run the AKIA-literal-free and core-literal sub-suites; widen the literal class; genericise its remaining members |
| `0e839b79ce` | 2026-10-14 | gates(propagation): test the compact-index / H2 engine branches — fixtures 9-18, six engine-mutant pairs wired into the suite, carrier-target restriction |
| `1f8ae934b2` | 2026-10-14 | credential_scan_lib: drop contiguous AKIA-shaped placeholder literals from the scanner's own source (carrier value unchanged); add test_credential_scan_lib_akia_literal_free.sh |
| `0b689d47a6` | 2026-10-14 | gates(propagation): compact-index equivalence + H2 block boundary in covenant_propagation_engine.sh |
| `3f9aa6c342` | 2026-10-14 | genericise project literals in 3 constitution scripts + SIGPIPE-safe here-strings in 4 test files; add cm_core_scripts_project_literal_free_mutation_test.sh |
| `427cc34b5e` | 2026-10-14 | gates: land CM-CONSTITUTION-INDEX-FRESH (gate + paired mutation + first-refusal row + regenerate_if_stale.sh) and bump submodules/continuum d88a007 -> 4639347 (pkg/chain + pkg/anchor) |
| `2e70099e26` | 2026-10-14 | docs(11.4.277): re-read clause against llmctl v3.2.2 (section 11.4.26) |
| `da6b6ec167` | 2026-10-14 | merge: latest main (9b79553) into feat/llmctl-vision-helixqa-ui |
| `b25497c210` | 2026-10-14 | chore(submodule): bump llmctl pin v3.2.1 -> v3.2.2 (5c3dea57) |
| `9b79553412` | 2026-10-13 | merge: integrate upstream main (4091798) into the HXC-159 line |
| `83ca50395a` | 2026-10-13 | fix(governance): second-review fixes — hardened non-recursive gate, §11.4.278 status PROPOSED, headers |
| `a890f608e2` | 2026-10-13 | fix(governance): review fixes for §11.4.277 + non-recursive llmctl hub entry gate |
| `4bcc95b3d9` | 2026-10-13 | feat(governance): add §11.4.277 llmctl model validation gate + §11.4.278 HelixQA UI QA with Vision eyes |
| `411389f715` | 2026-10-13 | feat(submodule): vendor llmctl v3.2.1 at submodules/llmctl (§11.4.28/§11.4.31) |
| `4091798af4` | 2026-10-13 | docs(§11.4.230(E)): regenerate .html/.pdf/.docx twins for the 7 Markdown files touched by 02587b9 |
| `02587b961f` | 2026-10-13 | §11.4.230(E): quick visible first deliverable, hardening status + ledger tracked to production readiness (operator CRITICAL mandate 2026-10-12) |
| `f5224a8c0a` | 2026-10-12 | cascade: issues_01: Group A source fixes AU-01..08/12/13 + hardening gates, atmosphere 1.2.1-dev-0.2.9 and speaker mistiq_vader 1.0.0-dev-0.0.1 images flashed (D1/D2), speaker board bring-up fixes, pre-build triage 70->12 FAIL, Group B patch prep, V4/V5/V6 reworks, tracker ATM-1187..1197, progress docs W42; constitution gitlink -> 33ff52e (amendment 11.4.235(E) + kedge removal landed on all 8 remotes) |
| `33ff52ef7b` | 2026-10-12 | REHEARSAL: remove orphan root design-toolkit gitlink (no .gitmodules mapping; re-introduced by e563fa8 after b9096ac removed it) |
| `fa3a9cb664` | 2026-10-12 | REHEARSAL: remove kedge submodule (.gitmodules stanza, gitlink, run_verification.sh), merged with upstream design-toolkit .gitmodules relocation |
| `1be1941b8b` | 2026-10-12 | REHEARSAL: §11.4.235(E) amendment (10 paths, index regenerated on github/main 1c89813) |
| `1c89813a86` | 2026-10-11 | Fix design-toolkit submodule path in .gitmodules |
| `1d0485f552` | 2026-10-11 | Auto-commit |
| `e563fa8d6a` | 2026-10-11 | Auto-commit |
| `fc42f9d9f4` | 2026-10-11 | chore(submodules): re-sync 5 submodule pointers to published upstream tips |
| `853fa64f1a` | 2026-10-08 | chore(fastcycle): justify SC2016 in commit-stage timer test (precheck gate) |
| `ef82977bc8` | 2026-10-08 | fix(fastcycle): T048 round-3 structural remediation — review_record gate (record-as-pointer, guard table, capability from principals), sampling boundary matrix (single window rule, BLIND loaders), anchor_citations error-site inventory + index checksum, timing/golden/commit-stage test hardening |
| `3e8e85556b` | 2026-10-08 | fix(fastcycle): T048 round-2 structural remediation — tokens (atomic ingest, canonical order), sampling (single classifier, instant ordering), review-record binding to batch/change/round/base/head + all-batch coverage, baseline (session-kill, lock, protocol honesty) |
| `d1bb3bf4ba` | 2026-10-08 | chore(fastcycle): justify SC1091 in r1restart golden regression (precheck gate) |
| `45df76bec7` | 2026-10-08 | fix(anchors): recognise bare '### N.M Title' headings (1.1, 2.1), assign 11.4.276 to a group, regenerate constitution_index.yaml |
| `70ae9f819a` | 2026-10-08 | fix(fastcycle): T048 round-1/2 remediation — timing/golden evidence binding (F-E), anchor_citations v3 + plan_struct causes (F-F2) |
| `fd6785277f` | 2026-10-08 | chore(fastcycle): clear 24 shellcheck findings in round-1 fix delta (pre-review precheck gate) |
| `30b2dd1648` | 2026-10-08 | fix(fastcycle): T048 restart round-1 structural remediation — token ingest, sampling as-of, review-record gate authority, baseline replay, anchor/plan-struct (R3-R8 NO-GO classes) |
| `1634b0353a` | 2026-10-08 | chore(fastcycle): clear shellcheck findings in US1 review subject (pre-review precheck gate) |
| `a71b1767b4` | 2026-10-05 | fix(hooks): carrier-strip #35 — bounded-3-pass iterative entity-decode |
| `a398270979` | 2026-10-05 | docs: regenerate remaining doc twins (README/CHANGELOG/AGENT_GUARDRAILS/codegraph-Status/owed-gates) |
| `7a422e00d6` | 2026-10-05 | fix(hooks): carrier-strip #34 extended to detector-1 — double-escaped HTML tag FP |
| `60e1f42107` | 2026-10-05 | fix(hooks): carrier-strips #32-#34 — AKIA doc-placeholder + HTML-rendering FPs |
| `ac5d70df75` | 2026-10-05 | cascade: docs(mistiq-vader): close ATM-1117 round-4 scope + file ATM-1121 follow-up |
| `a174007d08` | 2026-10-05 | fix(hooks): carrier-strip #31 — ssh:// URL-form git remote email-adjacency FP |
| `e72175f905` | 2026-09-23 | HXC-159 F-13: extend skill frontmatter to a superset schema (Option C) |
| `35413ac216` | 2026-09-23 | HXC-159 F-17: add real YAML frontmatter to 3 nameless constitution skills |
| `24ae4264e6` | 2026-09-23 | HXC-159 F-19: promote nested-Markdown-fence auditor to a permanent CM-NO-NESTED-MARKDOWN-FENCE-LEAK gate |
| `b1303c2642` | 2026-09-23 | HXC-159 F-10: retire stale SuperBridge MCP references with local markers |
| `9277b2be86` | 2026-09-23 | HXC-159 T-P8.04.2/.5: fix residual §11.4.168 nested-fence leaks in B.1/B.2 + add missing README cross-links |
| `d0bb59838d` | 2026-09-23 | HXC-159 T-P8.01.4/T-P8.03.5: fix nested-Mermaid-fence §11.4.168 defect + add Bridge layer-health diagram |
| `31d079bc50` | 2026-09-22 | HXC-159 T-B3.01/T-B3.02/T-B3.03: delete phantom L5, record 6-layer architecture |
| `ac46a03c2b` | 2026-09-22 | HXC-159 T-B2.02: fix unquoted SUPERSPEC_PIN word-splitting risk in the never-yet-exercised L3-fresh-install path; mark path honestly UNTESTED |
| `b8eb42c582` | 2026-09-22 | HXC-159 T-B2.02/T-B2.03: fix probe-report race + add validate_bridge.sh paired mutation test |
| `b43a2a8b98` | 2026-09-22 | HXC-159 T-B2.02/T-B2.03: L3/L4 Bridge installer + honest validator |
| `96fb65b233` | 2026-09-22 | HXC-159 T-B1.01/T-B1.02/T-B1.03: Bridge layer-presence probe + gate + supply-chain check |
| `92986f836d` | 2026-09-13 | HXC-159 T-P1.01/T-P1.02: normalise SKILL.md case + author multitrack manifest |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v70^{commit}
git log --oneline helixconstitution-v69..helixconstitution-v70 | wc -l
git diff --shortstat helixconstitution-v69..helixconstitution-v70
python3 scripts/release/release_changelog.py . helixconstitution-v70 --print | diff - docs/changelogs/helixconstitution-v70.md
```

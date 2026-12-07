# Mission v77 - Phase 1 Discovery: Trustworthy Open-Work Inventory

**Revision:** 1
**Last modified:** 2026-12-07T12:39:59Z

**Scope:** every non-terminal row of `docs/workable_items.db` (`current_location='Issues'`, 546 rows at generation time). Read-only: the database and `docs/Issues.md` were not modified.

**Method.** Titles were not trusted. For the priority subset (every `Type=Bug`, plus every item whose title names a gate / test / build / release / retest) the premise was re-established by running the command the item itself cites, reading the artefact it names, or probing the shipped tool with a control needle (a positive control that must BLOCK and a negative control that must ALLOW, so a zero result cannot be read as evidence of absence - §11.4.201(7)(b) / §11.4.273).

Full per-item data: [`WORK_INVENTORY.tsv`](WORK_INVENTORY.tsv) (metadata lines are `#`-prefixed; the column header follows them).

## 1. Counts

| Measure | Count |
| --- | --- |
| Non-terminal items in the DB | **546** |
| ... Type=Bug | 133 |
| ... Type=Task | 393 |
| ... Type=Feature | 20 |
| ... Status=Queued | 489 |
| ... Status=In progress | 37 |
| ... Status=Ready for testing | 16 |
| ... Status=Reopened | 2 |
| ... Status=Operator-blocked | 2 |
| Items with a NON-EMPTY `closure_criteria` in the DB | **0** |
| Items whose premise was RE-VERIFIED in this pass | **57** |

### Verdict distribution (measured)

| verified_premise | Count | Meaning |
| --- | --- | --- |
| `NOT-RE-VERIFIED` | 489 | outside this pass's priority subset |
| `VERIFIED-LIVE` | 10 | premise reproduced live, with a control needle where applicable |
| `CLOSEABLE-CONFIRMED` | 7 | already fixed; independently re-measured - safe to move to Fixed.md |
| `VERIFIED-EXACT` | 6 | the cited line / artefact states the claimed defect verbatim |
| `VERIFIED-STRUCTURAL` | 5 | code read at the cited site supports the claim; not executed |
| `VERIFIED-REFINED` | 4 | defect real but its stated cause/shape has changed; premise needs restating |
| `PRESENT-UNMEASURED` | 4 | artefact present, behaviour not executed |
| `VERIFIED-PRESENT` | 3 | artefact exists; the behavioural claim was not re-executed |
| `STALE-CONFIRMED` | 3 | premise measurably FALSE - close or re-scope |
| `DUPLICATE-CONFIRMED` | 2 | duplicate of a live canonical id - link, do not fix twice |
| `RE-ANCHOR-OWED` | 2 | cited line numbers / identifiers no longer resolve - premise cannot be verified until re-anchored |
| `PATH-DRIFT` | 2 | the cited path does not exist at that location; the file lives elsewhere |
| `VERIFIED-WORSE` | 1 | premise true and the measured magnitude has GROWN |
| `VERIFIED-MAGNITUDE-STALE` | 1 | defect still real, the numbers in the title are stale |
| `PARTIAL` | 1 | part of the class is fixed, part remains |
| `PARTIAL-EVIDENCE` | 1 | some cited evidence present, the decisive number not re-derived |
| `SYMBOL-LOCATION` | 1 | the item names a symbol, not a path, and that symbol lives in an unexpected directory |
| `SUBJECT-ABSENT` | 1 | the construct the item names is absent from the tree |
| `NOT-REPRODUCED` | 1 | the claimed failure did not reproduce under the cited instrument |
| `UNMEASURED` | 1 | code located, claim not executed |
| `PRESENT-PARTIAL` | 1 | artefact present and partly matching; decisive cases not executed |

## 2. Items whose premise is now FALSE or must be restated

### 2a. STALE - premise measurably false, close or re-scope

- **CON-640** - Documentation debt: 1283 scripts lack a docs/scripts companion guide, 452 docs lack a revision header, 461 docs orphaned from README
  - measured: guide premise false: 753 of 2127 tracked .sh lack a docs/scripts guide (not 1283); residual revision-header claim real: 371 of the first 400 tracked docs/**/*.md lack a **Revision:** header
- **CON-644** - A fresh checkout has 0 of 27 submodules initialised and no gate reports which capabilities that removes
  - measured: 29 submodules declared in .gitmodules, 29 initialised, 0 missing (item claims 0 of 27)
- **CON-648** - No machine check binds the four mandated status documents to reality: an absent SLSA record, capability matrix, readiness tracker or request ledger was invisible
  - measured: all three named records EXIST (docs/security/SLSA_LEVEL.md, docs/services/CAPABILITY_MATRIX.md, docs/PRODUCTION_READINESS.md) and three gates PASS reading them: cm_cutting-edge-posture-always-on PASS (21 components x 10 invariants), cm-capability-matrix-present-and-in-sync PASS (5 checks), cm-production-readiness-tracker-present PASS (66-row matrix); only config/observability_signals.tsv is absent and that absence is the declared consumer DATA the CON-646 gate already reports as UNCONFIRMED

### 2b. Refined - defect real, stated cause or shape changed

- **CON-645** - The 11.4.210 operator-request auto-capture hook is not wired: no .claude/settings.json and no UserPromptSubmit writer for docs/requests/history.md
  - measured: the hook EXISTS and CM-REQUEST-CAPTURE-HOOK-WIRED PASSES on this host, but .claude/settings.json is untracked and ignored by .gitignore:63, so a fresh clone has none - the defect is NOT-DELIVERED, not no-writer; the gate reads the host file and cannot see the delivery gap
- **CON-669** - The §11.4.40 full retest cannot be produced: run_full_suite.sh REFUSES with exit 12 (REFUSED-RECENT-WORK) because no fresh §11.4.46 artefact covers this tree, whose working-tree hash keeps changing (29 dirty paths at HEAD 66aad03)
  - measured: tree is no longer the claimed 29-dirty-path state (1 dirty path at 59b50c778961); no recent_work artefact exists for the current fingerprint, but 29 artefacts exist for other fingerprints - the named cause (tree keeps moving) no longer holds; the remaining remedy is one --write run
- **CON-654** - cm_oracle_strategy_named_and_independent.sh is permanently RED: 221 files are above the committed ratchet baseline at HEAD
  - measured: cm_oracle_strategy_named_and_independent.sh -> FAIL over=10 new=0 total=328 (the item's 221 above a 3166 total is no longer the shape; still RED)
- **CON-653** - git-env census does not PASS on main: 171 tracked code files are UNSCRUBBED (160 added, 11 edited after the CON-402 landing) because no seam runs the census
  - measured: git_env_class_census.py -> FAIL, members=1150 hermetic=636 exempt=193 unscrubbed=321 (the item's 171 has grown to 321)
- **CON-642** - No 11.4.40 retest evidence exists for the current tree while v73.4-v73.6 shipped PROVISIONAL on a non-green retest
  - measured: docs/qa/release-evidence/ DOES exist but holds only retest-latest.json.TEMPLATE, manual-qa-latest.confirmed.TEMPLATE and README - zero real evidence files

### 2c. Cannot be re-verified as written (line / identifier drift)

- **CON-328** - Jev gate: an uppercase HTTPS:// JEV_BASE_URL sends the decision body without the key pin to an unpinned origin (jev-gate.sh:353,454,466)
  - measured: cited lines jev-gate.sh:353,454,466 now hold unrelated code (tokenizer / _build_req); no case-normalisation of JEV_BASE_URL exists (only the pin hash is lowercased at :279), so the class looks real but the item cannot be re-verified line-by-line
- **CON-329** - Jev MCP: JEV_MCP_MAX_ATTEMPTS of 0 or less means 1 attempt while the gate maps the same values to 3 (jev_mcp.py:452 vs jev-gate.sh:444)
  - measured: no MAX_ATTEMPTS identifier exists in submodules/claude_toolkit/scripts/jev_mcp.py or jev-gate.sh; cited jev_mcp.py:452 is an SSL docstring and jev-gate.sh:444 is a tokenizer - the named knob was renamed or removed
- **CON-591** - Secret readers miss an unquoted IDENTIFIED BY value, heredoc values and leet or rot13 key names (PR #21 review finding 2)
  - measured: no 'IDENTIFIED BY' literal exists anywhere under scripts/credscan/, so that part of the claim has no subject in the tree as laid out

### 2d. Claimed failure did not reproduce

- **CON-593** - Issues.md export: CON-112 and CON-113 text '</dev/null)' breaks the pandoc render (PR #17 r10 README)
  - measured: '</dev/null)' still occurs 2x in docs/Issues.md and 14 'dev/null' survive into the HTML, but 'pandoc -f gfm docs/Issues.md' exits rc=0 in this pass - the claimed render BREAK is not reproduced by the pandoc path

## 3. Duplicates

| id | type | canonical id | evidence |
| --- | --- | --- | --- |
| CON-523 | Task | **CON-446** | both are 'the drift check reads the candidate/vehicle tree instead of the base tree'; CON-446 confirmed present in the DB |
| CON-553 | Task | **CON-413** | both are 'U3 fg_scrub multi-line compares substrings so reviewer mutants V2/V3 survive'; CON-413 confirmed present |

Both were re-confirmed independently in this pass. Per §11.4.214 a same-defect report must LINK to the canonical id and must not mint a second fix; the reopen counter belongs to CON-446 and CON-413.

## 4. Items referencing a path that does not exist at the cited location

| id | cited path | reality |
| --- | --- | --- |
| CON-237 | `tests/test_consumer_required_helper.sh` | exists at `scripts/fastcycle/tests/test_consumer_required_helper.sh` |
| CON-493 | `lib/consumer_required.sh` | exists at `scripts/fastcycle/tests/lib/consumer_required.sh` |
| CON-590 | symbol `secret_canon.hits()` | the symbol lives in `scripts/workable-items/secret_canon.py:721`, not under `scripts/credscan/` |
| CON-655 | `tests/check_safepath_census.py` | exists at `scripts/fastcycle/tests/check_safepath_census.py` |

Two further 'missing paths' are the FINDING itself, not drift: `scripts/scheduled-work-engine/bin/` (CON-643) and `docs/qa/release-evidence/retest-latest.json` (CON-669) are legitimately absent. One reference is cross-repository: CON-665 cites `scripts/pre_build_verification.sh`, which belongs to a CONSUMER project, not to this repository - a reader of this tree cannot execute that citation.

A repo-wide sweep of every path-like token in all 546 descriptions found **9 missing references across 7 items** - the four in the table, three under CON-643, and one cross-repository citation (CON-665). Of those 9, only CON-237, CON-493 and CON-655 are genuine rot (the file moved one directory deeper); the rest are either the finding itself or a citation a reader of this tree cannot execute. Path rot is therefore NOT the dominant inventory defect; **stale premises and absent closure criteria are**.

## 5. Ranked top-40 actionable

Ranked by: release-blocking effect x whether the premise was verified live in this pass. Every row carries a concrete closure criterion that can be checked mechanically.

| # | id | Type | Status | Premise (measured) | Closure criterion |
| --- | --- | --- | --- | --- | --- |
| 1 | **CON-642** | Bug | Queued | VERIFIED-REFINED - docs/qa/release-evidence/ DOES exist but holds only retest-latest.json.TEMPLATE, manual-qa-latest.confirmed.TEMPLATE and README - zero real evidence files | docs/qa/release-evidence/retest-latest.json AND manual-qa-latest.confirmed exist (real files, not .TEMPLATE), each naming a commit sha and a verdict, and scripts/run_full_suite.sh --record-retest-evidence reproduces them on that same commit. |
| 2 | **CON-669** | Task | Queued | VERIFIED-REFINED - tree is no longer the claimed 29-dirty-path state (1 dirty path at 59b50c778961); no recent_work artefact exists for the current fingerprint, but 29 artefacts exist for other fingerprints - the named cause (tre | scripts/run_full_suite.sh reaches a finished verdict (not exit 12) on a NAMED commit, and docs/qa/release-evidence/retest-latest.json exists naming that commit and that verdict, with the tree fingerprint identical before and after the run. |
| 3 | **CON-653** | Bug | Queued | VERIFIED-WORSE - git_env_class_census.py -> FAIL, members=1150 hermetic=636 exempt=193 unscrubbed=321 (the item's 171 has grown to 321) | bash scripts/validation/git_env_class_census.py exits 0 with unscrubbed=0, or every remaining unscrubbed file carries a justified row in config/git_env_class_exemptions.tsv and the census prints PASS. |
| 4 | **CON-654** | Bug | Queued | VERIFIED-MAGNITUDE-STALE - cm_oracle_strategy_named_and_independent.sh -> FAIL over=10 new=0 total=328 (the item's 221 above a 3166 total is no longer the shape; still RED) | bash scripts/gates/cm_oracle_strategy_named_and_independent.sh prints ORACLE-VERDICT PASS with over=0, and at least one annotated test function exists per ratchet-baseline file (or a recorded §11.4.66 re-baseline decision citing the new baseline file). |
| 5 | **CON-655** | Task | Queued | VERIFIED-EXACT - MUT_ONLY=CARRY-RW7 test_fastcycle_r6_mutations.sh -> pairs=420 drift=13 needle=ok, NOT ok anchor census rc=1, pass=0 fail=1 | MUT_ONLY=CARRY-RW7 bash scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh prints drift=0 and rc=0, and a MUT_ONLY run of each of the 13 re-expressed ids reports each one CAUGHT. |
| 6 | **CON-373** | Bug | Queued | VERIFIED-LIVE - guard-destructive-paths.py ALLOWs the P07 shape 'sh -s foo <<< rm -rf /home' (rc=0) while the class-P control 'rm -rf /home' BLOCKs (rc=2); control needle proven | A probe payload 'sh -s foo' carrying a class-P delete is BLOCKED (exit 2) by guard-destructive-paths.py, with the case added to tests/hooks bypass suite and a paired §1.1 mutation proving the case can fail. |
| 7 | **CON-374** | Bug | Queued | VERIFIED-LIVE - guard ALLOWs 'f() ( sh ); echo rm -rf /home | f' (rc=0); same control needle (rc=2 block / rc=0 benign) proves the instrument sees both polarities | A probe payload feeding a shell from a function body with a class-P delete is BLOCKED (exit 2), with the S08b case in the bypass suite and a paired mutation. |
| 8 | **CON-375** | Bug | Queued | VERIFIED-LIVE - guard ALLOWs the "${x:-'}" divergence shape (rc=0); control needle proven in the same probe run | The '${x:-'}' payload is parsed identically by the guard and by an outer dash for the class-P decision (blocked), with an A01 case in the bypass suite and a paired mutation. |
| 9 | **CON-641** | Task | Queued | VERIFIED-LIVE - no hosted-CI surface exists (.github/workflows, .gitlab-ci.yml, .gitlab, .circleci, Jenkinsfile, .woodpecker.yml, azure-pipelines.yml all absent); docs/security/SLSA_LEVEL.md exists and records L0 | docs/security/SLSA_LEVEL.md records CURRENT LEVEL SLSA Build L2 with a cited provenance artifact path for the tagged release, and a gate refuses a release whose provenance is absent. |
| 10 | **CON-643** | Bug | Queued | VERIFIED-LIVE - mcp/scheduled-work-mcp.json registers scripts/scheduled-work-engine/bin/scheduled-work and that path is absent on checkout | A tracked scripts/scheduled-work-engine launcher builds the binary on demand, mcp/scheduled-work-mcp.json points at it, and a gate asserts every command in mcp/*.json is tracked or buildable. |
| 11 | **CON-650** | Bug | Queued | VERIFIED-LIVE - scripts/install.sh has 0 sha256/digest references and 2 raw.githubusercontent.com references | scripts/install.sh pins the downloaded setup.sh to a sha256 digest and refuses a mismatch, proven by a mismatch probe that exits non-zero. |
| 12 | **CON-668** | Task | Queued | PARTIAL-EVIDENCE - config/full_suite_known_failures.tsv has 24 rows; the 15-test-type PARTIAL classification was not re-derived in this pass | The §11.4.27 coverage ledger classifies all 15 test types as full (not PARTIAL) for this repo, or each remaining PARTIAL carries a tracked item and a recorded §11.4.3 reason; full-automation's 3 pre-existing failures are named with items. |
| 13 | **CON-589** | Bug | Queued | VERIFIED-LIVE - gitleaks_run_scan.sh:66 guards with '[ -n GITLEAKS_CONFIG ] && [ -f GITLEAKS_CONFIG ]' so a MISSING config file silently drops CFG_ARGS (no error), and the attr self-check at :131 never consults it | gitleaks_run_scan.sh refuses (non-zero, named) when GITLEAKS_CONFIG names a missing file, glrs_attr_selfcheck consults the config, and a negative-control run with a missing config exits non-zero instead of silently scanning with defaults. |
| 14 | **CON-646** | Task | Queued | VERIFIED-REFINED - the correlation-id instrument SHIPPED (scripts/gates/cm_correlation_id_threaded_across_boundaries.sh) and its control needles PASS, but it SKIPs here: no config/observability_signals.tsv inventory is declared,  | config/observability_signals.tsv is declared for this repo and cm_correlation_id_threaded_across_boundaries.sh reports PASS (not SKIP) for the declared hops, with the crash-free release gate also present. |
| 15 | **CON-648** | Task | Queued | STALE-CONFIRMED - all three named records EXIST (docs/security/SLSA_LEVEL.md, docs/services/CAPABILITY_MATRIX.md, docs/PRODUCTION_READINESS.md) and three gates PASS reading them: cm_cutting-edge-posture-always-on PASS (21 compon | Item closed as STALE: the three named records are present and three gates PASS on them; the only residual (no declared observability inventory) is already tracked by CON-646 under its own gate. |
| 16 | **CON-595** | Bug | Queued | VERIFIED-LIVE - tag_and_release.sh:306 still aborts 'remotes X and Y push to the same repository ... list one remote per distinct repository in --remotes' - the abort the item describes is present verbatim | tag_and_release.sh completes a real tag on this fleet where two remotes push to one repository (either the dedup path handles it or an explicit per-leg flag is documented), proven by the dry-run transcript and the tag run. |
| 17 | **CON-531** | Bug | Queued | VERIFIED-STRUCTURAL - render_release_entry.py:158 prefix-matches a verdict word with only a \w- boundary guard, so 'PASS-FULL<TAB>WITH-KNOWN' satisfies the 'PASS-FULL' compare | render_release_entry.py refuses or exactly matches the verdict word, proven by a fixture where 'PASS-FULL<TAB>WITH-KNOWN' must NOT render as bare PASS-FULL. |
| 18 | **CON-532** | Bug | Queued | VERIFIED-STRUCTURAL - render_release_entry.py placeholder machinery at :7 and :17; one-word lower-case angle tokens are not rejected by that check | render_release_entry.py exits non-zero on a one-word lower-case angle placeholder (`<sha>`, `<todo>`, `<date>`), proven by a fixture per token. |
| 19 | **CON-645** | Task | Queued | VERIFIED-REFINED - the hook EXISTS and CM-REQUEST-CAPTURE-HOOK-WIRED PASSES on this host, but .claude/settings.json is untracked and ignored by .gitignore:63, so a fresh clone has none - the defect is NOT-DELIVERED, not no-writer | Either .claude/settings.json (or an equivalent tracked wiring) is committed so a fresh clone has the UserPromptSubmit capture hook, or the mechanism is relocated into a tracked path; and cm_request_capture_hook_wired.sh FAILs on a fresh clone that lacks it. |
| 20 | **CON-644** | Task | Queued | STALE-CONFIRMED - 29 submodules declared in .gitmodules, 29 initialised, 0 missing (item claims 0 of 27) | Item closed as STALE: recorded as Obsolete/Fixed with this inventory's measurement (29 declared, 29 initialised) cited, plus a separate item for the capability-reporting gap if it is still wanted. |
| 21 | **CON-640** | Task | Queued | STALE-CONFIRMED - guide premise false: 753 of 2127 tracked .sh lack a docs/scripts guide (not 1283); residual revision-header claim real: 371 of the first 400 tracked docs/**/*.md lack a **Revision:** header | Item re-scoped to the real numbers (753 of 2127 .sh lack a guide; 371 of 400 sampled docs lack a **Revision:** header), accepted by the operator, then closed only when the re-scoped gap is zero or has per-file items. |
| 22 | **CON-046** | Bug | Queued | CLOSEABLE-CONFIRMED - git cat-file 84084a2=commit ('restore containers pin to 5ea870a'); submodules/containers=ec32935 contains 5ea870a | Closed as CLOSEABLE: pin verified restored and advanced (containers ec32935 contains 5ea870a), moved to Fixed.md with the git evidence cited. |
| 23 | **CON-443** | Task | In progress | CLOSEABLE-CONFIRMED - scripts/release/pr_landing_check.sh present; landing_drift_checks.sh names it (1 hit); docs/qa/pr_path_drift_2026_11_16/ present | Closed as CLOSEABLE: pr_landing_check.sh exists and is named by landing_drift_checks.sh, moved to Fixed.md with the docs/qa/pr_path_drift_2026_11_16/ evidence cited. |
| 24 | **CON-496** | Task | In progress | CLOSEABLE-CONFIRMED - config/delivery.conf: mode=pr pr_reviewers=milos85vasic landing_form=merge-commit merger=author-agent | Closed as CLOSEABLE: config/delivery.conf declares mode=pr with reviewers, landing_form and merger; moved to Fixed.md citing the three config lines. |
| 25 | **CON-638** | Feature | Queued | CLOSEABLE-CONFIRMED - scripts/deepwiki/ 7 files; post_update_hook.sh 15 deepwiki references; README.md:3 carries the badge | Closed as CLOSEABLE: deepwiki mechanism, post-update wiring and README badge all verified present; moved to Fixed.md. |
| 26 | **CON-647** | Task | Queued | CLOSEABLE-CONFIRMED - cm_production_readiness_gauge.sh -> VERDICT: PASS, gauge agrees with the composite red of the top-of-README badge row | Closed as CLOSEABLE: cm_production_readiness_gauge.sh PASSes and a composite gauge satisfies §11.4.259; moved to Fixed.md citing the VERDICT line. |
| 27 | **CON-651** | Bug | Queued | CLOSEABLE-CONFIRMED - docs/Issues_Summary.md and docs/Fixed_Summary.md both carry **Revision:** 1; export.go reconcileRevisionHeader referenced twice | Closed as CLOSEABLE: both generated summaries carry **Revision:** and export.go writes it; moved to Fixed.md. |
| 28 | **CON-652** | Bug | Queued | CLOSEABLE-CONFIRMED - run_full_suite.py:3170 carries the 'ONE argv entry (CON-652)' fix comment; 1 submodule-foreach argv site remains | Closed as CLOSEABLE: run_full_suite.py:3170 carries the single-argv fix; moved to Fixed.md. |
| 29 | **CON-523** | Task | Queued | DUPLICATE-CONFIRMED - canonical CON-446 exists in the DB (1 row, Issues); same defect (drift check reads the candidate/vehicle tree) | Closed as DUPLICATE of CON-446 (link recorded), with the duplicate-of link persisted so §11.4.214 keeps the reopen counter on the canonical id. |
| 30 | **CON-553** | Task | Queued | DUPLICATE-CONFIRMED - canonical CON-413 exists in the DB (1 row, Issues); same defect (U3 fg_scrub substring compare) | Closed as DUPLICATE of CON-413 (link recorded), with the duplicate-of link persisted. |
| 31 | **CON-663** | Feature | Queued | VERIFIED-EXACT - forge.sh:92: --asset -> 'not implemented yet (release assets are a later phase)' | forge.sh --asset no longer exits 'not implemented': a release-asset upload (or a documented refusal with a tracked phase item) is proven by a dry-run transcript and a test. |
| 32 | **CON-664** | Feature | Queued | VERIFIED-EXACT - constitution_cmd.sh:275: update -> die 'extensions update is not implemented' | constitution_cmd.sh 'extensions update' performs an in-place version change, proven by a test that updates an extension and reads back the new version. |
| 33 | **CON-660** | Task | Queued | VERIFIED-EXACT - flake_ledger.py:155-160: 'cross-tool integration ... -- not implemented here' | The FLAKY verdict maps onto the fast-lane/release seam in at least one consuming tool, proven by a test that drives a FLAKY verdict through that seam. |
| 34 | **CON-661** | Task | Queued | VERIFIED-EXACT - cycle_report.py:147: 'NOT implemented: BULK_WRITE' | A BULK_WRITE bulk-import row is reported through a dedicated flag rather than excluded/exclusion_reason, proven by a fixture. |
| 35 | **CON-662** | Task | Queued | VERIFIED-EXACT - anchor_citations.py:137: 'Open question (R3-05 ... not implemented)' with ATM-514 0 citations / 73 anchors dropped recorded in-source | The R3-05 joint-owner attribution question has a recorded §11.4.66 operator decision, and either the chosen attribution is implemented with a fixture or the loss stays sized in commit_stats with the decision cited. |
| 36 | **CON-649** | Task | Queued | VERIFIED-LIVE - docs/security/SLSA_LEVEL.md:156 records CON-649 itself in the unpinned-toolchain row (go/node/pandoc/weasyprint/jq/sqlite3/flock unpinned per run) | A tracked toolchain-pin manifest records the exact versions used per release run, and a gate FAILs when a rendered artefact's run used an unrecorded version. |
| 37 | **CON-132** | Bug | Queued | PARTIAL - codegraph immutable=1 reader FIXED (scripts/codegraph/tests/test_mcp_readonly.sh:28); 4 non-test immutable=1 readers remain: workable-items/restore_created_at.go:138, full_suite/run_full_suite.py:4622, lumen/lu | Every non-test SQLite reader opens with mode=ro without immutable=1 (or reads the WAL), proven by a fixture that writes a row and asserts the reader sees it. |
| 38 | **CON-328** | Bug | Queued | RE-ANCHOR-OWED - cited lines jev-gate.sh:353,454,466 now hold unrelated code (tokenizer / _build_req); no case-normalisation of JEV_BASE_URL exists (only the pin hash is lowercased at :279), so the class looks real but the item | jev-gate.sh treats a case-variant scheme as the same scheme for the key-pin decision, proven by a fixture where HTTPS:// must require the pin exactly as https:// does, with the item re-anchored to current line numbers. |

## 6. Findings that are NOT yet workable items

Recorded here so Phase 2 can decide whether to file them (no item was minted in this phase; the DB was not written):

1. **`cm_request_capture_hook_wired.sh` has a delivery blind spot.** The gate PASSes on this host, but the `.claude/settings.json` it reads is untracked and ignored by `.gitignore:63`, so a fresh clone has no hook and the gate would still be the only check. A gate that reads a host-local, gitignored file cannot prove the mechanism is DELIVERED. This is the exact §11.4.201 false-PASS shape and it is the reason CON-645 must not be closed as STALE.
2. **Line-number rot makes several items un-actionable.** CON-328 and CON-329 cite `jev-gate.sh:353,454,466` and `jev_mcp.py:452`; those lines now hold a tokenizer, `_build_req` and an SSL docstring, and `MAX_ATTEMPTS` no longer exists under that name in either file. A fixer following the citation lands in unrelated code. Items should cite a symbol or a grep, not a bare line number.
3. **The whole 546-row backlog carries zero closure criteria.** This is the single largest structural defect in the inventory: without a closure criterion every closure is a judgement call, which is what §11.4.146(D3) status custody exists to prevent. This document supplies the ranked 40 plus 17 more verified items (57 of 546 carry a closure criterion); the remaining 489 are unaddressed.
4. **CON-645 and CON-644 show the prior triage can be wrong in both directions.** CON-644 was already known stale (29/29, not 0/27) and is confirmed again. CON-645 was graded RELEASE-BLOCKING by the v76 triage on the strength of an in-tree grep, which understates it: the wiring exists but is not delivered. A grep for presence and a read of the delivery path are different measurements.

## 7. Honest boundary

- Not every one of the 546 rows was executed. 489 rows are marked `NOT-RE-VERIFIED` and must be treated as unverified, not as accepted.
- A `VERIFIED-STRUCTURAL` verdict means the code at the cited site supports the claim; it is not a reproduction.
- Magnitudes in item titles are the most perishable part: three of the four release-blocking numbers re-measured here had moved (CON-654 221 -> 10, CON-653 171 -> 321, CON-669 29 dirty paths -> 1). Treat every number in a title as unverified until re-run.
- No strength of premise verification proves a FIX is correct; that stays §11.4.108 four-layer verification per item.

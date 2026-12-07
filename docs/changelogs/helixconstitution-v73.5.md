# Release log — helixconstitution-v73.5

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (19)](#features-19)
  - [Fixes (48)](#fixes-48)
  - [Documentation (31)](#documentation-31)
  - [Tests (19)](#tests-19)
  - [Chores and maintenance (23)](#chores-and-maintenance-23)
  - [Other changes (96)](#other-changes-96)
- [Full commit list (236 commits, newest first)](#full-commit-list-236-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.5` |
| Commit | `3f5eede42131518c037592c53b188a7c0ce1d9df` |
| Date | 2026-12-04T10:34:13+01:00 |
| Previous release | `helixconstitution-v73.4` |
| Commits in range | 236 |
| Footprint | 294 files changed, 33556 insertions(+), 1176 deletions(-) |

## Changes by type

### Features (19)

- **readme**: the Helix seal under the badges, with deterministic visual verification (`bc95f370c4`)
- **trackers**: §11.4.44 headers on Issues.md and Fixed.md — the doc-sync chain is now fully green (`4c46a50eee`)
- **readme**: §11.4.259 badge row is now machine-derived, and it exposed two false badges (`321a50b239`)
- **readme**: §11.4.57 doc-link section generated from each document's own revision header (`05e343356c`)
- **agent-label**: model segment becomes configurable, DEFAULT OFF == today's canon shape (CON-618) (`013895cddc`)
- **paths**: wire the D17 work-dir resolver into generate_summaries.sh (`58891063ed`)
- **docs**: implement the missing Issues_Summary/Fixed_Summary generators (§11.4.12/.53/.60) (`9b20384f4e`)
- **paths**: one resolved work-data root so large scratch never lands on / (D17) (`7e47ba6abe`)
- **update**: scripts/update.sh rebase-based recursive update of the constitution and all submodules (`d6233859e0`)
- **setup**: docs, mutation runner, README install section, suite registration for setup.sh bootstrap (`eb77427c79`)
- **setup**: make scripts/setup.sh the curl-installable bootstrap entry point; add scripts/install.sh forwarder and tests (`2bce01cb51`)
- **pi-constitution**: add Pi extension binding Constitution governance into Pi (`6e48cb7c0d`)
- **§11.4.151**: decimal-carry clause in the release-tag naming anchor + CM-RELEASE-TAG-CARRY gate with paired mutation test (`9aaa5182c3`)
- **issue_sync**: GitFlic adapter proven live (PUT /edit closes), declared cross-owner mirrors (`4b7fb3ff95`)
- **§11.4.300**: issues-sync pipeline facade, inbound intake (C7) as reviewable proposals, reconcile, and a valid Docs Chain context (`69cdd7ed20`)
- **§11.4.300**: issue text is a generated public summary; no DB description or body is mirrored (operator decision 2026-11-25) (`7f9e367160`)
- **§11.4.300**: C2 config template (default OFF), schema validator, visibility resolver, redaction gate, payload allowlist (`55f53f4ad9`)
- **constitution**: §11.4.300 workable items mirrored to the Issues of every declared upstream (default-OFF, DB truth, visibility by owning repo) (`af32f7fc75`)
- **constitution**: §11.4.299 merged is not delivered until fast-forward pushed to EVERY upstream and read back per upstream; constitution submodule always latest + nested current (`e2dd025ffe`)

### Fixes (48)

- **gates,suite**: pair CM-ESCAPE-RATCHET with a real mutation test, and stop the suite from failing on harness defects (`73db7ecc71`)
- **setup**: reject an empty --repo-url at parse, and probe with the same file-protocol override the add uses (`207f9c7775`)
- **runbook**: the tagger path was wrong, and its preflights shape the release commit (`9d5a39316a`)
- **gates**: close the two remaining uncovered env reads, and record my own escape from a verifier seam (`ddd8ffaf8f`)
- **readme**: delete my duplicate badge tool and RETRACT the 'false badges' claim (`9fd494baa6`)
- **manifest**: register three census files and resync the guide (1122 -> 1125 rows) (`ec6ff37dc8`)
- **sync_issues_docs**: stage 1 called the engine with a flag the engine does not have (`90747adeca`)
- **pi-constitution**: detection must not depend on a spawnable subprocess (`6d62aa1bbb`)
- **governance**: self-detect the canon instead of demanding a nested constitution submodule (`c862ed32af`)
- **jev**: calibration-state contract, shared row selection, bounded hook, honest live test, rank precedence (`1d8d6088d0`)
- **temp-hygiene**: subshell-safe registration, signal re-raise, three-part leak oracle, sweep guard (`3f70f795d4`)
- **setup**: hs_on_remote no longer relies on a redundant continue (mutant N9 killable); t56c unit test of hs_on_remote; mutant N9b (`e2d3f4e320`)
- **setup**: ls-remote of a tag carries -- before the URL (census t52); t07 fixture is the installer's real block shape (with its pointer) (`1508413abb`)
- **setup**: I4 codegraph --wait + honest outcome + no concurrent lumen; m2 signal cleanup in install.sh and carrier temp file; m4 failed add leaves nothing; n2 bare shell name is not a script file (`f7ddc5db48`)
- **setup**: C1 rollback must never delete a pre-existing repository; I1 identity gate after every content action; I2 inheritance looks inside the block; I3 stage only registered gitlinks; n1 remote-served tags only (`8f2b179918`)
- **setup**: review round 3 structural fixes (own-repo guard, content identity, structural inheritance, force-update guards, rollback, truthful output) (`17f2f9a0c2`)
- **setup**: no head|grep -q under pipefail (random SIGPIPE made the identity check fail) (`093f292561`)
- **update.sh**: round-6 structural fix — final interrupt check at each write, fail-closed captures, snapshot validation, signal sweep, F4/F5/F6/F8/F10 (`d885823088`)
- **update**: signal-safe publish step, HEAD re-checks, --git-dir reads of saved submodule dirs (review round 4) (`d1c8ce3899`)
- **update**: CAS before touching the work tree, no init over unpushed gitdir, dir2file and TMPDIR checks (`a25fb192e8`)
- **update**: verify-before-rewrite in a temporary worktree + process-group interrupt model (`853389669e`)
- **setup**: indexing warnings reach the summary verdict (run the indexers outside a subshell) (`1ce30431a6`)
- **setup**: verified explicit-target update, identity-based discovery, credential refusal, symlink and staging safety (S1-S13) (`8e6db106cb`)
- **update**: scope shellcheck SC2034 directive to TARGET_BRANCH (`b7cd8d7edb`)
- **update**: review round 1 (F0-F16): merge-commit safety, hook guard, detached HEAD, updateRefs, hook env, init policy, SIGINT immunity, freshest remote, ssh config, lock fd/grace, exact own-org match, pointer advice, portability, docs, mutants MA-MD (`f7ab8492ad`)
- **pi-constitution**: rename doctor tool to pi-constitution-doctor (valid tool name) (`273ee6248f`)
- **§11.4.151**: CM-RELEASE-TAG-CARRY ignores the prefix when checking dash-joined numeric runs (review F2); fixtures for digit-ending prefix and dotted-suffix no-carry (`b930b2f0aa`)
- **§11.4.300**: PR review round 6: lone-surrogate tracker text and unexpected per-leg errors are exit 2 not a crash; stage/run OSError is 2; tmp proposal never leaked (`9e6f8fe271`)
- **§11.4.300**: PR review round 5: a tracker error reading comments is exit 2 with a named reason, not a crash; conflict capture still written (`b427b4ca76`)
- **§11.4.300**: PR review round 4: stage refuses abbreviated --write/--apply, reviewer-annotated proposal stays captured, unreported assignees is undetermined not dropped, no-hardlink fallback (`57e9eca957`)
- **§11.4.300**: PR review round 3: tracker-edit guard moved into cli.run (hook path guarded), complete-or-absent proposals, resume after interrupted apply, forged footer cannot hide intake, stages refuse --apply/--write (`7b1264dd0c`)
- **issue_sync**: GitVerse list query uses per_page, not Gitea limit/type (`9a87e232f5`)
- **issue_sync**: GitFlic not_planned capability stays unproven (reviewer note) (`59ede99a19`)
- **§11.4.300**: mutation test P1 needle follows the guard signature (`dd31cad95d`)
- **§11.4.300**: PR review round 2: guard always runs (abbreviated --apply), recorded rendering covers labels+state, per-leg UNDETERMINED refuses, lossy capture needs ack (`152d74bb22`)
- **§11.4.300**: PR review round 1: guard holds with --json and fails closed, DB-moved+human-edit is a conflict (rendered_sha), capture must carry the text hash, pull rc 2 on undetermined (`da135b9ad0`)
- **§11.4.300**: PR 41 review round 2: private fingerprints also over the joined words (runs stitched across short lines are caught) (`78673f9853`)
- **§11.4.300**: mutation V16 targets the per-line whole-title flag (its old needle no longer exists) (`06dd3de8f4`)
- **§11.4.300**: PR 41 review round 1: whole-title allowance is per body line; zero-width characters are word breaks in the corpus match (`2760557aba`)
- **§11.4.300**: review round 1 on PR 40: regenerate progressive manifest (source_sha256) and fold the recommended items (`8e0accc4c3`)
- **§11.4.300**: independent-review fixes for the issue-sync engine and the §11.4.296 carve-out (two reviewers NO-GO) (`ba02756716`)
- **§11.4.300**: README rows + badge row, deferral OWED-GATE-188 for the verifier (review findings) (`c14df17779`)
- **§11.4.299**: M27a now discriminates (main ahead of pinned HEAD: old order reports false BEHIND rc 1) (`002f54b3ef`)
- **§11.4.299**: parity verifier expects the checked-out HEAD, not a stale local main; mutation test drops every force push (recreate-bare helper) and gains M27 with a seeded reverted-order mutant (`17db5ed3ee`)
- **§11.4.299**: review round 4: exemptions match ONE normalised mirror URL, never a substring; runtime no-force check catches clustered short flags (-qf) with a seeded mutant; cases for BLOCKED refusal text, 1-outranks-2, exact ref match; push helper no prompts; --timeout validated; mutant file kept under the temp dir (`a83b979222`)
- **§11.4.299**: review round 3 blockers: runtime no-force proof via git shim plus seeded variable-held + mutant; --fleet from a nested root keys exemptions like --repo; zero checked upstreams is exit 2 and short exemption substrings are refused; full-suite manifest and guide census; usage errors instead of hangs; BLOCKED carries refusal text; README counts (`36f196ec46`)
- **§11.4.299**: review round 2 blockers: exemption key from the OUTERMOST superproject (nested submodules); refuse option-like upstream URLs before any git call (--upload-pack injection) (`c5a70b98c8`)
- **§11.4.299**: review round 1 blockers: no-force guard self-checked against seeded mutants plus a real BLOCKED case; credential redaction in push_all output; exemption key identical in --repo and --fleet; a bad exemption no longer hides a real BEHIND (1 outranks 2) (`2af77941f5`)

### Documentation (31)

- **qa**: first independent reviews under D28 — GO for update.sh and setup.sh (substrate: deepseek) (`97e7edadd3`)
- **jev**: D28 addendum — measured provider availability, and the two provider defects it exposed (`9f00c64244`)
- **jev**: D28 — operator authorises provider-agnostic independent reviews (D20 stands) (`1c2869a5a5`)
- **qa**: amend the readiness checklist with the current verdicts — four of five FAILs are now PASS (`b29d8a0a3a`)
- **work-log**: third overnight entry — doc chain closed end to end, census and ledger green (`9fb1a3d50a`)
- **readme**: Documentation Map — every document reachable from the entry point (§11.4.212) (`a889a7ae95`)
- **continuation**: rev 9 — release is code-complete, blocked on three operator acts (`b34cab58f9`)
- **master-todo**: overnight cycle state — queue shape, closures, operator-only release steps (`a6d182488c`)
- **qa**: release runbook for helixconstitution-v73.5 — the three operator-only steps (`51236ecf81`)
- **work-log**: overnight cycle second entry — 14 landings, 7 closures, my reset incident (`3a2dec3983`)
- **jev**: D27 — D17 covers large scratch, not sqlite-backed tooling, with the 16x measurement (`3c259eeba3`)
- **label**: document the model-segment switch in both guides (§11.4.18 doc sync, CON-633) (`b3b8253362`)
- **changelog**: regenerate the v73.5 entry that my own `git reset --hard` destroyed (`fd2f7b8fb5`)
- **release**: v73.5 changelog, readiness checklist, and the first real discovery-channel ledger (`ab2eca4275`)
- **jev**: overnight work log + D22/D23/D24 decisions (`1ae4c78922`)
- **jev**: correct and complete the 'lumen exited with status 1' root cause (two producers, EOF->exit-1 mechanism) (`af9bdc401b`)
- **gates**: register the two orphan canon gates + resolve the requests-doc UNCONFIRMED rows (`68ae234af6`)
- **continuation**: rev 8 — toolkit pin, base gates, 12 closures, D17 wired, agent roster and operator asks (`cfd4888969`)
- **work-log**: overnight autonomous mode entry — landed table, backlog state, open defects, agent roster (`adfc2672fc`)
- **jev**: root-cause the 'lumen exited with status 1' warning as an ory/lumen vs jnsahaj/lumen name collision (`d5c1bf0129`)
- **master-todo**: record the PR-only delivery directive, branch states and the gh token blocker (`dad8cdbb8f`)
- **continuation**: rev 7 addendum — verification wave results and the placeholder workaround (`a29e785206`)
- **continuation**: rev 6 — landed state, upstream parity, restart note, review-owed list (`b77518e20b`)
- **cycle**: record the 2026-12-03 worker cycle, review verdicts and the storage/quota facts (`756776927c`)
- **requests**: consumer Constitution change requests backlog, items CON-600 to CON-628 (`3970104cf3`)
- **update**: guide and README match the code (R2-5, U-01c fix round 3) (`c9cc5d5f74`)
- **setup**: guide states the round-4 rules (never add over a path, identity gate, structural inheritance, gitlink staging, --wait, hook-installer home writes) (`4f093a43f2`)
- **setup**: exit table, update semantics, interface, sentinel, troubleshooting, mirrors (`cc17f36acc`)
- **changelog**: replace account name with a role term (§11.4.297) (`b9d61c9fc5`)
- **pi-constitution**: add exhaustive plugin documentation + catalog/guide cross-links (`b3df691b7d`)
- proven.tsv header no longer says empty; label proof scope noted (`a0b59c490d`)

### Tests (19)

- **fastcycle**: cover the two uncovered helper sites, so the sweep's precondition is met (`7f59542920`)
- **temp-hygiene**: round-4 precision — behavioural assertions and stub liveness by PID (`669614e910`)
- **setup**: pre-existing .gitmodules survives a rolled-back add (kills mutant F8b) (`c532318169`)
- **setup**: mutants for every round-4 fix; repaired round-3 mutants whose target text moved (`4bf84d57d8`)
- **setup**: t59 update swaps content, t60 failed add leaves nothing (`0864ccdae9`)
- **setup**: round 4 tests for C1 (pre-existing repo survives), I1 identity gate, I2 stale block, I3 orphan gitlink, I4 real detach contract, m2 signals, n1 local tag (`13440ddcb5`)
- **setup**: snapshot the real update.sh once; control that the HelixConstitution submodule is checked out (`a98a076ab4`)
- **update**: lock_fd also guards g's fd close through a read step (clean filter daemon) (`9b22fd804b`)
- **update**: round-4 RED scenarios for the publish step, moved submodules, dir-to-file, TMPDIR (`8c662d5cc1`)
- **update**: usage_text check no longer races SIGPIPE under pipefail (`f7538a7d49`)
- **update**: kill the 7 surviving mutants (dirty fast-forward, CAS after the HEAD check, init not cut by INT/HUP, rebase-check interrupt, ref-hook lock fd, org/repo pattern, refused run keeps the lock) (`87677f81df`)
- **update**: mutants for every new mechanism; guide revision 3 (`304f99eb3b`)
- **update**: RED scenarios for review round 2 (verify-before-rewrite, interrupt model, N3, N4, minors) (`1b931a21c6`)
- **setup**: kill mutants R6, O2, O8 (t36b, t25b, runner test lists) (`5beb4f7275`)
- **setup**: mutation runner inside the checkout, control must pass, M1-M7 R1 R3-R8 and O1-O8 (`6f8832ae9d`)
- **setup**: t23-t38, real update.sh fixture, exact-exit t22 and hermetic t22b (`8faea4976c`)
- **update**: review-round-1 scenarios (RED against the round-0 script) (`d4f6651bbb`)
- **pi-constitution**: add comprehensive test suite (11 types, 186 tests) (`54884006c7`)
- **§11.4.299**: review round 5: M26b really exercises 1-outranks-2 (killed mutant shown), -qf/-fq static mutants (`9d07ed04af`)

### Chores and maintenance (23)

- **tracker**: file CON-637 — the mcpro1 runner receipt anchor no longer exists upstream (`57265650e7`)
- **full-suite**: accept the excluded set as the rostered operator (unblocks the §11.4.40 retest) (`bedef1f83c`)
- **tracker**: fastcycle audit — seven items verified fixed, one left open honestly (`d0dc08855a`)
- **manifest**: give tests/update/reads_keys.sh a real exclusion reason (tool, not test) (`f53be86413`)
- **tracker**: verify and close CON-023 and CON-144 from the Ready-for-testing column (`628191e20d`)
- **full-suite**: register the cycle's new test files (1125 -> 1128 rows) and resync the guide (`b984b542b0`)
- **tracker**: close CON-633 (agent-label guides re-synced with the code) (`dc97fa1f95`)
- **tracker**: audit nine long-lived Bug items, close seven, hold two at PROVISIONAL-DONE (`4b3479e7a9`)
- **pin**: claude_toolkit -> 9a9b494 (skeleton-parity fail-closed coverage) (`ecb09a5095`)
- **full-suite**: census rows for main's newly landed test files + guide census block re-synced (generated, not hand-edited) (`69c16f5f82`)
- **tracker**: close 3 verified Bug items with full §11.4.294 records (`5cf2aa9706`)
- **tracker**: close 9 verified Task items with captured evidence (`713fc12e8d`)
- **full-suite**: add the one census row main was missing (tests/lib/test_helix_work_dir.sh) and sync the guide census block (`57ab6fb532`)
- **full-suite**: manifest census 1079 -> 1114 rows (35 added, 0 removed) + guide block resynced (`6dc28dc743`)
- **full-suite**: accept excluded-set change (tests/pi-constitution/lib.sh) (`8b1f69cdf6`)
- **setup**: mark tests/install/test_setup_script.sh executable (`7a0d40e54d`)
- **full-suite**: regenerate manifest census rows + runner-guide census block (`45ca1973b5`)
- **gitignore**: ignore root db.sqlite and rt.db local runtime artifacts (`5d8b50bb8c`)
- **submodules**: fast-forward design-toolkit to upstream main (e5fee6c) (`5b4600cec8`)
- sync guide census (`6e918f2b7b`)
- tests_support as entry (`45e9f09092`)
- manifest row tests_support (`7b79aa4054`)
- **§11.4.299**: fast-forward 6 nested submodule gitlinks to upstream main (containers, design-toolkit, open_design, verification, verify, video-quality-mcp) + helix-deps refs (`5390c88ab3`)

### Other changes (96)

- release: helixconstitution-v73.5 — PROVISIONAL pre-release, with its status stated in the changelog (`3f5eede421`)
- Merge branch 'pi-agent-ea33ee94-6db5-46b' (`d9d58e8c01`)
- pi-agent: Audit fastcycle open bugs (`109004d5e0`)
- Merge branch 'pi-agent-6f2fbdb7-f355-469' (`3aa72e7fd2`)
- pi-agent: Fix env-read census and ledger row (`e324a532a3`)
- Merge branch 'docs/agent-label-guides-sync' (`2a79f0be3c`)
- Merge branch 'chore/bug-audit-closures' (`6ba254e6dc`)
- Merge branch 'docs/changelog-v735-regenerated' (`5d31d82ddb`)
- Merge branch 'docs/release-material-and-discovery-ledger' (`ba1fc53bc4`)
- Merge commit '7f595429205532007ec99073acb232c226e387c2' (`3b27743612`)
- Merge branch 'pi-agent-e653cb08-4815-4bc' (`3f23df86ff`)
- pi-agent: Close setup.sh residuals (`f0ea0c581f`)
- Merge branch 'pi-agent-505bd13d-6e6f-4fb' (`276b71376e`)
- Merge branch 'pi-agent-485087bd-fcef-4f3' (`7ed4d70855`)
- Merge branch 'pi-agent-3a1acb7a-d93e-4a9' (`b9c3d34341`)
- Merge branch 'pi-agent-752ccfe4-4c38-4c1' (`5f5f4c5485`)
- pi-agent: Implement zero-findings sweep (`8681927b71`)
- pi-agent: Build doc_revision_bump.sh (`97d19d5ad2`)
- pi-agent: Fix engine/data bugs (`4f2bec7b5f`)
- pi-agent: Test and document badge generator (`634069bbdd`)
- Merge branch 'fix/retract-duplicate-badge-tool' (`fa638396c7`)
- Merge branch 'pi-agent-b8d3ebd6-72d7-408' (`22fd0ef081`)
- Merge branch 'feat/readme-badges-generated' (`601775b122`)
- pi-agent: Close update.sh residuals (`b229eaa51a`)
- Merge branch 'fix/manifest-rows-1125' (`369d8f129b`)
- Merge branch 'feat/readme-doc-links' (`f281d0f347`)
- Merge branch 'feat/agent-label-switch-default-off' (`0bde982aa4`)
- evidence+closure: update.sh (CON-612/613) and setup.sh (CON-614) verified and closed (`fd02b263a2`)
- merge(feat/setup-sh): curl-installable scripts/setup.sh bootstrap + install.sh forwarder (CON-614) (`7503b594e9`)
- merge main (f0fcc609) into feat/setup-sh before landing (`f720680db7`)
- merge(update): scripts/update.sh — recursive rebase-based constitution update, data-safe (CON-612, CON-613) (`f0fcc6093b`)
- merge(main): main@ecb09a5 into feat/update-sh before landing (U-01c) (`cde8ebb017`)
- merge(task/con627-628): orphan gate deferrals + requests-doc resolution (`3cbb1bed9a`)
- merge(task/wire-d17): D17 resolver wired into a real consumer (`d610a578d9`)
- merge(fix/base-gates): land the two base gates (CON-624 manifest, CON-086 account-name-free) with round-1/2 review and the pi_ran timeout-vs-crash fix (`dc04a773ff`)
- merge(task/toolkit-pin-j09b): re-pin claude_toolkit to J-09b (0f2101c) (CON-601, CON-608) (`5413215229`)
- pin(claude_toolkit): J-09b resolver parity + MCP skeleton parity (CON-601, CON-608) (`175e209282`)
- merge(main): integrate a06ba5f9 (`4ee72f46c3`)
- merge(task/summary-generators): the missing summary generators (`a06ba5f9d3`)
- merge(task/close-bugs-3): close 3 verified Bug items with §11.4.294 records (`d31580634e`)
- merge(task/close-9-verified): close 9 evidence-verified items (`e85aaee1b7`)
- merge main into feat/setup-sh: bring the branch up to github_helixdevelopment/main (c02b6b87) before landing (`7442a488aa`)
- merge(main): integrate c02b6b87 into fix/base-gates; manifest+guide census conflicts resolved by UNION (theirs' new rows kept: tests/lib/test_tmp_no_leak.sh, tests/lib/test_tmp_sweep_guard.sh, tests/pi-constitution/test_lib_pi_ran.sh; no side dropped) (`8294c7f8fe`)
- merge(task/work-dir-config): resolved work-data root (D17) (`c02b6b874c`)
- merge(task/lumen-name-collision): document the ory/lumen vs jnsahaj/lumen name collision (`e2479aaaec`)
- Merge remote-tracking branch 'upstream/main' into task/tmpleak-r4 (`101ea69022`)
- Merge pull request #51 from HelixDevelopment/task/CON-600-constitution-requests-backlog (`66c2010352`)
- tests(update): round-3 scenarios + paired mutants for R2-1..R2-4, R2-6..R2-8 (U-01c) (`228d69f6ac`)
- update.sh: assume-unchanged edits refused, unreadable walk reads FAILED, git-path read FAILED, dry-run merge-tree objects, restore field checks (U-01c fix round 3: R2-1..R2-4, R2-7, R2-8) (`cec8f598a9`)
- tests: failsweep_T/I strengthened (snapshot branch; moved submodule with unpushed old checkout) (U-01c) (`8fc21515ca`)
- update.sh: collision check reads the result before the dry-run objects are removed; test premises fixed (U-01c) (`f16ed506c8`)
- update.sh: failed deciding git reads fail closed (U-01c, review round 1 fixes) (`0ca146e541`)
- merge(pi-constitution): merge task/pi-constitution-test-suite — comprehensive test suite (11 types, 186 tests) (`2c0b3ad16a`)
- Merge branch 'docs/pi-constitution-exhaustive-docs': docs(pi-constitution) add exhaustive plugin documentation + catalog/guide cross-links (`6993044e3e`)
- Merge branch 'task/pi-constitution-doctor-name-fix': fix(pi-constitution) rename doctor tool to valid name (`ecfb63395d`)
- Merge branch 'task/pi-constitution-plugin': feat(pi-constitution) add Pi extension binding Constitution governance into Pi (`b865053020`)
- Merge pull request #47 from HelixDevelopment/task/RELEASE-VERSION-CARRY-2026-11-25 (`eaf1069926`)
- Merge pull request #46 from HelixDevelopment/task/ISSUE-SYNC-C9-pipeline-facade (`0d9e638f69`)
- Merge github_helixdevelopment/main (GitFlic/GitVerse/mirrors) into task/ISSUE-SYNC-C9-pipeline-facade; thread declared_mirror through reconcile, pull and the apply guard (`9e479633cc`)
- Merge pull request #45 from HelixDevelopment/pr/gitverse-list-params-2026-11-25 (`71c5e17870`)
- Merge pull request #44 from HelixDevelopment/pr/issue-sync-gitflic-edit-mirrors-2026-11-25 (`0b20bea60e`)
- Merge remote-tracking branch 'github_helixdevelopment/main' into task/ISSUE-SYNC-C9-pipeline-facade (`f2e39782d5`)
- Merge pull request #43 from HelixDevelopment/task/ISSUE-SYNC-LIVE-PROOF-2026-11-25 (`ee9bdd8144`)
- feat(§11.4.300(G)): recorded live create/update/close/reopen read-back proves gitlab.com, codeberg.org, git.m3w.org; github/gitverse/gitflic stay UNCONFIRMED with evidence (`13be7d0fc5`)
- Merge pull request #41 from HelixDevelopment/task/ISSUE-SYNC-C8-generated-summary (`f92868dd70`)
- Merge pull request #42 from HelixDevelopment/chore/gitignore-db-artifacts (`378bae91f2`)
- Merge pull request #40 from HelixDevelopment/task/ISSUE-SYNC-C7-review-fixes (`ac8f809b80`)
- Merge pull request #39 from HelixDevelopment/task/ISSUE-SYNC-C6-hooks-docschain (`3b491d63e2`)
- feat(§11.4.300) C6: status routes by owning repo; pre-commit passes owner repo (`a7749a0c6c`)
- Merge remote-tracking branch 'origin/main' into task/ISSUE-SYNC-C6-hooks-docschain (`5794dc6ed4`)
- Merge pull request #38 from HelixDevelopment/task/ISSUE-SYNC-C4-engine (`fc62335069`)
- fix(§11.4.300) C4: sub_projects errors never fail open; only a parent prefix with no url routes to the DB repo; malformed repo args and read-only DB are rc 2 (re-review) (`fbf431cbb6`)
- fix(§11.4.300) C4: route each item to its owning repo (private prefixes never reach a public tracker), unlistable leg is UNCONFIRMED, DB errors are rc 2 with escaped URI (review) (`dc8ff8791b`)
- feat(§11.4.300) C6+C8: hooks (pre-commit offline, post-merge background), Docs Chain context template, offline status, manual/guide/FAQ (`3beb29c0f3`)
- feat(§11.4.300) C4+C5: sync engine, CLI, verifier (0/1/2) with --prove-failure mutations, gates (`13a1b0944f`)
- Merge pull request #37 from HelixDevelopment/task/ISSUE-SYNC-C3-adapters (`83867e0d74`)
- fix(§11.4.300) C3: refuse redirects (token stays on its origin), https only, no blind POST retry, Retry-After HTTP-date (review) (`51c48dab36`)
- Merge remote-tracking branch 'origin/main' into task/ISSUE-SYNC-C3-adapters (`88e3885cff`)
- Merge pull request #36 from HelixDevelopment/task/ISSUE-SYNC-C2-config-visibility-redaction (`851059c36e`)
- fix(§11.4.300) C2: JSON-quoted secret assignments, sk-/npm/ASIA shapes (re-review) (`a791cb26e6`)
- chore(§11.4.300) C3: manifest row + census for test_adapters (`f58cbe0153`)
- feat(§11.4.300) C3: host adapters (GitHub, GitLab, Gitea/Codeberg/m3w, GitVerse, GitFlic), credentials by NAME, registry, read-only live probe + evidence (`7407aff172`)
- fix(§11.4.300) C2: fail-closed config, more secret shapes, manifest rows + guide census (review findings) (`1ab815f01f`)
- Merge pull request #35 from HelixDevelopment/task/ISSUE-SYNC-C1-anchor (`32cf8edbc0`)
- Merge pull request #34 from HelixDevelopment/task/NESTED-SUBMODULE-PINS-2026-11-24 (`f9eb835e03`)
- Merge pull request #33 from HelixDevelopment/task/UPSTREAM-PARITY-headfix (`7ac2926fa7`)
- Merge pull request #32 from HelixDevelopment/task/HRD-084-pin-bumps-submodule-recursive (`74c415d3d6`)
- Merge main (cff7e92b) into task/HRD-084-pin-bumps-submodule-recursive (`b9b8d0923e`)
- Merge pull request #31 from HelixDevelopment/task/UPSTREAM-PARITY-2026-11-24 (`cff7e92b59`)
- Constitution: bump claude_toolkit to 7e88cde and nested containers to d71b620 (`c12493a4cb`)
- Merge main (7bd8f373) into task/UPSTREAM-PARITY-2026-11-24: OWED-GATE-186 stays with the landing-parity note, this change's gate becomes OWED-GATE-187; generated artefacts regenerated (`c3a6803287`)
- Constitution: landing-parity note review fixes (containment, declared set, retry bound) and regenerated artefacts (`7bd8f37352`)
- Constitution: landing on main is complete only at read-back parity on every upstream (`1fe6383ef2`)
- Merge branch 'main' of ssh://codeberg.org/HelixDevelopment/constitution (`6d93ccd19e`)
- Auto-commit 1795194598098 (`de6135455a`)
- Auto-commit 1795119858334 (`1f9700eb11`)

## Full commit list (236 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `3f5eede421` | 2026-12-04 | release: helixconstitution-v73.5 — PROVISIONAL pre-release, with its status stated in the changelog |
| `57265650e7` | 2026-12-04 | chore(tracker): file CON-637 — the mcpro1 runner receipt anchor no longer exists upstream |
| `73db7ecc71` | 2026-12-04 | fix(gates,suite): pair CM-ESCAPE-RATCHET with a real mutation test, and stop the suite from failing on harness defects |
| `97e7edadd3` | 2026-12-04 | docs(qa): first independent reviews under D28 — GO for update.sh and setup.sh (substrate: deepseek) |
| `bc95f370c4` | 2026-12-04 | feat(readme): the Helix seal under the badges, with deterministic visual verification |
| `207f9c7775` | 2026-12-04 | fix(setup): reject an empty --repo-url at parse, and probe with the same file-protocol override the add uses |
| `9d5a39316a` | 2026-12-04 | fix(runbook): the tagger path was wrong, and its preflights shape the release commit |
| `9f00c64244` | 2026-12-04 | docs(jev): D28 addendum — measured provider availability, and the two provider defects it exposed |
| `1c2869a5a5` | 2026-12-03 | docs(jev): D28 — operator authorises provider-agnostic independent reviews (D20 stands) |
| `bedef1f83c` | 2026-12-03 | chore(full-suite): accept the excluded set as the rostered operator (unblocks the §11.4.40 retest) |
| `d0dc08855a` | 2026-12-03 | chore(tracker): fastcycle audit — seven items verified fixed, one left open honestly |
| `d9d58e8c01` | 2026-12-03 | Merge branch 'pi-agent-ea33ee94-6db5-46b' |
| `f53be86413` | 2026-12-03 | chore(manifest): give tests/update/reads_keys.sh a real exclusion reason (tool, not test) |
| `109004d5e0` | 2026-12-03 | pi-agent: Audit fastcycle open bugs |
| `b29d8a0a3a` | 2026-12-03 | docs(qa): amend the readiness checklist with the current verdicts — four of five FAILs are now PASS |
| `628191e20d` | 2026-12-03 | chore(tracker): verify and close CON-023 and CON-144 from the Ready-for-testing column |
| `9fb1a3d50a` | 2026-12-03 | docs(work-log): third overnight entry — doc chain closed end to end, census and ledger green |
| `ddd8ffaf8f` | 2026-12-03 | fix(gates): close the two remaining uncovered env reads, and record my own escape from a verifier seam |
| `3aa72e7fd2` | 2026-12-03 | Merge branch 'pi-agent-6f2fbdb7-f355-469' |
| `a889a7ae95` | 2026-12-03 | docs(readme): Documentation Map — every document reachable from the entry point (§11.4.212) |
| `e324a532a3` | 2026-12-03 | pi-agent: Fix env-read census and ledger row |
| `b984b542b0` | 2026-12-03 | chore(full-suite): register the cycle's new test files (1125 -> 1128 rows) and resync the guide |
| `b34cab58f9` | 2026-12-03 | docs(continuation): rev 9 — release is code-complete, blocked on three operator acts |
| `4c46a50eee` | 2026-12-03 | feat(trackers): §11.4.44 headers on Issues.md and Fixed.md — the doc-sync chain is now fully green |
| `a6d182488c` | 2026-12-03 | docs(master-todo): overnight cycle state — queue shape, closures, operator-only release steps |
| `51236ecf81` | 2026-12-03 | docs(qa): release runbook for helixconstitution-v73.5 — the three operator-only steps |
| `3a2dec3983` | 2026-12-03 | docs(work-log): overnight cycle second entry — 14 landings, 7 closures, my reset incident |
| `3c259eeba3` | 2026-12-03 | docs(jev): D27 — D17 covers large scratch, not sqlite-backed tooling, with the 16x measurement |
| `dc97fa1f95` | 2026-12-03 | chore(tracker): close CON-633 (agent-label guides re-synced with the code) |
| `2a79f0be3c` | 2026-12-03 | Merge branch 'docs/agent-label-guides-sync' |
| `b3b8253362` | 2026-12-03 | docs(label): document the model-segment switch in both guides (§11.4.18 doc sync, CON-633) |
| `6ba254e6dc` | 2026-12-03 | Merge branch 'chore/bug-audit-closures' |
| `4b3479e7a9` | 2026-12-03 | chore(tracker): audit nine long-lived Bug items, close seven, hold two at PROVISIONAL-DONE |
| `5d31d82ddb` | 2026-12-03 | Merge branch 'docs/changelog-v735-regenerated' |
| `fd2f7b8fb5` | 2026-12-03 | docs(changelog): regenerate the v73.5 entry that my own `git reset --hard` destroyed |
| `ba1fc53bc4` | 2026-12-03 | Merge branch 'docs/release-material-and-discovery-ledger' |
| `ab2eca4275` | 2026-12-03 | docs(release): v73.5 changelog, readiness checklist, and the first real discovery-channel ledger |
| `3b27743612` | 2026-12-03 | Merge commit '7f595429205532007ec99073acb232c226e387c2' |
| `7f59542920` | 2026-12-03 | test(fastcycle): cover the two uncovered helper sites, so the sweep's precondition is met |
| `3f23df86ff` | 2026-12-03 | Merge branch 'pi-agent-e653cb08-4815-4bc' |
| `f0ea0c581f` | 2026-12-03 | pi-agent: Close setup.sh residuals |
| `276b71376e` | 2026-12-03 | Merge branch 'pi-agent-505bd13d-6e6f-4fb' |
| `7ed4d70855` | 2026-12-03 | Merge branch 'pi-agent-485087bd-fcef-4f3' |
| `b9c3d34341` | 2026-12-03 | Merge branch 'pi-agent-3a1acb7a-d93e-4a9' |
| `5f5f4c5485` | 2026-12-03 | Merge branch 'pi-agent-752ccfe4-4c38-4c1' |
| `8681927b71` | 2026-12-03 | pi-agent: Implement zero-findings sweep |
| `97d19d5ad2` | 2026-12-03 | pi-agent: Build doc_revision_bump.sh |
| `4f2bec7b5f` | 2026-12-03 | pi-agent: Fix engine/data bugs |
| `634069bbdd` | 2026-12-03 | pi-agent: Test and document badge generator |
| `fa638396c7` | 2026-12-03 | Merge branch 'fix/retract-duplicate-badge-tool' |
| `9fd494baa6` | 2026-12-03 | fix(readme): delete my duplicate badge tool and RETRACT the 'false badges' claim |
| `22fd0ef081` | 2026-12-03 | Merge branch 'pi-agent-b8d3ebd6-72d7-408' |
| `601775b122` | 2026-12-03 | Merge branch 'feat/readme-badges-generated' |
| `321a50b239` | 2026-12-03 | feat(readme): §11.4.259 badge row is now machine-derived, and it exposed two false badges |
| `b229eaa51a` | 2026-12-03 | pi-agent: Close update.sh residuals |
| `369d8f129b` | 2026-12-03 | Merge branch 'fix/manifest-rows-1125' |
| `ec6ff37dc8` | 2026-12-03 | fix(manifest): register three census files and resync the guide (1122 -> 1125 rows) |
| `f281d0f347` | 2026-12-03 | Merge branch 'feat/readme-doc-links' |
| `05e343356c` | 2026-12-03 | feat(readme): §11.4.57 doc-link section generated from each document's own revision header |
| `1ae4c78922` | 2026-12-03 | docs(jev): overnight work log + D22/D23/D24 decisions |
| `0bde982aa4` | 2026-12-03 | Merge branch 'feat/agent-label-switch-default-off' |
| `013895cddc` | 2026-12-03 | feat(agent-label): model segment becomes configurable, DEFAULT OFF == today's canon shape (CON-618) |
| `90747adeca` | 2026-12-03 | fix(sync_issues_docs): stage 1 called the engine with a flag the engine does not have |
| `fd02b263a2` | 2026-12-03 | evidence+closure: update.sh (CON-612/613) and setup.sh (CON-614) verified and closed |
| `af9bdc401b` | 2026-12-03 | docs(jev): correct and complete the 'lumen exited with status 1' root cause (two producers, EOF->exit-1 mechanism) |
| `7503b594e9` | 2026-12-03 | merge(feat/setup-sh): curl-installable scripts/setup.sh bootstrap + install.sh forwarder (CON-614) |
| `f720680db7` | 2026-12-03 | merge main (f0fcc609) into feat/setup-sh before landing |
| `f0fcc6093b` | 2026-12-03 | merge(update): scripts/update.sh — recursive rebase-based constitution update, data-safe (CON-612, CON-613) |
| `cde8ebb017` | 2026-12-03 | merge(main): main@ecb09a5 into feat/update-sh before landing (U-01c) |
| `ecb09a5095` | 2026-12-03 | chore(pin): claude_toolkit -> 9a9b494 (skeleton-parity fail-closed coverage) |
| `3cbb1bed9a` | 2026-12-03 | merge(task/con627-628): orphan gate deferrals + requests-doc resolution |
| `68ae234af6` | 2026-12-03 | docs(gates): register the two orphan canon gates + resolve the requests-doc UNCONFIRMED rows |
| `cfd4888969` | 2026-12-03 | docs(continuation): rev 8 — toolkit pin, base gates, 12 closures, D17 wired, agent roster and operator asks |
| `d610a578d9` | 2026-12-03 | merge(task/wire-d17): D17 resolver wired into a real consumer |
| `58891063ed` | 2026-12-03 | feat(paths): wire the D17 work-dir resolver into generate_summaries.sh |
| `dc04a773ff` | 2026-12-03 | merge(fix/base-gates): land the two base gates (CON-624 manifest, CON-086 account-name-free) with round-1/2 review and the pi_ran timeout-vs-crash fix |
| `69c16f5f82` | 2026-12-03 | chore(full-suite): census rows for main's newly landed test files + guide census block re-synced (generated, not hand-edited) |
| `adfc2672fc` | 2026-12-03 | docs(work-log): overnight autonomous mode entry — landed table, backlog state, open defects, agent roster |
| `5413215229` | 2026-12-03 | merge(task/toolkit-pin-j09b): re-pin claude_toolkit to J-09b (0f2101c) (CON-601, CON-608) |
| `175e209282` | 2026-12-03 | pin(claude_toolkit): J-09b resolver parity + MCP skeleton parity (CON-601, CON-608) |
| `4ee72f46c3` | 2026-12-03 | merge(main): integrate a06ba5f9 |
| `a06ba5f9d3` | 2026-12-03 | merge(task/summary-generators): the missing summary generators |
| `9b20384f4e` | 2026-12-03 | feat(docs): implement the missing Issues_Summary/Fixed_Summary generators (§11.4.12/.53/.60) |
| `d31580634e` | 2026-12-03 | merge(task/close-bugs-3): close 3 verified Bug items with §11.4.294 records |
| `5cf2aa9706` | 2026-12-03 | chore(tracker): close 3 verified Bug items with full §11.4.294 records |
| `e85aaee1b7` | 2026-12-03 | merge(task/close-9-verified): close 9 evidence-verified items |
| `713fc12e8d` | 2026-12-03 | chore(tracker): close 9 verified Task items with captured evidence |
| `57ab6fb532` | 2026-12-03 | chore(full-suite): add the one census row main was missing (tests/lib/test_helix_work_dir.sh) and sync the guide census block |
| `7442a488aa` | 2026-12-03 | merge main into feat/setup-sh: bring the branch up to github_helixdevelopment/main (c02b6b87) before landing |
| `8294c7f8fe` | 2026-12-03 | merge(main): integrate c02b6b87 into fix/base-gates; manifest+guide census conflicts resolved by UNION (theirs' new rows kept: tests/lib/test_tmp_no_leak.sh, tests/lib/test_tmp_sweep_guard.sh, tests/pi-constitution/test_lib_pi_ran.sh; no side dropped) |
| `c02b6b874c` | 2026-12-03 | merge(task/work-dir-config): resolved work-data root (D17) |
| `7e47ba6abe` | 2026-12-03 | feat(paths): one resolved work-data root so large scratch never lands on / (D17) |
| `e2479aaaec` | 2026-12-03 | merge(task/lumen-name-collision): document the ory/lumen vs jnsahaj/lumen name collision |
| `d5c1bf0129` | 2026-12-03 | docs(jev): root-cause the 'lumen exited with status 1' warning as an ory/lumen vs jnsahaj/lumen name collision |
| `dad8cdbb8f` | 2026-12-03 | docs(master-todo): record the PR-only delivery directive, branch states and the gh token blocker |
| `a29e785206` | 2026-12-03 | docs(continuation): rev 7 addendum — verification wave results and the placeholder workaround |
| `669614e910` | 2026-12-03 | test(temp-hygiene): round-4 precision — behavioural assertions and stub liveness by PID |
| `6d62aa1bbb` | 2026-12-03 | fix(pi-constitution): detection must not depend on a spawnable subprocess |
| `6dc28dc743` | 2026-12-03 | chore(full-suite): manifest census 1079 -> 1114 rows (35 added, 0 removed) + guide block resynced |
| `b77518e20b` | 2026-12-03 | docs(continuation): rev 6 — landed state, upstream parity, restart note, review-owed list |
| `101ea69022` | 2026-12-03 | Merge remote-tracking branch 'upstream/main' into task/tmpleak-r4 |
| `756776927c` | 2026-12-03 | docs(cycle): record the 2026-12-03 worker cycle, review verdicts and the storage/quota facts |
| `c862ed32af` | 2026-12-03 | fix(governance): self-detect the canon instead of demanding a nested constitution submodule |
| `1d8d6088d0` | 2026-12-03 | fix(jev): calibration-state contract, shared row selection, bounded hook, honest live test, rank precedence |
| `3f70f795d4` | 2026-12-03 | fix(temp-hygiene): subshell-safe registration, signal re-raise, three-part leak oracle, sweep guard |
| `66c2010352` | 2026-12-03 | Merge pull request #51 from HelixDevelopment/task/CON-600-constitution-requests-backlog |
| `3970104cf3` | 2026-12-03 | docs(requests): consumer Constitution change requests backlog, items CON-600 to CON-628 |
| `c532318169` | 2026-12-03 | test(setup): pre-existing .gitmodules survives a rolled-back add (kills mutant F8b) |
| `e2d3f4e320` | 2026-12-03 | fix(setup): hs_on_remote no longer relies on a redundant continue (mutant N9 killable); t56c unit test of hs_on_remote; mutant N9b |
| `1508413abb` | 2026-12-03 | fix(setup): ls-remote of a tag carries -- before the URL (census t52); t07 fixture is the installer's real block shape (with its pointer) |
| `c9cc5d5f74` | 2026-12-03 | docs(update): guide and README match the code (R2-5, U-01c fix round 3) |
| `228d69f6ac` | 2026-12-03 | tests(update): round-3 scenarios + paired mutants for R2-1..R2-4, R2-6..R2-8 (U-01c) |
| `cec8f598a9` | 2026-12-03 | update.sh: assume-unchanged edits refused, unreadable walk reads FAILED, git-path read FAILED, dry-run merge-tree objects, restore field checks (U-01c fix round 3: R2-1..R2-4, R2-7, R2-8) |
| `4bf84d57d8` | 2026-12-03 | test(setup): mutants for every round-4 fix; repaired round-3 mutants whose target text moved |
| `0864ccdae9` | 2026-12-03 | test(setup): t59 update swaps content, t60 failed add leaves nothing |
| `4f093a43f2` | 2026-12-03 | docs(setup): guide states the round-4 rules (never add over a path, identity gate, structural inheritance, gitlink staging, --wait, hook-installer home writes) |
| `13440ddcb5` | 2026-12-03 | test(setup): round 4 tests for C1 (pre-existing repo survives), I1 identity gate, I2 stale block, I3 orphan gitlink, I4 real detach contract, m2 signals, n1 local tag |
| `f7ddc5db48` | 2026-12-03 | fix(setup): I4 codegraph --wait + honest outcome + no concurrent lumen; m2 signal cleanup in install.sh and carrier temp file; m4 failed add leaves nothing; n2 bare shell name is not a script file |
| `8f2b179918` | 2026-12-03 | fix(setup): C1 rollback must never delete a pre-existing repository; I1 identity gate after every content action; I2 inheritance looks inside the block; I3 stage only registered gitlinks; n1 remote-served tags only |
| `8b1f69cdf6` | 2026-12-02 | chore(full-suite): accept excluded-set change (tests/pi-constitution/lib.sh) |
| `17f2f9a0c2` | 2026-12-02 | fix(setup): review round 3 structural fixes (own-repo guard, content identity, structural inheritance, force-update guards, rollback, truthful output) |
| `8fc21515ca` | 2026-12-02 | tests: failsweep_T/I strengthened (snapshot branch; moved submodule with unpushed old checkout) (U-01c) |
| `f16ed506c8` | 2026-12-02 | update.sh: collision check reads the result before the dry-run objects are removed; test premises fixed (U-01c) |
| `0ca146e541` | 2026-12-02 | update.sh: failed deciding git reads fail closed (U-01c, review round 1 fixes) |
| `093f292561` | 2026-12-02 | fix(setup): no head\|grep -q under pipefail (random SIGPIPE made the identity check fail) |
| `d885823088` | 2026-12-02 | fix(update.sh): round-6 structural fix — final interrupt check at each write, fail-closed captures, snapshot validation, signal sweep, F4/F5/F6/F8/F10 |
| `a98a076ab4` | 2026-12-02 | test(setup): snapshot the real update.sh once; control that the HelixConstitution submodule is checked out |
| `9b22fd804b` | 2026-12-02 | test(update): lock_fd also guards g's fd close through a read step (clean filter daemon) |
| `d1c8ce3899` | 2026-12-02 | fix(update): signal-safe publish step, HEAD re-checks, --git-dir reads of saved submodule dirs (review round 4) |
| `a25fb192e8` | 2026-12-02 | fix(update): CAS before touching the work tree, no init over unpushed gitdir, dir2file and TMPDIR checks |
| `8c662d5cc1` | 2026-12-02 | test(update): round-4 RED scenarios for the publish step, moved submodules, dir-to-file, TMPDIR |
| `f7538a7d49` | 2026-12-02 | test(update): usage_text check no longer races SIGPIPE under pipefail |
| `87677f81df` | 2026-12-02 | test(update): kill the 7 surviving mutants (dirty fast-forward, CAS after the HEAD check, init not cut by INT/HUP, rebase-check interrupt, ref-hook lock fd, org/repo pattern, refused run keeps the lock) |
| `304f99eb3b` | 2026-12-02 | test(update): mutants for every new mechanism; guide revision 3 |
| `853389669e` | 2026-12-02 | fix(update): verify-before-rewrite in a temporary worktree + process-group interrupt model |
| `1ce30431a6` | 2026-12-02 | fix(setup): indexing warnings reach the summary verdict (run the indexers outside a subshell) |
| `1b931a21c6` | 2026-12-02 | test(update): RED scenarios for review round 2 (verify-before-rewrite, interrupt model, N3, N4, minors) |
| `5beb4f7275` | 2026-12-02 | test(setup): kill mutants R6, O2, O8 (t36b, t25b, runner test lists) |
| `7a0d40e54d` | 2026-12-02 | chore(setup): mark tests/install/test_setup_script.sh executable |
| `cc17f36acc` | 2026-12-02 | docs(setup): exit table, update semantics, interface, sentinel, troubleshooting, mirrors |
| `6f8832ae9d` | 2026-12-02 | test(setup): mutation runner inside the checkout, control must pass, M1-M7 R1 R3-R8 and O1-O8 |
| `8faea4976c` | 2026-12-02 | test(setup): t23-t38, real update.sh fixture, exact-exit t22 and hermetic t22b |
| `8e6db106cb` | 2026-12-02 | fix(setup): verified explicit-target update, identity-based discovery, credential refusal, symlink and staging safety (S1-S13) |
| `b7cd8d7edb` | 2026-12-02 | fix(update): scope shellcheck SC2034 directive to TARGET_BRANCH |
| `f7ab8492ad` | 2026-12-02 | fix(update): review round 1 (F0-F16): merge-commit safety, hook guard, detached HEAD, updateRefs, hook env, init policy, SIGINT immunity, freshest remote, ssh config, lock fd/grace, exact own-org match, pointer advice, portability, docs, mutants MA-MD |
| `d4f6651bbb` | 2026-12-01 | test(update): review-round-1 scenarios (RED against the round-0 script) |
| `45ca1973b5` | 2026-12-01 | chore(full-suite): regenerate manifest census rows + runner-guide census block |
| `b9d61c9fc5` | 2026-12-01 | docs(changelog): replace account name with a role term (§11.4.297) |
| `d6233859e0` | 2026-12-01 | feat(update): scripts/update.sh rebase-based recursive update of the constitution and all submodules |
| `eb77427c79` | 2026-12-01 | feat(setup): docs, mutation runner, README install section, suite registration for setup.sh bootstrap |
| `2bce01cb51` | 2026-12-01 | feat(setup): make scripts/setup.sh the curl-installable bootstrap entry point; add scripts/install.sh forwarder and tests |
| `2c0b3ad16a` | 2026-11-26 | merge(pi-constitution): merge task/pi-constitution-test-suite — comprehensive test suite (11 types, 186 tests) |
| `54884006c7` | 2026-11-26 | test(pi-constitution): add comprehensive test suite (11 types, 186 tests) |
| `6993044e3e` | 2026-11-26 | Merge branch 'docs/pi-constitution-exhaustive-docs': docs(pi-constitution) add exhaustive plugin documentation + catalog/guide cross-links |
| `b3df691b7d` | 2026-11-26 | docs(pi-constitution): add exhaustive plugin documentation + catalog/guide cross-links |
| `ecfb63395d` | 2026-11-26 | Merge branch 'task/pi-constitution-doctor-name-fix': fix(pi-constitution) rename doctor tool to valid name |
| `273ee6248f` | 2026-11-26 | fix(pi-constitution): rename doctor tool to pi-constitution-doctor (valid tool name) |
| `b865053020` | 2026-11-26 | Merge branch 'task/pi-constitution-plugin': feat(pi-constitution) add Pi extension binding Constitution governance into Pi |
| `6e48cb7c0d` | 2026-11-26 | feat(pi-constitution): add Pi extension binding Constitution governance into Pi |
| `eaf1069926` | 2026-11-25 | Merge pull request #47 from HelixDevelopment/task/RELEASE-VERSION-CARRY-2026-11-25 |
| `b930b2f0aa` | 2026-11-25 | fix(§11.4.151): CM-RELEASE-TAG-CARRY ignores the prefix when checking dash-joined numeric runs (review F2); fixtures for digit-ending prefix and dotted-suffix no-carry |
| `9aaa5182c3` | 2026-11-25 | feat(§11.4.151): decimal-carry clause in the release-tag naming anchor + CM-RELEASE-TAG-CARRY gate with paired mutation test |
| `0d9e638f69` | 2026-11-25 | Merge pull request #46 from HelixDevelopment/task/ISSUE-SYNC-C9-pipeline-facade |
| `9e479633cc` | 2026-11-25 | Merge github_helixdevelopment/main (GitFlic/GitVerse/mirrors) into task/ISSUE-SYNC-C9-pipeline-facade; thread declared_mirror through reconcile, pull and the apply guard |
| `9e6f8fe271` | 2026-11-25 | fix(§11.4.300): PR review round 6: lone-surrogate tracker text and unexpected per-leg errors are exit 2 not a crash; stage/run OSError is 2; tmp proposal never leaked |
| `b427b4ca76` | 2026-11-25 | fix(§11.4.300): PR review round 5: a tracker error reading comments is exit 2 with a named reason, not a crash; conflict capture still written |
| `57e9eca957` | 2026-11-25 | fix(§11.4.300): PR review round 4: stage refuses abbreviated --write/--apply, reviewer-annotated proposal stays captured, unreported assignees is undetermined not dropped, no-hardlink fallback |
| `7b1264dd0c` | 2026-11-25 | fix(§11.4.300): PR review round 3: tracker-edit guard moved into cli.run (hook path guarded), complete-or-absent proposals, resume after interrupted apply, forged footer cannot hide intake, stages refuse --apply/--write |
| `71c5e17870` | 2026-11-25 | Merge pull request #45 from HelixDevelopment/pr/gitverse-list-params-2026-11-25 |
| `9a87e232f5` | 2026-11-25 | fix(issue_sync): GitVerse list query uses per_page, not Gitea limit/type |
| `0b20bea60e` | 2026-11-25 | Merge pull request #44 from HelixDevelopment/pr/issue-sync-gitflic-edit-mirrors-2026-11-25 |
| `59ede99a19` | 2026-11-25 | fix(issue_sync): GitFlic not_planned capability stays unproven (reviewer note) |
| `4b7fb3ff95` | 2026-11-25 | feat(issue_sync): GitFlic adapter proven live (PUT /edit closes), declared cross-owner mirrors |
| `dd31cad95d` | 2026-11-25 | fix(§11.4.300): mutation test P1 needle follows the guard signature |
| `152d74bb22` | 2026-11-25 | fix(§11.4.300): PR review round 2: guard always runs (abbreviated --apply), recorded rendering covers labels+state, per-leg UNDETERMINED refuses, lossy capture needs ack |
| `f2e39782d5` | 2026-11-25 | Merge remote-tracking branch 'github_helixdevelopment/main' into task/ISSUE-SYNC-C9-pipeline-facade |
| `da135b9ad0` | 2026-11-25 | fix(§11.4.300): PR review round 1: guard holds with --json and fails closed, DB-moved+human-edit is a conflict (rendered_sha), capture must carry the text hash, pull rc 2 on undetermined |
| `69cdd7ed20` | 2026-11-25 | feat(§11.4.300): issues-sync pipeline facade, inbound intake (C7) as reviewable proposals, reconcile, and a valid Docs Chain context |
| `ee9bdd8144` | 2026-11-25 | Merge pull request #43 from HelixDevelopment/task/ISSUE-SYNC-LIVE-PROOF-2026-11-25 |
| `a0b59c490d` | 2026-11-25 | docs: proven.tsv header no longer says empty; label proof scope noted |
| `13be7d0fc5` | 2026-11-25 | feat(§11.4.300(G)): recorded live create/update/close/reopen read-back proves gitlab.com, codeberg.org, git.m3w.org; github/gitverse/gitflic stay UNCONFIRMED with evidence |
| `f92868dd70` | 2026-11-25 | Merge pull request #41 from HelixDevelopment/task/ISSUE-SYNC-C8-generated-summary |
| `78673f9853` | 2026-11-25 | fix(§11.4.300): PR 41 review round 2: private fingerprints also over the joined words (runs stitched across short lines are caught) |
| `378bae91f2` | 2026-11-25 | Merge pull request #42 from HelixDevelopment/chore/gitignore-db-artifacts |
| `5d8b50bb8c` | 2026-11-25 | chore(gitignore): ignore root db.sqlite and rt.db local runtime artifacts |
| `06dd3de8f4` | 2026-11-25 | fix(§11.4.300): mutation V16 targets the per-line whole-title flag (its old needle no longer exists) |
| `2760557aba` | 2026-11-25 | fix(§11.4.300): PR 41 review round 1: whole-title allowance is per body line; zero-width characters are word breaks in the corpus match |
| `7f9e367160` | 2026-11-25 | feat(§11.4.300): issue text is a generated public summary; no DB description or body is mirrored (operator decision 2026-11-25) |
| `ac8f809b80` | 2026-11-25 | Merge pull request #40 from HelixDevelopment/task/ISSUE-SYNC-C7-review-fixes |
| `8e0accc4c3` | 2026-11-25 | fix(§11.4.300): review round 1 on PR 40: regenerate progressive manifest (source_sha256) and fold the recommended items |
| `5b4600cec8` | 2026-11-25 | chore(submodules): fast-forward design-toolkit to upstream main (e5fee6c) |
| `ba02756716` | 2026-11-25 | fix(§11.4.300): independent-review fixes for the issue-sync engine and the §11.4.296 carve-out (two reviewers NO-GO) |
| `3b491d63e2` | 2026-11-25 | Merge pull request #39 from HelixDevelopment/task/ISSUE-SYNC-C6-hooks-docschain |
| `a7749a0c6c` | 2026-11-24 | feat(§11.4.300) C6: status routes by owning repo; pre-commit passes owner repo |
| `5794dc6ed4` | 2026-11-24 | Merge remote-tracking branch 'origin/main' into task/ISSUE-SYNC-C6-hooks-docschain |
| `fc62335069` | 2026-11-25 | Merge pull request #38 from HelixDevelopment/task/ISSUE-SYNC-C4-engine |
| `fbf431cbb6` | 2026-11-24 | fix(§11.4.300) C4: sub_projects errors never fail open; only a parent prefix with no url routes to the DB repo; malformed repo args and read-only DB are rc 2 (re-review) |
| `dc8ff8791b` | 2026-11-24 | fix(§11.4.300) C4: route each item to its owning repo (private prefixes never reach a public tracker), unlistable leg is UNCONFIRMED, DB errors are rc 2 with escaped URI (review) |
| `3beb29c0f3` | 2026-11-24 | feat(§11.4.300) C6+C8: hooks (pre-commit offline, post-merge background), Docs Chain context template, offline status, manual/guide/FAQ |
| `6e918f2b7b` | 2026-11-24 | chore: sync guide census |
| `45e9f09092` | 2026-11-24 | chore: tests_support as entry |
| `7b79aa4054` | 2026-11-24 | chore: manifest row tests_support |
| `13a1b0944f` | 2026-11-24 | feat(§11.4.300) C4+C5: sync engine, CLI, verifier (0/1/2) with --prove-failure mutations, gates |
| `83867e0d74` | 2026-11-25 | Merge pull request #37 from HelixDevelopment/task/ISSUE-SYNC-C3-adapters |
| `51c48dab36` | 2026-11-24 | fix(§11.4.300) C3: refuse redirects (token stays on its origin), https only, no blind POST retry, Retry-After HTTP-date (review) |
| `88e3885cff` | 2026-11-24 | Merge remote-tracking branch 'origin/main' into task/ISSUE-SYNC-C3-adapters |
| `851059c36e` | 2026-11-25 | Merge pull request #36 from HelixDevelopment/task/ISSUE-SYNC-C2-config-visibility-redaction |
| `a791cb26e6` | 2026-11-24 | fix(§11.4.300) C2: JSON-quoted secret assignments, sk-/npm/ASIA shapes (re-review) |
| `f58cbe0153` | 2026-11-24 | chore(§11.4.300) C3: manifest row + census for test_adapters |
| `7407aff172` | 2026-11-24 | feat(§11.4.300) C3: host adapters (GitHub, GitLab, Gitea/Codeberg/m3w, GitVerse, GitFlic), credentials by NAME, registry, read-only live probe + evidence |
| `1ab815f01f` | 2026-11-24 | fix(§11.4.300) C2: fail-closed config, more secret shapes, manifest rows + guide census (review findings) |
| `55f53f4ad9` | 2026-11-24 | feat(§11.4.300): C2 config template (default OFF), schema validator, visibility resolver, redaction gate, payload allowlist |
| `32cf8edbc0` | 2026-11-25 | Merge pull request #35 from HelixDevelopment/task/ISSUE-SYNC-C1-anchor |
| `c14df17779` | 2026-11-24 | fix(§11.4.300): README rows + badge row, deferral OWED-GATE-188 for the verifier (review findings) |
| `af32f7fc75` | 2026-11-24 | feat(constitution): §11.4.300 workable items mirrored to the Issues of every declared upstream (default-OFF, DB truth, visibility by owning repo) |
| `f9eb835e03` | 2026-11-25 | Merge pull request #34 from HelixDevelopment/task/NESTED-SUBMODULE-PINS-2026-11-24 |
| `5390c88ab3` | 2026-11-24 | chore(§11.4.299): fast-forward 6 nested submodule gitlinks to upstream main (containers, design-toolkit, open_design, verification, verify, video-quality-mcp) + helix-deps refs |
| `7ac2926fa7` | 2026-11-24 | Merge pull request #33 from HelixDevelopment/task/UPSTREAM-PARITY-headfix |
| `002f54b3ef` | 2026-11-24 | fix(§11.4.299): M27a now discriminates (main ahead of pinned HEAD: old order reports false BEHIND rc 1) |
| `17db5ed3ee` | 2026-11-24 | fix(§11.4.299): parity verifier expects the checked-out HEAD, not a stale local main; mutation test drops every force push (recreate-bare helper) and gains M27 with a seeded reverted-order mutant |
| `74c415d3d6` | 2026-11-24 | Merge pull request #32 from HelixDevelopment/task/HRD-084-pin-bumps-submodule-recursive |
| `b9b8d0923e` | 2026-11-24 | Merge main (cff7e92b) into task/HRD-084-pin-bumps-submodule-recursive |
| `cff7e92b59` | 2026-11-24 | Merge pull request #31 from HelixDevelopment/task/UPSTREAM-PARITY-2026-11-24 |
| `9d07ed04af` | 2026-11-24 | test(§11.4.299): review round 5: M26b really exercises 1-outranks-2 (killed mutant shown), -qf/-fq static mutants |
| `a83b979222` | 2026-11-24 | fix(§11.4.299): review round 4: exemptions match ONE normalised mirror URL, never a substring; runtime no-force check catches clustered short flags (-qf) with a seeded mutant; cases for BLOCKED refusal text, 1-outranks-2, exact ref match; push helper no prompts; --timeout validated; mutant file kept under the temp dir |
| `c12493a4cb` | 2026-11-24 | Constitution: bump claude_toolkit to 7e88cde and nested containers to d71b620 |
| `36f196ec46` | 2026-11-24 | fix(§11.4.299): review round 3 blockers: runtime no-force proof via git shim plus seeded variable-held + mutant; --fleet from a nested root keys exemptions like --repo; zero checked upstreams is exit 2 and short exemption substrings are refused; full-suite manifest and guide census; usage errors instead of hangs; BLOCKED carries refusal text; README counts |
| `c3a6803287` | 2026-11-24 | Merge main (7bd8f373) into task/UPSTREAM-PARITY-2026-11-24: OWED-GATE-186 stays with the landing-parity note, this change's gate becomes OWED-GATE-187; generated artefacts regenerated |
| `c5a70b98c8` | 2026-11-24 | fix(§11.4.299): review round 2 blockers: exemption key from the OUTERMOST superproject (nested submodules); refuse option-like upstream URLs before any git call (--upload-pack injection) |
| `7bd8f37352` | 2026-11-24 | Constitution: landing-parity note review fixes (containment, declared set, retry bound) and regenerated artefacts |
| `2af77941f5` | 2026-11-24 | fix(§11.4.299): review round 1 blockers: no-force guard self-checked against seeded mutants plus a real BLOCKED case; credential redaction in push_all output; exemption key identical in --repo and --fleet; a bad exemption no longer hides a real BEHIND (1 outranks 2) |
| `e2dd025ffe` | 2026-11-24 | feat(constitution): §11.4.299 merged is not delivered until fast-forward pushed to EVERY upstream and read back per upstream; constitution submodule always latest + nested current |
| `1fe6383ef2` | 2026-11-24 | Constitution: landing on main is complete only at read-back parity on every upstream |
| `6d93ccd19e` | 2026-11-20 | Merge branch 'main' of ssh://codeberg.org/HelixDevelopment/constitution |
| `de6135455a` | 2026-11-20 | Auto-commit 1795194598098 |
| `1f9700eb11` | 2026-11-19 | Auto-commit 1795119858334 |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.5^{commit}
git log --oneline helixconstitution-v73.4..helixconstitution-v73.5 | wc -l
git diff --shortstat helixconstitution-v73.4..helixconstitution-v73.5
python3 scripts/release/release_changelog.py . helixconstitution-v73.5 --print | diff - docs/changelogs/helixconstitution-v73.5.md
```

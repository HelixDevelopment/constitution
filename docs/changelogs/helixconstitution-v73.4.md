# Release log — helixconstitution-v73.4

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (21)](#features-21)
  - [Fixes (257)](#fixes-257)
  - [Documentation (144)](#documentation-144)
  - [Tests (86)](#tests-86)
  - [Build (1)](#build-1)
  - [Chores and maintenance (16)](#chores-and-maintenance-16)
  - [Style (1)](#style-1)
  - [Reverts (1)](#reverts-1)
  - [Other changes (234)](#other-changes-234)
- [Full commit list (761 commits, newest first)](#full-commit-list-761-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73.4` |
| Commit | `79c9c608734b8c6d80694be5ba16029be192189a` |
| Date | 2026-11-18T03:42:09+01:00 |
| Previous release | `helixconstitution-v73.3` |
| Commits in range | 761 |
| Footprint | 7816 files changed, 835127 insertions(+), 5495 deletions(-) |

## Changes by type

### Features (21)

- **forge**: CON-412 multi-forge release tool (REST over curl for GitHub, GitLab, Codeberg, git.m3w.org, GitFlic, GitVerse); rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) (`e58795501b`)
- **security**: CON-401 forge branch protection, Actions inventory and pinned disable, read-only history secret scan; rounds 1-3 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) (`e90d4aeaf4`)
- **release**: land_vehicle lander (rounds 4-6 squashed, reviewed r7 GO-with-follow-ups) (`f4881591e1`)
- **sync**: sync every upstream recursively, fast-forward only, wired into setup and the post-update hook, with tests of every type and 37 paired mutants (`1752be7149`)
- **sonarqube**: registry authentication for image-pulling scans (registry_login.sh, wired into the scan; section 11.4.184(J) extension; PROVISIONAL) (`ff539dc898`)
- **jev**: S3/S4 - 2xx-only reachability and exit 5 for a detected but not serving layer, default-on wiring under the 2026-11-12 operator decision, the capacity-gated placement producer jev-place.sh, per-(endpoint, model) calibration and the jev-status control view (CON-299) (`dc654757a5`)
- **upstreams**: add the Codeberg upstream recipe (ssh://git@codeberg.org/HelixDevelopment/constitution.git, remote name codeberg) (`02c109350c`)
- **gates**: CM-PR-DELIVERY-ANCHOR-WIRED and CM-RELEASE-GATE-ANCHOR-WIRED pin the whole wording of each rule text by the sha256 of the text without whitespace, so a marker-preserving weakening fails; the honest boundaries stop calling the rule "complete" (audit 2 F1) (`c3a8541a7b`)
- **constitution**: §11.4.298 release gate per product: deploy or tag a deployable build only after a full LIVE run of every existing test on connected target hardware of its product and a §11.4.293 comparison; closed gate state RELEASABLE / BLOCKED-NO-HARDWARE / BLOCKED-NO-BASELINE / REFUSED-REGRESSED (`2d783401ed`)
- **constitution**: §11.4.297 pull-request delivery: declared mode, one task branch and one pull request per task id, configured reviewers read back and never named, author-agent self-review and merge unless a human merge gate is configured, landing by fast-forward or merge commit, explicit reconciliation with §11.4.288 (`c87745de28`)
- **full-suite**: known rows can require the tracked id in the log; --check-known-open flags stale rows (CON-047 F047-1, F047-2) (`a9d853fcd7`)
- **lib**: shared user-bus helper; the persistent-launch test uses it (CON-117, CON-110 F110-1..3) (`faf05f0685`)
- **codegraph**: default runner patch set is the tested set fkidx1,resolve1,resolve2 (CON-109 Option A) (`2257bfc251`)
- **ownership**: wave 2 round 2 tree, squashed so the WIP commit 6b7462a never reaches main; tracker items CON-049/050 re-minted through the workable-items engine (sections 11.4.288, 11.4.54, 11.4.93) (`6c7bc578fb`)
- **gates**: frozen-evidence exclusion list for the oracle gate, baseline 64 -> 0 (CON-043, section 11.4.245) (`50166ce2c5`)
- **gates**: CM-SUBMODULE-PIN-NOT-DOWNGRADED gate + pre-commit hook + paired mutation test (CON-046, section 11.4.288(D)) (`8afca2f070`)
- **ownership**: wave 2 - E01 installed-by-this-checkout fact, L03 wiring --inventory/--check, rollback preflight hardening, C01/C02 evidence (`96574e3623`)
- **extensions**: ownership redesign wave 1 - wiring ledger library, per-root refs file, inventory/adopt/backup/rollback (foundation, not wired) (`265f01966e`)
- **workable-items**: reproduction and investigation state columns (schema v8), states import/freeze, validator and render support; rebuild the tracked binaries (engine side of constitution section 11.4.294) (`e9e8dfb29a`)
- **constitution**: §11.4.294 reproduction and investigation states + §11.4.295 substitute app, same verdict (operator mandates 2026-11-03) (`03a8054d02`)
- **scripts**: section 11.4.40 full-suite retest runner with self-test and guide (`592dc73c90`)

### Fixes (257)

- **tracker**: canonical Severity body lines for CON-266..268 via repair-bodies (landing #18) (`163bcf7503`)
- **gates**: allowlist row for CM_PIN_CONFUSABLES; README badge row recomputed (PR #22 landing; PROVISIONAL) (`0c044091d7`)
- **manifest**: keep the vehicle's reviewed pvl helper rows; accept pvl_grid.py in the excluded lock (PROVISIONAL) (`7e6390702d`)
- **gitleaks**: forced log options go before the caller's -- (review of PR #19, F4(a); PROVISIONAL) (`6d1c91cd47`)
- **census**: symbolic-ref with a quoted, single-quoted or backtick second argument is a write (review of PR #22, R14-C1; PROVISIONAL) (`ba8dee2ba2`)
- **sync**: audited allow markers on the four killpg stand-ins in tests/sync/test_unit.py (CM-KILLPG-PGID-GUARD; PROVISIONAL) (`ed55fe6228`)
- **census**: compare the censuses with the interpreter, not one spelling at a time (CON-450 round 5; R4-1..R4-4, GM1/GM3/GM4; PROVISIONAL) (`1e476a64c9`)
- **lander**: README badge row and env-read allowlist row after the main merge (PR #15; PROVISIONAL) (`5fa3285a3f`)
- **sync**: drop the shlex import the gate refuses; POSIX quoting helper for the restore command (CON-519, PROVISIONAL) (`2d457f0787`)
- **workable-items**: fenced item-shaped lines mint no item in parseIssues/parseFixed (CON-456 round 6, PROVISIONAL) (`e69de2d5e8`)
- **release**: fact-output integrity, calendar dates, reviewer mutants adopted (review of f4c6e8ab, round 3; PROVISIONAL) (`adcf0aa7dc`)
- **workable-items**: one fence-aware definition of an item's own lines; CRLF endings kept (CON-456 round 6, review r5 F1/M1/M2, PROVISIONAL) (`28ffcd7e1b`)
- **validation**: CON-521 checker docstring: no "git" token outside a scrubbed file (git-env census; PROVISIONAL) (`05048e1b09`)
- **sync**: round-14 review fixes RV13-1..6 for sync-all-upstreams (PROVISIONAL, gate-logic evidence) (`0cba0ddbde`)
- **validation**: CON-521 verification line checker round 10: body alphabet, structure bound, document check (review r9; PROVISIONAL) (`f95396bcfc`)
- **census**: read shell files as bash does, from a closed allow-list (CON-450 round 4, structural; R3-1, R3-2, R3-5; PROVISIONAL) (`def81a7088`)
- **workable-items**: field updates patch their own metadata line (CON-456 round 5, PROVISIONAL) (`60b87d73b4`)
- **workable-items**: body writers patch the body in place and change only the lines they own; ending a block removes its row (CON-456 round 5, structural; PROVISIONAL) (`a81f3f13c6`)
- **qa-evidence**: rename the round-2 .log.norm files to .txt; FU-5 measured sequence (R2-3, R2-8; PROVISIONAL) (`66fb5655c7`)
- **safepath-census**: class-exhaustive rules for the git-env scrub desugar (round 3, structural; PROVISIONAL) (`cc8a63b705`)
- **workable-items**: body writers keep engine-written detail lines; close removes the block record; state gates read the operative flags (CON-456 round 4) (`ec1d0bf5c4`)
- **release**: v73.4 template delivery paragraph cites the 2026-11-16 decisions; test pins its status (F6, F7; PROVISIONAL) (`f4c6e8ab95`)
- **release**: derive_release_facts review fixes F1-F5, F8, F9 of the e5efbf77 review (PROVISIONAL) (`dfc6f8ac53`)
- **safepath-census**: refuse the CON-402 shell desugar when _ge_v can carry an attribute (review F1-A class; F1-B, F1-C, F1-E; PROVISIONAL) (`2f4d772cac`)
- **release**: v73.4 entry template states the declared pull-request delivery mode (CON-512; PROVISIONAL) (`e5efbf77fc`)
- **release**: derive_release_facts counts only real verification lines, and flags a retest item that is not evidence (PROVISIONAL) (`0322216549`)
- **sync**: symbolic refs, literal paths and verified staging, closed shapes (review round 13; PROVISIONAL) (`80cb66f901`)
- **pvl**: round 9 allowlist-first checker, five readings incl. the export reader (CON-521; PROVISIONAL) (`85d8d1a7e4`)
- **workable-items**: CON-456 round 3 (Bug template round trip, obsolete-details inputs, nextID overflow, block details kept; PROVISIONAL) (`71105e2686`)
- **tracker-intake**: leak scan reads non-UTF-8 diffs; remint fixture models an older-engine close (round 11; PROVISIONAL) (`ff10e15d82`)
- **gitleaks**: git attributes, textconv, grafts, shallow and merge-only secrets no longer hide secrets from both history scanners (CON-453; PROVISIONAL) (`4989c322cd`)
- **jev**: start intents name a gated start process; a dead starter's intent is judged only after its start is over (round 14, review R13-B1; PROVISIONAL) (`2b0ee94726`)
- **workable-items**: judge the whole item before every write; md-to-db atomic across documents (CON-456 round 2; PROVISIONAL) (`de3ba5d177`)
- **pvl**: CON-PENDINGpvl8 r8 structural round, every comment refused, characters read through an ICU reading table, two readings (review r7 F1-F10; PROVISIONAL) (`fc41cc7538`)
- **tracker-intake**: merged-tree git-env census and manifest note (round 11; PROVISIONAL) (`ffda6a9b17`)
- **tracker-intake**: re-plan the landing against main ebd8818c; CON-262 carries both sides' text (round 11; PROVISIONAL) (`eab6d0f1f5`)
- **workable-items**: tracker-intake round 11, one shared credential primitive, supersede backing in the shared dup rules, re-plan on 3e5e7e7d (PROVISIONAL) (`0776fff6d8`)
- **sync**: exact object names and exact upstream lookup, real history only, placeholder follow-up ids (review round 12; PROVISIONAL) (`e8a2df220e`)
- **workable-items**: one id grammar; add refuses ids the trackers cannot round-trip, validate and md-to-db report silent drops (CON-456; PROVISIONAL) (`49c15b1564`)
- **pvl**: CON-423 r7 structural round, checker reads a markdown-it-py CommonMark parse (review r6 I-1..I-3, M-1..M-5; PROVISIONAL) (`3a5b462df0`)
- **gates**: CON-046 round 14 structural fixes for review r13 R13-1..R13-8 (PROVISIONAL) (`ee2470e3af`)
- **release**: drift checks on the pull-request landing path; one shared check list (CON-443, CON-444; PROVISIONAL) (`695de4d91b`)
- **validation**: CON-423 round 6 fixes for the r5 review (lone CR, second reader, WAL snapshot, typed values, hour 24, status spacing, RV07; PROVISIONAL) (`9de9341e6a`)
- **forge**: GitVerse leg reads an annotated tag's commit via commits/{tag-object-sha}; release-ensure no longer always UNVERIFIED-COMMIT (CON-PENDINGgv; PROVISIONAL) (`5fc0cef925`)
- **fastcycle**: git-env scrub line in the two CON-097 rename tests (git-env census) (`d5d25e3f83`)
- **release**: gitea token variable is required per spec and bound to its host (B-M2) (`85f4e88098`)
- **fastcycle**: canon root from the test's own path, 77 is SKIP in run_all, section-level consumer skips (CON-097, CON-262, CON-092, CON-093; PROVISIONAL) (`8f3607f288`)
- **validation**: CON-423 r5 closed-grammar verification-line checker, CommonMark line model, generated inventory and paired mutants (PROVISIONAL) (`8a546620c1`)
- **release**: placeholders in a release entry are refused unless --draft; tag_and_release refuses a draft render (B-M4) (`87923dc69e`)
- **gitleaks**: gitleaks_run_scan.sh reads stored objects, not refs/replace (CON-435; PROVISIONAL) (`55b225f154`)
- **jev**: round 13 structural fixes for the round-12 review (durable start intent, one census definition, mutant kills; PROVISIONAL) (`9442791dff`)
- **release**: retest verdict words come from the full-suite runner; gap verdicts render as gaps (B-M1) (`87d61ba4ca`)
- **pr-delivery**: round 3 — account-name gate reads SQLite cells, refuses symlinked or misplaced configs, scans index and path names; §11.4.297(D)(6) author-only reviewer list; delivery.conf merge window 24 h (PROVISIONAL) (`70860528c6`)
- **release,tests**: landing seam runs the derived-file drift checks; tripwire T4 and scanner e2e legs adapt to the host (audit 2026-11-16 F5/F6/F7/F10; PROVISIONAL) (`0b336ac019`)
- **fastcycle**: guard-viability mutants strip the CON-402 scrub layer too (audit F2, F3; PROVISIONAL) (`6952c6da83`)
- **fastcycle**: safepath census models the exact CON-402 git-env scrub (audit F1; PROVISIONAL) (`88935fd495`)
- **security**: history scan reads stored objects, lists replace refs (CON-425; PROVISIONAL) (`778debdbf1`)
- **validation**: rebuild the verification-line checker on one scan (CON-423 review r3; PROVISIONAL) (`dfdbfa8ab4`)
- **security**: name the real tracker id CON-423 instead of CON-PENDING-secscan (review follow-up F1; PROVISIONAL) (`38c803989d`)
- **release**: CON-423 review r2 remediation r3 (B2 structural: positive shapes, leading-word rule, split and fold; PROVISIONAL) (`662edb3e21`)
- **qa**: git-env scrub line in the stored wchan probe copy of the secscan deadlock evidence (PROVISIONAL) (`94a73402a9`)
- **security**: history_secret_scan exact-match pass no longer deadlocks on thousands of blobs; --exact-only; short-value limit documented and tested (PROVISIONAL) (`5fed41df00`)
- **gates**: mutant F3a of test_registry_login_mutation_test.sh is killed (auth-value control characters were asserted only through rc 2) (`fbc87ef81d`)
- **delivery**: CON-424 account-name gate reads the root-level config, leaves it and SQLite DBs out of --changed-since; record operator decisions round 2 (CON-423, CON-425; PROVISIONAL) (`78e3d9fd83`)
- **tracker-intake**: round 10 (secret class closed in lint and scan, every reviewer mutant killed, re-mint xref by identity and shared dup rules, GIT_* scrub, git-env census green on the merge onto f67d926c; PROVISIONAL) (`bd2ce25955`)
- **release**: CON-423 review r1 remediation (B1 placeholder-proof verification lines; M1-M4, M7, M8) (`ed6a21e023`)
- **hooks**: N-04 port (patches A and B) (`11287c2ca9`)
- **sync**: drop the empty-name guard that the full-ref check subsumes; retarget mutant P32 (round 11) (`eda97c9e2d`)
- **constitution**: F9, F9b and L8 (PR-0b) (`2bf4b96f0d`)
- **tracker**: CON-423 D2 every Ready-for-testing and In-testing item names its verification job; checker and test for the class (`ce615e62b2`)
- **release**: CON-423 rehearsal tooling defects D3, D4, D5, D9, D10 (dry-run probes, pre-release plan field, --draft, bare cut_date, one remote per repository) (`3b9587934e`)
- **hooks**: test_label_sync_hooks.sh runs on the host bash (no time keyword, core-count fixture) (`7dd68968ad`)
- **readme**: the Progressive rules fact states the two id sets, not a difference between equal counts (`da7cb99155`)
- **constitution**: repair main's manifest and badge drift (PR-0 v3, N-03) (`1c24851502`)
- **sync**: read the full branch ref, keep its case, scrub git env, file follow-ups (review round 11; PROVISIONAL) (`51a897c857`)
- **release**: retest_statement manual key, verdict-checked; template no longer lets (L7) ride open (CON-417; PROVISIONAL) (`3f37d8d67a`)
- **release**: GitLab pre-release marked by title and description, read back through nt (CON-416; PROVISIONAL) (`5296e74d2a`)
- **CON-046**: targeted-run findings: Cf/Co/Cn authoriser killers, probes defined at top level, redundant skeleton NFD calls removed (PROVISIONAL) (`eb3dc44dd8`)
- **sync**: review round 10 (RV9-1..RV9-4 tests for every lock/path parameter, RV9-6 limit pinned; PROVISIONAL) (`dfd235e5f4`)
- **CON-046**: site rows S029a..S029c for the unborn-base object-format arms (PROVISIONAL) (`42a72131e5`)
- **git-env**: census reads `git merge-base` as a read; exemption rows for the CON-046 pin gate, hook, site lint, adopted probes and recorded evidence tools (PROVISIONAL) (`4ca44dcc9c`)
- **CON-046**: round 13 authoriser identity by NFKC caseless + UTS #39 skeleton from a pinned table; LC_ALL=C; unborn base without hash-object (review r12 R12-1..R12-5, N1; PROVISIONAL) (`8304c6e4dc`)
- **tracker-intake**: round-9 structural answer to the round-9 review (one key classifier, front end reads marks, fillers and three decoding layers; supersede, foreign-id annotation and duplicate resolution at landing; landed result linted; census gap 0 fp 0; PROVISIONAL) (`8f688bf19a`)
- **jev**: round 11 - a stop never deletes a set a later start may have brought up; refused starts never constitution-started (review of aaa2b3b0, R10-1 to R10-4; PROVISIONAL) (`bed628d228`)
- **git-env**: CON-402 ambient git variables never redirect a write into a foreign repository; closed-world census over every tracked code file; rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) (`3281d92efa`)
- **jev**: round 10 - one ownership rule for every start and stop result (review of 911c5b9a, R9-1 to R9-9; PROVISIONAL) (`1dcc8f9103`)
- **sync**: review round 9 (RV8-1 to RV8-4): every lock a write takes, half-applied writes keep the marker, one path-access layer (PROVISIONAL) (`90e9ee94d4`)
- **jev**: S3/S4 round 9, structural: one mark per bounded call, no delete of a leased set, monotonic ages (review of 3bd53782, R8-1 to R8-8; PROVISIONAL) (`911c5b9a9c`)
- **tracker-intake**: round-8 structural answer to the round-8 review (secret check rebuilt as front end, keyed extractors and one value classifier; class enumerated, census gap 0 fp 0; RL1-RL10 and RR1-RR9 killed; PROVISIONAL) (`de89a60475`)
- **sync**: per-git-dir write-marker state machine, review round 8 (RV7-1..RV7-6; PROVISIONAL) (`66591e5dc7`)
- **install**: CON-314 every timeout reachable from install/update/post-update hook/bootstrap ignores SIGTTIN/SIGTTOU, follow-ups rounds 1-2 squashed (reviewed r2 GO-with-follow-ups; PROVISIONAL) (`584c287e6e`)
- **workable-items**: CON-313 restore CON-243 items.created_at through restore-created-at (CON-243 row only; PROVISIONAL) (`464cd49864`)
- **workable-items**: CON-313 close and sync md-to-db keep items.created_at, restore-created-at, rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) (`5da3950811`)
- **install**: CON-312 installer SIGPIPE under pipefail, review round 2 squashed (GO-with-follow-ups; PROVISIONAL) (`d0a6832f43`)
- **sync**: round 7 of the sync-upstreams review (RV6-1 to RV6-6; PROVISIONAL) (`59f2cf094b`)
- **tracker-intake**: round-7 answer to the round-6 review (secret-shape class enumerated and closed, deterministic re-mint fixture, RM1-RM8 killed; PROVISIONAL) (`b3e3142b34`)
- **jev**: round-8 fixes for the review of c811d0cd: age-bearing fields stamped at write time, not process start (R7-A); docs and canon note corrected (R7-B); rows killing reviewer mutants OWN01/02/03/07/10/12 (R7-C); O6-1 and R7-G drafts (gate-logic evidence only, PROVISIONAL) (`3bd537821e`)
- **release**: CON-234 release-tooling hardening, rounds 1-14 squashed (reviewed r14 GO-with-follow-ups; PROVISIONAL) (`763726e08c`)
- **sync**: round 6 of the sync-upstreams review (RV5-1 to RV5-10; PROVISIONAL) (`29f9c7b900`)
- **workable-items**: tracker-intake round 6 (review round 5 NO-GO answered; PROVISIONAL) (`0212612352`)
- **sync**: review round 4 structural fix (write-time re-reads, staged pins, linear redaction, capped reader, signals, askpass, protocol env, --out probe, per-repository locks; PROVISIONAL) (`5faecf9656`)
- **tracker-intake**: round-5 structural answer to the round-4 review (PROVISIONAL) (`aee7489f56`)
- **sync**: review round 3 fixes (round 4, structural): an unreadable submodule is BLIND, head_after re-read after the pass, no detach of a submodule on a branch, a pipefail-safe partial-clone guard, an exact killpg guard and a call-site oracle in the gate, real exit 128 in the fault suite, and an unbounded userinfo redaction (`78e6a216c0`)
- **jev**: stub comment cites §11.4.277(E) with its llmctl meaning (test_anchor_renumber_integrity) (`f8d3641768`)
- **jev**: round-7 structural fixes for capacity-aware placement (§11.4.291): whole (C) contract table checked, one freshness rule at plan and start mark, a pending-health floor when a mark is reaped; round-6 review findings NF-1..NF-3, T6-1, T6-2, O6-1 instrument, N6-b/c/e (gate-logic evidence only, PROVISIONAL) (`8855e8b165`)
- **tracker-intake**: round-4 structural answer to the round-3 review (PROVISIONAL) (`b48091ea37`)
- **jev**: round-6 structural fixes for the review of 5a9e72be (R5-1 to R5-14, N5-2, RM13): no start after a start without a fresh capacity answer, the endpoint cache as a view derived from the lease registry with observation tickets and a start floor, https-only gateway, gate tests that cannot fall back to a PATH llmctl (`55fc8cd108`)
- **tracker-intake**: round-3 answer to the round-2 review; operator decision 8 (PROVISIONAL) (`53b6d9edfb`)
- **sync**: review round 2 fixes (round 3, structural): every git call is a typed answer or no answer with a declared ok set per call site (no answer makes the run BLIND, exit 6), one audited spawn point and one guarded signal point enforced by an AST allow-list gate, one guarded writer for every write, a structural URL-userinfo redactor, and the minor items (`bc1a03a5f4`)
- **tracker**: tracker-intake round 2: answer review NO-GO (I1-I9, M4/M5), add intake content lint (`63f80e5216`)
- **jev**: round-5 structural fixes for the review of da7d97da (R4-1 to R4-5, N1, R4M2, R4M12): real-shape llmctl capacity stub and instance states, one stop helper and one cache invariant (plus the held-degraded cache defect P50), no llmctl call under the lease lock, closed wrapper list in the wiring matcher, no real-tool lookup in the Jev tests (`19996a2ec1`)
- **sync**: review round 1 fixes: fetch never deletes, no hooks or fsmonitor, a timeout or unreadable HEAD is INCONCLUSIVE or attention never current, no clobbered ignored files, an AST allow-list gate, a shallow-source guard in the install fixture, and 23 new paired mutants (`b5a1815afb`)
- **gates**: the hermetic control needle of CM-JEV-BOOTSTRAP-IDEMPOTENT runs on the same PATH as the bootstrap runs, so a PATH that lets real tools through is reported blind (round-4 mutant Z1; mutation I) (`7c7ec0c07b`)
- **jev**: round 4 - lease-less owned sets are disposed, the bootstrap gate is hermetic, wiring is matched structurally, empty TAB fields no longer shift (review R3-1 to R3-4, Y2/Y7/Y11) (`91fb5eda9b`)
- **sonarqube**: validate user and password separately, no IFS splitting of secrets (round-5 review I-1) (`bd0036bdcd`)
- **jev**: a PreToolUse hook counts as wired only when its command word is jev-gate.sh (review R2-5, X16) (`992200102e`)
- **jev**: a failed start whose cleanup stop also fails keeps an owned set that is retried, a join needs a live unit and a fitting verdict, and the placement event is a closed set (review R2-2, R2-3, X6, X7, nits) (`dca85c67ea`)
- **jev**: the stage-3 probe signature is computed from the probe answers the stage produces, so a second run is a byte-stable no-change and a local health change re-runs the stage (review R2-1, X1) (`0856ad003d`)
- **sonarqube**: unusable-but-configured credentials exit 2, never SKIP; classifier hardening (round-5 review) (`eef11df626`)
- **jev**: S3/S4 round 2 - stage-3 probe signature, stop_failed kept and retried, health from real gate rows, one settings resolver for status and cm_jev_wiring, pid-start lease identity, release of every set, join re-check, run_all leak check (CON-299) (`88f62d2bd6`)
- **sonarqube**: DOCKER_AUTH_CONFIG config errors exit 2, SKIP only for helper/identity-token-only (round-4 review) (`2717153b76`)
- **sonarqube**: registry login review round 2 (no secret under xtrace in the library, registry charset on plain login, helper-only auth config as SKIP, verify masks env-file secrets, tests and mutants; PROVISIONAL) (`ef64f5732f`)
- **sonarqube**: registry login review round 1 (wire into compose up, option hang, DOCKER_AUTH_CONFIG JSON, mode mask, xtrace, tests, anchor regeneration; PROVISIONAL) (`afa62fc920`)
- **gates**: round 11 of the CON-046 pin gate: one isspace normalisation for all four identity fields, UTC today, NUL bytes refused, a site table of every exact-compare and character-set site with a census and a control-needled site lint (CON-194) (`02ec52bb32`)
- **host_report**: a failed ps no longer reads as 0 threads in _read_ulimit_threads (CON-216) (`bf15deeb99`)
- **full-suite**: --accept-excluded-change refuses a symlinked excluded-set lock (fail closed) instead of replacing it (CON-235) (`480f335c17`)
- **gates**: round 10 of the CON-046 pin gate mutation test, part 2: near-miss fixtures for every exact SHA equality, adopt RV9-05 verbatim (CON-194) (`14353b055e`)
- **gates**: round 10 of the CON-046 pin gate mutation test: a boundary pair for every date and number compare, whitespace fixtures from all 29 isspace() characters, adopt RV9-02/RV9-10/RV9-11, state the eq-site claims as exit-equivalent only (CON-194) (`71b1952b22`)
- **release**: derive_release_facts.sh never puts a value read from the tracker back into SQL text (security review finding) (`ec58c0ae56`)
- **release**: v73.4 release preparation: the CM-KILLPG-PGID-GUARD regression fixed (7 sites), the PROVISIONAL badge rule case-insensitive, and a mechanical, resumable release cut under scripts/release/ (`a24f935c22`)
- **census**: kill the whole session on a timeout (not only the process group) and flag a ledger entry whose mutant is KILLED as STALE (CON-162 n1, n2) (`2249f21ae6`)
- **codegraph**: writer default patch set is the registry default, one source of truth (CON-211) (`7c65b2c7cd`)
- **gates**: round 9 of the CON-046 pin gate mutation test: withdraw three false equivalence claims, prove every equivalence under GNU and uutils date, adopt RV8-01/RV8-02 with Zs-padding and five-digit-year fixtures, mutate [ ] and [[ ]] compare operators (CON-146) (`9b9081a224`)
- **gates**: names_cm_gate_in_block takes the canon block file as an argument, so CM-GATE-ENV-READS-ALLOWLISTED no longer reports BLK read-before-assign (CON-144) (`77553d028e`)
- **full-suite**: CON-030 round 6 - near-markers refused, every guide-marker variant pinned, guide symlink and mode (review r5 F1-F3, F7-F10) (`bf455c236e`)
- **tracker**: restore the id history of the 17 vehicle items and append the 2e8cfb90 step (CON-033 review R5-F1) (`51805682a1`)
- **gates**: CON-046 structural round 8 - the pin gate reads no commit-graph, the round-7 reviewer probes and RV7-01..05 are adopted, member mutants are generated and each is killed or proven equivalent, date-crossing jobs are INCONCLUSIVE, the dynamic lint has a control needle (CON-146) (`420551e4c5`)
- **custody_sweep**: land of a stash whose tracked patch is empty but whose index (^2) holds staged content is refused for that index content, not as a stale backup; EP2V pins it, paired mutant EP2M (CON-146 round 6, review fsfix5 M1) (`e191cd05f7`)
- **fastcycle**: the RLIMIT_NPROC readers' comments state the real four-word boundary (two-word name, soft, hard; units not required) and test_host_guard_red pins it with 'Max processes 5 6' (CON-147 round 6, review fsfix5 M2, reviewer mutant H1) (`4c4409fce8`)
- **fastcycle**: host_guard's awk skips a "Max processes" line with fewer than four fields, as host_report does (CON-117 round 5) (`358c05e60f`)
- **validation**: meta_test_verification cleanup ignores HUP/INT/TERM before its rm; the regression test pins every decision point (CON-128 round 5) (`ec39df50ec`)
- **full-suite**: CON-030 round 5 - census markers as whole lines, failing maintenance commands, decode-first escaping, plan check in verify; adopt reviewer mutants RX1-RX8 (review r4 K1-K3, K9, K12, M1-M6) (`c74e3554f6`)
- **full-suite**: fc_require_items decision-leg matrix with one paired mutant per leg (MG10..MG15, reviewer R4-C/R4-H verbatim), a bare Go vendor/ stays FAIL, Go cases A9..A14 check the tree, guide rows, follow-ups CON-134/CON-135 (structural round 5, CON-122/CON-127) (`8873532cd5`)
- **review-record**: round-4 structural fix of the path-resolution class (R3-F1, R3-F2) (`e1dd9c6e46`)
- **full-suite**: fc_require_items proof of the error paths (MG7, MG8), both id columns examined (MG9), vehicle go fixtures A13/A14, guide env-extra row, follow-ups CON-129..133 (structural round 4, CON-122/CON-127) (`cba3abe7f7`)
- **gates**: the note paragraph of both anchor-wired gates ends only at a blank line or a real ATX heading, so a line such as "#1 ..." or "####### ..." under or above a note is pinned text (audit-3 re-audit R1) (`adbdd013e2`)
- **gates**: CM-PR-DELIVERY-ACCOUNT-NAME-FREE reads a 0, a 1 or a bar as a letter only inside a word that holds a letter, so a section number, a date, a serial or a shell || is no longer read as an account (audit 3 B2) (`a9784ca7fd`)
- **gates**: CM-PR-DELIVERY-ANCHOR-WIRED and CM-RELEASE-GATE-ANCHOR-WIRED pin each refinement note as its whole paragraph, so a sentence added on the line after or before a note with no blank line between fails its pin (audit 3 B1) (`e3a7e6b71c`)
- **gates**: CM-PR-DELIVERY-ACCOUNT-NAME-FREE sees the Cyrillic and Greek look-alikes and the Hangul and Braille fillers audit 2 found missed, reads a look-alike for i, l, 1, o or 0 through a skeleton form, and is BLIND on a NUL byte or an empty reviewer list (audit 2 F7) (`35af810daa`)
- **gates**: CM-PR-DELIVERY-ACCOUNT-NAME-FREE scans every file class the change added or changed, in the raw text and in a normalised form (look-alike letters, invisible characters, full-width forms), reads the assignee list too and can add every file changed since a commit (`78269020b4`)
- **constitution**: §11.4.297/§11.4.298 audit fixes: a merge needs a GO recorded for the merged head and a reviewed head that contains the remote base tip; branch deletion only after mirror parity; a first build stays BLOCKED-NO-BASELINE until the operator decides; load-bearing sentences and every gate-state cell pinned by the wired gates (`c0ab20555e`)
- **gates**: CM-MULTITRACK-ENGINE-IN-CONSTITUTION reports a python failure as one line file:line: message, not the traceback (review round 2, L3) (`bb833dfeb8`)
- **gates**: CM-MULTITRACK-ENGINE-IN-CONSTITUTION reads env's split-string forms and option clusters, and tests the VAR=value skip (review round 2, L2) (`39dcf5f7fe`)
- **gates**: CM-KILLPG-PGID-GUARD lists as excluded only what the scan would otherwise read: default and third-party prunes come first (review round 2, L4) (`7cef698665`)
- **gates**: CM-KILLPG-PGID-GUARD refuses, exit 2, a scan root that the default or third-party prune list matches (review round 2, M2) (`c10b129ef4`)
- **gates**: CM-KILLPG-PGID-GUARD resolves a symlinked --root with pwd -P instead of ending in SKIP, exit 0 (review round 2, M1) (`84af129db2`)
- **gitignore**: ignore the WAL sidecars of the tracked workable-items DB and remove the two that Auto-commit 844ab543 committed (anchor 11.4.95) (`ce1fde1785`)
- **full-suite**: Go units classified from their own go test output; cycle_report guard SKIPs only on proven absence (structural round 3, CON-122/CON-127) (`01eaa1e363`)
- **gates**: CM-MULTITRACK-ENGINE-IN-CONSTITUTION compiles a python-declaring script, reads env options that take an argument, matches python exactly, and exits 2 when no temp file can be made; its mutation test gains eight gate mutants and a strict expect_fail (review round 1 findings 3 to 6) (`627eb9678e`)
- **gates**: CM-KILLPG-PGID-GUARD --exclude may not prune the scan root or an ancestor, is taken literally, and may not empty the scan into a SKIP (review round 1 findings 1 and 2) (`a968ac8060`)
- **gates**: env-read allowlist rows for eval are pinned to one statement, not to the whole file (CON-113 F113-1) (`1b0b38130d`)
- **gates**: cm_killpg_pgid_guard.sh and its scope selftest pass the whole-file shellcheck rule of the review pre-check (23 findings and 2 unjustified disables stood at the base, 3 more came with --exclude) (`84fffdea3b`)
- **gates**: cm_multitrack_engine_in_constitution.sh passes the whole-file shellcheck rule of the review pre-check (CDPATH='' instead of CDPATH=) (`a19bbfa9c6`)
- **fastcycle/tests**: precheck_slicer C2a requires both the parse-error and the shellcheck leg (CON-099 F099-1) (`6ec2a72b2c`)
- **lumen/tests**: gen_lumenignore test stops when mktemp gives no directory (CON-089 F089-1) (`5c2433cd93`)
- **fastcycle/tests**: reopen_rate needle #2 reads the DB with python3 sqlite3 and finds the standalone DB (CON-121) (`785ad9870c`)
- **multitrack**: supervisor watch stops its sleep child on SIGTERM; wiring test counts orphans host-wide with a control (CON-120) (`9dc9130053`)
- **multitrack**: ruler suite keeps the device roster behind a symlinked path and passes on the members' SKIP reason (CON-109 F109-1..3) (`95ba891961`)
- **validation**: meta_test_verification.sh never changes the checked tree; mutation 2 is a gate that parses (CON-120) (`5b34751b0f`)
- **tests**: print a summary line last in test_metatest_per_mutant_red.sh (CON-112 round 3) (`aa7b4b3e6c`)
- **custody_sweep**: r22 separates every mutant axis; list both rename paths and quoted names (CON-108 round 3, CON-119) (`f7f945e0cf`)
- **fastcycle**: check_deps signal race and cost; cycle_report suites SKIP outside their consumer (CON-119) (`6435c2c30a`)
- **gates**: CM-KILLPG-PGID-GUARD takes an explicit --exclude <glob> flag; the ambient KILLPG_GUARD_EXCLUDE stays a guarded override (`3b08cd70fd`)
- **gates**: CM-MULTITRACK-ENGINE-IN-CONSTITUTION parses a python-declaring engine script with python's own grammar, not with sh -n (`0538f9e563`)
- **tests**: print the summary line last in limit_class r5i3 and custody_sweep r9 (CON-112 round 2) (`9a11524f29`)
- **host_report**: read the soft process limit from /proc/self/limits like host_guard (CON-109 round 2) (`184eb80d60`)
- **custody_sweep**: accept mixed-quoting diff headers, name the real refusal cause, test every header (CON-108 round 2) (`a9c23f9436`)
- **tests/layout**: round8 fixture copies .gitignore so the hook's __pycache__ does not dirty the fake submodule (CON-119) (`270e4867de`)
- **fastcycle/tests**: precheck_slicer_red matches the parse-error text case-insensitively, so dash's "Syntax error" counts (CON-099) (`19b8679535`)
- **lumen/tests**: an absent lumen binary is reported as a prerequisite FAIL, not as SKIP; guarded cleanup (CON-089) (`3e423d4387`)
- **skill_activation**: a live session no longer reads as dead under pipefail, so its claim is not reaped (CON-114) (`3f1c09349a`)
- **gates**: register the eval of cm_github_issues_source_anchor_wired.sh in the env-read allowlist (CON-113) (`a7fc8328f3`)
- **fastcycle/cycle**: restore select_sample's unparseable-history state lost by f77a7851 (CON-112) (`1113e3527b`)
- **fastcycle/tests**: supervisor unit test binds its spy socket by a relative name (CON-111) (`ee2c4261ac`)
- **multitrack**: persistent-launch test finds the live user bus under a clean environment; SKIP only when it is absent (CON-110) (`258b2bb351`)
- **multitrack**: the ruler suite finds its members on a standalone canon and no longer leaks RED_MODE into redpin (CON-109) (`c1881ae162`)
- **fastcycle/tests**: review_record_genuine.sh is POSIX again, so its three /bin/sh users run (CON-108) (`64c338e3fa`)
- **full-suite**: review round 2 for CON-108, CON-110, CON-111, CON-114 (Go preflight on scratch copies) (`49c1c1e76f`)
- **full-suite**: one governance reader, structured unit keys, one output escape (CON-030 round 4, review r3 H1 H2 H3 H6) (`87cd467e37`)
- **tests**: run gate_shard r3 mutant M3c inside a lib-shaped copy (CON-113) (`2aabb29876`)
- **tests**: print the summary line last in handoff i4, r9 and custody_sweep r17 (CON-112) (`fa712c729a`)
- **tests**: print RESULT with printf in fc_common_run_gate_reaped r6 so dash does not expand escapes (CON-111) (`af4924e24e`)
- **tests**: accept the Python 3.14 TypeError text in custody_sweep r6 (CON-110) (`090e6e68f1`)
- **host_guard**: read the soft process limit from /proc/self/limits (CON-109) (`6e66a766b2`)
- **custody_sweep**: build stash patches with git diff stash^1 stash, refuse bad headers (CON-108) (`94fb517aac`)
- **full-suite**: five root-caused suite failures, test-first (CON-108, CON-110, CON-111, CON-114; CON-109 operator question) (`5a8476e950`)
- **review-record**: round-3 fixes for CON-033 review round 2 (R2-F1..F5) (`70daed684f`)
- **gates**: CON-046 review round 6 (operator-extended budget) — class inventory of every guard with its own fixture and mutant (R5-1), adopt KNM1-KNM5/KNM9 and NM1-NM9, 44 own mutants; N-4 uses plumbing diff-index (textconv hole, R5-3); usage errors exit 2; residuals R5-4/R5-5 documented; follow-up registered as CON-083 (re-mint at landing) (`a0dd018914`)
- **full-suite**: structured quick identity and framed records, no in-band keys or sentinels (CON-030 round 3, section 11.4.276(E)(3), 11.4.292) (`f656734914`)
- **test**: install fixture upstream main is always the commit under test, in both layouts (review F8) (`553e6f505e`)
- **test**: superspec-exclusion test exits 77 when a submodule checkout is missing, never PASS on a vacuous zero (review F7) (`918082d727`)
- **test**: consumer-data guard finds its root in POSIX sh and checks the effective input path (review F1, F2, F9) (`c5dc2feba0`)
- **ownership**: wave 2 review round 3: dispatcher interactive routes run with timeout --foreground, real-pty dispatcher tests, RN1-RN3 killing legs, umask-honouring default mode, C02 lint advisory, follow-ups CON-072/CON-073 (sections 11.4.276, 11.4.289, 11.4.250, 11.4.202) (`eacec3dc32`)
- **full-suite**: three excluded notes named comment-only references as users (CON-031) (`cd1e55ee0f`)
- **gates**: CON-046 review round 5 — adopt the round-4 reviewer's killers K8-K14 and mutants RM8-RM14; a missing tree and a shallow superproject make the spent check refuse; refs/stash is no spender; HEAD is excluded only when the index is HEAD's tree; residual list widened; --range follow-up registered as CON-070 (section 11.4.276(D), 11.4.201(4), 11.4.201(1), 11.4.197) (`870ddf24b5`)
- **fastcycle**: capture_fc_timer_triplet refuses the stand-in-only override before the pre-build lookup (CON-065) (`322c25efca`)
- **full-suite**: manifest covers the 27 census files main lacked; honest notes for 13 excluded rows (CON-031) (`485c341dee`)
- **full-suite**: take submodule paths from git ls-files -s -z, not from the status text (CON-030 round 2, section 11.4.292, 11.4.276(C)) (`8dde551588`)
- **gates**: CON-046 review round 4 (structural) — one waiver-lifetime rule: a row binds to its base commit and waives one transition in one single-parent commit, spent by the first such commit on a ref; grafts off, string compares, python exit codes (section 11.4.276(E), 11.4.288(D), 11.4.201); CON-046 stays open (defensive hardening, 11.4.115(G)) (`93de0fef4f`)
- **ownership**: wave 2 review round 3: tty-only adopt-install, rollback rename-over-link with fchmod, pinned runner and reviewer mutants, lint gaps, docs, CON-050 note (sections 11.4.101, 11.4.276, 11.4.287, 11.4.54) (`6eecc96392`)
- **fastcycle**: fc_timer_run child signals on bash 5.3; sweep never reports success when it did not sweep; R4-C killed without podman (CON-033 round 2: I8, I5, I4) (`8be216448a`)
- **tests**: spell the @ alias at run time in the census mutation test, so the census does not flag its own leg (section 11.4.201(1)) (`74ec842e75`)
- **tests**: redpin round 2, census guard passes on its own committed tree, carrier-immune RED legs, wider detector (section 11.4.115, 11.4.196(D), 11.4.201(1), 11.4.276(D)) (`e2bc75106f`)
- **dispatch-stamp**: the merged tier-class check fails closed again; r7 matrix rows for its branches; silent invalid-regex probe; no project literals (CON-033 round 2: C1, I1, I2, I3) (`f21ae37c3c`)
- **test**: install fixture creates main from the bare HEAD when REPO has no local main (clone -b vehicle layouts) (`0b31e433c2`)
- **test**: install/test_detection native-alias oracle compared '' with ' ' when no accounts exist (trailing-space mismatch); normalise both (`220cd2a126`)
- **tests**: pin RED artifacts of five multitrack guards to the pre-fix commit e60cbde (redpin class, section 11.4.115, 11.4.224, 11.4.292(E)) (`2ca4d1b47f`)
- **test**: batch_bisect_r3 escape probes assumed a 4-level-deep TMPDIR; use enough ../ to reach /tmp from any depth (was NOT ok C3 under a deep TMPDIR, now 8/8) (`7cab83287d`)
- **tests**: the round-2 test additions pass the gate they test (quote-safe git helper, literal printf format, D5 comment no longer parsed as a directive) (section 11.4.276(G)) (`a5c5df300c`)
- **gates**: CON-043 round 2, a list path that is not a regular file (/dev/null) means no list, not BLIND (section 11.4.201(1)) (`f8a45dba0e`)
- **gates**: CON-046 review round 3 (structural) — single-commit waiver bound to (path,old,new) with a capped expiry, forward-first decision table, checked index read, locale-independent authoriser check, consumer item key (section 11.4.288(D), 11.4.276(E)); CON-046 stays open (defensive hardening, 11.4.115(G)) (`0b79d0c0d4`)
- **precheck**: derive the shellcheck dialect from the shell= directive and the extension; tests for co-pack, test mode and binding checks (review round 2, section 11.4.276(G)) (`4cd886e6db`)
- **gates**: CON-043 fix round 2, pinned RED gates, SKIP before rule 3, owning-repo blob id, strict list parser (section 11.4.245, 11.4.276(G)) (`360e9752d5`)
- **full-suite**: read a submodule path with a space or TAB whole (CON-030, section 11.4.292) (`da9d4253c4`)
- **gates**: census region owner checks variable assignment before whole-line nonjq/file (review F1), W1/W2/G1-G5 cases kill RM8/RM14, CON-047 KNOWN-FAIL pinned to its signature (11.4.201, 11.4.224) (`bc788b7756`)
- **tests**: precheck gate tests hermetic (scratch copies carry precheck_common.py; commit-tree uses explicit identity) (section 11.4.102, 11.4.224) (`8ad0e53942`)
- **gates**: CON-046 review round 2 — worktree env, ancestry rc, strict expiry, index-staged waiver w/ committer+item checks, -z/pwd -P, layout SKIP, WARN on diverged, +21-mutant paired test (section 11.4.288(D)); CON-046 stays open (defensive hardening, 11.4.115(G)) (`2fbbf3d397`)
- **tests**: make the cm_jev_detection env-override matrix case hermetic (CON-023, section 11.4.292) (`ef18feadcb`)
- **config**: allowlist the fixed-case eval rows of the 11.4.294/295 anchor gates (indirect-mechanism, same reason as sibling rows) (`c73298af0f`)
- **gates**: env census keeps the jq env check armed when region ownership is undecidable (CON-015, CON-016) (`e37aa4bde4`)
- **submodules**: restore containers pin to 5ea870a (auto-commit 724d818 regressed it to 22b4970, an ancestor; section 11.4.288(D)) (`84084a2094`)
- **extensions**: ownership wave 1 review fixes F1-F5 (rollback unlinks only ours rows and is atomic, backup dir ignored, usage errors, mutant killers) (`2ad4d66a17`)
- **constitution**: restore the nested containers and llmctl gitlinks to their fetchable remote tips (`179240185f`)
- **multitrack**: agent-label byte-exact path captures, class R7-1..R7-5 (fixer round 8, operator-authorised extra round) (`a06becfaad`)
- **label-sync,codegraph**: agent's own 127 after a forwarded signal is kept; delay seams bounded; resync waits for the index run (`67b9a00667`)
- **full_suite**: review r5 R5-1 identity re-checked before every unit and at the end, R5-2 symlinked roster/lock refused, M4 M7 pinned, operator roster (round 6) (`d4dfe7bd78`)
- **fastcycle**: ATM-1220 round 4 -- close review r3 B1-B3 as classes (PIPE before DEGRADED write, QUIT kept trapped to exec, degraded-env row, mutants registered) (`966b7b49cd`)
- **lib**: third-party prune requires the module git dir when one exists (r4 K1 class: a foreign directory made to look like the recorded checkout) (`b8c310b3b0`)
- **label-sync**: agent-run wrapper returns the agent's own status when a handler interrupts wait (rc 138 race); spawn-window oracle no longer counts wrapper time (`5c91a9eade`)
- **fastcycle**: ATM-1220 block stop signals in the caller's bash before the exec into the supervisor (R7N6SWEEP lost-SIGINT root cause) (`76ac981c87`)
- **gates**: env census reports a jq env dump only for quoted text that is jq code (`b7e944cfbe`)
- **full_suite**: review r4 F1 + own mutants O2 O5 O7 O9 + F3 F4 F5 F6 F9 F10 (round 5) (`46015f5372`)
- **extensions**: speckit-bridge review follow-ups N1-N5 (relative SUPERSPEC_FROM test, exact L2 probe assertion, nonce-gated reduced seam, abs_local_source warnings, network-absent fixture-build classifier) (`45639d2259`)
- **multitrack**: jvm-daemons RED reads a derived pre-fix pattern and stubs the live-PID seams (was rc 94 / blind) (`1bb7a175bd`)
- **codegraph**: route codegraph_update_and_resync.sh through codegraph_safe.sh, stop masking failure (`863bfdbbf2`)
- **gates**: killpg scope round 4 — pin every level by directory fd (H1 TOCTOU class) + H2 snapshot fixtures (`a36fbd4e32`)
- **multitrack**: agent-label installer/generator path-resolution class R6-1..R6-3 (fixer round 7) (`fb552b38ff`)
- **full_suite**: review r3 P1-P11 (structural summary parser, excluded audit + lock, discarded-status members run alone, PASS-FULL-WITH-KNOWN, topology preflight, js/bats/smoke census) (`f81f41d59a`)
- **lib**: third-party prune reads the worktree manifest by ONE bounded no-follow non-blocking open; git and the reader are time bounded (`a412184f1e`)
- **full-suite**: a passing single-check line is not a summary (false FAIL on sol02) (`873db6fde2`)
- **full-suite**: round-3 fixes N1-N13 (structural membership, complete census, hash-chained results, honest labels) (`ae4050caca`)
- **fastcycle**: carry review r1 findings F1-F7 (std-fd repair before ctypes + CLOEXEC, anchor-drift census, RV1/RV3 tests, HUP-ignored SKIP, uid SKIP cause) (`aab700b513`)
- **lib**: third-party prune parses only worktree bytes that hash to the stage-0 100644 index entry; git runs under env -i (`e49fc5877c`)
- **full-suite**: review r1 findings F1-F15 for the full-suite runner (`d9e64c7f78`)
- **lib**: third-party prune reads manifest marks from the index blob and refuses skip-worktree / assume-unchanged entries (`c092c6c839`)
- **extensions**: speckit-bridge review follow-ups F1-F8 (rm scope + rc1/[] + relative-input tests, relative local --superb-from, relative SPECIFY_BIN in validator, probe honours SPECIFY_BIN, live-fixture build failure FAILs) (`745a95eee9`)
- **fastcycle**: T048 round-3 STRUCTURAL baseline redesign — single supervisor (subreaper, PDEATHSIG chain, pidfd signalling, CLOEXEC locks, ledger cleanup) replacing trap/token/proc-scan stop machinery; stop-matrix test; V4R3-1..14 closed (`45749432f5`)

### Documentation (144)

- **continuation**: revision 4 after the 2026-11-17 merge-all wave (state, owed list; README badge row recomputed, unchanged) (`28fb5cbc4e`)
- **qa**: CON-521 round-10 evidence directory from the round-10 bundle head 8d575f49 (`81012c287a`)
- **qa**: round-5 double-run evidence and SHA256SUMS for the CON-402 fallout (PROVISIONAL) (`23bedfa2e5`)
- **qa**: CON-456 round 6 gate results at head 58739150 (PROVISIONAL) (`41f7fa0ab6`)
- **qa**: CON-456 round 6, keep mutant definitions out of the full-suite census (PROVISIONAL) (`58739150a2`)
- **guide**: sync the full-suite runner guide census block for the new differential test (CON-450 round 5; PROVISIONAL) (`e1053b962b`)
- **qa**: round-5 evidence, follow-ups and tracker notes for the CON-402 fallout (PROVISIONAL) (`7c86e7e3c4`)
- **qa**: CON-456 round 6 evidence, tracker note, CHANGELOG, r5 README correction (PROVISIONAL, gate-logic/host-only) (`26eec8ed9c`)
- **full-suite**: regenerate the guide census after the main merge (CON-519, PROVISIONAL) (`f4c63c2e8a`)
- **qa**: CON-402 fallout round 4 README: describe the double-run evidence (PROVISIONAL) (`e3c5a5589b`)
- **qa**: CON-402 fallout round 4 double-run evidence (gates and ten suites twice, normalised run 1 == run 2; PROVISIONAL) (`786efbb08d`)
- **qa**: round-4 evidence for the CON-402 fallout (class instrument, RED/GREEN, history note, follow-ups; PROVISIONAL) (`6a78f72844`)
- **tracker**: CON-251 history note for the CON-402 fallout vehicle (R3-6; no history rewrite; PROVISIONAL) (`2d3b92ba56`)
- **qa**: CON-456 round 5 evidence and CHANGELOG entry (PROVISIONAL, gate-logic/host-only) (`47244803c7`)
- **qa**: round-13 fresh-clone census and git-env run; correct the equivalent-mutant note (`a3ae8f9678`)
- **qa**: round-3 double-run evidence for the CON-402 fallout (PROVISIONAL) (`652dd9af0e`)
- **qa**: round-13 evidence pack for sync-all-upstreams (PROVISIONAL) (`93b70b3db3`)
- **qa**: CON-456 round 4 post-commit manifest census (966 files, PASS) (`94c95d831d`)
- **qa**: r9 evidence: second suite run, gates, merge test (CON-521; PROVISIONAL) (`ea667a9dff`)
- **jev**: round-14 pack: gate runs 4 and 5 on the fix commit (identical, every check rc=0) (`24a1769092`)
- **jev**: round-14 pack: diagram source as Markdown (git-env census FAIL on c67876a4); gates census step shows reasons (`5af9e126e5`)
- **jev**: round-14 evidence pack (two final passes SAME, mutant chain, gates twice; PROVISIONAL) (`c67876a4a3`)
- **qa**: CON-456 round-3 evidence (PROVISIONAL) (`c27b123db0`)
- **tracker-intake**: round-11 evidence pack README and checksums (PROVISIONAL) (`a92573c4df`)
- **qa**: CON-046 round 14 run evidence: targeted runs, normalised log hashes, keep-green on the merged head (PROVISIONAL) (`eb672ba755`)
- **qa**: CON-456 round-2 evidence on the merge commit (PROVISIONAL) (`e44b74d143`)
- **pvl**: CON-PENDINGpvl8 r8 evidence note renamed to .txt (git-env census closed-world extension list; PROVISIONAL) (`529d8903bc`)
- **pvl**: CON-PENDINGpvl8 r8 evidence and README (review r7 F1-F10; PROVISIONAL) (`a9650d4055`)
- **tracker**: file CON-510, test_io_trace_build_map_r6_regression.sh fails on this host because unshare cannot write uid_map (section 11.4.214 deduped) (`60177435e2`)
- **tracker**: file the live host inventory findings as CON-506 to CON-509; link the repository-move finding to CON-503 (section 11.4.214) (`d9943fccdc`)
- **tracker**: file the PR-delivery round-3 review follow-ups as CON-499 to CON-505 (section 11.4.214 deduped) (`6f7bcb7151`)
- **tracker**: file the fastcycle (fc097) review and author follow-ups as CON-487 to CON-495; link six existing items (section 11.4.214) (`955ec596ab`)
- **tracker**: file CON-486, eight squashed vehicle landings since v73.3 leave the reviewed heads off main (operator decision open) (`a907afeee8`)
- **tracker**: file the CON-479 review follow-ups as CON-480 to CON-485 (PROVISIONAL) (`3e5e7e7d4e`)
- **qa**: sync-all-upstreams review round 11 evidence pack (PROVISIONAL) (`516207f2e3`)
- **qa**: CON-423 r5 evidence: two full runs compared, harness outputs, mutants, real-database verdicts (PROVISIONAL) (`7967fbdf62`)
- **tracker**: file the CON-435 review follow-ups (CON-454 to CON-459), the 16 parked class D refs (CON-460 to CON-475) and the 3 parked guard vehicles (CON-476 to CON-478) for v73.5; correct the stale CON-435 text (review F7) (PROVISIONAL) (`1dfbb4d19b`)
- **qa**: round-3 evidence for the pull-request delivery vehicle (PROVISIONAL) (`8d86c8ef15`)
- **tracker**: schedule real verification jobs for 27 Ready-for-testing items; CON-190 and CON-191 back to In progress (PROVISIONAL) (`ce8e78cd39`)
- **tracker**: file the drift-seam review follow-ups and the 2026-11-16 audit items as CON-443 to CON-452; link F4/F5/F6 to CON-251/CON-144/CON-379 (PROVISIONAL) (`ce3dfaea5a`)
- **qa**: CON-423 r5 class definition and closed grammar, written before the code (PROVISIONAL) (`652023e865`)
- **tracker**: file the CON-425 review follow-ups as CON-435 to CON-442; CON-425 stays In progress (PROVISIONAL) (`cb7008c4e3`)
- **tracker**: file the CON-423 secscan review follow-ups as CON-425 to CON-434; CON-423 In progress (PROVISIONAL) (`cc51c3200e`)
- **delivery**: declare pull-request delivery (§11.4.297) for this repository, landing guide, tracker CON-423/CON-424 (PROVISIONAL) (`5e70468230`)
- **tracker**: CON-423 review r1 remediation record (r2 evidence, CON-423 and CON-427 text, state sha256) (`357e837db7`)
- **tracker**: CON-423 to Ready for testing with its evidence (docs/qa/rehearsal_v73_4_fix) (`5e623b36d4`)
- **tracker**: file the v73.4 rehearsal follow-ups CON-424..CON-427 (D7, D8, D11, engine description coupling) (`50043a16fb`)
- **tracker**: file the v73.4 rehearsal tooling defects D2-D5, D9, D10 as CON-423 (In progress) (`23401e49e7`)
- **tracker**: file the glpre+reltpl review follow-ups as CON-418 to CON-422, link them from CON-416 and CON-417 (PROVISIONAL) (`09d3ad2f55`)
- **tracker**: file the CON-412 multiforge review follow-ups as CON-413 to CON-415, link N1 to CON-407 (PROVISIONAL) (`65ebc17977`)
- **CON-046**: round 13 evidence; targeted set six times byte-identical on eb3dc44d; tracker note through the engine (PROVISIONAL) (`22c07d7b86`)
- **qa**: sync-all-upstreams round 10 post-merge evidence (PROVISIONAL) (`afebfbd311`)
- **jev**: round 11 evidence, R11-11 (kills W07), CHANGELOG, §11.4.291 refinement note, governance guide (PROVISIONAL) (`a1eeb0d7c1`)
- **tracker**: file the CON-402 review follow-ups as CON-403 to CON-410 and mint CON-411 for the manifest/sonarqube vehicle (PROVISIONAL) (`f67d926cb4`)
- **CON-046**: round 12 evidence, targeted set three times, full screens 1 and 2, census, N1 locale finding (review r11 F1-F5; PROVISIONAL) (`c9b0de3539`)
- **jev**: round-10 evidence checksums (census.md re-hashed; round3/README line updated after the R9-8 edit) (`4f57924acd`)
- **tracker**: file wave 2 of the approved follow-ups as CON-388 to CON-400 (13 items, Queued) (`bcac0882d3`)
- **tracker**: file the approved follow-up wave as CON-315 to CON-387 (73 items, Queued) (`2031bc05a3`)
- **qa**: sync-all-upstreams round-8 evidence after merging origin/main (PROVISIONAL) (`3e5b1a3c46`)
- **qa**: round-7 sync-upstreams evidence (RED, class inventory, mutants, 3x suites; PROVISIONAL) (`baa88df895`)
- **CON-046**: round 11, three full screens on one day (2026-11-14) on head 0aaf3f95 (`ce13948327`)
- **sync**: SYNC-R5-OPEN-5 names the suite that timed out for each mutant (M70 hardening, M73 faults; PROVISIONAL) (`53d4f58e1a`)
- **sync**: record SYNC-R5-OPEN-5 (timeout-only kills of M70/M73, a leaked mutant engine under timeout without -k; PROVISIONAL) (`7298fc818f`)
- **jev**: round-7 evidence pack and CHANGELOG entry (CON-299 S3/S4) (`c811d0cdba`)
- **jev**: FAQ question 23 correction, the capacity source is vendored (revision 5) (`26893670f3`)
- **jev**: round-6 evidence pack and CHANGELOG entry (31 mutants: 29 killed, 2 proven equivalent, 0 survivors; RED 96 / 87 on the round-5 producer, GREEN 183 / 0 twice; run_all ran 36 failed 0 in both passes), two factual canon notes on §11.4.282 and §11.4.291 flagged for the independent review, the round-5 shellcheck claim corrected (`eb29803b0d`)
- **jev**: round-5 evidence pack and CHANGELOG entry (19 fixer mutants: 18 killed, 1 equivalent with probe evidence), the operator home path removed from the evidence pack (N2), the round-4 claim about every TAB read corrected, disposal docs use the real unit states, final run_all ran 35 failed 0 (`5a9e72be20`)
- **jev**: round-4 evidence pack and CHANGELOG entry (R3-1 to R3-4, Y2/Y7/Y11, 20 fixer mutants: 18 killed, 2 equivalent), the round-3 mutant count corrected to 42 (X11b), final run_all ran 34 failed 0 (`da7d97daf3`)
- **jev**: round-3 evidence pack, CHANGELOG entry, Constitution.md Last modified at the real UTC time, full-suite manifest row and guide census for the new test (review R2-4, R2-7 note, CON-299) (`1c9277b987`)
- **tracker**: register CON-299..CON-333 (tracker intake 2026-11-12) and restore the CON-046 description through the engine (`1a3073229c`)
- **tracker**: register the README-link review follow-ups F1 to F4 as CON-269 to CON-272 (Task, Queued, Low) (`f25acdeeb1`)
- **tracker**: CON-194 and CON-046 round-10 notes through the engine; three full screens pending at handback (CON-194) (`e6ca0f1bf7`)
- **readme**: set the README Last modified field to the real UTC time of this commit (2026-11-11T15:49:59Z); the earlier value was a placeholder (`4436af825e`)
- **readme**: link the 2026-11-11 relayed operator-decisions record from the Contents table (§11.4.212) (`c0223046ce`)
- **tracker**: CON-216..CON-220, CON-222..CON-224 Ready for testing (provisional), with reproduction and investigation states and evidence (`6f82645144`)
- **tracker,qa**: CON-235 and CON-236 to In progress with reproduction and investigation records and RED/GREEN evidence (CON-235, CON-236) (`bbf3613b68`)
- **qa**: CON-046 round 10 RED/GREEN and reviewer-mutant evidence (CON-194) (`8caefe6a7f`)
- **decisions**: record the relayed operator decisions of 2026-11-11 and apply them to the tracker (`5fd6163e7c`)
- **tracker,guide**: land fu_c review follow-ups (CON-186, CON-188..191); register CON-235, CON-236 (`24bdca7824`)
- **tracker**: CON-211 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) after review GO-with-follow-ups; register follow-ups CON-213 (M1 CON-172 link, operator decision UNCONFIRMED), CON-214 (M2 stale line citations), CON-215 (M3 empty CG_SAFE_PATCHES test + R4 mutant, nits N1-N3) (`1ba493f215`)
- **tracker**: CON-189..191 to Ready for testing (PROVISIONAL-DONE, section 11.4.290); CON-187 cites the tracked round-3 inputs (`a3ad6f4e87`)
- **qa**: resolve1 proposal header says applied in e6b16598 (CON-191) (`c57a00e841`)
- **guide**: runner guide acceptance paragraph per commit, no unsupported instance label, current 55-row lock, full enforcement list (CON-190) (`4318bd3ed0`)
- **tracker**: CON-159, CON-160, CON-161, CON-162 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) with reproduction and investigation records and evidence (`bdf7a1355a`)
- **census**: the decision-mutant census covers the decision points its closed operator list matches, not every decision point; guard test and CON-158 tracker text reworded (CON-159) (`e51a86867c`)
- **tracker**: CON-144 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) after review GO-with-follow-ups; register follow-ups CON-192 (census CLI --help) and CON-193 (guard M1 label) (`fc57ad0c69`)
- **tracker**: CON-144 reproduction and investigation records, fix note and evidence file (reproduced on 27dcf518, 9cd7cacd, 64ac151d; root cause found with evidence) (`9a4ea1012e`)
- **tracker**: register the fixu follow-ups review findings CON-189..CON-191 and keep the review record (GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit) (`64ac151de0`)
- **tracker**: register the fsfix6 review follow-ups CON-159..CON-162 and keep the review record (GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit) (`27dcf518ab`)
- **tracker**: CON-030 round 6 under the standing operator decision; register the self-test flake as CON-149 (review r5 F5, F11) (`5c74068ef0`)
- **qa**: CON-046 round 8 full-run evidence (three green runs on 5834ce3d) and tracker notes (CON-146) (`eca2f4f191`)
- **tracker**: round-6 records for CON-146/147/158 (operator decision "Keep running rounds until GO is reached!", merge 4003395b, map CON-116..128 -> CON-146..158), round-6 evidence file (`e4fd10b082`)
- **qa**: CON-030 round 5 author report (findings, id map, RED/GREEN, mutation runs, honest limits) (`dc12760730`)
- **tracker**: re-apply CON-030 round 5 on main 2e8cfb90; re-mint CON-116/117/118 as CON-146/147/148 (review r4 K6, section 11.4.214) (`baacd4fcab`)
- **tracker**: round-5 records for CON-116/117/128, re-mint aliases for CON-116..128, CON-128 states (F4, F5, F6) (`a7d4369e8d`)
- **tracker**: CON-030 round 5 - record the operator decision to run past R_max, In progress, re-apply the round-4 states; re-add CON-070; re-mint CON-108 -> CON-116 and CON-109 -> CON-117; register review r4 K4 as CON-118; add the round-5 class sweep (review r4 K4, K6, K11) (`ede6686e9b`)
- **tracker**: land the fixu review records and register the landing follow-ups CON-140..CON-145 (fixu landing) (`2e8cfb902d`)
- **qa**: commit the CON-030 round-4 author report (mutation results filled from the author's logs), the widened class sweep, the CON-109 tracker entry, and review r4 (review r4 K7) (`a14824bd80`)
- **tracker**: CON-033 vehicle items re-minted at the live next free ids (CON-116..CON-131) plus CON-132 for round 4 (`55cb0d35f2`)
- **qa**: CON-033 review rounds 2-3 and the round-4 equivalence differential; G-T-DOT#1 and two wrong equivalence reasons withdrawn (R3-F1, R3-F5) (`73b1704ba2`)
- **changelog**: the follow-up entry records the re-audit of 4738d01d (NO-GO, R1 fixed by adbdd013, BW1 covered by 78bd4adb), the counts measured on 78bd4adb, and the wider over-report of short accounts that hold an i or an l (ATM-1809) (`2103188709`)
- **changelog**: the follow-up entry states how the series was applied and delivered, records audit 3 (NO-GO, B1 and B2 fixed) and its open follow-ups, and corrects the stale status sentences of the PR-5 entry with a pointer (ATM-1809) (`4738d01dad`)
- **changelog**: the unreleased entry of the audit-2 follow-ups of §11.4.297 / §11.4.298 (F1, F7, F10, F11, F12) with the counts measured on the F1 commit, and a correction to the entry of the §11.4.297 / §11.4.298 pull request (audit 2 ran; "complete" is no longer claimed) (`e0046ef649`)
- **constitution**: §11.4.297 says one open pull request per task id at a time, keeps a submodule task branch past a delete-at-merge option, states that a reported reviewer refusal meets merge condition (c), and its mirror headline and (C) summary name the GO and the configured approvals (audit 2 F12) (`01a787e3f9`)
- **constitution**: the §11.4.288 refinement note and point (A.2) of §11.4.297 state the two waits the merge-as-landing admits against the "no approval wait" of §11.4.288(B)(1): a configured required approval and, under a human merge gate, the human merger (audit 2 F11) (`dc1729fb4e`)
- **constitution**: §11.4.297(E)(3) and the §11.4.293 refinement note state that filing a tool-written ledger row under `generated-regeneration` is an interpretation of §11.4.293(A)(4), not an amendment, and bound it to rows tooling writes to a listed path (audit 2 F10) (`49f38f607b`)
- **changelog**: the unreleased §11.4.297 / §11.4.298 entry lists the fixes of the independent audit of 3220f22d (NO-GO), the merge of the moved upstream main and the counts measured on this tip; the entry of PR 4 no longer names an account (`4076904d6e`)
- **changelog**: unreleased entry for §11.4.297 pull-request delivery (author-agent self-review and merge unless a human merge gate) and §11.4.298 release gate per product: what changed, the stated amendment points of §11.4.288 and §11.4.293(F), verified counts with their controls, what is not verified (`3220f22d47`)
- **changelog**: unreleased entry for the hardening of test_guard_work_track_binding.sh after the review of PR 3, with the factual corrections to the PR 3 entry (`acea9474a5`)
- **changelog**: unreleased entry for the test_guard_work_track_binding.sh TMPDIR fix: red and green counts, five paired mutants, what is not verified (`111e988f48`)
- **changelog**: unreleased entry for the ATM-1809 gate follow-ups (review round 2): per-finding changes, RED and GREEN counts, the Auto-commit root cause with its UNCONFIRMED part (`0b8916948a`)
- **tracker**: fixu round 3 follow-ups CON-124..CON-131, CON-099 note (`5dc6097efd`)
- **changelog**: record independent review round 1 (NO-GO) on the unreleased gate-fix entry, the findings addressed, the counts before and after, the pre-check pack finding, and that round 2 is pending (`7c7943bf7a`)
- **tracker**: fixu round 2 states, notes and new items CON-120..CON-123 (`351fe27726`)
- **changelog**: record the whole-file shellcheck cleanup of the four gate scripts and its pre-check result in the unreleased gate-fix entry (`0558905243`)
- **fastcycle/tests**: mutation-anchor census names the suites it does not cover (CON-112 F112-1) (`74f1f12811`)
- **fastcycle/tests**: review_record_genuine.sh is dash/busybox compatible, not POSIX (CON-108 N108-1) (`e3226527af`)
- **tracker**: round-3 records for CON-108/109/112/118/119, register CON-120 (`f254fe3d66`)
- **changelog**: unreleased entry for the two gate fixes (engine parseability reads a python-declaring script as python; killpg gate gets a printed --exclude flag) (`dda81124c3`)
- **tracker**: round-2 records for CON-108/109/112, register CON-114..CON-119 (`c9f2dd95c7`)
- **tracker**: register CON-115..CON-118, default-tier units reproduced but not fixed in this vehicle (`7b51c4bfbd`)
- **tracker**: CON-030 round 4 states, re-add CON-070, register H4 as CON-108; add review r3 and its H4 driver (`6a64583129`)
- **tracker**: register CON-108..CON-113 full-suite failure defects (`a90b7b3cac`)
- **gates**: CON-046 round 6 — the gate header states that waiver rows whose first field starts with '#' are comments (pinned by fixture WCOMMENT) (`349f9a124b`)
- **tracker**: re-mint CON-070 (CON-030 class follow-up, parent CON-030) and record CON-030's reproduction and investigation states (review r2 L1, L3, L4, G9; section 11.4.276(C), 11.4.292, 11.4.294) (`34f62dbfbb`)
- **continuation**: revision 3, state as of 2026-11-05 evening (`9eea89391a`)
- **tracker**: register the manifest-triage round-1 follow-ups CON-100..CON-109 (review F3, F10, F11, F12, F13, inventory A-D; section 11.4.202, 11.4.276(G.2)) (`2dc6c55371`)
- **tracker**: re-mint the redpin items as CON-071/CON-072, register round-2 follow-ups CON-073..CON-082 (review R1, R2-1, R2-7; section 11.4.54, 11.4.202, 11.4.276(G.2), 11.4.292) (`efe2cc6c01`)
- **tracker**: register CON-070, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202) (`fc7e114f7f`)
- **tracker**: re-mint the CON-031 items as CON-070..CON-073 after the main merge, with in-repo reproduction evidence (section 11.4.202, 11.4.292, 11.4.294) (`35e8d53f5d`)
- **tracker**: re-register CON-033 round-2 follow-ups as CON-070..CON-075 on main's tracker (section 11.4.202, 11.4.197) (`dd8bd9ca4a`)
- **tracker**: register CON-033 round-2 follow-ups CON-064..CON-069 (section 11.4.202, 11.4.197) (`503539527d`)
- **tracker**: register CON-064..CON-067 from the CON-031 excluded-list investigation (section 11.4.202, 11.4.292) (`e581a31284`)
- **tracker**: register CON-064, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202) (`805952e5fe`)
- **tracker**: register CON-064 (dash 'shift' on an empty list in multitrack_sessions.sh) and CON-065 (vendor the RB-05 mock) from the redpin round-1 review (section 11.4.202, 11.4.276(G.2)) (`ce775c9077`)
- **tracker**: register atm1217-base round-2 follow-ups CON-055..CON-063 (section 11.4.276(G.2), 11.4.202) (`7f7239547e`)
- **tracker**: CON-043 PROVISIONAL-DONE, CON-023 provisional, register follow-ups CON-049..CON-054, CHANGELOG f8a45db rule, CONTINUATION baseline 0 (section 11.4.290, 11.4.276(G.2), 11.4.202) (`eabcfe0435`)
- **tracker**: CON-047 durable corpus citation (bundle of 94a1d28), residual shapes from review rounds 2-3, reproduction record reproduced-host-fixture with in-repo evidence (review F4, F8, N4; 11.4.197, 11.4.214, 11.4.292, 11.4.294) (`2e5f35218a`)
- **gates**: CON-044 round 2, truthful basis-line rationale (llmctl uses it, 115 lines), order basis-above-oracle, kill fixtures for RM1/RM2 (section 11.4.245, 11.4.6) (`8e496db76b`)
- **gates**: CON-044 document that the '# basis:' line is not enforced by the oracle gate, pin it with mutation tests (section 11.4.245, 11.4.6) (`a3f7527773`)
- **continuation**: rev 2, reboot resume point with unlanded wip branches (section 12.10, 11.4.131) (`feacc5073e`)
- **tracker**: register 13 owed follow-ups as workable items CON-034..CON-046 (section 11.4.202, 11.4.93) (`cb31e32a1a`)
- **continuation**: resume file for host reboot, state main 1644f06, unlanded vehicles, owed work (section 12.10, 11.4.131) (`c0aef49a90`)
- **tracker**: register 33 minor-class review follow-ups as workable items CON-001..CON-033 (section 11.4.276(G.2), 11.4.202) (`5144aedd55`)

### Tests (86)

- **custody-r15**: write the vector record in the process that runs the tool (CON-451 round 5; reviewer mutant RC1; PROVISIONAL) (`3c10fe101b`)
- **workable-items**: fence mask case, shorter run does not close (CON-456 round 6, PROVISIONAL) (`b51cb89122`)
- **workable-items**: CON-456 round 6 RED tests, fenced owned-looking lines, reviewer mutants RV4/RV6/RV9/RV10, CRLF (PROVISIONAL) (`d607b405a3`)
- **custody-r15**: record the vector in the process that runs the case (CON-451; R3-4; PROVISIONAL) (`6cddda78fc`)
- **workable-items**: pin update's block-record check (CON-456 round 5 mutant OM11, PROVISIONAL) (`c68d859903`)
- **custody-r15**: both ME1 legs read one vector and assert it in the child (R2-6; PROVISIONAL) (`88fcff7548`)
- **review_record**: record the TMPDIR topology class in the kill ledger and refuse non-owner-only ledgers (review F4-A; PROVISIONAL) (`623626498f`)
- **git-env layers**: a fresh victim per layer measurement plus a polarity control (review F23-A, F23-B, F23-C; PROVISIONAL) (`c250c1d071`)
- **jev**: round-14 sweep as three heavy entries, first-run account corrected (nine cells), row R14-7 (M9) (`46e4c893b4`)
- **review_record**: regenerate the sub-clause kill ledger after CON-402 (audit F4; 345 rows, control GREEN 460 checks across 13 suites, no skipped legs; PROVISIONAL) (`1f0dea793b`)
- **release**: fast-forward landing path and PR candidate-moved cases; evidence and tracker for CON-443/CON-444 (PROVISIONAL) (`f1b6c351ed`)
- **constitution-cmd**: judge each mutation shard by its summary line and check its selection count (`4bdad273f2`)
- **constitution-cmd**: run the mutation test as four full-suite shards under the 900 s unit limit (`9203f677d1`)
- **sync**: kill AB08 (multi-line symbolic-ref answer outside refs/heads/ is malformed); close the layout file (round 11; PROVISIONAL) (`e1e4d10c09`)
- **CON-046**: site-lint control needle 3 accepts a lettered row id (PROVISIONAL) (`21d726bcbc`)
- **gates**: CON-046 round 12, one killer per NFC call of the authoriser normalisation, reviewer mutants RVR11-01..07 adopted verbatim, NORM member kind (review r11 F1; PROVISIONAL) (`892aa4ea05`)
- **jev**: P72 host rows name the host row itself (CT04); P90 header states its round-6 result (`0685ab3149`)
- **jev**: P90 mutant row (NM07), bounded waits, contract-phrase P72 needles (NM14) (`d62b42acdd`)
- **jev**: P89 header states what it does on the round-6 producer (`365f87dd56`)
- **jev**: P89 kills mutant NM02 (an acquire's own reap after its capacity read) (`735d0069e1`)
- **jev**: S9 unterminated-quote cases (a hook whose command does not parse never runs the gate), kills the round-4 mutant Z11 (`ec55c799cc`)
- **gates**: pin mutation test treats a resource failure as INCONCLUSIVE and pins the clock to one injected instant (CON-046 r11, screen-3 follow-up) (`a8c2570755`)
- **jev**: kill the round-3 survivors X10, N11 and N13 (degraded join event, capacity refused at its own check, write_placement event guard); shellcheck directives in two new test blocks (`3000a3726e`)
- **jev**: self-test of the run_all fixture-server leak detector with a control needle (review R2-6, X19); t4_gate.sh SC2164 (`7f3ef9aeca`)
- **jev**: the settings resolver consults a non-default SHARED_DIR (kills the mutant that ignores it), with a control (CON-299) (`c24891972e`)
- **gates**: NULROW (d) uses a 10-day expiry, so conf-nul-unchecked shows its fail-open direction (the three screens on ea84d591: I036b need fo, observed ch) (CON-280) (`f1b82af2d6`)
- **gates**: CONFKEYNEAR gives the item_prefix arm a 10-day expiry and its own honoured exact key, so a near miss is refused only because the key is unknown (itemkey-prefix survived on the merged head) (CON-280) (`ea84d59142`)
- **review_record**: regenerate the sub-clause kill ledger on the round-7 tree (345 rows, 0 unlisted survivors, control GREEN 460 checks across 13 suites) (`76584909e1`)
- **consumer_required**: a skipped L29 leg reaches the verdict (exit 77, counted), the override is announced, RV-C pinned (CON-222..CON-224) (`232f5c4228`)
- **census**: pin kill_session refusals, the STALE wiring of main(), KILLED-TIMEOUT staleness and the docstring scope (CON-217..CON-220) (`1c6c4f375f`)
- **full-suite**: the mutation harness refuses a MUTANTS table with a duplicate mutant id before anything runs (CON-236) (`3eae13fc5d`)
- **tier**: pin _store_tier forwarding of runner_uid/ranges/getpw to _path_tier (call-site survivors) (`f020d1ca53`)
- **fastcycle**: Part 3b pins a path argument with a space; mutant M1G / reviewer M6 (for _fcr_p in $*) adopted as CON102-M6 and killed (CON-102, partial) (`96702413e4`)
- **fastcycle**: Part 3b replays the symlinked-canon layout against the helper under test, so mutant M4 (cd -P) is killed in the mutation harness; the bound is stated beside Part 4 (CON-183) (`0ca66af7e0`)
- **full-suite**: case 11c pins an unknown id as the only stale row and a non-Issues location; paired mutants F47d (Y3) and F47e (Y1) (CON-189) (`48ebc5f700`)
- **fastcycle**: leg L29 of the helper test records a SKIP-with-reason on a host without a UTF-8 locale that classes A-umlaut as upper, not a FAIL (CON-185) (`8d98d4fb40`)
- **fastcycle**: the S7b usage-error list pins a lowercase letter and an underscore inside an id prefix; reviewer mutant M3 adopted as CON184-M3 (CON-184) (`c69f0b06da`)
- **host_report**: canon-runnable guard pinning probe_thread_headroom arithmetic and the unreadable-threads guard; kills reviewer mutants Y4, Y5, Y6 (CON-161) (`4bbc431023`)
- **custody**: pin stash_index_unpatched True/False/None on real repos with a git-failure shim; kills reviewer mutants Y12 and Y14 (CON-160) (`c6a32f61c3`)
- **fastcycle**: regenerate the review_record sub-clause kill ledger after the tier-leg suite and the merge of main (345 rows, all killed or listed equivalent) (`252ad1d88e`)
- **fastcycle**: mechanical single-edit enumeration of the tier decision legs; every mutant killed or proven equivalent (CON-033 R5-F4/F5/F6, structural round) (`dd097e19e1`)
- **fastcycle**: round 8 of the full-suite fix vehicle pins committed WAL content, a column named k, a newline path and the locale class, and extends the sweep with a param class (review round 7 CR7-1..CR7-4, N7-1..N7-4) (`4118f1455c`)
- **fastcycle**: store-tier suite green under a non-canonical TMPDIR (RED-first), select_sample suite SKIPs outside a consumer layout, capability controls SKIP on a group-writable TMPDIR chain (CON-033 review R5-F2, R5-F3, R5-N2) (`7095e1a249`)
- **fastcycle**: regenerate the review_record sub-clause kill ledger after the round-5 merge (345 rows, all killed or listed equivalent) (`e25d880c65`)
- **gates**: CON-046 round 8 - kill the two survivors of full run 1 and correct three need values the dynamic lint flagged (CON-146) (`5834ce3ddf`)
- **validation**: decision-mutant census closes the class (section 11.4.274): enumerate_decision_mutants.py runs every single-edit mutant of meta_test_verification.sh, host_guard.sh and host_report.py's RLIMIT reader against its regression test; killed=109 survived=0 equivalent=6 (CON-158 / CON-147 round 6, review fsfix5 N3) (`02e681a628`)
- **full-suite**: the near-marker refusal has a fixture where only it fires (CON-030 round 5, own mutant K1b) (`c34fe4b5c2`)
- **fastcycle**: round 7 of the full-suite fix vehicle closes the fc_require_items mutant class with a scripted single-edit sweep and a proof registry (review round 6 CR6-1..CR6-6, N6-1..N6-3) (`4fab801422`)
- **validation**: the meta-test regression guard sends every signal on an observed event, bounds every wait, pins TERM/INT/HUP to 143/130/129, and adds the mktemp, duplicate-anchor, cp and ln fixtures with reviewer mutants R1b, R2, R3, R4, R5b and R7 (CON-158 round 6, review fsfix5 N1-N3) (`c11e0ef662`)
- **review-record**: regenerate the sub-clause kill ledger for round 4 (`d4287fd027`)
- **full-suite**: fc_require_items legs L11..L17 for every remaining input axis (rows, prefix dash, column names, no write, id case, NULL ids, whitespace and other tables), each with fixtures and a paired mutant MG16..MG25 (reviewer RV5-1, RV5-1b, RV5-3, RV5-4, RV5-5 verbatim; R4-G, R4-I adopted) (review round 6, CON-122/CON-127) (`f6c6980e64`)
- **fastcycle**: the r22 matrix removes its repositories, and empty_patch is pinned (CON-116 round 5) (`603ab028a1`)
- **validation**: meta_test_verification regression adds B3/B4 and the MT1/MT9 self-tests, scales the signal delays to the measured run time, documents the KILL gap (CON-120 round 4) (`53c0ef597c`)
- **host_report**: lower limit with a missing or unreadable limits file (RX1, RX2) and RX3..RX8, RVH1..RVH11 adopted (CON-109 round 4) (`c0e5f3a8d6`)
- **custody_sweep**: r22 covers the header-tripwire class as a matrix with an independent oracle; NM1..NM13 and FL6/FL7/FL10 adopted and killed (CON-108 round 4, CON-119) (`a9081239b0`)
- **fastcycle**: sweep normalises temp paths (R3-F4); dispatch-stamp empty-env policy mutant DSM-H (R3-F3); r6 harness SKIP exits 77 (R3-F7) (`49aa39747c`)
- **gates**: the account-name mutation test covers the hyphen of the skeleton word class (a hyphenated account whose last part is written with digits) and says where its golden accounts do hit (audit-3 re-audit BW1 and a nit) (`78bd4adbf9`)
- **gates**: the account-name mutation test's audit-3 golden-FALSE cases use accounts no corpus file holds, and the gate header no longer carries a disguised fixture account (audit 3 B2 follow-through) (`09e5c2a21f`)
- **hooks**: test_guard_work_track_binding.sh resolves TMPDIR to an existing physical directory, covers the hook's track derivation from the cwd, and names each refusal's cause (`7d16e70f66`)
- **hooks**: test_guard_work_track_binding.sh builds its fixtures outside /mnt/track<N> and refuses to run when the hook derives a track other than '?' for them (`b4de12985b`)
- **gates**: cover the default and third-party prune parts of the CM-KILLPG-PGID-GUARD would-scan check (review round 2, L1) (`c7cc039437`)
- **fastcycle**: C2a asserts a real shellcheck finding and skips honestly without shellcheck (CON-099 F099-2, F099-3) (`ec047648c0`)
- **skill_activation**: liveness cases that kill a dropped -F or -x in sa_session_alive (CON-114 F114-1) (`39911199ed`)
- **host_report**: lower the guard's own process limit and cover missing and unreadable limits files (CON-109 round 3) (`8d0674ecf7`)
- **review-record**: regenerate sub-clause kill ledger for round 3 (`2ba4fed38e`)
- **dispatch-stamp**: kill DSM-B, both policy channels set with conflicting caps (CON-033 review R2-F6, CON-103) (`ccdfd98e25`)
- **full-suite**: rename the round-3 class mutants C1..C13 to Q1..Q13 and refuse duplicate mutant ids (CON-030 round 3) (`9c9e9d6738`)
- **full-suite**: probe, helpers and node tools become excluded rows; rows for the round-2 tests; census 850 (review F4, F5, F6, F10) (`7560e0f8f9`)
- **gates**: topology guard for the superspec-exclusion test (review F7) (`cb4a9dd1ec`)
- **fastcycle**: adopt reviewer mutants RM1-RM3 into the gate-authority mutation runner; RM4 documented equivalent (CON-033 round 2) (`68747be1ff`)
- **catalog-engine**: first test of parse_mutation.py, nine paired mutants killed (CON-064) (`4db86ed6a3`)
- **gates**: superspec-exclusion control needle needs the claude_toolkit submodule checkout; honest skip line when it is not checked out (`ce1fb76bb8`)
- **multitrack**: honest SKIP (rc 77) instead of FATAL 90/91 when the consumer fixtures (rb05_fixtures) or an outer project root are absent (`32bc0d9467`)
- **full-suite**: four node helpers that need <distDir> <db> args are fixtures, not default entries (rc 1/2 usage failures); census synced; MANIFEST-OK (`bd7e02571d`)
- **fastcycle**: pin the review-round budget boundary (RM1); manifest rows for the round-2 suites (CON-033 round 2: RM1, M2) (`633a25b188`)
- **fastcycle**: honest SKIP (rc 77, topology_unsupported) for 26 tests that need consumer-project data absent from canon; manifest row for the skip helper (census 842); MANIFEST-OK (`1f65b06113`)
- **gates**: census round 3, pin keyword and += assignment owners (G6-G9, kill RN1/RN7), one-line region separator (F7/N3), CON-047 KNOWN-FAIL corpus K1-K5, jq-region suite in manifest and meta-test (11.4.276(G), 11.4.201, 11.4.250) (`7ed1fe71b7`)
- **gates**: strict-mode canon count derives from the scan without exclusions (CON-043) (`ee669c4efd`)
- **gates**: closure N3-negative is an honest KNOWN-FAIL (exit 3) pinned to new tracker item CON-047; mutation test counts only closure rc 1 as a kill (`dbe1b65404`)
- **full-suite**: manifest rows for the wiring-ledger tests (census 841); MANIFEST-OK (`c1ac3a1061`)
- **install**: fixture upstream HEAD is main regardless of REPO checkout branch (`b5b367887b`)
- **gates**: census jq-region cases killing reviewer mutants M3/M4/M6/M9 (11.4.224) (`2ddece9967`)
- **anchors**: test_link_check line-number assertion no longer depends on path length (80-char slice failed under long TMPDIR) (`1a39038538`)
- **full-suite**: add 23 missing manifest rows (census 816->839), guide census synced; MANIFEST-OK (`bb0c856e07`)
- **fastcycle**: ATM-1220 follow-ups CON-009/011/013 -- rows killing reviewer mutants A,C,G,H,I, RW6/RW7 registered as r6 rows, census refuses BASH rebinding + injected-BASH test (`d717fc6c5b`)
- **fastcycle**: carry review r2 follow-ups N1-N5 (order row repointed, std-fd access-mode check, census/skip-count tests, env-wrapper SKIP, measured figures) (`639979cfc8`)

### Build (1)

- **workable-items**: rebuild tracked binaries and source hash (CON-456 round 6, PROVISIONAL) (`35e7f0d5d1`)

### Chores and maintenance (16)

- **qa**: canonical git-env scrub in the determinism helper; evidence copy not executable (CON-443, PROVISIONAL) (`f27f64c581`)
- **qa**: drop duplicate engine copies from the CON-423 r4 run logs (`0f56790a60`)
- **full-suite**: manifest rows for the three sonarqube registry-login tests that main bd0036bd added without rows (verify-manifest was MANIFEST-MISMATCH on main), guide census block synced (`0aaf3f9561`)
- **full-suite**: accept the excluded-set change (review_record_guard_analyzer.py, mutate_tier_legs.py, sweep_review_record_subclauses.sh) as i@mvasic.ru (`581a29394d`)
- **full-suite**: accept the excluded set lock (55 rows, adds test_resolve1_dump.py and test_resolve1_fixture.py) on the operator's order (fixu landing) (`e6b16598dc`)
- **full-suite**: accept the excluded set lock (53 rows, adds tests/layout/hermetic_lint.py) on the operator's order (ownership wave 2) (`2739c26b41`)
- **full-suite**: list the two CON-047 KNOWN-FAIL exits (rc 3) in the known-failures table (`0f9241c609`)
- **full-suite**: accept the excluded set lock (52 rows) on the operator's order (CON-031) (`bdc3ac430b`)
- **oracle-ratchet**: wave b3 llmctl golden_stats annotated, baseline 77 -> 64 (only frozen RED evidence remains) (`1644f06396`)
- **oracle**: wave b2 llmctl oracle annotations, baseline 269 -> 167 (`f2f8665b86`)
- **submodules**: bump llmctl to wave b1 follow-ups tip (`547f086b6a`)
- **oracle-ratchet**: wave b1 llmctl annotations (269 -> 179; golden_runner 39->0, jevbench_adapter 34->0, golden_stats 30->13) (section 11.4.245) (`a57e07a163`)
- **submodules**: bump containers to merged oracle wave a1 tip (`006da9fa9d`)
- **oracle-ratchet**: drop alias_e2e_test.py from baseline (2 -> 0 after probe_* rename; total 271 -> 269) (section 11.4.245) (`ac4a6840ef`)
- **oracle-ratchet**: wave a1 follow-ups - bump pointers to merged submodule tips (section 11.4.245, 11.4.288(D)) (`259c067586`)
- **oracle-ratchet**: wave a1 - lower baseline 321 -> 271; bump containers and llmctl pointers (section 11.4.245, 11.4.288(D)) (`28d0536d74`)

### Style (1)

- **dispatch-stamp**: clear the shellcheck warnings the snapshot brought in (CON-033 round 2) (`58b90a9eca`)

### Reverts (1)

- **workable-items**: field-only update keeps body_md byte-identical (CON-456 round 5, PROVISIONAL) (`1e90804c79`)

### Other changes (234)

- Merge pull request #30 from HelixDevelopment/task/CON-380-release-v73.4 (`79c9c60873`)
- release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release), re-rendered after review round 2 (`5a4306a304`)
- release prep: answer review round 2 of the v73.4 release (NO-GO); the entry is taken out again and re-rendered in the next commit (`788af2d959`)
- release: helixconstitution-v73.4 entry, restore the blank line between the entry and the next CHANGELOG heading (`d59ce992ff`)
- release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release), re-rendered after review round 1 (`215684d1be`)
- release prep: answer review round 1 of the v73.4 release (NO-GO, findings 1-12); the entry is taken back out and re-rendered in the next commit (`e9c8acffd6`)
- release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release) (`92c3692013`)
- tracker: file CON-599, two ratchet gates FAIL for missing consumer data (found at the v73.4 cut) (`2ff3582504`)
- release template: the v73.4 landing paragraph states the landing that happened (pull requests, merge commits) (`cbbb9de4ff`)
- release prep: record waiver W-v73.4-01 for the helixconstitution-v73.4 PROVISIONAL pre-release; CON-382 to In progress (`7ab49ca928`)
- Merge pull request #29 from HelixDevelopment/task/CON-456-lander-followups-2026-11-17 (`006f77ee5b`)
- tracker: lander follow-ups of the 2026-11-17 merge-all (15 link notes, 14 new items CON-585..598, PROVISIONAL) (`d47662772c`)
- Merge pull request #28 from HelixDevelopment/task/CON-450-con402-fallout-r5 (`e07556898d`)
- Merge main (41b6b7b4) into the CON-402 fallout round 5 (`585a128035`)
- Merge pull request #27 from HelixDevelopment/task/CON-521-checker-r10 (`41b6b7b401`)
- Merge main (6f71546e) into the CON-402 fallout round 5 (`30210ad189`)
- Merge main (6f71546e) into the CON-521 checker round 10 (`d068c7c0b9`)
- Merge pull request #26 from HelixDevelopment/task/CON-512-relprep-fix3 (`6f71546e27`)
- Merge main (0d9bfff6) into relprep fix 3 (`d1e4c59751`)
- Merge pull request #25 from HelixDevelopment/task/CON-519-sync-upstreams-r14 (`0d9bfff645`)
- Merge main (e5db4a1c) into the CON-402 fallout round 5 (`737afa20e5`)
- Merge main (e5db4a1c) into the CON-521 checker round 10 (`39daaa1feb`)
- Merge main (e5db4a1c) into relprep fix 3 (`276b9a2422`)
- Merge main (e5db4a1c) into sync-r14 (`eecdc9d6b5`)
- Merge pull request #24 from HelixDevelopment/task/CON-519-killpg-allow-tests-sync (`e5db4a1c9b`)
- Merge main (dfa9c494) into sync-r14 (`136041e8de`)
- Merge main into task/CON-519-killpg-allow-tests-sync (`ee61ea15a2`)
- Merge pull request #18 from HelixDevelopment/task/CON-456-engine-id-grammar (`dfa9c494f0`)
- merge: main 68af5edb into the CON-456 engine id-grammar vehicle at round 6 (PR #18; PROVISIONAL) (`d4a31eb556`)
- Merge pull request #21 from HelixDevelopment/task/CON-PENDING-TRACKER-INTAKE-r11 (`68af5edb14`)
- merge: main d6b1b5d7 into the tracker-intake vehicle (PR #21; lander replay, re-mint CON-540..CON-584; PROVISIONAL) (`64b752aa3b`)
- Merge pull request #22 from HelixDevelopment/task/CON-046-env-gates (`d6b1b5d731`)
- merge: main 60df07ef (#17, #23, #19 landed) into the CON-046 env-gates vehicle (PR #22; PROVISIONAL) (`66e453c530`)
- Merge pull request #19 from HelixDevelopment/task/CON-453-gitleaks-attributes (`60df07efa1`)
- merge: main 61d943d7 (#17, #23 landed) into the CON-453 gitleaks-attributes vehicle (PR #19; PROVISIONAL) (`40590811c5`)
- Merge pull request #23 from HelixDevelopment/task/CON-PENDING-VJOBS-29-verification-jobs (`61d943d784`)
- merge: main 03e6645e (CON-521 landed) into the verification-jobs vehicle (PR #23; PROVISIONAL) (`f8f6821204`)
- Merge pull request #17 from HelixDevelopment/task/CON-521-rehearsal-fix (`03e6645e9f`)
- merge: integrate main 77f24096 into the CON-521 rehearsal-fix vehicle (lander resolution; PROVISIONAL) (`e18f9f387b`)
- Merge main 33b33d26 into relfix3 (CON-512 r3); netgate pin regenerated with pin-regen (`de9d90a59e`)
- merge: main (77f24096) into the CON-046 env-gates vehicle (PR #22; PROVISIONAL) (`47fb36e613`)
- merge: main (77f24096, PRs #14 #20 #16 #15 landed) into the CON-453 gitleaks-attributes vehicle (PR #19; PROVISIONAL) (`b85212ebac`)
- Merge pull request #15 from HelixDevelopment/task/CON-519-sync-all-upstreams (`77f240969f`)
- merge: main (9204ef4f, PRs #14 #20 #16 landed) into the CON-519 sync-all-upstreams vehicle (PR #15; PROVISIONAL) (`d2d1dd7a44`)
- Merge pull request #16 from HelixDevelopment/task/CON-512-release-prep (`9204ef4f78`)
- config(full-suite): manifest rows for the four CON-512 release tests (PR #16; PROVISIONAL) (`bc75e5ffe6`)
- merge: main (6429a046, PR #14 and #20 landed) into the CON-512 release-prep vehicle (PR #16; PROVISIONAL) (`cd95a505b0`)
- Merge pull request #20 from HelixDevelopment/task/CON-PENDING-JEV-decision-layer-r14 (`6429a04657`)
- config(gate-env-allowlist): cover two Jev decision-layer reads found by the lander (PR #20; PROVISIONAL) (`fe8aad96cd`)
- merge: main (PR #14 landing 2c3b8e9a) into the Jev decision-layer vehicle (PR #20; PROVISIONAL) (`e61dbba510`)
- Merge pull request #14 from HelixDevelopment/task/CON-402-git-env-fallout (`2c3b8e9a88`)
- Merge main (33b33d26) into sync-r14 (CON-519, PROVISIONAL) (`1859a37cd6`)
- merge: main 33b33d26 into the Jev round-14 vehicle for its pull request (no conflicts; PROVISIONAL) (`9eca29c83c`)
- merge: main 33b33d26 into the CON-402 fallout round-3 vehicle for its pull request (no conflicts; PROVISIONAL) (`e48ca38f30`)
- tracker: CON-513/514/515 to PROVISIONAL-DONE after merge e1dab6f8; file review follow-ups CON-527..CON-536 (`33b33d26e2`)
- merge: land release-machinery B-M1, B-M4, B-M2 (stack prefix 85f4e880, GO-with-follow-ups) without B-M3; PROVISIONAL (`e1dab6f8a3`)
- merge: origin/main (ebd8818c) into the Jev round-14 vehicle; vehicle items cited as CON-PENDINGjev1 to CON-PENDINGjev6; §11.4.291 refinement note amended (Revision 98) (`87238dc238`)
- merge: bring fix/con402-fallout-r2 up to main ebd8818c (`99dc2cdbbd`)
- merge: origin/main into task/CON-456-engine-id-grammar (CON-456 round 2; PROVISIONAL) (`1eae120b94`)
- merge: fix8m (origin/main 2ca50ac4 merged into the r7 head) into the CON-PENDINGpvl8 r8 vehicle (no conflicts; PROVISIONAL) (`a86caff281`)
- merge: origin/main 2ca50ac4 into the CON-423 r7 vehicle (data and doc conflicts resolved; PROVISIONAL) (`8be0c9c64a`)
- merge: integrate origin/main ebd8818c into the tracker-intake vehicle (round 11; PROVISIONAL) (`b570e74687`)
- tracker: file the CON-443/CON-444 review follow-ups (CON-522..CON-526) and link F6 to CON-444 (section 11.4.214 dedupe; PROVISIONAL) (`ebd8818cd1`)
- merge: land the CON-443/CON-444 vehicle (drift checks on the pull-request landing path, one shared check list; head f27f64c5, GO-with-follow-ups); PROVISIONAL (`22de662cc0`)
- merge: origin/main 2ca50ac4 into task/CON-456-engine-id-grammar (`d3fa27ac4c`)
- merge: integrate origin/main d6425362 into task/CON-456-engine-id-grammar (`89ee51abd1`)
- tracker: file CON-520 (codegraph per-unit timeout budget) and CON-521 (rehearsal-fix checker vehicle r7); link CON-166, CON-167, CON-513, CON-517 (section 11.4.214 dedupe; PROVISIONAL) (`2ca50ac489`)
- tracker: file the v73.4 release-prep gaps (CON-511..CON-519) and link CON-381, CON-479, CON-379 (section 11.4.214 dedupe; PROVISIONAL) (`d64253629b`)
- merge: land the pull-request delivery declaration vehicle round 3 (section 11.4.297(D)(6) amendment); re-mint CON-PENDINGprdecl/prgate/prauth as CON-496/497/498; PROVISIONAL (`83d3808aaa`)
- merge: land the fastcycle vehicle (CON-097, CON-262, CON-092, CON-093, CON-243) onto main; PROVISIONAL (`f090d0823a`)
- merge: CON-046 round 14 onto main 3e5e7e7d (PROVISIONAL) (`6be408092b`)
- merge: bring fix/con402-fallout up to main 3e5e7e7d (`b3d3e738c9`)
- merge: land the GitVerse release-verification fix (annotated tag peeled via commits/{tag-object-sha}) onto main; re-mint the placeholder as CON-479 (PROVISIONAL) (`a6f976818e`)
- merge: land the CON-435 fix (gitleaks_run_scan.sh exports GIT_NO_REPLACE_OBJECTS) onto main; re-mint CON-PENDINGcon435 as CON-453 (PROVISIONAL) (`2ad83e180c`)
- merge: integrate origin/main cb7008c4 into the CON-097 fastcycle vehicle (`712b901b7b`)
- merge: land the drift-seam vehicle onto main (audit 2026-11-16 F5/F6/F7/F10; PROVISIONAL) (`6c74389811`)
- merge: CON-423 r4 bundle (0f56790a) onto latest main cb7008c4 (PROVISIONAL) (`1059b57ff7`)
- merge: land CON-425 history-scan replace-ref fix onto main (PROVISIONAL) (`5999ff0570`)
- Merge pull request #13 from HelixDevelopment/task/ATM-2191-constitution-cmd-mutation-shards-r2 (`9346519605`)
- Merge main (cc51c320) into task/CON-423-pr-delivery-declaration for round 3 (`9c79dbe576`)
- merge: secscan exact-match deadlock fix onto latest main (CON-423; PROVISIONAL) (`f4fc7215f4`)
- Merge origin/main (9f9f808b) into the CON-423 r4 remediation (`3e1d18ebfb`)
- Merge pull request #11 from HelixDevelopment/task/ATM-2189-f3a-registry-login-kill (`9f9f808b6e`)
- Merge pull request #10 from HelixDevelopment/task/ATM-2183-n04-port (`f22f9d616b`)
- Merge remote-tracking branch 'origin/main' into jev-r13 (`8eb3b28dae`)
- Merge origin/main (bbdf4ac1, PR #9 F9/F9b/L8) into the CON-423 r2 remediation (`7b8e99de9e`)
- Merge pull request #9 from HelixDevelopment/task/ATM-2190-pr0b-f9-f9b-l8 (`bbdf4ac198`)
- Merge rehearsal v73.4 tooling fix (CON-423) onto main (`2a599a7822`)
- Merge pull request #8 from HelixDevelopment/task/ATM-2188-label-sync-hooks-host-bash (`9fc9c904da`)
- Jev S3/S4 round 12: merge main 09d3ad2f, fix review of a1eeb0d7 (PROVISIONAL) (`c04558254c`)
- Merge pull request #7 from HelixDevelopment/task/ATM-1875-pr0v3-main-repair (`e3f1566170`)
- merge: integrate main (09d3ad2f) into the sync-all-upstreams vehicle (round 11) (`9ea91d3db9`)
- merge: CON-046 r13 vehicle (22c07d7b) onto main 65ebc179 for the r14 structural round (PROVISIONAL) (`457ff31e43`)
- merge: vehicle targeted-run fixes (eb3dc44d) into the f67d926c merge (`2b6e6ec7af`)
- merge: integrate main (f67d926c) into the sync-all-upstreams vehicle (round 10) (`2170f21c63`)
- merge: vehicle needle fix into the f67d926c merge (`76b2b544a6`)
- merge: vehicle site rows S029a..S029c into the f67d926c merge (`68a62e86a8`)
- merge: main f67d926c into the CON-046 round-13 vehicle; tracker rebuilt from main's database through the engine (CON-280, CON-281) (`ad21e50836`)
- merge: origin/main (f67d926c) into the Jev round-11 vehicle; re-mint the five Jev items as CON-412 to CON-416; git-env census fixes (`d3e9c47c9f`)
- merge: main e90d4aea into the Jev S3/S4 vehicle; re-mint the five items as CON-402..406 (round-11 landing, second) (`f6fced12ed`)
- merge: main bcac0882 into the Jev S3/S4 vehicle; re-mint the five items as CON-401..405 (round-11 landing) (`45c3769af9`)
- Merge main (2031bc05) into the Jev S3/S4 vehicle; mint CON-388 to CON-392 (PROVISIONAL) (`aaa2b3b08d`)
- Merge origin/main (bcac0882) into sync-r9 (`8b45965d39`)
- Merge origin/main 584c287e into sync-r9 (`6bf24d370e`)
- Merge origin/main 464cd498 into sync-r8 (`112fc6ec73`)
- Merge origin/main d0a6832f into sync-r8 (`a2455f5622`)
- merge: origin/main into sync-r7 (census line regenerated with --sync-guide; MANIFEST-OK) (`08e14d738c`)
- Merge main (bd0036bd) into vehicle/sync-upstreams-r5 (`b652a293c6`)
- Merge remote-tracking branch 'gh/main' into vehicle/con046r7 (`15c01e5659`)
- merge: main 66ad6efe into the CON-046 round-11 vehicle; tracker rebuilt from main's database through the engine (CON-280, CON-281, CON-046) (`7bdffcf6b8`)
- Merge vehicle/con030 (CON-030 round 8, head e5b1a74e) onto main f25acdee; re-mint the vehicle's tracker items CON-194..CON-198 as CON-290..CON-294 (section 11.4.214); register review r8 nits N1-N4 as CON-295..CON-298 (`66ad6efef0`)
- merge: main f25acdee into the CON-046 round-11 vehicle; re-mint the vehicle items CON-194 -> CON-280 and CON-195 -> CON-281 (§11.4.214) (`b4ce135a27`)
- Merge the README link bundle (4436af82) onto main 581a2939: link the 2026-11-11 operator-decisions record from the README Contents table (section 11.4.212), real Last-modified time 2026-11-11T15:49:59Z (`abda0a23c7`)
- Merge main b20736f8 into vehicle/con033: CON-033 items re-minted CON-194..210 -> CON-249..265 (id history kept), R7 follow-ups CON-266..268 registered, review record added (`8bd53184b8`)
- Merge vehicle/fix235: CON-235, CON-236 Ready for testing (provisional); follow-ups CON-246..CON-248 registered (`b20736f84c`)
- Merge vehicle/fix216: CON-216..CON-220, CON-222..CON-224 Ready for testing (provisional); CON-216 retyped Bug; CON-185 verification line corrected (rc 77); follow-ups CON-241..CON-245 registered (`41abc25713`)
- Merge main 5fd6163e into vehicle/fix235 (CON-235, CON-236) (`f1fd545599`)
- Merge main be0d9f29 into the fu_c vehicle (CON-186..CON-191) (`9b2c3e8d07`)
- Merge main 72a4bebb into vehicle/rel734 (v73.4 release tooling, CON-226); register review follow-ups CON-227..CON-234 (`be0d9f294f`)
- Merge main 24a00df7 into the fu_b vehicle (CON-183, CON-184, CON-185, CON-102 M6 partial); register review follow-ups CON-222..CON-225 (`72a4bebb0d`)
- CON-030 round 8 (review r7 H1, H3, H4, H5): marker_ignorable is pinned on every code point; RV7c adopted (`e5b1a74e88`)
- Merge main 1ba493f2 into the fu_a vehicle (CON-159..CON-162); register review follow-ups CON-216..CON-221 (`24a00df78f`)
- wip(con033): round 7 call-site tier tests, RV6-B/RV6-E mutations, select_sample re-anchor (uncommitted work saved) (`4351813e8b`)
- merge: main fc57ad0c into the CON-046 round-9 vehicle; re-mint the vehicle items CON-146 -> CON-194 and CON-147 -> CON-195 (main uses CON-146 and CON-147 for other items) (`1dba697eda`)
- Merge main fc57ad0c into vehicle/con030 round 7; re-mint the vehicle's tracker items CON-192..CON-195 as CON-194..CON-197 (section 11.4.214) (`3b91918745`)
- CON-030 round 7 (structural, review r6 G1 to G4, G7): the near-marker test is one class; reviewer mutants adopted (`eef7a3a3d6`)
- Merge main fc57ad0c into vehicle/con033; re-mint the 17 vehicle items CON-163..CON-179 as CON-194..CON-210 (`b26bd54287`)
- Merge main 64ac151d into the CON-144 vehicle (`c41cf08f35`)
- Merge main 64ac151d into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-186..CON-189 as CON-192..CON-195 (section 11.4.214) (`10ad4e05bc`)
- Merge main 9cd7cacd into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-163..CON-166 as CON-186..CON-189 (section 11.4.214) (`0e6681b08c`)
- test+docs(fullsuite): fixu landing review follow-ups M1-M4, N1, N2 (CON-186..CON-188) (`653835364f`)
- Merge main 27dcf518 into the full-suite fix vehicle (round 8 landing); re-mint the vehicle's CON-146..CON-165 as CON-163..CON-182; register the round-8 review follow-ups CON-183..CON-185 and link R8-2 to CON-102 (`9cd7cacd5d`)
- Merge main 27dcf518 into vehicle/con033; re-mint the 17 vehicle items CON-146..CON-162 as CON-163..CON-179 (`77f31d0c0b`)
- Merge main 27dcf518 into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-146..CON-149 as CON-163..CON-166 (section 11.4.214) (`825ff9f3ed`)
- Merge main 2e8cfb90 into vehicle/con046r7 (CON-046 round 8); re-mint CON-108 -> CON-146 and CON-109 -> CON-147 (`122fc249a1`)
- Merge main 2e8cfb90 into vehicle/fsfix round 6; re-mint the vehicle's tracker items CON-116..CON-128 as CON-146..CON-158 (sections 11.4.54, 11.4.93, 11.4.214) (`4003395b07`)
- Merge github/main 2e8cfb90 into vehicle/con033 (round 5) (`76c8175177`)
- wip(gates): CON-046 round 7 uncommitted work, preserved before round 8 (safety commit, not reviewed) (`1e0dc7ebc0`)
- Merge main 2e8cfb90 into the full-suite fix vehicle (round 7); re-mint the vehicle's CON-116..CON-135 as CON-146..CON-165 (`361cc02dba`)
- Merge main 2e8cfb90 into vehicle/con030 (CON-030 round 5, K5) (`fed5c780c4`)
- Merge live main 90efceb8 into vehicle/con030 (CON-030 round 5, review r4 K5) (`0c0de3b393`)
- Merge main 90efceb8 into vehicle/fsfix3 round 4; re-mint the vehicle's tracker items CON-108..CON-120 as CON-116..CON-128 (sections 11.4.54, 11.4.93, 11.4.214) (`3d050dc3d1`)
- Merge main 90efceb8 into vehicle/fixu (5dc6097e); land the fixu default-tier fixes (review rounds 1-3, every slice GO or GO-with-follow-ups), re-mint its items CON-108..CON-131 as CON-116..CON-139 (`3bd3449430`)
- Merge main 90efceb8 into vehicle/con033 (CON-033 round 4) (`17ad782900`)
- Merge main 90efceb8 into the full-suite fix vehicle (round 4) (`97be3740ae`)
- Merge pull request #6 from HelixDevelopment/task/ATM-1809-pr-delivery-audit2-followups (`90efceb8d0`)
- Merge pull request #5 from HelixDevelopment/task/ATM-1809-pr-delivery-rules (`d374d53519`)
- merge: upstream main e5fed962 (PR #4, hardening of test_guard_work_track_binding.sh) into task/ATM-1809-pr-delivery-rules: the base moved under the task branch, so it is merged, never rebased (§11.4.297(B)(5), §11.4.188) (`50c602fe4b`)
- Merge pull request #4 from HelixDevelopment/task/ATM-1809-guard-test-hardening-2 (`e5fed96266`)
- Merge pull request #3 from HelixDevelopment/task/ATM-1809-guard-test-tmpdir (`6dd9eca4ee`)
- Merge pull request #2 from HelixDevelopment/task/ATM-1809-gate-followups (`85281b593c`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`44a04d4346`)
- Auto-commit 1793970817873 (`844ab543b8`)
- Merge pull request #1 from HelixDevelopment/task/ATM-1809-gate-fixes (`a462a257e1`)
- Merge upstream main 2739c26b4 into task/ATM-1809-gate-fixes (land the two reviewed gate fixes on the moved upstream tip) (`7ced12465c`)
- Merge main 2739c26b into the full-suite fix vehicle (round 3 base) (`f42a5559af`)
- Merge main bdc3ac43 into vehicle/con033 (CON-033 round 4 base) (`76ff210183`)
- Merge main bdc3ac43 into vehicle/con030 (round 4 base); take main's tracker files (`adfd96fa80`)
- Merge vehicle/ownership-wave2 (eacec3dc) into main bdc3ac43; land ownership wave 2 (review round 4 GO-with-follow-ups), re-mint its items as CON-108..CON-111, register follow-ups CON-112..CON-115 (`f3751e514e`)
- Merge vehicle/manifest-triage (7560e0f8) into main b939266a; land manifest triage (fix round 2, review r2 GO-with-follow-ups) (`406dcb3e06`)
- Merge main 9eea893 into vehicle/con033; take main's tracker files byte for byte, union the manifest, regenerate the guide census (`b3cecf7c0c`)
- Merge remote-tracking branch 'github/main' (`b939266a13`)
- cascade: feat(constitution): 11.4.296 GitHub Issues as a source of workable items, import only, never export (`090e8062a8`)
- Merge main efe2cc6 into vehicle/manifest-triage; take main's multitrack mock handling (`d64aa77a37`)
- Merge main efe2cc6 into vehicle/con031-excluded; land CON-031 excluded list (round 1 GO-with-follow-ups), re-mint its items as CON-083..CON-086, register follow-ups CON-087..CON-091 (`1e0c9cbb5d`)
- Merge main efe2cc6 into vehicle/con046; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db), the vehicle's follow-up is re-minted next through the engine (CON-070 is reserved on main; review round 5, R5-8) (`e133097777`)
- Merge main efe2cc6 into vehicle/con030; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db), CON-070 re-minted next (review r2 L1/G5) (`94c734cbe1`)
- Merge main ecfe432 into vehicle/ownership-wave2; re-mint the vehicle's tracker items as CON-070/CON-071 (review round 3 N2, N7; sections 11.4.54, 11.4.93) (`911ea993d1`)
- Merge main ecfe432 into vehicle/redpin; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db) and runner guide, ids re-minted next (review R1) (`4756ef6afb`)
- Merge main (ecfe432) into vehicle/manifest-triage; manifest row for test_precheck_shellcheck_red; guide census resynced (843); MANIFEST-OK (`0313ffd3db`)
- Merge main ecfe432 into vehicle/con046 (`bd5642482c`)
- Merge remote-tracking branch 'origin/main' into vehicle/con030 (`11c3c3d2f0`)
- Revert "docs(tracker): register CON-064, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202)" (`993fffb1c6`)
- Merge origin/main ecfe432 into vehicle/con033; tracker files taken from main, guide census regenerated (`21ff4304eb`)
- Merge main ecfe432 into vehicle/con031-excluded (`2595f06ee2`)
- Merge remote-tracking branch 'origin/main' into vehicle/con030 (`364f1c0d40`)
- Merge main 7f72395 into vehicle/census-safe; land census-safe (round 3 GO-with-follow-ups), record the CON-047 deferral decision (`ecfe4325dc`)
- Merge remote-tracking branch 'origin/main' into vehicle/redpin (`d0b4527bd2`)
- Merge origin/main 7f72395 into vehicle/con033; precheck files resolved to main's version (atm1217-base landed); drop stray partial sweep fixture (M1) (`66935951ea`)
- Merge main eabcfe0 into vehicle/atm1217-base (`05851cb3ab`)
- Merge remote-tracking branch 'origin/main' into vehicle/ownership-wave2-r3 (`94ae40d9d9`)
- Merge main 8e496db into vehicle/census-safe (`c41b6c7aa6`)
- Merge main 8e496db into vehicle/con043 (`ad7be34188`)
- Merge commit '8e496db' into vehicle/atm1217-base (`17dd8032cf`)
- fastcycle: bring over the non-superseded parts of the HELD snapshot 4b13814 (CON-033, section 11.4.288(C.7)(5)) (`8c0b137e78`)
- Merge remote-tracking branch 'origin/main' into vehicle/con046 (`4402ae80be`)
- fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) (`26c82800bb`)
- bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review (`c7fced370a`)
- fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) (`3be7f1a241`)
- bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review (`bc0953ecd7`)
- Merge main ef18fea into vehicle/con044 (`310f5818f1`)
- Merge main (feacc50) into vehicle/census-safe (`2f04959d20`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/manifest-triage (`cae930ac80`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/manifest-triage (`beab658c7a`)
- Merge remote-tracking branch 'origin/main' into vehicle/ownership-wave2 (`4501fe34a4`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/ownership-wave1 (`f4bcb263d5`)
- Auto-commit 1793873707538 (`790f1ce967`)
- Auto-commit 1793873414905 (`724d818f69`)
- Merge constitution main (5884da5) into vehicle/oracle-wave-b2; baseline re-written (total 77), llmctl bumped (`e98e121ce0`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/oracle-wave-b1 (`5884da5880`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/atm1220-followups (`e78e29409c`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/oracle-wave-a1 (`db73f5486a`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution (`a1d553a367`)
- Merge remote-tracking branch 'origin/main' into vehicle/oracle-wave-a1 (`8921ef4b10`)
- Merge remote-tracking branch 'gitflic/main' (`aa0be2e46d`)
- cascade: feat(states): land schema v8 reproduction and investigation states: constitution pin to 11.4.294/295, tracker migrated, row pages read DB detail columns, one-spelling consumer fix (host evidence only, PROVISIONAL-DONE) (`0fdae50e22`)
- Merge vehicle/agentlabel (agent-type label definitions, review GO-with-follow-ups) onto latest main (`6b06296aa5`)
- Merge vehicle/followups-register: tracked register (CON-001..CON-033) for review follow-ups; ticket key CON confirmed by operator (`a5bcdbfe9c`)
- Merge vehicle/full-suite-runner: deterministic full-suite runner (tree identity checked start/per-unit/end, committed operator roster); review r6 GO-with-follow-ups (`820a9025d9`)
- Merge vehicle/runner-canon-fixes: codegraph resync via writer entry (--wait), jvm-daemons RED derivation, env-census false positives, label-sync wrapper status fix; review r2 GO-with-follow-ups (`5f05ca9a2a`)
- Merge vehicle/atm1220-carry: baseline_replay trusted-parent work (V4 rounds, lost-SIGINT/QUIT fixes); review r4 GO-with-follow-ups (`378f714df4`)
- Merge vehicle/killpg-followups: third-party prune K1 class closed; review r5 GO-with-follow-ups (N-1, N-2 tracked) (`f2ee9a8ca6`)
- agent-label: round-6 (extra narrow round) fixes - per-process links refused (R5-1), symlink-before-'..' tested (R5-2), un-enterable root tested (R5-3), doc (R5-4) (`d529112e81`)
- Merge vehicle/speckit-followups: bridge review follow-ups F1-F8 (relative paths, rm scope tests, LIVE-FIXTURE-BUILD fail, SPECIFY_BIN in probe); review r1 GO-with-follow-ups (N1-N5 tracked) (`1e9a2c4fca`)
- Merge main (9d27081) into vehicle/agentlabel (`f2c6206e6c`)
- agent-label: round-4 review fixes - realpath-free canonicalisation (R4-1), strict/exact/prefix probes (R4-2..R4-4), docs (R4-5), branch_pattern HEAD check (R3-5) (`fd34b84bb0`)
- fastcycle: extract the collect_baseline / select_sample / build_deploy_qa_events sources and tests from the HELD snapshot 4b13814 (`f77a785119`)
- agent-label: round-3 gate probes and meta mutants R14-R16, X3-X7 (X4 keyed at declaration, X5 ancestor-of-real-home probe) (`12a2e00277`)
- Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/agentlabel (`1fe98248bb`)
- agent-label: fix round-3 review R3-1..R3-3,R3-6 (root and system-dir refusal, mutant killers X3-X7, residuals documented) (`0e6628efc8`)
- agent-label: fix round-2 review findings R2-1..R2-7 (symlinked/empty-HOME refusal, prune safety, gate probes, wording) (`25791ffe63`)
- fastcycle V4 round 15 (ATM-1220 r9, STRUCTURAL §11.4.276(E)): close the round-8 review -- lock home from the password database, the census closes the assignment/emptying CLASS, every reviewer mutant caught (`61ebc3186c`)
- fastcycle V4 round 14b: [R12PARITY-rootsticky] uses /tmp itself, not ${TMPDIR} (`7631d76210`)
- fastcycle V4 round 14b: state the remote-ACL boundary of the trusted-parent rule (`ac4f7a1e17`)
- fastcycle V4 round 14 (scoped follow-up, fresh budget): close the round-7 review -- an ACL grant is never "group-private", the census's 7 escapes, the /tmp lock pre-plant (`ab451c003a`)
- fastcycle V4 round 7 (the LAST budget round, §11.4.276): close the round-6 review -- group-private trust, a fail-closed census, every reviewer mutant caught (`1e98bb6247`)
- fastcycle V4 round 6 (STRUCTURAL, §11.4.276(E)): ONE trusted-parent rule, both languages, removal through held fds (`7e8ea9a93b`)
- fastcycle V4 round 5 (focused, §11.4.276): never block on a planted name -- one open helper pair, class-wide (`aa21a6bd79`)
- fastcycle V4 round 4 (STRUCTURAL, §11.4.276(E)): one lease for the state directory (`fd687e3665`)
- fastcycle V4 round 3 (STRUCTURAL, §11.4.276(E)): report state outlives every decider (`db379303ec`)
- fastcycle: extract the baseline-supervisor and test parts of the HELD snapshot 4b13814 needed by V4 rounds 3-15 (`c5a1e3950f`)
- agent-label: fix the 2026-11-03 review findings F1-F11 of tip 033fde2 (`6adc6edc48`)
- Merge 033fde2 (agent-type label definitions) onto main 92a9ecf (`57916f20d8`)
- agent-label definitions: T<N>-<branch>-<model>-<effort> agent types (generator, installer, hook, §11.4.182/§11.4.231 extension, CM-AGENT-TYPE-LABEL gate) (`033fde2c95`)

## Full commit list (761 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `79c9c60873` | 2026-11-18 | Merge pull request #30 from HelixDevelopment/task/CON-380-release-v73.4 |
| `5a4306a304` | 2026-11-18 | release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release), re-rendered after review round 2 |
| `788af2d959` | 2026-11-18 | release prep: answer review round 2 of the v73.4 release (NO-GO); the entry is taken out again and re-rendered in the next commit |
| `d59ce992ff` | 2026-11-18 | release: helixconstitution-v73.4 entry, restore the blank line between the entry and the next CHANGELOG heading |
| `215684d1be` | 2026-11-18 | release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release), re-rendered after review round 1 |
| `e9c8acffd6` | 2026-11-18 | release prep: answer review round 1 of the v73.4 release (NO-GO, findings 1-12); the entry is taken back out and re-rendered in the next commit |
| `92c3692013` | 2026-11-18 | release: helixconstitution-v73.4 CHANGELOG entry and badge row (PROVISIONAL pre-release) |
| `2ff3582504` | 2026-11-18 | tracker: file CON-599, two ratchet gates FAIL for missing consumer data (found at the v73.4 cut) |
| `cbbb9de4ff` | 2026-11-18 | release template: the v73.4 landing paragraph states the landing that happened (pull requests, merge commits) |
| `7ab49ca928` | 2026-11-18 | release prep: record waiver W-v73.4-01 for the helixconstitution-v73.4 PROVISIONAL pre-release; CON-382 to In progress |
| `006f77ee5b` | 2026-11-18 | Merge pull request #29 from HelixDevelopment/task/CON-456-lander-followups-2026-11-17 |
| `28fb5cbc4e` | 2026-11-18 | docs(continuation): revision 4 after the 2026-11-17 merge-all wave (state, owed list; README badge row recomputed, unchanged) |
| `d47662772c` | 2026-11-18 | tracker: lander follow-ups of the 2026-11-17 merge-all (15 link notes, 14 new items CON-585..598, PROVISIONAL) |
| `e07556898d` | 2026-11-18 | Merge pull request #28 from HelixDevelopment/task/CON-450-con402-fallout-r5 |
| `585a128035` | 2026-11-18 | Merge main (41b6b7b4) into the CON-402 fallout round 5 |
| `41b6b7b401` | 2026-11-18 | Merge pull request #27 from HelixDevelopment/task/CON-521-checker-r10 |
| `30210ad189` | 2026-11-18 | Merge main (6f71546e) into the CON-402 fallout round 5 |
| `d068c7c0b9` | 2026-11-18 | Merge main (6f71546e) into the CON-521 checker round 10 |
| `6f71546e27` | 2026-11-18 | Merge pull request #26 from HelixDevelopment/task/CON-512-relprep-fix3 |
| `d1e4c59751` | 2026-11-17 | Merge main (0d9bfff6) into relprep fix 3 |
| `0d9bfff645` | 2026-11-17 | Merge pull request #25 from HelixDevelopment/task/CON-519-sync-upstreams-r14 |
| `737afa20e5` | 2026-11-17 | Merge main (e5db4a1c) into the CON-402 fallout round 5 |
| `81012c287a` | 2026-11-17 | docs(qa): CON-521 round-10 evidence directory from the round-10 bundle head 8d575f49 |
| `39daaa1feb` | 2026-11-17 | Merge main (e5db4a1c) into the CON-521 checker round 10 |
| `276b9a2422` | 2026-11-17 | Merge main (e5db4a1c) into relprep fix 3 |
| `eecdc9d6b5` | 2026-11-17 | Merge main (e5db4a1c) into sync-r14 |
| `e5db4a1c9b` | 2026-11-17 | Merge pull request #24 from HelixDevelopment/task/CON-519-killpg-allow-tests-sync |
| `136041e8de` | 2026-11-17 | Merge main (dfa9c494) into sync-r14 |
| `ee61ea15a2` | 2026-11-17 | Merge main into task/CON-519-killpg-allow-tests-sync |
| `dfa9c494f0` | 2026-11-17 | Merge pull request #18 from HelixDevelopment/task/CON-456-engine-id-grammar |
| `163bcf7503` | 2026-11-17 | fix(tracker): canonical Severity body lines for CON-266..268 via repair-bodies (landing #18) |
| `d4a31eb556` | 2026-11-17 | merge: main 68af5edb into the CON-456 engine id-grammar vehicle at round 6 (PR #18; PROVISIONAL) |
| `68af5edb14` | 2026-11-17 | Merge pull request #21 from HelixDevelopment/task/CON-PENDING-TRACKER-INTAKE-r11 |
| `23bedfa2e5` | 2026-11-17 | docs(qa): round-5 double-run evidence and SHA256SUMS for the CON-402 fallout (PROVISIONAL) |
| `64b752aa3b` | 2026-11-17 | merge: main d6b1b5d7 into the tracker-intake vehicle (PR #21; lander replay, re-mint CON-540..CON-584; PROVISIONAL) |
| `d6b1b5d731` | 2026-11-17 | Merge pull request #22 from HelixDevelopment/task/CON-046-env-gates |
| `0c044091d7` | 2026-11-17 | fix(gates): allowlist row for CM_PIN_CONFUSABLES; README badge row recomputed (PR #22 landing; PROVISIONAL) |
| `66e453c530` | 2026-11-17 | merge: main 60df07ef (#17, #23, #19 landed) into the CON-046 env-gates vehicle (PR #22; PROVISIONAL) |
| `60df07efa1` | 2026-11-17 | Merge pull request #19 from HelixDevelopment/task/CON-453-gitleaks-attributes |
| `40590811c5` | 2026-11-17 | merge: main 61d943d7 (#17, #23 landed) into the CON-453 gitleaks-attributes vehicle (PR #19; PROVISIONAL) |
| `61d943d784` | 2026-11-17 | Merge pull request #23 from HelixDevelopment/task/CON-PENDING-VJOBS-29-verification-jobs |
| `f8f6821204` | 2026-11-17 | merge: main 03e6645e (CON-521 landed) into the verification-jobs vehicle (PR #23; PROVISIONAL) |
| `03e6645e9f` | 2026-11-17 | Merge pull request #17 from HelixDevelopment/task/CON-521-rehearsal-fix |
| `7e6390702d` | 2026-11-17 | fix(manifest): keep the vehicle's reviewed pvl helper rows; accept pvl_grid.py in the excluded lock (PROVISIONAL) |
| `6d1c91cd47` | 2026-11-17 | fix(gitleaks): forced log options go before the caller's -- (review of PR #19, F4(a); PROVISIONAL) |
| `e18f9f387b` | 2026-11-17 | merge: integrate main 77f24096 into the CON-521 rehearsal-fix vehicle (lander resolution; PROVISIONAL) |
| `ba8dee2ba2` | 2026-11-17 | fix(census): symbolic-ref with a quoted, single-quoted or backtick second argument is a write (review of PR #22, R14-C1; PROVISIONAL) |
| `ed55fe6228` | 2026-11-17 | fix(sync): audited allow markers on the four killpg stand-ins in tests/sync/test_unit.py (CM-KILLPG-PGID-GUARD; PROVISIONAL) |
| `de9d90a59e` | 2026-11-17 | Merge main 33b33d26 into relfix3 (CON-512 r3); netgate pin regenerated with pin-regen |
| `41f7fa0ab6` | 2026-11-17 | docs(qa): CON-456 round 6 gate results at head 58739150 (PROVISIONAL) |
| `47fb36e613` | 2026-11-17 | merge: main (77f24096) into the CON-046 env-gates vehicle (PR #22; PROVISIONAL) |
| `58739150a2` | 2026-11-17 | docs(qa): CON-456 round 6, keep mutant definitions out of the full-suite census (PROVISIONAL) |
| `e1053b962b` | 2026-11-17 | docs(guide): sync the full-suite runner guide census block for the new differential test (CON-450 round 5; PROVISIONAL) |
| `7c86e7e3c4` | 2026-11-17 | docs(qa): round-5 evidence, follow-ups and tracker notes for the CON-402 fallout (PROVISIONAL) |
| `3c10fe101b` | 2026-11-17 | test(custody-r15): write the vector record in the process that runs the tool (CON-451 round 5; reviewer mutant RC1; PROVISIONAL) |
| `1e476a64c9` | 2026-11-17 | fix(census): compare the censuses with the interpreter, not one spelling at a time (CON-450 round 5; R4-1..R4-4, GM1/GM3/GM4; PROVISIONAL) |
| `26eec8ed9c` | 2026-11-17 | docs(qa): CON-456 round 6 evidence, tracker note, CHANGELOG, r5 README correction (PROVISIONAL, gate-logic/host-only) |
| `35e7f0d5d1` | 2026-11-17 | build(workable-items): rebuild tracked binaries and source hash (CON-456 round 6, PROVISIONAL) |
| `b85212ebac` | 2026-11-17 | merge: main (77f24096, PRs #14 #20 #16 #15 landed) into the CON-453 gitleaks-attributes vehicle (PR #19; PROVISIONAL) |
| `77f240969f` | 2026-11-17 | Merge pull request #15 from HelixDevelopment/task/CON-519-sync-all-upstreams |
| `5fa3285a3f` | 2026-11-17 | fix(lander): README badge row and env-read allowlist row after the main merge (PR #15; PROVISIONAL) |
| `d2d1dd7a44` | 2026-11-17 | merge: main (9204ef4f, PRs #14 #20 #16 landed) into the CON-519 sync-all-upstreams vehicle (PR #15; PROVISIONAL) |
| `9204ef4f78` | 2026-11-17 | Merge pull request #16 from HelixDevelopment/task/CON-512-release-prep |
| `bc75e5ffe6` | 2026-11-17 | config(full-suite): manifest rows for the four CON-512 release tests (PR #16; PROVISIONAL) |
| `cd95a505b0` | 2026-11-17 | merge: main (6429a046, PR #14 and #20 landed) into the CON-512 release-prep vehicle (PR #16; PROVISIONAL) |
| `6429a04657` | 2026-11-17 | Merge pull request #20 from HelixDevelopment/task/CON-PENDING-JEV-decision-layer-r14 |
| `fe8aad96cd` | 2026-11-17 | config(gate-env-allowlist): cover two Jev decision-layer reads found by the lander (PR #20; PROVISIONAL) |
| `e61dbba510` | 2026-11-17 | merge: main (PR #14 landing 2c3b8e9a) into the Jev decision-layer vehicle (PR #20; PROVISIONAL) |
| `2c3b8e9a88` | 2026-11-17 | Merge pull request #14 from HelixDevelopment/task/CON-402-git-env-fallout |
| `2d457f0787` | 2026-11-17 | fix(sync): drop the shlex import the gate refuses; POSIX quoting helper for the restore command (CON-519, PROVISIONAL) |
| `e69de2d5e8` | 2026-11-17 | fix(workable-items): fenced item-shaped lines mint no item in parseIssues/parseFixed (CON-456 round 6, PROVISIONAL) |
| `adcf0aa7dc` | 2026-11-17 | fix(release): fact-output integrity, calendar dates, reviewer mutants adopted (review of f4c6e8ab, round 3; PROVISIONAL) |
| `b51cb89122` | 2026-11-17 | test(workable-items): fence mask case, shorter run does not close (CON-456 round 6, PROVISIONAL) |
| `28ffcd7e1b` | 2026-11-17 | fix(workable-items): one fence-aware definition of an item's own lines; CRLF endings kept (CON-456 round 6, review r5 F1/M1/M2, PROVISIONAL) |
| `05048e1b09` | 2026-11-17 | fix(validation): CON-521 checker docstring: no "git" token outside a scrubbed file (git-env census; PROVISIONAL) |
| `d607b405a3` | 2026-11-17 | test(workable-items): CON-456 round 6 RED tests, fenced owned-looking lines, reviewer mutants RV4/RV6/RV9/RV10, CRLF (PROVISIONAL) |
| `f4c63c2e8a` | 2026-11-17 | docs(full-suite): regenerate the guide census after the main merge (CON-519, PROVISIONAL) |
| `e3c5a5589b` | 2026-11-17 | docs(qa): CON-402 fallout round 4 README: describe the double-run evidence (PROVISIONAL) |
| `786efbb08d` | 2026-11-17 | docs(qa): CON-402 fallout round 4 double-run evidence (gates and ten suites twice, normalised run 1 == run 2; PROVISIONAL) |
| `1859a37cd6` | 2026-11-17 | Merge main (33b33d26) into sync-r14 (CON-519, PROVISIONAL) |
| `0cba0ddbde` | 2026-11-17 | fix(sync): round-14 review fixes RV13-1..6 for sync-all-upstreams (PROVISIONAL, gate-logic evidence) |
| `f95396bcfc` | 2026-11-17 | fix(validation): CON-521 verification line checker round 10: body alphabet, structure bound, document check (review r9; PROVISIONAL) |
| `6a78f72844` | 2026-11-17 | docs(qa): round-4 evidence for the CON-402 fallout (class instrument, RED/GREEN, history note, follow-ups; PROVISIONAL) |
| `2d3b92ba56` | 2026-11-17 | docs(tracker): CON-251 history note for the CON-402 fallout vehicle (R3-6; no history rewrite; PROVISIONAL) |
| `6cddda78fc` | 2026-11-17 | test(custody-r15): record the vector in the process that runs the case (CON-451; R3-4; PROVISIONAL) |
| `def81a7088` | 2026-11-17 | fix(census): read shell files as bash does, from a closed allow-list (CON-450 round 4, structural; R3-1, R3-2, R3-5; PROVISIONAL) |
| `47244803c7` | 2026-11-17 | docs(qa): CON-456 round 5 evidence and CHANGELOG entry (PROVISIONAL, gate-logic/host-only) |
| `1e90804c79` | 2026-11-17 | revert(workable-items): field-only update keeps body_md byte-identical (CON-456 round 5, PROVISIONAL) |
| `9eca29c83c` | 2026-11-17 | merge: main 33b33d26 into the Jev round-14 vehicle for its pull request (no conflicts; PROVISIONAL) |
| `c68d859903` | 2026-11-17 | test(workable-items): pin update's block-record check (CON-456 round 5 mutant OM11, PROVISIONAL) |
| `e48ca38f30` | 2026-11-17 | merge: main 33b33d26 into the CON-402 fallout round-3 vehicle for its pull request (no conflicts; PROVISIONAL) |
| `60b87d73b4` | 2026-11-17 | fix(workable-items): field updates patch their own metadata line (CON-456 round 5, PROVISIONAL) |
| `33b33d26e2` | 2026-11-17 | tracker: CON-513/514/515 to PROVISIONAL-DONE after merge e1dab6f8; file review follow-ups CON-527..CON-536 |
| `a81f3f13c6` | 2026-11-17 | fix(workable-items): body writers patch the body in place and change only the lines they own; ending a block removes its row (CON-456 round 5, structural; PROVISIONAL) |
| `a3ae8f9678` | 2026-11-17 | docs(qa): round-13 fresh-clone census and git-env run; correct the equivalent-mutant note |
| `652dd9af0e` | 2026-11-17 | docs(qa): round-3 double-run evidence for the CON-402 fallout (PROVISIONAL) |
| `93b70b3db3` | 2026-11-17 | docs(qa): round-13 evidence pack for sync-all-upstreams (PROVISIONAL) |
| `66fb5655c7` | 2026-11-17 | fix(qa-evidence): rename the round-2 .log.norm files to .txt; FU-5 measured sequence (R2-3, R2-8; PROVISIONAL) |
| `88fcff7548` | 2026-11-17 | test(custody-r15): both ME1 legs read one vector and assert it in the child (R2-6; PROVISIONAL) |
| `cc8a63b705` | 2026-11-17 | fix(safepath-census): class-exhaustive rules for the git-env scrub desugar (round 3, structural; PROVISIONAL) |
| `94c95d831d` | 2026-11-17 | docs(qa): CON-456 round 4 post-commit manifest census (966 files, PASS) |
| `ec1d0bf5c4` | 2026-11-17 | fix(workable-items): body writers keep engine-written detail lines; close removes the block record; state gates read the operative flags (CON-456 round 4) |
| `f4c6e8ab95` | 2026-11-17 | fix(release): v73.4 template delivery paragraph cites the 2026-11-16 decisions; test pins its status (F6, F7; PROVISIONAL) |
| `dfc6f8ac53` | 2026-11-17 | fix(release): derive_release_facts review fixes F1-F5, F8, F9 of the e5efbf77 review (PROVISIONAL) |
| `623626498f` | 2026-11-17 | test(review_record): record the TMPDIR topology class in the kill ledger and refuse non-owner-only ledgers (review F4-A; PROVISIONAL) |
| `c250c1d071` | 2026-11-17 | test(git-env layers): a fresh victim per layer measurement plus a polarity control (review F23-A, F23-B, F23-C; PROVISIONAL) |
| `2f4d772cac` | 2026-11-17 | fix(safepath-census): refuse the CON-402 shell desugar when _ge_v can carry an attribute (review F1-A class; F1-B, F1-C, F1-E; PROVISIONAL) |
| `ea667a9dff` | 2026-11-17 | docs(qa): r9 evidence: second suite run, gates, merge test (CON-521; PROVISIONAL) |
| `e5efbf77fc` | 2026-11-17 | fix(release): v73.4 entry template states the declared pull-request delivery mode (CON-512; PROVISIONAL) |
| `0322216549` | 2026-11-17 | fix(release): derive_release_facts counts only real verification lines, and flags a retest item that is not evidence (PROVISIONAL) |
| `80cb66f901` | 2026-11-17 | fix(sync): symbolic refs, literal paths and verified staging, closed shapes (review round 13; PROVISIONAL) |
| `85d8d1a7e4` | 2026-11-17 | fix(pvl): round 9 allowlist-first checker, five readings incl. the export reader (CON-521; PROVISIONAL) |
| `24a1769092` | 2026-11-17 | docs(jev): round-14 pack: gate runs 4 and 5 on the fix commit (identical, every check rc=0) |
| `5af9e126e5` | 2026-11-17 | docs(jev): round-14 pack: diagram source as Markdown (git-env census FAIL on c67876a4); gates census step shows reasons |
| `c67876a4a3` | 2026-11-17 | docs(jev): round-14 evidence pack (two final passes SAME, mutant chain, gates twice; PROVISIONAL) |
| `e1dab6f8a3` | 2026-11-17 | merge: land release-machinery B-M1, B-M4, B-M2 (stack prefix 85f4e880, GO-with-follow-ups) without B-M3; PROVISIONAL |
| `c27b123db0` | 2026-11-17 | docs(qa): CON-456 round-3 evidence (PROVISIONAL) |
| `71105e2686` | 2026-11-17 | fix(workable-items): CON-456 round 3 (Bug template round trip, obsolete-details inputs, nextID overflow, block details kept; PROVISIONAL) |
| `a92573c4df` | 2026-11-17 | docs(tracker-intake): round-11 evidence pack README and checksums (PROVISIONAL) |
| `ff10e15d82` | 2026-11-17 | fix(tracker-intake): leak scan reads non-UTF-8 diffs; remint fixture models an older-engine close (round 11; PROVISIONAL) |
| `46e4c893b4` | 2026-11-17 | test(jev): round-14 sweep as three heavy entries, first-run account corrected (nine cells), row R14-7 (M9) |
| `eb672ba755` | 2026-11-17 | docs(qa): CON-046 round 14 run evidence: targeted runs, normalised log hashes, keep-green on the merged head (PROVISIONAL) |
| `87238dc238` | 2026-11-17 | merge: origin/main (ebd8818c) into the Jev round-14 vehicle; vehicle items cited as CON-PENDINGjev1 to CON-PENDINGjev6; §11.4.291 refinement note amended (Revision 98) |
| `4989c322cd` | 2026-11-17 | fix(gitleaks): git attributes, textconv, grafts, shallow and merge-only secrets no longer hide secrets from both history scanners (CON-453; PROVISIONAL) |
| `99dc2cdbbd` | 2026-11-17 | merge: bring fix/con402-fallout-r2 up to main ebd8818c |
| `e44b74d143` | 2026-11-17 | docs(qa): CON-456 round-2 evidence on the merge commit (PROVISIONAL) |
| `2b0ee94726` | 2026-11-17 | fix(jev): start intents name a gated start process; a dead starter's intent is judged only after its start is over (round 14, review R13-B1; PROVISIONAL) |
| `1eae120b94` | 2026-11-17 | merge: origin/main into task/CON-456-engine-id-grammar (CON-456 round 2; PROVISIONAL) |
| `de3ba5d177` | 2026-11-17 | fix(workable-items): judge the whole item before every write; md-to-db atomic across documents (CON-456 round 2; PROVISIONAL) |
| `529d8903bc` | 2026-11-17 | docs(pvl): CON-PENDINGpvl8 r8 evidence note renamed to .txt (git-env census closed-world extension list; PROVISIONAL) |
| `a9650d4055` | 2026-11-17 | docs(pvl): CON-PENDINGpvl8 r8 evidence and README (review r7 F1-F10; PROVISIONAL) |
| `1f0dea793b` | 2026-11-17 | test(review_record): regenerate the sub-clause kill ledger after CON-402 (audit F4; 345 rows, control GREEN 460 checks across 13 suites, no skipped legs; PROVISIONAL) |
| `a86caff281` | 2026-11-17 | merge: fix8m (origin/main 2ca50ac4 merged into the r7 head) into the CON-PENDINGpvl8 r8 vehicle (no conflicts; PROVISIONAL) |
| `fc41cc7538` | 2026-11-17 | fix(pvl): CON-PENDINGpvl8 r8 structural round, every comment refused, characters read through an ICU reading table, two readings (review r7 F1-F10; PROVISIONAL) |
| `ffda6a9b17` | 2026-11-17 | fix(tracker-intake): merged-tree git-env census and manifest note (round 11; PROVISIONAL) |
| `eab6d0f1f5` | 2026-11-17 | fix(tracker-intake): re-plan the landing against main ebd8818c; CON-262 carries both sides' text (round 11; PROVISIONAL) |
| `8be0c9c64a` | 2026-11-17 | merge: origin/main 2ca50ac4 into the CON-423 r7 vehicle (data and doc conflicts resolved; PROVISIONAL) |
| `b570e74687` | 2026-11-17 | merge: integrate origin/main ebd8818c into the tracker-intake vehicle (round 11; PROVISIONAL) |
| `0776fff6d8` | 2026-11-17 | fix(workable-items): tracker-intake round 11, one shared credential primitive, supersede backing in the shared dup rules, re-plan on 3e5e7e7d (PROVISIONAL) |
| `e8a2df220e` | 2026-11-17 | fix(sync): exact object names and exact upstream lookup, real history only, placeholder follow-up ids (review round 12; PROVISIONAL) |
| `ebd8818cd1` | 2026-11-17 | tracker: file the CON-443/CON-444 review follow-ups (CON-522..CON-526) and link F6 to CON-444 (section 11.4.214 dedupe; PROVISIONAL) |
| `22de662cc0` | 2026-11-17 | merge: land the CON-443/CON-444 vehicle (drift checks on the pull-request landing path, one shared check list; head f27f64c5, GO-with-follow-ups); PROVISIONAL |
| `d3fa27ac4c` | 2026-11-17 | merge: origin/main 2ca50ac4 into task/CON-456-engine-id-grammar |
| `89ee51abd1` | 2026-11-17 | merge: integrate origin/main d6425362 into task/CON-456-engine-id-grammar |
| `2ca50ac489` | 2026-11-17 | tracker: file CON-520 (codegraph per-unit timeout budget) and CON-521 (rehearsal-fix checker vehicle r7); link CON-166, CON-167, CON-513, CON-517 (section 11.4.214 dedupe; PROVISIONAL) |
| `49c15b1564` | 2026-11-17 | fix(workable-items): one id grammar; add refuses ids the trackers cannot round-trip, validate and md-to-db report silent drops (CON-456; PROVISIONAL) |
| `d64253629b` | 2026-11-17 | tracker: file the v73.4 release-prep gaps (CON-511..CON-519) and link CON-381, CON-479, CON-379 (section 11.4.214 dedupe; PROVISIONAL) |
| `3a5b462df0` | 2026-11-17 | fix(pvl): CON-423 r7 structural round, checker reads a markdown-it-py CommonMark parse (review r6 I-1..I-3, M-1..M-5; PROVISIONAL) |
| `f27f64c581` | 2026-11-16 | chore(qa): canonical git-env scrub in the determinism helper; evidence copy not executable (CON-443, PROVISIONAL) |
| `60177435e2` | 2026-11-16 | docs(tracker): file CON-510, test_io_trace_build_map_r6_regression.sh fails on this host because unshare cannot write uid_map (section 11.4.214 deduped) |
| `f1b6c351ed` | 2026-11-16 | test(release): fast-forward landing path and PR candidate-moved cases; evidence and tracker for CON-443/CON-444 (PROVISIONAL) |
| `d9943fccdc` | 2026-11-16 | docs(tracker): file the live host inventory findings as CON-506 to CON-509; link the repository-move finding to CON-503 (section 11.4.214) |
| `6f7bcb7151` | 2026-11-16 | docs(tracker): file the PR-delivery round-3 review follow-ups as CON-499 to CON-505 (section 11.4.214 deduped) |
| `83d3808aaa` | 2026-11-16 | merge: land the pull-request delivery declaration vehicle round 3 (section 11.4.297(D)(6) amendment); re-mint CON-PENDINGprdecl/prgate/prauth as CON-496/497/498; PROVISIONAL |
| `955ec596ab` | 2026-11-16 | docs(tracker): file the fastcycle (fc097) review and author follow-ups as CON-487 to CON-495; link six existing items (section 11.4.214) |
| `f090d0823a` | 2026-11-16 | merge: land the fastcycle vehicle (CON-097, CON-262, CON-092, CON-093, CON-243) onto main; PROVISIONAL |
| `a907afeee8` | 2026-11-16 | docs(tracker): file CON-486, eight squashed vehicle landings since v73.3 leave the reviewed heads off main (operator decision open) |
| `6be408092b` | 2026-11-16 | merge: CON-046 round 14 onto main 3e5e7e7d (PROVISIONAL) |
| `b3d3e738c9` | 2026-11-16 | merge: bring fix/con402-fallout up to main 3e5e7e7d |
| `ee2470e3af` | 2026-11-16 | fix(gates): CON-046 round 14 structural fixes for review r13 R13-1..R13-8 (PROVISIONAL) |
| `695de4d91b` | 2026-11-16 | fix(release): drift checks on the pull-request landing path; one shared check list (CON-443, CON-444; PROVISIONAL) |
| `9de9341e6a` | 2026-11-16 | fix(validation): CON-423 round 6 fixes for the r5 review (lone CR, second reader, WAL snapshot, typed values, hour 24, status spacing, RV07; PROVISIONAL) |
| `3e5e7e7d4e` | 2026-11-16 | docs(tracker): file the CON-479 review follow-ups as CON-480 to CON-485 (PROVISIONAL) |
| `a6f976818e` | 2026-11-16 | merge: land the GitVerse release-verification fix (annotated tag peeled via commits/{tag-object-sha}) onto main; re-mint the placeholder as CON-479 (PROVISIONAL) |
| `5fc0cef925` | 2026-11-16 | fix(forge): GitVerse leg reads an annotated tag's commit via commits/{tag-object-sha}; release-ensure no longer always UNVERIFIED-COMMIT (CON-PENDINGgv; PROVISIONAL) |
| `516207f2e3` | 2026-11-16 | docs(qa): sync-all-upstreams review round 11 evidence pack (PROVISIONAL) |
| `7967fbdf62` | 2026-11-16 | docs(qa): CON-423 r5 evidence: two full runs compared, harness outputs, mutants, real-database verdicts (PROVISIONAL) |
| `1dfbb4d19b` | 2026-11-16 | docs(tracker): file the CON-435 review follow-ups (CON-454 to CON-459), the 16 parked class D refs (CON-460 to CON-475) and the 3 parked guard vehicles (CON-476 to CON-478) for v73.5; correct the stale CON-435 text (review F7) (PROVISIONAL) |
| `8d86c8ef15` | 2026-11-16 | docs(qa): round-3 evidence for the pull-request delivery vehicle (PROVISIONAL) |
| `2ad83e180c` | 2026-11-16 | merge: land the CON-435 fix (gitleaks_run_scan.sh exports GIT_NO_REPLACE_OBJECTS) onto main; re-mint CON-PENDINGcon435 as CON-453 (PROVISIONAL) |
| `d5d25e3f83` | 2026-11-16 | fix(fastcycle): git-env scrub line in the two CON-097 rename tests (git-env census) |
| `ce8e78cd39` | 2026-11-16 | docs(tracker): schedule real verification jobs for 27 Ready-for-testing items; CON-190 and CON-191 back to In progress (PROVISIONAL) |
| `712b901b7b` | 2026-11-16 | merge: integrate origin/main cb7008c4 into the CON-097 fastcycle vehicle |
| `ce3dfaea5a` | 2026-11-16 | docs(tracker): file the drift-seam review follow-ups and the 2026-11-16 audit items as CON-443 to CON-452; link F4/F5/F6 to CON-251/CON-144/CON-379 (PROVISIONAL) |
| `85f4e88098` | 2026-11-16 | fix(release): gitea token variable is required per spec and bound to its host (B-M2) |
| `8f3607f288` | 2026-11-16 | fix(fastcycle): canon root from the test's own path, 77 is SKIP in run_all, section-level consumer skips (CON-097, CON-262, CON-092, CON-093; PROVISIONAL) |
| `8a546620c1` | 2026-11-16 | fix(validation): CON-423 r5 closed-grammar verification-line checker, CommonMark line model, generated inventory and paired mutants (PROVISIONAL) |
| `87923dc69e` | 2026-11-16 | fix(release): placeholders in a release entry are refused unless --draft; tag_and_release refuses a draft render (B-M4) |
| `6c74389811` | 2026-11-16 | merge: land the drift-seam vehicle onto main (audit 2026-11-16 F5/F6/F7/F10; PROVISIONAL) |
| `55b225f154` | 2026-11-16 | fix(gitleaks): gitleaks_run_scan.sh reads stored objects, not refs/replace (CON-435; PROVISIONAL) |
| `9442791dff` | 2026-11-16 | fix(jev): round 13 structural fixes for the round-12 review (durable start intent, one census definition, mutant kills; PROVISIONAL) |
| `87d61ba4ca` | 2026-11-16 | fix(release): retest verdict words come from the full-suite runner; gap verdicts render as gaps (B-M1) |
| `652023e865` | 2026-11-16 | docs(qa): CON-423 r5 class definition and closed grammar, written before the code (PROVISIONAL) |
| `1059b57ff7` | 2026-11-16 | merge: CON-423 r4 bundle (0f56790a) onto latest main cb7008c4 (PROVISIONAL) |
| `70860528c6` | 2026-11-16 | fix(pr-delivery): round 3 — account-name gate reads SQLite cells, refuses symlinked or misplaced configs, scans index and path names; §11.4.297(D)(6) author-only reviewer list; delivery.conf merge window 24 h (PROVISIONAL) |
| `cb7008c4e3` | 2026-11-16 | docs(tracker): file the CON-425 review follow-ups as CON-435 to CON-442; CON-425 stays In progress (PROVISIONAL) |
| `0b336ac019` | 2026-11-16 | fix(release,tests): landing seam runs the derived-file drift checks; tripwire T4 and scanner e2e legs adapt to the host (audit 2026-11-16 F5/F6/F7/F10; PROVISIONAL) |
| `5999ff0570` | 2026-11-16 | merge: land CON-425 history-scan replace-ref fix onto main (PROVISIONAL) |
| `9346519605` | 2026-11-16 | Merge pull request #13 from HelixDevelopment/task/ATM-2191-constitution-cmd-mutation-shards-r2 |
| `9c79dbe576` | 2026-11-16 | Merge main (cc51c320) into task/CON-423-pr-delivery-declaration for round 3 |
| `6952c6da83` | 2026-11-16 | fix(fastcycle): guard-viability mutants strip the CON-402 scrub layer too (audit F2, F3; PROVISIONAL) |
| `88935fd495` | 2026-11-16 | fix(fastcycle): safepath census models the exact CON-402 git-env scrub (audit F1; PROVISIONAL) |
| `778debdbf1` | 2026-11-16 | fix(security): history scan reads stored objects, lists replace refs (CON-425; PROVISIONAL) |
| `0f56790a60` | 2026-11-16 | chore(qa): drop duplicate engine copies from the CON-423 r4 run logs |
| `dfdbfa8ab4` | 2026-11-16 | fix(validation): rebuild the verification-line checker on one scan (CON-423 review r3; PROVISIONAL) |
| `4bdad273f2` | 2026-11-16 | test(constitution-cmd): judge each mutation shard by its summary line and check its selection count |
| `9203f677d1` | 2026-11-16 | test(constitution-cmd): run the mutation test as four full-suite shards under the 900 s unit limit |
| `cc51c3200e` | 2026-11-16 | docs(tracker): file the CON-423 secscan review follow-ups as CON-425 to CON-434; CON-423 In progress (PROVISIONAL) |
| `38c803989d` | 2026-11-16 | fix(security): name the real tracker id CON-423 instead of CON-PENDING-secscan (review follow-up F1; PROVISIONAL) |
| `f4fc7215f4` | 2026-11-16 | merge: secscan exact-match deadlock fix onto latest main (CON-423; PROVISIONAL) |
| `3e1d18ebfb` | 2026-11-16 | Merge origin/main (9f9f808b) into the CON-423 r4 remediation |
| `662edb3e21` | 2026-11-16 | fix(release): CON-423 review r2 remediation r3 (B2 structural: positive shapes, leading-word rule, split and fold; PROVISIONAL) |
| `94a73402a9` | 2026-11-16 | fix(qa): git-env scrub line in the stored wchan probe copy of the secscan deadlock evidence (PROVISIONAL) |
| `5fed41df00` | 2026-11-16 | fix(security): history_secret_scan exact-match pass no longer deadlocks on thousands of blobs; --exact-only; short-value limit documented and tested (PROVISIONAL) |
| `9f9f808b6e` | 2026-11-16 | Merge pull request #11 from HelixDevelopment/task/ATM-2189-f3a-registry-login-kill |
| `fbc87ef81d` | 2026-11-16 | fix(gates): mutant F3a of test_registry_login_mutation_test.sh is killed (auth-value control characters were asserted only through rc 2) |
| `78e3d9fd83` | 2026-11-16 | fix(delivery): CON-424 account-name gate reads the root-level config, leaves it and SQLite DBs out of --changed-since; record operator decisions round 2 (CON-423, CON-425; PROVISIONAL) |
| `f22f9d616b` | 2026-11-16 | Merge pull request #10 from HelixDevelopment/task/ATM-2183-n04-port |
| `8eb3b28dae` | 2026-11-16 | Merge remote-tracking branch 'origin/main' into jev-r13 |
| `bd2ce25955` | 2026-11-16 | fix(tracker-intake): round 10 (secret class closed in lint and scan, every reviewer mutant killed, re-mint xref by identity and shared dup rules, GIT_* scrub, git-env census green on the merge onto f67d926c; PROVISIONAL) |
| `5e70468230` | 2026-11-16 | docs(delivery): declare pull-request delivery (§11.4.297) for this repository, landing guide, tracker CON-423/CON-424 (PROVISIONAL) |
| `7b8e99de9e` | 2026-11-16 | Merge origin/main (bbdf4ac1, PR #9 F9/F9b/L8) into the CON-423 r2 remediation |
| `357e837db7` | 2026-11-16 | docs(tracker): CON-423 review r1 remediation record (r2 evidence, CON-423 and CON-427 text, state sha256) |
| `ed6a21e023` | 2026-11-16 | fix(release): CON-423 review r1 remediation (B1 placeholder-proof verification lines; M1-M4, M7, M8) |
| `11287c2ca9` | 2026-11-16 | fix(hooks): N-04 port (patches A and B) |
| `eda97c9e2d` | 2026-11-16 | fix(sync): drop the empty-name guard that the full-ref check subsumes; retarget mutant P32 (round 11) |
| `bbdf4ac198` | 2026-11-16 | Merge pull request #9 from HelixDevelopment/task/ATM-2190-pr0b-f9-f9b-l8 |
| `2a599a7822` | 2026-11-16 | Merge rehearsal v73.4 tooling fix (CON-423) onto main |
| `2bf4b96f0d` | 2026-11-16 | fix(constitution): F9, F9b and L8 (PR-0b) |
| `9fc9c904da` | 2026-11-16 | Merge pull request #8 from HelixDevelopment/task/ATM-2188-label-sync-hooks-host-bash |
| `5e623b36d4` | 2026-11-16 | docs(tracker): CON-423 to Ready for testing with its evidence (docs/qa/rehearsal_v73_4_fix) |
| `50043a16fb` | 2026-11-16 | docs(tracker): file the v73.4 rehearsal follow-ups CON-424..CON-427 (D7, D8, D11, engine description coupling) |
| `ce615e62b2` | 2026-11-16 | fix(tracker): CON-423 D2 every Ready-for-testing and In-testing item names its verification job; checker and test for the class |
| `3b9587934e` | 2026-11-16 | fix(release): CON-423 rehearsal tooling defects D3, D4, D5, D9, D10 (dry-run probes, pre-release plan field, --draft, bare cut_date, one remote per repository) |
| `c04558254c` | 2026-11-16 | Jev S3/S4 round 12: merge main 09d3ad2f, fix review of a1eeb0d7 (PROVISIONAL) |
| `7dd68968ad` | 2026-11-16 | fix(hooks): test_label_sync_hooks.sh runs on the host bash (no time keyword, core-count fixture) |
| `e3f1566170` | 2026-11-16 | Merge pull request #7 from HelixDevelopment/task/ATM-1875-pr0v3-main-repair |
| `da7cb99155` | 2026-11-16 | fix(readme): the Progressive rules fact states the two id sets, not a difference between equal counts |
| `23401e49e7` | 2026-11-16 | docs(tracker): file the v73.4 rehearsal tooling defects D2-D5, D9, D10 as CON-423 (In progress) |
| `1c24851502` | 2026-11-16 | fix(constitution): repair main's manifest and badge drift (PR-0 v3, N-03) |
| `e1e4d10c09` | 2026-11-16 | test(sync): kill AB08 (multi-line symbolic-ref answer outside refs/heads/ is malformed); close the layout file (round 11; PROVISIONAL) |
| `51a897c857` | 2026-11-16 | fix(sync): read the full branch ref, keep its case, scrub git env, file follow-ups (review round 11; PROVISIONAL) |
| `9ea91d3db9` | 2026-11-16 | merge: integrate main (09d3ad2f) into the sync-all-upstreams vehicle (round 11) |
| `09d3ad2f55` | 2026-11-16 | docs(tracker): file the glpre+reltpl review follow-ups as CON-418 to CON-422, link them from CON-416 and CON-417 (PROVISIONAL) |
| `3f37d8d67a` | 2026-11-15 | fix(release): retest_statement manual key, verdict-checked; template no longer lets (L7) ride open (CON-417; PROVISIONAL) |
| `5296e74d2a` | 2026-11-15 | fix(release): GitLab pre-release marked by title and description, read back through nt (CON-416; PROVISIONAL) |
| `457ff31e43` | 2026-11-16 | merge: CON-046 r13 vehicle (22c07d7b) onto main 65ebc179 for the r14 structural round (PROVISIONAL) |
| `65ebc17977` | 2026-11-16 | docs(tracker): file the CON-412 multiforge review follow-ups as CON-413 to CON-415, link N1 to CON-407 (PROVISIONAL) |
| `e58795501b` | 2026-11-15 | feat(forge): CON-412 multi-forge release tool (REST over curl for GitHub, GitLab, Codeberg, git.m3w.org, GitFlic, GitVerse); rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) |
| `22c07d7b86` | 2026-11-16 | docs(CON-046): round 13 evidence; targeted set six times byte-identical on eb3dc44d; tracker note through the engine (PROVISIONAL) |
| `2b6e6ec7af` | 2026-11-16 | merge: vehicle targeted-run fixes (eb3dc44d) into the f67d926c merge |
| `eb3dc44dd8` | 2026-11-16 | fix(CON-046): targeted-run findings: Cf/Co/Cn authoriser killers, probes defined at top level, redundant skeleton NFD calls removed (PROVISIONAL) |
| `afebfbd311` | 2026-11-16 | docs(qa): sync-all-upstreams round 10 post-merge evidence (PROVISIONAL) |
| `2170f21c63` | 2026-11-16 | merge: integrate main (f67d926c) into the sync-all-upstreams vehicle (round 10) |
| `dfd235e5f4` | 2026-11-16 | fix(sync): review round 10 (RV9-1..RV9-4 tests for every lock/path parameter, RV9-6 limit pinned; PROVISIONAL) |
| `76b2b544a6` | 2026-11-15 | merge: vehicle needle fix into the f67d926c merge |
| `21d726bcbc` | 2026-11-15 | test(CON-046): site-lint control needle 3 accepts a lettered row id (PROVISIONAL) |
| `a1eeb0d7c1` | 2026-11-15 | docs(jev): round 11 evidence, R11-11 (kills W07), CHANGELOG, §11.4.291 refinement note, governance guide (PROVISIONAL) |
| `68a62e86a8` | 2026-11-15 | merge: vehicle site rows S029a..S029c into the f67d926c merge |
| `42a72131e5` | 2026-11-15 | fix(CON-046): site rows S029a..S029c for the unborn-base object-format arms (PROVISIONAL) |
| `4ca44dcc9c` | 2026-11-15 | fix(git-env): census reads `git merge-base` as a read; exemption rows for the CON-046 pin gate, hook, site lint, adopted probes and recorded evidence tools (PROVISIONAL) |
| `ad21e50836` | 2026-11-15 | merge: main f67d926c into the CON-046 round-13 vehicle; tracker rebuilt from main's database through the engine (CON-280, CON-281) |
| `8304c6e4dc` | 2026-11-15 | fix(CON-046): round 13 authoriser identity by NFKC caseless + UTS #39 skeleton from a pinned table; LC_ALL=C; unborn base without hash-object (review r12 R12-1..R12-5, N1; PROVISIONAL) |
| `d3e9c47c9f` | 2026-11-15 | merge: origin/main (f67d926c) into the Jev round-11 vehicle; re-mint the five Jev items as CON-412 to CON-416; git-env census fixes |
| `8f688bf19a` | 2026-11-15 | fix(tracker-intake): round-9 structural answer to the round-9 review (one key classifier, front end reads marks, fillers and three decoding layers; supersede, foreign-id annotation and duplicate resolution at landing; landed result linted; census gap 0 fp 0; PROVISIONAL) |
| `bed628d228` | 2026-11-15 | fix(jev): round 11 - a stop never deletes a set a later start may have brought up; refused starts never constitution-started (review of aaa2b3b0, R10-1 to R10-4; PROVISIONAL) |
| `f67d926cb4` | 2026-11-15 | docs(tracker): file the CON-402 review follow-ups as CON-403 to CON-410 and mint CON-411 for the manifest/sonarqube vehicle (PROVISIONAL) |
| `3281d92efa` | 2026-11-15 | fix(git-env): CON-402 ambient git variables never redirect a write into a foreign repository; closed-world census over every tracked code file; rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) |
| `f6fced12ed` | 2026-11-15 | merge: main e90d4aea into the Jev S3/S4 vehicle; re-mint the five items as CON-402..406 (round-11 landing, second) |
| `e90d4aeaf4` | 2026-11-15 | feat(security): CON-401 forge branch protection, Actions inventory and pinned disable, read-only history secret scan; rounds 1-3 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) |
| `45c3769af9` | 2026-11-15 | merge: main bcac0882 into the Jev S3/S4 vehicle; re-mint the five items as CON-401..405 (round-11 landing) |
| `c9b0de3539` | 2026-11-15 | docs(CON-046): round 12 evidence, targeted set three times, full screens 1 and 2, census, N1 locale finding (review r11 F1-F5; PROVISIONAL) |
| `aaa2b3b08d` | 2026-11-15 | Merge main (2031bc05) into the Jev S3/S4 vehicle; mint CON-388 to CON-392 (PROVISIONAL) |
| `4f57924acd` | 2026-11-15 | docs(jev): round-10 evidence checksums (census.md re-hashed; round3/README line updated after the R9-8 edit) |
| `1dcc8f9103` | 2026-11-15 | fix(jev): round 10 - one ownership rule for every start and stop result (review of 911c5b9a, R9-1 to R9-9; PROVISIONAL) |
| `8b45965d39` | 2026-11-15 | Merge origin/main (bcac0882) into sync-r9 |
| `90e9ee94d4` | 2026-11-15 | fix(sync): review round 9 (RV8-1 to RV8-4): every lock a write takes, half-applied writes keep the marker, one path-access layer (PROVISIONAL) |
| `bcac0882d3` | 2026-11-15 | docs(tracker): file wave 2 of the approved follow-ups as CON-388 to CON-400 (13 items, Queued) |
| `2031bc05a3` | 2026-11-15 | docs(tracker): file the approved follow-up wave as CON-315 to CON-387 (73 items, Queued) |
| `911c5b9a9c` | 2026-11-15 | fix(jev): S3/S4 round 9, structural: one mark per bounded call, no delete of a leased set, monotonic ages (review of 3bd53782, R8-1 to R8-8; PROVISIONAL) |
| `de89a60475` | 2026-11-15 | fix(tracker-intake): round-8 structural answer to the round-8 review (secret check rebuilt as front end, keyed extractors and one value classifier; class enumerated, census gap 0 fp 0; RL1-RL10 and RR1-RR9 killed; PROVISIONAL) |
| `6bf24d370e` | 2026-11-15 | Merge origin/main 584c287e into sync-r9 |
| `3e5b1a3c46` | 2026-11-15 | docs(qa): sync-all-upstreams round-8 evidence after merging origin/main (PROVISIONAL) |
| `112fc6ec73` | 2026-11-15 | Merge origin/main 464cd498 into sync-r8 |
| `a2455f5622` | 2026-11-15 | Merge origin/main d0a6832f into sync-r8 |
| `66591e5dc7` | 2026-11-15 | fix(sync): per-git-dir write-marker state machine, review round 8 (RV7-1..RV7-6; PROVISIONAL) |
| `584c287e6e` | 2026-11-15 | fix(install): CON-314 every timeout reachable from install/update/post-update hook/bootstrap ignores SIGTTIN/SIGTTOU, follow-ups rounds 1-2 squashed (reviewed r2 GO-with-follow-ups; PROVISIONAL) |
| `464cd49864` | 2026-11-15 | fix(workable-items): CON-313 restore CON-243 items.created_at through restore-created-at (CON-243 row only; PROVISIONAL) |
| `5da3950811` | 2026-11-15 | fix(workable-items): CON-313 close and sync md-to-db keep items.created_at, restore-created-at, rounds 1-4 squashed (reviewed r4 GO-with-follow-ups; PROVISIONAL) |
| `d0a6832f43` | 2026-11-15 | fix(install): CON-312 installer SIGPIPE under pipefail, review round 2 squashed (GO-with-follow-ups; PROVISIONAL) |
| `892aa4ea05` | 2026-11-15 | test(gates): CON-046 round 12, one killer per NFC call of the authoriser normalisation, reviewer mutants RVR11-01..07 adopted verbatim, NORM member kind (review r11 F1; PROVISIONAL) |
| `baa88df895` | 2026-11-15 | docs(qa): round-7 sync-upstreams evidence (RED, class inventory, mutants, 3x suites; PROVISIONAL) |
| `08e14d738c` | 2026-11-15 | merge: origin/main into sync-r7 (census line regenerated with --sync-guide; MANIFEST-OK) |
| `59f2cf094b` | 2026-11-15 | fix(sync): round 7 of the sync-upstreams review (RV6-1 to RV6-6; PROVISIONAL) |
| `b3e3142b34` | 2026-11-15 | fix(tracker-intake): round-7 answer to the round-6 review (secret-shape class enumerated and closed, deterministic re-mint fixture, RM1-RM8 killed; PROVISIONAL) |
| `3bd537821e` | 2026-11-15 | fix(jev): round-8 fixes for the review of c811d0cd: age-bearing fields stamped at write time, not process start (R7-A); docs and canon note corrected (R7-B); rows killing reviewer mutants OWN01/02/03/07/10/12 (R7-C); O6-1 and R7-G drafts (gate-logic evidence only, PROVISIONAL) |
| `ce13948327` | 2026-11-14 | docs(CON-046): round 11, three full screens on one day (2026-11-14) on head 0aaf3f95 |
| `763726e08c` | 2026-11-14 | fix(release): CON-234 release-tooling hardening, rounds 1-14 squashed (reviewed r14 GO-with-follow-ups; PROVISIONAL) |
| `29f9c7b900` | 2026-11-14 | fix(sync): round 6 of the sync-upstreams review (RV5-1 to RV5-10; PROVISIONAL) |
| `f4881591e1` | 2026-11-14 | feat(release): land_vehicle lander (rounds 4-6 squashed, reviewed r7 GO-with-follow-ups) |
| `0212612352` | 2026-11-14 | fix(workable-items): tracker-intake round 6 (review round 5 NO-GO answered; PROVISIONAL) |
| `53d4f58e1a` | 2026-11-14 | docs(sync): SYNC-R5-OPEN-5 names the suite that timed out for each mutant (M70 hardening, M73 faults; PROVISIONAL) |
| `7298fc818f` | 2026-11-14 | docs(sync): record SYNC-R5-OPEN-5 (timeout-only kills of M70/M73, a leaked mutant engine under timeout without -k; PROVISIONAL) |
| `5faecf9656` | 2026-11-14 | fix(sync): review round 4 structural fix (write-time re-reads, staged pins, linear redaction, capped reader, signals, askpass, protocol env, --out probe, per-repository locks; PROVISIONAL) |
| `aee7489f56` | 2026-11-14 | fix(tracker-intake): round-5 structural answer to the round-4 review (PROVISIONAL) |
| `c811d0cdba` | 2026-11-14 | docs(jev): round-7 evidence pack and CHANGELOG entry (CON-299 S3/S4) |
| `b652a293c6` | 2026-11-13 | Merge main (bd0036bd) into vehicle/sync-upstreams-r5 |
| `0685ab3149` | 2026-11-13 | test(jev): P72 host rows name the host row itself (CT04); P90 header states its round-6 result |
| `d62b42acdd` | 2026-11-13 | test(jev): P90 mutant row (NM07), bounded waits, contract-phrase P72 needles (NM14) |
| `78e6a216c0` | 2026-11-13 | fix(sync): review round 3 fixes (round 4, structural): an unreadable submodule is BLIND, head_after re-read after the pass, no detach of a submodule on a branch, a pipefail-safe partial-clone guard, an exact killpg guard and a call-site oracle in the gate, real exit 128 in the fault suite, and an unbounded userinfo redaction |
| `365f87dd56` | 2026-11-13 | test(jev): P89 header states what it does on the round-6 producer |
| `735d0069e1` | 2026-11-13 | test(jev): P89 kills mutant NM02 (an acquire's own reap after its capacity read) |
| `26893670f3` | 2026-11-13 | docs(jev): FAQ question 23 correction, the capacity source is vendored (revision 5) |
| `f8d3641768` | 2026-11-13 | fix(jev): stub comment cites §11.4.277(E) with its llmctl meaning (test_anchor_renumber_integrity) |
| `8855e8b165` | 2026-11-13 | fix(jev): round-7 structural fixes for capacity-aware placement (§11.4.291): whole (C) contract table checked, one freshness rule at plan and start mark, a pending-health floor when a mark is reaped; round-6 review findings NF-1..NF-3, T6-1, T6-2, O6-1 instrument, N6-b/c/e (gate-logic evidence only, PROVISIONAL) |
| `b48091ea37` | 2026-11-13 | fix(tracker-intake): round-4 structural answer to the round-3 review (PROVISIONAL) |
| `eb29803b0d` | 2026-11-13 | docs(jev): round-6 evidence pack and CHANGELOG entry (31 mutants: 29 killed, 2 proven equivalent, 0 survivors; RED 96 / 87 on the round-5 producer, GREEN 183 / 0 twice; run_all ran 36 failed 0 in both passes), two factual canon notes on §11.4.282 and §11.4.291 flagged for the independent review, the round-5 shellcheck claim corrected |
| `55fc8cd108` | 2026-11-13 | fix(jev): round-6 structural fixes for the review of 5a9e72be (R5-1 to R5-14, N5-2, RM13): no start after a start without a fresh capacity answer, the endpoint cache as a view derived from the lease registry with observation tickets and a start floor, https-only gateway, gate tests that cannot fall back to a PATH llmctl |
| `53b6d9edfb` | 2026-11-13 | fix(tracker-intake): round-3 answer to the round-2 review; operator decision 8 (PROVISIONAL) |
| `bc1a03a5f4` | 2026-11-13 | fix(sync): review round 2 fixes (round 3, structural): every git call is a typed answer or no answer with a declared ok set per call site (no answer makes the run BLIND, exit 6), one audited spawn point and one guarded signal point enforced by an AST allow-list gate, one guarded writer for every write, a structural URL-userinfo redactor, and the minor items |
| `63f80e5216` | 2026-11-13 | fix(tracker): tracker-intake round 2: answer review NO-GO (I1-I9, M4/M5), add intake content lint |
| `5a9e72be20` | 2026-11-13 | docs(jev): round-5 evidence pack and CHANGELOG entry (19 fixer mutants: 18 killed, 1 equivalent with probe evidence), the operator home path removed from the evidence pack (N2), the round-4 claim about every TAB read corrected, disposal docs use the real unit states, final run_all ran 35 failed 0 |
| `19996a2ec1` | 2026-11-13 | fix(jev): round-5 structural fixes for the review of da7d97da (R4-1 to R4-5, N1, R4M2, R4M12): real-shape llmctl capacity stub and instance states, one stop helper and one cache invariant (plus the held-degraded cache defect P50), no llmctl call under the lease lock, closed wrapper list in the wiring matcher, no real-tool lookup in the Jev tests |
| `b5a1815afb` | 2026-11-13 | fix(sync): review round 1 fixes: fetch never deletes, no hooks or fsmonitor, a timeout or unreadable HEAD is INCONCLUSIVE or attention never current, no clobbered ignored files, an AST allow-list gate, a shallow-source guard in the install fixture, and 23 new paired mutants |
| `da7d97daf3` | 2026-11-13 | docs(jev): round-4 evidence pack and CHANGELOG entry (R3-1 to R3-4, Y2/Y7/Y11, 20 fixer mutants: 18 killed, 2 equivalent), the round-3 mutant count corrected to 42 (X11b), final run_all ran 34 failed 0 |
| `7c7ec0c07b` | 2026-11-13 | fix(gates): the hermetic control needle of CM-JEV-BOOTSTRAP-IDEMPOTENT runs on the same PATH as the bootstrap runs, so a PATH that lets real tools through is reported blind (round-4 mutant Z1; mutation I) |
| `0aaf3f9561` | 2026-11-13 | chore(full-suite): manifest rows for the three sonarqube registry-login tests that main bd0036bd added without rows (verify-manifest was MANIFEST-MISMATCH on main), guide census block synced |
| `ec55c799cc` | 2026-11-13 | test(jev): S9 unterminated-quote cases (a hook whose command does not parse never runs the gate), kills the round-4 mutant Z11 |
| `15c01e5659` | 2026-11-13 | Merge remote-tracking branch 'gh/main' into vehicle/con046r7 |
| `a8c2570755` | 2026-11-13 | test(gates): pin mutation test treats a resource failure as INCONCLUSIVE and pins the clock to one injected instant (CON-046 r11, screen-3 follow-up) |
| `91fb5eda9b` | 2026-11-13 | fix(jev): round 4 - lease-less owned sets are disposed, the bootstrap gate is hermetic, wiring is matched structurally, empty TAB fields no longer shift (review R3-1 to R3-4, Y2/Y7/Y11) |
| `1752be7149` | 2026-11-13 | feat(sync): sync every upstream recursively, fast-forward only, wired into setup and the post-update hook, with tests of every type and 37 paired mutants |
| `1c9277b987` | 2026-11-13 | docs(jev): round-3 evidence pack, CHANGELOG entry, Constitution.md Last modified at the real UTC time, full-suite manifest row and guide census for the new test (review R2-4, R2-7 note, CON-299) |
| `1a3073229c` | 2026-11-12 | docs(tracker): register CON-299..CON-333 (tracker intake 2026-11-12) and restore the CON-046 description through the engine |
| `bd0036bdcd` | 2026-11-12 | fix(sonarqube): validate user and password separately, no IFS splitting of secrets (round-5 review I-1) |
| `3000a3726e` | 2026-11-12 | test(jev): kill the round-3 survivors X10, N11 and N13 (degraded join event, capacity refused at its own check, write_placement event guard); shellcheck directives in two new test blocks |
| `7f3ef9aeca` | 2026-11-12 | test(jev): self-test of the run_all fixture-server leak detector with a control needle (review R2-6, X19); t4_gate.sh SC2164 |
| `992200102e` | 2026-11-12 | fix(jev): a PreToolUse hook counts as wired only when its command word is jev-gate.sh (review R2-5, X16) |
| `dca85c67ea` | 2026-11-12 | fix(jev): a failed start whose cleanup stop also fails keeps an owned set that is retried, a join needs a live unit and a fitting verdict, and the placement event is a closed set (review R2-2, R2-3, X6, X7, nits) |
| `0856ad003d` | 2026-11-12 | fix(jev): the stage-3 probe signature is computed from the probe answers the stage produces, so a second run is a byte-stable no-change and a local health change re-runs the stage (review R2-1, X1) |
| `eef11df626` | 2026-11-12 | fix(sonarqube): unusable-but-configured credentials exit 2, never SKIP; classifier hardening (round-5 review) |
| `c24891972e` | 2026-11-12 | test(jev): the settings resolver consults a non-default SHARED_DIR (kills the mutant that ignores it), with a control (CON-299) |
| `88f62d2bd6` | 2026-11-12 | fix(jev): S3/S4 round 2 - stage-3 probe signature, stop_failed kept and retried, health from real gate rows, one settings resolver for status and cm_jev_wiring, pid-start lease identity, release of every set, join re-check, run_all leak check (CON-299) |
| `2717153b76` | 2026-11-12 | fix(sonarqube): DOCKER_AUTH_CONFIG config errors exit 2, SKIP only for helper/identity-token-only (round-4 review) |
| `ef64f5732f` | 2026-11-12 | fix(sonarqube): registry login review round 2 (no secret under xtrace in the library, registry charset on plain login, helper-only auth config as SKIP, verify masks env-file secrets, tests and mutants; PROVISIONAL) |
| `afa62fc920` | 2026-11-12 | fix(sonarqube): registry login review round 1 (wire into compose up, option hang, DOCKER_AUTH_CONFIG JSON, mode mask, xtrace, tests, anchor regeneration; PROVISIONAL) |
| `ff539dc898` | 2026-11-12 | feat(sonarqube): registry authentication for image-pulling scans (registry_login.sh, wired into the scan; section 11.4.184(J) extension; PROVISIONAL) |
| `dc654757a5` | 2026-11-12 | feat(jev): S3/S4 - 2xx-only reachability and exit 5 for a detected but not serving layer, default-on wiring under the 2026-11-12 operator decision, the capacity-gated placement producer jev-place.sh, per-(endpoint, model) calibration and the jev-status control view (CON-299) |
| `02c109350c` | 2026-11-12 | feat(upstreams): add the Codeberg upstream recipe (ssh://git@codeberg.org/HelixDevelopment/constitution.git, remote name codeberg) |
| `7bdffcf6b8` | 2026-11-12 | merge: main 66ad6efe into the CON-046 round-11 vehicle; tracker rebuilt from main's database through the engine (CON-280, CON-281, CON-046) |
| `f1b82af2d6` | 2026-11-12 | test(gates): NULROW (d) uses a 10-day expiry, so conf-nul-unchecked shows its fail-open direction (the three screens on ea84d591: I036b need fo, observed ch) (CON-280) |
| `ea84d59142` | 2026-11-11 | test(gates): CONFKEYNEAR gives the item_prefix arm a 10-day expiry and its own honoured exact key, so a near miss is refused only because the key is unknown (itemkey-prefix survived on the merged head) (CON-280) |
| `66ad6efef0` | 2026-11-11 | Merge vehicle/con030 (CON-030 round 8, head e5b1a74e) onto main f25acdee; re-mint the vehicle's tracker items CON-194..CON-198 as CON-290..CON-294 (section 11.4.214); register review r8 nits N1-N4 as CON-295..CON-298 |
| `b4ce135a27` | 2026-11-11 | merge: main f25acdee into the CON-046 round-11 vehicle; re-mint the vehicle items CON-194 -> CON-280 and CON-195 -> CON-281 (§11.4.214) |
| `02ec52bb32` | 2026-11-11 | fix(gates): round 11 of the CON-046 pin gate: one isspace normalisation for all four identity fields, UTC today, NUL bytes refused, a site table of every exact-compare and character-set site with a census and a control-needled site lint (CON-194) |
| `f25acdeeb1` | 2026-11-11 | docs(tracker): register the README-link review follow-ups F1 to F4 as CON-269 to CON-272 (Task, Queued, Low) |
| `abda0a23c7` | 2026-11-11 | Merge the README link bundle (4436af82) onto main 581a2939: link the 2026-11-11 operator-decisions record from the README Contents table (section 11.4.212), real Last-modified time 2026-11-11T15:49:59Z |
| `581a29394d` | 2026-11-11 | chore(full-suite): accept the excluded-set change (review_record_guard_analyzer.py, mutate_tier_legs.py, sweep_review_record_subclauses.sh) as i@mvasic.ru |
| `76584909e1` | 2026-11-11 | test(review_record): regenerate the sub-clause kill ledger on the round-7 tree (345 rows, 0 unlisted survivors, control GREEN 460 checks across 13 suites) |
| `e6ca0f1bf7` | 2026-11-11 | docs(tracker): CON-194 and CON-046 round-10 notes through the engine; three full screens pending at handback (CON-194) |
| `8bd53184b8` | 2026-11-11 | Merge main b20736f8 into vehicle/con033: CON-033 items re-minted CON-194..210 -> CON-249..265 (id history kept), R7 follow-ups CON-266..268 registered, review record added |
| `4436af825e` | 2026-11-11 | docs(readme): set the README Last modified field to the real UTC time of this commit (2026-11-11T15:49:59Z); the earlier value was a placeholder |
| `c0223046ce` | 2026-11-11 | docs(readme): link the 2026-11-11 relayed operator-decisions record from the Contents table (§11.4.212) |
| `b20736f84c` | 2026-11-11 | Merge vehicle/fix235: CON-235, CON-236 Ready for testing (provisional); follow-ups CON-246..CON-248 registered |
| `41abc25713` | 2026-11-11 | Merge vehicle/fix216: CON-216..CON-220, CON-222..CON-224 Ready for testing (provisional); CON-216 retyped Bug; CON-185 verification line corrected (rc 77); follow-ups CON-241..CON-245 registered |
| `6f82645144` | 2026-11-11 | docs(tracker): CON-216..CON-220, CON-222..CON-224 Ready for testing (provisional), with reproduction and investigation states and evidence |
| `232f5c4228` | 2026-11-11 | test(consumer_required): a skipped L29 leg reaches the verdict (exit 77, counted), the override is announced, RV-C pinned (CON-222..CON-224) |
| `1c6c4f375f` | 2026-11-11 | test(census): pin kill_session refusals, the STALE wiring of main(), KILLED-TIMEOUT staleness and the docstring scope (CON-217..CON-220) |
| `bf15deeb99` | 2026-11-11 | fix(host_report): a failed ps no longer reads as 0 threads in _read_ulimit_threads (CON-216) |
| `f1fd545599` | 2026-11-11 | Merge main 5fd6163e into vehicle/fix235 (CON-235, CON-236) |
| `bbf3613b68` | 2026-11-11 | docs(tracker,qa): CON-235 and CON-236 to In progress with reproduction and investigation records and RED/GREEN evidence (CON-235, CON-236) |
| `3eae13fc5d` | 2026-11-11 | test(full-suite): the mutation harness refuses a MUTANTS table with a duplicate mutant id before anything runs (CON-236) |
| `480f335c17` | 2026-11-11 | fix(full-suite): --accept-excluded-change refuses a symlinked excluded-set lock (fail closed) instead of replacing it (CON-235) |
| `8caefe6a7f` | 2026-11-11 | docs(qa): CON-046 round 10 RED/GREEN and reviewer-mutant evidence (CON-194) |
| `5fd6163e7c` | 2026-11-11 | docs(decisions): record the relayed operator decisions of 2026-11-11 and apply them to the tracker |
| `24bdca7824` | 2026-11-11 | docs(tracker,guide): land fu_c review follow-ups (CON-186, CON-188..191); register CON-235, CON-236 |
| `14353b055e` | 2026-11-11 | fix(gates): round 10 of the CON-046 pin gate mutation test, part 2: near-miss fixtures for every exact SHA equality, adopt RV9-05 verbatim (CON-194) |
| `9b2c3e8d07` | 2026-11-11 | Merge main be0d9f29 into the fu_c vehicle (CON-186..CON-191) |
| `be0d9f294f` | 2026-11-11 | Merge main 72a4bebb into vehicle/rel734 (v73.4 release tooling, CON-226); register review follow-ups CON-227..CON-234 |
| `72a4bebb0d` | 2026-11-11 | Merge main 24a00df7 into the fu_b vehicle (CON-183, CON-184, CON-185, CON-102 M6 partial); register review follow-ups CON-222..CON-225 |
| `71b1952b22` | 2026-11-11 | fix(gates): round 10 of the CON-046 pin gate mutation test: a boundary pair for every date and number compare, whitespace fixtures from all 29 isspace() characters, adopt RV9-02/RV9-10/RV9-11, state the eq-site claims as exit-equivalent only (CON-194) |
| `e5b1a74e88` | 2026-11-11 | CON-030 round 8 (review r7 H1, H3, H4, H5): marker_ignorable is pinned on every code point; RV7c adopted |
| `24a00df78f` | 2026-11-11 | Merge main 1ba493f2 into the fu_a vehicle (CON-159..CON-162); register review follow-ups CON-216..CON-221 |
| `f020d1ca53` | 2026-11-11 | test(tier): pin _store_tier forwarding of runner_uid/ranges/getpw to _path_tier (call-site survivors) |
| `1ba493f215` | 2026-11-11 | docs(tracker): CON-211 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) after review GO-with-follow-ups; register follow-ups CON-213 (M1 CON-172 link, operator decision UNCONFIRMED), CON-214 (M2 stale line citations), CON-215 (M3 empty CG_SAFE_PATCHES test + R4 mutant, nits N1-N3) |
| `96702413e4` | 2026-11-11 | test(fastcycle): Part 3b pins a path argument with a space; mutant M1G / reviewer M6 (for _fcr_p in $*) adopted as CON102-M6 and killed (CON-102, partial) |
| `ec58c0ae56` | 2026-11-11 | fix(release): derive_release_facts.sh never puts a value read from the tracker back into SQL text (security review finding) |
| `0ca66af7e0` | 2026-11-11 | test(fastcycle): Part 3b replays the symlinked-canon layout against the helper under test, so mutant M4 (cd -P) is killed in the mutation harness; the bound is stated beside Part 4 (CON-183) |
| `a24f935c22` | 2026-11-11 | fix(release): v73.4 release preparation: the CM-KILLPG-PGID-GUARD regression fixed (7 sites), the PROVISIONAL badge rule case-insensitive, and a mechanical, resumable release cut under scripts/release/ |
| `a3ad6f4e87` | 2026-11-11 | docs(tracker): CON-189..191 to Ready for testing (PROVISIONAL-DONE, section 11.4.290); CON-187 cites the tracked round-3 inputs |
| `c57a00e841` | 2026-11-11 | docs(qa): resolve1 proposal header says applied in e6b16598 (CON-191) |
| `4318bd3ed0` | 2026-11-11 | docs(guide): runner guide acceptance paragraph per commit, no unsupported instance label, current 55-row lock, full enforcement list (CON-190) |
| `48ebc5f700` | 2026-11-11 | test(full-suite): case 11c pins an unknown id as the only stale row and a non-Issues location; paired mutants F47d (Y3) and F47e (Y1) (CON-189) |
| `8d98d4fb40` | 2026-11-11 | test(fastcycle): leg L29 of the helper test records a SKIP-with-reason on a host without a UTF-8 locale that classes A-umlaut as upper, not a FAIL (CON-185) |
| `bdf7a1355a` | 2026-11-11 | docs(tracker): CON-159, CON-160, CON-161, CON-162 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) with reproduction and investigation records and evidence |
| `2249f21ae6` | 2026-11-11 | fix(census): kill the whole session on a timeout (not only the process group) and flag a ledger entry whose mutant is KILLED as STALE (CON-162 n1, n2) |
| `e51a86867c` | 2026-11-11 | docs(census): the decision-mutant census covers the decision points its closed operator list matches, not every decision point; guard test and CON-158 tracker text reworded (CON-159) |
| `7c65b2c7cd` | 2026-11-06 | fix(codegraph): writer default patch set is the registry default, one source of truth (CON-211) |
| `c69f0b06da` | 2026-11-11 | test(fastcycle): the S7b usage-error list pins a lowercase letter and an underscore inside an id prefix; reviewer mutant M3 adopted as CON184-M3 (CON-184) |
| `4351813e8b` | 2026-11-11 | wip(con033): round 7 call-site tier tests, RV6-B/RV6-E mutations, select_sample re-anchor (uncommitted work saved) |
| `4bbc431023` | 2026-11-11 | test(host_report): canon-runnable guard pinning probe_thread_headroom arithmetic and the unreadable-threads guard; kills reviewer mutants Y4, Y5, Y6 (CON-161) |
| `c6a32f61c3` | 2026-11-11 | test(custody): pin stash_index_unpatched True/False/None on real repos with a git-failure shim; kills reviewer mutants Y12 and Y14 (CON-160) |
| `1dba697eda` | 2026-11-11 | merge: main fc57ad0c into the CON-046 round-9 vehicle; re-mint the vehicle items CON-146 -> CON-194 and CON-147 -> CON-195 (main uses CON-146 and CON-147 for other items) |
| `9b9081a224` | 2026-11-11 | fix(gates): round 9 of the CON-046 pin gate mutation test: withdraw three false equivalence claims, prove every equivalence under GNU and uutils date, adopt RV8-01/RV8-02 with Zs-padding and five-digit-year fixtures, mutate [ ] and [[ ]] compare operators (CON-146) |
| `3b91918745` | 2026-11-11 | Merge main fc57ad0c into vehicle/con030 round 7; re-mint the vehicle's tracker items CON-192..CON-195 as CON-194..CON-197 (section 11.4.214) |
| `eef7a3a3d6` | 2026-11-11 | CON-030 round 7 (structural, review r6 G1 to G4, G7): the near-marker test is one class; reviewer mutants adopted |
| `b26bd54287` | 2026-11-11 | Merge main fc57ad0c into vehicle/con033; re-mint the 17 vehicle items CON-163..CON-179 as CON-194..CON-210 |
| `252ad1d88e` | 2026-11-11 | test(fastcycle): regenerate the review_record sub-clause kill ledger after the tier-leg suite and the merge of main (345 rows, all killed or listed equivalent) |
| `fc57ad0c69` | 2026-11-11 | docs(tracker): CON-144 to Ready for testing (PROVISIONAL-DONE, section 11.4.290) after review GO-with-follow-ups; register follow-ups CON-192 (census CLI --help) and CON-193 (guard M1 label) |
| `9a4ea1012e` | 2026-11-11 | docs(tracker): CON-144 reproduction and investigation records, fix note and evidence file (reproduced on 27dcf518, 9cd7cacd, 64ac151d; root cause found with evidence) |
| `c41cf08f35` | 2026-11-11 | Merge main 64ac151d into the CON-144 vehicle |
| `10ad4e05bc` | 2026-11-11 | Merge main 64ac151d into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-186..CON-189 as CON-192..CON-195 (section 11.4.214) |
| `64ac151de0` | 2026-11-11 | docs(tracker): register the fixu follow-ups review findings CON-189..CON-191 and keep the review record (GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit) |
| `77553d028e` | 2026-11-11 | fix(gates): names_cm_gate_in_block takes the canon block file as an argument, so CM-GATE-ENV-READS-ALLOWLISTED no longer reports BLK read-before-assign (CON-144) |
| `0e6681b08c` | 2026-11-11 | Merge main 9cd7cacd into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-163..CON-166 as CON-186..CON-189 (section 11.4.214) |
| `653835364f` | 2026-11-11 | test+docs(fullsuite): fixu landing review follow-ups M1-M4, N1, N2 (CON-186..CON-188) |
| `9cd7cacd5d` | 2026-11-11 | Merge main 27dcf518 into the full-suite fix vehicle (round 8 landing); re-mint the vehicle's CON-146..CON-165 as CON-163..CON-182; register the round-8 review follow-ups CON-183..CON-185 and link R8-2 to CON-102 |
| `77f31d0c0b` | 2026-11-11 | Merge main 27dcf518 into vehicle/con033; re-mint the 17 vehicle items CON-146..CON-162 as CON-163..CON-179 |
| `dd097e19e1` | 2026-11-11 | test(fastcycle): mechanical single-edit enumeration of the tier decision legs; every mutant killed or proven equivalent (CON-033 R5-F4/F5/F6, structural round) |
| `825ff9f3ed` | 2026-11-11 | Merge main 27dcf518 into vehicle/con030 round 6; re-mint the vehicle's tracker items CON-146..CON-149 as CON-163..CON-166 (section 11.4.214) |
| `27dcf518ab` | 2026-11-11 | docs(tracker): register the fsfix6 review follow-ups CON-159..CON-162 and keep the review record (GO-with-follow-ups, 0 critical, 0 important, 3 minor, 4 nit) |
| `5c74068ef0` | 2026-11-11 | docs(tracker): CON-030 round 6 under the standing operator decision; register the self-test flake as CON-149 (review r5 F5, F11) |
| `bf455c236e` | 2026-11-11 | fix(full-suite): CON-030 round 6 - near-markers refused, every guide-marker variant pinned, guide symlink and mode (review r5 F1-F3, F7-F10) |
| `4118f1455c` | 2026-11-11 | test(fastcycle): round 8 of the full-suite fix vehicle pins committed WAL content, a column named k, a newline path and the locale class, and extends the sweep with a param class (review round 7 CR7-1..CR7-4, N7-1..N7-4) |
| `7095e1a249` | 2026-11-11 | test(fastcycle): store-tier suite green under a non-canonical TMPDIR (RED-first), select_sample suite SKIPs outside a consumer layout, capability controls SKIP on a group-writable TMPDIR chain (CON-033 review R5-F2, R5-F3, R5-N2) |
| `51805682a1` | 2026-11-11 | fix(tracker): restore the id history of the 17 vehicle items and append the 2e8cfb90 step (CON-033 review R5-F1) |
| `e25d880c65` | 2026-11-11 | test(fastcycle): regenerate the review_record sub-clause kill ledger after the round-5 merge (345 rows, all killed or listed equivalent) |
| `eca2f4f191` | 2026-11-11 | docs(qa): CON-046 round 8 full-run evidence (three green runs on 5834ce3d) and tracker notes (CON-146) |
| `5834ce3ddf` | 2026-11-11 | test(gates): CON-046 round 8 - kill the two survivors of full run 1 and correct three need values the dynamic lint flagged (CON-146) |
| `e4fd10b082` | 2026-11-11 | docs(tracker): round-6 records for CON-146/147/158 (operator decision "Keep running rounds until GO is reached!", merge 4003395b, map CON-116..128 -> CON-146..158), round-6 evidence file |
| `02e681a628` | 2026-11-11 | test(validation): decision-mutant census closes the class (section 11.4.274): enumerate_decision_mutants.py runs every single-edit mutant of meta_test_verification.sh, host_guard.sh and host_report.py's RLIMIT reader against its regression test; killed=109 survived=0 equivalent=6 (CON-158 / CON-147 round 6, review fsfix5 N3) |
| `dc12760730` | 2026-11-11 | docs(qa): CON-030 round 5 author report (findings, id map, RED/GREEN, mutation runs, honest limits) |
| `c34fe4b5c2` | 2026-11-11 | test(full-suite): the near-marker refusal has a fixture where only it fires (CON-030 round 5, own mutant K1b) |
| `122fc249a1` | 2026-11-11 | Merge main 2e8cfb90 into vehicle/con046r7 (CON-046 round 8); re-mint CON-108 -> CON-146 and CON-109 -> CON-147 |
| `420551e4c5` | 2026-11-11 | fix(gates): CON-046 structural round 8 - the pin gate reads no commit-graph, the round-7 reviewer probes and RV7-01..05 are adopted, member mutants are generated and each is killed or proven equivalent, date-crossing jobs are INCONCLUSIVE, the dynamic lint has a control needle (CON-146) |
| `4fab801422` | 2026-11-11 | test(fastcycle): round 7 of the full-suite fix vehicle closes the fc_require_items mutant class with a scripted single-edit sweep and a proof registry (review round 6 CR6-1..CR6-6, N6-1..N6-3) |
| `e191cd05f7` | 2026-11-11 | fix(custody_sweep): land of a stash whose tracked patch is empty but whose index (^2) holds staged content is refused for that index content, not as a stale backup; EP2V pins it, paired mutant EP2M (CON-146 round 6, review fsfix5 M1) |
| `4c4409fce8` | 2026-11-11 | fix(fastcycle): the RLIMIT_NPROC readers' comments state the real four-word boundary (two-word name, soft, hard; units not required) and test_host_guard_red pins it with 'Max processes 5 6' (CON-147 round 6, review fsfix5 M2, reviewer mutant H1) |
| `c11e0ef662` | 2026-11-11 | test(validation): the meta-test regression guard sends every signal on an observed event, bounds every wait, pins TERM/INT/HUP to 143/130/129, and adds the mktemp, duplicate-anchor, cp and ln fixtures with reviewer mutants R1b, R2, R3, R4, R5b and R7 (CON-158 round 6, review fsfix5 N1-N3) |
| `4003395b07` | 2026-11-11 | Merge main 2e8cfb90 into vehicle/fsfix round 6; re-mint the vehicle's tracker items CON-116..CON-128 as CON-146..CON-158 (sections 11.4.54, 11.4.93, 11.4.214) |
| `76c8175177` | 2026-11-11 | Merge github/main 2e8cfb90 into vehicle/con033 (round 5) |
| `d4287fd027` | 2026-11-11 | test(review-record): regenerate the sub-clause kill ledger for round 4 |
| `1e0dc7ebc0` | 2026-11-11 | wip(gates): CON-046 round 7 uncommitted work, preserved before round 8 (safety commit, not reviewed) |
| `baacd4fcab` | 2026-11-11 | docs(tracker): re-apply CON-030 round 5 on main 2e8cfb90; re-mint CON-116/117/118 as CON-146/147/148 (review r4 K6, section 11.4.214) |
| `361cc02dba` | 2026-11-11 | Merge main 2e8cfb90 into the full-suite fix vehicle (round 7); re-mint the vehicle's CON-116..CON-135 as CON-146..CON-165 |
| `fed5c780c4` | 2026-11-11 | Merge main 2e8cfb90 into vehicle/con030 (CON-030 round 5, K5) |
| `f6c6980e64` | 2026-11-11 | test(full-suite): fc_require_items legs L11..L17 for every remaining input axis (rows, prefix dash, column names, no write, id case, NULL ids, whitespace and other tables), each with fixtures and a paired mutant MG16..MG25 (reviewer RV5-1, RV5-1b, RV5-3, RV5-4, RV5-5 verbatim; R4-G, R4-I adopted) (review round 6, CON-122/CON-127) |
| `a7d4369e8d` | 2026-11-11 | docs(tracker): round-5 records for CON-116/117/128, re-mint aliases for CON-116..128, CON-128 states (F4, F5, F6) |
| `358c05e60f` | 2026-11-11 | fix(fastcycle): host_guard's awk skips a "Max processes" line with fewer than four fields, as host_report does (CON-117 round 5) |
| `603ab028a1` | 2026-11-11 | test(fastcycle): the r22 matrix removes its repositories, and empty_patch is pinned (CON-116 round 5) |
| `ec39df50ec` | 2026-11-11 | fix(validation): meta_test_verification cleanup ignores HUP/INT/TERM before its rm; the regression test pins every decision point (CON-128 round 5) |
| `ede6686e9b` | 2026-11-11 | docs(tracker): CON-030 round 5 - record the operator decision to run past R_max, In progress, re-apply the round-4 states; re-add CON-070; re-mint CON-108 -> CON-116 and CON-109 -> CON-117; register review r4 K4 as CON-118; add the round-5 class sweep (review r4 K4, K6, K11) |
| `2e8cfb902d` | 2026-11-11 | docs(tracker): land the fixu review records and register the landing follow-ups CON-140..CON-145 (fixu landing) |
| `c74e3554f6` | 2026-11-11 | fix(full-suite): CON-030 round 5 - census markers as whole lines, failing maintenance commands, decode-first escaping, plan check in verify; adopt reviewer mutants RX1-RX8 (review r4 K1-K3, K9, K12, M1-M6) |
| `e6b16598dc` | 2026-11-11 | chore(full-suite): accept the excluded set lock (55 rows, adds test_resolve1_dump.py and test_resolve1_fixture.py) on the operator's order (fixu landing) |
| `0c0de3b393` | 2026-11-11 | Merge live main 90efceb8 into vehicle/con030 (CON-030 round 5, review r4 K5) |
| `8873532cd5` | 2026-11-11 | fix(full-suite): fc_require_items decision-leg matrix with one paired mutant per leg (MG10..MG15, reviewer R4-C/R4-H verbatim), a bare Go vendor/ stays FAIL, Go cases A9..A14 check the tree, guide rows, follow-ups CON-134/CON-135 (structural round 5, CON-122/CON-127) |
| `a14824bd80` | 2026-11-10 | docs(qa): commit the CON-030 round-4 author report (mutation results filled from the author's logs), the widened class sweep, the CON-109 tracker entry, and review r4 (review r4 K7) |
| `3d050dc3d1` | 2026-11-10 | Merge main 90efceb8 into vehicle/fsfix3 round 4; re-mint the vehicle's tracker items CON-108..CON-120 as CON-116..CON-128 (sections 11.4.54, 11.4.93, 11.4.214) |
| `53c0ef597c` | 2026-11-10 | test(validation): meta_test_verification regression adds B3/B4 and the MT1/MT9 self-tests, scales the signal delays to the measured run time, documents the KILL gap (CON-120 round 4) |
| `c0e5f3a8d6` | 2026-11-10 | test(host_report): lower limit with a missing or unreadable limits file (RX1, RX2) and RX3..RX8, RVH1..RVH11 adopted (CON-109 round 4) |
| `a9081239b0` | 2026-11-10 | test(custody_sweep): r22 covers the header-tripwire class as a matrix with an independent oracle; NM1..NM13 and FL6/FL7/FL10 adopted and killed (CON-108 round 4, CON-119) |
| `3bd3449430` | 2026-11-10 | Merge main 90efceb8 into vehicle/fixu (5dc6097e); land the fixu default-tier fixes (review rounds 1-3, every slice GO or GO-with-follow-ups), re-mint its items CON-108..CON-131 as CON-116..CON-139 |
| `55cb0d35f2` | 2026-11-10 | docs(tracker): CON-033 vehicle items re-minted at the live next free ids (CON-116..CON-131) plus CON-132 for round 4 |
| `17ad782900` | 2026-11-10 | Merge main 90efceb8 into vehicle/con033 (CON-033 round 4) |
| `73b1704ba2` | 2026-11-10 | docs(qa): CON-033 review rounds 2-3 and the round-4 equivalence differential; G-T-DOT#1 and two wrong equivalence reasons withdrawn (R3-F1, R3-F5) |
| `49aa39747c` | 2026-11-10 | test(fastcycle): sweep normalises temp paths (R3-F4); dispatch-stamp empty-env policy mutant DSM-H (R3-F3); r6 harness SKIP exits 77 (R3-F7) |
| `e1dd9c6e46` | 2026-11-10 | fix(review-record): round-4 structural fix of the path-resolution class (R3-F1, R3-F2) |
| `97be3740ae` | 2026-11-10 | Merge main 90efceb8 into the full-suite fix vehicle (round 4) |
| `cba3abe7f7` | 2026-11-10 | fix(full-suite): fc_require_items proof of the error paths (MG7, MG8), both id columns examined (MG9), vehicle go fixtures A13/A14, guide env-extra row, follow-ups CON-129..133 (structural round 4, CON-122/CON-127) |
| `90efceb8d0` | 2026-11-07 | Merge pull request #6 from HelixDevelopment/task/ATM-1809-pr-delivery-audit2-followups |
| `2103188709` | 2026-11-08 | docs(changelog): the follow-up entry records the re-audit of 4738d01d (NO-GO, R1 fixed by adbdd013, BW1 covered by 78bd4adb), the counts measured on 78bd4adb, and the wider over-report of short accounts that hold an i or an l (ATM-1809) |
| `78bd4adbf9` | 2026-11-08 | test(gates): the account-name mutation test covers the hyphen of the skeleton word class (a hyphenated account whose last part is written with digits) and says where its golden accounts do hit (audit-3 re-audit BW1 and a nit) |
| `adbdd013e2` | 2026-11-08 | fix(gates): the note paragraph of both anchor-wired gates ends only at a blank line or a real ATX heading, so a line such as "#1 ..." or "####### ..." under or above a note is pinned text (audit-3 re-audit R1) |
| `4738d01dad` | 2026-11-08 | docs(changelog): the follow-up entry states how the series was applied and delivered, records audit 3 (NO-GO, B1 and B2 fixed) and its open follow-ups, and corrects the stale status sentences of the PR-5 entry with a pointer (ATM-1809) |
| `09e5c2a21f` | 2026-11-08 | test(gates): the account-name mutation test's audit-3 golden-FALSE cases use accounts no corpus file holds, and the gate header no longer carries a disguised fixture account (audit 3 B2 follow-through) |
| `a9784ca7fd` | 2026-11-08 | fix(gates): CM-PR-DELIVERY-ACCOUNT-NAME-FREE reads a 0, a 1 or a bar as a letter only inside a word that holds a letter, so a section number, a date, a serial or a shell \|\| is no longer read as an account (audit 3 B2) |
| `e3a7e6b71c` | 2026-11-08 | fix(gates): CM-PR-DELIVERY-ANCHOR-WIRED and CM-RELEASE-GATE-ANCHOR-WIRED pin each refinement note as its whole paragraph, so a sentence added on the line after or before a note with no blank line between fails its pin (audit 3 B1) |
| `e0046ef649` | 2026-11-07 | docs(changelog): the unreleased entry of the audit-2 follow-ups of §11.4.297 / §11.4.298 (F1, F7, F10, F11, F12) with the counts measured on the F1 commit, and a correction to the entry of the §11.4.297 / §11.4.298 pull request (audit 2 ran; "complete" is no longer claimed) |
| `c3a8541a7b` | 2026-11-07 | feat(gates): CM-PR-DELIVERY-ANCHOR-WIRED and CM-RELEASE-GATE-ANCHOR-WIRED pin the whole wording of each rule text by the sha256 of the text without whitespace, so a marker-preserving weakening fails; the honest boundaries stop calling the rule "complete" (audit 2 F1) |
| `01a787e3f9` | 2026-11-07 | docs(constitution): §11.4.297 says one open pull request per task id at a time, keeps a submodule task branch past a delete-at-merge option, states that a reported reviewer refusal meets merge condition (c), and its mirror headline and (C) summary name the GO and the configured approvals (audit 2 F12) |
| `dc1729fb4e` | 2026-11-07 | docs(constitution): the §11.4.288 refinement note and point (A.2) of §11.4.297 state the two waits the merge-as-landing admits against the "no approval wait" of §11.4.288(B)(1): a configured required approval and, under a human merge gate, the human merger (audit 2 F11) |
| `49f38f607b` | 2026-11-07 | docs(constitution): §11.4.297(E)(3) and the §11.4.293 refinement note state that filing a tool-written ledger row under `generated-regeneration` is an interpretation of §11.4.293(A)(4), not an amendment, and bound it to rows tooling writes to a listed path (audit 2 F10) |
| `35af810daa` | 2026-11-07 | fix(gates): CM-PR-DELIVERY-ACCOUNT-NAME-FREE sees the Cyrillic and Greek look-alikes and the Hangul and Braille fillers audit 2 found missed, reads a look-alike for i, l, 1, o or 0 through a skeleton form, and is BLIND on a NUL byte or an empty reviewer list (audit 2 F7) |
| `d374d53519` | 2026-11-07 | Merge pull request #5 from HelixDevelopment/task/ATM-1809-pr-delivery-rules |
| `4076904d6e` | 2026-11-07 | docs(changelog): the unreleased §11.4.297 / §11.4.298 entry lists the fixes of the independent audit of 3220f22d (NO-GO), the merge of the moved upstream main and the counts measured on this tip; the entry of PR 4 no longer names an account |
| `50c602fe4b` | 2026-11-07 | merge: upstream main e5fed962 (PR #4, hardening of test_guard_work_track_binding.sh) into task/ATM-1809-pr-delivery-rules: the base moved under the task branch, so it is merged, never rebased (§11.4.297(B)(5), §11.4.188) |
| `e5fed96266` | 2026-11-07 | Merge pull request #4 from HelixDevelopment/task/ATM-1809-guard-test-hardening-2 |
| `78269020b4` | 2026-11-07 | fix(gates): CM-PR-DELIVERY-ACCOUNT-NAME-FREE scans every file class the change added or changed, in the raw text and in a normalised form (look-alike letters, invisible characters, full-width forms), reads the assignee list too and can add every file changed since a commit |
| `c0ab20555e` | 2026-11-07 | fix(constitution): §11.4.297/§11.4.298 audit fixes: a merge needs a GO recorded for the merged head and a reviewed head that contains the remote base tip; branch deletion only after mirror parity; a first build stays BLOCKED-NO-BASELINE until the operator decides; load-bearing sentences and every gate-state cell pinned by the wired gates |
| `3220f22d47` | 2026-11-07 | docs(changelog): unreleased entry for §11.4.297 pull-request delivery (author-agent self-review and merge unless a human merge gate) and §11.4.298 release gate per product: what changed, the stated amendment points of §11.4.288 and §11.4.293(F), verified counts with their controls, what is not verified |
| `2d783401ed` | 2026-11-07 | feat(constitution): §11.4.298 release gate per product: deploy or tag a deployable build only after a full LIVE run of every existing test on connected target hardware of its product and a §11.4.293 comparison; closed gate state RELEASABLE / BLOCKED-NO-HARDWARE / BLOCKED-NO-BASELINE / REFUSED-REGRESSED |
| `c87745de28` | 2026-11-07 | feat(constitution): §11.4.297 pull-request delivery: declared mode, one task branch and one pull request per task id, configured reviewers read back and never named, author-agent self-review and merge unless a human merge gate is configured, landing by fast-forward or merge commit, explicit reconciliation with §11.4.288 |
| `acea9474a5` | 2026-11-07 | docs(changelog): unreleased entry for the hardening of test_guard_work_track_binding.sh after the review of PR 3, with the factual corrections to the PR 3 entry |
| `7d16e70f66` | 2026-11-07 | test(hooks): test_guard_work_track_binding.sh resolves TMPDIR to an existing physical directory, covers the hook's track derivation from the cwd, and names each refusal's cause |
| `6dd9eca4ee` | 2026-11-07 | Merge pull request #3 from HelixDevelopment/task/ATM-1809-guard-test-tmpdir |
| `111e988f48` | 2026-11-07 | docs(changelog): unreleased entry for the test_guard_work_track_binding.sh TMPDIR fix: red and green counts, five paired mutants, what is not verified |
| `b4de12985b` | 2026-11-07 | test(hooks): test_guard_work_track_binding.sh builds its fixtures outside /mnt/track<N> and refuses to run when the hook derives a track other than '?' for them |
| `85281b593c` | 2026-11-06 | Merge pull request #2 from HelixDevelopment/task/ATM-1809-gate-followups |
| `0b8916948a` | 2026-11-06 | docs(changelog): unreleased entry for the ATM-1809 gate follow-ups (review round 2): per-finding changes, RED and GREEN counts, the Auto-commit root cause with its UNCONFIRMED part |
| `bb833dfeb8` | 2026-11-06 | fix(gates): CM-MULTITRACK-ENGINE-IN-CONSTITUTION reports a python failure as one line file:line: message, not the traceback (review round 2, L3) |
| `39dcf5f7fe` | 2026-11-06 | fix(gates): CM-MULTITRACK-ENGINE-IN-CONSTITUTION reads env's split-string forms and option clusters, and tests the VAR=value skip (review round 2, L2) |
| `7cef698665` | 2026-11-06 | fix(gates): CM-KILLPG-PGID-GUARD lists as excluded only what the scan would otherwise read: default and third-party prunes come first (review round 2, L4) |
| `c7cc039437` | 2026-11-06 | test(gates): cover the default and third-party prune parts of the CM-KILLPG-PGID-GUARD would-scan check (review round 2, L1) |
| `c10b129ef4` | 2026-11-06 | fix(gates): CM-KILLPG-PGID-GUARD refuses, exit 2, a scan root that the default or third-party prune list matches (review round 2, M2) |
| `84af129db2` | 2026-11-06 | fix(gates): CM-KILLPG-PGID-GUARD resolves a symlinked --root with pwd -P instead of ending in SKIP, exit 0 (review round 2, M1) |
| `ce1fde1785` | 2026-11-06 | fix(gitignore): ignore the WAL sidecars of the tracked workable-items DB and remove the two that Auto-commit 844ab543 committed (anchor 11.4.95) |
| `44a04d4346` | 2026-11-06 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `844ab543b8` | 2026-11-06 | Auto-commit 1793970817873 |
| `a462a257e1` | 2026-11-06 | Merge pull request #1 from HelixDevelopment/task/ATM-1809-gate-fixes |
| `5dc6097efd` | 2026-11-06 | docs(tracker): fixu round 3 follow-ups CON-124..CON-131, CON-099 note |
| `ec047648c0` | 2026-11-06 | test(fastcycle): C2a asserts a real shellcheck finding and skips honestly without shellcheck (CON-099 F099-2, F099-3) |
| `7ced12465c` | 2026-11-06 | Merge upstream main 2739c26b4 into task/ATM-1809-gate-fixes (land the two reviewed gate fixes on the moved upstream tip) |
| `01eaa1e363` | 2026-11-06 | fix(full-suite): Go units classified from their own go test output; cycle_report guard SKIPs only on proven absence (structural round 3, CON-122/CON-127) |
| `7c7943bf7a` | 2026-11-06 | docs(changelog): record independent review round 1 (NO-GO) on the unreleased gate-fix entry, the findings addressed, the counts before and after, the pre-check pack finding, and that round 2 is pending |
| `627eb9678e` | 2026-11-06 | fix(gates): CM-MULTITRACK-ENGINE-IN-CONSTITUTION compiles a python-declaring script, reads env options that take an argument, matches python exactly, and exits 2 when no temp file can be made; its mutation test gains eight gate mutants and a strict expect_fail (review round 1 findings 3 to 6) |
| `a968ac8060` | 2026-11-06 | fix(gates): CM-KILLPG-PGID-GUARD --exclude may not prune the scan root or an ancestor, is taken literally, and may not empty the scan into a SKIP (review round 1 findings 1 and 2) |
| `351fe27726` | 2026-11-06 | docs(tracker): fixu round 2 states, notes and new items CON-120..CON-123 |
| `a9d853fcd7` | 2026-11-06 | feat(full-suite): known rows can require the tracked id in the log; --check-known-open flags stale rows (CON-047 F047-1, F047-2) |
| `1b0b38130d` | 2026-11-06 | fix(gates): env-read allowlist rows for eval are pinned to one statement, not to the whole file (CON-113 F113-1) |
| `f42a5559af` | 2026-11-06 | Merge main 2739c26b into the full-suite fix vehicle (round 3 base) |
| `0558905243` | 2026-11-06 | docs(changelog): record the whole-file shellcheck cleanup of the four gate scripts and its pre-check result in the unreleased gate-fix entry |
| `84fffdea3b` | 2026-11-06 | fix(gates): cm_killpg_pgid_guard.sh and its scope selftest pass the whole-file shellcheck rule of the review pre-check (23 findings and 2 unjustified disables stood at the base, 3 more came with --exclude) |
| `a19bbfa9c6` | 2026-11-06 | fix(gates): cm_multitrack_engine_in_constitution.sh passes the whole-file shellcheck rule of the review pre-check (CDPATH='' instead of CDPATH=) |
| `74f1f12811` | 2026-11-06 | docs(fastcycle/tests): mutation-anchor census names the suites it does not cover (CON-112 F112-1) |
| `e3226527af` | 2026-11-06 | docs(fastcycle/tests): review_record_genuine.sh is dash/busybox compatible, not POSIX (CON-108 N108-1) |
| `39911199ed` | 2026-11-06 | test(skill_activation): liveness cases that kill a dropped -F or -x in sa_session_alive (CON-114 F114-1) |
| `6ec2a72b2c` | 2026-11-06 | fix(fastcycle/tests): precheck_slicer C2a requires both the parse-error and the shellcheck leg (CON-099 F099-1) |
| `5c2433cd93` | 2026-11-06 | fix(lumen/tests): gen_lumenignore test stops when mktemp gives no directory (CON-089 F089-1) |
| `785ad9870c` | 2026-11-06 | fix(fastcycle/tests): reopen_rate needle #2 reads the DB with python3 sqlite3 and finds the standalone DB (CON-121) |
| `9dc9130053` | 2026-11-06 | fix(multitrack): supervisor watch stops its sleep child on SIGTERM; wiring test counts orphans host-wide with a control (CON-120) |
| `95ba891961` | 2026-11-06 | fix(multitrack): ruler suite keeps the device roster behind a symlinked path and passes on the members' SKIP reason (CON-109 F109-1..3) |
| `faf05f0685` | 2026-11-06 | feat(lib): shared user-bus helper; the persistent-launch test uses it (CON-117, CON-110 F110-1..3) |
| `2739c26b41` | 2026-11-06 | chore(full-suite): accept the excluded set lock (53 rows, adds tests/layout/hermetic_lint.py) on the operator's order (ownership wave 2) |
| `f254fe3d66` | 2026-11-06 | docs(tracker): round-3 records for CON-108/109/112/118/119, register CON-120 |
| `5b34751b0f` | 2026-11-06 | fix(validation): meta_test_verification.sh never changes the checked tree; mutation 2 is a gate that parses (CON-120) |
| `aa7b4b3e6c` | 2026-11-06 | fix(tests): print a summary line last in test_metatest_per_mutant_red.sh (CON-112 round 3) |
| `8d0674ecf7` | 2026-11-06 | test(host_report): lower the guard's own process limit and cover missing and unreadable limits files (CON-109 round 3) |
| `f7f945e0cf` | 2026-11-06 | fix(custody_sweep): r22 separates every mutant axis; list both rename paths and quoted names (CON-108 round 3, CON-119) |
| `6435c2c30a` | 2026-11-06 | fix(fastcycle): check_deps signal race and cost; cycle_report suites SKIP outside their consumer (CON-119) |
| `dda81124c3` | 2026-11-06 | docs(changelog): unreleased entry for the two gate fixes (engine parseability reads a python-declaring script as python; killpg gate gets a printed --exclude flag) |
| `3b08cd70fd` | 2026-11-06 | fix(gates): CM-KILLPG-PGID-GUARD takes an explicit --exclude <glob> flag; the ambient KILLPG_GUARD_EXCLUDE stays a guarded override |
| `0538f9e563` | 2026-11-06 | fix(gates): CM-MULTITRACK-ENGINE-IN-CONSTITUTION parses a python-declaring engine script with python's own grammar, not with sh -n |
| `c9f2dd95c7` | 2026-11-06 | docs(tracker): round-2 records for CON-108/109/112, register CON-114..CON-119 |
| `9a11524f29` | 2026-11-06 | fix(tests): print the summary line last in limit_class r5i3 and custody_sweep r9 (CON-112 round 2) |
| `184eb80d60` | 2026-11-06 | fix(host_report): read the soft process limit from /proc/self/limits like host_guard (CON-109 round 2) |
| `a9c23f9436` | 2026-11-06 | fix(custody_sweep): accept mixed-quoting diff headers, name the real refusal cause, test every header (CON-108 round 2) |
| `270e4867de` | 2026-11-06 | fix(tests/layout): round8 fixture copies .gitignore so the hook's __pycache__ does not dirty the fake submodule (CON-119) |
| `7b51c4bfbd` | 2026-11-06 | docs(tracker): register CON-115..CON-118, default-tier units reproduced but not fixed in this vehicle |
| `19b8679535` | 2026-11-06 | fix(fastcycle/tests): precheck_slicer_red matches the parse-error text case-insensitively, so dash's "Syntax error" counts (CON-099) |
| `3e423d4387` | 2026-11-06 | fix(lumen/tests): an absent lumen binary is reported as a prerequisite FAIL, not as SKIP; guarded cleanup (CON-089) |
| `76ff210183` | 2026-11-06 | Merge main bdc3ac43 into vehicle/con033 (CON-033 round 4 base) |
| `3f1c09349a` | 2026-11-06 | fix(skill_activation): a live session no longer reads as dead under pipefail, so its claim is not reaped (CON-114) |
| `0f9241c609` | 2026-11-06 | chore(full-suite): list the two CON-047 KNOWN-FAIL exits (rc 3) in the known-failures table |
| `a7fc8328f3` | 2026-11-06 | fix(gates): register the eval of cm_github_issues_source_anchor_wired.sh in the env-read allowlist (CON-113) |
| `1113e3527b` | 2026-11-06 | fix(fastcycle/cycle): restore select_sample's unparseable-history state lost by f77a7851 (CON-112) |
| `ee2c4261ac` | 2026-11-06 | fix(fastcycle/tests): supervisor unit test binds its spy socket by a relative name (CON-111) |
| `258b2bb351` | 2026-11-06 | fix(multitrack): persistent-launch test finds the live user bus under a clean environment; SKIP only when it is absent (CON-110) |
| `c1881ae162` | 2026-11-06 | fix(multitrack): the ruler suite finds its members on a standalone canon and no longer leaks RED_MODE into redpin (CON-109) |
| `64c338e3fa` | 2026-11-06 | fix(fastcycle/tests): review_record_genuine.sh is POSIX again, so its three /bin/sh users run (CON-108) |
| `49c1c1e76f` | 2026-11-06 | fix(full-suite): review round 2 for CON-108, CON-110, CON-111, CON-114 (Go preflight on scratch copies) |
| `6a64583129` | 2026-11-06 | docs(tracker): CON-030 round 4 states, re-add CON-070, register H4 as CON-108; add review r3 and its H4 driver |
| `87cd467e37` | 2026-11-06 | fix(full-suite): one governance reader, structured unit keys, one output escape (CON-030 round 4, review r3 H1 H2 H3 H6) |
| `adfd96fa80` | 2026-11-06 | Merge main bdc3ac43 into vehicle/con030 (round 4 base); take main's tracker files |
| `2ba4fed38e` | 2026-11-05 | test(review-record): regenerate sub-clause kill ledger for round 3 |
| `2257bfc251` | 2026-11-05 | feat(codegraph): default runner patch set is the tested set fkidx1,resolve1,resolve2 (CON-109 Option A) |
| `2aabb29876` | 2026-11-05 | fix(tests): run gate_shard r3 mutant M3c inside a lib-shaped copy (CON-113) |
| `fa712c729a` | 2026-11-05 | fix(tests): print the summary line last in handoff i4, r9 and custody_sweep r17 (CON-112) |
| `af4924e24e` | 2026-11-05 | fix(tests): print RESULT with printf in fc_common_run_gate_reaped r6 so dash does not expand escapes (CON-111) |
| `090e6e68f1` | 2026-11-05 | fix(tests): accept the Python 3.14 TypeError text in custody_sweep r6 (CON-110) |
| `6e66a766b2` | 2026-11-05 | fix(host_guard): read the soft process limit from /proc/self/limits (CON-109) |
| `94fb517aac` | 2026-11-05 | fix(custody_sweep): build stash patches with git diff stash^1 stash, refuse bad headers (CON-108) |
| `a90b7b3cac` | 2026-11-05 | docs(tracker): register CON-108..CON-113 full-suite failure defects |
| `5a8476e950` | 2026-11-05 | fix(full-suite): five root-caused suite failures, test-first (CON-108, CON-110, CON-111, CON-114; CON-109 operator question) |
| `f3751e514e` | 2026-11-05 | Merge vehicle/ownership-wave2 (eacec3dc) into main bdc3ac43; land ownership wave 2 (review round 4 GO-with-follow-ups), re-mint its items as CON-108..CON-111, register follow-ups CON-112..CON-115 |
| `70daed684f` | 2026-11-05 | fix(review-record): round-3 fixes for CON-033 review round 2 (R2-F1..F5) |
| `bdc3ac430b` | 2026-11-05 | chore(full-suite): accept the excluded set lock (52 rows) on the operator's order (CON-031) |
| `406dcb3e06` | 2026-11-05 | Merge vehicle/manifest-triage (7560e0f8) into main b939266a; land manifest triage (fix round 2, review r2 GO-with-follow-ups) |
| `ccdfd98e25` | 2026-11-05 | test(dispatch-stamp): kill DSM-B, both policy channels set with conflicting caps (CON-033 review R2-F6, CON-103) |
| `349f9a124b` | 2026-11-05 | docs(gates): CON-046 round 6 — the gate header states that waiver rows whose first field starts with '#' are comments (pinned by fixture WCOMMENT) |
| `a0dd018914` | 2026-11-05 | fix(gates): CON-046 review round 6 (operator-extended budget) — class inventory of every guard with its own fixture and mutant (R5-1), adopt KNM1-KNM5/KNM9 and NM1-NM9, 44 own mutants; N-4 uses plumbing diff-index (textconv hole, R5-3); usage errors exit 2; residuals R5-4/R5-5 documented; follow-up registered as CON-083 (re-mint at landing) |
| `34f62dbfbb` | 2026-11-05 | docs(tracker): re-mint CON-070 (CON-030 class follow-up, parent CON-030) and record CON-030's reproduction and investigation states (review r2 L1, L3, L4, G9; section 11.4.276(C), 11.4.292, 11.4.294) |
| `9c9e9d6738` | 2026-11-05 | test(full-suite): rename the round-3 class mutants C1..C13 to Q1..Q13 and refuse duplicate mutant ids (CON-030 round 3) |
| `f656734914` | 2026-11-05 | fix(full-suite): structured quick identity and framed records, no in-band keys or sentinels (CON-030 round 3, section 11.4.276(E)(3), 11.4.292) |
| `b3cecf7c0c` | 2026-11-05 | Merge main 9eea893 into vehicle/con033; take main's tracker files byte for byte, union the manifest, regenerate the guide census |
| `b939266a13` | 2026-11-05 | Merge remote-tracking branch 'github/main' |
| `9eea89391a` | 2026-11-05 | docs(continuation): revision 3, state as of 2026-11-05 evening |
| `7560e0f8f9` | 2026-11-05 | test(full-suite): probe, helpers and node tools become excluded rows; rows for the round-2 tests; census 850 (review F4, F5, F6, F10) |
| `2dc6c55371` | 2026-11-05 | docs(tracker): register the manifest-triage round-1 follow-ups CON-100..CON-109 (review F3, F10, F11, F12, F13, inventory A-D; section 11.4.202, 11.4.276(G.2)) |
| `090e8062a8` | 2026-11-05 | cascade: feat(constitution): 11.4.296 GitHub Issues as a source of workable items, import only, never export |
| `553e6f505e` | 2026-11-05 | fix(test): install fixture upstream main is always the commit under test, in both layouts (review F8) |
| `cb4a9dd1ec` | 2026-11-05 | test(gates): topology guard for the superspec-exclusion test (review F7) |
| `918082d727` | 2026-11-05 | fix(test): superspec-exclusion test exits 77 when a submodule checkout is missing, never PASS on a vacuous zero (review F7) |
| `c5dc2feba0` | 2026-11-05 | fix(test): consumer-data guard finds its root in POSIX sh and checks the effective input path (review F1, F2, F9) |
| `d64aa77a37` | 2026-11-05 | Merge main efe2cc6 into vehicle/manifest-triage; take main's multitrack mock handling |
| `1e0c9cbb5d` | 2026-11-05 | Merge main efe2cc6 into vehicle/con031-excluded; land CON-031 excluded list (round 1 GO-with-follow-ups), re-mint its items as CON-083..CON-086, register follow-ups CON-087..CON-091 |
| `e133097777` | 2026-11-05 | Merge main efe2cc6 into vehicle/con046; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db), the vehicle's follow-up is re-minted next through the engine (CON-070 is reserved on main; review round 5, R5-8) |
| `94c734cbe1` | 2026-11-05 | Merge main efe2cc6 into vehicle/con030; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db), CON-070 re-minted next (review r2 L1/G5) |
| `eacec3dc32` | 2026-11-05 | fix(ownership): wave 2 review round 3: dispatcher interactive routes run with timeout --foreground, real-pty dispatcher tests, RN1-RN3 killing legs, umask-honouring default mode, C02 lint advisory, follow-ups CON-072/CON-073 (sections 11.4.276, 11.4.289, 11.4.250, 11.4.202) |
| `cd1e55ee0f` | 2026-11-05 | fix(full-suite): three excluded notes named comment-only references as users (CON-031) |
| `870ddf24b5` | 2026-11-05 | fix(gates): CON-046 review round 5 — adopt the round-4 reviewer's killers K8-K14 and mutants RM8-RM14; a missing tree and a shallow superproject make the spent check refuse; refs/stash is no spender; HEAD is excluded only when the index is HEAD's tree; residual list widened; --range follow-up registered as CON-070 (section 11.4.276(D), 11.4.201(4), 11.4.201(1), 11.4.197) |
| `efe2cc6c01` | 2026-11-05 | docs(tracker): re-mint the redpin items as CON-071/CON-072, register round-2 follow-ups CON-073..CON-082 (review R1, R2-1, R2-7; section 11.4.54, 11.4.202, 11.4.276(G.2), 11.4.292) |
| `911ea993d1` | 2026-11-05 | Merge main ecfe432 into vehicle/ownership-wave2; re-mint the vehicle's tracker items as CON-070/CON-071 (review round 3 N2, N7; sections 11.4.54, 11.4.93) |
| `4756ef6afb` | 2026-11-05 | Merge main ecfe432 into vehicle/redpin; take main's tracker files (docs/Issues.md, docs/Issues_Summary.md, docs/workable_items.db) and runner guide, ids re-minted next (review R1) |
| `0313ffd3db` | 2026-11-05 | Merge main (ecfe432) into vehicle/manifest-triage; manifest row for test_precheck_shellcheck_red; guide census resynced (843); MANIFEST-OK |
| `fc7e114f7f` | 2026-11-05 | docs(tracker): register CON-070, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202) |
| `bd5642482c` | 2026-11-05 | Merge main ecfe432 into vehicle/con046 |
| `11c3c3d2f0` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/con030 |
| `993fffb1c6` | 2026-11-05 | Revert "docs(tracker): register CON-064, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202)" |
| `35e8d53f5d` | 2026-11-05 | docs(tracker): re-mint the CON-031 items as CON-070..CON-073 after the main merge, with in-repo reproduction evidence (section 11.4.202, 11.4.292, 11.4.294) |
| `dd8bd9ca4a` | 2026-11-05 | docs(tracker): re-register CON-033 round-2 follow-ups as CON-070..CON-075 on main's tracker (section 11.4.202, 11.4.197) |
| `21ff4304eb` | 2026-11-05 | Merge origin/main ecfe432 into vehicle/con033; tracker files taken from main, guide census regenerated |
| `503539527d` | 2026-11-05 | docs(tracker): register CON-033 round-2 follow-ups CON-064..CON-069 (section 11.4.202, 11.4.197) |
| `2595f06ee2` | 2026-11-05 | Merge main ecfe432 into vehicle/con031-excluded |
| `68747be1ff` | 2026-11-05 | test(fastcycle): adopt reviewer mutants RM1-RM3 into the gate-authority mutation runner; RM4 documented equivalent (CON-033 round 2) |
| `e581a31284` | 2026-11-05 | docs(tracker): register CON-064..CON-067 from the CON-031 excluded-list investigation (section 11.4.202, 11.4.292) |
| `322c25efca` | 2026-11-05 | fix(fastcycle): capture_fc_timer_triplet refuses the stand-in-only override before the pre-build lookup (CON-065) |
| `58b90a9eca` | 2026-11-05 | style(dispatch-stamp): clear the shellcheck warnings the snapshot brought in (CON-033 round 2) |
| `485c341dee` | 2026-11-05 | fix(full-suite): manifest covers the 27 census files main lacked; honest notes for 13 excluded rows (CON-031) |
| `4db86ed6a3` | 2026-11-05 | test(catalog-engine): first test of parse_mutation.py, nine paired mutants killed (CON-064) |
| `805952e5fe` | 2026-11-05 | docs(tracker): register CON-064, the CON-030 class follow-up (whitespace splitting of submodule names/paths in other tools) (section 11.4.276(C), 11.4.202) |
| `8dde551588` | 2026-11-05 | fix(full-suite): take submodule paths from git ls-files -s -z, not from the status text (CON-030 round 2, section 11.4.292, 11.4.276(C)) |
| `ce1fb76bb8` | 2026-11-05 | test(gates): superspec-exclusion control needle needs the claude_toolkit submodule checkout; honest skip line when it is not checked out |
| `32bc0d9467` | 2026-11-05 | test(multitrack): honest SKIP (rc 77) instead of FATAL 90/91 when the consumer fixtures (rb05_fixtures) or an outer project root are absent |
| `bd7e02571d` | 2026-11-05 | test(full-suite): four node helpers that need <distDir> <db> args are fixtures, not default entries (rc 1/2 usage failures); census synced; MANIFEST-OK |
| `364f1c0d40` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/con030 |
| `ecfe4325dc` | 2026-11-05 | Merge main 7f72395 into vehicle/census-safe; land census-safe (round 3 GO-with-follow-ups), record the CON-047 deferral decision |
| `93de0fef4f` | 2026-11-05 | fix(gates): CON-046 review round 4 (structural) — one waiver-lifetime rule: a row binds to its base commit and waives one transition in one single-parent commit, spent by the first such commit on a ref; grafts off, string compares, python exit codes (section 11.4.276(E), 11.4.288(D), 11.4.201); CON-046 stays open (defensive hardening, 11.4.115(G)) |
| `ce775c9077` | 2026-11-05 | docs(tracker): register CON-064 (dash 'shift' on an empty list in multitrack_sessions.sh) and CON-065 (vendor the RB-05 mock) from the redpin round-1 review (section 11.4.202, 11.4.276(G.2)) |
| `633a25b188` | 2026-11-05 | test(fastcycle): pin the review-round budget boundary (RM1); manifest rows for the round-2 suites (CON-033 round 2: RM1, M2) |
| `6eecc96392` | 2026-11-05 | fix(ownership): wave 2 review round 3: tty-only adopt-install, rollback rename-over-link with fchmod, pinned runner and reviewer mutants, lint gaps, docs, CON-050 note (sections 11.4.101, 11.4.276, 11.4.287, 11.4.54) |
| `8be216448a` | 2026-11-05 | fix(fastcycle): fc_timer_run child signals on bash 5.3; sweep never reports success when it did not sweep; R4-C killed without podman (CON-033 round 2: I8, I5, I4) |
| `74ec842e75` | 2026-11-05 | fix(tests): spell the @ alias at run time in the census mutation test, so the census does not flag its own leg (section 11.4.201(1)) |
| `e2bc75106f` | 2026-11-05 | fix(tests): redpin round 2, census guard passes on its own committed tree, carrier-immune RED legs, wider detector (section 11.4.115, 11.4.196(D), 11.4.201(1), 11.4.276(D)) |
| `f21ae37c3c` | 2026-11-05 | fix(dispatch-stamp): the merged tier-class check fails closed again; r7 matrix rows for its branches; silent invalid-regex probe; no project literals (CON-033 round 2: C1, I1, I2, I3) |
| `0b31e433c2` | 2026-11-05 | fix(test): install fixture creates main from the bare HEAD when REPO has no local main (clone -b vehicle layouts) |
| `d0b4527bd2` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/redpin |
| `66935951ea` | 2026-11-05 | Merge origin/main 7f72395 into vehicle/con033; precheck files resolved to main's version (atm1217-base landed); drop stray partial sweep fixture (M1) |
| `7f7239547e` | 2026-11-05 | docs(tracker): register atm1217-base round-2 follow-ups CON-055..CON-063 (section 11.4.276(G.2), 11.4.202) |
| `05851cb3ab` | 2026-11-05 | Merge main eabcfe0 into vehicle/atm1217-base |
| `220cd2a126` | 2026-11-05 | fix(test): install/test_detection native-alias oracle compared '' with ' ' when no accounts exist (trailing-space mismatch); normalise both |
| `eabcfe0435` | 2026-11-05 | docs(tracker): CON-043 PROVISIONAL-DONE, CON-023 provisional, register follow-ups CON-049..CON-054, CHANGELOG f8a45db rule, CONTINUATION baseline 0 (section 11.4.290, 11.4.276(G.2), 11.4.202) |
| `94ae40d9d9` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/ownership-wave2-r3 |
| `6c7bc578fb` | 2026-11-05 | feat(ownership): wave 2 round 2 tree, squashed so the WIP commit 6b7462a never reaches main; tracker items CON-049/050 re-minted through the workable-items engine (sections 11.4.288, 11.4.54, 11.4.93) |
| `2ca4d1b47f` | 2026-11-05 | fix(tests): pin RED artifacts of five multitrack guards to the pre-fix commit e60cbde (redpin class, section 11.4.115, 11.4.224, 11.4.292(E)) |
| `2e5f35218a` | 2026-11-05 | docs(tracker): CON-047 durable corpus citation (bundle of 94a1d28), residual shapes from review rounds 2-3, reproduction record reproduced-host-fixture with in-repo evidence (review F4, F8, N4; 11.4.197, 11.4.214, 11.4.292, 11.4.294) |
| `7cab83287d` | 2026-11-05 | fix(test): batch_bisect_r3 escape probes assumed a 4-level-deep TMPDIR; use enough ../ to reach /tmp from any depth (was NOT ok C3 under a deep TMPDIR, now 8/8) |
| `1f65b06113` | 2026-11-05 | test(fastcycle): honest SKIP (rc 77, topology_unsupported) for 26 tests that need consumer-project data absent from canon; manifest row for the skip helper (census 842); MANIFEST-OK |
| `a5c5df300c` | 2026-11-05 | fix(tests): the round-2 test additions pass the gate they test (quote-safe git helper, literal printf format, D5 comment no longer parsed as a directive) (section 11.4.276(G)) |
| `f8a45dba0e` | 2026-11-05 | fix(gates): CON-043 round 2, a list path that is not a regular file (/dev/null) means no list, not BLIND (section 11.4.201(1)) |
| `0b79d0c0d4` | 2026-11-05 | fix(gates): CON-046 review round 3 (structural) — single-commit waiver bound to (path,old,new) with a capped expiry, forward-first decision table, checked index read, locale-independent authoriser check, consumer item key (section 11.4.288(D), 11.4.276(E)); CON-046 stays open (defensive hardening, 11.4.115(G)) |
| `4cd886e6db` | 2026-11-05 | fix(precheck): derive the shellcheck dialect from the shell= directive and the extension; tests for co-pack, test mode and binding checks (review round 2, section 11.4.276(G)) |
| `7ed1fe71b7` | 2026-11-05 | test(gates): census round 3, pin keyword and += assignment owners (G6-G9, kill RN1/RN7), one-line region separator (F7/N3), CON-047 KNOWN-FAIL corpus K1-K5, jq-region suite in manifest and meta-test (11.4.276(G), 11.4.201, 11.4.250) |
| `360e9752d5` | 2026-11-05 | fix(gates): CON-043 fix round 2, pinned RED gates, SKIP before rule 3, owning-repo blob id, strict list parser (section 11.4.245, 11.4.276(G)) |
| `da9d4253c4` | 2026-11-05 | fix(full-suite): read a submodule path with a space or TAB whole (CON-030, section 11.4.292) |
| `c41b6c7aa6` | 2026-11-05 | Merge main 8e496db into vehicle/census-safe |
| `ad7be34188` | 2026-11-05 | Merge main 8e496db into vehicle/con043 |
| `17dd8032cf` | 2026-11-05 | Merge commit '8e496db' into vehicle/atm1217-base |
| `8c0b137e78` | 2026-11-05 | fastcycle: bring over the non-superseded parts of the HELD snapshot 4b13814 (CON-033, section 11.4.288(C.7)(5)) |
| `ee669c4efd` | 2026-11-05 | test(gates): strict-mode canon count derives from the scan without exclusions (CON-043) |
| `bc788b7756` | 2026-11-05 | fix(gates): census region owner checks variable assignment before whole-line nonjq/file (review F1), W1/W2/G1-G5 cases kill RM8/RM14, CON-047 KNOWN-FAIL pinned to its signature (11.4.201, 11.4.224) |
| `4402ae80be` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/con046 |
| `50166ce2c5` | 2026-11-05 | feat(gates): frozen-evidence exclusion list for the oracle gate, baseline 64 -> 0 (CON-043, section 11.4.245) |
| `8ad0e53942` | 2026-11-05 | fix(tests): precheck gate tests hermetic (scratch copies carry precheck_common.py; commit-tree uses explicit identity) (section 11.4.102, 11.4.224) |
| `26c82800bb` | 2026-10-09 | fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) |
| `c7fced370a` | 2026-10-09 | bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review |
| `3be7f1a241` | 2026-10-09 | fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) |
| `bc0953ecd7` | 2026-10-09 | bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review |
| `8e496db76b` | 2026-11-05 | docs(gates): CON-044 round 2, truthful basis-line rationale (llmctl uses it, 115 lines), order basis-above-oracle, kill fixtures for RM1/RM2 (section 11.4.245, 11.4.6) |
| `310f5818f1` | 2026-11-05 | Merge main ef18fea into vehicle/con044 |
| `2fbbf3d397` | 2026-11-05 | fix(gates): CON-046 review round 2 — worktree env, ancestry rc, strict expiry, index-staged waiver w/ committer+item checks, -z/pwd -P, layout SKIP, WARN on diverged, +21-mutant paired test (section 11.4.288(D)); CON-046 stays open (defensive hardening, 11.4.115(G)) |
| `2f04959d20` | 2026-11-05 | Merge main (feacc50) into vehicle/census-safe |
| `ef18feadcb` | 2026-11-05 | fix(tests): make the cm_jev_detection env-override matrix case hermetic (CON-023, section 11.4.292) |
| `a3f7527773` | 2026-11-05 | docs(gates): CON-044 document that the '# basis:' line is not enforced by the oracle gate, pin it with mutation tests (section 11.4.245, 11.4.6) |
| `8afca2f070` | 2026-11-05 | feat(gates): CM-SUBMODULE-PIN-NOT-DOWNGRADED gate + pre-commit hook + paired mutation test (CON-046, section 11.4.288(D)) |
| `cae930ac80` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/manifest-triage |
| `feacc5073e` | 2026-11-05 | docs(continuation): rev 2, reboot resume point with unlanded wip branches (section 12.10, 11.4.131) |
| `dbe1b65404` | 2026-11-05 | test(gates): closure N3-negative is an honest KNOWN-FAIL (exit 3) pinned to new tracker item CON-047; mutation test counts only closure rc 1 as a kill |
| `c1ac3a1061` | 2026-11-05 | test(full-suite): manifest rows for the wiring-ledger tests (census 841); MANIFEST-OK |
| `beab658c7a` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/manifest-triage |
| `b5b367887b` | 2026-11-05 | test(install): fixture upstream HEAD is main regardless of REPO checkout branch |
| `c73298af0f` | 2026-11-05 | fix(config): allowlist the fixed-case eval rows of the 11.4.294/295 anchor gates (indirect-mechanism, same reason as sibling rows) |
| `2ddece9967` | 2026-11-05 | test(gates): census jq-region cases killing reviewer mutants M3/M4/M6/M9 (11.4.224) |
| `e37aa4bde4` | 2026-11-05 | fix(gates): env census keeps the jq env check armed when region ownership is undecidable (CON-015, CON-016) |
| `4501fe34a4` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/ownership-wave2 |
| `96574e3623` | 2026-11-05 | feat(ownership): wave 2 - E01 installed-by-this-checkout fact, L03 wiring --inventory/--check, rollback preflight hardening, C01/C02 evidence |
| `1a39038538` | 2026-11-05 | test(anchors): test_link_check line-number assertion no longer depends on path length (80-char slice failed under long TMPDIR) |
| `cb31e32a1a` | 2026-11-05 | docs(tracker): register 13 owed follow-ups as workable items CON-034..CON-046 (section 11.4.202, 11.4.93) |
| `f4bcb263d5` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/ownership-wave1 |
| `bb0c856e07` | 2026-11-05 | test(full-suite): add 23 missing manifest rows (census 816->839), guide census synced; MANIFEST-OK |
| `84084a2094` | 2026-11-05 | fix(submodules): restore containers pin to 5ea870a (auto-commit 724d818 regressed it to 22b4970, an ancestor; section 11.4.288(D)) |
| `790f1ce967` | 2026-11-05 | Auto-commit 1793873707538 |
| `724d818f69` | 2026-11-05 | Auto-commit 1793873414905 |
| `c0aef49a90` | 2026-11-05 | docs(continuation): resume file for host reboot, state main 1644f06, unlanded vehicles, owed work (section 12.10, 11.4.131) |
| `1644f06396` | 2026-11-05 | chore(oracle-ratchet): wave b3 llmctl golden_stats annotated, baseline 77 -> 64 (only frozen RED evidence remains) |
| `2ad4d66a17` | 2026-11-05 | fix(extensions): ownership wave 1 review fixes F1-F5 (rollback unlinks only ours rows and is atomic, backup dir ignored, usage errors, mutant killers) |
| `e98e121ce0` | 2026-11-05 | Merge constitution main (5884da5) into vehicle/oracle-wave-b2; baseline re-written (total 77), llmctl bumped |
| `f2f8665b86` | 2026-11-05 | chore(oracle): wave b2 llmctl oracle annotations, baseline 269 -> 167 |
| `5884da5880` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/oracle-wave-b1 |
| `547f086b6a` | 2026-11-05 | chore(submodules): bump llmctl to wave b1 follow-ups tip |
| `a57e07a163` | 2026-11-05 | chore(oracle-ratchet): wave b1 llmctl annotations (269 -> 179; golden_runner 39->0, jevbench_adapter 34->0, golden_stats 30->13) (section 11.4.245) |
| `e78e29409c` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/atm1220-followups |
| `006da9fa9d` | 2026-11-05 | chore(submodules): bump containers to merged oracle wave a1 tip |
| `db73f5486a` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/oracle-wave-a1 |
| `a1d553a367` | 2026-11-05 | Merge branch 'main' of /home/milosvasic/Projects/constitution |
| `d717fc6c5b` | 2026-11-05 | test(fastcycle): ATM-1220 follow-ups CON-009/011/013 -- rows killing reviewer mutants A,C,G,H,I, RW6/RW7 registered as r6 rows, census refuses BASH rebinding + injected-BASH test |
| `ac4a6840ef` | 2026-11-05 | chore(oracle-ratchet): drop alias_e2e_test.py from baseline (2 -> 0 after probe_* rename; total 271 -> 269) (section 11.4.245) |
| `8921ef4b10` | 2026-11-05 | Merge remote-tracking branch 'origin/main' into vehicle/oracle-wave-a1 |
| `259c067586` | 2026-11-05 | chore(oracle-ratchet): wave a1 follow-ups - bump pointers to merged submodule tips (section 11.4.245, 11.4.288(D)) |
| `28d0536d74` | 2026-11-05 | chore(oracle-ratchet): wave a1 - lower baseline 321 -> 271; bump containers and llmctl pointers (section 11.4.245, 11.4.288(D)) |
| `179240185f` | 2026-11-05 | fix(constitution): restore the nested containers and llmctl gitlinks to their fetchable remote tips |
| `aa0be2e46d` | 2026-11-05 | Merge remote-tracking branch 'gitflic/main' |
| `0fdae50e22` | 2026-11-05 | cascade: feat(states): land schema v8 reproduction and investigation states: constitution pin to 11.4.294/295, tracker migrated, row pages read DB detail columns, one-spelling consumer fix (host evidence only, PROVISIONAL-DONE) |
| `6b06296aa5` | 2026-11-05 | Merge vehicle/agentlabel (agent-type label definitions, review GO-with-follow-ups) onto latest main |
| `a5bcdbfe9c` | 2026-11-05 | Merge vehicle/followups-register: tracked register (CON-001..CON-033) for review follow-ups; ticket key CON confirmed by operator |
| `265f01966e` | 2026-11-04 | feat(extensions): ownership redesign wave 1 - wiring ledger library, per-root refs file, inventory/adopt/backup/rollback (foundation, not wired) |
| `5144aedd55` | 2026-11-04 | docs(tracker): register 33 minor-class review follow-ups as workable items CON-001..CON-033 (section 11.4.276(G.2), 11.4.202) |
| `e9e8dfb29a` | 2026-11-04 | feat(workable-items): reproduction and investigation state columns (schema v8), states import/freeze, validator and render support; rebuild the tracked binaries (engine side of constitution section 11.4.294) |
| `03a8054d02` | 2026-11-04 | feat(constitution): §11.4.294 reproduction and investigation states + §11.4.295 substitute app, same verdict (operator mandates 2026-11-03) |
| `a06becfaad` | 2026-11-04 | fix(multitrack): agent-label byte-exact path captures, class R7-1..R7-5 (fixer round 8, operator-authorised extra round) |
| `820a9025d9` | 2026-11-04 | Merge vehicle/full-suite-runner: deterministic full-suite runner (tree identity checked start/per-unit/end, committed operator roster); review r6 GO-with-follow-ups |
| `5f05ca9a2a` | 2026-11-04 | Merge vehicle/runner-canon-fixes: codegraph resync via writer entry (--wait), jvm-daemons RED derivation, env-census false positives, label-sync wrapper status fix; review r2 GO-with-follow-ups |
| `378f714df4` | 2026-11-04 | Merge vehicle/atm1220-carry: baseline_replay trusted-parent work (V4 rounds, lost-SIGINT/QUIT fixes); review r4 GO-with-follow-ups |
| `67b9a00667` | 2026-11-04 | fix(label-sync,codegraph): agent's own 127 after a forwarded signal is kept; delay seams bounded; resync waits for the index run |
| `d4dfe7bd78` | 2026-11-04 | fix(full_suite): review r5 R5-1 identity re-checked before every unit and at the end, R5-2 symlinked roster/lock refused, M4 M7 pinned, operator roster (round 6) |
| `f2ee9a8ca6` | 2026-11-04 | Merge vehicle/killpg-followups: third-party prune K1 class closed; review r5 GO-with-follow-ups (N-1, N-2 tracked) |
| `966b7b49cd` | 2026-11-04 | fix(fastcycle): ATM-1220 round 4 -- close review r3 B1-B3 as classes (PIPE before DEGRADED write, QUIT kept trapped to exec, degraded-env row, mutants registered) |
| `b8c310b3b0` | 2026-11-04 | fix(lib): third-party prune requires the module git dir when one exists (r4 K1 class: a foreign directory made to look like the recorded checkout) |
| `5c91a9eade` | 2026-11-04 | fix(label-sync): agent-run wrapper returns the agent's own status when a handler interrupts wait (rc 138 race); spawn-window oracle no longer counts wrapper time |
| `76ac981c87` | 2026-11-04 | fix(fastcycle): ATM-1220 block stop signals in the caller's bash before the exec into the supervisor (R7N6SWEEP lost-SIGINT root cause) |
| `b7e944cfbe` | 2026-11-04 | fix(gates): env census reports a jq env dump only for quoted text that is jq code |
| `46015f5372` | 2026-11-04 | fix(full_suite): review r4 F1 + own mutants O2 O5 O7 O9 + F3 F4 F5 F6 F9 F10 (round 5) |
| `45639d2259` | 2026-11-04 | fix(extensions): speckit-bridge review follow-ups N1-N5 (relative SUPERSPEC_FROM test, exact L2 probe assertion, nonce-gated reduced seam, abs_local_source warnings, network-absent fixture-build classifier) |
| `1bb7a175bd` | 2026-11-04 | fix(multitrack): jvm-daemons RED reads a derived pre-fix pattern and stubs the live-PID seams (was rc 94 / blind) |
| `863bfdbbf2` | 2026-11-04 | fix(codegraph): route codegraph_update_and_resync.sh through codegraph_safe.sh, stop masking failure |
| `a36fbd4e32` | 2026-11-04 | fix(gates): killpg scope round 4 — pin every level by directory fd (H1 TOCTOU class) + H2 snapshot fixtures |
| `639979cfc8` | 2026-11-04 | test(fastcycle): carry review r2 follow-ups N1-N5 (order row repointed, std-fd access-mode check, census/skip-count tests, env-wrapper SKIP, measured figures) |
| `fb552b38ff` | 2026-11-04 | fix(multitrack): agent-label installer/generator path-resolution class R6-1..R6-3 (fixer round 7) |
| `f81f41d59a` | 2026-11-04 | fix(full_suite): review r3 P1-P11 (structural summary parser, excluded audit + lock, discarded-status members run alone, PASS-FULL-WITH-KNOWN, topology preflight, js/bats/smoke census) |
| `a412184f1e` | 2026-11-04 | fix(lib): third-party prune reads the worktree manifest by ONE bounded no-follow non-blocking open; git and the reader are time bounded |
| `873db6fde2` | 2026-11-04 | fix(full-suite): a passing single-check line is not a summary (false FAIL on sol02) |
| `ae4050caca` | 2026-11-04 | fix(full-suite): round-3 fixes N1-N13 (structural membership, complete census, hash-chained results, honest labels) |
| `aab700b513` | 2026-11-04 | fix(fastcycle): carry review r1 findings F1-F7 (std-fd repair before ctypes + CLOEXEC, anchor-drift census, RV1/RV3 tests, HUP-ignored SKIP, uid SKIP cause) |
| `e49fc5877c` | 2026-11-04 | fix(lib): third-party prune parses only worktree bytes that hash to the stage-0 100644 index entry; git runs under env -i |
| `d9e64c7f78` | 2026-11-03 | fix(full-suite): review r1 findings F1-F15 for the full-suite runner |
| `d529112e81` | 2026-11-03 | agent-label: round-6 (extra narrow round) fixes - per-process links refused (R5-1), symlink-before-'..' tested (R5-2), un-enterable root tested (R5-3), doc (R5-4) |
| `c092c6c839` | 2026-11-03 | fix(lib): third-party prune reads manifest marks from the index blob and refuses skip-worktree / assume-unchanged entries |
| `1e9a2c4fca` | 2026-11-03 | Merge vehicle/speckit-followups: bridge review follow-ups F1-F8 (relative paths, rm scope tests, LIVE-FIXTURE-BUILD fail, SPECIFY_BIN in probe); review r1 GO-with-follow-ups (N1-N5 tracked) |
| `592dc73c90` | 2026-11-03 | feat(scripts): section 11.4.40 full-suite retest runner with self-test and guide |
| `745a95eee9` | 2026-11-03 | fix(extensions): speckit-bridge review follow-ups F1-F8 (rm scope + rc1/[] + relative-input tests, relative local --superb-from, relative SPECIFY_BIN in validator, probe honours SPECIFY_BIN, live-fixture build failure FAILs) |
| `f2c6206e6c` | 2026-11-03 | Merge main (9d27081) into vehicle/agentlabel |
| `fd34b84bb0` | 2026-11-03 | agent-label: round-4 review fixes - realpath-free canonicalisation (R4-1), strict/exact/prefix probes (R4-2..R4-4), docs (R4-5), branch_pattern HEAD check (R3-5) |
| `f77a785119` | 2026-11-03 | fastcycle: extract the collect_baseline / select_sample / build_deploy_qa_events sources and tests from the HELD snapshot 4b13814 |
| `12a2e00277` | 2026-11-03 | agent-label: round-3 gate probes and meta mutants R14-R16, X3-X7 (X4 keyed at declaration, X5 ancestor-of-real-home probe) |
| `1fe98248bb` | 2026-11-03 | Merge branch 'main' of /home/milosvasic/Projects/constitution into vehicle/agentlabel |
| `0e6628efc8` | 2026-11-03 | agent-label: fix round-3 review R3-1..R3-3,R3-6 (root and system-dir refusal, mutant killers X3-X7, residuals documented) |
| `25791ffe63` | 2026-11-03 | agent-label: fix round-2 review findings R2-1..R2-7 (symlinked/empty-HOME refusal, prune safety, gate probes, wording) |
| `61ebc3186c` | 2026-10-14 | fastcycle V4 round 15 (ATM-1220 r9, STRUCTURAL §11.4.276(E)): close the round-8 review -- lock home from the password database, the census closes the assignment/emptying CLASS, every reviewer mutant caught |
| `7631d76210` | 2026-10-14 | fastcycle V4 round 14b: [R12PARITY-rootsticky] uses /tmp itself, not ${TMPDIR} |
| `ac4f7a1e17` | 2026-10-14 | fastcycle V4 round 14b: state the remote-ACL boundary of the trusted-parent rule |
| `ab451c003a` | 2026-10-13 | fastcycle V4 round 14 (scoped follow-up, fresh budget): close the round-7 review -- an ACL grant is never "group-private", the census's 7 escapes, the /tmp lock pre-plant |
| `1e98bb6247` | 2026-10-13 | fastcycle V4 round 7 (the LAST budget round, §11.4.276): close the round-6 review -- group-private trust, a fail-closed census, every reviewer mutant caught |
| `7e8ea9a93b` | 2026-10-13 | fastcycle V4 round 6 (STRUCTURAL, §11.4.276(E)): ONE trusted-parent rule, both languages, removal through held fds |
| `aa21a6bd79` | 2026-10-13 | fastcycle V4 round 5 (focused, §11.4.276): never block on a planted name -- one open helper pair, class-wide |
| `fd687e3665` | 2026-10-13 | fastcycle V4 round 4 (STRUCTURAL, §11.4.276(E)): one lease for the state directory |
| `db379303ec` | 2026-10-12 | fastcycle V4 round 3 (STRUCTURAL, §11.4.276(E)): report state outlives every decider |
| `c5a1e3950f` | 2026-11-03 | fastcycle: extract the baseline-supervisor and test parts of the HELD snapshot 4b13814 needed by V4 rounds 3-15 |
| `6adc6edc48` | 2026-11-03 | agent-label: fix the 2026-11-03 review findings F1-F11 of tip 033fde2 |
| `45749432f5` | 2026-10-08 | fix(fastcycle): T048 round-3 STRUCTURAL baseline redesign — single supervisor (subreaper, PDEATHSIG chain, pidfd signalling, CLOEXEC locks, ledger cleanup) replacing trap/token/proc-scan stop machinery; stop-matrix test; V4R3-1..14 closed |
| `57916f20d8` | 2026-11-03 | Merge 033fde2 (agent-type label definitions) onto main 92a9ecf |
| `033fde2c95` | 2026-10-15 | agent-label definitions: T<N>-<branch>-<model>-<effort> agent types (generator, installer, hook, §11.4.182/§11.4.231 extension, CM-AGENT-TYPE-LABEL gate) |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73.4^{commit}
git log --oneline helixconstitution-v73.3..helixconstitution-v73.4 | wc -l
git diff --shortstat helixconstitution-v73.3..helixconstitution-v73.4
python3 scripts/release/release_changelog.py . helixconstitution-v73.4 --print | diff - docs/changelogs/helixconstitution-v73.4.md
```

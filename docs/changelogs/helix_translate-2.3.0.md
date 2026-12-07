# Release log — helix_translate-2.3.0

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (30)](#features-30)
  - [Fixes (2)](#fixes-2)
  - [Documentation (3)](#documentation-3)
  - [Chores and maintenance (1)](#chores-and-maintenance-1)
  - [Other changes (116)](#other-changes-116)
- [Full commit list (152 commits, newest first)](#full-commit-list-152-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helix_translate-2.3.0` |
| Commit | `9f3147e2aa5bb4cec25ac484c4b5df4944ce8817` |
| Date | 2026-06-15T22:11:59+03:00 |
| Previous release | none (first release in this line) |
| Commits in range | 152 |
| Footprint | 20 files changed, 7226 insertions(+), 7540 deletions(-) |

## Changes by type

### Features (30)

- **§11.4.155**: project-name-prefixed feature/QA recording filenames (User mandate 2026-06-15) (`726b019922`)
- **§11.4.154**: window-scoped capture + fresh-corpus rotation for feature/QA recordings (`cf3afdeeac`)
- **§11.4.153**: per-feature Status+Status_Summary doc set with mandatory video-recording confirmation (`74e7fbe68e`)
- **constitution**: §11.4.152 — Crashlytics-recorded-data continuous monitoring + systematic-debug + regression-test-coverage mandate (`6445733e20`)
- **constitution**: §11.4.151 project-prefixed release-tag/version mandate (`5e671fe9bf`)
- extend atmBracketIDRe to accept BOB-NNN IDs (`4ede601d92`)
- **§11.4.123**: Rock-solid-proof-or-deep-research mandate (User mandate, 2026-06-03) (`4214be6786`)
- **§11.4.122**: No-silent-removal-of-existing-components-without-operator-confirmation mandate (`f36dd9a7e2`)
- **§11.4.114–§11.4.121**: eight universal anchors from the 1.1.8-dev live-defect remediation (`e1c0a66e92`)
- **11.4.113**: absolute no-force-push + merge-onto-latest-main mandate (`d90ab87351`)
- **§11.4.110/§11.4.111/§11.4.112**: three new universal anchors derived from 2026-06-03 audio/video/rigor research (`6da117146d`)
- **§11.4.109**: anti-forgetting enforcement anchor — UNCONFIRMED forensic-anchor marker (`1d9e5d6e5d`)
- **§11.4.108**: Four-layer fix-verification + runtime-signature-as-definition-of-done mandate (`34a97721a2`)
- **workable-items**: add update/reopen/block subcommands + export pipeline (`42ad8a380b`)
- **§11.4.105**: natural-language intent recognition & clarification (`c79588371d`)
- **§11.4.104**: participant identity, attribution & notification-tagging (`52529977ef`)
- **workable-items**: implement add/close/report subcommands (§11.4.93) (`ce82fa152d`)
- **workable-items**: structure Fixed.md items — 3 ATMOSphere heading shapes (7→42, byte-identical) (`9b74f962ec`)
- **§11.4.103**: strengthen to ≥3 parallel streams + auto-backfill (operator mandate 2026-05-29) (`502193c528`)
- **§11.4.102**: Mandatory systematic-debugging activation + always-loaded skill-discovery + plugin-dependency availability (`656b43a75c`)
- **workable-items**: backward-compatible parser for ATMOSphere tracker format (§11.4.93/95) (`995bd2ffcf`)
- **workable-items**: functional md↔db sync + validate + byte-identical round-trip (§11.4.93/95 — HXC-013) (`e460a5ddbd`)
- **§11.4.99**: Latest-Source Documentation Cross-Reference Mandate (`c64094748c`)
- **§11.4.98**: Full-Automation Anti-Bluff Mandate — live tests MUST be re-runnable without manual intervention (`6828ff299f`)
- **§11.4.78**: CodeGraph code-intelligence mandate (`208e2c8cdb`)
- **§11.4.41**: pre-force-push merge-first mandate (User mandate 2026-05-17) (`6b999bf7a8`)
- **§11.4.40**: full-suite retest before release tag mandate (User mandate 2026-05-17) (`9b52046bc2`)
- **§11.4.39**: per-feature on-device end-user validation mandate (`8e26e63fe9`)
- **§11.4.38**: installable-asset evidence mandate (`b728e42808`)
- **11.4.37**: add fetch-before-edit mandate (`1b0b03a222`)

### Fixes (2)

- **§11.4.80**: codegraph_sync.sh sanitize_tail — ANSI/CR-strip + hard-cap log capture (bytes+lines) so a runaway spinner can't corrupt Status.md (`8254a779c0`)
- **const052**: rename Upstreams/ -> upstreams/ (HXC-001 §11.4.29) (`7f738dfeb2`)

### Documentation (3)

- **§11.4.106**: add Docs Chain mechanical doc/DB sync engine anchor + propagate to CLAUDE/AGENTS/QWEN (`883ccc1da7`)
- **§11.4 covenant**: QWEN.md — add the operator's leading anti-bluff clause (cross-file consistency) (`8ec2b38161`)
- **codegraph**: R2 — universalize Status.md (§107 → §11.4) + refresh HTML+PDF siblings (`84c948d6ae`)

### Chores and maintenance (1)

- **§11.4.103**: html/pdf exports for 502193c + codegraph Status ledger (`80d1a55243`)

### Other changes (116)

- §11.4.156 (all CI/CD automation MUST be disabled) + §11.4.157 (GEMINI.md maintained in lockstep) + GEMINI.md back-fill §11.4.142–157 (`9f3147e2aa`)
- §11.4.150 — Mandatory deep multi-angle web research per change/issue, before declaring fixed or structural (User mandate 2026-06-11) (`be2bf891c2`)
- §11.4.147 + §11.4.148 + §11.4.149 — reviewed-GO governance anchors (crashed-agent respawn-until-complete + no-work-loss registry; +§148/§149) committed across Constitution/CLAUDE/AGENTS/QWEN(+GEMINI) .md/.html/.pdf/.docx (`dfefbe1f23`)
- §11.4.144 + §11.4.145 + §11.4.146 — device-availability-following + independent multi-angle impact-research + reproduce-first-then-extend (`ba0f702727`)
- §11.4.143 — Real-user-journey mandate for video-streaming-app full-automation tests (`f26368bd8b`)
- §11.4.142 — Universal code-review mandate (every change reviewed, always, no exception) (`8e4f5488b9`)
- §11.4.140 BACKGROUND v2 — concurrency rule: multiple BACKGROUND run simultaneously, subagent-driven, capacity-bounded (User mandate 2026-06-09) (`5e35d94ca0`)
- §11.4.140 BACKGROUND action v2 — durable (never-lost) + non-interrupting (User mandate 2026-06-09) (`de8a9c9e74`)
- 1.2.0-dev: §11.4.140 universal action-prefix system (ACTION_NAME :: / 4-form grammar / BACKGROUND action) + §11.4.141 token-efficiency mandate (cache static governance + model-tiering + thin-index + measurement harness). Both fully tested (action-prefix 91/0 grammar + 10/0 hook + 3 mutations; token-eff 14/0 unit + integration cache_read>0 + 4/0 meta-test). Classification: universal (§11.4.17). User mandates 2026-06-09. §11.4.113 no-force-push. (`60e2d667ec`)
- cascade: 1.2.0-dev audio batch — AUD-SW + AUD-LBL + ATM-329 + 8 gates + governance §11.4.135-139/§11.4.106 + ATM-342..345 (operator: implement-audio-now+rebuild) (`9e96f6bcc3`)
- Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution (`f861df50a2`)
- cascade: 1.2.0-dev audio batch — AUD-SW + AUD-LBL + ATM-329 + 8 gates + governance §11.4.135-139/§11.4.106 + ATM-342..345 (operator: implement-audio-now+rebuild) (`f26e960f57`)
- Auto-commit (`997a0b5fa0`)
- §11.4.134 — Code-review iterate-until-GO + rock-solid-evidence mandate (User mandate 2026-06-08) (`f89269f01c`)
- §11.4.133 — Target-System + hardware safety mandate (User mandate 2026-06-08) (`8dbd97f79e`)
- Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution (`9ab360d65a`)
- cascade: 1.1.9-dev: SurfaceFlinger stability CD-1/2/3 (ATM-335/336/340 Issues->Fixed) + §FY multichannel SoC-side + ATM-313 CMA-256MB + ATM-334 idle-dim + ATM-312 MPV interop + §11.4.131 session-resumption-file mandate + §11.4.132 risk-ordered-validation (constitution 593df8a) + known-FAIL 1.2.0-dev items (ATM-341 Prime/AppleTV + refs ATM-306/329/309/§Y/§AG) per operator sign-off 2026-06-07. Validated: §11.4.130 targeted GREEN N=3 both devices (SF/CMA/idle-dim/MPV/§FY-SoC); §11.4.40 full regression partial+operator-accepted (FAILs known-open/structural/topology, documented). Image 766bac3b build 1780816759. SKIP_FACTORY_RESET no-wipe guard. NOT including dolby (deferred post-tag, task#10). (`f979005bf0`)
- Auto-commit (`7e33a7bc82`)
- §11.4.132 Risk-ordered validation priority mandate (User mandate 2026-06-07) (`593df8af26`)
- §11.4.131 — Standing session-resumption file mandate (User mandate 2026-06-07) (`6d6c5f046c`)
- Regenerate governance html/pdf exports for §11.4.128/§11.4.129/§11.4.130 (§11.4.65 universal-markdown-export sync) (`6e0660409a`)
- §11.4.130 — Post-remediation validate-the-fix-FIRST-after-redeploy mandate (User mandate 2026-06-06) (`a350aa03e3`)
- Add §11.4.128 (always-on device-recording) + §11.4.129 (huge-blocker release protocol) universal anchors (`371fa856c7`)
- §11.4.127 — Session-handoff resumption-prompt mandate (User mandate, 2026-06-06) (`7734c04a18`)
- §11.4.126 — Default autonomous-loop working mode from first prompt (User mandate, 2026-06-04) (`e602b2e5a3`)
- Constitution §11.4.125: code-review-agent gate before pre-build + main build (User mandate 2026-06-04) (`b72c0ac006`)
- Constitution §11.4.124: dead/unwired-code investigate-before-remove mandate (User mandate 2026-06-04) (`ea76bb02bc`)
- §11.4.107 — Anti-bluff AV/test-validation techniques mandate (User-driven research, 2026-06-02) (`a95a5bd6c6`)
- merge: integrate version_tags workstream onto authoritative main (42ad8a3) — no work lost (`dd1f779ac6`)
- cascade: chore(1.1.8-dev-rc1 cascade): commit + push all owned submodule source + parent pointers to all upstreams (`f2ae1cf2d9`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`008b63c57a`)
- cascade: 1.1.7-dev doc-sync: regenerate Issues/Fixed summaries + HTML/PDF exports (§11.4.12/53/65) + bump lagged constitution pointer (post §11.4.35-demotion 4d1aaee + §11.4.101). Validated set §GO/§GI/§GS-2/§GP committed (c91cedfed37); tag DEFERRED per operator (manual-test first, preserve D3/D4 media). §GS-1-HW deferred (deep libmpv rebuild), §GR/§GL/§FU operator-gated. (`1052d3f8f4`)
- cascade: 1.1.7-dev validation batch: §GS-1 rkmpp on-device validated (HW-decoder engages but libmpv drm_prime↔VO interop blocked for 10-bit → SW fallback works; HW-decode deferred, rkmpp infra kept) + §GO/§GI/§GS-2 re-confirmed PASS on rkmpp build cd3d0caf + §GP-compliance (anti-bluff audit 100%, ab_send_action + EVIDENCE_PATTERN api-flow class) + §11.4.35 video-color DEMOTED constitution→project (native rule in CLAUDE/AGENTS/QWEN + ATMOSPHERE_CONSTITUTION) + lagged submodule pointers (constitution 4d1aaee, helixqa resolved). §GR/§GL operator-gated (evidence-backed: §GR 2 non-repros, §GL Netflix pinned). §GM pipeline complete (validate pending). (`6017af91ce`)
- Demote §11.4.100 video-color fidelity to ATMOSphere project per §11.4.17/§11.4.35 — project-specific (RK3588/MPV/Arvus), not universal; tombstone retained (`4d1aaeeded`)
- §11.4.101 — Autonomous-decision-over-blocking mandate (User mandate, 2026-05-28) (`24d7372bc7`)
- Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution (`3244bf4871`)
- cascade: 1.1.7-dev §GS-1: MPV rkmpp HW HEVC decode — FFmpeg --enable-rkmpp (CONFIG_HEVC_RKMPP_DECODER=yes, 19 rkmpp syms in libavcodec.so) + tracked configure-sentinel patch (device MPP ABI predates mpp_buffer_sync_begin_f, unused by rkmppdec.c) applied idempotently by ffmpeg.sh + MPVView.kt HWDECS=rkmpp,rkmpp-copy,v4l2m2m-copy,mediacodec + rebuilt MPV APK; §GT HelixQA compliance: install_upstreams on security+LLMsVerifier (4 remotes each), helix-deps.yaml refresh 2->8 + LLMsVerifier helix-deps created. §GS-1 on-device validation pending build+reflash D3 (no-reflash blocked by signature mismatch) (`318703a492`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`3f4d690c32`)
- Auto-commit (`83917878e9`)
- Merge remote-tracking branch 'gitflic/main' (`a805920997`)
- §11.4.100 — Video color + visual-quality fidelity mandate (User mandate, 2026-05-28) (`1fe6edf4df`)
- codegraph cadence auto-log — 2026-05-28 update 0.9.4 → 0.9.6 (per §11.4.80) (`9e3bcc59f1`)
- §11.4.97 Maximum-use-of-idle-time + progress-update cadence (User mandate, 2026-05-27) (`15cd4bccce`)
- §11.4.96 Safe-parallel-work-with-long-build catalogue + mandate (User mandate, 2026-05-27) (`dc1ed4e3ca`)
- §11.4.95 Workable-items SQLite DB TRACKED in git, NEVER gitignored (User mandate, 2026-05-27) (`bee0e2ac8d`)
- §11.4.94 Zero-idle priority-first parallel-by-default operating mode + §LA Phase 2 workable-items Go-binary scaffold (User mandates, 2026-05-27) (`3c9c4e9e6d`)
- §11.4.93 SQLite-backed single-source-of-truth for workable items (User mandate, 2026-05-27) (`acbcc6cbc6`)
- §11.4.92 Multi-pass change-evaluation discipline (User mandate, 2026-05-27) (`03bf19688e`)
- §11.4.90 Obsolete status + §11.4.91 Summary-doc clarity mandate (User mandates 2026-05-27) (`ea7e284603`)
- §11.4.89 Background test execution mandate (User mandate, 2026-05-27) (`98a6ff808b`)
- cascade: Phase 39.IO+ §11.4.88 — Background-push mandate + commit_all.sh patch + sweep §11.4.87 propagation 44/44 GREEN (21 submodule pointer bumps + parent §11.4.87 short-form + gate + mutation) + §KA Critical audio matrix scaffold + constitution c90ac6f §11.4.88 (`3a085b91dc`)
- cascade: Phase 39.IO+ §11.4.88 — Background-push mandate (User mandate 2026-05-26) + commit_all.sh patch (flock release IMMEDIATELY after commit; push detached via nohup+disown; --sync-push escape for §11.4.41 force-push only) + constitution submodule e81f141 + sweep all queued work: §11.4.87 propagation 44/44 GREEN (21 submodule pointer bumps + parent CLAUDE+AGENTS short-form blocks + CM-COVENANT-114-87-PROPAGATION gate + paired mutation) + §KA Critical audio quality matrix scaffold (docs/research/audio/KA_audio_quality_matrix.md + test_audio_quality_matrix.sh) + .compressed/ archives delta from §JZ streaming-apps prebuilts (`c90ac6f544`)
- §11.4.88 — Background-push mandate (User mandate 2026-05-26) (`e81f141248`)
- §11.4.87 — Endless-loop autonomous work + zero-idle agent dispatch + anti-bluff testing mandate (User mandate 2026-05-26) (`f6751e9ee9`)
- §11.4.86 — Roster/corpus-backed Status-doc auto-sync mandate (User mandate 2026-05-25) (`6fad066db7`)
- §11.4.85 Stress + Chaos Test Mandate — universal anchor (User mandate 2026-05-24) (`3c2a547b35`)
- Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution (`e84c62d08f`)
- cascade: Phase 39.IM §IZ §IU follow-ups — circuit-breaker telemetry + sync_all_markdown_exports allowlist + HelixQA Challenge for llm_completion (`7157cf6d20`)
- §11.4.83 + §11.4.84 — docs/qa/ end-user evidence mandate + working-tree quiescence rule (User mandate, 2026-05-22) (`92429767b3`)
- §11.4.82 — Iteration-speedup discipline mandate (User mandate 2026-05-22) (`012cfce428`)
- Auto-commit (`625a3da62b`)
- Auto-commit (`77040f0958`)
- §11.4.81 — Cross-platform-parity mandate (User mandate, 2026-05-21) (`6e164f3acf`)
- §11.4.79 + §11.4.80 — Own-org submodules in CodeGraph + regular-update automation (`19ce1b1897`)
- Phase 39.GF §11.4.75 Layer 5 migration — remote CI → local-only enforcement. (`26525b5312`)
- README overhaul — recent-additions catalogue (§11.4.73–78 + QWEN + catalogue) (`4b3dac91a9`)
- Submodules catalogue inventory — §11.4.74 follow-up (`d63fdfb75f`)
- constitution: §11.4.77 Regeneration-mechanism-required mandate (User mandate 2026-05-20). (`245660525f`)
- §11.4.76 — Containers-submodule mandate + QWEN.md creation (`36b74a2804`)
- constitution: §11.4.75 Mechanical Enforcement Without Exception — propagation to CLAUDE.md + AGENTS.md (User mandate 2026-05-20) (`0a70083bb1`)
- constitution: §11.4.73 main-spec versioning + §11.4.74 submodule-catalogue-first (User mandates 2026-05-20) (`34a82b3859`)
- §11.4.72 Audio top-priority mandate (User mandate 2026-05-20). (`9345bbdc72`)
- §11.4.71 Pre-Push Fetch + Investigate + Integrate Mandate (User mandate 2026-05-20). (`d38da583bb`)
- §11.4.70 Subagent-driven execution is the default (User mandate 2026-05-20). (`82ae3d11f5`)
- Phase 39.FO §11.4.11 carve-out: 5 canonical tracker files clarification. (`3c538add62`)
- Constitution: add §11.4.68 positive sink-side evidence mandate (User mandate 2026-05-20) (`a792fdd562`)
- Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution (`584b3eea32`)
- cascade: Phase 39.FK: §11.4.67 shell-script target-shell-parseability mandate (User mandate 2026-05-19). (`33ffaa59cf`)
- constitution: §11.4.66 ToC entry hygiene fix + Revision 2 (`da9d9888cd`)
- constitution: §11.4.61 Markdown metadata table + structured-doc ToC (User mandate 2026-05-19) (`73fe5ebd2c`)
- Constitution: add §11.4.66 blocker-resolution interactive-clarification mandate (User mandate 2026-05-19) (`fa7c72387c`)
- cascade: Phase 39.FJ.cascade: §11.4.65 universal Markdown export mandate — capture submodule-internal CLAUDE.md/AGENTS.md propagation in 17 submodule trees (constitution + 10 owned atmosphere + 6 HelixQA deps). (`e76c31b419`)
- constitution: §11.4.60 documentation always-sync composite covenant (User mandate 2026-05-19) (`17accd262d`)
- Constitution: add §11.4.59 README always-sync mandate (User mandate 2026-05-19) (`4494acb323`)
- cascade: Phase 39.EX: §11.4.58 parallel-development methodology infrastructure (gates + tests + 40-file propagation) (`77c5082f88`)
- constitution: §11.4.54-57 canonical anchors (User mandate 2026-05-19) (`e06a0ee9b0`)
- cascade: Phase 39.DL.2 — §U Screen-dimming + §AJ D3-touch-display-never-dims atomic Issues→Fixed migration with 3/3 deterministic-consistency captured-evidence on D3 + auto-incorporate §11.4.53 Fixed_Summary parity mandate (in-flight user-mandate work picked up from constitution-submodule + parent CLAUDE.md/AGENTS.md working tree). (`49db7e96ff`)
- cascade: Phase 39.DI — §11.4.52 Autonomous-Validation Mandate + §CN CLOSED via instrumentation APK (`3f399bf5b1`)
- Merge remote-tracking branch 'github/main' (`5f5eddceb7`)
- gov(§11.4.41 collision): renumber our §11.4.41-§11.4.50 → §11.4.42-§11.4.51 (`09871a6bc5`)
- cascade: Phase 39.DG (auto-cascade) — submodule work rescue per User mandate 'no work can be lost, broken or corrupted'. CONSTITUTION submodule: §11.4.41 iteration-discipline + §11.4.42 TDD-fix-discipline + §11.4.43 document-revision-header + §11.4.44 integration-status-doc + §11.4.45 validate-recent-work-before-post-flash + §11.4.46 firebase-data-review + §11.4.47 ui-driven-video-testing + §11.4.48 dual-approach-testing + §11.4.49 deterministic-consistency + §11.4.50 live-adb-first-maximization (10 new mandate anchors added during today's session). PRESENTER submodule: §CG ArvusScreenshotReceiver.kt (new, broadcast hook for Arvus dashboard capture) + §CJ AppOverlaySuppressor.kt (new, suppresses PiP/mini-player overlays on primary when video plays secondary) + IVideoOutputStateCallback.aidl extension (onHideAppOverlayOnPrimary method) + AndroidManifest.xml registration + PresenterService.kt §CL same-package REPLACE pattern + PresenterPresentation.kt §CM blackScreenResetPending bypass fix + VideoOutputClient.kt connection fixes. All work authorized in prior turns by User mandate. Cascade per CLAUDE.md MANDATORY COMMIT & PUSH CONSTRAINTS: each submodule committed + pushed to its own remotes first, then parent pointer updated + pushed to all parent remotes. (`2ccc3cc8fb`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`ca7c7d7925`)
- gov(§11.4.10.A): add Pre-store credential leak audit clause (`a56d5c7606`)
- Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution (`464ada145e`)
- Merge gitlab/main (obsolete 2c446c3) into 3c0f44d — drop obsolete §11.4.25-27 numbering (`e53918d8c4`)
- gov: codify §11.4.36 (mandatory install_upstreams on clone/add) (`a214f0c5dd`)
- Constitution: add §11.4.33 + §11.4.34 + §11.4.35 (User mandates 2026-05-15) (`3c0f44d78b`)
- Constitution: add §11.4.25, §11.4.26, §11.4.27 — three User mandates (2026-05-15) (`2c446c3740`)
- gov: codify §11.4.31 + §11.4.32 (submodule-dependency-manifest + post-constitution-pull validation) (`55ceb5ae2e`)
- gov: codify §11.4.30 (.gitignore + no-versioned-build-artifacts) (`6f30ce754d`)
- gov: install_upstreams.sh — support BOTH upstreams/ and Upstreams/ (`45d3678c1d`)
- gov: codify §11.4.29 (lowercase-snake_case-naming) + Upstreams→upstreams transition (`2e65b2dbe9`)
- gov: codify §11.4.28 (submodules-as-equal-codebase + decoupling + dependency-layout) (`7744530edf`)
- gov: codify §11.4.27 (no-fakes-beyond-unit-tests + 100%-test-type coverage) (`6fa762e093`)
- gov: codify §11.4.25 (full-automation coverage) + §11.4.26 (constitution update workflow) (`cdc7b17162`)
- §11.4.24 — Build-resource stats tracking mandate (User mandate 2026-05-14) (`cb27ed8cc6`)
- Phase 39.AO — §11.4.23 Visual-cue & grouping mandate for Issues docs (`6f412f257b`)
- covenant: §11.4.22 Document-sync commit discipline (User mandate 2026-05-14) (`d25c8558da`)
- covenant: §11.4.21 Operator-blocked status + self-resolution exhaustion mandate (User mandate 2026-05-14) (`5e8e59ea36`)
- covenant: §11.4.19 Fixed-document column-alignment AGENTS.md anchor (User mandate 2026-05-14) (`b253b518f3`)
- covenant: §11.4.20 subagent-driven-by-default mandate (User mandate 2026-05-14) (`c739d7e612`)
- covenant: §11.4.17 universal-vs-project classification + §11.4.18 script documentation mandate (User mandate 2026-05-14) (`4d3a21091c`)
- cascade: cascade: 1.1.5-dev Phase 39.AQ — §AJ D3 never-dimming display Phase 1 forensic capture + Constitution submodule porting in flight (`5cca25c21e`)
- Upstreams added. (`e31c840dbf`)
- Create README.md (`54cc93b4de`)
- Initial commit (`d31589a3bf`)

## Full commit list (152 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `9f3147e2aa` | 2026-06-15 | §11.4.156 (all CI/CD automation MUST be disabled) + §11.4.157 (GEMINI.md maintained in lockstep) + GEMINI.md back-fill §11.4.142–157 |
| `726b019922` | 2026-06-15 | feat(§11.4.155): project-name-prefixed feature/QA recording filenames (User mandate 2026-06-15) |
| `cf3afdeeac` | 2026-06-15 | feat(§11.4.154): window-scoped capture + fresh-corpus rotation for feature/QA recordings |
| `74e7fbe68e` | 2026-06-15 | feat(§11.4.153): per-feature Status+Status_Summary doc set with mandatory video-recording confirmation |
| `6445733e20` | 2026-06-13 | feat(constitution): §11.4.152 — Crashlytics-recorded-data continuous monitoring + systematic-debug + regression-test-coverage mandate |
| `5e671fe9bf` | 2026-06-12 | feat(constitution): §11.4.151 project-prefixed release-tag/version mandate |
| `be2bf891c2` | 2026-06-11 | §11.4.150 — Mandatory deep multi-angle web research per change/issue, before declaring fixed or structural (User mandate 2026-06-11) |
| `dfefbe1f23` | 2026-06-10 | §11.4.147 + §11.4.148 + §11.4.149 — reviewed-GO governance anchors (crashed-agent respawn-until-complete + no-work-loss registry; +§148/§149) committed across Constitution/CLAUDE/AGENTS/QWEN(+GEMINI) .md/.html/.pdf/.docx |
| `ba0f702727` | 2026-06-10 | §11.4.144 + §11.4.145 + §11.4.146 — device-availability-following + independent multi-angle impact-research + reproduce-first-then-extend |
| `f26368bd8b` | 2026-06-10 | §11.4.143 — Real-user-journey mandate for video-streaming-app full-automation tests |
| `8e4f5488b9` | 2026-06-09 | §11.4.142 — Universal code-review mandate (every change reviewed, always, no exception) |
| `5e35d94ca0` | 2026-06-09 | §11.4.140 BACKGROUND v2 — concurrency rule: multiple BACKGROUND run simultaneously, subagent-driven, capacity-bounded (User mandate 2026-06-09) |
| `de8a9c9e74` | 2026-06-09 | §11.4.140 BACKGROUND action v2 — durable (never-lost) + non-interrupting (User mandate 2026-06-09) |
| `60e2d667ec` | 2026-06-09 | 1.2.0-dev: §11.4.140 universal action-prefix system (ACTION_NAME :: / 4-form grammar / BACKGROUND action) + §11.4.141 token-efficiency mandate (cache static governance + model-tiering + thin-index + measurement harness). Both fully tested (action-prefix 91/0 grammar + 10/0 hook + 3 mutations; token-eff 14/0 unit + integration cache_read>0 + 4/0 meta-test). Classification: universal (§11.4.17). User mandates 2026-06-09. §11.4.113 no-force-push. |
| `9e96f6bcc3` | 2026-06-08 | cascade: 1.2.0-dev audio batch — AUD-SW + AUD-LBL + ATM-329 + 8 gates + governance §11.4.135-139/§11.4.106 + ATM-342..345 (operator: implement-audio-now+rebuild) |
| `f861df50a2` | 2026-06-08 | Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution |
| `f26e960f57` | 2026-06-08 | cascade: 1.2.0-dev audio batch — AUD-SW + AUD-LBL + ATM-329 + 8 gates + governance §11.4.135-139/§11.4.106 + ATM-342..345 (operator: implement-audio-now+rebuild) |
| `4ede601d92` | 2026-06-08 | feat: extend atmBracketIDRe to accept BOB-NNN IDs |
| `997a0b5fa0` | 2026-06-08 | Auto-commit |
| `f89269f01c` | 2026-06-08 | §11.4.134 — Code-review iterate-until-GO + rock-solid-evidence mandate (User mandate 2026-06-08) |
| `8dbd97f79e` | 2026-06-08 | §11.4.133 — Target-System + hardware safety mandate (User mandate 2026-06-08) |
| `9ab360d65a` | 2026-06-07 | Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution |
| `f979005bf0` | 2026-06-07 | cascade: 1.1.9-dev: SurfaceFlinger stability CD-1/2/3 (ATM-335/336/340 Issues->Fixed) + §FY multichannel SoC-side + ATM-313 CMA-256MB + ATM-334 idle-dim + ATM-312 MPV interop + §11.4.131 session-resumption-file mandate + §11.4.132 risk-ordered-validation (constitution 593df8a) + known-FAIL 1.2.0-dev items (ATM-341 Prime/AppleTV + refs ATM-306/329/309/§Y/§AG) per operator sign-off 2026-06-07. Validated: §11.4.130 targeted GREEN N=3 both devices (SF/CMA/idle-dim/MPV/§FY-SoC); §11.4.40 full regression partial+operator-accepted (FAILs known-open/structural/topology, documented). Image 766bac3b build 1780816759. SKIP_FACTORY_RESET no-wipe guard. NOT including dolby (deferred post-tag, task#10). |
| `7e33a7bc82` | 2026-06-07 | Auto-commit |
| `593df8af26` | 2026-06-07 | §11.4.132 Risk-ordered validation priority mandate (User mandate 2026-06-07) |
| `6d6c5f046c` | 2026-06-07 | §11.4.131 — Standing session-resumption file mandate (User mandate 2026-06-07) |
| `6e0660409a` | 2026-06-06 | Regenerate governance html/pdf exports for §11.4.128/§11.4.129/§11.4.130 (§11.4.65 universal-markdown-export sync) |
| `a350aa03e3` | 2026-06-06 | §11.4.130 — Post-remediation validate-the-fix-FIRST-after-redeploy mandate (User mandate 2026-06-06) |
| `371fa856c7` | 2026-06-06 | Add §11.4.128 (always-on device-recording) + §11.4.129 (huge-blocker release protocol) universal anchors |
| `7734c04a18` | 2026-06-06 | §11.4.127 — Session-handoff resumption-prompt mandate (User mandate, 2026-06-06) |
| `e602b2e5a3` | 2026-06-04 | §11.4.126 — Default autonomous-loop working mode from first prompt (User mandate, 2026-06-04) |
| `b72c0ac006` | 2026-06-04 | Constitution §11.4.125: code-review-agent gate before pre-build + main build (User mandate 2026-06-04) |
| `ea76bb02bc` | 2026-06-04 | Constitution §11.4.124: dead/unwired-code investigate-before-remove mandate (User mandate 2026-06-04) |
| `4214be6786` | 2026-06-03 | feat(§11.4.123): Rock-solid-proof-or-deep-research mandate (User mandate, 2026-06-03) |
| `f36dd9a7e2` | 2026-06-03 | feat(§11.4.122): No-silent-removal-of-existing-components-without-operator-confirmation mandate |
| `e1c0a66e92` | 2026-06-03 | feat(§11.4.114–§11.4.121): eight universal anchors from the 1.1.8-dev live-defect remediation |
| `d90ab87351` | 2026-06-03 | feat(11.4.113): absolute no-force-push + merge-onto-latest-main mandate |
| `6da117146d` | 2026-06-03 | feat(§11.4.110/§11.4.111/§11.4.112): three new universal anchors derived from 2026-06-03 audio/video/rigor research |
| `1d9e5d6e5d` | 2026-06-03 | feat(§11.4.109): anti-forgetting enforcement anchor — UNCONFIRMED forensic-anchor marker |
| `34a97721a2` | 2026-06-03 | feat(§11.4.108): Four-layer fix-verification + runtime-signature-as-definition-of-done mandate |
| `a95a5bd6c6` | 2026-06-02 | §11.4.107 — Anti-bluff AV/test-validation techniques mandate (User-driven research, 2026-06-02) |
| `dd1f779ac6` | 2026-06-02 | merge: integrate version_tags workstream onto authoritative main (42ad8a3) — no work lost |
| `f2ae1cf2d9` | 2026-06-02 | cascade: chore(1.1.8-dev-rc1 cascade): commit + push all owned submodule source + parent pointers to all upstreams |
| `42ad8a380b` | 2026-05-31 | feat(workable-items): add update/reopen/block subcommands + export pipeline |
| `883ccc1da7` | 2026-05-31 | docs(§11.4.106): add Docs Chain mechanical doc/DB sync engine anchor + propagate to CLAUDE/AGENTS/QWEN |
| `c79588371d` | 2026-05-31 | feat(§11.4.105): natural-language intent recognition & clarification |
| `52529977ef` | 2026-05-31 | feat(§11.4.104): participant identity, attribution & notification-tagging |
| `ce82fa152d` | 2026-05-30 | feat(workable-items): implement add/close/report subcommands (§11.4.93) |
| `9b74f962ec` | 2026-05-30 | feat(workable-items): structure Fixed.md items — 3 ATMOSphere heading shapes (7→42, byte-identical) |
| `8254a779c0` | 2026-05-30 | fix(§11.4.80): codegraph_sync.sh sanitize_tail — ANSI/CR-strip + hard-cap log capture (bytes+lines) so a runaway spinner can't corrupt Status.md |
| `80d1a55243` | 2026-05-29 | chore(§11.4.103): html/pdf exports for 502193c + codegraph Status ledger |
| `502193c528` | 2026-05-29 | feat(§11.4.103): strengthen to ≥3 parallel streams + auto-backfill (operator mandate 2026-05-29) |
| `656b43a75c` | 2026-05-29 | feat(§11.4.102): Mandatory systematic-debugging activation + always-loaded skill-discovery + plugin-dependency availability |
| `8ec2b38161` | 2026-05-29 | docs(§11.4 covenant): QWEN.md — add the operator's leading anti-bluff clause (cross-file consistency) |
| `995bd2ffcf` | 2026-05-29 | feat(workable-items): backward-compatible parser for ATMOSphere tracker format (§11.4.93/95) |
| `008b63c57a` | 2026-05-29 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `1052d3f8f4` | 2026-05-29 | cascade: 1.1.7-dev doc-sync: regenerate Issues/Fixed summaries + HTML/PDF exports (§11.4.12/53/65) + bump lagged constitution pointer (post §11.4.35-demotion 4d1aaee + §11.4.101). Validated set §GO/§GI/§GS-2/§GP committed (c91cedfed37); tag DEFERRED per operator (manual-test first, preserve D3/D4 media). §GS-1-HW deferred (deep libmpv rebuild), §GR/§GL/§FU operator-gated. |
| `e460a5ddbd` | 2026-05-29 | feat(workable-items): functional md↔db sync + validate + byte-identical round-trip (§11.4.93/95 — HXC-013) |
| `6017af91ce` | 2026-05-29 | cascade: 1.1.7-dev validation batch: §GS-1 rkmpp on-device validated (HW-decoder engages but libmpv drm_prime↔VO interop blocked for 10-bit → SW fallback works; HW-decode deferred, rkmpp infra kept) + §GO/§GI/§GS-2 re-confirmed PASS on rkmpp build cd3d0caf + §GP-compliance (anti-bluff audit 100%, ab_send_action + EVIDENCE_PATTERN api-flow class) + §11.4.35 video-color DEMOTED constitution→project (native rule in CLAUDE/AGENTS/QWEN + ATMOSPHERE_CONSTITUTION) + lagged submodule pointers (constitution 4d1aaee, helixqa resolved). §GR/§GL operator-gated (evidence-backed: §GR 2 non-repros, §GL Netflix pinned). §GM pipeline complete (validate pending). |
| `4d1aaeeded` | 2026-05-28 | Demote §11.4.100 video-color fidelity to ATMOSphere project per §11.4.17/§11.4.35 — project-specific (RK3588/MPV/Arvus), not universal; tombstone retained |
| `24d7372bc7` | 2026-05-28 | §11.4.101 — Autonomous-decision-over-blocking mandate (User mandate, 2026-05-28) |
| `3244bf4871` | 2026-05-28 | Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution |
| `318703a492` | 2026-05-28 | cascade: 1.1.7-dev §GS-1: MPV rkmpp HW HEVC decode — FFmpeg --enable-rkmpp (CONFIG_HEVC_RKMPP_DECODER=yes, 19 rkmpp syms in libavcodec.so) + tracked configure-sentinel patch (device MPP ABI predates mpp_buffer_sync_begin_f, unused by rkmppdec.c) applied idempotently by ffmpeg.sh + MPVView.kt HWDECS=rkmpp,rkmpp-copy,v4l2m2m-copy,mediacodec + rebuilt MPV APK; §GT HelixQA compliance: install_upstreams on security+LLMsVerifier (4 remotes each), helix-deps.yaml refresh 2->8 + LLMsVerifier helix-deps created. §GS-1 on-device validation pending build+reflash D3 (no-reflash blocked by signature mismatch) |
| `3f4d690c32` | 2026-05-28 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `83917878e9` | 2026-05-28 | Auto-commit |
| `a805920997` | 2026-05-28 | Merge remote-tracking branch 'gitflic/main' |
| `1fe6edf4df` | 2026-05-28 | §11.4.100 — Video color + visual-quality fidelity mandate (User mandate, 2026-05-28) |
| `9e3bcc59f1` | 2026-05-28 | codegraph cadence auto-log — 2026-05-28 update 0.9.4 → 0.9.6 (per §11.4.80) |
| `c64094748c` | 2026-05-28 | feat(§11.4.99): Latest-Source Documentation Cross-Reference Mandate |
| `6828ff299f` | 2026-05-28 | feat(§11.4.98): Full-Automation Anti-Bluff Mandate — live tests MUST be re-runnable without manual intervention |
| `15cd4bccce` | 2026-05-27 | §11.4.97 Maximum-use-of-idle-time + progress-update cadence (User mandate, 2026-05-27) |
| `dc1ed4e3ca` | 2026-05-27 | §11.4.96 Safe-parallel-work-with-long-build catalogue + mandate (User mandate, 2026-05-27) |
| `bee0e2ac8d` | 2026-05-27 | §11.4.95 Workable-items SQLite DB TRACKED in git, NEVER gitignored (User mandate, 2026-05-27) |
| `3c9c4e9e6d` | 2026-05-27 | §11.4.94 Zero-idle priority-first parallel-by-default operating mode + §LA Phase 2 workable-items Go-binary scaffold (User mandates, 2026-05-27) |
| `acbcc6cbc6` | 2026-05-27 | §11.4.93 SQLite-backed single-source-of-truth for workable items (User mandate, 2026-05-27) |
| `03bf19688e` | 2026-05-27 | §11.4.92 Multi-pass change-evaluation discipline (User mandate, 2026-05-27) |
| `ea7e284603` | 2026-05-27 | §11.4.90 Obsolete status + §11.4.91 Summary-doc clarity mandate (User mandates 2026-05-27) |
| `98a6ff808b` | 2026-05-27 | §11.4.89 Background test execution mandate (User mandate, 2026-05-27) |
| `3a085b91dc` | 2026-05-26 | cascade: Phase 39.IO+ §11.4.88 — Background-push mandate + commit_all.sh patch + sweep §11.4.87 propagation 44/44 GREEN (21 submodule pointer bumps + parent §11.4.87 short-form + gate + mutation) + §KA Critical audio matrix scaffold + constitution c90ac6f §11.4.88 |
| `c90ac6f544` | 2026-05-26 | cascade: Phase 39.IO+ §11.4.88 — Background-push mandate (User mandate 2026-05-26) + commit_all.sh patch (flock release IMMEDIATELY after commit; push detached via nohup+disown; --sync-push escape for §11.4.41 force-push only) + constitution submodule e81f141 + sweep all queued work: §11.4.87 propagation 44/44 GREEN (21 submodule pointer bumps + parent CLAUDE+AGENTS short-form blocks + CM-COVENANT-114-87-PROPAGATION gate + paired mutation) + §KA Critical audio quality matrix scaffold (docs/research/audio/KA_audio_quality_matrix.md + test_audio_quality_matrix.sh) + .compressed/ archives delta from §JZ streaming-apps prebuilts |
| `e81f141248` | 2026-05-26 | §11.4.88 — Background-push mandate (User mandate 2026-05-26) |
| `f6751e9ee9` | 2026-05-26 | §11.4.87 — Endless-loop autonomous work + zero-idle agent dispatch + anti-bluff testing mandate (User mandate 2026-05-26) |
| `6fad066db7` | 2026-05-25 | §11.4.86 — Roster/corpus-backed Status-doc auto-sync mandate (User mandate 2026-05-25) |
| `3c2a547b35` | 2026-05-24 | §11.4.85 Stress + Chaos Test Mandate — universal anchor (User mandate 2026-05-24) |
| `e84c62d08f` | 2026-05-24 | Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution |
| `7157cf6d20` | 2026-05-24 | cascade: Phase 39.IM §IZ §IU follow-ups — circuit-breaker telemetry + sync_all_markdown_exports allowlist + HelixQA Challenge for llm_completion |
| `92429767b3` | 2026-05-22 | §11.4.83 + §11.4.84 — docs/qa/ end-user evidence mandate + working-tree quiescence rule (User mandate, 2026-05-22) |
| `012cfce428` | 2026-05-22 | §11.4.82 — Iteration-speedup discipline mandate (User mandate 2026-05-22) |
| `84c948d6ae` | 2026-05-22 | docs(codegraph): R2 — universalize Status.md (§107 → §11.4) + refresh HTML+PDF siblings |
| `625a3da62b` | 2026-05-22 | Auto-commit |
| `77040f0958` | 2026-05-21 | Auto-commit |
| `6e164f3acf` | 2026-05-21 | §11.4.81 — Cross-platform-parity mandate (User mandate, 2026-05-21) |
| `19ce1b1897` | 2026-05-21 | §11.4.79 + §11.4.80 — Own-org submodules in CodeGraph + regular-update automation |
| `7f738dfeb2` | 2026-05-21 | fix(const052): rename Upstreams/ -> upstreams/ (HXC-001 §11.4.29) |
| `26525b5312` | 2026-05-20 | Phase 39.GF §11.4.75 Layer 5 migration — remote CI → local-only enforcement. |
| `4b3dac91a9` | 2026-05-20 | README overhaul — recent-additions catalogue (§11.4.73–78 + QWEN + catalogue) |
| `d63fdfb75f` | 2026-05-20 | Submodules catalogue inventory — §11.4.74 follow-up |
| `208e2c8cdb` | 2026-05-20 | feat(§11.4.78): CodeGraph code-intelligence mandate |
| `245660525f` | 2026-05-20 | constitution: §11.4.77 Regeneration-mechanism-required mandate (User mandate 2026-05-20). |
| `36b74a2804` | 2026-05-20 | §11.4.76 — Containers-submodule mandate + QWEN.md creation |
| `0a70083bb1` | 2026-05-20 | constitution: §11.4.75 Mechanical Enforcement Without Exception — propagation to CLAUDE.md + AGENTS.md (User mandate 2026-05-20) |
| `34a82b3859` | 2026-05-20 | constitution: §11.4.73 main-spec versioning + §11.4.74 submodule-catalogue-first (User mandates 2026-05-20) |
| `9345bbdc72` | 2026-05-20 | §11.4.72 Audio top-priority mandate (User mandate 2026-05-20). |
| `d38da583bb` | 2026-05-20 | §11.4.71 Pre-Push Fetch + Investigate + Integrate Mandate (User mandate 2026-05-20). |
| `82ae3d11f5` | 2026-05-20 | §11.4.70 Subagent-driven execution is the default (User mandate 2026-05-20). |
| `3c538add62` | 2026-05-20 | Phase 39.FO §11.4.11 carve-out: 5 canonical tracker files clarification. |
| `a792fdd562` | 2026-05-20 | Constitution: add §11.4.68 positive sink-side evidence mandate (User mandate 2026-05-20) |
| `584b3eea32` | 2026-05-19 | Merge branch 'main' of gitflic.ru:helixdevelopment/helixconstitution |
| `33ffaa59cf` | 2026-05-19 | cascade: Phase 39.FK: §11.4.67 shell-script target-shell-parseability mandate (User mandate 2026-05-19). |
| `da9d9888cd` | 2026-05-19 | constitution: §11.4.66 ToC entry hygiene fix + Revision 2 |
| `73fe5ebd2c` | 2026-05-19 | constitution: §11.4.61 Markdown metadata table + structured-doc ToC (User mandate 2026-05-19) |
| `fa7c72387c` | 2026-05-19 | Constitution: add §11.4.66 blocker-resolution interactive-clarification mandate (User mandate 2026-05-19) |
| `e76c31b419` | 2026-05-19 | cascade: Phase 39.FJ.cascade: §11.4.65 universal Markdown export mandate — capture submodule-internal CLAUDE.md/AGENTS.md propagation in 17 submodule trees (constitution + 10 owned atmosphere + 6 HelixQA deps). |
| `17accd262d` | 2026-05-19 | constitution: §11.4.60 documentation always-sync composite covenant (User mandate 2026-05-19) |
| `4494acb323` | 2026-05-19 | Constitution: add §11.4.59 README always-sync mandate (User mandate 2026-05-19) |
| `77c5082f88` | 2026-05-19 | cascade: Phase 39.EX: §11.4.58 parallel-development methodology infrastructure (gates + tests + 40-file propagation) |
| `e06a0ee9b0` | 2026-05-19 | constitution: §11.4.54-57 canonical anchors (User mandate 2026-05-19) |
| `49db7e96ff` | 2026-05-18 | cascade: Phase 39.DL.2 — §U Screen-dimming + §AJ D3-touch-display-never-dims atomic Issues→Fixed migration with 3/3 deterministic-consistency captured-evidence on D3 + auto-incorporate §11.4.53 Fixed_Summary parity mandate (in-flight user-mandate work picked up from constitution-submodule + parent CLAUDE.md/AGENTS.md working tree). |
| `3f399bf5b1` | 2026-05-18 | cascade: Phase 39.DI — §11.4.52 Autonomous-Validation Mandate + §CN CLOSED via instrumentation APK |
| `5f5eddceb7` | 2026-05-18 | Merge remote-tracking branch 'github/main' |
| `09871a6bc5` | 2026-05-18 | gov(§11.4.41 collision): renumber our §11.4.41-§11.4.50 → §11.4.42-§11.4.51 |
| `2ccc3cc8fb` | 2026-05-18 | cascade: Phase 39.DG (auto-cascade) — submodule work rescue per User mandate 'no work can be lost, broken or corrupted'. CONSTITUTION submodule: §11.4.41 iteration-discipline + §11.4.42 TDD-fix-discipline + §11.4.43 document-revision-header + §11.4.44 integration-status-doc + §11.4.45 validate-recent-work-before-post-flash + §11.4.46 firebase-data-review + §11.4.47 ui-driven-video-testing + §11.4.48 dual-approach-testing + §11.4.49 deterministic-consistency + §11.4.50 live-adb-first-maximization (10 new mandate anchors added during today's session). PRESENTER submodule: §CG ArvusScreenshotReceiver.kt (new, broadcast hook for Arvus dashboard capture) + §CJ AppOverlaySuppressor.kt (new, suppresses PiP/mini-player overlays on primary when video plays secondary) + IVideoOutputStateCallback.aidl extension (onHideAppOverlayOnPrimary method) + AndroidManifest.xml registration + PresenterService.kt §CL same-package REPLACE pattern + PresenterPresentation.kt §CM blackScreenResetPending bypass fix + VideoOutputClient.kt connection fixes. All work authorized in prior turns by User mandate. Cascade per CLAUDE.md MANDATORY COMMIT & PUSH CONSTRAINTS: each submodule committed + pushed to its own remotes first, then parent pointer updated + pushed to all parent remotes. |
| `6b999bf7a8` | 2026-05-17 | feat(§11.4.41): pre-force-push merge-first mandate (User mandate 2026-05-17) |
| `9b52046bc2` | 2026-05-17 | feat(§11.4.40): full-suite retest before release tag mandate (User mandate 2026-05-17) |
| `ca7c7d7925` | 2026-05-17 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `a56d5c7606` | 2026-05-17 | gov(§11.4.10.A): add Pre-store credential leak audit clause |
| `8e26e63fe9` | 2026-05-17 | feat(§11.4.39): per-feature on-device end-user validation mandate |
| `b728e42808` | 2026-05-17 | feat(§11.4.38): installable-asset evidence mandate |
| `1b0b03a222` | 2026-05-15 | feat(11.4.37): add fetch-before-edit mandate |
| `464ada145e` | 2026-05-15 | Merge branch 'main' of github.com:HelixDevelopment/HelixConstitution |
| `e53918d8c4` | 2026-05-15 | Merge gitlab/main (obsolete 2c446c3) into 3c0f44d — drop obsolete §11.4.25-27 numbering |
| `a214f0c5dd` | 2026-05-15 | gov: codify §11.4.36 (mandatory install_upstreams on clone/add) |
| `3c0f44d78b` | 2026-05-15 | Constitution: add §11.4.33 + §11.4.34 + §11.4.35 (User mandates 2026-05-15) |
| `2c446c3740` | 2026-05-15 | Constitution: add §11.4.25, §11.4.26, §11.4.27 — three User mandates (2026-05-15) |
| `55ceb5ae2e` | 2026-05-15 | gov: codify §11.4.31 + §11.4.32 (submodule-dependency-manifest + post-constitution-pull validation) |
| `6f30ce754d` | 2026-05-15 | gov: codify §11.4.30 (.gitignore + no-versioned-build-artifacts) |
| `45d3678c1d` | 2026-05-15 | gov: install_upstreams.sh — support BOTH upstreams/ and Upstreams/ |
| `2e65b2dbe9` | 2026-05-15 | gov: codify §11.4.29 (lowercase-snake_case-naming) + Upstreams→upstreams transition |
| `7744530edf` | 2026-05-15 | gov: codify §11.4.28 (submodules-as-equal-codebase + decoupling + dependency-layout) |
| `6fa762e093` | 2026-05-15 | gov: codify §11.4.27 (no-fakes-beyond-unit-tests + 100%-test-type coverage) |
| `cdc7b17162` | 2026-05-15 | gov: codify §11.4.25 (full-automation coverage) + §11.4.26 (constitution update workflow) |
| `cb27ed8cc6` | 2026-05-14 | §11.4.24 — Build-resource stats tracking mandate (User mandate 2026-05-14) |
| `6f412f257b` | 2026-05-14 | Phase 39.AO — §11.4.23 Visual-cue & grouping mandate for Issues docs |
| `d25c8558da` | 2026-05-14 | covenant: §11.4.22 Document-sync commit discipline (User mandate 2026-05-14) |
| `5e8e59ea36` | 2026-05-14 | covenant: §11.4.21 Operator-blocked status + self-resolution exhaustion mandate (User mandate 2026-05-14) |
| `b253b518f3` | 2026-05-14 | covenant: §11.4.19 Fixed-document column-alignment AGENTS.md anchor (User mandate 2026-05-14) |
| `c739d7e612` | 2026-05-14 | covenant: §11.4.20 subagent-driven-by-default mandate (User mandate 2026-05-14) |
| `4d3a21091c` | 2026-05-14 | covenant: §11.4.17 universal-vs-project classification + §11.4.18 script documentation mandate (User mandate 2026-05-14) |
| `5cca25c21e` | 2026-05-14 | cascade: cascade: 1.1.5-dev Phase 39.AQ — §AJ D3 never-dimming display Phase 1 forensic capture + Constitution submodule porting in flight |
| `e31c840dbf` | 2026-05-14 | Upstreams added. |
| `54cc93b4de` | 2026-05-14 | Create README.md |
| `d31589a3bf` | 2026-05-14 | Initial commit |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helix_translate-2.3.0^{commit}
git log --oneline helix_translate-2.3.0
git diff --shortstat helix_translate-2.3.0^!
python3 scripts/release/release_changelog.py . helix_translate-2.3.0 --print | diff - docs/changelogs/helix_translate-2.3.0.md
```

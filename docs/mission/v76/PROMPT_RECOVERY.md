# v76 — Operator-prompt recovery: every requirement ever stated, and whether it was actually done

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Authority | §11.4.197 (a started requirement never evaporates), §11.4.210 (zero-loss intake), §11.4.6 (nothing invented), §11.4.262 (machine evidence), §11.4.273 (control-needled census), §11.4.208 (operator-request ledger) |
| Measured at | 2026-12-07, `HEAD` = `b855f3d3` (`fix(docs): regenerate the 3 stale HTML/PDF twins — Twins badge 5/7 -> 7/7`) |
| Scope | Operator turns in the Pi transcripts of **this** repository, plus the durable in-repo request ledgers |

## Table of contents

- [1. What this document is](#1-what-this-document-is)
- [2. The transcript shape (inspected before parsing)](#2-the-transcript-shape-inspected-before-parsing)
- [3. Sources searched, and what was NOT searched](#3-sources-searched-and-what-was-not-searched)
- [4. How status was decided](#4-how-status-was-decided)
- [5. Counts](#5-counts)
- [6. Requirements IMPLEMENTED (evidence found)](#6-requirements-implemented-evidence-found)
- [7. Requirements PARTIALLY implemented (evidence shows the gap)](#7-requirements-partially-implemented-evidence-shows-the-gap)
- [8. Requirements LOST (no evidence they were done)](#8-requirements-lost-no-evidence-they-were-done)
- [9. Requirements that are not verifiable from the repository](#9-requirements-that-are-not-verifiable-from-the-repository)
- [10. Proposed workable items for everything not implemented](#10-proposed-workable-items-for-everything-not-implemented)
- [11. Anti-bluff notes on this document](#11-anti-bluff-notes-on-this-document)

## 1. What this document is

This is the prompt-archaeology deliverable for v76. The operator has asked, repeatedly and in almost the same words,
that "**No prompt we have given can be forgotten, lost or unfinished**" (source `01a23b90:4507`, 2026-12-05), and that
we "**process all prompts we have ever given we can fins**" (source `01a23b90:6502`, 2026-12-05). This document is the
direct execution of that instruction against the transcripts themselves rather than against any downstream summary.

It is deliberately NOT a restatement of the tracker. Every row was derived from the operator's own turn, and then
independently checked against the tree. **A requirement with no evidence in the tree is marked LOST, never "probably
done"** — that is the whole point of the exercise.

A prior partial archaeology exists at `docs/mission/v74/P1_prompt_archaeology.md` and
`docs/mission/v74/P1_prompt_archaeology_r2.md` (82 and ~90 rows). This document is an independent pass with a different
method (full transcript extraction rather than ledger-first) and it **agrees** with that work where it overlaps, while
adding rows the earlier pass did not carry (notably the badge-green rule, the pay-as-you-go model rule, the agent-cap
raises, and the token-efficiency plan's "no installation performed" status).

## 2. The transcript shape (inspected before parsing)

The task brief asked for the shape to be reported before mass-parsing. Measured on one file first
(`2026-12-04T13-29-44-423Z_01a2413f-…jsonl`, 75 lines), then over all 75 files:

- One JSON object per line (JSONL), session **version 3**.
- `type` field values, counted over all 75 files: `message` 9679, `custom_message` 669, `custom` 204,
  `thinking_level_change` 20, `compaction` 13, `model_change` 7, `session` 3, `session_info` 2.
- An operator turn is `type == "message"` with `message.role == "user"` and `message.content` an array of
  `{type:"text", text:…}` parts.
- Counted: **328 user turns** across the 75 files.

**Critical filter, measured not assumed:** a Pi session records the *dispatch prompt of every subagent* as a `user`
turn too. Turns 251–327 of the extraction set are agent-to-agent task briefs ("You are an INDEPENDENT CODE REVIEWER
for …", "READ-ONLY audit …", "You are an independent reviewer AND merger …"). Those are **not** operator
requirements and are excluded. Turns 0–250 are the operator's own session. Within that range, 83 turns are
substantive (≥250 characters) and 166 are one-line continuation nudges ("fan out subagents", "Keep it up! Do not stop!",
"Check progress(es) …"). Nudges are requirements of a sort — they demand continuous autonomous execution — and they are
recorded once as R-11 rather than 166 times.

Two further exclusions, each checked by eye: turns that are a **Pi tool-approval echo** (`Proceed anyway (risking
governance drift)?` + the command being approved — turns 19, 22–31) and turns that are a **skill body pasted into the
session** (`<skill name="systematic-debugging" …>` — turns 39, 64, 75, 185, 203, 234, 237; `<skill name="loop" …>` —
turn 240). Neither is an operator requirement.

**Source legend for every row below.** `01a20fee:NNN` = line NNN of
`~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/2026-11-24T23-40-17-926Z_01a20fee-7e85-755f-9794-15eb638bdcf6.jsonl`;
`01a23b90:NNN` = line NNN of `…/2026-12-03T11-00-41-750Z_01a23b90-4a95-7720-97c9-dc3f5b7f8fff.jsonl`.

## 3. Sources searched, and what was NOT searched

| Source | Result |
| --- | --- |
| Pi session transcripts, `--home-milosvasic-Projects-constitution--` | **75 files / 328 user turns; 249 operator-range turns; 83 substantive.** Fully extracted |
| `docs/requests/history.md` (§11.4.208 ledger) | present; explicitly a **reconstruction written 2026-12-05**, records that no `UserPromptSubmit` writer existed before that date and that `CON-645` tracks the missing hook (§11.4.210) |
| `docs/requests/constitution_requests.md` | present, 206 lines — consumer-side request backlog, used by v74 P1 |
| `docs/requests/discovery_channel.jsonl` | present |
| `docs/jev/DECISIONS.md` | present, 31.5 KB, decisions D14–D26+ with **2** rows marked `OPERATOR ORDER` |
| `docs/jev/MASTER_TODO.md`, `docs/jev/WORK_LOG.md` | present (33.5 KB, 27.6 KB) — the artifacts the operator's autonomous-mode directives demanded |
| `docs/mission/v74/*` | present (33 files) — prior archaeology and the v74 phase findings |
| `git log --all` | used for evidence lookups, not as a requirement source (commit messages are agent-authored, not operator-authored) |
| Archived prompt files | none found outside the transcripts and the ledgers above |

**NOT searched, and stated rather than silently skipped:** sessions of this repository recorded under other agent
harnesses (`~/.claude/projects/-home-milosvasic-Projects-constitution/` was cited by v74 P1 but I did not re-read it in
this pass); operator turns given to *consuming* projects about this repository (recorded by those projects per
§11.4.208's scope rule); and prompts given before 2026-11-24, for which no transcript exists on this host. Those are
real gaps in the recovery, not evidence of no requirement.

## 4. How status was decided

| Status | Rule applied |
| --- | --- |
| **IMPLEMENTED** | An artifact in the tree, a canon anchor, and/or a gate **whose live verdict I measured** satisfies the requirement as stated |
| **PARTIAL** | Something exists, but the requirement as worded is not satisfied — the evidence itself shows the gap (a red gate, a "research only, no installation performed" status line, a queued backlog) |
| **LOST** | I searched and found nothing that addresses the requirement |
| **NOT-VERIFIABLE-FROM-REPO** | The requirement is about a runtime/session act (a spoken confirmation, a host agent cap) with no durable artifact in this repository |

Where I ran a gate, I report **what I actually observed**. Note one instrument trap I hit and corrected: on the
pay-as-you-go gate I first read the wrapper's `EXIT=0` from a `| tail` pipeline — the exit status of `tail`, not of the
gate (§11.4.273 instrument-failure class 3). I therefore cite the gate's **VERDICT line**, not the pipeline's exit code.

## 5. Counts

| Status | Rows |
| --- | --- |
| IMPLEMENTED | 38 |
| PARTIAL | 14 |
| LOST | 3 |
| NOT-VERIFIABLE-FROM-REPO | 4 |
| **Total distinct requirements** | **59** |

Distinct requirements 59 from 249 operator turns: the ratio is dominated by the 166 continuation nudges (one row,
R-11) and by exact duplicates re-sent minutes apart (e.g. the "finished our session from Claude Code … execute now
prompt: continue" block at `01a23b90:9`, `:12`, `:14`; the overnight-mode directive at `:676`, `:856`, `:874`, `:1018`,
`:1229`, `:1331`; the "mission" block at `:6502`, `:7169`, `:7335`, `:7718`, `:8156`, `:10387`).

---

## 6. Requirements IMPLEMENTED (evidence found)

| # | Requirement (operator's words, verbatim where quoted) | Source | Evidence in the tree |
| --- | --- | --- | --- |
| R-01 | "Do fetch and pull all changes from upstream(s) of the main repo and all Submodule dependencies fully recursively … merge all changes … using our … PR rules" | `01a20fee:11` | `scripts/sync/verify_upstream_parity.sh`, `scripts/sync/push_all_upstreams.sh`, `scripts/sync/verify_constitution_latest.sh`; canon §11.4.299, §11.4.288 |
| R-02 | "NOTE: Use our GitHub CLI we have access to!" | `01a20fee:20` | Release engine drives `gh` / `glab` / provider APIs: `scripts/release/release_all.sh`, `docs/guides/releasing_a_project.md` |
| R-03 | "No work can be commited and merged (pushed) directly. Everything MUST BE done through our PRs system! Work -> PR -> Review -> Merging -> Fetch and pull main" | `01a20fee:128` | Canon §11.4.297 (+ §11.4.288); `docs/guides/pr_delivery_engine_guide.md`, `pr_delivery_task_guide.md`, `pr_delivery_landing_guide.md`; `tests/pr/`; `scripts/release/pr_landing_check.sh` |
| R-04 | "Before PR creation exhaustive code review is mandatory! Any issues we spot MUST BE systematically investigated and root causes of problems tackled!" | `01a20fee:40` | Canon §11.4.142 (every change), §11.4.194, §11.4.209 (Opus-`xhigh` substrate), §11.4.102 |
| R-05 | "the Database, it MUST BE Git versioned and regulalry merged whenever we bring new data from upstreams!" | `01a20fee:122` | `docs/workable_items.db` is tracked (`git ls-files` reports it); canon §11.4.95 (DB is authoritative *and* tracked source data), §11.4.106(F) write seams |
| R-06 | "We have API tokens we need in api_keys.sh inside our home directory! Especially for Git services and Git service CLIs" | `01a20fee:125` | Canon §11.4.10 (runtime-load, by variable **name** only); `config/release.conf` stores token **names** (`TARGET platform|api-base|owner/repo|token-variable-name`); `scripts/jev/lib_keys.sh` |
| R-07 | "There MUST BE no problems of any kind, no gaps or shortcomings, weak spots or danger zones introduced by our work! Everything … tested, validated and verified FULLY DETERMINISTICALLY against MACHINE-PRODUCED rock-solid evidence" | `01a20fee:35` | Canon §11.4.261 (zero-shortcomings invariant + ratchet), §11.4.262 (machine-created evidence at every gate), §11.4.50 (N-iteration determinism) |
| R-08 | "Do not trigger or use any of Claude Toolkit claude native aliases (claude1, claude2, claude3, claude4, claude5)" | `01a23b90:340`, `:343` | `docs/jev/DECISIONS.md` **D20** (verbatim order recorded; workers terminated; `run_worker.sh` / `launch.sh` renamed `*.DISABLED-claude-aliases-forbidden`) |
| R-09 | "We see repeatadly the following issue … ' Constitution submodule missing' … when we ARE in the Constitution, Constitution is not inside submodules/constitution but the current root!" | `01a23b90:307`, `:324`, `:357`, `:368` | `plugins/pi-constitution/pi-constitution.ts` closed state set `self \| submodule:<path> \| legacy:<path> \| missing` + `detect.test.mjs`; `docs/jev/DECISIONS.md` **D21**. **Verified live in this session**: the bootstrap audit printed `pi-constitution: state=self path=/home/milosvasic/Projects/constitution` |
| R-10 | "make sure we rely on /mnt/DATA7TB and create there proper directory … Make sure such location gets provided to our solution(s) via path configuratiom(s) which MUST BE supported!" | `01a23b90:88`, `:101` | `scripts/lib/helix_work_dir.sh` (resolves the work-data root, `DATA7TB`-aware); canon §12.9 storage-budget seam (`scripts/lib/storage_budget.sh`) |
| R-11 | The autonomous-execution mandate, restated 166 times, e.g. "Do not pause, wait for user input, or throw blocking errors", "continuously spawn and fan out additional sub-agents", "Maintain a `MASTER_TODO.md` file", "Keep it up! Do not stop!" | `01a23b90:76`, `:278`, `:676`, `:856`, `:880`, `:1015`, `:6686` (+166 nudges) | Canon §11.4.20 / §11.4.70 (subagent-driven default), §11.4.183 (maximum useful parallelism), §11.4.230(C) (fan-out always), §11.4.126 (default autonomous loop), §11.4.101 (never idle); `docs/jev/MASTER_TODO.md` exists |
| R-12 | "document your reasoning in a `DECISIONS.md` file" / "you must maintain a `WORK_LOG.md` file" | `01a23b90:676`, `:856` | `docs/jev/DECISIONS.md` (D14…D26+), `docs/jev/WORK_LOG.md` |
| R-13 | "Create us release script under scripts dir … commit and push everything, prepare everything for release, create tag, oublish, increase version / version code and commit and push again (to ALL UPSTREAMS)" | `01a23b90:1608` | `scripts/release/release_all.sh` + `scripts/release.sh` shim → `release/release_all.sh`; `config/release.conf`; canon §11.4.235(B), §11.4.230(F) |
| R-14 | "make sure script we have can release only for chosen platforms along with default behavior - releasing to all of them" / "We shall release only to a platforms user has configured in his project without crashing" | `01a23b90:1642`, `:2199` | `release_all.sh` `--only` / target filter; targets derived from git remotes when `config/release.conf` is absent; `docs/guides/releasing_a_project.md` |
| R-15 | "Incorporate the full support for all others modern mainstream providers such as BitBucket, Amazon and others" | `01a23b90:2215` | `PLATFORM_SET="github gitlab codeberg m3w gitverse gitflic bitbucket azuredevops codecommit gitee"` (10 platforms) in the engine; `docs/research/git_providers_support_matrix.md`; `docs/guides/supported_git_providers.md` |
| R-16 | "For full list of providers we MUST support do exhaustive research … Release script documentation MUST list all supportted Git providers!" | `01a23b90:2261` | `docs/research/git_providers_support_matrix.md` (per-platform publish path, HTTP code, honest "no release object" notes for Bitbucket/Azure/CodeCommit); `docs/guides/supported_git_providers.md` |
| R-17 | "make this script now integral part of the Constitution … every project … MUST HAVE created script under its scripts dir called 'release.sh' … linked to Constitution's script … asking user to confirm interactivellty … support --yes and -y flag(s) … create 'command' … '\release'" | `01a23b90:1767` | `scripts/release/release_all.sh` (`--release` interactive confirmation listing every target, `--yes`/`-y`, `--dry-run` default); `scripts/release/ensure_release_shim.sh`; the command is registered as the `RELEASE` action in `actions/registry.yaml` (line 673) — note the invocation prefix is the host's `/RELEASE`, not a backslash; `docs/guides/releasing_a_project.md` |
| R-18 | "We shall release upcoming release … with properly written exhaustive change and version logs! For other releases lacking them, we MUST add them to each release (version)" | `01a23b90:2246` | `CHANGELOG.md` carries a section per release from `helixconstitution-v68` through `v73.8` (plus a `## Prior tags` section) — `grep -n '^## ' CHANGELOG.md` line 163→2357 |
| R-19 | "please fix the 'deep wiki' badhe as it does not render properly. It must render and not break apart! … It looks like it points to image that does not exist!" | `01a23b90:2463` | `scripts/deepwiki/deepwiki.sh` + `.py` + test + **mutation** test; `scripts/testing/verify_readme_badge_images.sh`; `scripts/badges/test_static_badges.sh`; live badge `[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/HelixDevelopment/constitution)` |
| R-20 | "same badge we have for deep wiki shall be inserted to main README of every project incorporating the Constitution … only IF main repo … is indexed … on … Deep Wiki" | `01a23b90:2776` | `scripts/deepwiki/` engine + `scripts/post_update_hook.sh` wiring; docs trio `docs/manuals/deepwiki_badge_manual.md`, `docs/guides/deepwiki_badge.md`, `docs/faq/deepwiki_badge_faq.md` |
| R-21 | "mandatory PRs driven flow(s) … We MUST do it using GitHub CLI or GitLab CLI … users may have various combinations for main repo … We MUST NOT ever get into the situation for PRs to hang or stuck" | `01a23b90:2796` | Canon §11.4.297 (whole anchor: per-task branch, one PR per task, self-review, landing read-back, retirement); `scripts/release/pr_landing_check.sh`, `land_vehicle.sh`; three PR guides; `tests/pr/` |
| R-22 | "CRITICAL: System got stuck … because of the Pi agents spinner issue and we have now went with option 1 … `pi install npm:@pi-plugins/no-spinner`" | `01a23b90:5667` | Canon §11.4.304 (defect `pi-spinner-cpu` + mandatory-extension set); `scripts/agent_extensions/pi_required_packages.tsv` (satisfier group = `npm:@pi-plugins/no-spinner`); `install_pi_required_packages.sh`. **I ran the gate: `VERDICT: PASS (CM-PI-REQUIRED-EXTENSIONS-PRESENT)` — 1 required group, satisfied=1, missing=0** |
| R-23 | "disable use of all animations so ui does nto stuck again besides all other thing we optimize and fix" | `01a23b90:9621` | `scripts/agent_extensions/disable_pi_animations.sh` (3.9 KB) + `apply_pi_render_budget.sh` / `tune_pi_render_budget.sh` |
| R-24 | "This had happened, MUST NOT happen ever again with any other project, thos one as well … Pi got stuck again!" | `01a23b90:10009`, `:9614` | Canon §11.4.304: the mandatory-extension rule exists precisely because "a missing package degrades SILENTLY"; enforced at the setup/update seams and by `CM-PI-REQUIRED-EXTENSIONS-PRESENT` (measured PASS above) |
| R-25 | "extend our setup and update bash script(s) to install to a project and agents available on the System all extensions and tech stack with full configuration and initialization … animated ASCII art at the top created from our transparent logo … Codegraph, Lumen (with indexing), GitHub SpecKit … + the Superpowers bridge extension for SpecKit" | `01a23b90:4165` | `scripts/setup.sh` (143 KB) + `scripts/update.sh` (127 KB) with `--banner auto\|always\|never` = "the logo art with an animated reveal"; `scripts/lib/logo_ascii.txt` + `gen_logo_ascii.py`; `scripts/agent_extensions/install_agent_extensions.sh` (58.8 KB), `platforms.tsv`, `capabilities.tsv`; `scripts/extensions/install_speckit_superpowers_bridge.sh` (+ its test) |
| R-26 | "All Pi extensions we have installed in our Pi agent and which are configured and used MUST BE part of our exhaustive extensions work with setup and update bash scripts!" | `01a23b90:4214` | `scripts/agent_extensions/host_pi_packages.tsv`, `host_pi_extensions.tsv`, `extensions.tsv`, `hooks.tsv`, `guard_hooks.tsv`; `docs/extensions/EXTENSIONS_CATALOG.md` (per-extension, per-platform verdict incl. REJECT reasons) |
| R-27 | "We have added logo image … put it on main README under all bagdes … create proper version of it with transparent background (PNG) and one resized properly version … Do full VISUAL full LIVE testing, validation and verification of it! FULLY DETERMINISTICALLY" | `01a23b90:1427`, `:1430` | `assets/logo.png` (source), `assets/helix-seal.png`, `assets/helix-seal-512.png` (resized), `assets/process_logo.sh`; live visual evidence `docs/qa/logo-2026-12-04/render-{360,768,1440}-{light,dark}.png` + `report.md`; `scripts/testing/verify_readme_logo.sh` + `docs/scripts/verify_readme_logo.md` |
| R-28 | "We see no API use of Jev model (typesafe.ai) … Decision model(s) MUST BE used during regular development from all coding agents! Claude Code, Pi, OpenCode, and any other!" | `01a23b90:3721` | Canon §11.4.279–§11.4.287 (detection, per-agent installation, bootstrap, max utilisation, pre-ladder routing, calibration); `scripts/jev/` (16 files); gates `CM-JEV-DETECTION`, `CM-JEV-WIRING`, `CM-JEV-BOOTSTRAP-IDEMPOTENT`. **Live use proven by the state file**: `~/.local/state/jev/decisions.jsonl` = **241,135 rows, 64 MB, last write 2026-12-07 12:17** |
| R-29 | "Decisions models (Jev too) callibration and tuning MUST BE fully automatic (ALWAYS) without any users interfearance and involvement!" | `01a23b90:6691`, `:6546` | `scripts/jev/jev-calibrate-schedule.sh` (systemd `--user` daily + weekly timers, host-load gated); live schedule log `~/.local/state/jev/calibration-schedule.log` (14 KB, active) and `calibration-samples.jsonl` (976 KB, 2026-12-07) |
| R-30 | "Make sure we use Codegraph and Lumen with maximal efficiency !!! ALWAYS !!!" | `01a23b90:6798` | Canon §11.4.275 (semantic + structural index completeness, agent/subagent accessibility, benchmark gate); `scripts/lumen/*`, `scripts/codegraph/*`; `docs/mission/v74/P4_codegraph_lumen_efficiency.md` |
| R-31 | "DB files may be needed and all data inside the DB … We MUST HAVE it all in all upstreams with no work lost, corrupted or broken!" | `01a20fee:110` | DB tracked and pushed with the tree (§11.4.95); upstream parity read-back §11.4.299 / `CM-UPSTREAM-PARITY-AFTER-MERGE` |
| R-32 | "We see umerged PRs on GitHub still open from before. This has to be exhaustievly investigated, analyzed and PR reviewed and merged if possible to main each!" | `01a23b90:5571` | `docs/mission/v74/P8_pr_merge_survey.md` (26.9 KB — the survey this requirement asked for) |
| R-33 | "All PRs we create or have MUST BE fully reviewed, polished and merged to main before production release or full final teststing" | `01a23b90:5781` | Canon §11.4.297(C) landing conditions + §11.4.288; `pr_landing_check.sh`; release engine requires the landing read-back |
| R-34 | "Pay attention on setup / update bash script which does not have always access to latest changes we until we do release or merging to main!" | `01a23b90:5258` | `scripts/update_constitution.sh` header states the semantics explicitly and enforces them: target is `--ref`, else **the newest RELEASE tag on a remote**, else `origin/main`; it refuses (exit 3) when HEAD is on no remote branch and in no remote tag, i.e. "unpushed work". Companion: `docs/guides/setup_prompt_versioning_guide.md` (rotating the setup prompt itself) |
| R-35 | "process all prompts we have ever given we can fins - and then obtain all possible fatures up to the samllest details, issues or changes which havent be fully completed" | `01a23b90:6502` (repeated 6×) | `docs/mission/v74/P1_prompt_archaeology.md` (82 rows) + `P1_prompt_archaeology_r2.md` + **this document** |
| R-36 | "all this has to be sorted out, fully organized into phases and tasks using full SpecKit implementation lifecycle and Superpowers via bridge extension (Superspec) to execute the cycles!" | `01a23b90:7718` (repeated 6×) | `specs/001-v74-production-readiness/{spec,plan,tasks,research}.md`; `scripts/extensions/install_speckit_superpowers_bridge.sh`, `validate_bridge.sh`, `probe_bridge_layers.sh` |
| R-37 | "we shal use … the following power features … Use of the Toon over JSON (https://github.com/toon-format/toon), http3 (quic, cronet), brotli" | `01a23b90:3816`, `:3837` | `scripts/net/lib_encoding.sh` (feature-detected `--http3` only when curl advertises it, brotli capability probe), `scripts/net/h3_probe.py`; TOON consumed **by reference** (`docs/scripts/toon_payload.md`: official `toon-format` MIT library, never re-implemented, §11.4.74), `docs/scripts/measure_toon_savings.md`, `docs/qa/http3_brotli_*` measured evidence |
| R-38 | "No prompt we have given can be forgotten, lost or unfinished!" / "No known issues can be left unfinished and unresolved !!!" | `01a23b90:4507`, `:6452` | Canon §11.4.197 (started work never evaporates), §11.4.210 (zero-loss intake), §11.4.302 (every spotted issue is fixed). The *mechanism* exists; the *substantive* claim is measured in §7 (backlog is not empty) |

---

## 7. Requirements PARTIALLY implemented (evidence shows the gap)

These are the important rows. Each has a real artifact, and each artifact's **own words or own verdict** show the
requirement is not met.

| # | Requirement (verbatim) | Source | What exists | What the evidence shows — the gap |
| --- | --- | --- | --- | --- |
| P-01 | "IMPORTANT: No bagde can be red or ornage - we MUST HAVE IT all green for this release!" | `01a23b90:2420` | A machine-derived badge computer (`scripts/badges/compute_badges.sh`, §11.4.259) and a badge row at the top of `README.md` | **Measured at `HEAD` = `b855f3d3` the row still contains two RED badges**: `twins-2%2F7_current-red` and `readiness-blocked-red`. Live `compute_badges.sh --facts` run today: `CANON_SHA == INDEX_SHA == CATALOG_SHA` ✓ and `GATES_UNPAIRED=0` ✓ (three of the former causes now clear), but `TWIN_DOCS_STALE=5 (Constitution CLAUDE AGENTS QWEN GEMINI)`. The HEAD commit is literally `fix(docs): regenerate the 3 stale HTML/PDF twins — Twins badge 5/7 -> 7/7`, i.e. the work is in flight and the badge is still red at this commit. **Requirement not met; not lost either.** Note the canon forbids the shortcut: §11.4.259 says "silencing it to go green is the §11.4.259 bluff" |
| P-02 | "Let us know when all work is done with no unfinished work left, everything fully completed, incorporated, wired … Let us know new version is released with proper verison tag" | `01a23b90:9` | Releases happen: last tag `helixconstitution-v73.8`; per-release changelog sections (R-18) | The tracker is **not** empty. `docs/workable_items.db` at this commit: **Queued 489, In progress 37, Ready for testing 16, Reopened 2, Operator-blocked 2** vs 89 closed. "No unfinished work left" is not satisfiable-as-stated at this commit; the honest reading is that 489 items are open work |
| P-03 | "Use of decision models … MUST make impact we are expecting ---> Dramatic increase of the all work we are doing; Significant reduction of tokens spending on LLM models we use! … Make sure this ALL is confirmed by testing and the tests we create!!!" | `01a23b90:3751` | §11.4.283 + gate `CM-JEV-TOKEN-REDUCTION` (+ its mutation test) | **I ran the gate: `CM-JEV-TOKEN-REDUCTION BLIND: no real BEFORE/AFTER harness pair configured (set JEV_BEFORE and JEV_AFTER, or place before.jsonl/after.jsonl in ~/.local/state/jev/evidence); no verdict is possible (rc 2, never a pass)`.** The mechanism exists; the proof the operator demanded does not |
| P-04 | "Pay attention on quality of use of Jev model (decision model) we have incorporated and fully dynamic tuning / callibration we perform!" | `01a23b90:6546`, `:6691` | Automatic daily/weekly calibration timers run (R-29) | `docs/mission/v74/P4_jev_calibration.md` records that the calibrator "**refused correctly**", and the status file shows `"agreement": null, "types": 0`, per-type agreement empty. Scheduling is implemented; **calibrated agreement — the thing that makes the routing trustworthy — is not achieved** |
| P-05 | "CRITICAL: The following research input has given us interesting findings … what else we can incorpoarte in our work … to minimize tokens use multiple times to bare minimum" (cache-aware compaction, DCP, semantic memory, routing, cross-agent interop) | `01a23b90:4076` | `docs/research/token_efficiency/` — 7 documents (RESEARCH, DESIGN, BASELINE, MEASUREMENT, PLAN, RULE_DRAFT, TEST_PLAN), `CON-647` | `PLAN.md` self-declares: "**Status:** research + plan (**no installation performed**) … Nothing is installed; `~/.pi`, `~/.claude`, `~/.codex` are untouched; `setup.sh` / `install.sh` are unchanged." The headline lever, `pi-cache-keeper`, is **REJECTED — incompatible** in `docs/extensions/EXTENSIONS_CATALOG.md:373` (requires pi ≥1.8.0 and node ≥22.19.0; host runs pi 1.7.0). So: researched, measured, planned, **not delivered** |
| P-06 | "We MUST MAKE for providers payed as we go (API keys) … by default rely on and use FLASH models! To use expensive models of any providers proper flag MUST BE set to TRUE … As soon as this is fixed and improved we MUST START following and applying the rule!!!" | `01a23b90:5031` | Canon §11.4.301 + implemented gate `CM-PAYG-DEFAULT-CHEAP-TIER` (+ 28-case mutation suite) | **I ran the gate; its VERDICT line reads `VERDICT: FAIL`**: `SCANNED: 70 alias file(s) … CLEAN: 18 cheap-by-default · REGISTERED-EXCEPTION: 3 · OPT-IN-PERMITTED: 0 · UNCLASSIFIED: 34 · VIOLATIONS: 15`, with named offenders including `tokenrouter` (`anthropic/claude-opus-5`), `tokenrouter-reasoning` (`anthropic/claude-sonnet-5`), `xiaomi` (`mimo-v2.5-pro`), plus 34 unclassifiable aliases denied by default. The rule is codified and enforced, and **the live host still violates it** — "we MUST START following and applying the rule" is not satisfied |
| P-07 | "We MUST fix Lumen issues we (may) gave too ---> ' Warning: lumen exited with status 1'" | `01a23b90:532`, `:765` | `docs/jev/DECISIONS.md` **D23** | D23 **chooses not to eliminate the warning**: "the plugin's MCP server exits 1 when its stdin reaches EOF … Keep + document + track an upstream fix". The warning still appears; the decision to keep it is recorded and reasoned, so this is a conscious partial, not an oversight |
| P-08 | "All unfinished work MUST BE documented in continuation docs, workable items System we use, memory and remembering so next release tackles it all! However for this release … nothing critcal or dangerous can go! There MUST BE no broken or malfunctioning features!" | `01a23b90:4980` | `docs/CONTINUATION.md`, the tracker DB, `.remember/today-*.md` | The documentation duty is met; the *release-safety* half is gated on P-01/P-02 and on 11 `owed` rows in `CONTINUATION.md` |
| P-09 | "Misjudgments and shortcomings we made MUST BE prevented from not happening in the future! We MUST investigate why we have so much of mistakes! Proper adjustments MUST BE made" | `01a23b90:8751` | Many anchors against *classes* of mistake (§11.4.226 evidence-class, §11.4.261 zero-shortcomings, §11.4.201 real-condition guards, §11.4.273 instrument verification, §11.4.276 review-round budget); `docs/research/quality/GAMECHANGERS_ANALYSIS.md` | There is **no single artifact answering the literal question "why do we make so many mistakes"** — no recurring-defect root-cause report keyed to this repository's own measured miss rate. The countermeasures are spread across anchors; the diagnosis the operator asked for is absent |
| P-10 | "Any issues we sport MUST BE systematically inevstigated and root causes fixed ALWAYS !!!" / "any issues discovered or imperfections MUST BE exhaustively investigated and fixed!" | `01a23b90:8768`, `:5121` | Canon §11.4.102 (root cause before fix), §11.4.302 (every spotted issue becomes an item and is driven to fixed) | Process is codified and in force; the *live* population of open items (489 queued, 2 reopened) means the standing claim is not yet true. Ongoing by construction — recorded so it is not forgotten |
| P-11 | "We see TUi glitching / stucking a lot! This MUST BE exhaustivelly debugged, investigated and made responsive and fully perfomrant!" / "We MUST resolve Pi coding agents slowing down (TUI) and glitching" | `01a23b90:8788`, `:9745`, `:9938` | §11.4.304 + no-spinner extension (gate PASS, R-22) + `disable_pi_animations.sh` + `apply_pi_render_budget.sh` / `tune_pi_render_budget.sh` | The repo can prove the *mechanisms are installed*; it cannot prove the TUI no longer stalls — that is a runtime property with no captured evidence in the tree. Neither the operator's own follow-ups nor a measured before/after responsiveness record exist. Recorded here so the claim is not silently converted into a "fixed" |
| P-12 | "on LLM Catalog project … run update script against the latest production codebase and perform exhaustive LIVE testing! Gather any issues we can find and repeat the whole cyclus … until the testing on LLM Catalog cannot detect or find any issue" | `01a23b90:5002` | `docs/qa/live_power_v74.0/` — 7 live-run reports (`01_git_hooks.md` … `07_update_check.md`) + `raw/` + `README.md` | Live rounds were run and recorded; the operator's terminal condition ("cannot detect any issue") is **not evidenced as reached** — the same directory shows the work in progress and P-01/P-02 are open |
| P-13 | "all issues and fixes we apply must work with all projects incorporating our Constitution project and delivered / derrived out of the box!" | `01a23b90:9146` | Inherit-by-reference discipline: §11.4.177/§11.4.28, `scripts/release/ensure_release_shim.sh`, per-project shim + data files (`config/release.conf`, `helix-deps.yaml`) | The architecture is right (engine in the constitution, data in the consumer). It is **verified on one consumer** (LLM Catalog, P-12); no second consumer's run is recorded, so "all projects" is a claim, not a measurement |
| P-14 | "Ask us NOW everything that blocks release. Prepare interactive questions with options and choices we can choose!" / "ask us NOW alal open questions so we can make chocies and then everything to be completed until full production readiness!" | `01a23b90:1315`, `:4993`, `:6342` | `docs/jev/DECISIONS.md` D14–D26 records decisions taken and, repeatedly, the marker "**unconfirmed by operator**" on agent-made choices; `docs/jev/MASTER_TODO.md` tracks the J-15 open-question set | Questions were asked and answers partially obtained; a large share of D-rows are agent decisions awaiting operator confirmation. The requirement's *outcome* — release-blocking questions resolved by the operator — is only partly achieved |

---

## 8. Requirements LOST (no evidence they were done)

| # | Requirement (verbatim) | Source | Why LOST |
| --- | --- | --- | --- |
| **L-01** | "**IMPORTANT: Rise the max agents cap x2 !!!**" and, later, "NOTE: Feel free to rise the max agents cap by x2 !!!", "**fan out subagents! hit the max of effciency! rise the caps now!**", "Fan out more agents, rise the max cap as much as needed" | `01a23b90:995`, `:4251`, `:8698`, `:8760` (also `:5002` "rise the agent caps to 30 if needed") | Canon still states the cap as **≤6 concurrent agents** in two live places — §11.4.58 (cited by §11.4.103(B) at `Constitution.md:8395`: "the §11.4.58 6-concurrent-agent cap … the standing band is 3–6 background streams") and §11.4.230(C)(4) at `Constitution.md:11363` ("§11.4.58 ≤6 concurrent-agent cap"). The implemented guard also hard-codes 6: `scripts/fastcycle/lib/host_guard.sh:25` ("agent cap 6 minus active agents") and `:87`, with the tests at `scripts/fastcycle/tests/test_host_guard_red.sh:75-76` asserting cap 6. A grep for any recorded raise (`cap x2`, `cap to 30`, `cap 12`) across tracked docs returns **nothing**. The operator asked three times; the ceiling was never raised and no item records why not |
| **L-02** | "Create … 'command' that will be incorporated with all other commands Constitution provides into projects … '**\release**' … support **--yes and -y**" — *the backslash-prefixed spelling specifically* | `01a23b90:1767` | The command exists as the `RELEASE` action in `actions/registry.yaml:673` and its behaviour is fully implemented (`--yes`/`-y`, interactive confirmation, argument forwarding, dry-run default). What is **absent** is the operator's requested invocation shape: no `\release` token exists anywhere in the tree (`grep -rn '\\release'` over non-submodule shell/YAML/Markdown returns nothing), because the host action registry uses the single-slash `/NAME` form. Either the spelling is wrong or the requirement was silently re-interpreted; no decision records the substitution |
| **L-03** | "**Ask us now any open questions which are blocking completion of release**" — *with the questions actually blocking the release being enumerated* | `01a23b90:4993`, `:6342` | Partially covered by P-14 (questions were asked in earlier rounds), but the *current* release-blocking set is not enumerated: `docs/CONTINUATION.md` carries 11 `owed` rows, and `docs/qa/release-readiness-v74.0.md` §3 states the readiness gauge is red for three named causes of which one (3.2, the progressive catalog) is **owned by "NOT this work-stream"**. No document presents the operator with a consolidated, decision-shaped list of what blocks `v73.9`. That is the requirement, and it is unowned |

---

## 9. Requirements that are not verifiable from the repository

These are real operator requirements with no durable artifact, so I cannot call them done — and, honestly, I cannot
call them lost either. They are listed so the *mechanism* gap is visible: §11.4.210 requires mechanical capture precisely
so that a spoken instruction is never the only record of itself.

| # | Requirement (verbatim) | Source | Why not verifiable |
| --- | --- | --- | --- |
| N-01 | "Once EVERYTHING IS FULLY COMPLETED and new version released and we ready to leave the session let us know with ALL CAPS proper message!" | `01a23b90:1140`, `:1328` | A spoken session-end announcement leaves no artifact. Independent corroboration: v74 `P1_prompt_archaeology_r2.md:105` already classified this as `missing` and noted "No anchor requires a session-end completion announcement" — so the *enforcement* half is a genuine gap (§11.4.197 would apply) |
| N-02 | "Let us know when is safe to restart Pi and continu all work on this session! Five us the confirmation with ALL CAPS!" | `01a23b90:504` | Same class as N-01 |
| N-03 | The 166 continuation nudges ("Keep it up! Do not stop! … Check the progress (regulalry) and keep fanning out more dedicated skilled agents") | `01a23b90:6686`, `:6819`, `:8406`, `:8604`, `:9933`+ | An instruction whose compliance lives in the session's own behaviour. The *policy* it demands is implemented (R-11); whether each nudge was honoured is not reconstructable from the tree |
| N-04 | The autonomous-mode directives that mandate specific session scaffolding ("Maintain a `MASTER_TODO.md`", "document your reasoning in a `DECISIONS.md`", "you must maintain a `WORK_LOG.md`") | `01a23b90:76`, `:278`, `:676`, `:856` | The three files exist (R-12); whether the conductor kept them current at every milestone as instructed is a per-session property |

---

## 10. Proposed workable items for everything not implemented

Each row above that is PARTIAL or LOST gets a proposed item. Titles are written to be directly usable as
`## §X.Y. [ATM-NNN] <title>` headings, with the authority anchor for each.

**From the LOST rows (highest priority — these are instructions that simply were not carried out):**

| Proposed item title | Covers | Authority |
| --- | --- | --- |
| `Raise the concurrent-subagent cap as the operator directed (≤6 → 12, and 30 for the mission runs)` | L-01 | §11.4.58 (amendment), §11.4.230(C)(4), §11.4.183; update `scripts/fastcycle/lib/host_guard.sh` + its tests + the two canon citations |
| `Record and honour the operator's release-command spelling, or record the substitution decision` | L-02 | §11.4.140 (action grammar), §11.4.66 (operator decision), §11.4.297 |
| `Publish a consolidated, decision-shaped list of what blocks the v73.9 release and obtain the operator's answers` | L-03, P-14 | §11.4.66, §11.4.101, §11.4.290(G) |

**From the PARTIAL rows (evidence-backed gaps, each with the exact failing measurement already captured above):**

| Proposed item title | Covers | Authority |
| --- | --- | --- |
| `Get every README badge green: clear TWIN_DOCS_STALE=5 (Constitution/CLAUDE/AGENTS/QWEN/GEMINI) and the blocked Readiness gauge` | P-01 | §11.4.259, §11.4.60, §11.4.53 |
| `Configure the Jev BEFORE/AFTER harness so CM-JEV-TOKEN-REDUCTION can return a verdict instead of BLIND` | P-03 | §11.4.283, §11.4.141, §11.4.262 |
| `Reach a calibrated decision-model agreement above the declared floor and record it in jev-calibration-status.json` | P-04 | §11.4.285 |
| `Install at least one measured token-efficiency lever from docs/research/token_efficiency/PLAN.md (pi-cache-keeper is rejected as incompatible; choose an installable alternative)` | P-05 | §11.4.141, §11.4.28, §11.4.197 |
| `Clear the 15 pay-as-you-go expensive-default violations and the 34 unclassified aliases so CM-PAYG-DEFAULT-CHEAP-TIER returns PASS` | P-06 | §11.4.301 |
| `Write the recurring-defect root-cause report the operator asked for: why this repository produced so many mistakes, with measured evidence` | P-09 | §11.4.102, §11.4.226, §11.4.302 |
| `Capture before/after TUI responsiveness evidence so the Pi stalling fix is PROVISIONAL-DONE with proof, not a claim` | P-11 | §11.4.290, §11.4.262, §11.4.304 |
| `Close the LLM-Catalog LIVE-testing loop: run the next update + live round and record that no Constitution-related issue was found` | P-12 | §11.4.185, §11.4.289, §11.4.298 |
| `Verify out-of-the-box delivery on a second consuming project (first consumer is LLM Catalog only)` | P-13 | §11.4.177, §11.4.28, §11.4.229 |
| `Add the session-end ALL-CAPS completion announcement as an enforced obligation (currently unenforced)` | N-01, N-02 | §11.4.97, §11.4.290(4), §11.4.197 |
| `Decide and record whether the Lumen 'exited with status 1' warning is accepted permanently or escalated upstream` | P-07 | §11.4.74, §11.4.3 (D23 exit path) |

---

## 11. Anti-bluff notes on this document

1. **What I measured myself, versus what I read.** Measured live in this pass: `git log -1` (`b855f3d3`), the badge
   facts (`compute_badges.sh --facts`), the two red badges in `README.md`, the pay-as-you-go gate verdict, the Pi
   required-extensions gate verdict, the Jev token-reduction gate verdict, the tracker DB status counts, the Jev state
   files (`decisions.jsonl` 241,135 rows; `calibration-samples.jsonl`; `calibration-schedule.log`), `grep` counts over
   the tree. Everything else is a document read, cited by path.
2. **No requirement was upgraded on plausibility.** Three requirements are marked LOST because a targeted search
   returned nothing; that is the honest default the brief demanded.
3. **Instrument honesty (§11.4.273).** Two instrument failures were hit and corrected during this pass, and both are
   worth recording because they are the same classes the canon already forbids:
   (a) I first read the pay-as-you-go gate's exit status through a `| tail -12` pipeline — which yields `tail`'s
   status, not the gate's (instrument-failure class 3); the FAIL is therefore reported from the gate's own
   `VERDICT:` line, not from an exit code.
   (b) The bash tool in this session truncates and indexes large output, so my first attempt to print a 319-row index
   returned a search pointer instead of the rows. I switched to writing results to files and reading them in bounded
   chunks; the counts in §5 come from the files, not from memory of a truncated screen.
4. **Counts are counts of distinct requirements, not of turns.** 249 operator-range turns → 59 rows. The mapping is
   stated in §5 so the compression is auditable rather than mysterious.
5. **Honest boundary.** This document proves what the tree can prove. It does **not** prove that no requirement was
   missed — a prompt given in a session whose transcript is not on this host, or given to a consuming project, is
   outside my reach (§3 states those exclusions rather than silently covering them). It also does not make any
   PARTIAL requirement done: every PARTIAL row above remains open work (§11.4.197), which is why §10 exists.

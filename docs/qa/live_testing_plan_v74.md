# Live testing plan — v74 Constitution against four consumers

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T23:07:51Z |
| Status | plan plus measurements of revision 8 (offline, throwaway clones); every other rule is UNCONFIRMED |

Status: PLAN WITH MEASUREMENTS. Revision 8 ran the plan's scenarios, the hook, `setup.sh`, `update.sh` and the release engine OFFLINE in throwaway clones (section 6.3 and appendix A) and records what they actually did. Anything not in section 6.3 was derived by reading code and is UNCONFIRMED: it is excluded from every gate until a measured row replaces it (section 1, method rule). No consumer other than synthetic consumers built from this repository was touched; no result about LLM Catalog, Helix Terminator or Naked But is claimed (§11.4.6). Tracked under the placeholder id CON-PENDING-LIVE-TEST-PLAN (commit trailer; it matches the placeholder form `<KEY>-PENDING-[A-Za-z0-9._-]*` that `scripts/release/land_vehicle.sh` accepts, line 507, and is replaced by a real id when the id allocator lands, §11.4.302(B); items this plan files are written `CON-PENDING<word>`, the single-hyphen form the workable-items engine accepts, `scripts/workable-items/README.md`).
by reading, without running any consumer's suite or script. Tracked under the placeholder id CON-PENDING-LIVE-TEST-PLAN (commit trailer; it matches the placeholder form `<KEY>-PENDING-[A-Za-z0-9._-]*` that `scripts/release/land_vehicle.sh` accepts, line 507, and is replaced by a real id when the id allocator lands, §11.4.302(B); items this plan files are written `CON-PENDING<word>`, the single-hyphen form the workable-items engine accepts, `scripts/workable-items/README.md`).
Revision 3 applied the operator answers of 2026-12-18 (repo paths, bounded live budget, PR mode and repo
creation after inventory, poppler as setup-only, no-bwrap exit 77, production plans cross-reference).
Revision 4 applies the independent review of revision 3 (NO-GO: personal data, host-safety instructions,
evidence masking, visibility read-back) and records the operator decisions of the same day (see section 9).
Revision 5 applied review round 2 of revision 4. Revision 6 applies review round 3 of revision 5 (NO-GO, class
recurred): a STRUCTURAL replacement (§11.4.276(E)(2)). Every network action of the plan is now ONE table in
section 6.1, derived again from the tools' own code, and sections 3, 4, 8, 10, 11, 12 and 13 refer to its row ids
and windows only; no section states a network rule of its own.
Revision 7 applies review round 4 of revision 6 (NO-GO, R6-1 to R6-5; last round of the budget): the table is now
derived MECHANICALLY (commands and control needles in appendix A, section 16), the hook-fired actions (Jev decision
layer, agent CLI wiring, upstream sync, DeepWiki, rules sweep, indexing) and the release engine are rows, one run
mask (section 6.2) removes every ambient key and agent CLI, and the tag gate is restated in the release engine's own
form (ancestor plus generated paths only; section 8), with all consumer-side changes after the tag.
Revision 8 applies review round 5 of revision 7 (NO-GO, R7-1 to R7-5, N-1, O-1; the same class a fourth time: a rule or oracle restated from READING code that the engine, the hooks or the tools cannot satisfy). It is a STRUCTURAL replacement of the method (§11.4.276(E)): every normative rule or oracle now carries a MEASURED row in section 6.3 (command, exit status, output excerpt, sha256, control needle, produced offline in a throwaway clone under a network-denied sandbox with a fake HOME) or is marked UNCONFIRMED and excluded from every gate; where the engine has its own check the plan DELEGATES to it (section 8.1) instead of restating its rule. Measured results contradict revision 7 in several places (S-FRESH exits 1, not 0; the tag candidate's only post-evidence paths are the three CHANGELOG files; the release engine refuses to start while the `-pre-N` tags exist; the hook's syntax step fails on the Python guard; the mask misses release tokens); they are listed in the revision log.

Sibling documents: [v74 manual QA catalogue](v74_manual_qa_catalogue.md) (the operator's §11.4.185 pass,
run on this repository) and [live power validation](live_power_v74.0/README.md) (an earlier run against
the LLM Catalog). This plan is the consumer-side counterpart: it says what to run in each consumer, in
what order and what counts as done.

## Table of contents

1. [Scope, rules and what is read-only](#1-scope-rules-and-what-is-read-only)
2. [Consumer inventory (measured by reading)](#2-consumer-inventory-measured-by-reading)
3. [Scenarios to run in every consumer](#3-scenarios-to-run-in-every-consumer)
4. [Per-consumer plan](#4-per-consumer-plan)
   - [4.1 Consumer 1 — this parent project](#41-consumer-1--this-parent-project)
   - [4.2 Consumer 2 — LLM Catalog](#42-consumer-2--llm-catalog-mntdata1tbprojectsllm_catalog)
   - [4.3 Consumer 3 — Helix Terminator](#43-consumer-3--helix-terminator-mntdata7tbprojectshelix_terminator)
   - [4.4 Consumer 4 — Naked But](#44-consumer-4--naked-but-mntdata1tbprojectsnaked_but)
   - [4.5 External macOS host mistborn.local](#45-external-macos-host-mistbornlocal-optional-operator-attended)
5. [Live suites, evidence and determinism](#5-live-suites-evidence-and-determinism)
6. [Hermetic limits and host safety](#6-hermetic-limits-and-host-safety)
   - [6.1 Network action table (single source)](#61-network-action-table-single-source)
   - [6.2 Run mask (environment every scenario command runs under)](#62-run-mask-environment-every-scenario-command-runs-under)
   - [6.3 Measured-oracle table (revision 8)](#63-measured-oracle-table-revision-8)
7. [PR path to main per repository](#7-pr-path-to-main-per-repository)
8. [Pre-flight checklist before the v74 tag](#8-pre-flight-checklist-before-the-v74-tag)
9. [Blockers, owners, open gaps](#9-blockers-owners-open-gaps)
10. [Sequencing and Phase 7 exit criteria](#10-sequencing-and-phase-7-exit-criteria)
11. [Firebase release plan (after the v74 tag)](#11-firebase-release-plan-after-the-v74-tag)
12. [Live budget for tonight's real-provider legs](#12-live-budget-for-tonights-real-provider-legs)
13. [Repository inventory and creation rules](#13-repository-inventory-and-creation-rules)
14. [Cross-reference to the production plans](#14-cross-reference-to-the-production-plans)
15. [Revision log](#15-revision-log)
16. [Appendix A — mechanical derivation of the network table](#16-appendix-a--mechanical-derivation-of-the-network-table)

## 1. Scope, rules and what is read-only

- Governing rules: §11.4.27 / §11.4.169 (test-type breadth, real artifact), §11.4.289 (no stubs, mocks or
  fixture servers as evidence; a missing real dependency is an honest SKIP), §11.4.262 (machine-created
  evidence), §11.4.50 (N of at least 3 identical results), §11.4.108 (clean-target runtime signature),
  §11.4.185 (manual QA is the final human gate), §11.4.297 / §11.4.299 (PR delivery, parity on every
  upstream), §11.4.288 (all work lands on `main`), §11.4.113 (never force-push), §11.4.10 (no secret is
  ever written; reference by variable name only), §12 (host safety).
- Method rule (revision 8, binding on every later revision). A rule, expected result or oracle is NORMATIVE only if it has a row in section 6.3 that was produced by running the tool offline in a throwaway clone (command, exit status, output excerpt, sha256, control needle). A statement derived by reading code is written UNCONFIRMED and may not appear in a gate, a checklist box or a Phase 7 exit criterion. Where the engine, a hook or a gate has its own check, the plan names that check and requires it to pass on the candidate; it does not restate the check's rule. A measured result that disagrees with an older line of this plan replaces it, and the change is logged in section 15.
- This plan was produced read-only against all consumers. Execution of the plan is a later, separately
  authorised step; each consumer's own rules (its CLAUDE.md, its delivery mode) apply there.
- The local account name is written `<USER>` (the mask token of the project mask rule, section 5). No credential value appears anywhere in this plan.

## 2. Consumer inventory (measured by reading)

Measured 2026-12-18 with read-only git and `ls`. UNCONFIRMED: whether a timed-out `git status` refreshed any index during this measurement (no re-measurement is recorded); no content is affected, and later runs set `GIT_OPTIONAL_LOCKS=0`. `git status` on the two large consumers exceeded a 30
second budget and was NOT obtained; their dirty state is UNKNOWN until measured with a longer budget
(the first execution step, section 4).

| # | Consumer | Location | Git repository | HEAD (read) | Constitution pin (read) | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | This parent project | `/home/<USER>/Projects/constitution` | yes, upstream `HelixDevelopment/constitution` | `289c137b` on `main` (tree clean at session start) | it IS the constitution; tag candidate `helixconstitution-v74`, latest tag `helixconstitution-v74-pre-2` (commit `69c3ac75`) | `scripts/setup.sh`, `scripts/update.sh`, `scripts/post_update_hook.sh`, `scripts/install.sh` exist |
| 2 | LLM Catalog (operator-confirmed 2026-12-18) | `/mnt/DATA1TB/projects/llm_catalog` (data dir `/mnt/DATA7TB/llm_catalog`, read-only checked) | yes, remote `<owner>/llm_catalog` (read; the account is written `<owner>` and its name is never recorded here; LLM Catalog declares 8 remotes across 6 hosts, only the primary is named, the full set is read at execution time) | `51b57b2` (2026-12-06) | gitlink `d24ed403e6d4` at `submodules/constitution` | Found by reading the earlier record `live_power_v74.0/README.md`, then confirmed to exist. See below for what was NOT found. |
| 3 | Helix Terminator (operator-confirmed 2026-12-18) | `/mnt/DATA7TB/projects/helix_terminator` | yes, remote `HelixDevelopment/terminator` | `19fe5a7` (2026-11-13) | gitlink `25cd3fd1` at `constitution` (legacy layout, not `submodules/constitution`) | 10 submodules; tracked `helix-deps.yaml`; `scripts/setup-dev.sh`, `scripts/install_git_hooks.sh`, `scripts/testing/`, `tests/`, `test/`; `upstreams/` present |
| 4 | Naked But (operator-confirmed; needs a wiring item) | `/mnt/DATA1TB/projects/naked_but` | yes, remote `<owner>/naked_but`, branch `main` | `b889c86` (2026-12-02) | gitlink `2c0b3ad1` at `submodules/constitution` | Visible top level holds only `submodules/` (2 submodules). No `helix-deps.yaml`, no `scripts/`, no Firebase config found. Working-tree status not measured. |
| 5 | mistborn.local (external macOS host) | network host | n/a | n/a | n/a | Operator-attended. SSH key referenced by variable name only; this plan uses, stores and writes no password. |

LLM Catalog identity, settled by the operator on 2026-12-18: the repository is
`/mnt/DATA1TB/projects/llm_catalog`; `/mnt/DATA7TB/llm_catalog` is its data directory (assets, backups,
data, gocache, logs, tmp), checked read-only and never written by this plan. Repositories seen earlier
and NOT part of this plan: `/mnt/DATA7TB/projects/catalogizer` and `/mnt/DATA7TB/projects/llms_verifier`.
(Former open question G2 is closed by this answer.)

## 3. Scenarios to run in every consumer

Run each scenario in a throwaway clone under `HELIX_WORK_DIR` (section 6; never inside a scratch area and never inside any consumer checkout), every command under the run mask of section 6.2 (fake `HOME`, no ambient key, no agent or indexer CLI on `PATH`), never in the consumer's live
checkout. Every network action any scenario performs is a row of the table in section 6.1 and runs only in a window and under an authorisation that row names; a scenario step that needs a network action with no row is not run. Scenarios run in two windows: W0, against the CANDIDATE commit before the tag, and W1, against the released tag (section 6.1). Every scenario writes a machine verdict file (§11.4.115(F) shape) and is repeated N of at
least 3 times (§11.4.50).

| ID | Scenario | What is asserted |
| --- | --- | --- |
| S-FRESH | Fresh clone of the consumer (NA-01), submodule init, one level (NA-02), then the installer in its LEGACY mode, `bash <constitution>/scripts/setup.sh --project-root <clone> --sync-upstreams=off`, then `--check-only`. The flags `--non-interactive` and `--no-index` exist only in the BOOTSTRAP mode (`--bootstrap`, M-05); the legacy parser rejects them (M-04). Neither mode started an indexer in the measured runs (M-02, M-05) | MEASURED today (M-02, M-03): the legacy run exits 1 and prints `setup is INCOMPLETE`, because the hook gates `CM-HELIX-DEPS-MANIFEST-PRESENT`, `CM-REPRO-FIRST-ANCHOR-WIRED`, `CM-STATE-FIELDS-ANCHOR-WIRED`, `CM-AGENT-EXTENSION-SURFACE-COMPLETE` and `CM-FULL-SUITE-MANIFEST-COMPLETE` fail (owner rows G15 to G20, all must land before the tag); `--check-only` exits 0; three of three runs print the same failing-gate block; the tree is unchanged after each run (a byte-stable no-op). The expected result "exit 0" is NOT claimed until G15 to G20 are closed and the same command is re-measured; the bootstrap mode exits 5 offline (M-05) |
| S-PIN | Existing pin, `bash <constitution>/scripts/update.sh --root <constitution path>`: first `--dry-run`, then the live run. In W1 the move to the released TAG is `update_constitution.sh --ref <tag>` (target rule in section 6.1); the `update.sh` run is a separate record against the tip of `main` | MEASURED (M-06, M-07): the dry run exits 0, prints `WOULD-UPDATE .`, and head, status hash and tree hash are identical before and after; the live run with a local mirror for the parent only moves the parent to the tip and prints `UPDATED` but exits 1, because every own-org nested submodule needs its own mirror (14 `FAILED ... could not initialise submodule`, M-07) and the hook then fails on the gates of S-FRESH; a snapshot file is written under the fake HOME. A PASS needs a mirror (or network) for every nested own-org submodule AND the hook gates closed; until then the oracle is the measured exit status and lines of M-07, not 0 |
| S-REUPDATE | Run the update a second time | MEASURED (M-08): head, status hash and tree hash identical before and after; `up-to-date=1 updated=0`; the exit status is still 1 for the reasons of S-PIN (nested submodules, hook gates), so "exit 0" is not claimed. No stash is created |
| S-DIRTY | Untracked file that the update would overwrite, in the constitution checkout, with a pin older than the file's commit and a mirror for the parent. The file used is `docs/qa/doclinks_followups_2026_12_09.md` (added between pin `50f48459` and the tip `7fe8f3c5`). An operation in progress (rebase or merge) is NOT measured (UNCONFIRMED, not a gate) | MEASURED (M-09): `CONFLICT . (untracked files would be overwritten by the update: docs/qa/doclinks_followups_2026_12_09.md; nothing changed)`, `RESULT: CONFLICT`, exit 3; head, status hash and tree hash unchanged; the user's file content read back byte-identical. A run whose remote is unreachable is S-OFFLINE, never S-DIRTY |
| S-OFFLINE | Remote unreachable (a remote URL that does not exist; the network is also denied by the sandbox of M-00) | MEASURED (M-10): `FAILED . (could not update, local state unchanged: origin: fatal: '/nonexistent/remote.git' does not appear to be a git repository ...)`, `RESULT: FAILED`, exit 1; head, status hash and tree hash unchanged. A blackholed route (the `--timeout` path) is NOT measured (UNCONFIRMED) |
| S-NOPOPPLER | `pdftotext`, `pdftoppm`, `pdfinfo` hidden from `PATH` (a directory of symlinks to every `/usr/bin` entry except those three) | MEASURED (M-11): the one consumer found, `scripts/gates/cm_exported_doc_visually_validated.sh`, prints 14 lines `UNVERIFIED - pdftotext absent, so the PDF arm could not run; pass --no-pdf to declare PDFs out of scope` and `FAIL`, gate exit 1; the same gate with poppler present PASSes (14 pairs, exit 0). Whether that FAIL is the intended behaviour for a host without poppler is the operator's open question G12(c); until restated the scenario records the measured result and its verdict stays UNCONFIRMED against the expectation. The earlier statement "setup and install work without it" is NOT measured (UNCONFIRMED) |
| S-NOBWRAP | `bwrap` hidden from `PATH` | MEASURED (M-12) for the one test that needs it, `scripts/testing/test_d20_jail.py`: it prints `BLIND: bwrap not found` and exits 2, NOT 77. The operator decision (exit 77, `topology_unsupported`) is therefore not what that test does; whether the right fix is in the test or in the decision is owed (G21). The oracle "exit 77" is UNCONFIRMED and excluded from every gate. A control run with `bwrap` present could not be completed inside the measuring sandbox (the nested sandbox sees a read-only home: 49 failures, identity control failed with `Read-only file system`), so the positive control is UNCONFIRMED |
| S-AGENTLESS | The run mask of section 6.2 (fake `HOME`; no agent CLI on `PATH`) | MEASURED (M-02, M-13): with the mask the hook prints `AGENT_EXTENSIONS=off - cross-agent extension wiring skipped` for step 4g and, in a run whose range has no agent-wiring change, `No action/plugin/skill changes - nothing to re-wire` for 4b; the fake HOME afterwards holds only `.cache/helix_sync_upstreams`, `.local/state/constitution-update` and the `.gitconfig` the harness wrote. The real `~/.claude*`, `~/.pi`, `~/.kimi`, `~/.config/opencode` were read-only to the run (the sandbox binds `/` read-only). The oracle "per-agent wiring reports unsupported or SKIP" was NOT exercised (no run reached an agent-wiring change with an agent CLI present) and is UNCONFIRMED |
| S-NOCOMMIT | After every scenario | `git status --porcelain` of the SOURCE checkout is byte-identical to its pre-run baseline |

## 4. Per-consumer plan

### 4.1 Consumer 1 — this parent project

- Read first: `docs/CONTINUATION.md` (resume plan, rev 22 or later), `docs/qa/release-readiness-v74.0.md`,
  `docs/qa/v74_manual_qa_catalogue.md`.
- Install, update, re-update: S-FRESH, S-PIN, S-REUPDATE, S-DIRTY, S-OFFLINE, S-NOPOPPLER, S-NOBWRAP,
  S-AGENTLESS, all from a throwaway clone of `main` at the candidate commit (never the live checkout).
- Live suites: `scripts/full_suite/run_full_suite_guarded.sh` driven by `config/full_suite_manifest.tsv`
  (the §11.4.40 full-suite retest, run in the background, §11.4.89); the gate sweep under
  `scripts/gates/` (each gate with its paired `_mutation_test.sh`); `tests/` areas `install`, `hooks_range`,
  `helixqa`, `challenges`, `gates`. The manifest (`config/full_suite_manifest.tsv`, columns path, kind, class, tier, runner,
  covered_by, note) has NO network or model column, so none is assumed: consumer runs are offline by default and
  use only the rows of the network action table (section 6.1); model legs are row NA-15 and budgeted (section 12).
  `tests/jev_live/run_matrix.sh` is class `excluded` there (a manual live driver needing provider keys, run
  by hand per `tests/jev_live/MATRIX.md`); it runs only as a section 12 budgeted leg, never as a suite area.
- Manual: the operator runs `docs/qa/v74_manual_qa_catalogue.md` and returns its result form (§11.4.185).
- Tag gate for this repository: section 8.1; its release evidence: section 8.2.
- Delivery: PR mode (section 7).

### 4.2 Consumer 2 — LLM Catalog (`/mnt/DATA1TB/projects/llm_catalog`)

- Read at the start of execution (not done in this planning pass): `git status` with a 5 minute budget,
  `.gitmodules`, `helix-deps.yaml`, its `CLAUDE.md`, its delivery mode (§11.4.297 `pr` or `direct`), its
  install or update entry points and its test commands.
- Known from the earlier record (`live_power_v74.0/README.md`): Go and Python, own build, constitution at
  `submodules/constitution` (pin `d24ed403e6d4` now; the earlier run used `52248269f22d`), 616 tracked
  workable items (the constitution's own tracker database validated from inside the consumer, not LLM Catalog's
  items). Three defects from that run must be re-checked as FIXED, not assumed: (1) tracker validation
  anchoring evidence paths to the CWD instead of the DB root (173 false violations), (2) the doc
  reachability gate failing with exit 3 in a consumer, and (3) no PreToolUse destructive-path guard
  (§11.4.287) registered in the consumer. Their current status must be read from the tracker before the run,
  and defect (3) is re-checked live (the guard answers a class-P probe with exit 2) BEFORE any destructive
  scenario runs in that consumer.
- Scenarios: S-FRESH through S-AGENTLESS, plus the Phase 7 loop (section 10). The consumer's own live
  suites run against its real binary and real services; the network and image-pull actions they perform are rows NA-07 and NA-08 of section 6.1 (a service reached only over the network with no row is a SKIP, never a stub). Its data directory is runtime data; use a COPY or a
  scratch data directory, never the live one, §9.2).
- Delivery mode: PR (§11.4.297), operator decision 2026-12-18; the reviewer list is read from its configuration.
- Data directory `/mnt/DATA7TB/llm_catalog` is read-only for this plan. A backup of anything mutated is
  taken first (§9.2).

### 4.3 Consumer 3 — Helix Terminator (`/mnt/DATA7TB/projects/helix_terminator`)

- Read: `.gitmodules` (10 submodules), `helix-deps.yaml` (tracked, rewritten from a scaffold stub),
  `CLAUDE.md`/`AGENTS.md`, `Makefile`, `scripts/setup-dev.sh`, `scripts/install_git_hooks.sh`,
  `scripts/testing/`, `tests/`, `test/`, `specs/`.
- The constitution is at the legacy path `constitution/` (not `submodules/constitution/`); the update and
  setup scripts must be invoked with that root (the scripts' own path note covers this layout).
- Pin `25cd3fd1` is older than the v74 candidate; the update to v74 is itself the main scenario
  (S-PIN from `25cd3fd1` to the tag). Disabled workflows (renamed `.disabled-local-only`) match
  §11.4.156 and need no CI.
- Live suites: whatever `Makefile` and `scripts/testing/` declare; services, clients and infrastructure
  require real containers (rootless, via the containers submodule, §11.4.76 / §11.4.161; image pulls are row NA-08). A service that
  cannot start on this host is a recorded SKIP with the blocker, never a mock.
- Delivery mode: PR (§11.4.297), operator decision 2026-12-18.
- The "full installation and update of the Constitution submodule" the operator asked for = S-FRESH plus
  S-PIN plus S-REUPDATE here, with evidence per section 5.

### 4.4 Consumer 4 — Naked But (`/mnt/DATA1TB/projects/naked_but`)

- Measured by reading: git repository on `main`, HEAD `b889c86` (2026-12-02), remote `<owner>/naked_but`,
  two submodules, constitution gitlink `2c0b3ad1` at `submodules/constitution`. The top level shows only
  `submodules/`: no `helix-deps.yaml` (§11.4.31 requires one in every own-org repository), no `scripts/`,
  no `firebase.json` or `.firebaserc`. Whether hidden files (`CLAUDE.md`, `.gitignore`) exist, whether
  the tree is dirty and what the project builds are UNKNOWN until the execution step reads them.
- Because it has no visible build, tests or install scripts, its first work is wiring (a tracked item):
  `helix-deps.yaml` scaffold and validation, `setup.sh` run, declared test commands. Live suites cannot be
  planned further until the project's real artifact is identified; that is a recorded gap, not a guess.
- Scenarios: S-FRESH through S-AGENTLESS apply to the constitution install; the project's own live suites
  are defined after the wiring item.
- Delivery mode: PR (§11.4.297), operator decision 2026-12-18. The wiring item is filed as a tracked item
  (§11.4.202) before anything else here (a tracked item only; the wiring itself is a consumer change and happens after the tag, window W1, section 8.2); it is the first task for this consumer.
- It blocks the Phase 7 exit until done or excluded by a recorded operator decision; it is NOT a precondition of the tag.

### 4.5 External macOS host mistborn.local (optional, operator-attended)

- Purpose: prove the installers on macOS (BSD userland: no GNU `readlink -m`, `timeout`, `stat -c`).
- Access by SSH key only (row NA-13 of section 6.1); the key path is read from `MISTBORN_SSH_KEY` and the user from
  `MISTBORN_SSH_USER` (variable names only); neither value is ever written to a file, log or evidence
  record. This plan uses, stores and writes no password: no password file, no prompt capture, no `sshpass`. The operator decision record of 2026-12-18 says access details for this host were given in chat and not stored; that credential therefore exists outside this plan (chat and session logs; persistence UNCONFIRMED), see the rotation question in section 9. The operator
  starts the session and attends it; an agent does not hold the key.
- Scenarios: S-FRESH, S-PIN, S-NOPOPPLER (poppler absent on a stock macOS) in a throwaway directory at a non-scratch, non-checkout work location on the
  host with its own declared byte budget and free-space floor, set as that host's `HELIX_WORK_DIR` (section 6; no scratch clone, §12.9(3)); no change outside it; the host is not rebooted or suspended (§12). Host unreachable = recorded
  `topology_unsupported` or `hardware_not_present` SKIP, never a pass.

## 5. Live suites, evidence and determinism

- Real artifact only (§11.4.289). Doubles are legal only in unit tests and in tests of a gate's own logic.
  A live-labelled record carries (§11.4.289(D)): artifact fingerprint read from the target, endpoint identity actually
  reached, producing command, timestamp, for a provider the response ids (request id, model id as reported,
  usage), and for a loopback, container or socket endpoint the identity of what answered (pid plus executable
  sha256, or image digest). A record missing any of these is UNIT-CLASS and cannot satisfy a release seam.
- Per scenario and per suite, evidence files: command line, exit status captured on its own line
  (§11.4.273(g)), stdout/stderr, `git status --porcelain` before and after, tree hash before and after,
  sha256 of every evidence file, and a machine verdict JSON. Evidence goes to a per-consumer directory under
  `docs/qa/live_v74/<consumer>/` of the consumer's own repository (path DATA, §11.4.35); committing it there is a pull request (row NA-09, window W1), so W0 evidence stays in the raw evidence root outside every checkout, with its sha256 recorded.
- Masking before commit (§11.4.10, §11.4.303): evidence committed to a public consumer repository is first
  passed through the project mask rule (token `<USER>`, as already used in this repository): the local account name and home paths (`/home/<USER>`) replaced by `<USER>`, URLs with
  embedded credentials reduced to host and path, remote account names replaced by `<owner>`, no personal
  data. A control-needled scan (§11.4.273) over the staged evidence must report zero hits before
  any commit; a hit stops the commit. The needles live in a separate control file OUTSIDE the staged set and
  are run through the identical instrument invocation: a fabricated secret-shaped string and an address on a
  reserved domain (`example.invalid`) must be found, a fabricated absent string must not. A needle is never
  a real value or a real person's address and is never planted in staged evidence. Raw, unmasked evidence stays in the scratch evidence root and is never
  committed to a repository whose visibility is not read back `PRIVATE`.
- Determinism (§11.4.50): each PASS is N of at least 3 identical results against the same artifact
  fingerprint; one divergent iteration makes the item NOT PASS and opens a root-cause item (§11.4.102),
  never a re-run until green.
- Every null or zero result (nothing found, 0 failures) is control-needled before it is believed
  (§11.4.273): a known-present value must be found by the same instrument.
- Evidence class (§11.4.226): a runtime defect closes on runtime-class evidence only; greps are not
  evidence of behaviour.
- Reproduce first (§11.4.292): any defect found is reproduced live (RED) before a fix, then the same
  command goes GREEN on the fixed artifact.

## 6. Hermetic limits and host safety

- Fake `HOME` for every run, never by reassigning `HOME` in the executing shell: create the directory with
  `fh=$(mktemp -d -p "${SCRATCH_ROOT:?}")` where `SCRATCH_ROOT` is the declared scratch root under
  `/mnt/DATA7TB/claude-tmp` (never `$TMPDIR` or `/tmp`, which land on the root file system, §12.9), check
  `[ -n "${fh:-}" ]` and that it is a child of `${SCRATCH_ROOT}`, then run each command as
  `env HOME="${fh:?}" <command>` (§11.4.287(C)(2), (D)). The real home, `~/.claude*`,
  `~/.pi`, `~/.kimi`, `~/.config/opencode` and the operator's `settings.json` files are never read for
  values or written, except the one sanctioned subshell read of the operator key file by variable name (§11.4.10; read pattern §11.4.279(E); section 11).
- No real claude, kimi, pi or opencode is started or reachable: the run mask (section 6.2) removes them from `PATH`, so the hook's wiring steps that call them (rows NA-06) find none; per-agent live checks are the operator's own steps
  (catalogue section 4a). Model and provider calls are row NA-15 only.
- Network: ONE table, section 6.1. Consumer runs are OFFLINE by default and the hermetic suite runs and S-OFFLINE
  cut the network for real (a network namespace or a blackholed route), never a mocked fetch. A network action
  runs only if it is a row of the table, in a window and under an authorisation that row names, inside the
  count and byte budget recorded for that row; nothing else in this plan restates or widens that rule.
- Host safety (§12): load average below 25 (stricter than the recorded operator policy of pause above 50 and stop above 60 for long runs; stricter is safe) checked before starting each
  scenario and every 60 seconds during long ones; memory under the 60 percent ceiling (§12.6); thread and
  process headroom (§12.12); free disk above the declared floor on the receiving volume (§12.9); the
  suite runs in the background with no synchronous call over about 5 minutes (§11.4.89(G)); no
  suspend, reboot or poweroff ever. Scratch lives on `/mnt/DATA7TB/claude-tmp`, and no
  `git clone` or `git worktree` inside a scratch area, without exception (§12.9(3)): an isolated checkout
  (S-FRESH and every scenario that needs a clone) goes to the work-data location, with its own byte budget, never under the scratch root. That location is set EXPLICITLY: `HELIX_WORK_DIR` is exported to a dedicated directory on a large volume outside every consumer checkout (on `mistborn.local` likewise, a directory of that host), because the resolver `scripts/lib/helix_work_dir.sh`, with no override, resolves to `<checkout>/.helix/work` (created, and not git-ignored: measured by the round-3 reviewer), which would put the clones inside the live checkout, break S-NOCOMMIT and, for a consumer on `/`, fill the root file system. Before the first clone the run calls `helix_work_dir` FIRST, in the same shell (it sets `HELIX_WORK_SOURCE`), then `helix_work_report`, and refuses to start unless the report's `source` line reads `HELIX_WORK_DIR` and the resolved path is outside every consumer checkout; `helix_work_report` alone prints `source : unknown` because it calls `helix_work_dir` inside a command substitution (measured 3/3 by the round-4 reviewer; tool defect G13), so a report taken without the first call always refuses. The scripts under test are run with `TMPDIR` set to a per-run subdirectory of that location (a sibling of the clone, never inside it: `update.sh` refuses a `TMPDIR` inside the root), recorded in the evidence, and inside its byte budget: `update.sh` creates its run directory and, for a rebase or a dirty tree, a temporary linked `git worktree` under `${TMPDIR:-/tmp}`, so without this the worktree lands in `/tmp` on the root file system. That a tool under test creates a worktree in a temp or work area at all is itself a deviation from §12.9(3), filed as an owed item (section 9, G13), not accepted silently. Budgets: `scripts/lib/storage_budget.sh` is the mechanism (§12.9(1), (2)); the scratch byte budget, the work-data byte budget and the free-space floor are operator-declared values recorded before the first run (none is chosen by this plan), and a run REFUSES to start until all three are declared; over-budget is a refusal, not a warning. The same rule applies to the network count and byte budgets of section 6.1: operator-declared, recorded before the first run, refuse until declared.
- Destructive paths: only `safe_rm_rf` or `${VAR:?}`-guarded deletes inside a created sandbox (§11.4.287).
- Only processes started by the run are signalled, by pid; never `kill -1` or a pgid of 1 or less
  (§11.4.263).

### 6.1 Network action table (single source)

Derived MECHANICALLY for revision 7 (commands, patterns and control needles in appendix A, section 16) from the tools' own code, read 2026-12-18 at commit `2247bfa1` (line numbers are those of that commit): `scripts/setup.sh`, `scripts/update.sh`, `scripts/update_constitution.sh`, `scripts/post_update_hook.sh` and every helper the hook runs (steps 4b, 4e, 4g, 5c, 5d, 5e), `scripts/release/release_all.sh`, `scripts/release/tag_and_release.sh`, `scripts/lib/helix_work_dir.sh`, plus the plan's own steps. This table is the ONLY statement of when the plan touches a network; every other section refers to a row id
(`NA-nn`), a window and the run mask (section 6.2). UNCONFIRMED: actions a consumer's own suites or scripts perform, which are read at execution time and
added as rows before they run (a missing row means the action does not run).

Windows. W0 = before the tag, against the CANDIDATE: a commit of `main` that is present on every upstream
(read back, §11.4.299), which a candidate pre-release tag (`-pre-N`) may name. T = the tag act itself (row NA-20), operator-attended. W1 = after the tag, against the released tag. Evidence gathered in W0 counts toward the
tag gate (section 8.1) only if the candidate is an ancestor of the tagged commit and every path changed between them is a generated path (the release engine's own rule, `GENERATED_PATH_RE` line 384 and `non_generated_changes` lines 389-394, evaluated at step 4 of 8 by `require_full_release_evidence`, line 411, called at line 1617; section 8.1 delegates to that function and measures it, M-14 to M-17); a non-generated change after the candidate voids it. A tree-hash rule is NOT used: the engine commits between the tested commit and the tag (the release commit at line 1627; the tag at line 1700, which calls `tag_and_release.sh`, with `git tag -a` at line 1703 only as the fallback branch of the same step), so the tag's tree can never equal the tested tree. Moving a consumer's real pin is a
W1 pull request; in W0 every pin move happens in a throwaway clone only. W0 allows pushes and pull requests only for this repository (row NA-09); nothing in a consumer repository changes before the tag.

W1 target rule (how a W1 run reaches the released tag). `update.sh` fetches only `refs/heads/<UPDATE_BRANCH>` (default `main`; `update.sh` lines 166 and 764) and has no tag target, and the release engine's handover commit (`release_all.sh`, the `handover` call and commit near line 1800) moves `main` past the tag at once, so an `update.sh` run lands on the tip of `main` (tag plus handover plus later work), not on the tag. A W1 run therefore reaches the tag by one of two forms: `scripts/setup.sh --ref <tag>` for a fresh install (`setup.sh` line 1230), or `scripts/update_constitution.sh --project-root <clone> --ref <tag>` for a pin move (fast-forward only; header lines 4-6). After either, the run reads back that the tag commit is an ancestor of the checked-out commit and that `git diff --name-only <tag>..<checked-out commit>` holds only generated paths; otherwise the run is recorded against that commit and NOT as a run against the tag. `setup.sh` itself uses `update.sh` for an update only when no `--ref` is given (`setup.sh` line 1512).

Budget owner for every row: the operator declares the count budget, the byte budget and the per-call `--timeout`
before the first run, recorded in one tracked budget file (§11.4.35); a row whose budget is undeclared is refused,
as the storage budgets of section 6 are. Authorisation column: `G12` = a recorded operator decision for that window
is still owed (open question G12, section 9) and the row is refused until it is recorded; `G8` = the operator decision
of 2026-12-18 (tonight only, minimal, bounded, section 12); `attended` = the operator runs it; `none` = the row is never run by this plan (its mask in section 6.2 keeps it off).

| ID | Action | Tool and command, from its own code | Used by | Window | Authorisation | Offline alternative |
| --- | --- | --- | --- | --- | --- | --- |
| NA-01 | Clone source of the throwaway clone | `git clone` of the consumer from its remote | S-FRESH, every scenario | W0, W1 | G12 | `git clone` from the local live checkout path, read-only to the source (file protocol), then the same scenario; the run records which form was used |
| NA-02 | Submodule init, ONE level | `git submodule update --init -- <path>`: in `setup.sh` through `hs_sub_update` (lines 927 and 929) reached from line 1362 (declared, not checked out) and, for the mandatory nested paths, from line 1570; in `update.sh` line 1621 (also reached with `--no-fetch`; skipped only by `--no-init`, `--dry-run`, third-party and `recursive_init: false` entries). Never `--recursive`: `helix-deps.yaml` marks `llmctl` and `claude_toolkit` `recursive_init: false` (their third-party trees stay uninitialised; `docs/guides/setup_script.md` line 37 says one level) | S-FRESH, S-PIN | W0, W1 | G12 | local mirrors through `insteadOf` in the fake HOME's `.gitconfig` (section 6.2: the environment form is scrubbed by `update.sh`, lines 154-155, measured by the round-4 reviewer 3/3) with `protocol.file.allow=always`, built from objects already on the host, and a NORMAL run |
| NA-03 | `setup.sh` reachability, tag read-back, update check and submodule add | `hs_probe`: `git ls-remote` bounded by 30 s (line 915); tag check `git ls-remote origin refs/tags/<tag>` (line 819); `fetch --quiet --tags` of the installed constitution (lines 1449 and 1491); `git submodule add` only when the constitution is absent (line 1431); the curl bootstrap mode is NOT used (the plan runs `setup.sh` from a file) | S-FRESH | W0, W1 | G12 | the same local-mirror `insteadOf` form; with nothing reachable `setup.sh` reports it and the scenario records the observed outcome |
| NA-04 | `update.sh` and `update_constitution.sh` fetch and init | `update.sh`: `git fetch --no-recurse-submodules <remote>` per remote and per branch (lines 751, 764, 888); `--unshallow` or `--deepen` when needed (line 905); a third-party submodule's pinned commit is fetched when absent (line 1376); the `submodule update --init` of NA-02 (line 1621). `update_constitution.sh`: `git fetch --quiet --tags` per remote and `git ls-remote --tags`, also under `--check` and `--dry-run` (header lines 14-22). `update.sh --dry-run` does no fetch | S-PIN, S-REUPDATE, S-DIRTY | W0, W1 | G12 | `update.sh --no-fetch --no-init --no-hook` is the only truly offline `update.sh` form: `--no-fetch` alone still initialises a declared, not checked out submodule (line 1621; measured 3/3 by the round-4 reviewer; the tool's help says "do not contact any remote": defect G13), and the hook runs unless `--no-hook`. A run that must exercise the hook offline uses the NA-05 form, or local mirrors through `insteadOf` and a normal run. The forms are never combined in one run |
| NA-05 | Deliberate absence of network | the Linux network namespace, `bwrap --unshare-net` (measured on this host: `bwrap --unshare-net --ro-bind / / true` exits 0; the full command with the writable binds of the work directory, the fake HOME and `TMPDIR` is UNCONFIRMED, not run), or a blackholed route; not a network action | S-OFFLINE, and every run that must be offline | W0, W1 | none | n/a (it is the offline form) |
| NA-06 | Agent CLI and extension wiring | hook step 4b: `claude plugin marketplace add <local path>`, `claude plugin install`, `claude plugin list` whenever `claude` is on `PATH`, independent of `AGENT_EXTENSIONS` (`install_cli_agent_plugins.sh` lines 395-398; their own network use is UNCONFIRMED); hook step 4g: `install_agent_extensions.sh`, and `pi install <source>` bounded by a timeout (`install_pi_required_packages.sh` line 348) when `pi` is present. Reached from `setup.sh` (line 2152) and from the `update.sh` hook run (line 1885) | per-agent wiring checks | W1, operator-attended on the real agent | attended | the run mask (section 6.2) removes `claude`, `kimi`, `pi` and `opencode` from `PATH` and sets `AGENT_EXTENSIONS=off`: step 4b then reports the `claude` CLI absent and makes no call, step 4g makes none (S-AGENTLESS) |
| NA-07 | A consumer's own live suites reaching real services | declared by each consumer's `Makefile` or suite scripts, read at execution time | section 4.2, 4.3, 4.4 live suites | W0, W1 | G12 | services started locally and rootlessly on the host are LIVE and need no row; a service reachable only over the network is a SKIP with its blocker, never a stub |
| NA-08 | Container image pulls | the containers submodule's pull (rootless, §11.4.76), as each consumer declares it | section 4.3 and any consumer with containers | W0, W1 | G12; byte budget is the work-data budget | images already present locally; otherwise a SKIP naming the image |
| NA-09 | Pull-request path | `git push` of a task branch, then the hosting platform's CLI or API for pull request create, review request, review and merge read-back (section 7) | section 7 | W1; in W0 only for the plan's own pull request on this repository | G12 | none; a blocked push is reported BLOCKED with the exact error |
| NA-10 | Hosting-platform read-backs | `git ls-remote`, `scripts/sync/verify_upstream_parity.sh`, `scripts/sync/verify_unmerged_have_prs.sh`, the platform's visibility query (§11.4.303(B), §11.4.299(F)) | sections 7, 8, 11, 13 | W0, W1 | G12 | none; exit 2 (cannot determine) is never a pass |
| NA-11 | Repository creation and first push | the platform's repository-create call, then `git push` fast-forward (section 13 rules 2-4) | section 13 | W1, only after NA-12 | G12 and the visibility decision of section 13 rule 2 | none; BLOCKED |
| NA-12 | Fresh read-only inventory | the platform's existence and visibility queries for every upstream URL (section 13 rule 1) | section 13 | W0, W1, immediately before NA-11 | G12 | none |
| NA-13 | `mistborn.local` session | `ssh` with the key named by `MISTBORN_SSH_KEY`, user by `MISTBORN_SSH_USER` (section 4.5) | section 4.5 | W0, W1 | attended | host unreachable = SKIP `topology_unsupported` or `hardware_not_present` |
| NA-14 | Firebase CLI calls | `firebase projects:list`, `apps:list`, create and distribute commands (section 11) | section 11 | W1 only, after the consumer's gate state is `RELEASABLE` | G12 | none; BLOCKED with the exact error |
| NA-15 | Model and provider calls | the provider legs of section 12 | section 12, `tests/jev_live/run_matrix.sh` | W0 tonight only (the section 12 window); no W1 window is granted | G8 for tonight; W1 is owed under G12 | a missing credential or an undeclared cap is an honest SKIP naming the variable only |
| NA-16 | Jev decision-layer bootstrap (hook step 4e) and hosted probes | `scripts/jev/bootstrap.sh --non-interactive --default-on`, run by `post_update_hook.sh` step 4e when a Jev file changed OR a real decision key is present (key lookup: environment first, then `JEV_API_KEYS_FILE`, `CMA_KEYS_FILE`, `$HOME/api_keys.sh`; `scripts/jev/lib_keys.sh`). With a real key it sends one authenticated HTTPS POST per hosted pin (`JEV_HOSTED_PROBE` defaults to 1) and may `git clone` `claude_toolkit`. The measured hook (M-13) prints the `STEP 4e` header only in a run whose range changed files and then prints `No Jev decision-layer changes - nothing to bootstrap`; in a run with zero changed files it prints no `STEP 4e` line at all (M-02), so the line `SKIPPED - CONSTITUTION_JEV_HOOK=off` is NOT a general oracle (R7-2) | S-FRESH, S-PIN, S-REUPDATE | never in a consumer run | none | MEASURED oracle (M-02, M-06, M-13): under the run mask inside a network-denied sandbox, ZERO outbound connects (strace of `connect`, AF_INET count 0) and ZERO logged calls of curl, wget, gh, glab, npm, pip, docker, podman, firebase and aws; absence of a `STEP 4e` line is not evidence either way |
| NA-17 | Hook upstream sync check and DeepWiki badge sync (steps 5c, 5d) | step 5c `scripts/sync/sync_all_upstreams.sh`: default `CONSTITUTION_SYNC_CHECK=offline` (`--check --no-fetch`); `fetch` fetches every remote of the project and of every submodule. Step 5d `scripts/deepwiki/deepwiki.sh sync`: default `DEEPWIKI_BADGE_SYNC=offline`; `dry-run` and `apply` probe a third-party index (`urlopen`, `deepwiki.py` line 670) | S-FRESH, S-PIN, S-REUPDATE | never in a consumer run | none | the run mask sets both to `offline`; `fetch`, `dry-run` and `apply` are never set |
| NA-18 | Hook rules sweep (step 5e) | `scripts/verify-all-constitution-rules.sh` and the gates it runs. The token grep of appendix A finds one gate with an online mode, `cm_gitlink_on_remote.sh --online` (`git ls-remote`, line 75), that neither the sweep script nor the hook names; whether any other gate reaches a network at run time is UNCONFIRMED (the token scan cannot see a command built in a variable) | S-FRESH, S-PIN, S-REUPDATE | W0, W1 | none | a hook-asserting run is made under the NA-05 form; a gate that reaches a network there reports BLIND or FAIL and the run records it as a finding, never as a PASS |
| NA-19 | Code indexing (`setup.sh` step 8) | `codegraph_safe.sh init` or `sync` through the writer entry, possibly detached and outliving `setup.sh` (`setup.sh` lines 1176-1194), and `lumen index .` (embedding network use UNCONFIRMED); the hook and `update.sh` do not call either (appendix A) | S-FRESH | never | none | `--no-index` on every real `setup.sh` run, and `codegraph` and `lumen` absent from `PATH` by the run mask; neither is started, so no process can outlive the clone |
| NA-20 | The tag act (release engine) | `scripts/release/release_all.sh`: `push_all_upstreams.sh`, `tag_and_release.sh` (`git ls-remote` read-backs, `gh` and `glab` calls) and the REST release calls with `curl` to the hosting platforms (`api.github.com`, `gitlab.com`, the Gitea and GitFlic targets; lines 287-288, 1087-1250), credentials by variable name `GITHUB_TOKEN_PR_WRITE`, `GITHUB_TOKEN`, `GH_TOKEN`, `GITLAB_TOKEN` (lines 287, 344-364) | section 10 step 1, run by the operator | T | attended | none; `release_all.sh` is run without `--yes` first (dry run) and by the operator only; it is never part of a consumer scenario |
| NA-21 | `setup.sh` step 5, upstream sync | `setup.sh` lines 2442-2457: `sync_step "$SYNC_UPSTREAMS" "$PROJECT_ROOT" "$SCRIPT_DIR/sync/sync_all_upstreams.sh"`. The mode is `--sync-upstreams=off|check|apply|ask` or the environment variable `CONSTITUTION_SYNC_UPSTREAMS` (`setup.sh` lines 25, 1823, 1840, 1851-1853; default `off`; the flag exists in the legacy mode only). `check` and `apply` fetch (and for `apply` push) every remote of the project and of its submodules. Measured default: `Upstream sync: off` (M-02) | S-FRESH | never in a consumer run | none | the run mask unsets `CONSTITUTION_SYNC_UPSTREAMS` (`env -u`) and every scenario command also passes `--sync-upstreams=off`; the evidence must show the line `Upstream sync: off` |

Measured corrections to rows NA-02 and NA-03 (revision 8, M-05, M-07). (1) The BOOTSTRAP mode of `setup.sh` (`--bootstrap`, `HELIX_SETUP_INTERNAL_MODE=bootstrap`) does not stop at one level: step 4 of 8 initialises 12 MANDATORY nested submodules (`docs_chain`, `continuum`, `anti_bluff`, `session_orchestrator`, `token_optimizer`, `helix_perf_cache`, `llmctl`, `containers`, `claude_toolkit`, `design-toolkit`, `helixqa`, `challenges`) and, offline, prints `could not initialise nested submodule` for each and exits 5; 96 resolver connects and 24 `ssh` calls were recorded. That mode is a network action of up to 12 clones and is never used in W0 without mirrors for all 12. (2) `update.sh` live runs call `git submodule update --init` for every own-org nested submodule that is declared and not checked out: 14 `FAILED` lines and exit 1 offline (M-07); a W0 run therefore needs a local mirror for each of them (via `insteadOf` in the fake HOME), not only for the constitution. (3) An `update.sh` dry run does no fetch and no clone (M-06: zero `fetch` and zero `submodule update` calls in the call log).

Class check (§11.4.276(C)). The table is the class "network action"; its members were enumerated by the commands of appendix A over every script
reachable from the tools above, then confirmed by reading each hit, not copied from the previous list. A new network action found at execution time is first a new row
(window, authorisation, offline alternative, budget) and then a step.

### 6.2 Run mask (environment every scenario command runs under)

Written once; every other section refers to it. A scenario command is run as

```
env -u TYPESAFE_API_KEY -u OPENROUTER_API_KEY -u LLMCTL_API_KEY -u JEV_API_KEYS_FILE -u CMA_KEYS_FILE \
    -u GITHUB_TOKEN_PR_WRITE -u GITHUB_TOKEN -u GH_TOKEN -u GITLAB_TOKEN -u GITFLIC_TOKEN -u GITVERSE_TOKEN \
    -u M3W_GITEA_TOKEN -u GITEE_TOKEN -u AZURE_DEVOPS_TOKEN -u BITBUCKET_TOKEN -u CODEBERG_GITEA_TOKEN \
    -u GITEA_LOOPBACK_TEST_TOKEN -u CONSTITUTION_SYNC_UPSTREAMS \
    HOME="${fh:?}" PATH="${runpath:?}" TMPDIR="${runtmp:?}" HELIX_WORK_DIR="${hwd:?}" \
    JEV_HOSTED_PROBE=0 JEV_WIRING=off CONSTITUTION_JEV_HOOK=off \
    CONSTITUTION_SYNC_CHECK=offline DEEPWIKI_BADGE_SYNC=offline AGENT_EXTENSIONS=off \
    CONSTITUTION_RULES_SWEEP=off \
    <command>
```

- Measured gaps of revision 7's mask (M-16, M-19): the release engine's own dry run printed `token GITFLIC_TOKEN: present`, `token GITVERSE_TOKEN: present` and `token M3W_GITEA_TOKEN: present` on this host although the fake HOME held no key file, so those names (and the other release tokens the engine reads: `GITEE_TOKEN`, `AZURE_DEVOPS_TOKEN`, `BITBUCKET_TOKEN`, `CODEBERG_GITEA_TOKEN`, `GITEA_LOOPBACK_TEST_TOKEN`) are now unset by the mask; `CONSTITUTION_SYNC_UPSTREAMS` (row NA-21) is unset as well and every `setup.sh` scenario command also passes `--sync-upstreams=off`. A value is never printed; the evidence records the names only.
- `env -u` options come BEFORE any `NAME=value` (GNU `env` reads an option after the first assignment as the command; measured here: `env -u FOO HOME=/x -u BAR true` exits 127). The names are the ones the code reads (appendix A): the decision keys `TYPESAFE_API_KEY`, `OPENROUTER_API_KEY`, `LLMCTL_API_KEY` (`bootstrap.sh` line 474), the key-file variables `JEV_API_KEYS_FILE` and `CMA_KEYS_FILE` (`lib_keys.sh` line 12), and the release-engine tokens (`release_all.sh` lines 287, 344-364). A consumer's own variables are read at execution time and added before that consumer runs; until then they are UNCONFIRMED.
- `CONSTITUTION_RULES_SWEEP=off` is the documented switch of the hook's step 5e (the `STEP 5e` sweep is long and was disabled in every measurement of section 6.3, which prints `sweep: disabled by CONSTITUTION_RULES_SWEEP=off (HEAD unvalidated)`); it is a DEVIATION from the real hook, stated here: a run with the sweep on is a separate scenario and is UNMEASURED.
- `fh` is the fake home of section 6 (it holds no `api_keys.sh` and no agent configuration); `runtmp` is the per-run `TMPDIR` of section 6; `hwd` is the checked `HELIX_WORK_DIR` of section 6.
- `runpath` is a per-run directory of symlinks to exactly the tools the scenario needs (git, bash, the coreutils, the project's own build tools), never the host `PATH`. Before the first command the run checks `command -v claude kimi pi opencode codegraph lumen` under that `PATH`: every one must print nothing, with the control that `command -v git` prints a path; otherwise the run refuses. `gh` and `glab` are added only to the steps of rows NA-09 and NA-10.
- Git configuration is carried ONLY by the fake HOME's `.gitconfig`, written with `git config --file "${fh:?}/.gitconfig"` (for example `url.<mirror>.insteadOf` and `protocol.file.allow=always`). `GIT_CONFIG_PARAMETERS`, `GIT_CONFIG_COUNT` and `GIT_CONFIG_KEY_*` / `GIT_CONFIG_VALUE_*` are removed by `update.sh` (lines 154-155; measured by the round-4 reviewer 3/3: an environment `insteadOf` was ignored and the real remote used, the same rule in the HOME file was honoured); `setup.sh` removes none of them (`grep GIT_CONFIG setup.sh` finds nothing), so the plan never sets them.
- Where a row's offline form is the NA-05 namespace, the whole mask line runs inside it; local-path clones and mirrors need no network.

### 6.3 Measured-oracle table (revision 8)

Method (M-00). Every row below was produced on 2026-12-18 by running the real tool offline in a throwaway clone made with `git clone --no-local` (origin removed) of this worktree, from the commit `7fe8f3c5`, under a harness (`H`) that wraps each command as: a fake `HOME` (`mktemp -d`, holding only a `.gitconfig` with `protocol.file.allow=always` and, where a nested remote must resolve locally, `url.<local clone>.insteadOf`), `bwrap --unshare-net --ro-bind / / --dev /dev --proc /proc --bind <work> <work> --bind <evidence> <evidence> --tmpfs /tmp` (the whole filesystem read-only except the two binds, no network), the mask of section 6.2 (the hook mask variables set; `CONSTITUTION_RULES_SWEEP=off`, a stated deviation), `strace -f -qq -e trace=connect` (every connect attempt), and logging shims for `git curl wget ssh scp rsync gh glab npm pip docker podman firebase aws` that append their argv to a call log and then run the real tool. The exit status is printed on its own line by the command itself (`UPDATE_RC=$?`) or read from the harness (§11.4.273(g)); output is stored in `/mnt/DATA7TB/helix-work/evidence/livetest_r8/` (outside every repository; the raw files are not committed because they carry local paths); the column `sha` is the first 12 hex digits of the sha256 of the stored output file. Control needles of the harness: the sandbox denies the network (`/dev/tcp/1.1.1.1/53` gives `Network is unreachable`, `curl` exits 6, `python3 urllib` raises `ENETUNREACH`; measured), and the strace instrument sees connects (positive control: the bootstrap run M-05 records 96, negative: the legacy run M-02 records 0, with the same command line). Load average during the runs was 40 to 45 (shared host); elapsed times are not oracles.

| ID | What was run (`H` = harness) | Exit | Measured output (excerpt) | sha | Control needle |
| --- | --- | --- | --- | --- | --- |
| M-01 | `git clone --no-local <consumer>` then `git submodule update --init -- submodules/constitution` | 0 | checked out `7fe8f3c5`, status clean | 99f5e9014cb0 | `git rev-parse HEAD` printed the expected commit |
| M-02 | `H`, mask, consumer clone `cc`: `bash submodules/constitution/scripts/setup.sh --project-root $PWD --sync-upstreams=off` (legacy mode), 3 iterations | 1 | `xx post_update_hook.sh failed (exit 1): setup is INCOMPLETE`; `Upstream sync: off`; errors block: `CM-HELIX-DEPS-MANIFEST-PRESENT` (consumer root has no `helix-deps.yaml`), `CM-REPRO-FIRST-ANCHOR-WIRED` (no exactly-one `OWED-GATE-174` row), `CM-STATE-FIELDS-ANCHOR-WIRED` (`OWED-GATE-179` row), `CM-AGENT-EXTENSION-SURFACE-COMPLETE` (7 A6 violations), `CM-FULL-SUITE-MANIFEST-COMPLETE` (37 census files without a manifest row); warnings `CM-HUB-ENGINE-NO-OWNORG-NESTING` SKIP, `CM-WAIVER-ROSTERED-EXPIRY-TRACKED` rc 4, `CM-AF-FIREBASE-REVIEW-CADENCE` rc 4; hook steps executed: 1, 5b, 5e, 5c, 5d, 4f, 4g (no `STEP 4e`); AF_INET connects 0; calls of fetch, clone, ls-remote, push, submodule update 0; tree after = before | 85ac0b9d2c13, d8ed782805bd, 07d2eafe34c7 | the errors block hashed `f8d66a1d5926` in all 3 iterations; AF_INET count 0 is read with the same strace as M-05 (96) |
| M-03 | same, `--check-only` | 0 | `post_update_hook.sh: OK`, project hooks `in sync` | 4cc19a4d2754 | exit status on its own line |
| M-04 | same, with the revision 7 flags `--non-interactive --no-index` (legacy mode) | 2 | `xx unknown argument: --non-interactive (see --help)` | d503c71ff94a | the same parser accepted `--check-only` (M-03) |
| M-05 | `H`, mask, `setup.sh --bootstrap --project-root $PWD --yes --no-index` (bootstrap mode) | 5 | `[4/8] Mandatory nested submodules: 12 could not initialise`, `hook installer failed (exit 1)`, `RESULT: FAILED`; 96 connects (all to the resolver), 24 `ssh` calls | f7c0b8265132 | positive control of the strace instrument (96 against 0 in M-02) |
| M-06 | `H`, mask, consumer pinned at `2247bfa1`, a mirror of the constitution for the parent only: `update.sh --root submodules/constitution --dry-run` | 0 | `WOULD-UPDATE . (fast-forward 1 commit to origin/main (verified))`, `RESULT: OK ... would=1`; head, status hash, tree hash before = after (`2247bfa1`, `e3b0c44298fc`, `8e26f59f...`); zero `fetch` and zero `submodule update` in the call log | c0012d4dcc7e | the same snapshot command printed different state after M-07 |
| M-07 | same, live: `update.sh --root submodules/constitution` | 1 | `UPDATED . (1 commit)`, 14 `FAILED submodules/<nested> (could not initialise submodule, nothing changed ...)`, `RESULT: FAILED repositories=30 updated=1 ... failed=14`, hook ran and failed on the M-02 gates; head moved `2247bfa1` to `7fe8f3c5`; 28 `ssh` calls, no connect | 1b67f4551bb1 | head differs before and after (control that the snapshot sees a change) |
| M-08 | same, run again | 1 | `RESULT: FAILED ... updated=0 up-to-date=1 ... failed=14`; head, status hash, tree hash identical to the end state of M-07 | af49c1936293 | M-07 snapshot values |
| M-09 | `H`, mask, pin `50f48459`, untracked file `docs/qa/doclinks_followups_2026_12_09.md` created in the checkout: `update.sh` | 3 | `CONFLICT . (untracked files would be overwritten by the update: docs/qa/doclinks_followups_2026_12_09.md; nothing changed)`, `RESULT: CONFLICT`; head, status hash (`fe0815c4d12e`), tree hash identical; `FILE_AFTER=local-user-change` | ae3a97be9679 | the status hash differs from the clean one (`e3b0c44298fc`) so the instrument sees the file |
| M-10 | `H`, mask, remote URL set to `/nonexistent/remote.git`: `update.sh` | 1 | `FAILED . (could not update, local state unchanged: origin: fatal: '/nonexistent/remote.git' does not appear to be a git repository ...)`, `RESULT: FAILED`; state identical | bb6c5c9c01f9 | state hashes equal those of M-08 |
| M-11 | `H`, mask, `PATH` without `pdftotext pdftoppm pdfinfo`: `scripts/gates/cm_exported_doc_visually_validated.sh` | 1 | 14 x `UNVERIFIED - pdftotext absent, so the PDF arm could not run; pass --no-pdf ...`, `FAIL CM-EXPORTED-DOC-VISUALLY-VALIDATED ... 14 defect(s)` | ce5485c2b0e5 | same gate with the normal `PATH`: exit 0, `PASS ... 14 exported pair(s) opened` (b402e721b834), and `command -v pdftotext` printed a path |
| M-12 | `H`, mask, `PATH` without `bwrap`: `python3 scripts/testing/test_d20_jail.py` | 2 | `BLIND: bwrap not found` | beade8d8f6f3 | control with `bwrap` on `PATH` ran the test body but is INVALID inside the measuring sandbox (`FAIL: identity control ... Read-only file system`, 49 failures, 06e9ad33e112), so no positive control: the exit status 2 is measured, its meaning is UNCONFIRMED |
| M-13 | `H`, mask, pin `50f48459`, `update.sh` (range of 16 commits that changes `scripts/hooks/guard-destructive-paths.py`) | 1 | hook steps in execution order: 1, 5b, 5e, 5c, 5d, 4f, 2, 2b, 3, 4, 4b, 4c, 4d, 4g, 4e, 5; step 4b `No action/plugin/skill changes`, step 4g `AGENT_EXTENSIONS=off ... skipped`, step 4e `No Jev decision-layer changes - nothing to bootstrap`; step 5: `[ERROR] SYNTAX ERROR in .../scripts/hooks/guard-destructive-paths.py ... line 101: syntax error near unexpected token '('`; summary `Errors (6)`: the five of M-02 plus that syntax error; `Hooks installed: 1 - guard-destructive-paths.py`; fake HOME afterwards holds `.cache/helix_sync_upstreams/...`, `.local/state/constitution-update/...jsonl` and a lock file | abe8ac94a929 | the step list is read from the `== STEP` headers of the output (hit count 16); the O-1 line is the reviewer's finding reproduced |
| M-14 | `git diff --name-only <first parent> <tagged commit>` for `helixconstitution-v74-pre-1` (`247e567b`, first parent `7e7e5a7a`) and `-pre-2` (`69c3ac75`, first parent `5cb2370a`); both tagged commits are merges of a `docs(release): changelog` pull request (2 parents; the second parent's tree equals the merge) | 0 | both: `CHANGELOG.html`, `CHANGELOG.md`, `CHANGELOG.pdf`; matched against the engine's `GENERATED_PATH_RE`: `CHANGELOG.md` 1, `CHANGELOG.html` 0 | ea69334155a9 | needles: the regular expression matches `CHANGELOG.md` and `docs/x.md`, not `scripts/x.sh` |
| M-15 | `H`, mask, `release_all.sh --tag helixconstitution-v74 --no-publish --production` (default dry run) with the two pre-tags present | 2 | `release: tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' - refusing to guess a version` | d80c804ea915 | the same line with `--tag helixconstitution-v74-pre-2` omitted (first run) |
| M-16 | same with the two pre-tags removed from the throwaway clone | 0 | `current tag: helixconstitution-v73.8`, `next tag: helixconstitution-v73.9`, `release tag: helixconstitution-v74 (release)`, `token GITFLIC_TOKEN: present`, `token GITVERSE_TOKEN: present`, `token M3W_GITEA_TOKEN: present`, `publishable targets: 3 of 7`, `DRY RUN`, 8 steps listed; steps 4 to 6 print only `[dry-run]` lines (the evidence function is not called) | fb41a2000039 | the token lines name variables that were present in the invoking environment although the fake HOME held no key file: a mask gap (6.2) |
| M-17 | the engine's own lines 384-477 of `release_all.sh`, extracted with `sed` and `eval`ed against a throwaway worktree at each commit (harness `evcheck.sh`, appendix A) | refused x5 | at `7e7e5a7a`, `5cb2370a`, `247e567b`, `69c3ac75`, `7fe8f3c5`: `retest evidence ABSENT`, `manual-QA confirmation ABSENT`, `release: REFUSING the FULL ("release") label` (shas cd471370f9d5, 558f54a631c3, d5f0e1dde2f8, 1e3bd94faa24, 3ebd2b49e7b9). Controls at `7fe8f3c5`, evidence files written into the throwaway worktree: names `289c137b`, passes (8956b0f206f9); names `7e7e5a7a`, `STALE` and the changed paths (2830fa5f8b56); names an unknown commit, `not an ancestor of HEAD` (edda33efbfe3) | see row | the three controls; the extraction runs the engine's text, not a re-statement. In the harness `die` is undefined so a refusal shows status 127; in the engine it is `die 1` |
| M-18 | `H`, mask, `release_all.sh --yes --tag helixconstitution-v74 --no-publish --production` (real run, pre-tags removed) | stopped | reached `3/8 PREPARE`; 141 of 1597 revision-header lines in about 12 minutes (load average 44), then stopped by the operator of the measurement (killed by pid); working tree reset | not stored as a result | none: this row records that steps 4 to 6 were NOT measured |
| M-19 | hook mask check under M-16 | - | see M-16: three release tokens present although unmasked | fb41a2000039 | - |
| M-20 | static census of non-comment hits of the plan's pattern per hook step (appendix A) | 0 | steps 1, 2, 2b, 3, 4b, 4f, 4c, 4d, 4g, 5, 5b, 5d, 5e: 0 hits in the hook's own text; 4: 1; 4e: 2; 5c: 3; 6: 3 | fd10241324ee | positive needle (a line holding `ls-remote`) 1, negative 0 |
| M-21 | independent network derivation, all steps enabled: `H` in mode "all" (no mask; canary values for the release token names and a Jev key, fake agent CLIs `claude kimi pi opencode codegraph lumen llmctl` on `PATH` that log and exit), `setup.sh --project-root $PWD --sync-upstreams=apply`, sweep NOT disabled in the first attempt and disabled in the second | stopped | both attempts: only git calls (rev-parse, config, -C, init, remote, literal-pathspecs; 179 to 180 calls), 0 calls of curl, wget, ssh, gh, glab, npm, pip, docker, podman, firebase, aws and of the fake agent CLIs, 0 AF_INET connects (20 AF_UNIX); the run reached hook steps 1, 5b, 5e (the rules sweep ran in both attempts: the `SWEEP=off` switch is applied only in mask mode of the harness) and was stopped by pid after 6 to 9 minutes in step 5e, so the installer's step 5 (upstream sync, row NA-21) was NOT reached; UNCONFIRMED | not stored as a result | strace control: M-05 records 96 connects with the same instrument |
| M-22 | same mode "all": `release_all.sh --tag helixconstitution-v74 --no-publish --production` (default dry run, pre-tags removed in the throwaway clone) | 0 | steps 1 to 8 printed as `[dry-run]`; tokens `GITFLIC_TOKEN`, `GITLAB_TOKEN`, `GITVERSE_TOKEN`, `M3W_GITEA_TOKEN` present, `GITHUB_TOKEN_PR_WRITE` absent (names only); 3 git calls (`rev-parse --show-toplevel`, `tag -l ... --sort=-v:refname`, `rev-parse -q --verify refs/tags/helixconstitution-v74`), 0 connects | d3c730c943ee | M-05 strace control |
| M-23 | same mode "all": `update.sh` in a consumer pinned at `2247bfa1` | 127 | NOT measured: the pin is not fetchable from the throwaway clone (`not our ref 2247bfa1`), so `update.sh` was never present; the mask-mode measurements M-06 to M-10 stand; UNCONFIRMED in mode "all" | not stored as a result | none |

What the table shows that revisions 3 to 7 got wrong (each also appears in the revision log): the exit status "0" for S-FRESH, S-PIN and S-REUPDATE; the flags of the S-FRESH command; the claim that `SKIPPED - CONSTITUTION_JEV_HOOK=off` is printed; the claim that the hook has nothing that fails today; the restatement of the engine's rule at the tagged commit; the assumption that the engine can run with the pre-tags present; and a mask with fewer names than the engine reads.

## 7. PR path to main per repository

Per the consumer's recorded delivery mode. The network actions of this section are rows NA-09 and NA-10 (windows and authorisation there). For repositories declaring `pr` (§11.4.297): one task branch
per task id, one pull request, reviewers read back from the platform, independent GO on the exact head
(§11.4.209 substrate), landing as a fast-forward or a MERGE COMMIT whose second parent is the reviewed head per the declared form (never squash or
rebase), branch retired only after its head is on `main` on every upstream. Where a consumer declares
`direct`, §11.4.288 applies as written. In both cases:

1. Submodule first (its own PR, its `main` pushed to every upstream and read back with
   `git ls-remote`), then the parent pointer bump with a mirror-parity table (§11.4.299, §11.4.297(F)).
2. Per-upstream read-back after every landing; `scripts/sync/verify_upstream_parity.sh` (exit 0 current, 1
   behind, 2 cannot determine and never a pass) and `scripts/sync/verify_unmerged_have_prs.sh` (§11.4.302).
3. No force-push anywhere (§11.4.113); a blocked push is reported BLOCKED with the exact error.
4. Repositories in play: this constitution (`HelixDevelopment/constitution`), LLM Catalog
   (`<owner>/llm_catalog`, PR mode; the owner account is read from the remote at execution time), Helix Terminator
   (`HelixDevelopment/terminator`, PR mode), Naked But (`<owner>/naked_but`, PR mode).
   Reviewer accounts are consumer DATA read from each consumer's configuration, not named here.
5. First wiring step per consumer (a W1 pull request, row NA-09): record the 2026-12-18 PR-mode decision in a tracked configuration file
   (`config/delivery.conf`, with the reviewer list; none of the three consumers tracks one yet, so "the reviewer
   list is read from its configuration" has nothing to read until this lands, §11.4.297(A)).
6. Landing form is per-repository DATA (`ff-only` or `merge-commit`, §11.4.297(A)); the author agent
   self-reviews on the platform (§11.4.297(C)); `verify_upstream_parity.sh` exit 1 means behind or diverged
   (§11.4.299(F)).
7. Operator decision 2026-12-18: the three consumers (LLM Catalog, Helix Terminator, Naked But) use PR mode.
   Missing repositories are created only after the recorded read-only inventory of section 13.

## 8. Pre-flight checklist before the v74 tag

The gate is split by window (section 6.1) so that nothing needed before the tag can exist only after it, and so
that every item below can be satisfied while pushes and pull requests are allowed only for this repository (row NA-09,
window W0). Items marked "parent" are owned by this repository; every consumer-side change is in 8.2.

### 8.1 Before the tag: candidate-based evidence (window W0)

The tag gate is DELEGATED to the release engine (revision 8): this plan restates no rule of its own, because revisions 6 and 7 restated one that the engine does not apply at the commit they named. The gate is: on the candidate commit the engine's own function `require_full_release_evidence` (`scripts/release/release_all.sh`, defined at line 411, called at line 1617 inside step 4 of 8) returns 0. Measured facts about that function (section 6.3):

1. It is called only when the class is `release` (`--production`) and only after validation passed (line 1613 dies first on a validation failure). It reads `docs/qa/release-evidence/retest-latest.json` and `docs/qa/release-evidence/manual-qa-latest.confirmed`, requires each to name a commit that is an ancestor of HEAD, and requires `git diff --name-only <commit>..HEAD` to hold only paths matching `GENERATED_PATH_RE` (line 384). HEAD is the commit the engine starts step 4 from (after any step-2 commit); the step-3 outputs are uncommitted at that point and are not in the diff.
2. To evaluate it BEFORE the tag without running the engine, its lines 384-477 are run verbatim (extracted with `sed`, then `eval`) against a throwaway worktree of the candidate (M-17). The result on five commits (`7e7e5a7a`, `5cb2370a`, `247e567b`, `69c3ac75`, `7fe8f3c5`) is REFUSED for all five: both evidence files are absent. Controls with evidence files written into the throwaway worktree only: names an ancestor and only docs changed since, passes (0); names `7e7e5a7a`, the code changed since, `STALE` with the changed paths listed; names an unknown commit, refused as not an ancestor.
3. After the engine's release commit and tag the tagged commit differs from the step-4 HEAD by exactly `CHANGELOG.md`, `CHANGELOG.html` and `CHANGELOG.pdf` (M-14, on both pre-tags, each a merge of a `docs(release): changelog` pull request). Only `CHANGELOG.md` matches `GENERATED_PATH_RE`. The function, applied to the tagged commit, would therefore refuse any evidence commit that is the step-4 HEAD; that is why 8.2 does not repeat the engine's regular expression.
4. The engine cannot start while the tags `helixconstitution-v74-pre-1` and `helixconstitution-v74-pre-2` are the newest version tags: it exits 2 with `tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' - refusing to guess a version`, even with `--tag helixconstitution-v74` (M-15). With the two tags removed in a throwaway clone it derives `helixconstitution-v73.9` as the next tag, prints `release tag: helixconstitution-v74 (release)` and completes a dry run with exit 0 (M-16). Owner: G22.
5. A real run of the engine (`--yes --production --no-publish`) was NOT completed: it was stopped during step 3 of 8 (M-18). Steps 4 to 6 as a whole are therefore UNCONFIRMED; what is measured is the function of point 2 and the two pre-tags of point 3.

Whether consumer-side evidence gathered on a candidate counts toward the tag is not decided by the engine (it reads only this repository's two records); that is the operator's decision (G12) and no consumer gate is written here.

- [ ] parent: `-pre-N` release grammar landed (resume plan item 2); S1 retest-evidence landed (item 3).
- [ ] parent: §11.4.40 full-suite retest GREEN on the candidate fingerprint, deterministic, verdict
  coverage complete (no registered topology-present guard without a verdict, §11.4.135); the engine's record
  `docs/qa/release-evidence/retest-latest.json` exists and names a commit for which the engine's own check (M-17) passes. Today the file does not exist on any of the five commits measured (M-17), so the engine's check REFUSES.
- [ ] parent: §11.4.185 manual QA result form returned by the operator and the confirmation record
  (`docs/qa/release-evidence/manual-qa-latest.confirmed`) written by a human, naming a commit for which the engine's own check (M-17) passes; today the file does not exist (M-17).
- [ ] parent: this plan is linked from `docs/qa/README.md` (the link is in `docs/qa/README.md`, reached through `docs/README.md`), the reachability gate is green, and the revision header gate reports 0 missing on the tree to be tagged. It is NOT green today: 6 pre-existing documents lack the header (measured 2026-12-18 at commit `2247bfa1`, `cm_doc_revision_header_present.sh --root <clone>` exit 1; `docs/guides/d20_jail_and_verifier.md`, `docs/qa/kimi_live/STRUCTURAL_R1.md` to `STRUCTURAL_R4.md`, `docs/superpowers/plans/2026-12-07-v74-production-release.md`; neither plan file is listed). They are repaired by tracked item G14 (a pull request on this repository, allowed in W0) before the tag; until G14 lands this item stays open and BLOCKS the tag.
- [ ] each consumer: read-only inventory complete and recorded (status, `.gitmodules`, `helix-deps.yaml` present or absent, pin, delivery
  mode, install/update entry points, declared test commands). The inventory RECORDS the state; it does not require a tracked `helix-deps.yaml` or a wired project (those are 8.2).
- [ ] each consumer: S-FRESH, S-PIN, S-REUPDATE, S-DIRTY, S-OFFLINE, S-NOPOPPLER, S-NOBWRAP, S-AGENTLESS
  run in W0 against the candidate, in throwaway clones (the consumer's real pin is not moved), under the run mask of section 6.2, evidence stored
  in the raw evidence root and judged, using only the section 6.1 rows allowed in W0 with their authorisation recorded. S-NOPOPPLER
  is run and recorded; its verdict stays UNCONFIRMED until the operator restates the decision (G12(c)). For the tag gate an UNCONFIRMED S-NOPOPPLER with its record present is accepted (the scenario ran and what the tools did is recorded) and it satisfies no decision; the Phase 7 exit (section 10) does not accept it.
- [ ] each consumer: no secret in tree or history of a public repository (read-only credential scan of the throwaway clone with a control
  needle, §11.4.10, §11.4.303); a hit is a finding and, for a published value, an incident (§11.4.303(H)), not a tag precondition for this repository.

### 8.2 After the tag: release evidence and consumer changes (window W1)

Not a precondition of the tag. These close Phase 7 (section 10); every consumer-side change here is a pull request (row NA-09) against that consumer, because none is allowed in W0.

- [ ] release read-back: `git diff --name-only <evidence commit>..<tag>` lists only generated paths PLUS exactly the three files `CHANGELOG.md`, `CHANGELOG.html`, `CHANGELOG.pdf` for both evidence records (measured on both pre-tags, M-14: `CHANGELOG.html` and `CHANGELOG.pdf` do NOT match `GENERATED_PATH_RE`, so applying the engine's regular expression to the tagged commit FAILS by design; the engine applies it at step 4, before those files are committed), and the tag is on every upstream (rows NA-10).
- [ ] each consumer: the W0 scenarios repeated against the released tag by the W1 target rule of section 6.1, N of at least 3 identical.
- [ ] each consumer: its constitution pin equals the released tag commit (or a recorded reason), moved by a pull
  request and read back from the consumer's `main` on every upstream.
- [ ] each consumer: a tracked `helix-deps.yaml` listing the constitution and every own-org submodule
  (§11.4.31), and the scaffold verifier reports PASS for it.
- [ ] each consumer: all branches with unique commits have an open PR or a recorded exemption (§11.4.302).
- [ ] Naked But: wired (`helix-deps.yaml`, setup run, declared test commands) and its real artifact identified, or an operator decision to exclude it is recorded (section 10).
- [ ] the live suites, Firebase leg (section 11) and repository creation (section 13) that section 6.1 allows
  only in W1.


## 9. Blockers, owners, open gaps

| ID | Item | Owner | State |
| --- | --- | --- | --- |
| G1 | Naked But: path known; project looks unwired (no `helix-deps.yaml`, scripts or tests visible), delivery mode and artifact unknown | execution agent reads, operator confirms | OPEN, wiring item to file |
| G2 | Meaning of "LLM Catalog" | operator | CLOSED 2026-12-18: repo `/mnt/DATA1TB/projects/llm_catalog`, data dir `/mnt/DATA7TB/llm_catalog` |
| G3 | Working-tree status of LLM Catalog, Helix Terminator not measured (git status over 30 s) | execution agent | UNKNOWN until measured with a longer budget |
| G4 | Reviewer list of each consumer (delivery mode is PR, decided 2026-12-18) | execution agent reads, operator confirms | PARTLY CLOSED |
| G5 | mistborn.local reachability and the macOS userland differences (SSH key by variable name, no password) | operator | operator-attended; nothing recorded |
| G6 | Resume-plan items 2, 3 (pre-N grammar, S1) must land before the tag | parent track | open per CONTINUATION |
| G7 | Three earlier LLM Catalog findings (CWD-anchored evidence paths, doc reachability exit 3, §11.4.287 guard not registered) status unknown; the guard re-check gates every destructive scenario there | parent track | to be re-read from the tracker |
| G8 | Paid model budget and network for live model legs, tonight | operator | GRANTED 2026-12-18 for tonight, minimal and bounded; concrete caps are a recorded operator decision, not agent-chosen (section 12) |
| G9 | Any repository the fresh section 13 inventory shows absent: creation after that inventory (Naked But already exists, PRIVATE) | execution agent, operator confirms visibility | OPEN |
| G10 | Operator questions: (a) rotate the access credential for mistborn.local that was given in chat (not named here)? (b) record how a first baseline is accepted per product (§11.4.298(D)); (c) name Firebase Hosting as HOSTED-STATIC-FILES if used (§11.4.298(H)) | operator | OPEN |
| G11 | Operator decisions 2026-12-18 recorded: canonical constitution repository is `HelixDevelopment/constitution`; Firebase configuration and secrets live in two PRIVATE repositories per consumer under `vasic-digital`; Codeberg is removed everywhere | operator | CLOSED (recorded here; execution of the removals is separate work) |
| G12 | Operator decisions owed for the section 6.1 table: (a) authorise the network rows marked G12 in window W0 and in window W1, with their count and byte budgets and `--timeout`; (b) whether any model or provider window exists after the tag (row NA-15 has none); (c) restate the poppler decision for S-NOPOPPLER (two agent-memory entries read differently); (d) which reason code a missing-credential SKIP carries (see section 10 exit) | operator | OPEN, nothing runs on a G12 row until recorded |
| G13 | Owed tool items found by the round-3 and round-4 reviews, to be FILED as tracked items (§11.4.302; not fixed by this plan): `helix_work_dir.sh` resolves to a project-local path that is not git-ignored; `update.sh` creates a linked worktree under `${TMPDIR:-/tmp}` against §12.9(3); §11.4.289(E) cites `credentials_absent`, which is not in the §11.4.69 closed set; `update.sh --no-fetch` still runs `git submodule update --init` (line 1621; its help says "do not contact any remote"); `helix_work_report` loses `HELIX_WORK_SOURCE` because it calls `helix_work_dir` in a command substitution (prints `source : unknown`) | parent track | OPEN, to file |
| G14 | Six documents lack the §11.4.44 revision header and make the whole-tree gate FAIL (`cm_doc_revision_header_present.sh`, 6 missing, measured 2026-12-18 at `2247bfa1`): `docs/guides/d20_jail_and_verifier.md`, `docs/qa/kimi_live/STRUCTURAL_R1.md` to `STRUCTURAL_R4.md`, `docs/superpowers/plans/2026-12-07-v74-production-release.md`. Repair with the gate's own `--apply`, as a pull request on this repository; blocks the tag (section 8.1) until landed | parent track | OPEN, placeholder item `CON-PENDINGrevhdr6` to file (single-hyphen DB-canonical form; replaced by the allocator's id) |
| G15 | `CM-REPRO-FIRST-ANCHOR-WIRED` FAILS (2 of 175 checks, M-02): no exactly-one `OWED-GATE-174` row in the deferral ledger and the row names no CM gate; blocks S-FRESH exit 0 and the hook | parent track | OPEN, placeholder item `CON-PENDINGgate174` to file |
| G16 | `CM-STATE-FIELDS-ANCHOR-WIRED` FAILS (2 of 245 checks, M-02): the `OWED-GATE-179` row; same effect as G15 | parent track | OPEN, placeholder item `CON-PENDINGgate179` to file |
| G17 | `CM-FULL-SUITE-MANIFEST-COMPLETE` FAILS: 37 census files have no manifest row (M-02) | parent track | OPEN, placeholder item `CON-PENDINGmanifest37` to file |
| G18 | `CM-AGENT-EXTENSION-SURFACE-COMPLETE` FAILS under the mask with 7 A6 violations (M-02); whether it also fails on a real host with the mechanisms installed is UNMEASURED | parent track | OPEN, placeholder item `CON-PENDINGextsurface` to file |
| G19 | `CM-HELIX-DEPS-MANIFEST-PRESENT` is BLIND in a consumer whose root has no `helix-deps.yaml` (M-02, blind=13): each consumer needs the manifest (`verify_helix_deps_manifests.sh --scaffold`) before S-FRESH can pass there | each consumer track | OPEN, placeholder item `CON-PENDINGdepsmanifest` to file |
| G20 | The S-FRESH command of revision 7 (`--non-interactive --no-index`) is rejected by `setup.sh` legacy mode with exit 2 (M-04); the real flags are in M-02/M-03; bootstrap mode (`--bootstrap`) exits 5 offline because 12 mandatory nested submodules cannot be initialised (M-05) | plan owner (fixed here); tool owner for the bootstrap offline path | CLOSED for the plan, OPEN for the tool, placeholder item `CON-PENDINGbootoffline` to file |
| G21 | S-NOBWRAP: `test_d20_jail.py` without `bwrap` exits 2 `BLIND: bwrap not found` (M-12), not 77 as decided; owner chooses between changing the test and amending the decision (section 10 exit) | parent track + operator | OPEN, placeholder item `CON-PENDINGnobwrap` to file |
| G22 | The release engine cannot start while `helixconstitution-v74-pre-1` and `-pre-2` are the newest version tags: exit 2 `does not carry the prefix ... refusing to guess a version`, also with `--tag` (M-15). Needs the `-pre-N` grammar in the version derivation (resume-plan item 2, G6) or the tags removed by an operator decision | parent track | OPEN, placeholder item `CON-PENDINGpregrammar` to file |
| G23 | Hook step 5 runs `bash -n` on the Python file `scripts/hooks/guard-destructive-paths.py` and reports `SYNTAX ERROR` (reviewer finding O-1, reproduced in M-13); one of 6 errors the hook exits 1 on in an update that includes that file | parent track | OPEN, placeholder item `CON-PENDINGhookpy` to file |
| G24 | The release engine reads release tokens (`GITFLIC_TOKEN`, `GITVERSE_TOKEN`, `M3W_GITEA_TOKEN` and others) that the revision 7 mask did not unset (M-16); fixed in the mask of section 6.2 here; the engine's behaviour is unchanged | plan owner | CLOSED in this revision |
| G25 | `update.sh` live and `setup.sh --bootstrap` cannot complete offline: 14 own-org nested submodules (M-07) and 12 mandatory ones (M-05) have no local mirror; S-PIN live and S-REUPDATE are therefore measured as exit 1 with the parent updated; a scenario with local mirrors of every nested submodule is UNMEASURED | execution agent | OPEN, nothing runs until mirrors are set up or the operator accepts the measured result |
| G26 | UNMEASURED and therefore excluded from every gate: a real `release_all.sh --yes` run past step 3 (M-18), a blackholed-route offline case, S-AGENTLESS with an agent CLI present, an update with a rebase or merge in progress, `bwrap` positive control inside a measuring sandbox (M-12), the hook sweep (step 5e) enabled, `setup.sh --sync-upstreams=apply` reaching step 5 (section 16, addendum) | execution agent | OPEN, measured at execution time |

Before the tag (section 8.1) G15 to G19 and G22 to G23 must land: with them open, the engine's own first gate (pre-tag clean start of the engine, M-15) and the hook (M-02, M-13) fail. Their placeholder ids are replaced by the allocator's ids when filed. None of them is hidden or waived by this plan.

## 10. Sequencing and Phase 7 exit criteria

Order, consistent with the resume plan in `docs/CONTINUATION.md`:

1. Parent lands its tag blockers (G6) and a candidate commit exists on `main` on every upstream (optionally named
   by a `-pre-N` tag). In window W0 the consumers run the scenarios against that candidate (section 8.1,
   throwaway clones, section 6.1 rows). The operator runs the manual QA catalogue, then the tag
   `helixconstitution-v74` (production class) is cut by the release engine (row NA-20) on a commit that satisfies the section 8.1 rule (candidate and evidence commits are ancestors, only generated paths changed since). Evidence from W0 is valid for the tag
   gate under that rule; a `-pre-N` run on a commit with a non-generated change before the tagged commit is shakedown only. Everything consumer-side (wiring, pin moves, pull requests) comes after the tag, in 8.2.
2. Phase 7 round 1, window W1: LLM Catalog moved to the released v74 by the W1 target rule of section 6.1 (`update_constitution.sh --ref <tag>`; `update.sh` follows `main`), scenarios S-*, live suites. Helix
   Terminator in parallel (independent repositories; two agents at a time as a plan choice (§12 sets no number; the bounds of section 6 apply)).
3. Fix every finding at root cause in the owning repository (this constitution or the consumer), reproduce
   first, regression guard, independent review, PR, per-upstream read-back, then a new round.
4. Naked But joins after its wiring item (section 8.2, after the tag; it is not a tag precondition); mistborn.local run is optional and
   operator-attended.

Phase 7 loop exits when, for every consumer in section 2 that has a location:

- one full round in window W1 (all of section 3, all declared live suites) finishes with zero open findings, repeated
  N of at least 3 identical results; a round with any FAIL, BLIND or ERROR restarts the count;
- every fix is merged to `main` of its repository through the delivery mode and read back as present on
  every upstream (parity table, no `MIRROR-LAG`, no `UNREACHABLE`);
- every consumer's pin equals the released v74 commit (or a recorded reason), read back from the
  consumer's `main`;
- no scenario verdict is UNCONFIRMED: S-NOPOPPLER is decided (G12(c)) and re-run;
- SKIPs are only honest ones with a tracked item, none counted as a PASS: a closed-reason SKIP (§11.4.69), or a
  missing-credential SKIP that carries the marker `no-closed-set-code` and the variable name (§11.4.303(C): the closed
  set has no credential code) and is listed in the findings as a gap, not as coverage;
- no open item in the operator's tracker is owned by this plan; the findings list names each item id
  (§11.4.302(B));
- Naked But either completed the same round or the operator recorded a decision to exclude it. Until one
  of the two is recorded, the loop does NOT exit.

## 11. Firebase release plan (after the v74 tag)

Planned only; nothing is executed now and no Firebase command has been run. Every network call here is row NA-14 (window W1 only). Scope (operator answer):
LLM Catalog, Helix Terminator and Naked But. Each item below becomes a tracked item (§11.4.202) before it
is started.

- Variants: per app, a debug (dev) variant and a production (release) variant, each its own Firebase
  project or app registration as the operator confirms at execution time. Every service, API and app on
  every platform the consumer ships (platform list read from each consumer, not assumed).
- Creation: Firebase CLI only (row NA-14) (project, app registration, hosting or distribution targets), with a
  read-back of each created object (`firebase projects:list`, `apps:list`) as evidence. A command that
  fails is reported BLOCKED with its exact error; nothing is faked.
- Config and secrets: every generated config file and every secret lives ONLY in a PRIVATE nested git
  submodule per §11.4.303, two PRIVATE repositories per consumer (debug and production configuration, signing material and the FCM service account), nested as submodules, under the `vasic-digital` organisation (operator decision 2026-12-18; names decided at execution). Visibility of every
  upstream of that submodule is read back from the hosting platform (row NA-10) (1) before the submodule is first added,
  (2) before every push and (3) immediately after every push (§11.4.303(B)); only `PRIVATE` passes, and a
  non-`PRIVATE` reading after a push opens a §11.4.303(H) incident. Public repositories hold only the gitlink and the declaration. Absent submodule = every
  dependent build and release refuses, no fallback. Keys encrypted at rest; the passphrase is the operator's.
- Credentials: read by variable name only from the operator key file `api_keys.sh` in the home directory,
  inside a subshell (the one sanctioned read of the real home, §11.4.10, read pattern §11.4.279(E); section 6 forbids every other read); values never printed, logged, stored or committed. The Firebase CLI login state is
  the operator's.
- Invites: access invitations for every project and app go to the 5 addresses held by the operator in a
  PRIVATE store (§11.4.303); they are personal data and are never written in this plan, in any public
  repository, tracker, evidence file or log. The operator re-confirms the list and the role per address
  before any invite is sent.
- Gate: no release step runs before the consumer's §11.4.298 gate state is `RELEASABLE` and the v74 tag
  exists. Release evidence: per-variant build identity read back from Firebase, install and launch
  on a real target, machine verdict per section 5.
- First release: a product's first release has no baseline and stays `BLOCKED-NO-BASELINE` until the operator
  records how a first baseline is accepted (§11.4.298(D)); Firebase Hosting, if used, is the §11.4.298(H)
  HOSTED-STATIC-FILES class and needs a recorded operator decision naming it.
- Open: the Firebase project naming scheme, role per invitee, platforms per consumer, and whether the
  Firebase leg is a release channel or a distribution channel are UNDECIDED and are operator questions.

Honest boundary (§11.4.6): this plan states what to measure; it does not claim any consumer works with v74.

## 12. Live budget for tonight's real-provider legs

Operator decision 2026-12-18: live legs with real providers and the network are allowed TONIGHT, with
MINIMAL calls and a bounded budget. These legs are row NA-15 of section 6.1; the window below is W0 only, and no post-tag model window is granted (question G12(b)). The budget is consumer DATA (§11.4.35, §11.4.289(G)): every value
below is a placeholder to be filled in the consumer's tracked budget file BEFORE the first live call; a
leg whose row still holds a placeholder does not run (it is a SKIP, never a stub). No credential value is
written anywhere; each is referenced by variable name only and read in a subshell.

| Provider (placeholder) | Credential variable (name only) | Max calls per run | Max calls tonight | Smallest eligible tier (§11.4.301) | Token cap per call | Spend cap tonight |
| --- | --- | --- | --- | --- | --- | --- |
| `<provider-1>` | `<PROVIDER_1_API_KEY>` | `<N1>` | `<M1>` | cheap tier (for example a Flash-class model); never a Pro or `fable` tier | `<T1>` input / `<U1>` output | `<S1>` |
| `<provider-2>` | `<PROVIDER_2_API_KEY>` | `<N2>` | `<M2>` | cheap tier | `<T2>` / `<U2>` | `<S2>` |
| `<hosted-decision-endpoint>` | `<JEV_KEY_VARIABLE>` | `<N3>` | `<M3>` | cheapest eligible | `<T3>` / `<U3>` | `<S3>` |

Rules:

1. Cost tier: the default is the cheap tier. An expensive tier runs only if `HELIX_ALLOW_EXPENSIVE_MODELS`
   is exactly `1` (§11.4.301); this plan does not set it, and `fable` is never used.
2. One short prompt per proof; each call proves one property and its response ids (request id, model id as
   the provider reports it, usage) are recorded as live-evidence fields (§11.4.289(D)).
3. Abort rules (any one stops all live legs and records BLOCKED, never a stub): the per-run or per-night
   call cap is reached; the spend cap is reached or usage cannot be read back; two consecutive non-2xx
   answers from one provider; a quota or rate-limit signal; host load above the section 6 bound; the operator says stop. A missing credential variable is not an abort: that leg is an honest SKIP naming the variable only.
4. No retry loop: a failed call is recorded, and re-run only after a root-cause note (§11.4.292, §11.4.267).
5. Window: tonight only, from the start the operator names; legs run in the background (§11.4.89). The cap file is the one budget file of section 6.1 (operator-declared, refuse until declared).
6. Model-class legs additionally need a fresh `llmctl require-validated` PASS under `LLMCTL_VALIDATE_STRICT=1` where §11.4.277 applies.
7. The cap values are filled only by a recorded operator decision (§11.4.66). Sequencing: tonight's legs are in window W0; they count as candidate evidence only if they run against the candidate commit of section 6.1 (an ancestor of the tagged commit with only generated paths changed since, section 8.1); run earlier they are shakedown and prove nothing about v74. A provider-backed leg that has no window after the tag (row NA-15, W1) is a closed-reason SKIP with the §11.4.69 code `feature_disabled_by_config` and the leg named, listed as a gap in the findings, until G12(b) is decided; it is not the missing-credential SKIP, which needs a credential variable that is absent.
8. The budget file path, its values and the actual calls made are recorded in the consumer's evidence
   directory; a run that exceeds a cap is a defect, not a footnote.

## 13. Repository inventory and creation rules

Operator decision 2026-12-18: missing repositories are created ONLY after a recorded, read-only
inventory. The inventory of the existence and visibility of every upstream URL the production plans
reference was produced read-only (outside this repository) in the production plans' `repos/` directory
(`exist.txt`, `urls.txt`, `vis.txt`); those files are not landed and their sha256 and time are not recorded here, so the
measured visibility below is UNCONFIRMED until the fresh inventory of rule 1 records path, sha256 and time (§11.4.262). Measured there for the plan's own repositories: `HelixDevelopment/constitution` (the canonical constitution repository, operator decision 2026-12-18),
`HelixDevelopment/terminator` and `<owner>/llm_catalog` exist and are public; `<owner>/naked_but`
exists and is PRIVATE.

Rules for creation (executed in a later, authorised step, window W1; nothing is created by this document; the network actions are rows NA-10, NA-11 and NA-12 of section 6.1):

1. Re-run the inventory immediately before creating anything, read-only, and record its output (path,
   sha256, time) as evidence; create only what the fresh inventory shows absent.
2. Visibility: anything that holds or will hold sensitive data is created PRIVATE (§11.4.303): Firebase
   configuration and secrets submodules, key material, personal data, security-fix work before
   disclosure. A repository that is only code meant to be public may be public, decided per repository
   by the operator; when in doubt it is PRIVATE.
3. Read the visibility back from the hosting platform after creation, before a private submodule is first added, before every push and immediately after every push (§11.4.303(B)); only the intended value passes.
4. Every created repository gets its upstream set recorded, a first push by fast-forward (never force),
   per-upstream read-back (§11.4.299), PR-mode configuration (§11.4.297) and a tracked
   `helix-deps.yaml` where it is a consumer or submodule (§11.4.31).
5. A creation that fails (permission, name taken, rate limit) is reported BLOCKED with the exact error.

## 14. Cross-reference to the production plans

The production plans of 2026-12-18 live outside this repository at
`/mnt/DATA7TB/claude-tmp/plans/prod_plan_2026_12_18/` and are NOT landed here. They are described, not
linked, until they are landed; if they are landed later, link them by relative path from this file and
re-run the reachability gate. Their content, summarised:

- `01_inventory.md`: current state of each project. `02_gap_analysis.md`: closed gap list against
  §11.4.260, .259, .246, .108, .185, .236 and .298. `03_release_plans.md`: phased plans, tasks,
  dependencies, test types, release gates and live legs for LLM Catalog (milestones M0 to M4, about
  five weeks), Helix Terminator (M0 to M5, about twelve weeks) and Naked But as a live consumer, plus
  cross-project sequencing. `04_web_research.md`: research round with URLs, confidence and UNCONFIRMED
  flags. `05_constitution_shortcomings.md`: candidate Constitution items. `06_risks.md`: top ten risks.
- How this plan relates: this document is the consumer-side live-test plan for the v74 Constitution;
  the production plans are the per-product release plans. Their live legs are bounded by section 12 here.
  Their ids are `CON-PENDING-*` placeholders until tracked items exist (§11.4.202).

## 15. Revision log

| Rev | Date | Change |
| --- | --- | --- |
| 1 | 2026-12-18 | first plan |
| 2 | 2026-12-18 | Naked But path, Firebase release plan, no-bwrap SKIP |
| 3 | 2026-12-18 | operator answers: repo paths, live budget section 12, PR mode and repo-creation rules section 13, pdftotext setup-only, no-bwrap exit 77, production-plans cross-reference section 14 |
| 4 | 2026-12-18 | applies the independent review of revision 3: invite addresses and account handle removed (referenced as a private store), HOME handling per §11.4.287, no clone in scratch, manifest has no network column, evidence masking and scan rule, three-point visibility read-back, third earlier LLM Catalog defect, live-record fields, first-baseline and HOSTED-STATIC questions, delivery-config first step, operator decisions recorded |
| 5 | 2026-12-18 | applies review round 2 of revision 4: scoped network legs N1-N5, work-data location on every host, storage budget rule, separate scan-needle file, mask token `<USER>`, real commit time |
| 6 | 2026-12-18 | structural replacement after review round 3 (R5-1 to R5-10): one network action table (section 6.1) with windows W0 and W1, authorisation and offline alternative per row, replaces the prose rules; tag gate split into 8.1 (candidate evidence) and 8.2 (release evidence); explicit `HELIX_WORK_DIR` with recorded report; `TMPDIR` for `update.sh`; `insteadOf` no longer paired with `--no-fetch`; S-DIRTY and S-OFFLINE oracles match the tools' real output; S-NOPOPPLER marked UNCONFIRMED; missing-credential SKIP marker; questions G12, owed items G13 |
| 7 | 2026-12-18 | applies review round 4 of revision 6 (R6-1 to R6-5), the last round of the budget: tag gate restated in the release engine's form (ancestor plus generated paths, no tree-hash rule) with all consumer-side changes after the tag and the six revision-header failures owned (G14); W1 target rule derived from the code; network table rebuilt mechanically (appendix A) with hook-fired, indexing and release-engine rows NA-16 to NA-20; run mask (section 6.2); one-level submodule init; `--no-index`; `helix_work_dir` called first; nits R6-5; owed tool defects listed in G13 |
| 8 | 2026-12-18 | structural replacement after review round 5 of revision 7 (R7-1 to R7-5, N-1, O-1): method change, every normative oracle now has a MEASURED row (section 6.3, M-00 to M-20) or is marked UNCONFIRMED and excluded from gates; S-FRESH, S-PIN, S-REUPDATE stated as measured exit 1 with the failing gates owned (G15 to G25), not 0; S-DIRTY, S-OFFLINE, S-NOPOPPLER, S-NOBWRAP measured; tag gate delegated to the engine's own check (8.1, M-14 to M-17) with line 1703 cited as the fallback `git tag`; no-Jev oracle replaced by a measured one (no outbound request under `--unshare-net`, absence of Jev calls); upstream-sync row NA-21; mask extended with release token names and `CONSTITUTION_RULES_SWEEP=off`; hook steps listed in measured execution order (appendix A); `Last modified` equals the commit time |

## 16. Appendix A — mechanical derivation of the network table

Run 2026-12-18 in the worktree of this revision, tree of commit `2247bfa1`, from the repository root, with `HOME` set to a throwaway directory. Pattern (`PAT`, extended regular expression, applied to each file with comment lines removed by `grep -vE '^\s*#'`):

```
(^|[^a-zA-Z_-])(curl|wget|ssh|scp|rsync|ls-remote|fetch|clone|pull|push|submodule (update|add)|claude plugin|pi install|npm install|pip install|docker pull|podman pull|gh |glab )
```

Command per file: `grep -vE '^\s*#' <file> | grep -cE "$PAT"`. Counts of non-comment hits, measured:

| File | Hits | File | Hits |
| --- | --- | --- | --- |
| `scripts/setup.sh` | 31 | `scripts/jev/bootstrap.sh` | 20 |
| `scripts/update.sh` | 22 | `scripts/sync/sync_step_lib.sh` | 1 |
| `scripts/post_update_hook.sh` | 9 | `scripts/sync/sync_all_upstreams.sh` | 0 (front end of `sync_all_upstreams.py`) |
| `scripts/release/release_all.sh` | 47 | `scripts/deepwiki/deepwiki.sh` | 0 (front end of `deepwiki.py`; `urlopen` hit, line 670) |
| `scripts/release/tag_and_release.sh` | 56 | `scripts/codegraph/codegraph_safe.sh`, `scripts/verify-all-constitution-rules.sh`, `scripts/lib/helix_work_dir.sh`, `scripts/agent_extensions/install_agent_extensions.sh` | 0 |
| `scripts/install_cli_agent_plugins.sh` | 10 | `scripts/agent_extensions/install_pi_required_packages.sh` | 1 |

Control needles, through the identical command: positive, a line `a git ls-remote b` matches (count 1); negative, a line `plain text only` does not (count 0); in-tree positive, `claude plugin marketplace add` is found 3 times in `scripts/install_cli_agent_plugins.sh` (the call and two warning texts). The needles run in the same shell as the scans, so a broken pattern or a blind pipeline shows as a failed needle.

Reachability from each hit to a row was read by hand: hits of `setup.sh` give NA-01 to NA-03, NA-19 and the hook run; hits of `update.sh` give NA-02 and NA-04; `post_update_hook.sh` and its helpers give NA-06 (step 4b, 4g), NA-16 (4e), NA-17 (5c, 5d) and NA-18 (5e); `release_all.sh` and `tag_and_release.sh` give NA-20. Gate scripts: `grep -lE "$PAT" scripts/gates/*.sh scripts/verify-all-constitution-rules.sh` lists 24 files, of which one runs a remote command outside text (`cm_gitlink_on_remote.sh`, `--online` only, line 75); the others quote the tokens in text or fixtures.

Honest boundary (§11.4.6). The scan finds textual tokens. It cannot see a command assembled in a variable, a call made through a Python or Go helper whose source was not scanned (only `deepwiki.py`, `scripts/sync/robustness_checks.py` and the `scripts/jev` Python files were searched for `urllib`, `requests.`, `http.client`, `socket.` and `urlopen`; `deepwiki.py` is the one runtime hit), or a network use inside an external CLI (`claude plugin`, `lumen`, `firebase`, `gh`): those are marked UNCONFIRMED in the rows. A row can therefore be missing; the class check of section 6.1 (a new action is a row first) covers that, and each run's evidence under the NA-05 form shows an undiscovered call as a failure.

### 16.1 Addendum for revision 8 — independent derivation, hook steps scanned, reconciliation

Independent method (second derivation of the network table, by RUNNING instead of reading): each entry point was run in a throwaway clone (`git clone --no-local`, origin removed) under `bwrap --unshare-net` with `strace -f -e trace=connect` and logging shims for the network tools (section 6.3, M-00; rows M-02, M-05 to M-10, M-21, M-22). Control needles: the sandbox denies the network (`/dev/tcp`, curl exit 6, urllib ENETUNREACH); the strace instrument sees connects (M-05: 96 resolver connects) while the same command class in M-02 sees 0 (so the 0 of M-21 and M-22 is not an instrument that is blind); the shims are on `PATH` first (the shim log of M-05 and M-07 shows 24 and 28 `ssh` calls, which the grep table already lists as NA-02 submodule init over ssh URLs).

Reconciliation with section 6.1: every network-capable tool that the runs invoked is a tool already listed (git, and ssh through `git submodule update` = NA-02). No tool was invoked that has no row. Rows that the runs did NOT reach remain GREP-DERIVED ONLY and are UNCONFIRMED by execution: NA-01 remote clone (local source used), NA-04 and NA-10 fetch and push legs, NA-15, the Jev probe of NA-16 (needs a real key), NA-17 to NA-19, and NA-21 (installer step 5, not reached in mode "all": M-21). The independent derivation therefore confirms the absence of rows missing from the table for the code it executed and says nothing for the rest.

Hook steps scanned in revision 8, in MEASURED execution order (M-13; the order differs from the numbering): 1, 5b, 5e, 5c, 5d, 4f, then, only when the update changed files, 2, 2b, 3, 4, 4b, 4c, 4d, 4g, 4e, 5; with zero changed files only 1, 5b, 5e, 5c, 5d, 4f and 4g ran (M-02). Step 6 exists in the source (line 1570) and was not seen in any run: UNCONFIRMED. Source start lines: 1 at 264, 2 at 407, 2b at 470, 3 at 499, 4 at 608, 4b at 760, 4f at 833, 4c at 889, 4d at 941, 4g at 982, 4e at 1043, 5 at 1201, 5b at 1296, 5c at 1373, 5d at 1402, 5e at 1484, 6 at 1570 (all in `scripts/post_update_hook.sh`). Static non-comment hits of the revision 7 pattern per step, in the hook's own text (M-20): step 4: 1; 4e: 2; 5c: 3; 6: 3; steps 1, 2, 2b, 3, 4b, 4c, 4d, 4f, 4g, 5, 5b, 5d, 5e: 0 (their network use, if any, is inside the scripts they call and is covered by the file table above). Control needles of that census: a line holding `ls-remote` counts 1, plain text counts 0.

Honest boundary of the addendum: the runs were offline, on a loaded shared host, with the sweep disabled in mask mode; a real `release_all.sh --yes` past step 3, the sweep, a Jev probe with a real key and the upstream sync are not measured (G26).

# Live testing plan — v74 Constitution against four consumers

**Revision:** 2
**Last modified:** 2026-12-18T12:40:00Z

Status: PLAN ONLY. Nothing in this document has been run; no result is claimed (§11.4.6). It was written
by reading, without running any consumer's suite or script. Roadmap-Item: CON-PENDING-LIVE-TEST-PLAN.
Sibling documents: [v74 manual QA catalogue](v74_manual_qa_catalogue.md) (the operator's §11.4.185 pass,
run on this repository) and [live power validation](live_power_v74.0/README.md) (an earlier run against
the LLM Catalog). This plan is the consumer-side counterpart: it says what to run in each consumer, in
what order and what counts as done.

## Table of contents

1. [Scope, rules and what is read-only](#1-scope-rules-and-what-is-read-only)
2. [Consumer inventory (measured by reading)](#2-consumer-inventory-measured-by-reading)
3. [Scenarios to run in every consumer](#3-scenarios-to-run-in-every-consumer)
4. [Per-consumer plan](#4-per-consumer-plan)
5. [Live suites, evidence and determinism](#5-live-suites-evidence-and-determinism)
6. [Hermetic limits and host safety](#6-hermetic-limits-and-host-safety)
7. [PR path to main per repository](#7-pr-path-to-main-per-repository)
8. [Pre-flight checklist before the v74 tag](#8-pre-flight-checklist-before-the-v74-tag)
9. [Blockers, owners, open gaps](#9-blockers-owners-open-gaps)
10. [Sequencing and Phase 7 exit criteria](#10-sequencing-and-phase-7-exit-criteria)
11. [Firebase release plan (after the v74 tag)](#11-firebase-release-plan-after-the-v74-tag)

## 1. Scope, rules and what is read-only

- Governing rules: §11.4.27 / §11.4.169 (test-type breadth, real artifact), §11.4.289 (no stubs, mocks or
  fixture servers as evidence; a missing real dependency is an honest SKIP), §11.4.262 (machine-created
  evidence), §11.4.50 (N of at least 3 identical results), §11.4.108 (clean-target runtime signature),
  §11.4.185 (manual QA is the final human gate), §11.4.297 / §11.4.299 (PR delivery, parity on every
  upstream), §11.4.288 (all work lands on `main`), §11.4.113 (never force-push), §11.4.10 (no secret is
  ever written; reference by variable name only), §12 (host safety).
- This plan was produced read-only against all consumers. Execution of the plan is a later, separately
  authorised step; each consumer's own rules (its CLAUDE.md, its delivery mode) apply there.
- The local account name is written `<U>`. No credential value appears anywhere in this plan.

## 2. Consumer inventory (measured by reading)

Measured 2026-12-18 with read-only git and `ls`. `git status` on the two large consumers exceeded a 30
second budget and was NOT obtained; their dirty state is UNKNOWN until measured with a longer budget
(the first execution step, section 4).

| # | Consumer | Location | Git repository | HEAD (read) | Constitution pin (read) | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | This parent project | `/home/<U>/Projects/constitution` | yes, upstream `HelixDevelopment/constitution` | `289c137b` on `main` (tree clean at session start) | it IS the constitution; tag candidate `helixconstitution-v74`, latest tag `helixconstitution-v74-pre-2` (commit `69c3ac75`) | `scripts/setup.sh`, `scripts/update.sh`, `scripts/post_update_hook.sh`, `scripts/install.sh` exist |
| 2 | LLM Catalog | `/mnt/DATA1TB/projects/llm_catalog` | yes, remote `milos85vasic/llm_catalog` (read) | `51b57b2` (2026-12-06) | gitlink `d24ed403e6d4` at `submodules/constitution` | Found by reading the earlier record `live_power_v74.0/README.md`, then confirmed to exist. See below for what was NOT found. |
| 3 | Helix Terminator | `/mnt/DATA7TB/projects/helix_terminator` | yes, remote `HelixDevelopment/terminator` | `19fe5a7` (2026-11-13) | gitlink `25cd3fd1` at `constitution` (legacy layout, not `submodules/constitution`) | 10 submodules; tracked `helix-deps.yaml`; `scripts/setup-dev.sh`, `scripts/install_git_hooks.sh`, `scripts/testing/`, `tests/`, `test/`; `upstreams/` present |
| 4 | Naked But | `/mnt/DATA1TB/projects/naked_but` (path given by the operator) | yes, remote `milos85vasic/naked_but`, branch `main` | `b889c86` (2026-12-02) | gitlink `2c0b3ad1` at `submodules/constitution` | Visible top level holds only `submodules/` (2 submodules). No `helix-deps.yaml`, no `scripts/`, no Firebase config found. Working-tree status not measured. |
| 5 | mistborn.local (optional external macOS host) | network host | n/a | n/a | n/a | Operator-attended. Credentials never written; SSH keys referenced by variable name only. |

LLM Catalog discovery, stated precisely: `/mnt/DATA7TB/llm_catalog` is a DATA directory (subdirectories
`assets`, `backups`, `data`, `gocache`, `logs`, `tmp`, plus `openapi.yaml.bak`) with no `.git`. The
directory `/home/<U>/Documents/llm_catalog_project` holds only a `logo` directory and no `.git`. The
repository is `/mnt/DATA1TB/projects/llm_catalog` (DATA1TB, not DATA7TB). Whether `/mnt/DATA7TB/llm_catalog`
is that repository's runtime data directory is UNCONFIRMED (the layout suggests it; no file read proves
it). Other repositories seen but NOT assumed to be the LLM Catalog: `/mnt/DATA7TB/projects/catalogizer`
(remote `vasic-digital/catalogizer`, 70 submodules, gitlink `1dfbb4d1` at `constitution`) and
`/mnt/DATA7TB/projects/llms_verifier`. The operator should confirm which repository the phrase "LLM
Catalog" names before Phase 7; this plan assumes the DATA1TB repository because the v74 live-power run
already used it.

## 3. Scenarios to run in every consumer

Run each scenario in a scratch clone or a fake `HOME` (section 6), never in the consumer's live
checkout. Every scenario writes a machine verdict file (§11.4.115(F) shape) and is repeated N of at
least 3 times (§11.4.50).

| ID | Scenario | What is asserted |
| --- | --- | --- |
| S-FRESH | Fresh clone of the consumer, recursive submodule init, `scripts/setup.sh --project-root <clone>` then `--check-only` | exits 0; the pin read back equals the declared pin; hooks installed where git really reads them; second run is a byte-stable no-op |
| S-PIN | Existing pin, `scripts/update.sh --root <constitution path>` (with `--dry-run` first) | dry run changes nothing (tree hash before = after); live run moves only by fast-forward or verified rebase; snapshot file written (mode 0600); post-update hook runs once |
| S-REUPDATE | Run the update a second time | no change, no stash, exit 0 (idempotent) |
| S-DIRTY | Dirty tracked tree plus an untracked file the update would overwrite; an operation in progress (rebase/merge) | update refuses or skips with the documented reason, user changes preserved byte-identical |
| S-OFFLINE | Network removed (no route / fetch timeout) | every fetch times out within `--timeout`, result is reported as BLOCKED or UNREACHABLE, never a PASS; no partial state |
| S-NOPOPPLER | `poppler` tools hidden from `PATH` | the export or PDF step reports an honest SKIP with a closed reason code, not a PASS |
| S-NOBWRAP | `bwrap` hidden from `PATH` | tests that need the userns containment SKIP with reason `topology_unsupported` and exit 77 (operator decision 2026-12-18); never PASS, never run unsandboxed |
| S-AGENTLESS | Fake `HOME`, no real claude, kimi, pi or opencode on `PATH` | per-agent wiring reports `unsupported` or SKIP; nothing in the real `~/.claude*`, `~/.pi`, `~/.kimi`, `~/.config/opencode` is touched |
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
  `jev_live`, `helixqa`, `challenges`, `gates`. Which of these need network or a model is declared in the
  manifest; the ones that do run only in the approved window (section 6).
- Manual: the operator runs `docs/qa/v74_manual_qa_catalogue.md` and returns its result form (§11.4.185).
- Wired before the tag: see section 8.

### 4.2 Consumer 2 — LLM Catalog (`/mnt/DATA1TB/projects/llm_catalog`)

- Read at the start of execution (not done in this planning pass): `git status` with a 5 minute budget,
  `.gitmodules`, `helix-deps.yaml`, its `CLAUDE.md`, its delivery mode (§11.4.297 `pr` or `direct`), its
  install or update entry points and its test commands.
- Known from the earlier record (`live_power_v74.0/README.md`): Go and Python, own build, constitution at
  `submodules/constitution` (pin `d24ed403e6d4` now; the earlier run used `52248269f22d`), 616 tracked
  workable items. Three defects from that run must be re-checked as FIXED, not assumed: tracker validation
  anchoring evidence paths to the CWD instead of the DB root (173 false violations), and the doc
  reachability gate failing with exit 3 in a consumer. Their current status must be read from the
  tracker before the run.
- Scenarios: S-FRESH through S-AGENTLESS, plus the Phase 7 loop (section 10). The consumer's own live
  suites run against its real binary and real services (its data directory is runtime data; use a COPY or a
  scratch data directory, never the live one, §9.2).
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
  require real containers (rootless, via the containers submodule, §11.4.76 / §11.4.161). A service that
  cannot start on this host is a recorded SKIP with the blocker, never a mock.
- The "full installation and update of the Constitution submodule" the operator asked for = S-FRESH plus
  S-PIN plus S-REUPDATE here, with evidence per section 5.

### 4.4 Consumer 4 — Naked But (`/mnt/DATA1TB/projects/naked_but`)

- Measured by reading: git repository on `main`, HEAD `b889c86` (2026-12-02), remote `milos85vasic/naked_but`,
  two submodules, constitution gitlink `2c0b3ad1` at `submodules/constitution`. The top level shows only
  `submodules/`: no `helix-deps.yaml` (§11.4.31 requires one in every own-org repository), no `scripts/`,
  no `firebase.json` or `.firebaserc`. Whether hidden files (`CLAUDE.md`, `.gitignore`) exist, whether
  the tree is dirty and what the project builds are UNKNOWN until the execution step reads them.
- Because it has no visible build, tests or install scripts, its first work is wiring (a tracked item):
  `helix-deps.yaml` scaffold and validation, `setup.sh` run, declared test commands. Live suites cannot be
  planned further until the project's real artifact is identified; that is a recorded gap, not a guess.
- Scenarios: S-FRESH through S-AGENTLESS apply to the constitution install; the project's own live suites
  are defined after the wiring item.
- It blocks the Phase 7 exit until done or excluded by a recorded operator decision.

### 4.5 External macOS host mistborn.local (optional, operator-attended)

- Purpose: prove the installers on macOS (BSD userland: no GNU `readlink -m`, `timeout`, `stat -c`).
- Access by SSH key only; the key path is read from `MISTBORN_SSH_KEY` and the user from
  `MISTBORN_SSH_USER`; neither value is ever written to a file, log or evidence record. The operator starts
  the session; an agent does not hold the key.
- Scenarios: S-FRESH, S-PIN, S-NOPOPPLER (poppler absent on a stock macOS) in a scratch directory on the
  host; no change outside it; the host is not rebooted or suspended (§12). Host unreachable = recorded
  `topology_unsupported` or `hardware_not_present` SKIP, never a pass.

## 5. Live suites, evidence and determinism

- Real artifact only (§11.4.289). Doubles are legal only in unit tests and in tests of a gate's own logic.
  A live-labelled record carries: artifact fingerprint read from the target, endpoint identity actually
  reached, producing command, timestamp. A record that cannot show these is UNIT-CLASS and cannot satisfy
  a release seam.
- Per scenario and per suite, evidence files: command line, exit status captured on its own line
  (§11.4.273(g)), stdout/stderr, `git status --porcelain` before and after, tree hash before and after,
  sha256 of every evidence file, and a machine verdict JSON. Evidence goes to a per-consumer directory under
  `docs/qa/live_v74/<consumer>/` of the consumer's own repository (path DATA, §11.4.35).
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

- Fake `HOME` for every run: `HOME=$(mktemp -d)` created outside any checkout; the real home, `~/.claude*`,
  `~/.pi`, `~/.kimi`, `~/.config/opencode` and the operator's `settings.json` files are never read for
  values or written.
- No real claude, kimi, pi or opencode is started; per-agent live checks are the operator's own steps
  (catalogue section 4a). Model calls need a recorded, bounded budget and the operator's decision.
- Network: none outside an approved window the operator names. Offline scenarios cut it for real (a real
  network namespace or a blackholed route), never a mocked fetch.
- Host safety (§12): load average below 25 (stricter if the operator says so) checked before starting each
  scenario and every 60 seconds during long ones; memory under the 60 percent ceiling (§12.6); thread and
  process headroom (§12.12); free disk above the declared floor on the receiving volume (§12.9); the
  suite runs in the background with no synchronous call over about 5 minutes (§11.4.89(G)); no
  suspend, reboot or poweroff ever. Scratch lives on `/mnt/DATA7TB/claude-tmp`, with a byte budget, and no
  `git clone` inside a scratch area unless it is the scenario's own throwaway clone on the sanctioned work volume.
- Destructive paths: only `safe_rm_rf` or `${VAR:?}`-guarded deletes inside a created sandbox (§11.4.287).
- Only processes started by the run are signalled, by pid; never `kill -1` or a pgid of 1 or less
  (§11.4.263).

## 7. PR path to main per repository

Per the consumer's recorded delivery mode. For repositories declaring `pr` (§11.4.297): one task branch
per task id, one pull request, reviewers read back from the platform, independent GO on the exact head
(§11.4.209 substrate), landing as a MERGE COMMIT whose second parent is the reviewed head (never squash or
rebase), branch retired only after its head is on `main` on every upstream. Where a consumer declares
`direct`, §11.4.288 applies as written. In both cases:

1. Submodule first (its own PR, its `main` pushed to every upstream and read back with
   `git ls-remote`), then the parent pointer bump with a mirror-parity table (§11.4.299, §11.4.297(F)).
2. Per-upstream read-back after every landing; `scripts/sync/verify_upstream_parity.sh` (exit 0 current, 1
   behind, 2 cannot determine and never a pass) and `scripts/sync/verify_unmerged_have_prs.sh` (§11.4.302).
3. No force-push anywhere (§11.4.113); a blocked push is reported BLOCKED with the exact error.
4. Repositories in play: this constitution (`HelixDevelopment/constitution`), LLM Catalog
   (`milos85vasic/llm_catalog`, delivery mode UNKNOWN until read), Helix Terminator
   (`HelixDevelopment/terminator`, delivery mode UNKNOWN until read), Naked But (UNKNOWN).
   Reviewer accounts are consumer DATA read from each consumer's configuration, not named here.

## 8. Pre-flight checklist before the v74 tag

Each consumer must show, with evidence, before the tag `helixconstitution-v74` is cut. Items marked
"parent" are owned by this repository.

- [ ] parent: `-pre-N` release grammar landed (resume plan item 2); S1 retest-evidence landed (item 3).
- [ ] parent: §11.4.40 full-suite retest GREEN on the candidate fingerprint, deterministic, verdict
  coverage complete (no registered topology-present guard without a verdict, §11.4.135).
- [ ] parent: §11.4.185 manual QA result form returned by the operator and the confirmation record written
  by a human.
- [ ] parent: `docs/README.md` links this plan (done by this change) and the reachability and revision
  header gates are green.
- [ ] each consumer: read-only inventory complete (status, `.gitmodules`, `helix-deps.yaml`, pin, delivery
  mode, install/update entry points, declared test commands).
- [ ] each consumer: a tracked `helix-deps.yaml` listing the constitution and every own-org submodule
  (§11.4.31), and the scaffold verifier reports PASS for it.
- [ ] each consumer: its constitution pin is the commit that will be tagged or a recorded, intentional
  older pin with the reason.
- [ ] each consumer: S-FRESH, S-PIN, S-REUPDATE, S-DIRTY, S-OFFLINE, S-NOPOPPLER, S-NOBWRAP, S-AGENTLESS
  evidence stored and judged.
- [ ] each consumer: no secret in tree or history of a public repository (credential scan with a control
  needle, §11.4.10, §11.4.303).
- [ ] each consumer: all branches with unique commits have an open PR or a recorded exemption (§11.4.302).
- [ ] Naked But: wired (`helix-deps.yaml`, setup run, declared test commands) and its real artifact identified.

## 9. Blockers, owners, open gaps

| ID | Item | Owner | State |
| --- | --- | --- | --- |
| G1 | Naked But: path known; project looks unwired (no `helix-deps.yaml`, scripts or tests visible), delivery mode and artifact unknown | execution agent reads, operator confirms | OPEN, wiring item to file |
| G2 | Meaning of "LLM Catalog": DATA1TB repository vs `/mnt/DATA7TB/llm_catalog` data directory vs another repo | operator | UNCONFIRMED; plan assumes `/mnt/DATA1TB/projects/llm_catalog` |
| G3 | Working-tree status of LLM Catalog, Helix Terminator, catalogizer not measured (git status over 30 s) | execution agent | UNKNOWN until measured with a longer budget |
| G4 | Delivery mode (`pr` or `direct`) and reviewer list of each consumer | execution agent reads, operator confirms | UNKNOWN |
| G5 | mistborn.local credentials, reachability and the macOS userland differences | operator | operator-attended; nothing recorded |
| G6 | Resume-plan items 2, 3 (pre-N grammar, S1) must land before the tag | parent track | open per CONTINUATION |
| G7 | Earlier LLM Catalog findings (CWD-anchored evidence paths, doc reachability exit 3) status unknown | parent track | to be re-read from the tracker |
| G8 | Network window and any paid model budget for live legs | operator | not granted |

## 10. Sequencing and Phase 7 exit criteria

Order, consistent with the resume plan in `docs/CONTINUATION.md`:

1. Parent lands its tag blockers (G6), then the operator runs the manual QA catalogue, then the tag
   `helixconstitution-v74` (production class) is cut. Nothing in sections 3 and 4 gates on the tag EXCEPT
   that the consumer runs against the released tag, so consumer runs start from the tag. A dry rehearsal
   against `-pre-N` tags is permitted earlier for scenario shakedown and proves nothing about v74.
2. Phase 7 round 1: LLM Catalog `update.sh` from the released v74, scenarios S-*, live suites. Helix
   Terminator in parallel (independent repositories; only two agents at a time under the §12 bounds).
3. Fix every finding at root cause in the owning repository (this constitution or the consumer), reproduce
   first, regression guard, independent review, PR, per-upstream read-back, then a new round.
4. Naked But joins after its wiring item; mistborn.local run is optional and
   operator-attended.

Phase 7 loop exits when, for every consumer in section 2 that has a location:

- one full round (all of section 3, all declared live suites) finishes with zero open findings, repeated
  N of at least 3 identical results; a round with any FAIL, BLIND or ERROR restarts the count;
- every fix is merged to `main` of its repository through the delivery mode and read back as present on
  every upstream (parity table, no `MIRROR-LAG`, no `UNREACHABLE`);
- every consumer's pin equals the released v74 commit (or a recorded reason), read back from the
  consumer's `main`;
- SKIPs are only honest, closed-reason ones (§11.4.69) with a tracked item, none counted as a PASS;
- no open item in the operator's tracker is owned by this plan; the findings list names each item id
  (§11.4.302(B));
- Naked But either completed the same round or the operator recorded a decision to exclude it. Until one
  of the two is recorded, the loop does NOT exit.

## 11. Firebase release plan (after the v74 tag)

Planned only; nothing is executed now and no Firebase command has been run. Scope (operator answer):
LLM Catalog, Helix Terminator and Naked But. Each item below becomes a tracked item (§11.4.202) before it
is started.

- Variants: per app, a debug (dev) variant and a production (release) variant, each its own Firebase
  project or app registration as the operator confirms at execution time. Every service, API and app on
  every platform the consumer ships (platform list read from each consumer, not assumed).
- Creation: Firebase CLI only (project, app registration, hosting or distribution targets), with a
  read-back of each created object (`firebase projects:list`, `apps:list`) as evidence. A command that
  fails is reported BLOCKED with its exact error; nothing is faked.
- Config and secrets: every generated config file and every secret lives ONLY in a PRIVATE nested git
  submodule per §11.4.303, one per consumer (own-org, name decided by the operator). Visibility of every
  upstream of that submodule is read back from the hosting platform before every push; only `PRIVATE`
  passes. Public repositories hold only the gitlink and the declaration. Absent submodule = every
  dependent build and release refuses, no fallback. Keys encrypted at rest; the passphrase is the operator's.
- Credentials: read by variable name only from the operator key file `api_keys.sh` in the home directory,
  inside a subshell; values never printed, logged, stored or committed. The Firebase CLI login state is
  the operator's.
- Invites: access invitations for every project and app to the five addresses the operator listed
  (`milos85vasic@gmail.com`, `i@mvasic.ru`, `smtnkv@gmail.com`, `milos85vasic.2nd@gmail.com`,
  `milos85vasic.3rd@gmail.com`). They are recorded here as DATA TO BE CONFIRMED at execution time; the
  operator re-confirms the list and the role per address before any invite is sent. They are personal
  data: they must not be copied into any public repository, tracker or evidence file beyond this plan.
- Gate: no release step runs before the consumer's §11.4.298 gate state is `RELEASABLE` and the v74 tag
  exists. Release evidence: per-variant build identity read back from Firebase, install and launch
  on a real target, machine verdict per §5.
- Open: the Firebase project naming scheme, role per invitee, platforms per consumer, and whether the
  Firebase leg is a release channel or a distribution channel are UNDECIDED and are operator questions.

Honest boundary (§11.4.6): this plan states what to measure; it does not claim any consumer works with v74.

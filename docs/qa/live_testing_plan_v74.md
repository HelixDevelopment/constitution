# Live testing plan — v74 Constitution against four consumers

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T20:28:35Z |
| Status | plan only, nothing run |

Status: PLAN ONLY. Nothing in this document has been run; no result is claimed (§11.4.6). It was written
by reading, without running any consumer's suite or script. Tracked under the placeholder id CON-PENDING-LIVE-TEST-PLAN (commit trailer; to be replaced when the id allocator lands, §11.4.302(B)).
Revision 3 applied the operator answers of 2026-12-18 (repo paths, bounded live budget, PR mode and repo
creation after inventory, poppler as setup-only, no-bwrap exit 77, production plans cross-reference).
Revision 4 applies the independent review of revision 3 (NO-GO: personal data, host-safety instructions,
evidence masking, visibility read-back) and records the operator decisions of the same day (see section 9).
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
7. [PR path to main per repository](#7-pr-path-to-main-per-repository)
8. [Pre-flight checklist before the v74 tag](#8-pre-flight-checklist-before-the-v74-tag)
9. [Blockers, owners, open gaps](#9-blockers-owners-open-gaps)
10. [Sequencing and Phase 7 exit criteria](#10-sequencing-and-phase-7-exit-criteria)
11. [Firebase release plan (after the v74 tag)](#11-firebase-release-plan-after-the-v74-tag)
12. [Live budget for tonight's real-provider legs](#12-live-budget-for-tonights-real-provider-legs)
13. [Repository inventory and creation rules](#13-repository-inventory-and-creation-rules)
14. [Cross-reference to the production plans](#14-cross-reference-to-the-production-plans)
15. [Revision log](#15-revision-log)

## 1. Scope, rules and what is read-only

- Governing rules: §11.4.27 / §11.4.169 (test-type breadth, real artifact), §11.4.289 (no stubs, mocks or
  fixture servers as evidence; a missing real dependency is an honest SKIP), §11.4.262 (machine-created
  evidence), §11.4.50 (N of at least 3 identical results), §11.4.108 (clean-target runtime signature),
  §11.4.185 (manual QA is the final human gate), §11.4.297 / §11.4.299 (PR delivery, parity on every
  upstream), §11.4.288 (all work lands on `main`), §11.4.113 (never force-push), §11.4.10 (no secret is
  ever written; reference by variable name only), §12 (host safety).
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

Run each scenario in a throwaway clone at the work-data location of section 6 (never inside a scratch area) with a fake `HOME` (section 6), never in the consumer's live
checkout. Every scenario writes a machine verdict file (§11.4.115(F) shape) and is repeated N of at
least 3 times (§11.4.50).

| ID | Scenario | What is asserted |
| --- | --- | --- |
| S-FRESH | Fresh clone of the consumer, recursive submodule init, `scripts/setup.sh --project-root <clone>` then `--check-only` | exits 0; the pin read back equals the declared pin; hooks installed where git really reads them; second run is a byte-stable no-op |
| S-PIN | Existing pin, `scripts/update.sh --root <constitution path>` (with `--dry-run` first) | dry run changes nothing (tree hash before = after); live run moves only by fast-forward or verified rebase; snapshot file written (mode 0600); post-update hook runs once |
| S-REUPDATE | Run the update a second time | no change, no stash, exit 0 (idempotent) |
| S-DIRTY | Dirty tracked tree plus an untracked file the update would overwrite; an operation in progress (rebase/merge) | update refuses or skips with the documented reason, user changes preserved byte-identical |
| S-OFFLINE | Network removed (no route / fetch timeout) | every fetch times out within `--timeout`, result is reported as BLOCKED or UNREACHABLE, never a PASS; no partial state |
| S-NOPOPPLER | `poppler` tools (`pdftotext`) hidden from `PATH` | `pdftotext` is a SETUP-ONLY dependency (operator decision 2026-12-18): setup and install must work without it; the one step that needs it (PDF text extraction in export checks) reports an honest SKIP with the closed reason code `topology_unsupported` (§11.4.69; the scenario asserts exactly that code and FAILs on any other), never a PASS and never a setup failure |
| S-NOBWRAP | `bwrap` hidden from `PATH` | a host without `bwrap` SKIPs every test that needs the userns containment with reason `topology_unsupported` and exit status 77 (operator decision 2026-12-18); the exit status is asserted to be exactly 77, never 0, never run unsandboxed |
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
  `helixqa`, `challenges`, `gates`. The manifest (`config/full_suite_manifest.tsv`, columns path, kind, class, tier, runner,
  covered_by, note) has NO network or model column, so none is assumed: consumer runs are offline by default and
  use only the named network legs of section 6 (N1 to N5); model legs are separate and budgeted (section 12).
  `tests/jev_live/run_matrix.sh` is class `excluded` there (a manual live driver needing provider keys, run
  by hand per `tests/jev_live/MATRIX.md`); it runs only as a section 12 budgeted leg, never as a suite area.
- Manual: the operator runs `docs/qa/v74_manual_qa_catalogue.md` and returns its result form (§11.4.185).
- Wired before the tag: see section 8.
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
  suites run against its real binary and real services (its data directory is runtime data; use a COPY or a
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
  require real containers (rootless, via the containers submodule, §11.4.76 / §11.4.161). A service that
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
  (§11.4.202) before anything else here; it is the first task for this consumer.
- It blocks the Phase 7 exit until done or excluded by a recorded operator decision.

### 4.5 External macOS host mistborn.local (optional, operator-attended)

- Purpose: prove the installers on macOS (BSD userland: no GNU `readlink -m`, `timeout`, `stat -c`).
- Access by SSH key only; the key path is read from `MISTBORN_SSH_KEY` and the user from
  `MISTBORN_SSH_USER` (variable names only); neither value is ever written to a file, log or evidence
  record. This plan uses, stores and writes no password: no password file, no prompt capture, no `sshpass`. The operator decision record of 2026-12-18 says access details for this host were given in chat and not stored; that credential therefore exists outside this plan (chat and session logs; persistence UNCONFIRMED), see the rotation question in section 9. The operator
  starts the session and attends it; an agent does not hold the key.
- Scenarios: S-FRESH, S-PIN, S-NOPOPPLER (poppler absent on a stock macOS) in a throwaway directory at a non-scratch work location on the
  host with its own declared byte budget and free-space floor (section 6; no scratch clone, §12.9(3)); no change outside it; the host is not rebooted or suspended (§12). Host unreachable = recorded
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
  `docs/qa/live_v74/<consumer>/` of the consumer's own repository (path DATA, §11.4.35).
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
- No real claude, kimi, pi or opencode is started; per-agent live checks are the operator's own steps
  (catalogue section 4a). Live legs with real providers and the network are allowed tonight under the bounded budget of section 12; outside that budget no model call is made.
- Network, scoped: consumer runs are OFFLINE by default and the hermetic suite runs and S-OFFLINE cut the
  network for real (a network namespace or a blackholed route), never a mocked fetch. The only exceptions are
  these NAMED, budgeted network legs, each bounded by `--timeout` and a recorded count and byte budget, and run
  in the post-tag window of section 10: N1 recursive submodule init from the remote URLs (S-FRESH); N2 `git fetch`
  in `scripts/update.sh` (S-PIN, S-REUPDATE); N3 the pull-request path of section 7; N4 the section 13
  inventory; N5 hosting-platform read-backs (`git ls-remote`, visibility, §11.4.303(B), §11.4.299(F)). Model and
  provider calls are a separate class: only the budgeted legs of section 12 (operator decision 2026-12-18).
  Alternatively N1 and N2 may use local mirrors (`url.<mirror>.insteadOf` with `update.sh --no-fetch`); the run
  records which form it used.
- Host safety (§12): load average below 25 (stricter than the recorded operator policy of pause above 50 and stop above 60 for long runs; stricter is safe) checked before starting each
  scenario and every 60 seconds during long ones; memory under the 60 percent ceiling (§12.6); thread and
  process headroom (§12.12); free disk above the declared floor on the receiving volume (§12.9); the
  suite runs in the background with no synchronous call over about 5 minutes (§11.4.89(G)); no
  suspend, reboot or poweroff ever. Scratch lives on `/mnt/DATA7TB/claude-tmp`, and no
  `git clone` or `git worktree` inside a scratch area, without exception (§12.9(3)): an isolated checkout
  (S-FRESH and every scenario that needs a clone) goes to the work-data location resolved by
  `scripts/lib/helix_work_dir.sh` (or a verified reflink clone) with its own byte budget, never under the scratch root. Budgets: `scripts/lib/storage_budget.sh` is the mechanism (§12.9(1), (2)); the scratch byte budget, the work-data byte budget and the free-space floor are operator-declared values recorded before the first run (none is chosen by this plan), and a run REFUSES to start until all three are declared; over-budget is a refusal, not a warning.
- Destructive paths: only `safe_rm_rf` or `${VAR:?}`-guarded deletes inside a created sandbox (§11.4.287).
- Only processes started by the run are signalled, by pid; never `kill -1` or a pgid of 1 or less
  (§11.4.263).

## 7. PR path to main per repository

Per the consumer's recorded delivery mode. For repositories declaring `pr` (§11.4.297): one task branch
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
5. First wiring step per consumer: record the 2026-12-18 PR-mode decision in a tracked configuration file
   (`config/delivery.conf`, with the reviewer list; none of the three consumers tracks one yet, so "the reviewer
   list is read from its configuration" has nothing to read until this lands, §11.4.297(A)).
6. Landing form is per-repository DATA (`ff-only` or `merge-commit`, §11.4.297(A)); the author agent
   self-reviews on the platform (§11.4.297(C)); `verify_upstream_parity.sh` exit 1 means behind or diverged
   (§11.4.299(F)).
7. Operator decision 2026-12-18: the three consumers (LLM Catalog, Helix Terminator, Naked But) use PR mode.
   Missing repositories are created only after the recorded read-only inventory of section 13.

## 8. Pre-flight checklist before the v74 tag

Each consumer must show, with evidence, before the tag `helixconstitution-v74` is cut. Items marked
"parent" are owned by this repository.

- [ ] parent: `-pre-N` release grammar landed (resume plan item 2); S1 retest-evidence landed (item 3).
- [ ] parent: §11.4.40 full-suite retest GREEN on the candidate fingerprint, deterministic, verdict
  coverage complete (no registered topology-present guard without a verdict, §11.4.135).
- [ ] parent: §11.4.185 manual QA result form returned by the operator and the confirmation record written
  by a human.
- [ ] parent: this plan is linked from `docs/qa/README.md` (the link is in `docs/qa/README.md`, reached through `docs/README.md`) and the reachability and revision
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
| G2 | Meaning of "LLM Catalog" | operator | CLOSED 2026-12-18: repo `/mnt/DATA1TB/projects/llm_catalog`, data dir `/mnt/DATA7TB/llm_catalog` |
| G3 | Working-tree status of LLM Catalog, Helix Terminator not measured (git status over 30 s) | execution agent | UNKNOWN until measured with a longer budget |
| G4 | Reviewer list of each consumer (delivery mode is PR, decided 2026-12-18) | execution agent reads, operator confirms | PARTLY CLOSED |
| G5 | mistborn.local reachability and the macOS userland differences (SSH key by variable name, no password) | operator | operator-attended; nothing recorded |
| G6 | Resume-plan items 2, 3 (pre-N grammar, S1) must land before the tag | parent track | open per CONTINUATION |
| G7 | Three earlier LLM Catalog findings (CWD-anchored evidence paths, doc reachability exit 3, §11.4.287 guard not registered) status unknown; the guard re-check gates every destructive scenario there | parent track | to be re-read from the tracker |
| G8 | Network window and paid model budget for live legs | operator | GRANTED 2026-12-18 for tonight, minimal and bounded; concrete caps are a recorded operator decision, not agent-chosen (section 12) |
| G9 | Any repository the fresh section 13 inventory shows absent: creation after that inventory (Naked But already exists, PRIVATE) | execution agent, operator confirms visibility | OPEN |
| G10 | Operator questions: (a) rotate the access credential for mistborn.local that was given in chat (not named here)? (b) record how a first baseline is accepted per product (§11.4.298(D)); (c) name Firebase Hosting as HOSTED-STATIC-FILES if used (§11.4.298(H)) | operator | OPEN |
| G11 | Operator decisions 2026-12-18 recorded: canonical constitution repository is `HelixDevelopment/constitution`; Firebase configuration and secrets live in two PRIVATE repositories per consumer under `vasic-digital`; Codeberg is removed everywhere | operator | CLOSED (recorded here; execution of the removals is separate work) |

## 10. Sequencing and Phase 7 exit criteria

Order, consistent with the resume plan in `docs/CONTINUATION.md`:

1. Parent lands its tag blockers (G6), then the operator runs the manual QA catalogue, then the tag
   `helixconstitution-v74` (production class) is cut. Nothing in sections 3 and 4 gates on the tag EXCEPT
   that the consumer runs against the released tag, so consumer runs start from the tag. A dry rehearsal
   against `-pre-N` tags is permitted earlier for scenario shakedown and proves nothing about v74.
2. Phase 7 round 1: LLM Catalog `update.sh` from the released v74, scenarios S-*, live suites. Helix
   Terminator in parallel (independent repositories; two agents at a time as a plan choice (§12 sets no number; the bounds of section 6 apply)).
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
  submodule per §11.4.303, two PRIVATE repositories per consumer (debug and production configuration, signing material and the FCM service account), nested as submodules, under the `vasic-digital` organisation (operator decision 2026-12-18; names decided at execution). Visibility of every
  upstream of that submodule is read back from the hosting platform (1) before the submodule is first added,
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
  on a real target, machine verdict per §5.
- First release: a product's first release has no baseline and stays `BLOCKED-NO-BASELINE` until the operator
  records how a first baseline is accepted (§11.4.298(D)); Firebase Hosting, if used, is the §11.4.298(H)
  HOSTED-STATIC-FILES class and needs a recorded operator decision naming it.
- Open: the Firebase project naming scheme, role per invitee, platforms per consumer, and whether the
  Firebase leg is a release channel or a distribution channel are UNDECIDED and are operator questions.

Honest boundary (§11.4.6): this plan states what to measure; it does not claim any consumer works with v74.

## 12. Live budget for tonight's real-provider legs

Operator decision 2026-12-18: live legs with real providers and the network are allowed TONIGHT, with
MINIMAL calls and a bounded budget. The budget is consumer DATA (§11.4.35, §11.4.289(G)): every value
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
5. Network window: tonight only, from the start the operator names; legs run in the background (§11.4.89).
6. Model-class legs additionally need a fresh `llmctl require-validated` PASS under `LLMCTL_VALIDATE_STRICT=1` where §11.4.277 applies.
7. The cap values are filled only by a recorded operator decision (§11.4.66). Sequencing: section 10 starts consumer runs from the released tag, which cannot exist tonight, so tonight's paid legs are a pre-tag rehearsal that proves nothing about v74.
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

Rules for creation (executed in a later, authorised step; nothing is created by this document):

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
| 5 | 2026-12-18 | applies review round 2 of revision 4: scoped network legs N1-N5, work-data location on every host, storage budget rule, separate scan-needle file, mask token `<USER>`, real commit time |
| 4 | 2026-12-18 | applies the independent review of revision 3: invite addresses and account handle removed (referenced as a private store), HOME handling per §11.4.287, no clone in scratch, manifest has no network column, evidence masking and scan rule, three-point visibility read-back, third earlier LLM Catalog defect, live-record fields, first-baseline and HOSTED-STATIC questions, delivery-config first step, operator decisions recorded |

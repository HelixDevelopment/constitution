# v74 Production Release Implementation Plan

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T21:01:32Z |

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship Constitution v74 as a production release with Pi, Claude Code, Kimi Code and OpenCode each configured and proven LIVE, deterministically, against machine-produced evidence.

**Architecture:** Work lands on `main` through pull requests (§11.4.288/.297), each change test-first (§11.4.224), reviewed independently on Opus at xhigh (§11.4.209), with captured evidence per §11.4.262. Per-agent live matrices write evidence to `docs/qa/<agent>_live/<UTC>/<id>.json` plus sha256. A test blocked by provider quota records `BLOCKED_QUOTA`, never PASS.

**Tech Stack:** bash, python3, TypeScript (Pi extensions), Go (workable-items), git/gh, the four agent CLIs.

**Spec:** the operator requirements ledgers in the session scratchpad (`ledger1.md`..`ledger7.md`), `gap_matrix.md`, `agent_{pi,claude,kimi,opencode}.md`, `branch_audit.md`, `startup_bugs.md`, `last_compaction.md`. Operator order of 2026-12-07: "Create exhaustive plan on implementing / fixing / polishing it all and delivery of production version v74 ... fully LIVE and deterministically test, validate and verify ---> Pi, Claude Code, kimi Code, OpenCode".

## Global Constraints

- English only (operator #307).
- Everything LIVE-tested; no stubs or mocks as evidence (§11.4.289); evidence is machine-produced and deterministic (N>=3 identical runs, §11.4.50).
- No force-push, ever (§11.4.113). All work on `main`, vehicles retired before done (§11.4.288).
- Never print or commit secrets; names only (§11.4.10). Never run recursive deletes outside `safe_rm_rf` or `${VAR:?}` (§11.4.287).
- Independent review of every change on Opus xhigh, Sonnet fallback only on a recorded Opus-unavailability fact (§11.4.209). Review budget R_max = 5 (§11.4.276).
- `fable` is never a dispatch tier; `haiku` is prohibited where governing context does not fit (§11.4.231).
- An honest SKIP/BLOCKED is never a PASS (§11.4.3, §11.4.69).
- Release gate: no red or orange README badges (operator R17); no tag before the §11.4.40 full retest and §11.4.185 manual QA record.
- Third-party defects: fork, fix, upstream PR, re-pin to mainstream after merge (operator #306, new anchor §11.4.305).
- Do not delete any branch holding unique commits (§11.4.122/.124).

## Review Focus

1. Quota-dead providers: a test that "passes" only because a failover silently used a different model than the one under test.
2. Output-length death spiral (Pi session ended with ~25 empty turns on a 977k-token context): no agent run may begin from a transcript over the declared size budget.
3. Hook/guard fail-open: a gate that allows on an unreadable signal (§11.4.201).
4. A walk-up or detection fix that adopts an unrelated ancestor repo and reports a false "bound".
5. Release legs that report success without a platform read-back (§11.4.299).

---

## Phase 0 - Baseline and foundations (already in flight)

### Task 0.1: Land the Pi constitution walk-up fix
**Files:** `plugins/pi-constitution/pi-constitution.ts`, `plugins/pi-constitution/detect.test.mjs` (commit `807d6b05` on `vehicle/pi-constitution-walkup`)
**Interfaces:** Produces `findDetectRoot(start)` used by `detectConstitution`.
- [ ] Step 1: Obtain independent review verdict (agent report `review_walkup.md`); fix findings.
- [ ] Step 2: Run `node plugins/pi-constitution/detect.test.mjs`; expected 18/18 once on main (test `h` drift check goes green when the symlinked extension copy matches).
- [ ] Step 3: Open PR, merge fast-forward, push to all upstreams, read back per upstream.
- [ ] Step 4: Retire the vehicle branch after read-back.

### Task 0.2: Land the lumen stdio EOF wrapper
**Files:** wrapper under `scripts/` (branch `vehicle/lumen-stdio-eof-wrapper`), its test, an upstream issue draft for ory/lumen.
- [ ] Step 1: Review verdict; confirm wrapper maps only rc=1 + "closing: EOF" to 0 and preserves all other exit codes.
- [ ] Step 2: Wire the wrapper into the lumen MCP registrations (Pi `mcp.json`, OpenCode, Claude plugin override), verified live by an `initialize` + EOF round trip.
- [ ] Step 3: Post the upstream issue only after operator-visible review (fork/PR rule).

### Task 0.3: Land anchor §11.4.305 (fork, fix, upstream PR, re-pin)
**Files:** `Constitution.md` block, carrier lockstep files, propagation gate wrapper + mutation test, deferrals TSV.
- [ ] Step 1: Verify highest existing anchor is 11.4.304; use 11.4.305.
- [ ] Step 2: Run anchor-block-integrity, lockstep and propagation gates; paste results.
- [ ] Step 3: Independent review; merge.

### Task 0.4: Commit the AST-identical reformat of `scripts/testing/live_model_matrix.py`
- [ ] Step 1: Verify AST equality again; commit with the walk-up batch review.

## Phase 1 - Provider reality and model pool

### Task 1.1: Remove the phantom `claude-sonnet-4-5` model entry
**Files:** Pi `models.json` (host config, edit only with operator consent) and any template in repo that generates it.
- [ ] Step 1: Failing test: `pi --list-models` must not list an id that returns 404 in the matrix.
- [ ] Step 2: Remove entry; re-run the matrix; expected 404 gone.

### Task 1.2: Fix the Kimi region/base-URL inconsistency
**Files:** `~/.kimi-code/region` consumer logic in setup scripts, K3 consistency test.
- [ ] Step 1: Failing test K3: region file and `base_url` must agree.
- [ ] Step 2: Make setup derive both from one source; re-run.
- [ ] Step 3 (fork rule): prepare fork patch for `pi-multi-account` `KIMI_BASE_URL` (index.ts:3099) to read config; open upstream PR only after local live verification.

### Task 1.3: Account pool with real failover
**Files:** Pi `provider-failover.json` generation, `pi-claude-tether` decision (install or document the `pi-msub` alternative in `pi_required_packages.tsv`).
- [ ] Step 1: Failing live test P08: with the first provider returning 429, the next healthy provider answers and evidence records which model actually served.
- [ ] Step 2: Implement; run 3x; identical outcome.
- [ ] Step 3: Operator actions recorded as BLOCKED: Kimi subscription #2 login (`kimi acp --login --region global`), remaining Claude account logins.

### Task 1.4: Default model policy
- [ ] Step 1: Failing test P07: Pi default is not a free nemotron; defaults follow Sonnet-default policy where a validated Sonnet exists, otherwise the strongest validated model with an explicit recorded reason (today only haiku-4-5 validates).
- [ ] Step 2: Remove `fable` from dispatchable model lists in generated configs.

## Phase 2 - Per-agent live matrices (the four agents)

Each task: write the harness first (failing), run live, store evidence `docs/qa/<agent>_live/<UTC>/<id>.json` + sha256, run 3x for determinism.

### Task 2.1: Pi P01-P10
Tests: version; `pi list` package set; `pi auth check`; startup-stderr skill-warning count (fix the four `.pi/skills` name warnings); `pi-constitution` doctor audit; Jev decision row in `decisions.jsonl`; default model; failover; spinner CPU sample (<10% of a core idle-streaming, measured); 3x identical-prompt hash.
- [ ] Remove duplicate/stale `pi-msub` registration; wire Jev and CodeGraph MCP into `mcp.json`.

### Task 2.2: Claude Code C01-C10
(Matrix finalised from `agent_claude.md` once delivered.) Headless `claude -p --output-format stream-json`, unset ambient `ANTHROPIC_API_KEY`, results read from the terminal `result` event not the exit code (§11.4.187). Includes: hook registration of destructive-path guard (§11.4.287) read back live; MCP codegraph/lumen/jev reachability from a dispatched subagent; label sync.
- [ ] Record the native-alias rule conflict (operator "never use claude1-5" vs §11.4.209 Opus review) as an operator decision (§11.4.66) before any review dispatch depends on it.

### Task 2.3: Kimi Code K1-K10
doctor; provider list; region/base_url consistency; 3x `kimi -p` "OK" prompt (hash-identical or `BLOCKED_QUOTA` with provider error type); tool use; hook log entry; Jev MCP call; ACP initialize; token expiry (names only); rerun after subscription #2 login.

### Task 2.4: OpenCode OC-01..OC-10
version; `mcp list`; skills listing (wire the missing codegraph and label-sync skills); `jev_models` call; plugin load log; destructive-command gate probe; ACP initialize; `serve` + API health; 3x determinism; scratch-dir wire test.
- [ ] Fix or remove the dead `cloudflare-docs` MCP (HTTP 410) - removal needs operator decision (§11.4.122).
- [ ] Prove `opencode-agent-skills` plugin loading.

### Task 2.5: §11.4.228 compatibility matrix + liveness evidence for all four agents
- [ ] Generate matrix from the four evidence sets; four-format export; README reachable.

## Phase 3 - Decision layer (Jev)

### Task 3.1: Move from shadow to earned enforcement
- [ ] Step 1: Fix hosted-openrouter unreachability (176k endpoint_error) or select TypeSafe primary per recorded decision.
- [ ] Step 2: Run calibration automatically (no operator involvement); require n >= declared minimum and agreement floor before any type enters enforce.
- [ ] Step 3: Token-reduction BEFORE/AFTER harness on a frozen workload (§11.4.283) with provider-usage tokens.
- [ ] Step 4: Close the documented gaps (MCP-via-MCP and subagent calls) or record them as honest coverage gaps in every platform.

## Phase 4 - Release machinery and README

### Task 4.1: Badge gate to green
- [ ] Root-cause each red badge (anchors, progressive, twins, readiness BLOCKED); fix the cause, never recolor.
### Task 4.2: Per-forge release legs
- [ ] GitHub first (PAT available), then GitLab, Gitea/Codeberg, GitFlic, GitVerse; read-back each; Bitbucket/Azure/CodeCommit/Gitee only after adapters + live proof; absent tokens recorded as honest SKIP naming variables only.
### Task 4.3: Changelogs
- [ ] Exhaustive changelog for v74 and for older tags lacking one.
### Task 4.4: Logo and DeepWiki badge visual verification
- [ ] Headless-browser screenshot of the rendered README; pixel/OCR oracle (§11.4.170/.190).
### Task 4.5: Wire TOON callers and HTTP/3 beyond probe
- [ ] Failing integration test showing a real caller uses TOON; otherwise recorded as an owed item, not claimed.

## Phase 5 - Repository hygiene and PR flow

### Task 5.1: Branch dispositions
- [ ] Apply `branch_salvage.md`: SALVAGE unique work through PRs; retire RETIRE-SAFE branches only after operator-visible list; the 17 `wip/*` branches keep until checked.
### Task 5.2: Push parity
- [ ] Repo is 6 commits ahead of github/main: run `scripts/sync/verify_upstream_parity.sh --fleet`; push through the sanctioned path; read back every upstream.
### Task 5.3: PR flow proof
- [ ] Run `scripts/pr/selftest.sh` in the background to completion (previous run exceeded 120s); fix whatever it shows.

## Phase 6 - Hardening items carried from the Pi session

- [ ] Run all 353 gate mutation tests by default (today 1 of 353); known-failures matching on structure not substrings; gate-wiring check made non-blind; remove the ambient variable that unlocks overrides in 103 gates; add performance/benchmark tests to default runs; custody closures 49/104; mutation "unknown" count 45; GM0 identity control.
- [ ] Pi TUI: transcript-size budget guard (no run begins above the declared size), spinner CPU measurement, fresh-session procedure.

## Phase 7 - llm_catalog loop

- [ ] Resolve staged submodule change and untracked `.agents/` in `/mnt/DATA1TB/projects/llm_catalog` (inspect first; never delete).
- [ ] Curl-run the constitution setup/update against llm_catalog; run the live matrix there; loop until a full pass finds nothing; evidence per run.
- [ ] Merge both projects to `main` via PRs.

## Phase 8 - Release

- [ ] §11.4.40 full-suite retest on the candidate fingerprint (last known: 31 pass, 7 fail) - all green, evidence recorded.
- [ ] §11.4.185 manual QA record in `docs/qa/release-evidence`.
- [ ] Tag `helixconstitution-v74` (project-prefixed, §11.4.151), release to every configured forge with read-back; ALL-CAPS completion notification.

## Self-Review

- Coverage: every ledger work item maps to a task above; standing rules appear under Global Constraints.
- Known weakness: Phase 2.2 awaits the Claude Code readiness report; several gap-matrix rows were judged from code, not live runs, and are treated as unverified until the corresponding task proves them.
- Tasks with provider-quota dependence (1.3, 2.1-2.4 live prompts) may only reach BLOCKED_QUOTA until operator logins happen; the release gate must state that honestly.

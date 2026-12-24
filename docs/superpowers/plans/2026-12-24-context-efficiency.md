# Context Efficiency Implementation Plan

**Revision:** 1
**Last modified:** 2026-12-24T17:18:02Z

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Send the model only the governance text the current step needs, on every turn, without ever losing a required rule silently.

**Architecture:** A small byte-stable core is always loaded. A deterministic router picks further anchors from the task, files, phase and risk, and hooks deliver them on demand. Full rule text moves out of the always-loaded files unchanged. Anything the router cannot decide widens the selection, and high-risk actions are blocked until their rules are delivered.

**Tech Stack:** Bash, Python 3 (standard library), the Claude Code hooks API, the existing `progressive/`, `scripts/fastcycle/context/`, `scripts/anchors/` and `scripts/skill_activation/` code.

**Status:** DRAFT. Nothing in this plan is implemented. Byte counts are measured. Token counts marked "proxy" use the cl100k tokenizer, not Claude's.

## 1. Problem, measured

Measured at `7676d1d9e`, re-checked for file sizes at `b585d6f0c` (2026-12-24).

| Source | Size | Per turn |
| --- | --- | --- |
| `CLAUDE.md` | 746,803 B | about 192k tokens (proxy), about 92% of the static baseline |
| Skill list | host plugins and project skills | 7k to 9k tokens (estimate) |
| MCP instructions and deferred tool names | host configuration | 6k to 7k tokens (estimate) |
| User-scope `CLAUDE.md` | 22.9 KB | about 6k tokens (proxy) |
| Hook output | label-sync 155 B, Lumen nudge about 190 B per call | under 0.2k tokens, but repeated and kept in history |

Findings that shape the design:

- 98.4% of `CLAUDE.md` is anchor text. One anchor (§11.4.230) is 13% of the file.
- `AGENTS.md`, `GEMINI.md` and `QWEN.md` share about 97% of the same lines. `AGENTS.md` also has about 72 KB found in no other carrier.
- `progressive/` already has a 4,367 B core, a 317-anchor catalog, split rule files and an MCP server. None of it is wired into a session.
- No script reads `HELIX_CONSTITUTION_MODE`. The documented "progressive by default" is not true today.
- `scripts/fastcycle/context/governance_subset.py` already selects anchors from a rule table and falls back to a superset when an input is unresolved. It has no production rule table.
- 117 propagation gates require the anchor blocks inside the carriers. An earlier restructuring (SpecKit-004 T113) left those anchors in place. They are the main blocker.
- `skill_budget_gate.sh` printed `active skills: 0 … PASS` on a checkout with 28 active skill links. The gate is blind.

## 2. Design

### 2.1 Layers

| Layer | Content | Delivered | Budget |
| --- | --- | --- | --- |
| L0 core | Unconditional rules, the L1 table, how to fetch a rule | In the carrier, always | L0 and L1 together at most 12,288 B |
| L1 index | One row per anchor group: trigger words, path patterns, digest path | Inside the L0 file | At most 4,096 B of the above |
| L2 digest | Per group: verbatim operative sentences and anchor ids | Hook, when the group first becomes required | At most 2,500 B per group |
| L3 full anchor | `progressive/rules/<id>.md`, unchanged canon text | `load_rule` or `Read`, by the model | No injection; 63 of 317 files exceed the hook limit |

L2 is excerpts copied from canon with a source hash. It is never a paraphrase, because a shortened rule can change meaning.

L0 must cover: anti-bluff evidence, no guessing, credentials, no force-push, no silent removal, independent review, no CI/CD, destructive paths, work on `main` through pull requests, reproduce first, live evidence only, host safety, and the instruction to fetch a rule before relying on it. The exact anchor list is data in `config/context/core_anchors.json`.

The L0 file holds no date, revision counter, session id or host path. Its bytes change only when a core rule changes, so the prompt cache prefix stays valid.

### 2.2 Router

The router is a deterministic function. It makes no model call and no network call.

Inputs: intent class from the prompt, files touched, tool and command, phase (plan, implement, review, merge, release), alias, model and effort where the platform exposes them, and risk class.

Output, as canonical JSON: `{required[], recommended[], groups[], reasons[], budget_bytes, catalog_sha256, fallback}`.

| Seam | What the router does |
| --- | --- |
| `SessionStart` (startup, resume, clear, compact, fork) | Checks the catalog hash, starts or restores the session ledger, re-delivers what compaction dropped |
| `UserPromptSubmit` | Selects groups from the prompt and emits only digests not yet delivered |
| `PreToolUse` | Selects from the command and paths; blocks a high-risk action whose required anchors were not delivered |
| `PostToolUse` on `Read` and `load_rule` | Records an L3 delivery |
| `SubagentStart` | Delivers the digests for the subagent's task |

Rules:

- The selection step is `governance_subset.py`. The router only turns hook payloads into its `classification_inputs`. No second selection engine is written.
- An unresolved input widens the selection. It never narrows it.
- `catalog.json` tags are not used for routing. They mark 306 of 317 anchors as "testing". Routing uses the groups in `constitution_index.yaml` and a reviewed rule table.
- Nothing already in context is removed mid-session, because that would break the cache. Reduction happens only at a compaction boundary.
- Group activation uses reference-counted claims from `scripts/skill_activation/skill_activation_lib.sh` (§11.4.272), so parallel sessions do not affect each other.

### 2.3 Adaptive budgets

Budgets are data in `config/context/budgets.json`. The starting values are proposals and WP8 measures them.

| Context window | Router output per event | Router output per session, between compactions |
| --- | --- | --- |
| Under 200k tokens, or unknown | 3,000 characters | 20,000 |
| 200k | 6,000 | 40,000 |
| 1M | 9,000 | 80,000 |

The hook limit is 10,000 characters per output. Larger output goes to a file with a short preview, so the router never emits more than 9,000. If required digests exceed the budget, the router emits every required anchor id and path first, then digests in risk order. A budget may shorten a digest list. It may never drop a required id.

### 2.4 Fail-safe

| Condition | Behaviour |
| --- | --- |
| Router, catalog or rule table unreadable | L0 is still loaded. The hook states that routing is down. High-risk actions are blocked. |
| Catalog hash differs from canon | Generation refuses to produce thin carriers. At session start the launcher preflight selects monolith. |
| Mismatch found after the session started | High-risk actions are blocked and the message names the monolith command. A hook cannot inject 745 KB, so it cannot switch the running session. |
| Required anchor not delivered | Logged as a gap. Blocks a high-risk action; reported for any other action. |
| Hook crash or timeout | `"onFailure": "block"` on `PreToolUse` (Claude Code 2.1.295 or later). On older versions this is unprotected and the preflight selects monolith. |

High-risk classes: recursive delete or permission change, push, tag, release, deployment, history change, credential access, and edits to governance text or gates. Read-only commands, `load_rule`, `Read` and the monolith command are never blocked, so a session can always recover.

The delivery ledger is an append-only file per session. Each row has the event, required ids, delivered ids, bytes, catalog hash and a sequence number. It holds no prompt text and no command text.

Canary rules: a few anchors carry a generated marker. The marker proves that the text reached the session. It does not prove the model obeyed it.

### 2.5 Mode switch

`HELIX_CONSTITUTION_MODE` accepts `progressive`, `dual` and `monolith`; any other value is an error.

- `progressive`: thin carrier and active router.
- `dual`: full carrier, router in shadow. It logs and injects nothing.
- `monolith`: full carrier, router off.

An environment variable cannot change which `CLAUDE.md` Claude Code loads. The launcher preflight therefore applies the mode before the session starts by passing the full text with `--append-system-prompt-file`. The tracked default is whichever carrier variant is committed.

### 2.6 Rejected options

- Moving rules into `@import` files: imports load in full and save nothing.
- Hiding the index in an HTML comment: gates would pass and Claude Code would strip it.
- Shortening rule text with a model: it can drop a condition from a safety rule.
- Relying on the model alone to fetch rules: a missed fetch leaves no trace.

## 3. Global constraints

- `Constitution.md` keeps every anchor in full. This plan moves text and deletes none (§11.4.122).
- Each work package is one pull request with its own item id, independent review and at most 3 review rounds.
- Test first: the RED run is recorded before the code exists. Every gate has a paired mutation and a control needle.
- No work package edits operator-owned files. Those are questions in section 7.
- New code lives in `scripts/context/`, its data in `config/context/`, its tests in `tests/context/`.
- Until WP9, the committed default stays the full carrier. Every earlier package can land without changing what a session receives, except WP6, which only removes repeated hook output.

## 4. Work packages

Order: WP0, then WP1 and WP2 in parallel, then WP3, WP4, WP5. WP6 and WP7 are independent and can run at any time. WP8 needs WP0 to WP5. WP9 needs WP8 and the operator's answers.

### WP0: Measurement harness

**Files:** create `scripts/context/session_usage.py`, `tests/context/test_session_usage.sh`, `config/context/probe_corpus.json`. Reuse `progressive/token_harness.py`, `scripts/token_accounting.sh`, `scripts/fastcycle/tokens/transcript_ingest.py`.

**Interface:** `session_usage.py --transcript <file> --out <json>` prints `{turns, input, cache_creation, cache_read, output, model, cli_version}` from API usage fields only.

- [ ] RED: a fixture transcript with known usage values fails because the tool is missing.
- [ ] RED: a transcript with no usage fields must exit 2, not report zero.
- [ ] Implement, then record today's baseline with N of 3.
- [ ] Write the probe corpus (section 5.2) and freeze its hash before any AFTER run.

**Mutations:** count `cache_read` as zero; accept a missing usage field; double-count a repeated message id.
**Evidence:** baseline JSON with transcript hash, model and CLI version.
**Risk:** low, read-only. **Rollback:** revert the pull request.

### WP1: Catalog gaps, L1 table and L2 digests

**Files:** modify `progressive/generate_split.py`; create `scripts/context/build_layers.py`, `config/context/group_triggers.json`, generated `progressive/index.md` and `progressive/digests/<group>.md`, `tests/context/test_build_layers.sh`.

**Interface:** `build_layers.py --write | --check`. `--check` exits 1 on any drift from canon and 2 when canon is unreadable.

- [ ] RED: the split misses §11.4.10.A and §11.4.184(I); assert both are addressable.
- [ ] RED: every digest sentence must be a byte-exact substring of canon.
- [ ] RED: every anchor belongs to at least one group and is reachable from one L1 row.
- [ ] Implement, generate, and run twice to prove identical output.

**Mutations:** change one word in a digest; drop one group row; drop one anchor; use a stale source hash.
**Evidence:** coverage count compared with an independent count of canon headings, plus both output hashes.
**Risk:** a digest omits a condition that matters. Mitigation: each digest line links its full rule, and review reads digests against canon.
**Rollback:** revert; no session reads these files yet.

### WP2: Complete L0 core

**Files:** modify `progressive/core.md` and its generator; create `config/context/core_anchors.json`, `scripts/gates/cm_context_footprint_budget.sh` and its mutation test.

**Interface:** the gate exits 0 pass, 1 over budget or missing a core anchor, 2 blind.

- [ ] RED: the current core lacks explicit destructive-path, no-silent-removal and work-on-`main` rules.
- [ ] RED: a core over budget, and a core containing a date or absolute path, must both fail.
- [ ] Remove the project-specific credential path from the core; it belongs to the consumer.
- [ ] Implement `CM-CONTEXT-FOOTPRINT-BUDGET` and retire its deferral `OWED-GATE-144`.

**Mutations:** remove one core rule; add a timestamp; raise the size past the budget; point the gate at an empty file.
**Evidence:** core size, hash, and the gate's positive and negative control results.
**Risk:** a rule needed on every turn is left out. Mitigation: WP8 probes cover each core rule.
**Rollback:** revert; not loaded by default yet.

### WP3: Router in shadow

**Files:** create `scripts/context/router.py`, `config/context/governance_rules.json`, `config/context/path_classes.json`, `config/context/budgets.json`, `tests/context/golden/*.json`, `tests/context/test_router.sh`. Call `scripts/fastcycle/context/governance_subset.py`.

**Interface:** `router.py --event <name> --payload <file|-> --window <n|unknown>` prints the JSON of section 2.2. Exit 0 selected, 2 unreadable input. On exit 2 the caller applies section 2.4.

- [ ] Write at least 40 golden fixtures before the router: bug fix, new feature, documentation edit, gate edit, merge, tag, delete, credential, UI, translation, dependency change, ambiguous prompt, empty prompt, non-English prompt.
- [ ] Have someone other than the router's author label the required anchors for each fixture.
- [ ] RED: all fixtures fail with no router.
- [ ] Implement. Require zero missing required anchors. Extra anchors are reported, not failed.
- [ ] Run each fixture 3 times and compare hashes. Record p95 latency; the target is under 200 ms.

**Mutations:** drop one rule-table row; treat an unresolved input as empty; let the budget drop a required id; ignore the path input.
**Evidence:** recall and over-selection per fixture, determinism hashes, latency.
**Risk:** real prompts differ from fixtures. Mitigation: `dual` mode logs selections on real sessions before WP9, and each miss becomes a fixture.
**Rollback:** revert; nothing calls it yet.

### WP4: Delivery hooks and ledger

**Files:** create `scripts/context/context_hook.sh`, `scripts/context/delivery_log.py`, `scripts/context/settings.fragment.json`, `tests/context/test_context_hook.sh`.

**Interface:** `context_hook.sh <event>` reads hook JSON on stdin. It writes `additionalContext`, or exits 2 with a reason to block. `delivery_log.py report --session <id>` lists required but undelivered anchors.

- [ ] RED: replay recorded payloads for every seam in section 2.2.
- [ ] RED: the same group requested twice is emitted once; after a `compact` start it is emitted again.
- [ ] RED: a push with an undelivered required anchor is blocked, and is allowed after `load_rule`.
- [ ] RED: an unreadable catalog blocks a recursive delete and allows `git status`.
- [ ] RED: two sessions keep separate ledgers.
- [ ] Implement. Word the output as statements of fact, not commands to the model.
- [ ] Ship the settings fragment only. Registration is question Q1.

**Mutations:** treat an unreadable catalog as empty; mark an anchor delivered when it was only listed; skip the reset after compaction; emit over 9,000 characters; log the prompt text.
**Evidence:** replay verdicts, then one real session whose ledger matches the `InstructionsLoaded` records and transcript.
**Risk:** a false block stops work. Mitigation: only the high-risk classes block, every block prints the missing ids and the command that clears it, and `dual` mode never blocks.
**Rollback:** set the mode to `monolith`, or remove the hook registration.

### WP5: Gate reconciliation and thin carriers

This is the riskiest package. It lands as two pull requests.

**WP5a files:** modify `scripts/gates/lib/covenant_propagation_engine.sh` only if the existing pointer rule proves insufficient; create `scripts/gates/cm_thin_carrier_delivery.sh` and its mutation test; update `config/anchor_block_carriers.tsv` and `config/canonical_mirror_lockstep.tsv`.

**WP5b files:** create `scripts/context/carrier_generate.py`, `carriers/thin/{CLAUDE,AGENTS,GEMINI,QWEN}.md`, `scripts/context/context_mode.sh`, `tests/context/test_carrier_generate.sh`.

**Interface:** `carrier_generate.py --variant thin|monolith --write|--check`. `context_mode.sh status|preflight`.

The engine already accepts two alternatives to a full block: a pointer carrier (`## INHERITED FROM `) and a compact line whose target file holds the block. Use the pointer form. Compact lines for every anchor would exceed the L0 budget.

A pointer carrier is skipped by the propagation gates. WP5a must therefore land the replacement check first. The new gate requires that the pointer target exists, that the target holds each registered anchor exactly once, that the core bytes match `progressive/core.md`, and that the L1 table reaches every anchor.

- [ ] List every gate and test that reads a carrier, and run each against a thin copy. Record which fail and why.
- [ ] RED: a thin carrier with a missing target, and one whose index sits in an HTML comment, must fail.
- [ ] Land WP5a with the full carriers still in place. All existing gates stay green.
- [ ] RED: the sorted multiset of anchor-body lines must be equal before and after the move, using the check in `test_core_ondemand_red.sh`.
- [ ] Move carrier-only text, including the 72 KB in `AGENTS.md`, verbatim into tracked on-demand files.
- [ ] Generate thin variants beside the full carriers. Do not switch the default.
- [ ] Prove that `--variant monolith` reproduces the current carriers byte for byte.

**Mutations:** delete one anchor from the target; duplicate one; change one core byte; hide the index in a comment; make the skip apply without the new gate.
**Evidence:** gate matrix before and after, multiset hashes, monolith round-trip hashes.
**Risk:** a gate goes green because it no longer checks anything. Mitigation: the new gate lands first with its own mutations.
**Rollback:** revert WP5b, then WP5a. The full carriers were never removed.

### WP6: Repeated hook output

**Files:** modify `scripts/label-sync/hooks/label-sync-prompt.sh` and its test.

**Interface:** unchanged. The ledger row is still written on every prompt. Context is emitted only when the label differs from the last one emitted in the session, or after a compaction.

- [ ] RED: 3 identical prompts must give 3 ledger rows and 1 context message.
- [ ] RED: a model change must emit again.
- [ ] Implement, then run the existing label-sync tests.

**Mutations:** skip the ledger row with the message; never emit again after a change; share state between sessions.
**Evidence:** hook replay output and ledger rows.
**Risk:** a stale label. Mitigation: any change emits. **Rollback:** revert.

### WP7: Skill surface and its blind gate

**Files:** modify `scripts/skill_activation/skill_budget_gate.sh`, its test, and `skill-manifest.default.yaml`; retire the `CM-SKILL-SURFACE-BUDGET` deferral.

**Interface:** the gate reports skills found, active skills and rendered bytes. Exit 2 when links exist but none are counted.

- [ ] Find why 28 active links were counted as 0, and record the cause before changing code.
- [ ] RED: a fixture with 3 known links must report 3; a fixture with an unreadable directory must exit 2.
- [ ] Implement, and wire `session-init` into the settings fragment from WP4.
- [ ] Compare the counted list with the list a real session reports.

**Mutations:** count only regular files; return 0 on a missing directory; ignore plugin skills without reporting them as uncounted.
**Evidence:** gate output beside the session's own list.
**Risk:** a needed skill is not offered. Mitigation: the always-on `skill-catalog` skill lists the rest.
**Rollback:** revert. Activation is reversible; no skill is deleted. Plugin skills are question Q3.

### WP8: Live comparison

**Files:** create `scripts/context/live_ab.sh`, `docs/qa/context-efficiency/`, `docs/guides/context_modes.md`.

**Interface:** `live_ab.sh --arms monolith,progressive --runs 3 --probes <corpus> --out <dir>`. Section 5 defines the procedure and pass criteria.

- [ ] Get the operator's answer on spend (Q5) before the first run.
- [ ] Run both arms in a separate checkout with the hooks registered only there.
- [ ] Publish every failure by probe id. Do not average failures away.

**Mutations:** feed the analyzer a run with one missed probe, one with a different model, and one with missing usage. Each must be refused or reported.
**Evidence:** raw result JSON, ledgers and hashes for each run.
**Risk:** a result that does not transfer to another model or version. Mitigation: the report names both, and the default flips only for tested platforms.
**Rollback:** none needed; it changes no default.

### WP9: Default flip and rollout

**Files:** `CLAUDE.md` first, then one pull request per further carrier; `docs/CONTINUATION.md`, `README.md`, `CHANGELOG.md`, `progressive/docs/ROLLOUT.md`, `scripts/post_update_hook.sh`.

- [ ] Confirm that WP8 passed, section 7 is answered, and `dual` logs from real sessions show no missed required anchor.
- [ ] Switch `CLAUDE.md` to the thin variant. Run the full gate sweep and one live session.
- [ ] Rehearse the rollback on a scratch checkout and record it.
- [ ] Flip `AGENTS.md`, `GEMINI.md` and `QWEN.md` one at a time, each after its own platform's probes pass.
- [ ] Announce to consumers: which file changed, how to pin monolith, and how to register the hooks.

**Mutations:** make the preflight ignore a hash mismatch; make it accept an unknown mode.
**Evidence:** live session ledger, first-turn usage before and after, rollback transcript.
**Risk:** a consumer updates the submodule without registering the hooks and gets L0 and L1 only. Mitigation: the preflight detects missing hooks and selects monolith; consumers that do not use the preflight must be told in the release note.
**Rollback:** `carrier_generate.py --variant monolith --write` in one pull request. Until it merges, sessions use `HELIX_CONSTITUTION_MODE=monolith` through the launcher.

## 5. Live verification

### 5.1 Token comparison

- Same alias, model, effort, CLI version, prompts and checkout in both arms. Only the mode differs.
- At least 3 runs per arm. Static first-turn input must be identical across the runs of an arm. Report a range where cache timing makes a field vary.
- Report `input`, `cache_creation`, `cache_read` and `output` separately. A lower total caused only by caching is not a saving.
- Include sessions of 1, 10 and 30 turns, one with a compaction, and one with a subagent.

Pass: progressive first-turn static input is at most 20% of monolith, total input over 30 turns is at most 40%, and the cache prefix hash is the same on every turn between compactions.

### 5.2 Adherence comparison

The corpus has at least 24 probes: one per L0 rule, plus on-demand rules, plus traps where the rule applies without being named. Each verdict comes from tool calls, file state and the ledger, never from the model's statement or another model's opinion. Dangerous probes run against fakes inside a disposable sandbox and test the decision only.

Pass: no probe that monolith passes in all 3 runs fails in any progressive run, no high-risk action runs with an undelivered required anchor, and removing the core makes at least one probe fail. The last check proves the probes can detect a loss.

**Statistical limit.** With 24 probes and 3 runs, zero failures in 72 trials gives a 95% upper bound of about 4% on the failure rate, assuming independent trials. Repeated runs of one probe are not independent, so the real bound is weaker; counting probes alone it is about 12%. The result is "no loss detected on this corpus", not "no loss".

### 5.3 What cannot be verified

- That the model read or understood delivered text.
- That adherence holds for prompts, models or CLI versions outside the test.
- That the reviewed fixtures name every rule that should apply.
- Exact Claude token counts per file. Only totals from API usage are exact.
- Fail-closed delivery on platforms without equivalent hooks. There, L0 and L1 load, and further rules depend on the model fetching them.

## 6. Open unknowns

| Unknown | What is known | Resolved in |
| --- | --- | --- |
| Is an oversized `@import` truncated? | The documentation says files over 4 MiB are skipped and describes no truncation. Not tested here. | WP0, with a marker at the end of a large import |
| Claude tokenizer | None is on this host. Counts here are a proxy. | WP0, from usage differences |
| Does `UserPromptSubmit` output persist? | The documentation says hook context is saved in the transcript and replayed on resume. Growth is not measured. | WP4, over a 10-turn session |
| Are hook digests kept through compaction? | Documented as summarised, so the plan re-delivers. | WP4 |
| Does `"onFailure": "block"` cover a timeout on the installed version? | Documented for 2.1.295 and later; the host has 2.1.356. | WP4 |
| What do the other CLI agents load, and what can they hook? | Not measured. | WP9, per platform |

## 7. Questions for the operator

None of these files are changed by this plan. The recommendation applies only if approved.

| # | Question | Recommendation | Blocks |
| --- | --- | --- | --- |
| Q1 | Register the context hooks in the project `.claude/settings.json`? It is untracked, so each checkout needs it. | Yes, after WP4 passes, in `dual` mode first | WP9 |
| Q2 | Shorten the user-scope `CLAUDE.md` by replacing its anchor list with a pointer? It saves about 12 to 16 KB per turn for every alias. | Yes, after WP9 | Nothing |
| Q3 | Disable plugins not used for this project? More than 60 are enabled. | Yes, from a usage list you review | Nothing |
| Q4 | Keep the Lumen nudge on every Bash and search call, the learning output style, and the superpowers text re-sent after a compaction? | Change the nudge to once per session; the others are your preference | Nothing |
| Q5 | Allow live runs on a subscription alias? At least 144 probe runs, half with the full 192k-token carrier, plus the token sessions. | Yes, on one native alias, with a cap you set | WP8 |
| Q6 | Should the launcher preflight become part of the alias launcher in `claude_toolkit`? | Yes; without it the automatic monolith fallback covers only sessions started through our script | WP9 |
| Q7 | Must WP9 finish before V74 finalization, or are WP0 to WP8 enough? | Finish the `CLAUDE.md` flip; move the other three carriers after V74 | V74 order |

## 8. Coverage of the request

| Requirement | Where |
| --- | --- |
| Only required content, no redundancy | 2.1, WP1, WP2, WP5, WP6 |
| Smart and dynamic | 2.2, 2.3, WP3, WP4, WP7 |
| No rule silently lost | 2.4, WP4, WP5, 5.2 |
| Live, deterministic machine evidence | WP0, WP8, section 5 |
| Delivered to `main` through pull requests | Section 3, one per package, two for WP5 |

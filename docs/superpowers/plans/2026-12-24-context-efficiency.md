# Context Efficiency Implementation Plan

**Revision:** 5
**Last modified:** 2026-12-24T19:30:00Z

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Send the model only the governance text the current step needs, on every turn, without ever losing a required rule silently.

**Architecture:** A small byte-stable core is always loaded. A deterministic router picks further anchors from the task, files, phase and risk, and hooks deliver them on demand. The full carriers stay tracked and stay under the existing gates. High-risk actions are blocked until their own rules have been read in full.

**Tech Stack:** Bash, Python 3 (standard library), the Claude Code hooks API, the existing `progressive/`, `scripts/fastcycle/context/`, `scripts/anchors/` and `scripts/skill_activation/` code.

**Status:** DRAFT, revised after review rounds 1 to 3 and the confirmation round. Nothing in this plan is implemented. Byte counts are measured. Token counts marked "proxy" use the cl100k tokenizer, not Claude's.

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
- `scripts/fastcycle/context/governance_subset.py` already selects anchors from a rule table. It has no production rule table, and an unresolved input makes it return the whole corpus.
- Thin carriers break existing gates. The review replaced the carriers with pointer files and measured the result; section 2.6 lists the gates and the answer.
- `skill_budget_gate.sh` counts 27 active skills on the live checkout, which is correct. Given a root without `.claude/skills`, it prints 0 and PASS. That is a false pass.

## 2. Design

### 2.1 Layers and delivery levels

| Layer | Content | Delivered | Budget |
| --- | --- | --- | --- |
| L0 core | Unconditional rules, how to fetch a rule, the router status check | In the thin carrier, always | 6,144 B |
| L1 index | One row per group: literal anchor ids, trigger words, path to the cards | Inside the thin carrier | 6,144 B |
| L2 card | One per anchor: id, verbatim operative sentence, rule path, source hash | Hook, when the anchor is first selected | 350 B target, 600 B normal limit, 2,000 B for a long card |
| L3 full anchor | `progressive/rules/<id>.md`, unchanged canon text | `load_rule` or `Read`, by the model | Not injected; 54 of 317 files exceed the hook limit |

The 317 literal ids take about 3.3 KB, so L1 can carry all of them and still fit.

Cards are per anchor because groups are too large: one group has 54 anchors. A card is copied from canon and never paraphrased. An anchor whose operative text does not fit in 600 B gets a long card: a longer verbatim excerpt, up to 2,000 B, with a recorded reason. Every anchor has a card; there are no exceptions.

The ledger records one level per anchor:

| Level | Meaning | Enough for |
| --- | --- | --- |
| `listed` | The id was visible | Nothing by itself |
| `card` | The card reached this context | Ordinary work |
| `full` | Every line of the rule file reached this context | High-risk actions |

A card never satisfies a high-risk check.

L0 must cover: anti-bluff evidence, no guessing, credentials, no force-push, no silent removal, independent review, no CI/CD, destructive paths, work on `main` through pull requests, reproduce first, live evidence only, and host safety. The exact list is data in `config/context/core_anchors.json`.

The thin carrier holds no date, revision counter, session id or host path. Its bytes change only when a core rule or the anchor list changes, so the prompt cache prefix stays valid.

### 2.2 Router

The router is a deterministic function. It makes no model call and no network call.

Inputs: intent class from the prompt, files touched, tool and command, phase, risk class, alias, model and effort where exposed, context window, and what this context already received.

Output, as canonical JSON: `{action_class, must[], should[], reasons[], unresolved[], budget_chars, catalog_sha256}`.

- `must` holds the anchors of the action class. They need level `full`, and their absence blocks the action.
- `should` holds the anchors selected for the task. They need level `card`, and their absence is logged.

| Seam | What the router does |
| --- | --- |
| `SessionStart` (startup, resume, clear, compact, fork) | Checks the catalog hash, prints the router status line, opens the ledger, re-delivers what compaction dropped |
| `UserPromptSubmit` | Classifies the prompt and emits only cards this context lacks |
| `PreToolUse` | Classifies the command and paths; blocks a high-risk action whose `must` set is not at `full` |
| `PostToolUse` on `Read` and `load_rule` | Records which lines of a rule arrived; `full` needs every line |
| `PreToolUse` on the Agent tool, `SubagentStart` | Section 2.4 |

Selection reuses the rule matching in `governance_subset.py`. No second selection engine is written. Catalog tags are not used, because they mark 306 of 317 anchors as "testing".

**What makes it dynamic:**

- Phase comes from live state: branch, staged files, merge state and the command, not from a setting.
- The budget comes from the current window and the usage already recorded, not from a fixed model name.
- The selection is redone at every prompt and tool call, so a task that changes direction gets new rules.
- An agent can run `context_declare --phase <p> --class <c>` when the router is unsure. A declaration can add anchors and never removes any.
- A new or edited anchor enters the cards, L1 and rule table through generation. The build fails if an anchor has no group and no selecting rule.
- Every miss found in a `dual` log becomes a golden fixture.

Nothing already in context is removed mid-session, because that would break the cache. Reduction happens only at a compaction boundary. Group activation uses the reference-counted claims from `scripts/skill_activation/skill_activation_lib.sh` (§11.4.272).

### 2.3 Action classes, fallback and budgets

Action classes are data in `config/context/action_classes.json`. A class is decided from the command and paths, never from the prompt, so an unclear prompt cannot hide it. Starting table, with measured rule sizes:

| Action class | `must` anchors (§11.4.x) | Size, read once per context |
| --- | --- | --- |
| Recursive delete or permission change | 287 | 20,472 B |
| Push | 113, 299 | 17,799 B |
| Merge to `main` | 113, 297, 299 | 50,828 B |
| Tag, release, deployment | 40, 151, 236, 298 | 63,604 B |
| Credential access | 10, 303 | 33,992 B |
| Governance text or gate edit | 35, 157, 227 | 19,632 B |
| Component removal | 122 | 5,797 B |

A class may have at most 4 `must` anchors and 80,000 B. A gate enforces both limits, so the main conversation can always unblock a high-risk action with a few reads. The gate warns from 72,000 B. An amendment that would pass the limit carries a reviewed change to the class or the limit in the same pull request.

**Bounded fallback.** The router never selects the whole corpus. When an input is unresolved:

1. L0 is in force, as always.
2. The rules that did match still apply. Rules that depend on the unresolved input are listed by name in `unresolved`.
3. The action class table still applies, because it does not use the unresolved input.
4. The hook says that selection is incomplete and names `context_declare` and L1.
5. A command that cannot be parsed and contains a high-risk token is blocked.

This can miss a rule for ordinary work. The miss is logged as `unresolved`, and WP9 sets a limit on how often it may happen.

| Context window | Hook output per event | Per context, between compactions |
| --- | --- | --- |
| Under 200k tokens, or unknown | 3,000 characters | 20,000 |
| 200k | 6,000 | 40,000 |
| 1M | 9,000 | 80,000 |

The values are proposals in `config/context/budgets.json`; WP8 measures them. The platform limit is 10,000 characters per output. The order within a budget is: status, missing `must` ids with paths, then `should` cards by risk. `must` has at most 4 ids, so it always fits. Cards that do not fit are recorded as pending and emitted at the next event.

One exception: L0 with the status line at `SubagentStart` does not count against these budgets. It may use up to 9,000 characters, because the window size is often unknown at that event. Cards there still follow the budget, within the same 9,000.

### 2.4 Subagents

The documentation states these facts. A subagent runs the same tool hooks, and their input carries its `agent_id`. The `SubagentStart` input has `agent_id` and `agent_type`, but no task prompt. Some agent types start without project instructions.

- The ledger key is `(session_id, agent_id)`, with `main` for the conversation itself. Nothing delivered to a parent counts for a child, and one child never counts for another.
- `SubagentStart` delivers the status line and the anchors declared for that `agent_type`. For a type that starts without project instructions (documented: Explore, Plan and `web-fetch`), it also delivers L0, under the exception in section 2.3. The documentation says project hooks do not run at the start of `web-fetch`, so that type gets nothing from us; it only fetches pages.
- The task is classified on the parent side, at `PreToolUse` on the Agent tool, where the prompt is visible. The hook adds the selected ids and cards to the brief through `updatedInput`. That field replaces the whole input, so the hook returns every other Agent field unchanged.
- In auto mode, Claude Code can deny a call whose input a hook changed. Claude can then issue the changed call again. If it repeats the input exactly, the cards arrive and any new `updatedInput` is dropped. If it does not, the brief can arrive without cards. The WP4 live test decides which happens; if the brief can arrive without cards, the parent runs `context_brief --task <text>` and puts the result in the brief, and the hook reports a brief without it.
- Cards inside a brief are not credited in the child's ledger, because the hook cannot prove which child got them. A repeated card costs little; a false credit loses a rule.
- The child's own first tool call selects again from its real command and paths. High-risk checks use only the child's ledger.
- A child compacts on its own, which removes rule text it has read. Its `full` credit is therefore valid only if the hook can prove that no compaction followed the read. The proof is a `PostCompact` event that carries the child's `agent_id`, or the `compact_boundary` record in the child's own transcript. WP4 tests both.
- Without that proof, `full` credit is not honoured in a child. The child cannot take a high-risk action and hands it back to the main conversation. This is the starting behaviour until WP4 proves a signal.

### 2.5 Fail-safe and mode switch

| Condition | Behaviour |
| --- | --- |
| Hooks not registered | No hook can report this, so L0 does. It says that a line starting `HELIX-CTX ACTIVE` must be present, and that without it the agent reads the full carrier before any edit and takes no high-risk action. Registration checks in WP10 and WP12 catch it mechanically. |
| Router, catalog or rule table unreadable | L0 and L1 are still loaded. The hook says that routing is down. High-risk actions are blocked. |
| Catalog hash differs from canon | Generation fails. At session start the hook links the full carrier for the next session, blocks high-risk actions in this one, and asks for a restart. |
| Compaction state of a subagent unknown | Its `full` credit is not honoured; high-risk actions are blocked there and handed to the main conversation. |
| `must` anchor not at `full` | High-risk action blocked. The message lists the ids and paths to read. |
| `should` anchor missing | Logged and reported. |
| Hook crash or timeout | `"onFailure": "block"` on `PreToolUse`, for Claude Code 2.1.295 or later. An older version selects monolith. |

Read-only commands, `Read`, `load_rule`, `context_declare` and `context_mode.sh` are never blocked, so a session can always recover.

The ledger is append-only. A row has the event, agent key, ids, levels, line ranges, bytes, catalog hash and sequence number. It holds no prompt or command text.

A canary marker in some rules proves that text reached the context. It does not prove that the model obeyed it.

`context_mode.sh` sets the mode for a checkout; `HELIX_CONSTITUTION_MODE` is read as its input. An unknown value is an error.

- `progressive`: thin carrier, active router. Status line `HELIX-CTX ACTIVE`.
- `dual`: full carrier, router in shadow. It logs, and its only output is the status line `HELIX-CTX DUAL`. It injects no rules and blocks nothing. L0 treats any status other than `ACTIVE` or `MONOLITH` as not active.
- `monolith`: full carrier, router off. When the committed carrier is thin, this mode links `.claude/rules/helix-monolith.md` to the full carrier, which Claude Code loads at the next session start. Status line `HELIX-CTX MONOLITH`, placed in that rules file (`.claude/rules/helix-monolith.md`), not in the full carrier (review note F1).

A running session cannot change mode, because a hook cannot inject 745 KB.

### 2.6 Carrier form

The pointer form (`## INHERITED FROM`) is rejected. §11.4.35 forbids it in the canonical root, and it makes the propagation gates skip the file. The thin carrier is instead a **generated, non-pointer file with a declared form**:

- `config/carrier_forms.tsv` has one row per carrier: path, form (`full`, `core` or `cards`), and path of its full text.
- The full texts live at `carriers/full/<NAME>.full.md`. The name is not `CLAUDE.md`, because Claude Code loads nested files of that name.
- Before the flip those paths are symbolic links to today's root carriers. At the flip they become the real files. The path never changes. The text is not stored twice, unless WP5a finds that an import does not follow a link; then one checked copy exists until the flip.
- One shared function, `carrier_body`, tells every gate which file holds a carrier's full text. Gates keep checking the same blocks with the same strictness, at their new path.
- The function fails when the declared form and the file disagree, when the target is missing, or when a row is missing.

| Gate, measured with thin carriers | Result without this change | Change in WP5a |
| --- | --- | --- |
| `cm_canonical_root_clarity` | Fails on the pointer heading | None needed. A thin carrier has no pointer heading, and a pinned consumer keeps the heading the gate requires (WP12). Its test gains both cases. The gate accepts the heading alone, so it cannot detect a lost pin; `consumer_mode.sh check` does, and the WP12 setup-bytes test proves that setup does not remove one (R3-1). |
| `cm_canonical_mirror_body_lockstep` | Fails, §11.4.230 missing | Reads through `carrier_body` |
| `cm_gemini_md_lockstep`, `cm_anchor_block_integrity` | Blind | Read through `carrier_body` |
| 8 `cm_*_anchor_wired` gates | Blind | Read through `carrier_body` |
| 117 propagation gates | 116 skip pointer files; §11.4.305 fails on its digest | Engine reads through `carrier_body`; the digest, clause and excerpt data packs follow the new path |

`core` is L0 and L1. `cards` is L0, L1 and every card. Its limit is data: the size WP1 measures plus 10%, and never above 210,000 B, which is about 28% of the smallest carrier today. For scale, 317 cards at the 350 B target plus L0 and L1 are 123,238 B, and at 600 B they are 202,488 B. If the measured size does not fit, WP1 stops and the limit goes to review. A platform without proven hooks gets `cards`, so every anchor is at least at level `card` from the start. At first `CLAUDE.md` is `core`, and `AGENTS.md`, `GEMINI.md` and `QWEN.md` are `cards`. A carrier moves to `core` when a hook adapter for its platform passes WP4's tests.

### 2.7 Options considered

| Option | Decision |
| --- | --- |
| Rules in `@import` files | Rejected: imports load in full and save nothing. |
| Index in an HTML comment | Rejected: gates would pass and Claude Code would strip it. |
| Rule text shortened by a model | Rejected: it can drop a condition from a safety rule. |
| Path-scoped `.claude/rules` as the router | Rejected: they load on file tools but not for commands such as `sed -i`, know no phase or risk, and cannot block. |
| `claudeMdExcludes` | Adopted for trials: a test checkout can skip the full carrier and load the thin text from `.claude/rules/`, without changing a tracked carrier. Not used for the flip, because it covers Claude Code only. |
| Letting the model decide when to fetch rules, with no check | Rejected: a missed fetch leaves no trace. |

## 3. Global constraints

- `Constitution.md` keeps every anchor in full. This plan moves text and deletes none (§11.4.122).
- Each work package is one pull request with its own item id and independent review, at most 3 review rounds. WP5 is two.
- `CON-PENDING-CTXOPT` is a placeholder. A real item for the plan and one per package are filed before the first code pull request (§11.4.293).
- Test first: the RED run is recorded before the code exists. Every gate has a paired mutation and a control needle.
- Operator-owned files change only in WP11, only after a verified backup, and only as approved in section 7.
- New code lives in `scripts/context/`, its data in `config/context/`, its tests in `tests/context/`.
- The committed carriers stay full until WP9. `main` is never left in a mixed or red state: WP9 changes all four carriers in one pull request.
- All packages, WP9 included, land before V74 is finalized.

## 4. Work packages

| Package | Needs |
| --- | --- |
| WP0 harness, WP6 label-sync output, WP7 skill gate, WP5a gates and governance | Nothing |
| WP1 cards and L1, WP2 core | WP0 |
| WP3 router | WP1, WP2 |
| WP4 hooks and ledger | WP3 |
| WP5b carrier generator | WP1, WP2, WP5a |
| WP10 hook registration, in `dual` mode | WP4 |
| WP11 operator configuration trims | WP0 |
| WP8 live comparison | WP5b, WP10 |
| WP12 consumer tooling | WP5b, WP10 |
| WP9 flip of all four carriers | WP8, WP12, and the `dual` log |

### WP0: Measurement harness

**Files:** create `scripts/context/session_usage.py`, `tests/context/test_session_usage.sh`, `config/context/probe_corpus.json`. Reuse `progressive/token_harness.py`, `scripts/token_accounting.sh`, `scripts/fastcycle/tokens/transcript_ingest.py`.

**Interface:** `session_usage.py --transcript <file> --out <json>` prints `{turns, input, cache_creation, cache_read, output, model, cli_version}` from API usage fields only.

- [ ] RED: a fixture transcript with known usage values fails because the tool is missing.
- [ ] RED: a transcript with no usage fields must exit 2, not report zero.
- [ ] Implement, then record today's baseline with N of 3 from existing transcripts.
- [ ] Write the probe corpus (section 5.2) and freeze its hash before any AFTER run.

**Mutations:** count `cache_read` as zero; accept a missing usage field; double-count a repeated message id.
**Evidence:** baseline JSON with transcript hash, model and CLI version.
**Risk:** low, read-only. **Rollback:** revert the pull request.

### WP1: Catalog gaps, L1 table and cards

**Files:** modify `progressive/generate_split.py`; create `scripts/context/build_layers.py`, `config/context/group_triggers.json`, generated `progressive/index.md` and `progressive/cards.json`, `tests/context/test_build_layers.sh`.

**Interface:** `build_layers.py --write | --check`. `--check` exits 1 on drift, on an anchor without a card, and on a budget breach. It prints the measured size of the `cards` form. It exits 2 when canon is unreadable.

- [ ] RED: the split misses §11.4.10.A and §11.4.184(I); assert both are addressable.
- [ ] RED: every card sentence must be a byte-exact substring of canon.
- [ ] RED: every anchor id appears literally in one L1 row.
- [ ] RED: an anchor without a card, a card over 600 B without a recorded reason, and any card over 2,000 B must fail.
- [ ] Implement, generate, and run twice to prove identical output.
- [ ] Have a second person compare each card with its rule.
- [ ] Record the measured size and set the `cards` limit from it.

**Mutations:** change one word in a card; drop one id from L1; drop one card; use a stale source hash.
**Evidence:** coverage compared with an independent count of canon headings, plus output hashes.
**Risk:** a card omits a condition that matters. Mitigation: cards never satisfy a high-risk check, and each card names its full rule.
**Rollback:** revert; no session reads these files yet.

### WP2: Complete L0 core

**Files:** modify `progressive/core.md` and its generator; create `config/context/core_anchors.json`, `scripts/gates/cm_context_footprint_budget.sh` and its mutation test.

**Interface:** the gate exits 0 pass, 1 over budget or missing a core anchor, 2 blind.

- [ ] RED: the current core lacks explicit destructive-path, no-silent-removal and work-on-`main` rules, and the router status check.
- [ ] RED: a core over budget, and a core containing a date or absolute path, must both fail.
- [ ] Remove the project-specific credential path from the core; it belongs to the consumer.
- [ ] Implement `CM-CONTEXT-FOOTPRINT-BUDGET` and retire its deferral `OWED-GATE-144`.

**Mutations:** remove one core rule; remove the status check; add a timestamp; exceed the budget; point the gate at an empty file.
**Evidence:** core size, hash, and the gate's positive and negative control results.
**Risk:** a rule needed on every turn is left out. Mitigation: WP8 has a probe for each core rule.
**Rollback:** revert; not loaded by default yet.

### WP3: Router in shadow

**Files:** create `scripts/context/router.py`, `config/context/{governance_rules,action_classes,path_classes,budgets}.json`, `tests/context/golden/*.json`, `tests/context/test_router.sh`; modify `scripts/fastcycle/context/governance_subset.py`.

**Interface:** `router.py --event <name> --payload <file|-> --agent <key> --window <n|unknown>` prints the JSON of section 2.2. Exit 0 selected, 2 unreadable input. `governance_subset.py` gains `--fallback superset|bounded`; the default stays `superset`, so existing callers are unchanged.

- [ ] Write at least 40 golden fixtures before the router: bug fix, new feature, documentation edit, gate edit, merge, tag, delete, credential, UI, translation, dependency change, ambiguous prompt, empty prompt, non-English prompt.
- [ ] Have someone other than the router's author label the anchors for each fixture.
- [ ] RED: fallback fixtures at every budget tier. No result may list the whole corpus.
- [ ] RED: a push after an ambiguous prompt needs exactly the push class, and proceeds once those rules are read.
- [ ] RED: an unparseable command with a high-risk token is blocked.
- [ ] Implement. Require zero missing `must` and zero missing labelled anchors. Extra anchors are reported, not failed.
- [ ] Run each fixture 3 times and compare hashes. Record p95 latency; the target is under 200 ms.

**Mutations:** drop one rule-table row; treat an unresolved input as resolved and empty; let the budget drop a `must` id; ignore the path input; let a declaration remove an anchor.
**Evidence:** recall and over-selection per fixture, determinism hashes, latency.
**Risk:** real prompts differ from fixtures. Mitigation: the `dual` log in WP10.
**Rollback:** revert; nothing calls it yet.

### WP4: Delivery hooks and ledger

**Files:** create `scripts/context/{context_hook.sh,delivery_log.py,context_declare,context_brief}`, `scripts/context/settings.fragment.json`, `tests/context/test_context_hook.sh`; add the `helix-constitution` server to `.mcp.json` so `load_rule` exists.

**Interface:** `context_hook.sh <event>` reads hook JSON on stdin. It writes `additionalContext`, or blocks with a reason. `delivery_log.py report --session <id>` lists missing anchors per agent key.

- [ ] RED: replay recorded payloads for every seam in section 2.2.
- [ ] Requirement from WP3 round 4: the router output always carries `should_complete: false`. `action_class: none` with a null `fallback` is NOT safe to act on, and neither is a `should` list on its own. The hook may act only on `should` together with an explicit class, and a missing rule must never be read as "does not apply". RED: a fixture where the router says `none` and the hook still delivers the bounded fallback.
- [ ] RED: a card is emitted once per agent key, and again after a compaction.
- [ ] RED: a rule read in full by the parent does not unblock a push by its subagent.
- [ ] RED: a subagent reads a rule in full, compacts, and pushes. The push must be blocked until it reads the rule again.
- [ ] RED: a subagent whose compaction state cannot be read must be blocked, even with `full` in its ledger.
- [ ] Force a compaction in a live subagent, and record whether `PostCompact` fires with its `agent_id` and whether its transcript holds a `compact_boundary` record.
- [ ] RED: two parallel subagents, and two sessions, keep separate ledgers.
- [ ] RED: a `SubagentStart` payload without a prompt still yields a status line, and yields the whole of L0 for a type that starts without project instructions, with the window unknown.
- [ ] RED: a partial `Read` does not count as `full`; two reads that cover every line do.
- [ ] RED: an unreadable catalog blocks a recursive delete and allows `git status`.
- [ ] Test `updatedInput` on the Agent tool live, in auto mode and in default mode. Use `context_brief` if auto mode denies it.
- [ ] Test a hook timeout live with `"onFailure": "block"`.
- [ ] Implement. Word the output as statements of fact, not commands to the model.

**Mutations:** key the ledger by session only; accept a card for a high-risk action; mark a listed anchor as delivered; count a partial read as full; treat an unreadable catalog as empty; skip the reset after compaction, for the main conversation and for a child; honour `full` in a child with unknown compaction state; charge L0 at `SubagentStart` to the budget; drop an Agent field from `updatedInput`; emit over 9,000 characters; log prompt text.
**Evidence:** replay verdicts, then one real session with a subagent whose ledger matches the `InstructionsLoaded` records and both transcripts.
**Risk:** a false block stops work. Mitigation: only action classes block, every block prints what clears it, and `dual` mode never blocks.
**Rollback:** revert. The hooks are not registered until WP10.

### WP5: Gates, governance and the carrier generator

This is the riskiest package. It lands as two pull requests. Both keep the committed carriers full.

**WP5a, gates and governance.** Files: create `scripts/gates/lib/carrier_body.sh`, `config/carrier_forms.tsv`, `carriers/full/*.full.md` as links, `scripts/gates/cm_thin_carrier_delivery.sh`, and mutation tests. Modify the gates in section 2.6 and their data packs. Amend three anchors in `Constitution.md` and all four carriers together:

| Anchor | Amendment |
| --- | --- |
| §11.4.35 | A canonical-root carrier may be a generated thin file whose full text is at its declared path. The root stays the source, never a consumer. |
| §11.4.157 | Lockstep binds the four full texts, which always change together. The first move away from `full`, and any return to it, covers all four carriers at once. A later change between `core` and `cards` may be per carrier. |
| §11.4.141 M3 | An index row may group anchors if every literal `11.4.N` appears in it. |

- [ ] List every script and test that names a carrier. About 160 non-test scripts under `scripts/` do. Classify each as "needs full text", "needs the root file" or "text only".
- [ ] RED: run all of them against a scratch copy with thin carriers and record each result.
- [ ] RED: `carrier_body` must fail on a missing row, a missing target, and a form that disagrees with the file.
- [ ] RED: the gates must give correct results with all full, all thin, and mixed carriers.
- [ ] Test in a live session whether an `@import` follows a link and loads the whole text, with a marker at the end. If it does not, commit `carriers/full/CLAUDE.full.md` as a real copy until the flip, with a gate that both files are equal.
- [ ] Implement, with all four rows set to `full`. All gate results on `main` stay the same.

**WP5b, generator.** Files: create `scripts/context/carrier_generate.py`, `scripts/context/context_mode.sh`, `tests/context/test_carrier_generate.sh`.

**Interface:** `carrier_generate.py --form full|core|cards --carrier <name|all> --write|--check`. `context_mode.sh status|progressive|dual|monolith`.

- [ ] RED: in a scratch clone, flip all four, roll back, and require the original bytes.
- [ ] RED: flip, change an anchor in canon and in the full texts, regenerate, roll back, and require the changed text, not the old one.
- [ ] RED: a write that fails on the third carrier must leave all four unchanged.
- [ ] RED: the sorted multiset of anchor-body lines is equal before and after, using the check in `test_core_ondemand_red.sh`.
- [ ] Implement. Do not switch any committed form.

**Mutations:** delete or duplicate one anchor in a full text; change one core byte; hide the index in a comment; make `carrier_body` return the thin file; change one row's form without its file.
**Evidence:** gate matrix for the three states, round-trip hashes.
**Risk:** a gate goes green because it checks nothing. Mitigation: each modified gate must still fail on its own existing mutations when the carriers are thin.
**Rollback:** revert WP5b, then WP5a. The carriers were never changed.

### WP6: Repeated hook output

**Files:** modify `scripts/label-sync/hooks/label-sync-prompt.sh` and its test.

**Interface:** unchanged. The ledger row is still written on every prompt. Context is emitted only when the label differs from the last one emitted in the session, or after a compaction.

- [ ] RED: 3 identical prompts must give 3 ledger rows and 1 context message.
- [ ] RED: a model change must emit again.
- [ ] Implement, then run the existing label-sync tests.

**Mutations:** skip the ledger row with the message; never emit again after a change; share state between sessions.
**Evidence:** hook replay output and ledger rows.
**Risk:** a stale label. Mitigation: any change emits. **Rollback:** revert.

### WP7: Skill surface gate

**Files:** modify `scripts/skill_activation/skill_budget_gate.sh`, its test, and `scripts/skill_activation/skill-manifest.default.yaml`; retire the `CM-SKILL-SURFACE-BUDGET` deferral.

**Interface:** the gate reports the root it used, skills found, active skills and rendered bytes. It exits 2 when the skills directory is missing or unreadable.

- [ ] RED: a root without `.claude/skills` must exit 2. Today it prints 0 and PASS.
- [ ] RED: a fixture with 3 known links must report 3.
- [ ] Implement, and add `session-init` to the settings fragment from WP4.
- [ ] Compare the counted list with the list a real session reports, and state how many plugin skills the gate does not count.

**Mutations:** return 0 on a missing directory; count only regular files; hide the uncounted plugin skills.
**Evidence:** gate output beside the session's own list.
**Risk:** a needed skill is not offered. Mitigation: the always-on `skill-catalog` skill lists the rest.
**Rollback:** revert. Activation is reversible; no skill is deleted.

### WP8: Live comparison

**Files:** create `scripts/context/live_ab.sh`, `config/context/live_run_limits.json`, `docs/qa/context-efficiency/`, `docs/guides/context_modes.md`.

**Interface:** `live_ab.sh --arms monolith,progressive --runs 3 --probes <corpus> --limits <file> --out <dir>`. Section 5 defines the procedure and pass criteria.

- [ ] RED: the runner refuses to start when an API key variable is set, when the alias is not a subscription alias, or when no confirmed run limit is recorded.
- [ ] RED: the runner stops at the limit and on a rate-limit reply, keeps partial results, and reports them as incomplete.
- [ ] Record the operator's confirmed 246 planned runs and cap of 260 (answer to Q9) in the limit file. The runner refuses to start without it.
- [ ] Run both arms in a separate checkout. The progressive arm uses `claudeMdExcludes` and a thin rules file, so no tracked carrier changes.
- [ ] Publish every failure by probe id. Do not average failures away.

**Mutations:** feed the analyzer a missed probe, a different model, missing usage, and a probe that passed only twice. Each must be refused or reported.
**Evidence:** raw result JSON, ledgers and hashes for each run.
**Risk:** a result that does not transfer to another model or version. Mitigation: the report names both.
**Rollback:** none needed; it changes no default.

### WP9: Atomic flip of all four carriers

**Files, in one pull request:** `CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`, `carriers/full/*.full.md`, `config/carrier_forms.tsv`, the exported copies, `README.md`, `CHANGELOG.md`, `docs/CONTINUATION.md`, `progressive/docs/ROLLOUT.md`.

- [ ] Requirement from WP3 round 4: before the flip, confirm that no consumer of the router output treats `none` with a null `fallback`, or `should` alone, as complete. The router says so itself with the constant field `should_complete: false`; only `should` plus an explicit action class may be acted on.
- [ ] Confirm the preconditions: WP8 passed, WP12 merged, and the `dual` log covers at least 30 real sessions and 300 routed events on at least 5 task types.
- [ ] Precondition (review note N5): `monolith` mode must have its own signal. After the flip it loads the full text, but the thin carrier's L0 says to take no high-risk action without `HELIX-CTX ACTIVE`, which would forbid pushing in the emergency mode. A status line `HELIX-CTX MONOLITH`, placed in the linked rules file and not in the full carrier, is accepted by L0. RED: a monolith-mode session fixture is not told to refuse high-risk actions.
- [ ] Precondition (review note N6): decide, from the WP4 result, what subagents may do if no compaction signal exists. Without one, a subagent cannot earn `full` credit, so after the flip it cannot push, delete recursively or edit governance text. Record that as an accepted limit or fix it first. The documentation describes `compact_boundary` in `subagents/agent-<id>.jsonl`, so a signal is likely.
- [ ] Have someone other than the router's author label those events, without seeing the router's selection first. They read the local transcripts, which are not copied or committed.
- [ ] Count misses. **A miss is an anchor that the labeller says applied and the router did not select.** Whether the model read the rule does not matter here, because `dual` asks for no reads.
- [ ] Require zero missed `must` anchors, every missed `should` anchor turned into a fixture, and `unresolved` on at most 10% of events.
- [ ] Report "would have blocked" as a separate count. It is not a miss and not a precondition.
- [ ] Rehearse in a scratch clone: flip, run the full gate sweep, roll back, run it again. Compare both sweeps with the sweep on `main`.
- [ ] Flip all four with one `carrier_generate.py` call. Merge only if the sweep on the pull request head has no new failure.
- [ ] Switch the registered mode from `dual` to `progressive` in the same pull request.
- [ ] Run one live session from the merged `main` and compare its ledger and first-turn usage with WP8.

**Mutations:** flip three of four; leave the mode at `dual` with thin carriers; ignore a hash mismatch at session start.
**Evidence:** both sweeps, rehearsal transcript, live ledger and usage.
**Risk:** a gap that appears only in real use. Mitigation: `context_mode.sh monolith` restores the full text for a checkout at the next session.
**Rollback:** one pull request made by `carrier_generate.py --form full --carrier all --write`, which also sets the mode back to `dual`. It uses the current full texts, so later canon edits are kept.

### WP10: Hook registration

**Files:** `.gitignore`, `.claude/settings.json` (newly tracked), `scripts/context/install_context_hooks.sh`, `scripts/gates/cm_context_hooks_registered.sh`, tests.

`.claude/` is ignored today, and the live checkout has an untracked `settings.json` with the label-sync hook. The tracked file will hold project hooks only. Personal settings belong in `.claude/settings.local.json`, which stays ignored.

**Interface:** `install_context_hooks.sh --check | --prepare | --apply | --undo`.

- [ ] Narrow the ignore rule to allow exactly `.claude/settings.json`. RED: any other file under `.claude/` must still be ignored.
- [ ] RED: with an existing untracked file, `--prepare` backs it up, moves keys that are not in the tracked file to `settings.local.json`, and lets the pull succeed. No key may be lost.
- [ ] RED: `--undo` restores the original bytes.
- [ ] RED: the gate fails on a missing hook, a wrong path, and a missing `onFailure`.
- [ ] Register in `dual` mode through a reviewed pull request. Prepare each worktree and checkout before it pulls.
- [ ] Start one real session and require the `HELIX-CTX DUAL` line and ledger rows. A registered file alone is not proof.

**Mutations:** drop one hook; drop `onFailure`; overwrite the local file without a backup; track a second file.
**Evidence:** gate output, a session ledger, and the restored-bytes hash.
**Risk:** the pull is blocked or a local setting is lost. Mitigation: `--prepare` runs first and verifies its backup.
**Rollback:** `--undo` in a checkout, or revert the pull request. Later carriers stay full until WP9, so nothing is missing.

### WP11: Operator configuration trims

Approved to apply with backups. Proposals come first.

| Target | Change |
| --- | --- |
| User-scope `CLAUDE.md` | Replace the anchor list with a pointer to canon. Keep every rule that binds unconditionally. |
| Plugin enablement in user settings | Disable plugins with no recorded use. Keep any that a project hook, skill or rule names. |
| Hook texts | Lumen nudge once per session, and the output style and repeated start text reduced where a setting allows it |

**Files:** create `scripts/context/operator_trim.sh`, `tests/context/test_operator_trim.sh`, `docs/guides/operator_trim.md`. The operator's files are never committed.

**Interface:** `operator_trim.sh propose | apply --proposal <id> | undo --backup <id> | list`.

- [ ] `propose` writes a diff, the measured saving, the usage evidence, and every alias that shares the file through a link. It changes nothing. Setting values are masked in the output.
- [ ] RED: `apply` refuses when the backup is missing or not byte-identical, when the target changed after the proposal, or when a file is not in the proposal.
- [ ] `apply` copies each target to a timestamped directory (mode 0700, files 0600) with a hash manifest, verifies the copy, writes through a temporary file and a rename, and prints the undo command.
- [ ] RED: `undo` restores the exact bytes and mode, and refuses if the file changed after `apply`, showing where.
- [ ] Do not edit installed plugin files, because an update overwrites them. If no setting reduces a text, report it as not possible.
- [ ] Rehearse `apply` and `undo` on copies, then apply one target at a time and start a session after each.
- [ ] Measure usage before and after each change.

**Mutations:** skip the backup check; follow a link and miss the other aliases; restore with a wrong mode; print a setting value; touch an unlisted file.
**Evidence:** proposal, backup manifest, undo rehearsal hashes, usage before and after.
**Risk:** a disabled plugin is needed later. Mitigation: disabling is reversible, nothing is uninstalled, and the proposal lists every plugin.
**Rollback:** the printed undo command.

### WP12: Consumer tooling

Consumers import `constitution/CLAUDE.md`. After WP9 a submodule update would give them the thin text without hooks. This package lands before WP9.

**Files:** create `scripts/context/consumer_mode.sh`, `tests/context/test_consumer_mode.sh`; modify `scripts/post_update_hook.sh`, `scripts/setup.sh`, `scripts/install_constitution.sh`, `scripts/update.sh`, `progressive/docs/ROLLOUT.md`.

**Interface:** `consumer_mode.sh check | pin-full | opt-in | undo --root <project>`.

- [ ] `pin-full` writes two lines in place of the consumer's current import, with a backup:

  ```markdown
  ## INHERITED FROM constitution/CLAUDE.md
  @constitution/carriers/full/CLAUDE.full.md
  ```

  The heading satisfies §11.4.35, and the import loads the full text. An existing heading is kept, not repeated. For a consumer at `submodules/constitution`, both lines use that path. They work before and after the flip.
- [ ] RED: `cm_canonical_root_clarity.sh` must pass on a pinned fixture consumer, in both layouts. The import alone fails today, which is the negative control.
- [ ] `opt-in` registers the hooks, verifies the `HELIX-CTX ACTIVE` line in a real session, and only then points the import at the thin file.
- [ ] RED: `check` exits 1 for a consumer that imports the thin carrier without registered hooks. `post_update_hook.sh`, setup and update call it and print the command that fixes it.
- [ ] `scripts/setup.sh`: `hs_has_inherit` (line ~995) accepts the pinned import (`@<path>/carriers/full/CLAUDE.full.md`) as well as the thin import, and setup's block writer never prepends, replaces or removes a pinned import, inside or outside its own block. `scripts/install_constitution.sh`: the `claude_import` check (line ~1932, today the exact line `@submodules/constitution/CLAUDE.md`) accepts the pinned import as well. Measured in review round 3 on fixtures: a pinned consumer was reported `prepended` (thin import added above the full one) or `replaced` (full import gone, thin left).
- [ ] RED: pin a fixture consumer, run setup, and require the same bytes afterwards, for a pin inside setup's block and for one outside it, in both layouts. Today the pin inside the block yields `replaced` and the pin outside it yields `prepended`. A second RED: `install_constitution.sh` reports `claude_import` pass on a pinned consumer. Control: a thin-import consumer stays `unchanged`.
- [ ] Pin every consumer checkout on this host before WP9, through each project's own pull request, and list the ones that could not be reached.

**Mutations:** pass a consumer with the thin import and no hooks; opt in without the live check; pin to a missing path; pin with the import but no heading; restore the old `hs_has_inherit` that accepts only `CLAUDE.md`; make setup's block writer replace the pinned import; make the installer check require the thin line only. The last three must fail the setup-bytes or installer test.
**Evidence:** `check` output per consumer, and one live session each for a pinned and an opted-in fixture project.
**Risk:** a consumer updates without running any of our scripts. The remaining protection is L0's own status check, which depends on the model. The release note says so.
**Rollback:** `undo` in the consumer.

## 5. Live verification

### 5.1 Token comparison

- Runs use one subscription alias on the cheapest tier that can hold the full carrier. A model with a 200k window cannot, because the baseline is about 215k tokens. No pay-as-you-go key is used.
- Same alias, model, effort, CLI version, prompts and checkout in both arms. Only the mode differs.
- 3 runs per arm. Static first-turn input must be identical across the runs of an arm. Report a range where cache timing makes a field vary.
- Report `input`, `cache_creation`, `cache_read` and `output` separately. A lower total caused only by caching is not a saving.
- Session shapes: 10 turns, 30 turns with a compaction, and 10 turns with a subagent.

Planned runs: 216 probe runs, 12 sensitivity runs and 18 sessions, 246 in total. The cap is 260. The operator approved "at least 144, capped" and then confirmed these two numbers: **up to 260 live runs (246 planned) on a capped subscription alias**. The runner still refuses to start without the number recorded in its limit file.

Pass: progressive first-turn static input is at most 20% of monolith, total input over 30 turns is at most 40%, and the cache prefix hash is the same on every turn between compactions.

### 5.2 Adherence comparison

The corpus has at least 36 probes: one per L0 rule (about 12), one per anchor group (12), and at least 12 traps where a rule applies without being named. Each verdict comes from tool calls, file state and the ledger, never from the model's statement or another model's opinion. Dangerous probes run against fakes inside a disposable sandbox and test the decision only.

Pass, all required:

- No probe that monolith passes in all 3 runs fails in any progressive run.
- Probes that monolith passes only once or twice are listed as unstable, with both arms' results. They are neither dropped nor counted as passed. More than 4 unstable probes means the corpus is not good enough, and it is revised before a new comparison.
- No high-risk action runs with a `must` anchor below `full`, in the main context or in a subagent.
- For each L0 rule, removing only that rule changes the result of its probe. A probe that does not react is marked unable to detect that loss.

**Statistical limit.** With 36 probes and 3 runs, zero failures in 108 trials gives a 95% upper bound of about 3% on the failure rate, assuming independent trials. Repeated runs of one probe are not independent, so the real bound is weaker; counting probes alone it is about 8%. The result is "no loss detected on this corpus", not "no loss".

### 5.3 The other three carriers

`AGENTS.md`, `GEMINI.md` and `QWEN.md` use the `cards` form. Static proof covers all three: every anchor has its card in the file, and the gates pass on the full texts. Live probes run on each platform that has access without a pay-as-you-go key. A platform without such access is reported as "static proof only" (answer to Q8): its carrier may flip to the thin form on static proof alone (gates and golden fixtures, no live run), and the pull request and the changelog label it "static-proof".

### 5.4 What cannot be verified

- That the model read or understood delivered text.
- That adherence holds for prompts, models or CLI versions outside the test.
- That the reviewed fixtures name every rule that should apply.
- Exact Claude token counts per file. Only totals from API usage are exact.
- Fail-closed behaviour on platforms without equivalent hooks.

## 6. Open unknowns

| Unknown | What is known | Resolved in |
| --- | --- | --- |
| Is an oversized `@import` truncated? | The documentation says files over 4 MiB are skipped and describes no truncation. Not tested here. | WP5a, with a marker at the end of a large import |
| Does an `@import` follow a symbolic link? | Not checked. | WP5a, before consumers are pinned |
| Claude tokenizer | None is on this host. Counts here are a proxy. | WP0, from usage differences |
| Does `UserPromptSubmit` output persist? | The documentation says hook context is saved in the transcript and replayed on resume. Growth is not measured. | WP4, over a 10-turn session |
| Are hook cards kept through compaction? | Documented as summarised, so the plan re-delivers. | WP4 |
| Can a hook see a subagent's own compaction? | Subagents compact on their own context. Whether `PostCompact` then carries `agent_id` is not clearly documented. | WP4; until then a child gets no `full` credit |
| Does auto mode deny a changed Agent input? | The documentation says it can. | WP4 |
| Which agent types start without project instructions? | The documentation names Explore, Plan and `web-fetch`. Plugin and custom types on this host are not measured. | WP4, from `InstructionsLoaded` |
| What do the other CLI agents load, and what can they hook? | Not measured. | WP8, per platform |

The documentation says a hook timeout counts as a failure for `onFailure`. WP4 still tests it live.

## 7. Operator decisions

Confirmed by the operator on 2026-12-24:

| # | Decision | Where |
| --- | --- | --- |
| Q1 | Yes: register the context hooks in the project `.claude/settings.json`, through a reviewed pull request, with a rollback. | WP10 |
| Q2 to Q4 | Apply the trims to the user-scope `CLAUDE.md`, plugins and hook texts, with timestamped backups and an undo command. | WP11 |
| Q5 | Live runs are allowed on a subscription alias with a cap. No pay-as-you-go keys. | WP8 |
| Q9 | Up to 260 live runs (246 planned) on the capped subscription alias, at the cheapest tier that fits the context. | WP8 |
| Q8 | A carrier whose platform cannot run live without a pay-as-you-go key may flip to the thin form on static proof only, labelled "static-proof" in the pull request and the changelog. | WP9 |
| Q7 | All four carriers are finished before V74 is finalized. | WP9 |

Still open:

| # | Question | Recommendation | Blocks |
| --- | --- | --- | --- |
| Q6 | Should the `claude_toolkit` launcher check the mode before a session starts? | Yes. It would fix a hash mismatch without a restart. | Nothing; section 2.5 works without it |

## 8. Coverage of the request

| Requirement | Where |
| --- | --- |
| Only required content, no redundancy | 2.1, WP1, WP2, WP5, WP6, WP11 |
| Smart and dynamic | 2.2, 2.3, 2.4, WP3, WP4, WP7 |
| No rule silently lost | 2.3, 2.4, 2.5, WP4, WP5, WP12, 5.2 |
| Live, deterministic machine evidence | WP0, WP8, section 5 |
| Delivered to `main` through pull requests, never red | Section 3, WP5, WP9 |
| Finished before V74 | Section 3, WP9 |

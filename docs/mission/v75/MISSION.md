# Mission v75 — Full Corpus Completion

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-06T17:00:00Z |
| Status | active |
| Status summary | Phase 0 inventory complete; phases 1-8 planned |

## The mandate (operator, 2026-12-06)

> Gather ALL workable items and ALL knowledge about issues or unfinished work (features,
> changes, improvements, anything we wanted to do at all). Then perform exhaustive seeking for
> anything forgotten, missed or lost during the time — process all prompts we have ever given —
> and obtain all possible features to the smallest details, issues or changes not fully
> completed. Then perform exhaustive investigation and analysis to find further issues, gaps,
> shortcomings, weak spots, danger zones. Sort it all out, fully organized into phases and tasks
> using the full SpecKit lifecycle and Superpowers via the Superspec bridge, and execute the
> cycles. Final result: everything fully completed, nothing untouched or unfinished, all covered
> with exhaustive tests — all 10+ test types. Everything LIVE tested, validated and verified
> FULLY DETERMINISTICALLY against MACHINE-PRODUCED rock-solid evidence. No faulty or false
> results, no bluff, no AI slop. All documentation extended, updated, in sync + materials
> (graphs, diagrams, schemes, SQL definitions, templates). Anything spotted along the way fully
> treated. Subagent-driven, max 30 agents. Release to all Git providers. Then on LLM Catalog run
> the update script against the latest production codebase and perform exhaustive LIVE testing;
> gather issues, repeat until LLM Catalog cannot detect any issue. Finally both Constitution and
> LLM Catalog merged to main via the PR system.

## Phase 0 — Inventory (COMPLETE)

Measured 2026-12-06:

| Source | Count |
|---|---|
| Tracker items | **621** |
| — Queued | 474 |
| — In progress | 38 |
| — Ready for testing | 16 |
| — Reopened | 2 |
| — Operator-blocked | 2 |
| — Closed | 89 |
| SpecKit specs | 1 (`001-v74-production-readiness`, **60 open tasks**, 0 done) |
| Session transcripts (every prompt) | **257 jsonl** across 2 session dirs |
| Research/mission/plan docs | 88 |
| Open-item markers | TODO 113 files, FIXME 37, HACK 3, "not implemented" 38, NotImplemented 6 |

### Finding F0-1 (real defect, found during inventory)

`docs/requests/history.md` contains **4 entries** against **257 session transcripts**. The
§11.4.208 / §11.4.210 auto-capture hook has never been running. Every prompt of this project's
history is un-recorded except four. This makes "process all prompts we have ever given"
depend on transcript archaeology rather than the mandated ledger — exactly the failure
§11.4.210 was written to prevent.

## Phase 1 — Prompt archaeology (every prompt, every request)

Extract every operator request from the 257 transcripts, deduplicate, and classify each as
DONE / PARTIAL / NOT-STARTED / OBSOLETE. Output: one row per distinct request.

## Phase 2 — Gap / danger-zone audit

Beyond tracked items: TODO/FIXME/HACK/"for now"/placeholder inventory with a decision each
(fix now / track / justify); gates that cannot fail; tests that are assertions-free; docs that
contradict code; dead code; danger zones per §11.4.261's closed vocabulary.

## Phase 3 — Consolidate into SpecKit + Superspec phases

Fold phases 1+2 findings into `specs/002-full-completion/` with tasks, acceptance criteria,
and the 10+ test-type matrix per feature.

## Phase 4 — Execute cycles

Subagent-driven PWU pipeline (§11.4.58), max 30 agents, disjoint file scopes.

## Phase 5 — Verify

All 10+ test types, LIVE, deterministic (N>=3 identical), machine-produced evidence.
§11.4.185 manual QA as the final human gate, never as discovery.

## Phase 6 — Release

Full §11.4.40 retest, then release to every configured Git provider.

## Phase 7 — LLM Catalog loop

Run `update.sh` against the released constitution in llm_catalog, exhaustive LIVE testing,
gather every issue, loop until clean.

## Phase 8 — Merge both to main via PRs

Constitution and llm_catalog both landed through the PR system.

## Honest boundaries

- 621 items cannot all be CLOSED in one pass. The goal is *nothing left unassessed*: every one
  is either closed with evidence, tracked with a plan, or explicitly closed as obsolete with a
  reason. "Untouched" is the thing being eliminated, not "open".
- Phases 1-2 are read-only and parallelise well. Phase 4 is where wall-clock lives.

---

## Phase 0 finding F0-1 — resolved to CON-645, with new measurement

Not a new discovery: **CON-645** already tracks it ("The §11.4.210 operator-request auto-capture
hook is not wired"). My instruction in the payload was to cite the existing item rather than mint
a duplicate, so no new item.

### What I measured (not assumed)

| Check | Result |
|---|---|
| The append script exists | `scripts/label-sync/hooks/request_history_append.sh`, with a full §11.4.18 header and `docs/scripts/request_history_append.md` |
| Does it work when invoked directly? | **YES** — rc=0 on a synthetic payload; wrote a newest-first md block **and** a JSONL row carrying `accepted`, `timezone`, `prompt_sha256`, `prompt_bytes`, `redactions`, `track/alias/model/effort` |
| Does it redact secrets? | **YES** — a synthetic `ghp_AAAA…` + `AKIAIOSFODNN7EXAMPLE` payload left **no raw token** anywhere in the ledger |
| Is it called by any hook? | **NO** — the only `UserPromptSubmit` hook in `~/.claude/settings.json` is `codegraph prompt-hook` |
| Is there a project hook file? | `.claude/settings.local.json` exists with **no hooks**; no `.claude/settings.json` |

So the **seam is fully built and works**; only the wiring is missing. That is a smaller and more
precise problem than the item's title suggests.

### What I changed (local, and that is the problem)

Wired it for this host:

```json
// .claude/settings.json
{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command",
  "command":"bash \"$CLAUDE_PROJECT_DIR/scripts/label-sync/hooks/label-sync-prompt.sh\"",
  "timeout":15}]}]}}
```

**`.claude/` is in `.gitignore` (line 63).** So this wiring is local-only and does not travel
with a clone. That is the correct place for a host-specific hook — but it means CON-645 cannot be
closed by this change alone. The remaining work is to make the wiring *installable* from tracked
code (the `post_update_hook.sh` / `install_agent_extensions.sh` seam, §11.4.228(D)), which is what
CON-645 should now be narrowed to.

### Consequence for this mission

Phase 1's prompt archaeology reads 257 transcript files, not the ledger — because the ledger has
4 rows. If the hook is not installed on a host, "process all prompts we have ever given" has no
mechanical source. Recorded, not hidden.

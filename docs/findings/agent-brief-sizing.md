# Agent brief sizing — an entire wave was lost to over-scoped briefs

**Revision:** 2
**Last modified:** 2026-12-07T17:32:57Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## What happened

A backlog wave of 10 parallel agents was launched to work deferrals, anchor paired tests, docs gaps,
HelixQA, sweep coverage, Kimi login prep, badges, ambient-verdict and self-authorising exclusion.

**Every one of them timed out at 1800 s. Four artifacts confirmed lost:**

| Expected artifact | Outcome |
| --- | --- |
| `docs/mission/v77/WORK_AREAS.tsv` | lost to timeout |
| `docs/multi_subscription/claude_pool/Status.md` | lost to timeout |
| `docs/manuals/msub_manual.md` | lost to timeout |
| `scripts/agent_extensions/session_health_check.sh` | lost to timeout |

Worktree left clean: **0 uncommitted**, so nothing partial survived to salvage.

## Root cause

Each brief asked for a multi-file deliverable plus verification plus documentation, and several asked
for the agent to "do 8 anchors well" or "close as many as you can". At ~25-30 minutes of wall clock,
that is not a task — it is a project. The agents were still working, correctly, when the harness
killed them.

Compounding factor: this wave ran concurrently with three others on a 16-core host, reaching load 63
and contributing to the starvation that made every wall arrive sooner.

## The rule this produces

**Size every brief to fit inside the wall with margin.** Concretely:

| Bound | Value |
| --- | --- |
| Max deliverable files per agent | 2 (one primary, one companion) |
| Max items per agent | 3, not "as many as you can" |
| Explicit time budget stated in the brief | yes — "~20 minutes; report partial honestly" |
| Verification demand | one command, quoted — not a suite |

A brief that cannot complete in 20 minutes must be SPLIT, not lengthened, and never handed to an agent
that will be killed at 30.

## What worked in the same session

The waves that landed all had one narrow artifact each: the churn gate (one gate + one mutation test),
the determinism fix (one script + one doc), the v74 scope decision (three related files, one generator),
SpecKit 002 (one spec + one readiness note). Those completed.

The waves that failed all had a list of targets. **A list is a planner's artifact, not an agent's.**

## Honest boundary

Measured: the timeouts, the four missing artifacts, the clean worktree, the host load, and which waves
completed versus failed. **Not** measured: whether the agents would have finished with a longer wall or
a quieter host — both were contributors, but this record does not separate their weights.

## ADDENDUM 2026-12-08 — token rate is a second dimension of brief sizing

A live agent was observed consuming **214,572 tokens across 6 turns — ~35,000 tokens per turn.** At
that rate a 20-turn agent spends ~700k tokens on a task whose deliverable is one file.

The likely cause is the §11.4.141 discipline failing inside the agent: reading large files WHOLE rather
than targeted slices, and re-reading content already in context. Not confirmed — the agent was alive and
working, so it was not interrupted to inspect it, and guessing at a live agent's internals would be the
§11.4.6 error this document exists to avoid.

**The rule this adds to the sizing table:**

| Bound | Value |
|---|---|
| Tokens per turn | a brief should not invite whole-file reads; say "read the specific section", not "read the file" |
| Files per brief | name the files; do not say "find and read what is relevant" |

A brief that says "read the relevant files" authorises unbounded context. A brief that names three
files and one section bounds it. Same work, a fraction of the cost.

**Honest boundary:** the 35k/turn figure comes from the runtime's own per-run counters. Whether it is
whole-file reads, repeated reads, or a large system prompt is UNCONFIRMED.

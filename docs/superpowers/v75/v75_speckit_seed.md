# V75 SpecKit seed — one `/speckit-specify` description per epic

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — seeds only; each spec is created at kickoff, after the epic is accepted |
| Roadmap item | UNFILED - owed (V75 planning package) |
| Labels | `V75-E-NN` epics and `V75-P-NNN` items from [`v75_candidate_roadmap.md`](v75_candidate_roadmap.md); planning-local, never tracker ids. |

## Table of contents

- [How to use these seeds](#how-to-use-these-seeds)
- [Common constitution check (applies to every epic)](#common-constitution-check-applies-to-every-epic)
- [Common test-type coverage plan](#common-test-type-coverage-plan)
- [E-01 Id allocation and collision repair](#e-01-id-allocation-and-collision-repair)
- [E-02 Tracker truth pass](#e-02-tracker-truth-pass)
- [E-03 Host-derived limits everywhere](#e-03-host-derived-limits-everywhere)
- [E-04 Destructive-guard structural replacement](#e-04-destructive-guard-structural-replacement)
- [E-05 Gate proof by default](#e-05-gate-proof-by-default)
- [E-06 Gate-debt retirement](#e-06-gate-debt-retirement)
- [E-07 Fail-open hooks and swallowed errors](#e-07-fail-open-hooks-and-swallowed-errors)
- [E-08 One landing path](#e-08-one-landing-path)
- [E-09 Review-loop convergence](#e-09-review-loop-convergence)
- [E-10 Release train automation](#e-10-release-train-automation)
- [E-11 Live multi-agent harness](#e-11-live-multi-agent-harness)
- [E-12 Durable agent work](#e-12-durable-agent-work)
- [E-13 Deferred new capabilities (optional)](#e-13-deferred-new-capabilities-optional)

## How to use these seeds

1. Only after the epic is accepted by the operator and its tracker row exists (filed through the
   allocator), run `/speckit-specify` with the text in the epic's "Paste" block, prefixed with the
   real tracker id.
2. Before `/speckit-plan`, run the epic's research questions from
   [`v75_research_questions.md`](v75_research_questions.md) to their success criteria (§11.4.8,
   §11.4.150).
3. Every number in a seed is a lead measured on 2026-12-15; re-measure it in the spec's own research
   step (§11.4.6, §11.4.273).

## Common constitution check (applies to every epic)

| Anchor | What the spec must show |
| --- | --- |
| §11.4.224 | tests written and observed RED before the implementation |
| §11.4.292 / §11.4.294 | every defect reproduced live first; reproduction and investigation states recorded |
| §11.4.289 | no stub or fixture server as evidence; gate-logic fixtures labelled as such |
| §11.4.142 / §11.4.209 / §11.4.276 | independent Opus-xhigh review, R_max 5, structural replacement at round 5 |
| §11.4.297 / §11.4.288 / §11.4.299 | one PR per item, merge commit, landed on `main`, read back on every upstream |
| §11.4.227 | no new `CM-*` name without its seam or a registered deferral in the same change |
| §11.4.262 / §11.4.226 | machine-written evidence at the defect layer's class |
| §11.4.302 | every issue spotted during the epic filed as its own item |
| §11.4.287 / §11.4.10 | safe deletes, no secrets in any artefact |

## Common test-type coverage plan

Per §11.4.27 / §11.4.169, each spec lists which types apply and why any type does not:

| Type | Default for these epics |
| --- | --- |
| unit | always (gate logic, parsers) |
| integration | always (real git, real sqlite, real cgroup files) |
| e2e | through the real entry point (`release_all.sh`, `workable-items`, hook JSON on stdin) |
| mutation (§1.1) | always: author mutants + at least one reviewer-authored mutant (§11.4.194(6)(d)) |
| stress / chaos (§11.4.85) | concurrency epics (E-01, E-03, E-12) |
| security | E-04, E-07, E-08 |
| performance | E-05 (suite wall-clock), E-03 |
| live (§11.4.289) | E-11 only, inside a named window and budget |
| UI / UX | not applicable — the canon repository ships no UI (§11.4.3 SKIP with reason) |

## E-01 Id allocation and collision repair

**Paste:**
> Make workable-item ids impossible to issue twice across parallel agents, clones, worktrees and
> mirrors, and repair the existing collisions without renumbering. The allocator reserves an id
> atomically before any text uses it, refuses an id already written anywhere in tracked text or
> history, and works offline without a central server. Every known collision is linked with
> duplicate-of or recurrence links so every old reference still resolves.

- Binding anchors: §11.4.54, §11.4.214, §11.4.93, §11.4.95, §11.4.253 (idempotent reservation),
  §11.4.201 (the "used" scan must be control-needled).
- Acceptance outline: (1) two clones reserving concurrently against one remote never get the same id;
  (2) two remotes: behaviour stated and tested (V75-R-01); (3) a crashed reservation is reclaimable
  without reuse; (4) every listed collision resolves both meanings after linking; (5) a hand-typed new
  id in a commit message is refused by the gate.
- Extra test types: stress (100 concurrent reservations), chaos (kill during reservation).

## E-02 Tracker truth pass

**Paste:**
> Re-verify the premise of every open workable item and record explicit closure criteria for each, so
> the tracker states what is really open, what is stale and what done means. Items marked in progress
> with no live work vehicle are moved back to queued with a reason; items whose premise no longer holds
> are closed with the evidence-backed closure vocabulary.

- Binding anchors: §11.4.15, §11.4.33, §11.4.90, §11.4.148, §11.4.229, §11.4.302, §11.4.199.
- Acceptance outline: every open row carries closure criteria; a re-check record per row with its
  command; no row demoted without a recorded reason; counts before and after, control-needled.

## E-03 Host-derived limits everywhere

**Paste:**
> Every heavy runner (index writer, mutation sweep, full suite, agent dispatch) computes its memory,
> process and CPU budget from the cgroup it runs in and from live pressure, keeps a declared host
> reserve, and refuses to start when the budget does not fit, instead of using fixed numbers.

- Binding anchors: §12.6, §12.11, §12.12, §11.4.225, §11.4.291, §11.4.201(4).
- Acceptance outline: limits read from the files named in V75-R-03; nested-cgroup test with a tighter
  parent; refusal under synthetic pressure; no hardcoded limit literal remains in the runners touched.
- Extra test types: stress, performance (wall-clock vs the old fixed limits).

## E-04 Destructive-guard structural replacement

**Paste:**
> Replace the best-effort pattern checks of the destructive-path guard with class-wide rules: real bash
> glob semantics, any value the guard cannot compute that reaches a delete is refused, wrapper-agnostic
> detection of embedded commands, deep dot-dot chains and symlinked working directories resolved, and
> the helper's protected list equal to the guard's.

- Binding anchors: §11.4.287, §11.4.201, §11.4.252, `OWED-GATE-156`..`160`.
- Acceptance outline: every bypass class documented in §11.4.287(E) has a failing test before the change
  and a passing one after; false-positive survey over the repository's own scripts shows no new block
  without a recorded reason.

## E-05 Gate proof by default

**Paste:**
> Make every gate's paired mutation proof run by default: each change runs the proofs of the gates it
> touches, and every release candidate runs all of them; known-failure matching uses structured keys
> instead of substrings; no ambient environment variable can unlock a gate.

- Binding anchors: §1.1, §11.4.201, §11.4.227, §11.4.115(F), §11.4.135.
- Acceptance outline: proofs executed per candidate = all registered; a removed ambient unlock is
  observed to change no verdict except in the test harness that sets it explicitly; known-failure
  matcher rejects a near-miss name.
- Extra test types: performance (time budget measured on this host).

## E-06 Gate-debt retirement

**Paste:**
> Shrink the registered gate debt honestly: generate the missing propagation wrappers, give every
> detector-less gate name its own row with a decision (detector, duplicate, or retire with a removal
> citation), and decide how gates without a subject in this repository are recorded.

- Binding anchors: §11.4.227(A), §11.4.201(8) (the ratio must be validated against done), §11.4.122.
- Acceptance outline: deferral count strictly lower; no bucket row hides more than one name; each
  retired name cites its removal; ratio definition validated per §11.4.201(8).

## E-07 Fail-open hooks and swallowed errors

**Paste:**
> Make every guard hook and release step fail closed and report the real cause: a hook that cannot
> extract its input blocks with a reason, a release step that fails to commit or push stops and prints
> the error, and recorded evidence never treats a failed check as a clean result.

- Binding anchors: §11.4.201(4), §11.4.252, §11.4.236, §11.4.292 (each bug reproduced first).
- Acceptance outline: each listed defect (v77 risks HIGH rows, S1 U1/U2) has a live RED and a GREEN on
  the same command.

## E-08 One landing path

**Paste:**
> Ensure nothing reaches the main branch except through a reviewed pull request merge: find and close
> the mechanism that creates automatic commits on main, and add a gate that fails on any first-parent
> commit of main that is not a pull-request merge, with an explicit exemption list.

- Binding anchors: §11.4.297, §11.4.288, §11.4.142, §11.4.302, §11.4.122 (stray files removed only by
  operator decision).
- Acceptance outline: the mechanism is identified with evidence (§11.4.102); the gate fails on a
  synthetic direct commit; the three 0-byte root files dispositioned by recorded decision.

## E-09 Review-loop convergence

**Paste:**
> Help reviewed work converge within the round budget by requiring a ground-truth probe, a class
> inventory and real-path tests before round one, and by recording rounds and finding classes per item
> so long loops can be predicted and replaced early.

- Binding anchors: §11.4.276(B)-(E)(G), §11.4.235(D), §11.4.194(6).
- Acceptance outline: dispatch refuses round one without the three records; a rounds-per-item report
  exists and is measured over the epic's own items.

## E-10 Release train automation

**Paste:**
> Automate the release train: pre-release tags use one grammar that every tag reader parses and orders
> numerically, the release instant opens the next candidate and writes the carried-debt ledger, and
> every report separates verified, provisional, reopened and overdue items.

- Binding anchors: §11.4.230(E)(F), §11.4.290, §11.4.151, §11.4.235(E.5), §11.4.40.
- Acceptance outline: every tag reader passes `-pre-2` < `-pre-10`; a handover run produces the ledger;
  a production-class tag is refused while any scope is not production-ready.

## E-11 Live multi-agent harness

**Paste:**
> Provide one harness that runs the same scripted tasks against each supported coding-agent CLI, judges
> outcomes from files and exit codes rather than transcripts, repeats each task enough times to be
> deterministic, and refuses any run that would exceed its declared spend or model tier.

- Binding anchors: §11.4.289, §11.4.50, §11.4.301, §11.4.228, §11.4.182, D20 (operator).
- Acceptance outline: hermetic mode passes with gate-logic fixtures labelled as such; live mode only in
  a named window with a recorded budget; per-run refusal tested.

## E-12 Durable agent work

**Paste:**
> Make dispatched agent work survive quota and session kills: each agent checkpoints its progress, a
> respawn resumes from the last checkpoint, and every side effect (push, tracker write, pull request)
> carries an idempotency key so a replay never repeats it.

- Binding anchors: §11.4.147(e), §11.4.253, §11.4.232, §11.4.207.
- Acceptance outline: a killed agent's work resumes without loss in a chaos test; a replayed push is a
  no-op.

## E-13 Deferred new capabilities (optional)

Seed only after OQ-06. The 19 rows (`CON-602`..`CON-606`, `CON-610`, `CON-611`, `CON-618`, `CON-619`,
`CON-639` and the rest of `DEFER-V75-NEW-CAPABILITY`) each get their own spec; do not bundle them.

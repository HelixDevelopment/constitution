# V75 research questions — themes, what to search, success criteria, first-pass findings

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — first pass only (§11.4.8 / §11.4.150 deep research still owed per epic) |
| Roadmap item | UNFILED - owed (V75 planning package) |
| Method | Generic web queries only; no project name, path, account or private data was sent out. Every finding below was read on 2026-12-15. A finding is what the cited page says; anything this package infers from it is marked **Inference** or UNCONFIRMED. |
| Labels | `V75-R-NN` are planning-local question labels, not tracker ids. |

## Table of contents

- [How to read this file](#how-to-read-this-file)
- [Theme 1 — Id allocation and tracker integrity](#theme-1--id-allocation-and-tracker-integrity)
- [Theme 2 — Dynamic host limits and cgroup v2](#theme-2--dynamic-host-limits-and-cgroup-v2)
- [Theme 3 — Review-loop convergence and mutation-testing methodology](#theme-3--review-loop-convergence-and-mutation-testing-methodology)
- [Theme 4 — Live multi-agent harness testing](#theme-4--live-multi-agent-harness-testing)
- [Theme 5 — Governance-corpus self-custody gate ratio (§11.4.227)](#theme-5--governance-corpus-self-custody-gate-ratio-114227)
- [Theme 6 — Release-train automation (§11.4.230(F))](#theme-6--release-train-automation-114230f)
- [Theme 7 (added) — Durable agent execution and quota-kill recovery](#theme-7-added--durable-agent-execution-and-quota-kill-recovery)
- [Gaps the first pass did not close](#gaps-the-first-pass-did-not-close)

## How to read this file

Each question has: **Why** (the local fact that raises it, with its source), **Search** (queries and
primary sources to read), **Success criteria** (what counts as answered), and **First-pass findings**
(cited). A question is CLOSED only when its success criteria are met in the epic's own research pass;
first-pass findings do not close anything.

## Theme 1 — Id allocation and tracker integrity

**V75-R-01. How do we hand out unique, never-reused ids to many concurrent agents working in separate
clones and worktrees, with no central server?**
- Why: `CON-2021`..`CON-2026` were minted twice by two parallel vehicles and `CON-2022` names up to
  four items (`docs/findings/id_collisions_con_2021_2026.md` on `vehicle/id-allocator-structural`).
  The structural answer under review reserves ids as git refs.
- Search: `git update-ref` compare-and-swap semantics; atomic multi-ref pushes; how forges serialise
  writes to one ref; block / range reservation in distributed sequence generators (Snowflake-like,
  hi/lo, database sequences with caching); behaviour when a reservation push is rejected.
- Success criteria: (a) a primary source for each atomicity property the allocator relies on;
  (b) a named failure mode for each of: concurrent reservation in one clone, in two clones against one
  remote, against two remotes (mirrors), a crashed holder; (c) a statement whether "reserve on the
  primary remote, then mirror" can ever double-issue.
- First-pass findings:
  - `git update-ref` with an old value only updates the ref if its current value equals the old value;
    `create` fails if the ref already exists; `--stdin` applies all updates of one transaction or none.
    Source: <https://git-scm.com/docs/git-update-ref> (read 2026-12-15). **Inference:** this gives
    one-clone atomicity; it says nothing about two clones that each create the ref locally and push.
  - A secondary write-up describes the forge serialising writes per reference with write queues.
    Source: <https://www.nxcode.io/resources/news/github-agent-git-per-reference-write-queues-2026>
    (read 2026-12-15). Secondary only — the forge's own documentation was not found; UNCONFIRMED.
  - Range reservation as a technique for unique-id allocation is described in a patent:
    <https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/11822970> (read 2026-12-15).
  - No source was found that uses git refs as an id ticket store. **The ref-reservation design is this
    project's hypothesis; its cross-remote safety needs its own proof.**

**V75-R-02. How do issue trackers and ledgers handle an id that was issued twice?**
- Why: §11.4.54 and §11.4.214 say link, never renumber; the repository has at least ten known
  collisions.
- Search: tracker merge/duplicate semantics (alias ids, redirect records); event-sourced ledger
  correction patterns (compensating events instead of edits).
- Success criteria: one documented pattern where a duplicated id keeps resolving for both meanings, and
  a test design that proves old references still resolve after linking.
- First-pass findings: not searched in the first pass (time-boxed). Owed.

## Theme 2 — Dynamic host limits and cgroup v2

**V75-R-03. What is the correct, measurable way for a process to compute its own memory, process and
CPU limits from the cgroup it runs in?**
- Why: `vehicle/dynamic-limits` round 3 NO-GO was a host-safety finding (R3-A); the CodeGraph rebuild
  waits on it; the 2026-12-09 session lost about 20 agents.
- Search: kernel cgroup v2 admin guide; systemd resource-control docs; how container runtimes expose
  limits; what `memory.max = max` means when an ancestor has a limit.
- Success criteria: (a) for each limit read (memory, pids, cpu), the file, its format, and what "max"
  means; (b) whether the effective limit must be computed by walking ancestors; (c) a test that runs
  in a nested cgroup with a tighter parent limit.
- First-pass findings (all from <https://docs.kernel.org/admin-guide/cgroup-v2.html>, read
  2026-12-15):
  - `memory.high` is the throttle limit; going over it "never invokes the OOM killer".
  - `memory.max` is the hard limit; reaching it invokes the OOM killer.
  - `pids.max` is a "Hard limit of number of processes"; `pids.current` counts the cgroup and its
    descendants.
  - `cpu.max` has the format `$MAX $PERIOD`; the default is `max 100000`.
  - Restrictions set closer to the root cannot be overridden from further away.
  - `memory.pressure` exposes pressure-stall information (PSI).
  - **Not found in the guide:** an explicit statement that the effective `memory.max` or `memory.high`
    equals the minimum along the path. The guide states this kind of rule for `memory.min`
    protection only. **The "walk ancestors and take the minimum" rule is UNCONFIRMED** and must be
    tested, not assumed.

**V75-R-04. Should the limit computation be based on limits, on live pressure, or both?**
- Why: §11.4.225 (throttle telemetry), §11.4.291 (capacity-aware placement) and §12.6 all use
  measured pressure.
- Search: PSI thresholds used by systemd-oomd and similar; studies of PSI as an admission signal.
- Success criteria: a cited threshold scheme with its source, and a decision record of which signal
  gates which action.
- First-pass findings: not searched in the first pass. Owed.

## Theme 3 — Review-loop convergence and mutation-testing methodology

**V75-R-05. How many review rounds do real changes take, and what predicts a long loop?**
- Why: §11.4.276 sets R_max = 5; the id allocator is on revision 9, dynamic-limits and mask-local-paths
  stalled at NO-GO, pre-N ended GO-with-follow-ups exactly at R_max.
- Search: empirical studies of review rounds and revisions; agent-authored PR studies.
- Success criteria: a distribution of rounds from at least two independent datasets, and a list of
  predictors that can be measured before round 1.
- First-pass findings:
  - In a study of more than 50,000 reviews from Eclipse, OpenDaylight and OpenStack, about half of the
    patches were accepted after one round and about 1 % needed 20 or more.
    <https://ira.lib.polyu.edu.hk/bitstream/10397/95642/1/Huang_Reviewing_rounds_prediction.pdf>
    (read 2026-12-15).
  - Multi-revision pull requests studied as a separate class:
    <https://yuyue.github.io/res/paper/mulrevision-cscw2022.pdf> (read 2026-12-15).
  - Systematic literature review of modern code review:
    <https://arxiv.org/pdf/2103.08777> (read 2026-12-15).
  - Agent-authored PRs that integrate do so through convergence across revisions, not volume:
    <https://arxiv.org/pdf/2602.19441> (read 2026-12-15).
  - Merge-request effort on GitLab: <https://arxiv.org/pdf/2507.23640> (read 2026-12-15).
  - **No source supports a fixed round ceiling as such.** R_max = 5 is an operator mandate
    (§11.4.276(G)), not a literature value; the literature supports measuring and predicting rounds.

**V75-R-06. How should a reviewer-authored surviving mutant be classified (killable vs equivalent),
and how many equivalent mutants should we expect?**
- Why: pre-N follow-ups F1-F3, Kimi matrix's three surviving mutants, and the v76 audit finding that
  the default run executes the mutation proof of 1 of 353 gates.
- Search: equivalent-mutant rates; Trivial Compiler Equivalence (TCE); mutant subsumption and
  redundancy; LLM-based equivalence classification.
- Success criteria: an expected equivalent rate with its dataset, a cheap mechanical filter, and a rule
  for when a surviving mutant may be recorded as equivalent instead of killed.
- First-pass findings:
  - Median equivalent-mutant rate 2.97 % across 1,992 mutants in 7 Java projects.
    <https://homes.cs.washington.edu/~rjust/publ/equi_mutants_ems_issta_2024.pdf> (read 2026-12-15).
  - Trivial Compiler Equivalence detects about 30 % of equivalent mutants.
    <https://orbilu.uni.lu/bitstream/10993/20289/1/ICSE15.pdf> (read 2026-12-15).
  - Stubborn vs equivalent mutants: <https://discovery.ucl.ac.uk/id/eprint/1508140/1/icse14-xy.pdf>
    (read 2026-12-15).
  - Redundancy and survival-rate estimation:
    <https://researchwith.njit.edu/en/publications/estimating-the-survival-rate-of-mutants/> and
    <https://www.scitepress.org/Papers/2018/68330/68330.pdf> (read 2026-12-15).
  - LLM-generated mutants were classified by hand in one study: <https://arxiv.org/pdf/2404.09952>;
    mutation of natural-language specifications: <https://arxiv.org/pdf/2612.16085> (read 2026-12-15).
  - **Inference (UNCONFIRMED for shell gates):** the published rates come from Java/C programs; a
    shell-gate mutant population may differ. The project should measure its own rate.

**V75-R-07. How do we run all 353 gate mutation proofs by default within a time budget?**
- Search: mutation-test sampling and prioritisation; incremental mutation testing (only mutants on
  changed code); parallel execution limits.
- Success criteria: a scheme that runs every proof at least once per release candidate and a changed-
  code subset per change, with a measured wall-clock on this host.
- First-pass findings: not searched in the first pass. Owed.

## Theme 4 — Live multi-agent harness testing

**V75-R-08. How do we get repeatable verdicts from live coding-agent CLIs whose output is not
deterministic?**
- Why: §11.4.50 needs N ≥ 3 identical results; §11.4.289 forbids stubs as evidence; the live matrices
  (Pi, Claude, Kimi, OpenCode) are stopped by D20, quota and the no-spend rule.
- Search: reproducible agent harnesses; multiple runs per task; pass@k vs pass^k; how sampling settings
  can or cannot be fixed per CLI.
- Success criteria: (a) a run-count rule with its source; (b) a list of the control each CLI exposes
  (model id, temperature, seed) — read from each CLI's own documentation; (c) an oracle that judges the
  outcome (files, exit codes) and not the transcript text.
- First-pass findings:
  - A reproducible-harness write-up recommends several runs per task before trusting a number.
    <https://dev.to/webx_2736/a-reproducible-harness-for-comparing-coding-agents-before-you-trust-their-numbers-1ko7>
    (read 2026-12-15).
  - Harness evolution: <https://arxiv.org/pdf/2607.03691>; harness security benchmark:
    <https://arxiv.org/pdf/2610.07639>; sampling effects: <https://arxiv.org/pdf/2611.39217>
    (read 2026-12-15).
  - One paper notes that the models used behind hosted agents cannot always be verified by the caller:
    <https://arxiv.org/pdf/2601.10112> (read 2026-12-15). This matches §11.4.182's honest `?` model
    field.
  - **No source was found documenting a temperature or seed control for the agent CLIs in scope.**
    Gap; read each CLI's own reference before designing the harness.

**V75-R-09. How do we keep live runs cheap and safe?**
- Why: §11.4.301 cheap-tier default; the operator's no-spend-without-approval rule (2026-12-08);
  §11.4.289(G) minimal safe calls.
- Search: provider test modes; token caps per run; per-run budget enforcement in harnesses.
- Success criteria: a per-run budget mechanism that refuses before the call, with a test.
- First-pass findings: not searched in the first pass. Owed.

## Theme 5 — Governance-corpus self-custody gate ratio (§11.4.227)

**V75-R-10. Is there an accepted measure of "rules stated vs rules enforced" for policy-as-code, and
what targets do others use?**
- Why: 456 registered deferrals; 315 of them in two bucket rows (OWED-GATE-191 129, OWED-GATE-192 186);
  §11.4.227(A) requires a monotone-decreasing ratchet whose validation against the definition of done
  is owed (§11.4.201(8)).
- Search: policy-as-code coverage metrics; governance drift; control-coverage reporting in compliance
  frameworks.
- Success criteria: (a) either a cited standard metric or a documented statement that none exists;
  (b) a metric definition for this repository validated against its definition of done (§11.4.201(8)).
- First-pass findings:
  - Governance drift during transition between manual and coded policy:
    <https://dzone.com/articles/governance-transition-drift> (read 2026-12-15).
  - One article reports that a small share of organisations (6 %) have full infrastructure-as-code
    coverage: <https://thenewstack.io/governance-as-code-your-infrastructures-missing-guardrail/>
    (read 2026-12-15). The figure is the article's; its survey method was not read.
  - Policy-as-code beyond the pipeline: <https://puppet.com/blog/policy-as-code-beyond-the-pipeline>;
    overview: <https://www.wiz.io/academy/application-security/policy-as-code>; AI and policy-as-code:
    <https://www.cncf.io/blog/2025/08/12/pac-and-ai/> (read 2026-12-15).
  - **No standard "enforcement ratio" metric was found.** The §11.4.227 ratio must be defined and
    validated locally.

**V75-R-11. Which of the 186 detector-less gate names are duplicates of other gates?**
- Search: local only (the corpus and `scripts/gates/`); no web research needed.
- Success criteria: each of the 186 names mapped to {duplicate-of X, needs detector, retire with a
  recorded removal citation}.

## Theme 6 — Release-train automation (§11.4.230(F))

**V75-R-12. How do existing release tools number pre-releases and hand over to the next candidate?**
- Why: §11.4.230(F.1) requires a never-reset pre-release counter; the pre-N grammar
  (`helixconstitution-v74-pre-<N>`) is the open v74 blocker; follow-up F4 (`VER_RE` accepts a
  trailing newline) and F5 (tag readers that ignore the grammar).
- Search: semantic-release, python-semantic-release, release-it, release-drafter pre-release
  behaviour; SemVer precedence rules for pre-release identifiers.
- Success criteria: (a) the ordering rule the grammar follows, with its source; (b) the list of every
  local tag reader, each tested against a `-pre-N` tag.
- First-pass findings:
  - semantic-release publishes pre-releases from configured pre-release branches with unique version
    numbers: <https://unpkg.com/semantic-release@24.2.3/docs/recipes/release-workflow/pre-releases.md>
    (read 2026-12-15).
  - python-semantic-release multi-branch releases:
    <https://python-semantic-release.readthedocs.io/en/latest/concepts/multibranch_releases.html>
    (read 2026-12-15).
  - release-it pre-releases: <https://github.com/release-it/release-it/blob/HEAD/docs/pre-releases.md>
    (read 2026-12-15).
  - release-drafter does not increment release-candidate numbers by itself (issue thread):
    <https://redirect.github.com/release-drafter/release-drafter/issues/614> (read 2026-12-15).
  - SemVer 2.0.0 items 9 and 11: pre-release identifiers made only of digits compare numerically, e.g.
    `1.0.0-beta.2 < 1.0.0-beta.11 < 1.0.0-rc.1 < 1.0.0`. <https://semver.org/> (read 2026-12-15).
    **Inference:** a reader that sorts tags as strings will put `-pre-10` before `-pre-2`; every tag
    reader needs a numeric-order test.

## Theme 7 (added) — Durable agent execution and quota-kill recovery

**V75-R-13. How do we make long agent work survive a quota or session kill without repeating side
effects?**
- Why: the 2026-12-09 weekly-limit kill left 13 `wip(recovery)` commits and about 20 lost agents;
  §11.4.147(e) treats a quota kill as a crash.
- Search: durable execution for agents; checkpointing; idempotent side effects on replay.
- Success criteria: a checkpoint scheme with a stated replay boundary, and a list of side effects
  (git push, tracker write, PR open) each with its idempotency key (§11.4.253).
- First-pass findings:
  - A durable-task SDK for agents does not repeat completed LLM calls on replay:
    <https://learn.microsoft.com/azure/durable-task/sdks/durable-task-for-ai-agents> (read 2026-12-15).
  - Durable execution in an agent framework: <https://docs.langchain.com/oss/python/durable-execution>;
    rationale: <https://www.zenml.io/blog/why-agents-need-durable-execution.md>;
    <https://www.inngest.com/docs/learn/durable-agents> (read 2026-12-15).
  - Replay can repeat side effects unless they are made idempotent:
    <https://arize.com/glossary/checkpointing-agents/> (read 2026-12-15).

## Gaps the first pass did not close

| Gap | Theme | Next step |
| --- | --- | --- |
| Cross-remote safety of ref reservations | 1 | proof plus a two-clone test before relying on it |
| Duplicate-id handling patterns | 1 | V75-R-02 search |
| Effective-limit rule for `memory.max` / `memory.high` along the path | 2 | nested-cgroup test |
| PSI thresholds | 2 | V75-R-04 search |
| Mutation-run scheduling | 3 | V75-R-07 search and local timing |
| Sampling controls per agent CLI | 4 | read each CLI's own reference |
| Per-run spend enforcement | 4 | V75-R-09 search |
| Enforcement-ratio metric | 5 | define locally, validate per §11.4.201(8) |

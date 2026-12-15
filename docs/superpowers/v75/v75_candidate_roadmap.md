# V75 candidate roadmap — themes, epics, candidate items, dependencies, and what not to do

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — a CANDIDATE roadmap for operator choice; nothing here is accepted scope |
| Roadmap item | UNFILED - owed (V75 planning package) |
| Labels | Epics `V75-E-NN`, candidate items `V75-P-NNN` and inventory rows `V75-I-NNN` are planning-local labels, never tracker ids. Existing tracker rows are cited by their real `CON-NNN` id. |

## Table of contents

- [1. Ordering rule](#1-ordering-rule)
- [2. Preconditions from v74](#2-preconditions-from-v74)
- [3. Themes and epics](#3-themes-and-epics)
- [4. Candidate items, in proposed order](#4-candidate-items-in-proposed-order)
- [5. Dependency graph](#5-dependency-graph)
- [6. What NOT to do in v75 (proposal)](#6-what-not-to-do-in-v75-proposal)
- [7. Release class and train (proposal)](#7-release-class-and-train-proposal)

## 1. Ordering rule

Risk first, then value: an item that can lose data, corrupt the tracker or let a wrong release out goes
before anything else; then items that unblock many others; then items that retire the most registered
debt per unit of work; features last. Within a tier, the item with the shortest premise-to-proof path
goes first (`WORK_INVENTORY.md` measured that premises rot; a short path re-checks them sooner).

## 2. Preconditions from v74

V75 starts only when `helixconstitution-v74` is tagged (operator decision 2026-12-09: manual QA → tag
v74 → Phase 7 → v75). At the time of writing these v74 items are still open and are **not** v75 work:

| Precondition | Source | Effect on v75 if it slips |
| --- | --- | --- |
| 24 of 34 tag-bar rows open | inventory §4 | v75 cannot start |
| `-pre-N` grammar landed (V75-I-003) | `task/release-accept-pre-n` | release train epic has no grammar |
| Id allocator landed or explicitly moved to v75 (OQ-01) | `vehicle/id-allocator-structural` | every filing waits |
| dynamic-limits GO (V75-I-023) | review r3 NO-GO | CodeGraph rebuild and cg-writer-limits wait |
| §11.4.40 retest + §11.4.185 manual QA | v74 plan Phase 8 | none for v75 scope; blocks the tag |
| Phase 7 LLM Catalog loop | v74 plan Phase 7 | **v74 work, not v75** (operator decision 2026-12-09) |

## 3. Themes and epics

| Theme | Epic | Goal (one line) | Main anchors |
| --- | --- | --- | --- |
| T1 Tracker integrity | V75-E-01 Id allocation and collision repair | no id is ever issued twice; every collision linked | §11.4.54, §11.4.214, §11.4.93 |
| T1 | V75-E-02 Tracker truth pass | every open row's premise re-verified, stale In-progress demoted, closure criteria present | §11.4.15, §11.4.148, §11.4.229, §11.4.302 |
| T2 Host safety | V75-E-03 Host-derived limits everywhere | every heavy tool computes its limits from the cgroup and live pressure | §12.6, §12.11, §12.12, §11.4.225, §11.4.291 |
| T2 | V75-E-04 Destructive-guard structural replacement | close the seven documented bypass classes of the §11.4.287 tripwire | §11.4.287, `OWED-GATE-156`..`160` |
| T3 Evidence integrity | V75-E-05 Gate proof by default | every gate's mutation proof runs per candidate; known-failure matching structural; no ambient unlocks | §1.1, §11.4.201, §11.4.227, v76 risks R-01/R-02/R-06 |
| T3 | V75-E-06 Gate-debt retirement | shrink the 456 deferrals: generate 129 wrappers, triage 186 names, decide the no-subject rows | §11.4.227(A) |
| T3 | V75-E-07 Fail-open hooks and swallowed errors | the v77 HIGH rows: hooks fail closed, release handover failure surfaced | §11.4.201(4), §11.4.252 |
| T4 Delivery discipline | V75-E-08 One landing path | nothing reaches `main` outside the PR flow; auto-commit mechanism found and closed | §11.4.297, §11.4.142, §11.4.288 |
| T4 | V75-E-09 Review-loop convergence | front-load ground truth and class inventory so items converge inside R_max | §11.4.276 |
| T5 Release train | V75-E-10 Release train automation | §11.4.230(F) handover, carried-debt ledger, every tag reader grammar-aware | §11.4.230(E)(F), §11.4.290 |
| T6 Live evidence | V75-E-11 Live multi-agent harness | one hermetic-plus-live harness for all agent CLIs, budgeted, repeatable | §11.4.289, §11.4.50, §11.4.301 |
| T6 | V75-E-12 Durable agent work | quota kills do not lose work; respawn picks up from a checkpoint | §11.4.147(e), §11.4.253 |
| T7 Capability (optional) | V75-E-13 Deferred new capabilities | the 19 `DEFER-V75-NEW-CAPABILITY` features, only if OQ-06 keeps them | §11.4.230(D) |

## 4. Candidate items, in proposed order

Tier 0 — data safety (do before anything else):

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-001 | E-02 | Save `wt-gates-base` detached commit `11034c69` to a named ref, then review (V75-I-010) | — | prevents loss on worktree prune |
| V75-P-002 | E-12 | Respawn and review every `wip(recovery)` commit (11 branches) or record each as abandoned with its content preserved (V75-I-009) | — | 11 vehicles unblocked |
| V75-P-003 | E-08 | Root-cause the `Auto-commit` commits on `main` (55 in history) and the three 0-byte root files (V75-I-016) | — | stops an unreviewed path to `main` |

Tier 1 — tracker integrity (blocks every filing):

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-004 | E-01 | Land the id allocator (if not landed in v74) with a two-clone, two-remote race test (V75-R-01) | v74 OQ-01 | every other filing |
| V75-P-005 | E-01 | Link every known collision (`CON-2021`..`2026`, `047`, `381`, `624`, `652`) with `duplicate-of` / recurrence links; no renumbering | P-004 | tracker truth |
| V75-P-006 | E-01 | File every `UNFILED - owed` row of the inventory through `id_allocator.py next` | P-004 | requirements not lost (§11.4.197) |
| V75-P-007 | E-02 | Premise re-check of every open row (502 deferred + 31 In progress), recording closure criteria per row; demote In-progress rows with no live vehicle | P-006 | WORK_INVENTORY showed ~70 % rot |

Tier 2 — host safety:

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-008 | E-03 | Land dynamic-limits (if not in v74) and then cg-writer-limits; nested-cgroup test (V75-R-03) | v74 dynamic-limits | CodeGraph rebuild, fewer kills |
| V75-P-009 | E-03 | Use host-derived limits in every heavy runner (index, mutation sweep, full suite) | P-008 | §12 compliance |
| V75-P-010 | E-04 | Destructive guard: bash glob semantics, uncomputable-value-is-V, wrapper-agnostic embedded command, deep-dotdot and symlink-glob, protected-list equality | — | closes documented bypasses |
| V75-P-011 | E-04 | Raise `safe_rm_rf` use from 80 of 686 scripts; triage the 504 unguarded sites (v76 risk, relayed) | P-010 | lowers blast radius |

Tier 3 — evidence integrity:

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-012 | E-05 | Default run executes every gate's mutation proof (1 of 353 today); schedule by changed code per change and full per candidate (V75-R-07) | P-009 | the biggest CRITICAL risk |
| V75-P-013 | E-05 | Known-failure matching on structure, not substring | — | CRITICAL v76 risk |
| V75-P-014 | E-05 | Remove the ambient `HELIX_TEST_MODE` unlock (103 gates) and `CONSTITUTION_RULES_SWEEP=off` | — | HIGH |
| V75-P-015 | E-05 | Wiring gate decides (not always BLIND); own mutation test not counted as wiring | — | HIGH / MEDIUM |
| V75-P-016 | E-07 | Two PreToolUse hooks fail closed on extraction failure; release handover commit failure surfaced; tag push error cause printed | — | HIGH |
| V75-P-017 | E-07 | S1 unfiled bugs: porcelain fail-open, unescaped log path (V75-I-005/006) — reproduce first | P-006 | MEDIUM |
| V75-P-018 | E-06 | Generate the 129 propagation wrappers (OWED-GATE-191) with paired mutations | P-012 | retires ~28 % of the ledger |
| V75-P-019 | E-06 | Triage the 186 detector-less names (V75-R-11): duplicate / detector / retire | — | honest ledger |
| V75-P-020 | E-06 | Decompose the two bucket rows so each name has its own row | P-019 | §11.4.227 visibility |

Tier 4 — delivery and release:

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-021 | E-08 | Declare and enforce the delivery mode for this repository; a gate that fails on a first-parent commit of `main` not made by a PR merge | P-003, OQ-07 | one landing path |
| V75-P-022 | E-09 | Pre-round-1 checklist in review dispatch: ground-truth probe, class inventory, real-path tests (§11.4.276(B)-(D)); measure rounds per item (V75-R-05) | — | fewer R_max stops |
| V75-P-023 | E-10 | Pre-N follow-ups F1-F12 (V75-I-004) | v74 pre-N | grammar trusted |
| V75-P-024 | E-10 | Numeric-order tests for every tag reader (V75-R-12) | P-023 | no mis-sorted pre-releases |
| V75-P-025 | E-10 | §11.4.230(F.4) handover: carried-debt ledger written at tag time | P-023 | release train |
| V75-P-026 | E-10 | `docs/CONTINUATION` exports get a generator (V75-I-015) | — | §11.4.65 |

Tier 5 — live evidence:

| Label | Epic | Candidate item | Depends on | Value / risk |
| --- | --- | --- | --- | --- |
| V75-P-027 | E-11 | One harness contract for Pi, Claude, Kimi, OpenCode matrices; per-run budget refusal; outcome oracles (V75-R-08/09) | OQ-04 | live proof without spend creep |
| V75-P-028 | E-11 | Land any live matrix that did not make v74 (V75-I-033..036) | P-027 | §11.4.228 matrix |
| V75-P-029 | E-12 | Checkpoint and resume for dispatched agents; idempotency keys for push / tracker write / PR open (V75-R-13) | — | survives quota kills |

Tier 6 — optional capability: `V75-P-030` (E-13) — only if OQ-06 keeps the 19 new-capability rows in
v75.

## 5. Dependency graph

```mermaid
flowchart TD
  V74[helixconstitution-v74 tagged] --> P001[P-001 save detached commit]
  V74 --> P002[P-002 respawn wip recovery]
  V74 --> P003[P-003 auto-commit root cause]
  V74 --> P004[P-004 id allocator]
  P004 --> P005[P-005 link collisions]
  P004 --> P006[P-006 file owed rows]
  P006 --> P007[P-007 premise re-check]
  V74 --> P008[P-008 dynamic limits]
  P008 --> P009[P-009 limits in runners]
  P009 --> P012[P-012 all mutation proofs]
  P012 --> P018[P-018 129 wrappers]
  P019[P-019 triage 186 names] --> P020[P-020 split buckets]
  P003 --> P021[P-021 one landing path]
  P023[P-023 pre-N follow-ups] --> P024[P-024 tag reader order]
  P023 --> P025[P-025 handover ledger]
  P027[P-027 harness contract] --> P028[P-028 live matrices]
  P006 --> P017[P-017 S1 bugs]
```

## 6. What NOT to do in v75 (proposal)

1. **Do not renumber any id.** Link collisions; never edit an id in place (§11.4.54, §11.4.214).
2. **Do not file anything before the allocator is on `main`.** A hand-minted number is a new collision.
3. **Do not take the Phase 7 LLM Catalog loop into v75.** It is v74 work (operator decision
   2026-12-09).
4. **Do not plan from the deferred list as written.** Re-check each premise first; line numbers and
   counts in old rows are leads only.
5. **Do not add new anchors or new gate names before the debt shrinks.** Every new `CM-*` name without
   a seam grows the §11.4.227 ledger. Prefer extending an existing anchor.
6. **Do not start new-capability features (E-13) before Tiers 0-3 are done**, unless the operator
   decides otherwise (OQ-06).
7. **Do not run live agent matrices outside a named window and budget** (decisions 2026-12-08 and
   2026-12-09; D20).
8. **Do not count the bucket rows as "registered" debt in any report.** Report 456 deferrals, of which
   315 sit in two buckets.
9. **Do not run review round 6 on the same approach.** At R_max, structural replacement with a fresh
   budget is automatic (decision 2026-12-09).
10. **Do not delete branches beyond the agreed classes.** 332 merged remote branches stay (decision
    2026-12-09 pm); unmerged vehicles retire only after landing (§11.4.288(B)(4)).

## 7. Release class and train (proposal)

- **Proposal:** v75 runs as a §11.4.230(F) train of pre-releases (`helixconstitution-v75-pre-<N>`,
  counter continuing from v74 per §11.4.230(F.1)) with PROVISIONAL labelling (§11.4.290), and the final
  v75 tag is production class only when every contained scope is production-ready. UNCONFIRMED: the
  operator has not chosen v75's class (OQ in kickoff checklist).
- Release trigger proposal: `per-ready-candidate` (the §11.4.230(F.2) default).

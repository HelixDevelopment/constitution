# V75 planning package

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T17:30:00Z |
| Status | draft — PROVISIONAL planning input; not yet independently reviewed; not accepted scope |
| Roadmap item | UNFILED - owed (V75 planning package) |
| Base | `github/main` = `a420d8c7` (2026-12-15) |
| Exports | `.html` / `.pdf` / `.docx` twins (§11.4.65) are OWED: they must come from the project's official generator, not be hand-made |

## Table of contents

- [What this is](#what-this-is)
- [Naming: release v75 is not mission v75](#naming-release-v75-is-not-mission-v75)
- [Documents](#documents)
- [Label conventions](#label-conventions)
- [Honest boundary](#honest-boundary)

## What this is

The research and SpecKit planning package for the next release, `helixconstitution-v75`, prepared so
work can start the moment `helixconstitution-v74` is tagged in production class. It is documentation
only: no code, no tracker writes, no new tracker ids.

## Naming: release v75 is not mission v75

`docs/mission/v74/` … `docs/mission/v78/` are **mission-round labels created inside the v74 release
cycle** (for example `docs/mission/v75/` is "Mission v75 — Full Corpus Completion", 2026-12-06). In this
package "v75" always means the **release** `helixconstitution-v75`.

## Documents

| Document | Purpose |
| --- | --- |
| [`v75_inputs_inventory.md`](v75_inputs_inventory.md) | every carried-over owed, unfiled, deferred, stopped item and open operator question, deduplicated, with source and blocking relation |
| [`v75_research_questions.md`](v75_research_questions.md) | research questions per theme, what to search, success criteria, cited first-pass findings |
| [`v75_candidate_roadmap.md`](v75_candidate_roadmap.md) | themes → epics → candidate items by risk and value, dependencies on v74, and what not to do |
| [`v75_speckit_seed.md`](v75_speckit_seed.md) | ready-to-paste `/speckit-specify` descriptions per epic, constitution checks, acceptance outlines, test-type plan |
| [`v75_kickoff_checklist.md`](v75_kickoff_checklist.md) | ordered steps for the moment v74 is tagged |

## Label conventions

`V75-I-NNN` (inventory rows), `V75-P-NNN` (candidate items), `V75-E-NN` (epics), `V75-R-NN` (research
questions) and `OQ-NN` (operator questions) are **planning-local labels**. They are not tracker ids,
must never appear in a `Roadmap-Item:` trailer, and are replaced by allocator-issued ids at kickoff.
Existing tracker rows are cited by their real `CON-NNN` id only.

## Honest boundary

Every count was measured on 2026-12-15 or is marked relayed from its source. Counts in this package are
leads; the deferred-list premises in particular are known to rot (`docs/mission/v77/WORK_INVENTORY.md`).
Items marked UNCONFIRMED are interpretations awaiting evidence or an operator decision.

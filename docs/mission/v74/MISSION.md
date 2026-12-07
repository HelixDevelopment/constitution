# v74 Production-Readiness Mission

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [Scope](#scope)
- [Phases](#phases)
- [Measured blockers (P0) — CORRECTED after verification (Revision 2)](#measured-blockers-p0-corrected-after-verification-revision-2)
- [Measured state of the work queue (P1)](#measured-state-of-the-work-queue-p1)
- [Rules](#rules)

## Scope
Constitution + LLM Catalog (`/mnt/DATA1TB/projects/llm_catalog`) both production-ready,
merged to main via PRs, released to all upstreams, LLM Catalog LIVE-tested against the
latest Constitution until it detects zero issues.

## Phases
- P0 RECON — inventory every surface, prompt, workable item (complete: blockers found)
- P1 INTAKE — collect all workable items + all historical prompts; recover forgotten work
- P2 GAP — exhaustive analysis: gaps, shortcomings, weak spots, danger zones
- P3 SPEC — organise into SpecKit lifecycle spec/plan/tasks via Superspec bridge
- P4 BUILD — execute cycles with subagents, 10+ test types, LIVE deterministic evidence
- P5 DOCS — documentation, diagrams, SQL, templates all in sync
- P6 RELEASE — PR merge both projects; tag + publish to every upstream
- P7 LIVE — llm_catalog update + exhaustive LIVE testing; loop until zero issues

## Measured blockers (P0) — CORRECTED after verification (Revision 2)

My original P0 claims were partly WRONG. Each is now stated with what was actually measured.

1. **llm_catalog integration — my claim was FALSE, verified twice.**
   `/mnt/DATA1TB/projects/llm_catalog/.gitmodules` DOES declare
   `[submodule "submodules/constitution"] path=submodules/constitution`; the index holds
   gitlink `52248269f22dced252c1168f282201f6fec7ce93`; `setup.sh --check-only` exits
   clean with `post_update_hook.sh: OK` and both hooks in sync. The integration exists
   and is wired. The REAL gap is that the pin is a stale revision (the archaeology
   worker measured it 563 commits behind), not an absence.

2. **SpecKit bridge — the 0/7 was largely a MEASUREMENT DEFECT, not seven absences.**
   `validate_bridge.sh` derived its default root as a literal `../../..`, which assumes
   the submodule layout; on this standalone checkout that resolved to
   `/home/milosvasic/Projects` — a directory with no `.git`, `.specify` or `.claude` —
   so checks 2–5 failed for missing skills in a directory that has none. Against the
   real consumer the validator measured 4/7 all along. Four checks are now genuinely
   fixed (specify init + superspec registered from the pinned submodule). Three remain
   truly external: `superb` absent (HIGH-risk third party needing an operator decision),
   nothing serving `:8443`, and the vendored rpc-server neither built nor run.

3. **catalogizer is NOT the LLM Catalog.** Its local tree holds only `.audit` (60,074
   files, no `.git`) — the §11.4.287 damage. Out of scope; the /tmp restore is discarded.

## Measured state of the work queue (P1)

- **616 workable items**, of which **564 are not terminal** (Queued 503, In progress 41,
  Ready for testing 16, Reopened 2, Operator-blocked 2).
- **65 of 65 done-claiming items have NO registered regression guard.** The
  §11.4.146(D3)/§11.4.226 custody chain does not exist in this project: no
  `guard_registry`, no `verdicts` table. 22 of those 65 have their id in no executable
  file at all. This is the single largest structural gap found so far.
- **Only 2 of 616 items have any reopen event.** Reported as a near-zero SIGNAL, not a
  quality result — §11.4.214 records this exact undercount shape.
- **82 operator requirements recovered** from the two surviving constitution-scoped Pi
  sessions: 24 done / 17 partial / 40 unfinished / 1 unknown.

## Rules
Machine evidence per §11.4.262. Every claim carries a path+hash. No waivers.

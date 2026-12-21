# id_allocator slice 4a, round 6 (round 1 of the third cap): follow-ups

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21 |
| Status | active |
| Roadmap item | CON-PENDING-ID-ALLOCATOR |

Findings of the round-5 review (`R5-1` to `R5-4`) and what this round did with them. Placeholders below are working names; no tracker id is
minted by hand (§11.4.202), and none is claimed filed.

| Finding | State |
| --- | --- |
| R5-1 (tests PA, PB, PC, PE missing; reviewer mutants RA, RB, RC, RE survive) | FIXED in this round: four tests in `_Common` (both ref formats) and four mutants in `id_allocator_shadow_mutation.py`; RED against each mutant, GREEN on the real code. |
| R5-2 (the census test killed every mutant that edited a `lost` line by text alone) | FIXED: the runner sets `IDALLOC_MUTATION_RUN=1`, the census test skips under it; `test_id_allocator_shadow_mutation_runner.py` pins both halves. |
| R5-3 (a NEW site in a bare form, e.g. `if lost:`, `del lost[:]`, passes the census; `#` inside a string literal; unclosed `open().read()`) | Partly: a duplicated enumerated line now fails the census. The bare-form gap stays: `CON-PENDING-ALLOC-R5-3` - UNFILED, owed: select by AST (`Name`/`Attribute`/str constant/`arg`/`keyword` named `lost`, scoped to the channel functions) instead of a text regex; reword the docstring claim "a new site fails the test". |
| R5-4 (CONTINUATION siblings not regenerated, header not bumped, round-5 entry repeats the R5-3 overclaim) | `CON-PENDING-ALLOC-R5-4` - UNFILED, owed to the lander (steps in the round-5 review, section 6); `docs/CONTINUATION.*` is deliberately not touched in this change. |

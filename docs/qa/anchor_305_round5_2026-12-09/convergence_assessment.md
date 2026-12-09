# §11.4.305 round-5 convergence assessment (§11.4.276(E))

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T18:00:00Z |
| Status | active |

Written by the round-5 fixer (producer). It states facts about the loop and carries no verdict on the fix.

## Rounds

This vehicle has had five review rounds since the structural re-scope (`45550003`): F1-F14, R2-1 to R2-9, R3-1 to
R3-6, R4-1 to R4-6, and this round. Round 5 is `R_max`; if the next review is not GO, the item stops and goes to a
recorded operator decision (§11.4.276(E)(3)), not to round 6.

## Shared class of the blocking findings

- R3-1 and R4-1 are one class: the rule table can be bypassed by a text edit the checker does not compare. Round 4
  closed it per sentence of a scope, as a set; the reviewer then found members of the class outside that closure
  (order, multiplicity, clause membership, text outside the scope). Round 5 replaces the closure with the whole
  class: the ordered list of every sentence of the whole block, keyed by paragraph. What still lies outside: a
  matching co-edit of text and table, the `unmodelled` judgement, and a wrong `from`/`to` on a rule row.
- R3-6 and R4-2 are one class: the seam checks something other than what is tagged. Round 5 closes it in
  `release_tag.sh` by tagging the checked commit and refusing a tree that differs from it. `tag_and_release.sh`
  already refuses a dirty tree before the seam (line 286, untracked files in `normal` mode) and tags `$SHA`
  (line 472); it does not re-check HEAD after the seam as `release_tag.sh` now does. `release_all.sh` was not
  re-audited for this class beyond the stub-root checks (UNCONFIRMED that no member remains there).

## Ground truth used

The checker reads the canonical block text itself; the sentence splitting is the checker's own and is exercised by
the reviewer's text mutants. `release_tag.sh` behaviour is proven on real git repositories in the test, not by
reading the script.

## Open for the operator

The R3-4 id collision and the wiring of the transitions checker into a release seam.

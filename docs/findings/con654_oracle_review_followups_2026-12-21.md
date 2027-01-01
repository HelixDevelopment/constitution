# CON-654 oracle annotation — review round 1 follow-ups (UNFILED - owed), 2026-12-21

**Revision:** 1
**Last modified:** 2026-12-21T00:00:00Z
**Status:** UNFILED - owed. Follow-ups of the independent round-1 review of `d8ba8e29` (Opus 5.5; verdict
GO-with-follow-ups; no source-defect; every finding minor-class test-instrumentation or process-doc, §11.4.276(G.2)).
None has a tracker row: no hand-minted ids (§11.4.54, §11.4.214); each row carries a `CON-PENDING-CON654-*`
placeholder to be replaced when the id allocator files it, then the row is deleted here in the same change.
Reviewer report: held outside the repository (`con654_r1/report.md`). Reasoning effort of the reviewer was not
readable from its dispatch path, so none is claimed.

## Review findings

| Placeholder | Layer / severity | Finding | Fix |
| --- | --- | --- | --- |
| CON-PENDING-CON654-F1 | test-instrumentation, minor | Rewritten pipeline count test is labelled DERIVED but its expected counts come from the module's own MUTATIONS/CHECKS tables (a deleted row survives); redaction needles are the self-check's own fixture literals. | Hand-state the expected row count (floor 23) and relabel INVARIANT; plant an own needle through `G.redact`. |
| CON-PENDING-CON654-F2 | test-instrumentation, minor | `test_engine_cli.py:87` is a tautology (`0 if False else run(verify)[0]`); verify-detects-tracker-edit is not asserted. Pre-existing. | Replace with a hand-stated non-zero rc. |
| CON-PENDING-CON654-F3 | test-instrumentation, minor | kimi_collect exact-allowlist and RO-bind tests compare against the code constants `C.ALLOW_ENV`, `C.child_env`, `C.ROOT_RO_BINDS`; widening them passes. | Hand-list the expected key set and bind list. |
| CON-PENDING-CON654-F4 | test-instrumentation, minor | `test_tracker_text_is_inert_data_inside_a_fence` passes vacuously when the hostile text is dropped. | Positive control: each needle is present inside the fence. |
| CON-PENDING-CON654-F5 | test-instrumentation, nit | `test_write_refused_now_is_runs_own_refusal` proves agreement, not correctness. | Hand-stated expected refusals for the stop and deadline cases. |
| CON-PENDING-CON654-F6 | test-instrumentation, minor | Gate e2e check (`test_oracle_ratchet_and_consumer_skips.sh:405`) requires a strict-mode FAIL even when the correct strict count is 0; a clone without llmctl initialised reports a false failure (122/1). | Accept `stot = 0` with rc 0 as a pass. |
| CON-PENDING-CON654-F7 | process-doc, nit | `tests/sync/test_unit.py` group-templated annotations: 149 annotations, 48 distinct texts; e.g. `test_probe_child_exit_128` and `test_start_directory_exit_128` say "fifo, symlink, mode 000" but use none. | Precise reason text per test when next touched. |

## Author proposals (all tracked)

| Placeholder | Proposal | Note |
| --- | --- | --- |
| CON-PENDING-CON654-P1 | Document the `update-ref` recipe | `refs/remotes/origin/main` must point at the real merge-base (`git merge-base HEAD <fetched main>`), never at HEAD: with HEAD as base, rule 3 diffs HEAD against itself and checks nothing. |
| CON-PENDING-CON654-P2 | Print ratchet counts when the gate is BLIND | Confirmed: BLIND prints no counts. Needs a RED test and a paired mutant. |
| CON-PENDING-CON654-P3 | Warn on stale frozen-evidence exclusions when submodules are uninitialised | Low priority. |
| CON-PENDING-CON654-P4 | Run the oracle gate in the pre-build sweep | Highest value: the missing seam (§11.4.205) that let 754 unannotated functions accumulate. |
| CON-PENDING-CON654-P5 | Fix the item's file-count text through the tracker tool | Trivial; engine only, no hand edit. |

Honest boundary (§11.4.6): the follow-ups are owed work, not done; the 16 annotated test files and the gate
RED-to-GREEN were reproduced by the reviewer, not re-run by the lander (main had not moved, `95d3cd4c`).

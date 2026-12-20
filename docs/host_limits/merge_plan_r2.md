# Dynamic-limits vehicle: trial merges and resolution plan (review r1 F6)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-18 |
| Last modified | 2026-12-20 |
| Status | main (289c137b) merged in commit 88cc4142; gate fallout resolved in the commit after it (review dynlim_r3 F3) |
| Measured | trial merges into throwaway worktrees, discarded after counting |

Trial of `git merge --no-commit --no-ff` of each target into `vehicle/dynamic-limits-r2` at a5ab9d14. Both throwaway branches and worktrees were removed afterwards.

## vehicle/cg-writer-limits (85207539): 5 conflicting files

| File | Hunks | Plan |
| --- | --- | --- |
| scripts/codegraph/codegraph_safe.sh | 4 | Both sides edit the preflight. Keep the cg-writer-limits preflight structure and re-apply here the library call `hc_measure_threads_used` with its refusal on rc 2 (F7). |
| scripts/codegraph/tests/test_unit_safe.sh | 13 | Union of both case sets. Renumber nothing that already landed: keep cg-writer-limits case ids, keep U87 here and rename it if the id is taken there. |
| scripts/codegraph/tests/test_memfloor_mutate.py | 5 | Union of the mutant tables; keep H40-H43 here, drop any duplicate by exact old text. |
| scripts/codegraph/tests/test_memfloor_mutations.sh | 2 | `ALL_CASES` is the union; the header range follows. |
| docs/scripts/codegraph_safe.md | 6 | Keep both sets of paragraphs, in the order of the code. |

After resolving: re-run the two codegraph suites and the memfloor mutation run once (they are slow), because the case ids and the mutant-to-case map must still agree.

## main (289c137b): 2 conflicting files

| File | Hunks | Plan |
| --- | --- | --- |
| config/constitution_rules_sweep.tsv | 1 | Keep every row from main and every row added here (rows are independent lines). |
| docs/findings/README.md | 2 | Keep both lists of findings. |

The mechanical conflicts are small. The semantic risk is the first group: the codegraph preflight must keep ONE thread census path (the library function), not two.

## Gate CM-HOST-LIMITS-DERIVED on the merge result (review dynlim_r3 F3)

The textual conflicts are not the whole merge. `main` gained code after the vehicle's base a420d8c7 that the vehicle's own
ratchet gate (`scripts/gates/cm_host_limits_derived.sh`) reads as new host-dependent literals, and it rewrote two lines the
baseline listed. Run on the merge result with `--base-ref 289c137b` (measured 2026-12-19) it reported 16 violations:

| Class | Count | What | Resolution |
| --- | --- | --- | --- |
| NEW-LITERAL, main's code | 11 | 7 `timeout N` in `scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh`, 2 `timeout=30` in `scripts/issue_sync/cli.py`, `sleep`/`timeout` of one wait loop in `tests/test_issue_sync_hook_git_env.sh` | baselined as 11 rows (each line exists at the base-ref, so the pre-existence check passes); annotating them would edit other changes' files inside this vehicle |
| STALE-BASELINE + NOT-PRE-EXISTING | 2 + 2 | the two `scripts/issue_sync/cli.py` baseline rows whose source lines `main` rewrote | rows removed; their replacements are two of the 11 rows above |
| NEW-LITERAL, this vehicle | 1 | the new unit case U89 (expected FAIL text with the 32 GiB floor) | annotated `host-limit: test-fixture` in the code, never baselined |

Every row has its reason in the round-9 note of `config/host_limits/baseline.tsv`. Result after the fix: see
`docs/host_limits/evidence/r2_2026-12-18/final_runs/README.md`. The gate has no pre-landing seam (README "Remaining" item 6),
so it must be re-run on the real merge result, and again if `main` moves before landing.

## Landing: commits with `Roadmap-Item: UNFILED - owed (...)` (review dynlim_r3 F2)

15 commits of this branch carry `Roadmap-Item: UNFILED - owed (...)`, which is neither a real id nor accepted by the default
`--placeholder-re` of `scripts/release/land_vehicle.sh`; 3 of them (0260ec8f, 3d8dad9e, 485e7af2) are already on remote refs.
History is NOT rewritten (§11.4.113). Operator decision needed at landing: run `land_vehicle.sh` with a `--placeholder-re`
that also matches `UNFILED - owed.*` so that `prepare` replaces those values with the minted id in the landing clone (read
from the tool's code, not yet run: dry-run it first). New commits on this branch use
`Roadmap-Item: CON-PENDING-DYNAMIC-LIMITS`, which the default pattern already accepts.

## Landing rule added by review dynlim_r4 (R4-F1)

Run every ratcheted gate, wired to a seam or not, on the merge result before landing: the merge of `main` imports the
ratchet baselines, and a document added on the branch can turn a baseline of 0 into a FAIL (here CM-README-DOC-ENTRYPOINT-COMPLETE,
8 orphans). The 2026-12-20 landing merge of `main` (ad180370 then 721765b8) found 10 orphans, 2 of them from `main`'s gate-timing
guides, and linked all of them.

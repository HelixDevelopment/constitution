# Dynamic-limits vehicle: trial merges and resolution plan (review r1 F6)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Status | plan only; nothing resolved on the vehicle branch |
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

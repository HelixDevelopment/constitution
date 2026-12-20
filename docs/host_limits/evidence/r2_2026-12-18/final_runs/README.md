# Final runs, review round 4 (dynlim_r3 fixes)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Head the runs ran on | `f0b1b605463e0766bf8398d0d92905a29570ea83` (branch `vehicle/dynamic-limits-r2`; this evidence commit adds documents only) |
| Status | ONE run of each suite except the host_capacity mutation harness (stopped, see below); the two clean runs owed at the landing head are NOT complete |

Driver: sequential, `nice`, a fresh `mktemp -d` HOME, host load about 22-34 (shared host). Home path user name replaced by `<U>` in the logs.
Every log ends with `EXIT=<code> SECONDS=<n> HEAD=<commit>`.

| Suite | Log | Result (run 1) |
| --- | --- | --- |
| `scripts/lib/test_host_capacity.sh` | `test_host_capacity_run1.log` | 709 passed, 0 failed, EXIT 0 |
| `test_precheck_mem_cap_host_adaptive.py` | `precheck_mem_cap_run1.log` | 0 failed, EXIT 0 |
| same, `--mutations` | `precheck_mem_cap_mutations_run1.log` | 39 killed, 0 survived or broken, control passes, EXIT 0 |
| `scripts/codegraph/tests/test_unit_safe.sh` (full) | `test_unit_safe_run1.log` | `SUMMARY cases=89 failed=0` (U88, U89 PASS), EXIT 0 |
| `test_memfloor_mutations.sh` (GOLD, 95 mutants incl. H44-H52, negative control R25) | `test_memfloor_mutations_run1.log` | `SUMMARY cases=96 failed=0`, EXIT 0 |
| `scripts/gates/cm_host_limits_derived.sh --base-ref 289c137b` | `gate_cm_host_limits_derived_run1.log` | VERDICT PASS, EXIT 0 (before the fix on the merge: `gate_before_baseline_fix_merge.log`, 16 violations) |
| `scripts/lib/test_host_capacity_mutation.sh` | `test_host_capacity_mutation_run1.log` | NOT COMPLETE: stopped by SIGTERM after 497 s with 4 of 135 mutants run (all KILLED); EXIT=143. Not a result |

Not run: the host_capacity mutation harness to completion (about 2 h or more at this load; `scripts/lib/host_capacity.sh` is unchanged
by this round and `test_host_capacity.sh` gained one assertion, so every earlier kill stays a kill - a reading, not a measurement);
the gate's own mutation test (`cm_host_limits_derived_mutation_test.sh`, 1.2-1.8 h; gate code unchanged); a second clean run of
any suite.

`mutant_check_RC.sh` is the helper that applied the reviewer mutants RC1-RC7, RC12, RC15 (exact texts of
`tools/rv_cg_muts.py`) to a sandbox copy and ran U88/U89: each of the 9 failed U88 or U89 (observed before adoption as H44-H52),
and the unmutated tree passes both.

`SHA256SUMS` lists every file of this directory except itself.

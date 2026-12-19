# Mutants run for review r1 (dynamic-limits)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19 |
| Status | evidence of review r1 mutants; round-4 additions listed in `docs/host_limits/evidence/r2_2026-12-18/final_runs/README.md` |


Shell library (`hc_results.tsv`, driver `drv_hc.py`): 29 mutants plus an unmutated control.
Adopted verbatim from the review: R27, R31, R32, R33, R34, R35, R36. Derived by property: D01-D22.
Result: all killed except R34 (equivalent) and D22 (a real gap, killed after the first run by a new test: the
test now builds a complete sibling directory so only the path rule can refuse a relative own path; see
`scripts/lib/test_host_capacity.sh`, "r1 F9 a relative own path").
R34 is equivalent after the F10 fix: an empty cpu.max is refused by the period check as well, so removing the
`max` branch refusal changes nothing; D21 covers the same class non-equivalently and is killed.

Python twin (`py_results.tsv`, driver `drv_py.py`): RV-P4 and RV-P14 adopted verbatim, D-P20 to D-P31 derived.
All killed except D-P23 (removing the `S_ISDIR` check), which is equivalent: reading `f/memory.max` under a file
raises NotADirectoryError anyway.

The scanner and gate mutants (RV-S2, F4, F8, F11) are rows of `SCAN` in
`scripts/gates/cm_host_limits_derived_mutation_test.sh`, judged by that test. The codegraph mutants H40-H43 are rows of
`scripts/codegraph/tests/test_memfloor_mutate.py`, judged by `test_memfloor_mutations.sh`.

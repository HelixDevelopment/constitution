# probe_slow3 report
Clone: /mnt/DATA7TB/helix-work/reviews/probe_slow3 at 2fca6975a1f205f9259a29b3985812497db0d71d (fetched by sha from the operator repo; clone had no origin). Run detached, nice 15, env -i + fake HOME, stdin /dev/null, timeout 3h, max 2 at a time.

| test | result | wall time |
|---|---|---|
| scripts/gates/cm_gate_env_reads_allowlisted_mutation_test.sh | EXIT=0, "META PASS ... kills every mutant" | 4339 s (72 min) |
| scripts/gates/cm_host_limits_derived_mutation_test.sh | EXIT=0, "mutation test: PASS", 0 SURVIVED/BROKEN | 4407 s (73 min) |
| scripts/gates/cm_exported_doc_visually_validated_mutation_test.sh | EXIT=0, 231/231 GREEN, 0 failures | 1858 s (31 min) |
| ..._reviewer_mutants_test.sh / ..._html_oracle_test.sh (siblings) | EXIT=0 | 284 s / 33 s |

No failures: no stale mutation anchors, no topology failure. The earlier INCONCLUSIVE (>900 s) is just runtime: all three are slow-but-healthy.
- gate_env: each closure-test mutant re-runs the census over a copy of the 801-file gates tree, ~8-11 min per mutant (N3a..N7b, N6a/b).
- host_limits: ~1 min per mutant, ~150 mutants.
- exported_doc: 456-cell matrix, most time in cells with timeout 40.
Recommendation: give these three a per-test budget of >= 2 h (gate_env, host_limits) and >= 1 h (exported_doc) in the full retest, or register them as long/sharded; no code fix needed. Load stayed < 13 throughout.

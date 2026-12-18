# g3 round 7 (fix round after NO-GO review g3_s1)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Roadmap-Item | CON-PENDING-G3-HERMETIC |
| Status | PARTIAL: helper fixed and proven; census v2 only drafted |

## Done
- `tests/lib/hermetic_home.sh`: inherited-state proof (F-S1-1), no `$HOME` fallback (F-S1-5), stray `HH_CENSUS_PROBE` ignored (F-S1-6).
- `tests/lib/test_hermetic_home.sh`: all 10 decoys, fake account home, the five escape forms as permanent fixtures (F-S1-3/4).
- `tests/lib/test_hermetic_home_mutation.sh`: 38 mutants incl. 7 new (see report).
- Census: `#OPERATOR_ACK` requirement for baseline growth, merge-base ratchet, probe arming + TOP/rc 87 proof (F-S1-6/7).
- Install tests: `CONSTITUTION_RULES_SWEEP=rules-only` in `tests/install/lib.sh` (F-S1-12); hook default untouched.

## Owed
- `hermetic_census_v2_draft.py.txt`: a wider static net plus dry decoy runs. Measured on this tree: 994 candidates vs 183 census rows
  (about 830 unclassified). Classifying them (`--classify`, bubblewrap dry decoy runs) and the LIVE/OWED rows for
  `tests/pi-constitution/run_all.sh`, `tests/jev/run_all.sh`, `tests/opencode_live/test_opencode_live_matrix.sh` is NOT done (F-S1-2 open).
- A dedicated full-sweep install test with an adequate time budget.
- Tracker items to file: CON-PENDING-G3-HERMETIC, CON-PENDING-G3-HERMETIC-ADOPT, CON-PENDING-G3-CENSUS-V2, CON-PENDING-G3-INSTALL-FULL-SWEEP, CON-PENDING-G3B-SYMLINK-GATE.

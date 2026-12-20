# Review round 5 evidence (vehicle/dynamic-limits)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Head of the final runs | 718250ced0fff595ca6a9a0d9aaddb5400f813a8 |

Machine-written logs. Each `run*` log starts with the head, the start time and `/proc/loadavg`, and ends with the exit
status. Integrity: `SHA256SUMS` (`sha256sum -c SHA256SUMS`). `nproc` reported 16 (`nproc --all` 16) when this file was written; the 1-minute load at the start of each suite was 17 to 44.

## RED before the fixes

| File | What it shows |
| --- | --- |
| `r5_red_lib.log` | round-4 suite on the e51ffbc2 library: walk mutants RV-L1, RV-L1m, RV-L1x, RV-L2 and RV-L5 survive (RV-L1c was already killed) |
| `r5_green_lib.log` | the same mutants killed once the live-shape fixtures were added |
| `r5_red_cg.log` | codegraph_safe mutants H22/H23 survive the round-4 cases and are killed by U81 |
| `r5_red_scanner.log` | scanner selftest on the r4 scanner: 9 frame, multi-hit and closing-line needles fail |
| `r5_red_scanner_head.log` | the 20 new needles run through the b05c78e5 scanner: 9 FAIL |
| `r5_gatemut_two_survivors_before_needles.log` | gate mutation run that left 2 survivors (R3-C, heredoc body); two needles were added and both are now killed |

## Two final runs on the committed head (all exit 0, both runs identical)

| Suite | Result |
| --- | --- |
| `scripts/lib/test_host_capacity.sh` | 194 passed, 0 failed |
| `scripts/lib/test_host_capacity_mutation.sh` | 59 killed, 0 survived, 0 broken |
| scanner `--selftest` | 40 positive, 1 python, 2 multi, 9 multi-line, 3 negative, 2 comment, 0 failed |
| `scripts/gates/cm_host_limits_derived.sh` | PASS, 2701 literal code lines = baseline 2332 keys / 2701 occurrences |
| `scripts/gates/cm_host_limits_derived_mutation_test.sh` | PASS, 38 killed, 0 survived, 0 broken; gold equals want |
| `scripts/codegraph/tests/test_unit_safe.sh` | 81 cases, 0 failed |
| `scripts/codegraph/tests/test_memfloor_mutations.sh` | 68 cases, 0 failed |

These are hermetic unit and gate-logic tests (fixture cgroup trees, stubbed measurements) plus live control needles
on this host; they are not evidence of behaviour on any other host (§11.4.289).

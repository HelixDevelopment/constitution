# Review round 6 evidence (vehicle/dynamic-limits, structural replacement after the round-5 NO-GO)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Parent commit (round-5 tip, the RED target) | 8cf5f5f44d255720e4d9430974b8491b2669f99c |
| Round-6 commits | 1fb08807ee80f12e6268f17d4ab8ae07bbbb4dfd (the replacement), a3020a781a16c77617949d8ac2d1056195209256 (comment fix) |
| Head of the two final runs | a3020a781a16c77617949d8ac2d1056195209256 |
| Merge base with `main` | a420d8c748a83b212972774b588ec151eff27561 |

Machine-written logs. Each `run*` log starts with the head, the count of modified tracked files (`dirty=0` on every
final log), the start time and `/proc/loadavg`, and ends with the exit status and the end time. Integrity:
`SHA256SUMS` (`sha256sum -c SHA256SUMS`). `nproc` reported 16 (`nproc --all` 16). Every suite ran with `nice -n 10`,
one suite at a time; the runner waits while the 1-minute load is above 25. Measured 1-minute load at the start of each
suite: run 1 from 3.98 to 11.00, run 2 from 4.16 to 24.03. Paths under the user's home directory are shown as
`/home/<U>`.

## RED, on the round-5 tip

| File | What it shows |
| --- | --- |
| `red/a_rv5_mutants_vs_tip_test.log` | reviewer mutants RV5-1/2/3/5/7/11 against the tip's `test_host_capacity.sh`: 0 killed, 6 survived |
| `red/b_new_test_vs_tip_library.log` | this round's `test_host_capacity.sh` (property test against the independent oracle, leading zeros, `cpu.max` without a trailing newline, int64 bounds) against the tip's library: 212 passed, 10 failed |
| `red/c_precheck.log` | this round's precheck test against the tip's sources: the readiness check refuses an 8192 MiB pack on a smaller verifier (1 failed); reviewer mutants P-1 and P-2 survive the tip's own test |
| `red/d_scanner_needles_vs_tip.log` | this round's scanner needles judged by the tip's scanner: 32 wrong (substring derivation, open annotation set, file and comment classification) |
| `red/e_gate.log` | the tip's gate: a flag without a value hangs (exit 124 under a 10 s bound, want 64) for `--root`, `--baseline`, `--base-ref`; no merge-base gives PASS (want BLIND 2); a scanner exit 64 is passed through and exit 0 with two VERDICT lines is believed; four `GIT_*` variables reach the scanner; mutants G-2 and G-6 survive the tip's mutation test |
| `red/f_u82_flock_race.log` | new case U82 against the tip's `codegraph_safe.sh`: a back-to-back writer is refused (exit 3) while the detached supervisor of the previous `--wait` run still holds the inherited flock |
| `red/g_hc_harness_hang_o19.log` | this round's host_capacity mutation harness, before it had a per-mutant bound, hung on mutant O-19 (a `continue` at the bottom-stepping `while :` walk loops forever); it was stopped by hand |
| `red/h_gate_mutation_four_survivors.log` | the gate mutation test on the round-6 working tree before the G39/G40 witnesses and the reworked META check: 4 survivors (SM1, R3-C, two self-test mutants) |

## Two final runs on the committed head a3020a78 (every suite exit 0, both runs identical)

| Suite | Run 1 | Run 2 |
| --- | --- | --- |
| `scripts/lib/test_host_capacity.sh` | 225 passed, 0 failed | 225 passed, 0 failed |
| `scripts/lib/test_host_capacity_mutation.sh` | 86 killed, 0 survived, 0 broken (bound 75 s per mutant) | 86 killed, 0 survived, 0 broken |
| `scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py` | 0 failed | 0 failed |
| the same, `--mutations` | 10 killed, 0 survived or broken | 10 killed, 0 survived or broken |
| scanner `--selftest` (`python3 -W error`) | 50 positive, 1 python, 2 multi, 9 multi-line, 47 derivation (18 alternatives, both directions), 12 file, 3 negative, 2 comment, 0 failed | identical |
| `scripts/gates/cm_host_limits_derived.sh` (default mode) | PASS; 2802 literal code lines = baseline 2405 keys / 2802 occurrences; base a420d8c7 has no baseline (first introduction, growth not checkable) | identical |
| `scripts/gates/cm_host_limits_derived_mutation_test.sh` | PASS; gold equals want; 85 killed, 0 survived, 0 broken; META 11 of 11 refused for their own reason; STUBS as wanted | identical |
| `scripts/codegraph/tests/test_unit_safe.sh` | 82 cases, 0 failed | 82 cases, 0 failed |
| `scripts/codegraph/tests/test_memfloor_mutations.sh` | 68 cases, 0 failed | 68 cases, 0 failed |

Run-to-run comparison: after removing the `#` header and footer lines, durations and temporary paths, the two runs'
logs have the same sha256 for every suite; the only difference left in `test_memfloor_mutations` is the random name
of its temporary work directory.

## Other files

| File | What it shows |
| --- | --- |
| `dev/branch_added_literals.py` | lists literal code hits of the enumeration that sit on a line this branch added against the merge base; prints a positive control (hits of any class on added lines) |
| `dev/branch_added_literals_on_head.log` | on the a3020a78 tree: 72 added files, 11809 added lines, 0 literal code hits on added lines, 378 hits of any class (the join sees added lines) |
| `dev/branch_added_literals_needle.log` | control needle: one literal row planted on an added line of a copy of the enumeration is reported (1 hit) |
| `dev/gate_default_mode_dev.log` | the gate in default mode on the working tree before commit 1fb08807: PASS, 56.62 s wall, max RSS 27352 kB (the final runs took 54 s and 67 s between their start and end stamps) |
| `dev/gate_mutation_dev2.log`, `dev/host_capacity_mutation_dev2.log`, `dev/precheck_mutations_dev.log` | development runs on the working tree before commit 1fb08807 (not the final evidence) |
| `superseded_head_1fb08807/` | a complete green run 1 on commit 1fb08807 and an interrupted run 2; run 2 was stopped by hand when a comment defect was found (the property-test comment said 60 random chains, the test generates 40), fixed in a3020a78; the final runs above are on a3020a78 |

## Honest boundary (§11.4.289, §11.4.6)

These are hermetic unit and gate-logic tests (fixture cgroup trees, stub scanners, stubbed measurements, a seeded
random fixture generator and an independent Python oracle) plus live control needles on this host. They prove the
library, the scanner and the gate decide as specified on those inputs. They are not evidence of behaviour on any other
host, on cgroup v1 or hybrid hosts, or of a live supervised bulk index run with the derived floors (still owed, see
`docs/host_limits/README.md`, remaining item 4). The growth check of the gate is vacuous on this vehicle because the
merge base has no baseline file (first introduction).

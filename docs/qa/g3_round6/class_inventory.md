# G3 round 6 (structural replacement): class inventory by property (§11.4.276(C))

| Field | Value |
| --- | --- |
| Revision | 1 |
| Status | evidence for the structural replacement of the round-5 hermetic-census approach |
| Roadmap-Item | CON-PENDING-G3-HERMETIC (tracker id not yet filed) |

The property: a test that can reach a real CLI never reaches it with the caller's real HOME or config. Round 5 found
seven findings that were one class: the guard and the census each assessed text, not the working property, and each had
slack. This replaces them with checks of the working property. Decision points are listed with the test that decides
each and the mutants that make each test fail.

## Decision points, test, mutants

| # | Decision point | Decided by | Mutants that must die |
| --- | --- | --- | --- |
| D1 | Which scripts are census candidates (reach, not text) | `test_hermetic_census.sh` real-tree needles (direct, indirect `"$PI"`, wrapper, live claude, `npm root -g`, negative, basename collision) and fixtures I1-I5 | I1-I5 (reach kind dropped), M-series |
| D2 | HH class means a working sandbox | helper run-time proof (`HH_CENSUS_PROBE`) | A, B, C (text-only passes), H1-H8 (`hh_init` dropped from each real HH file), P1-P5 |
| D3 | Live legs are explicit | LIVE class, sha pin, note must start `live leg:`, baseline name | L1-L4 |
| D4 | Ratchet has no slack | exact `#OWED_COUNT`/`#LIVE_COUNT`, baseline name list, `--prev-baseline` | D1-D4 (count, swap, shrink) |
| D5 | Sandbox refusals are exact | `test_hermetic_home.sh` H5, H12, H16, H16b | HM4, HM12 (root HOME), F3-root, F3-account-home, F3-ancestor, F3-unwritable, F3-containment-by-text |
| D6 | Guard stubs cover the full CLI set | H13, H14 | N1, N1b-f, F3-stub-existence-not-checked, F3-stubs-flag-never-set |
| D7 | Config variables are unset | H15 | N3 and one mutant per variable, F3-var-set-check-dropped |
| D8 | Containment is exact, not prefix | H16 | N2, N2b |
| D9 | Needle calls do not resolve through PATH | consumers use `$HH_SB/guardbin/pi` | tests test_pi_required_packages.sh:457, test_round8.sh, test_round9.sh (stub counted on a PATH miss) |
| D10 | `tree_sig` sees symlink targets | pi mutation harness `sigcase` retargeted-symlink case | X1 (drop ` -> %l`) |
| D11 | Census tool itself | C1-C8 | C1-C8 |
| D12 | Manifest and excluded set no worse than main | `run_full_suite.sh --verify-manifest` (37 problems, all existing) | n/a (not run: the two manifest mutation tests are forbidden) |

## Reviewer mutants adopted

C1, C2, N1, N1S, N2, N3, N3I, N3L, HM4S, X1, X2, F1, HX1, HX2, EM1, EM2 are mapped onto the rows above (the helper
mutants N1-N3 and HM4 live in `tests/lib/test_hermetic_home_mutation.sh`, the census mutants C1-C8 and A/B/C, D1-D4,
H1-H8, I1-I5, L1-L4, P1-P5 in `tests/lib/test_hermetic_census.sh`). Their exact bodies were not available to the author,
so the match is by property, not by byte: UNCONFIRMED that each of the reviewer's own mutants dies; the reviewer should
re-run them.

Derived beyond the list: 31 helper mutants, the census fixture mutants M1-M19, I1-I5, L1-L4, D1-D4, P1-P5, C1-C8,
H1-H8 (see the two test files for the live counts).

## Honest limits

- The census HH probe executes each HH test file up to `hh_init` (the helper then exits) under a scratch HOME with
  decoy variables and guard stubs. It never runs a file past `hh_init`.
- The OWED total is 142, up from 124, because the by-reach census found more members. That is a re-baseline and
  needs acknowledgement.
- A script that reaches a CLI only through a path the census cannot see (eval of a built string, a binary) is not found.

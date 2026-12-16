# Structural replacement of the unreadable-input tests (`vehicle/jev-calib-structural`, 2026-12-16)

Base: `8cbba03d`. Code and test head that both full runs used: `82cad946` (the last column of `runs.tsv`).
Evidence class: UNIT / gate-logic (§11.4.289(C)(2)). The calibrator is a recording stub and the host inputs are files behind
the `JEV_TEST` seams. Nothing here proves behaviour of a live systemd unit or of a real labeller.

## What the recurring class was, and what replaced it

Earlier rounds added one point fixture per finding, so the tests pinned the named instance and not the class.
`tests/jev/test_jev_calibrate_unreadable_matrix.sh` generates the cross product instead:
2112 cells = (1 + 7 unusable-input subsets x 9 malformation kinds + 2 no-PSI kernels) x 4 run kinds x 8 path cells.
The cell count, unique ids and verdict count are checked, and the instrument has positive and negative control needles.

## Findings

| Finding | What was done | Evidence |
| --- | --- | --- |
| Reviewer mutants MA, MA2, MB, MD, ME, MS1 | Old tests at `8cbba03d`: MA, MD, ME, MS1 survived; MA2 and MB failed only with `MUTANT-SETUP-ERROR` (no behavioural failure). All six are now killed by behavioural assertions. | `survivors_old_tests.txt`, `SURVIVOR_old_*.log`, `reviewer_mutants.py.txt`, `survivor_driver.sh`, run logs |
| R5-F5 second signal during the commit renames | Exit code pinned (the first signal wins) by case FF2 and mutant `commit-last-sig-wins`. No code change: the code already behaved this way. | adaptive shard 3 log |
| R5-N1 `mutant()` counted non-behavioural failures | A parse check first; only behavioural `FAIL` lines count; self-tests MT-SELF. | `red_r5n1_old_counter.txt` |
| O3 `MAX_MEM_PSI` above `HARD_MEM_PSI` | Reproduced (real), then fixed: the hard ceiling is now evaluated independently of the busy verdict. Test T5h (32-cell grid plus one mutant). This is a behaviour change. | `red_o3_hard_ceiling.txt` |
| O1 literal username in tracked docs | Owed, NOT fixed (outside this branch's scope). Checked with a positive and a negative control needle. | list below |

O1, files carrying the literal username `<U>` (matching line counts): `docs/findings/covenant_propagation_divergence_2026-12-03.md` (4),
`docs/findings/helixqa_gap.md` (2), `docs/findings/payg_remediation.md` (2), `docs/findings/queue_t005_con_574_con_624.md` (4),
`docs/findings/verification_v76.md` (2), `docs/jev/MASTER_TODO.md` (2).

## Honest disclosures

- Matrix mutants visit the cells in a stride order and stop at the first batch with a mismatch; a `KILLED` line reports the
  mismatches seen up to that point, not the total over all 2112 cells. The unmutated script runs every cell.
- Two signals delivered during the SAME rename are handled in signal-number order by the shell; that case is not pinned by a test.
- Some golden-false assertions in the adaptive suite were relabelled from "control" to "golden-false:" so that they count as
  behavioural kills. `rv8-mv-probe-gone` is in fact an "always refuse" mutant; `s1-mv-probe-ignored` was added as the mutant
  that removes the probe.
- `run_all_files.sh` points the live suite at a nonexistent alias, so it SKIPs by design (`pass=0 fail=0 skip=1`).
- Load: it rose above the 20 threshold (about 23) during the first development run of the matrix, caused by that run itself.
  The runner of the two full runs waits for load below 20 before each file.
- `scripts/gates/cm_full_suite_manifest_complete.sh` still FAILs with 36 problems, the same count as on the base `8cbba03d`.
- `docs/findings/jev_calibration_owed_2026-12-16.md` row P2 is stale (says the decision is pending and cites test T5u, now
  replaced by the matrix). Not changed.
- P1 (calibration promotion rule, §11.4.285) is a separate owed item: not touched, not claimed.

## Files

`runs.tsv` and `run<N>_<file>.log`: two full runs of the 14 suite files on a detached checkout of `82cad946`, with the local
username replaced by `<U>`. `scan_result.txt`: username scan of this directory with its control needles. `SHA256SUMS`: checksums.

## Full runs

Run 1 and run 2 are identical per file (name, rc, summary line): 14 files each, every rc 0, pass=1044 fail=0 skip=1.

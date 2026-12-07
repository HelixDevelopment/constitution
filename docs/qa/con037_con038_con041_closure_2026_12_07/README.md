# Closure evidence — CON-037, CON-038, CON-041 (2026-12-07)

Three `Bug` items were still `Queued` in `docs/workable_items.db` while the shipped code already
carried each fix. This directory holds the evidence used to close them: the regression suites that
must pass, and the §1.1 mutations that reintroduce each defect and must make those suites FAIL (the
failing-before proof that the guard is load-bearing, not decoration).

| Item | Defect | Fix in the shipped code | Regression test | §1.1 mutation (defect reintroduced) |
| --- | --- | --- | --- | --- |
| CON-037 | `replica_for` (the R6 mutation runner's synthetic-tree builder) could write THROUGH a symlink at the mutation target, editing the real tree | `_refuse_symlinked_target()` in `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh`, called from `replica_for()` before the mutant write; refuses a lexical symlink, a resolved escape, and a symlinked ancestor (`REFUSED (CON-037): …`) | `scripts/fastcycle/tests/test_replica_for_symlink_guard.sh` — case `[RF-mutation]` runs the extracted `replica_for` with its guard call removed and shows the escapes go through | same file, case `[RF-mutation]` (paired §1.1: the guard-less `replica_for` writes out of the replica, so the escape cases FAIL) |
| CON-038 | `rollback` preflight did not check that the ledger directory was writable, so it could start applying and fail half-way | `Ledger._need_writable_dir()` (preflight only, creates nothing) called for both ledger files' parent dirs, rule `W-ledger-dir-writable`, in `scripts/constitution_ext/wiring_ledger.py` | `tests/extensions/test_wiring_ledger.sh` — `M1a*` and `M1b*` (refused rc 3, nothing changed, refusal names the unwritable directory, and a rerun converges once the permission is fixed) | both `_need_writable_dir(...)  # RULE:W-ledger-dir-writable` calls replaced with `pass` → 4 targeted FAILs, `PASS 249 FAIL 4` |
| CON-041 | a refusing `backup` created `.constitution` (state dir, key, `.gitignore`) BEFORE validating its arguments, so a rejected run left state behind | every argument is validated before the first side effect (`Ledger.backup()`, in-source comment cites CON-041) | `tests/extensions/test_wiring_ledger.sh` — `CON-041 *` (hostile, absolute, reserved and directory paths are refused rc 3 AND leave no `.constitution` and no backup dir; plus a valid-backup control) | `self.key(True)` re-inserted before the validation loop → 4 targeted FAILs, `PASS 249 FAIL 4` |

## Files

- `con037_replica_for_symlink_guard.out` — `SUMMARY pass=10 fail=0`, rc 0.
- `con038_con041_wiring_ledger_suite.out` — `wiring-ledger: PASS 253 FAIL 0`, rc 0.
- `con038_mutant_M1_ledger_dir_not_checked_suite_fails.out` — the CON-038 mutation run:
  `FAIL M1a nothing changed: the created-later file is still there (no partial apply)`,
  `FAIL M1a nothing changed: base.txt not restored (expected [changed] got [base])`,
  `FAIL M1a refusal names the unwritable directory (missing [not a writable directory] in: refused: Permission denied)`,
  `FAIL M1b nothing changed: made.txt still there`; `PASS 249 FAIL 4`, rc 1.
- `con041_mutant_state_created_before_validation_suite_fails.out` — the CON-041 mutation run:
  four `FAIL CON-041 … left no .constitution behind`; `PASS 249 FAIL 4`, rc 1.

## Commands

```
bash scripts/fastcycle/tests/test_replica_for_symlink_guard.sh
bash tests/extensions/test_wiring_ledger.sh
# mutation runs: a copy of wiring_ledger.py with the guard removed/restored, driven through the
# suite's own override:  WIRING_LEDGER_IMPL=<mutant.py> bash tests/extensions/test_wiring_ledger.sh
```

Honest boundary: the mutations were applied to a copy of the module outside the repository (never to
the tracked file) and the tracked file is unchanged by this work; the two `.out` mutation logs record
the suite's own FAIL lines, which is the failing-before evidence.

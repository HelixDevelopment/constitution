# Verification evidence — eight fastcycle items audited in the 2026-12-03 overnight cycle

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T01:15:00Z |
| Status | active |
| Items | CON-092, CON-093, CON-097, CON-099, CON-119, CON-127, CON-128, CON-129 |
| Tree | `main` after merge `d9d58e8c` |
| Method | reproduction-first (§11.4.292): each item's OWN test driven on the current tree |

## Table of contents

- [The one fix — `test_io_trace_build_map_r6_regression.sh` (CON-099)](#the-one-fix-test_io_trace_build_map_r6_regressionsh-con-099)
- [Cross-checks that the older fixes are real (not vacuous passes)](#cross-checks-that-the-older-fixes-are-real-not-vacuous-passes)
- [Honest limits](#honest-limits)


Seven of the eight were already fixed by later work; one was still broken and is fixed here; one has a verified
half and an unconfirmed half and is therefore NOT closed. Every proof below is a command that a reader can re-run.

| Item | Verdict | Proof |
| --- | --- | --- |
| CON-092 | ALREADY FIXED | `test_consumer_section_con092_red.sh` → `rc=0 all ok` (C5–C9 per-section skips, `sh:77 bash:77`); `…con092_mutations.sh` → `rc=0`, 8/8 mutants killed (H2 skip→0, H3 fail→skip, H7 absolute-under-root) |
| CON-093 | ALREADY FIXED | all nine driven canon-alone: `test_backstop_red.sh`, `test_flake_ledger_red.sh`, `test_mutation_reuse_red.sh` → `rc=77` + `SKIP-SECTION: contracts…` + `SUMMARY pass=15 fail=0`; `test_evidence_ref`, `test_governance_subset`, `test_resume_revalidate` → `rc=0`; `test_reopen_rate_red.sh` → `rc=0`; the two `*_mutations` suites → `rc=77` naming the consumer-only script |
| CON-097 | ALREADY FIXED | `test_canon_root_rename_con097_red.sh` → `rc=0`: *"none of 184 test files reaches canon as $ROOT/constitution"* + 5 live-rename passes; `…_mutations.sh` → 9/9 killed |
| CON-099 | 9 FIXED, 1 honest skip, **1 WAS BROKEN → FIXED** | `test_custody_sweep_r11/r13/r15/r6/r9` → `rc=0`; `test_gate_shard_r3`, `test_fc_entry_r10`, `test_precheck_slicer_red` → `rc=0`; `test_host_guard_red` → `pass=140 fail=0`; `test_escape_classify_malformed_red` → `rc=77` (consumer config). The fix: `test_io_trace_build_map_r6_regression.sh` |
| CON-119 | ALREADY FIXED (same defect as CON-111, fixed at `ee2c4261`) | `TMPDIR` length 196 → `rc=0 SUMMARY pass=140 fail=0 skip=12`, zero `AF_UNIX path too long` |
| CON-127 | ALREADY FIXED | `tests/layout/test_round8_git_env.sh` → `PASS=133 FAIL=0`, including `CM-2 … porcelain empty` and `CM-3 … rc=0` |
| CON-128 | **daemon: FIXED / wiring test: NOT REPRODUCIBLE → item NOT closed** | daemon probe: `children=[sleep 600]`, SIGTERM → `daemon alive: no`, `RESULT: NO ORPHAN`; the wiring test itself cannot run canon-alone (`rc=77 rb05_mock_absent`), so its orphan census is verified by source reading only |
| CON-129 | ALREADY FIXED | with `sqlite3` shimmed to exit 127, `test_reopen_rate_red.sh` → `rc=0`, `ok control needle #2` — the needle now uses python3's `sqlite3` module |

## The one fix — `test_io_trace_build_map_r6_regression.sh` (CON-099)

- **RED before:** `rc=1`, `FAIL: D1/D2 … unshare: write failed /proc/self/uid_map: Operation not permitted`,
  `Summary: ok 7 / NOT ok 2`.
- **Root cause, proven independent of the tree:** a bare `unshare --map-root-user true` → `rc=1` EPERM on this
  host, while `unshare -U true` → `rc=0`. The environment lacks user-namespace root mapping; the test was
  asserting a capability the host does not have.
- **GREEN after:** `rc=77`, `ok 7 / NOT ok 0`, `SKIP-SECTION: Section D … reason=topology_unsupported`. 77 is not
  0, so this can never be mistaken for a PASS; `run_all.sh:96` counts it as an honest SKIP (§11.4.3).
- **Paired mutation:** disabling the new probe (`if false; then`) restores `rc=1` / `NOT ok 2`, so the fix is
  load-bearing rather than a silenced assertion.

## Cross-checks that the older fixes are real (not vacuous passes)

- CON-127 revert (drop `.gitignore` from the fixture) → `FAIL: CM-2`, `FAIL: CM-3 (rc=3)`, `PASS=131 FAIL=2`.
- CON-129 revert (put the CLI needle back) under the shim → `rc=1 NOT ok control needle #2 … BLIND sqlite3-cli`.

## Honest limits

- CON-128 is left OPEN: its daemon half is proven, its wiring-test half could not be driven here.
- CON-099's residual carrier-match finding (`test_precheck_slicer_red.sh:433`, tracked separately as CON-140) is
  untouched by this audit.
- These are single runs; §11.4.40's retest re-runs them for release evidence.

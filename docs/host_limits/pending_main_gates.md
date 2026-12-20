# Pending main-gates items (branch task/main-gates-m1-m2)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-20 |
| Status | open items; none closed by this change |

Items recorded by the round-2 fix of branch `task/main-gates-m1-m2` (review round 1: `/mnt/DATA7TB/claude-tmp/reviews/m1m2_r1/report.md`).

## CON-PENDING-MAIN-GATES-ORIG-HEAD (review F2, important, pre-existing, NOT fixed here)

`scripts/gates/cm_host_limits_derived.sh` adopts git's `ORIG_HEAD` as a pre-update base whenever it is a strict ancestor of HEAD. An
older base allows more growth (the baseline only ratchets down), so a stale `ORIG_HEAD` can relax the ratchet the same way the
removed `CONSTITUTION_UPDATE_OLD_REF` read did. It is repository state, not an environment variable, so it was outside the M1
allowlist scope. Fix direction: adopt it only through the explicit `--pre-update-ref` flag, or bound it by the trunk merge-base;
reproduction shape: the G80/G81 fixture of `cm_host_limits_derived_mutation_test.sh` with a hand-set `ORIG_HEAD` instead of the env.

## CON-PENDING-MAIN-GATES-F4-F5 (review F4, F5) -- RESOLVED by operator decision: safe bare mode

Resolution (round 3): both tools now print usage and exit 64 when run bare, exit 2 (`SETUP`) on a bad worktree or file, and are `member`s of `tests/gates/test_gate_tool_bare_modes.sh` (manifest rows added; excluded ceiling NOT raised). The text below is the original finding.

Two tracked files have no honest census row without raising the excluded ceiling, which is operator-owned (`config/full_suite_excluded.lock`):

- `tests/gates/gate_verdict_mutants.sh` is an argv-driven mutant driver (`--file F --env VAR` required). Bare, it exits 2, a permanent FAIL as an `entry`. No test invokes it, so it cannot be a `member`.
- `docs/host_limits/evidence/r2_2026-12-18/final_runs/mutant_check_RC.sh` is a one-off review helper (hard-coded paths). Bare, it exits 0 having tested nothing (a decoration PASS as an `entry`).

Both would be `excluded` with `reason: tool: ...`; that needs the excluded-ratchet raise plus `--accept-excluded-change <reviewer>`. Until the
operator decides (raise the ceiling, or give each a safe bare mode, or remove them), their rows are NOT in `config/full_suite_manifest.tsv`
and `--verify-manifest` reports exactly these two census files without a row (exit 3).

## Suggested follow-up (review gap note)

No instrument checks the semantic truth of an allowlist `kind`; the gate checks closed-set membership and coverage only.

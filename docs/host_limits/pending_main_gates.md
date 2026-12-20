# Pending main-gates items (branch task/main-gates-m1-m2)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20 |
| Status | one open item (ORIG-HEAD, pre-existing); F4-F5 resolved; round-2 findings R2-1 and R2-2 resolved; the two ids below are placeholders, not yet tracker items |

Both ids in this file (`CON-PENDING-MAIN-GATES-ORIG-HEAD`, `CON-PENDING-MAIN-GATES-F4-F5`) are placeholder ids used as `Roadmap-Item:` trailers; neither is a tracked workable item yet (review round 2, R2-4). Filing them is owed.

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

## Review round 2 findings, resolved in round 4

- R2-1: the three tool members (`mutant_check_RC.sh`, `gate_verdict_mutants.sh`, `test_host_capacity_xmuts.py`) were still planned as their own units under `--include-heavy`, where a bare run is a FAIL, because the covering scripts discarded each invocation's exit status in the runner's shell model (`echo $? >file`, an unconsumed `name="$(...)"`, `if ! cmd || cmp`). The covers now consume the status (`rc_<case>=$?` then a deciding test; `|| { ...; continue; }`); `tests/gates/test_full_suite_tool_members_not_alone.sh` asserts, with the runner's own `discarded_members()`, that none of them is discarded in either mode, with two paired mutants.
- R2-2: `scripts/post_update_hook.sh` STEP 5e now passes the validated old commit of the update range as `--pre-update-ref` to the sweep, which forwards it to rows that carry the token `@PRE_UPDATE_REF@` in their args column (CM-HOST-LIMITS-DERIVED). The gate still never reads `CONSTITUTION_UPDATE_OLD_REF`. Test: `tests/gates/test_pre_update_ref_forwarding.sh`.

## Suggested follow-up (review gap note)

No instrument checks the semantic truth of an allowlist `kind`; the gate checks closed-set membership and coverage only.

## Review round 3 (r3c) follow-ups, GO-with-follow-ups (placeholders, not yet tracker items)

Report: `/mnt/DATA7TB/claude-tmp/reviews/m1m2_r3c/report.md`. All minor-class under section 11.4.276(G.2). The ids are `CON-PENDING-*` placeholders; filing them in the tracker is owed (R2-4 stays open for them too).

- `CON-PENDING-MAIN-GATES-F3-TOKEN-FORM` (F3, source-defect, minor): with no id, the sweep removes only the canonical `--pre-update-ref @PRE_UPDATE_REF@`; another form keeps the literal token. Fix direction: after substitution refuse any row whose args still contain `@PRE_UPDATE_REF@`.
- `CON-PENDING-MAIN-GATES-F4-STALE-RANGE` (F4, source-defect, minor, pre-existing): `update_range_old_ref()` does not check NEW against the `CONST_DIR` HEAD, so a stale exported OLD/NEW range can forge a PASS (same on base 412aaf94). Fix direction: require NEW = HEAD or an ancestor of HEAD before forwarding OLD.
- `CON-PENDING-MAIN-GATES-F6-F9-NITS` (nits): F6 `--pre-update-ref ''` accepted as no id; F7 STEP 1 range check duplicated in STEP 5e; F8 sweep exit 4 means both usage error and PARTIAL-SKIP (pre-existing); F9 `docs/scripts/verify-all-constitution-rules.md` revision 6 but "Last modified" not updated.
- `CON-PENDING-MAIN-GATES-MUTANT-RB1` (F1, test-instrumentation, minor): surviving reviewer mutant RB1 (sweep substitutes the id into every row); add a sweep test with a token-free row and an id.
- `CON-PENDING-MAIN-GATES-MUTANT-RB6` (F5, test-instrumentation, nit): surviving reviewer mutant RB6 (hook validates OLD only); add a NEW-id validation test, together with F4.
- `CON-PENDING-MAIN-GATES-M2-MUTANT` (F2, test-instrumentation, minor): the author mutant M2 in `tests/gates/test_pre_update_ref_forwarding.sh` does not parse (`bash -n` rc 2); replace it with a behavioural mutant such as reviewer mutant RB3.
- `CON-PENDING-MAIN-GATES-R2-4-UNFILED-IDS` (R2-4, process-doc, minor): all `CON-PENDING-*` ids above, and the `Roadmap-Item: CON-PENDING-MAIN-GATES-M1-M2` trailer, are not filed in the tracker.

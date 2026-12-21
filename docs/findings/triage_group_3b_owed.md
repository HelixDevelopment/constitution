# Triage group 3b: owed items (UNFILED - owed (triage group 3b))

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-18 |
| Last modified | 2026-12-20T14:00:00Z |
| Status | open, UNFILED - owed |

Found while fixing the CON-655 symlink writers (review rounds 1 and 2 of task/triage-g3b-symlinks). None is caused by that change.

1. FIXED in round 3 (R2-4): the suite assertion "injected loadavg IGNORED without HELIX_TEST_MODE=1" now clears the variable (`HELIX_TEST_MODE= ` before the call), so the `prove_hook_mutations.sh` CONTROL run passes. The script also needed `scripts/lib/hook_install.sh`, `scripts/lib/gate_env_override.sh` and `scripts/portable_symlink_lib.sh` in its copy root (added in this change).
2. `scripts/hooks/test_label_sync_hooks.sh` lone-copy fixtures hit STEP 5e and its BLIND ERROR for the missing `scripts/verify-all-constitution-rules.sh` (e8fcfe7a, CON-672). This change sets `CONSTITUTION_RULES_SWEEP=off` in the suite so the 6 base failures clear; the sweep itself stays covered by its own tests.
3. `tests/hooks_range/test_post_update_hook_range.sh` fails 3 tests on base and head (fallback beta-only, invalid env fallback, unknown-commit fallback). Not investigated.
4. `scripts/audit/zero_findings_sweep.sh --selftest` prints `python3: can't open file .../negative_control/scripts/audit/sourced_shell_libs.py` (selftest still OK). Not investigated.
5. `CM-LABEL-SYNC-HOOKS` (`scripts/gates/cm_label_sync_hooks.sh --root .`) printed FAIL in this worktree during the change; cause not isolated (it ran before the suite fixes).

Round 2 review follow-ups, still open (all minor, test-instrumentation, pre-existing):

6. R2-5: `prove_hook_mutations.sh --fail-fast` reports KILLED for whatever assertion fails first, including load-sensitive timing assertions, so a mutant that only slowed the suite could be reported killed. Attribute the kill to the guard recorded for that mutant in `hook_mutants.py`, or leave timing assertions out of proof runs.
7. R2-6: load-unaware timing assertions in `test_label_sync_hooks.sh` (the 8 MB prompt within 4 s, the 2000 ms dedupe window, the F9 1.2 s bound) fail under host load of about 20 to 27 on 16 cores.
8. R2-7: the hook's STEP 5e wiring (`validate_constitution_rules`, its full / rules-only / off verdict mapping, BLIND) has no test of its own; only the engine is tested.
9. R2-3: the items above are not yet tracked workable items; they stay in this document until the id allocator can file them (section 11.4.302(B)).
10. R2-8 (done in round 3 for the spellings `ln -fs`, `ln --symbolic`, `command ln`, `{ ln -s`): still open: `cp -s` is not matched, and a writer that stops calling the shared mechanism drops out of the writer set instead of failing.

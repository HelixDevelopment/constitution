# Triage group 3b: owed items (UNFILED - owed (triage group 3b))

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Status | open, UNFILED - owed |

Found while fixing the CON-655 symlink writers (review round 1 of task/triage-g3b-symlinks). None is caused by that change.

1. `scripts/label-sync/prove_hook_mutations.sh` cannot pass its CONTROL run. Its `export HELIX_TEST_MODE=1` (line 35) makes the suite assertion "injected loadavg IGNORED without HELIX_TEST_MODE=1" fail in the unmutated copy. Until that is fixed, the `skill_link_failure_ignored` mutant pair cannot be shown to diverge through this script. The script also needed `scripts/lib/hook_install.sh`, `scripts/lib/gate_env_override.sh` and `scripts/portable_symlink_lib.sh` in its copy root (added in this change).
2. `scripts/hooks/test_label_sync_hooks.sh` lone-copy fixtures hit STEP 5e and its BLIND ERROR for the missing `scripts/verify-all-constitution-rules.sh` (e8fcfe7a, CON-672). This change sets `CONSTITUTION_RULES_SWEEP=off` in the suite so the 6 base failures clear; the sweep itself stays covered by its own tests.
3. `tests/hooks_range/test_post_update_hook_range.sh` fails 3 tests on base and head (fallback beta-only, invalid env fallback, unknown-commit fallback). Not investigated.
4. `scripts/audit/zero_findings_sweep.sh --selftest` prints `python3: can't open file .../negative_control/scripts/audit/sourced_shell_libs.py` (selftest still OK). Not investigated.
5. `CM-LABEL-SYNC-HOOKS` (`scripts/gates/cm_label_sync_hooks.sh --root .`) printed FAIL in this worktree during the change; cause not isolated (it ran before the suite fixes).

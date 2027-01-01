Test-side fixes from the retest diagnoses (no tracker DB change, no generated docs, DB descriptions deliberately NOT restored).

Included:
1. `docs/qa/tracker_intake_2026_11_16_v11/tools/leak_scan_mutations.py`: 12 stale mutant anchors re-anchored to the reformatted `secret_canon.py`.
2. `register_data_mutations.py` needles P10/P11/P12 and its SHA256SUMS line; `test_render_register.py` HOME-not-ancestor fix.
3. NEW (3948f5a5): `scripts/upstream_forks/check_upstream_fork_register.py` reads the item text from `body_md` instead of the derived `description` column (binding line exactly once, TP mentions), with the rationale in a code comment; `test_check_upstream_fork_register.py` mutates `body_md` accordingly. Root cause: `workable-items sync md-to-db` re-derives `description` from the title (26 items cut); `body_md` keeps the authored text. Checked in the repo DB: `**Register row:**` occurs exactly once in body_md of CON-2002..2010; CON-2012 body_md holds 3 TP- mentions (and none in `description`). Check messages keep the word "description" (tests/mutation tools assert it), so the mutation tools and SHA256SUMS needed no change.

TDD: RED first (tests switched to body_md, run against unchanged checker: passed 251 / failed 101), then the checker change: GREEN.

Verified at 3948f5a5 (env -i, fresh HOME, nice 15, worktree):
- check_upstream_fork_register.py --offline: rc 3 (PASS-OFFLINE, 0 failed checks)
- test_check_upstream_fork_register.py: passed 352 failed 0
- register_data_mutations.py: rc 0 (every data mutant CAUGHT, control after restore rc 3)
- row_mutations.py: rc 0 (PASS; 130 s); test_real_row_judged.sh: 20 passed
- test_render_register.py: 62 passed, 0 failed
- checker_mutations.py (detached): rc 0, caught 165 of 165, stale 0, 559 s
- SHA256SUMS of the register pack: `sha256sum -c` all OK
4. NEW (0dbba54e): redaction cases under TMPDIR-under-HOME. With TMPDIR under HOME, T12a/b/d, U3, U4 (test_check_upstream_fork_register.py) and the cli unknown-option case (test_render_register.py) saw `<HOME>/...` instead of `<abs>/...` because the checker redacts $HOME and the password-database home first. Reproduced on the unmodified base 2fca6975 with TMPDIR under HOME: the same 5 cases fail there (pre-existing, not caused by this PR). Fix at the tests: those paths now live under the first writable root of /dev/shm, /var/tmp, /tmp outside both homes (RED = the 5 failures, GREEN below). Overriding HOME alone is not enough when the scratch is under the real home.

Re-verified after 0dbba54e with TMPDIR UNDER HOME (env -i, HOME = mktemp -d, TMPDIR = HOME/tmp, nice 15): test_check_upstream_fork_register.py passed 352 failed 0 (158 s); test_render_register.py 62/0; register_data_mutations.py rc 0; row_mutations.py rc 0; test_real_row_judged.sh rc 0; test_real_upstream_fork_register.sh 1 passed; checker --offline rc 3; leak_scan_test.py rc 0; checker_mutations.py (detached, re-run after the test change) rc 0, caught 165 of 165, stale 0, 557 s.

NOT verified: `run_full_suite.sh --verify-manifest` and the full suite not run. No gate references these files.

Follow-ups (placeholders, not minted): CON-PENDING-MD-TO-DB-DESCRIPTION-OVERWRITE (md-to-db overwrites authored descriptions with derived ones; `scripts/reporting/report_item.sh` still calls it); CON-PENDING-MANIFEST-PER-ROW-TIMEOUT (manifest has no per-row timeout; checker_mutations.py needs a larger one than the 900 s default, measured 559 s here, planned >= 2400 s).

Draft; not to be merged yet.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
head 0dbba54e61e65f12bc31619f3a52e93fd0ec7325

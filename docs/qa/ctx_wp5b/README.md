# Context efficiency WP5b: evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T18:00:00Z |
| Status | active |

## Table of contents

- [What was run](#what-was-run)
- [Results](#results)
- [Honest gaps](#honest-gaps)

## What was run

- `tests/context/test_carrier_generate.sh`: 46 passed, 0 failed (34 s). `tests/context/test_carrier_generate_mutation.sh`: 10 of 10 mutations killed (517 s).
- The adapted scripts of the full tree (`adapted_scripts_runs_full_tree.txt`): every one exited 0 except `covenant_compact_excerpts_mutation_test.sh`, which failed once (the sandbox lacked `carrier_body.sh`; fixed, re-run rc 0). The Python scripts were run directly where cheap: `test_translation_anchor_citations.py` PASS; `progressive/validate_structure.py` FAILs in `test_no_placeholders` on `progressive/evidence/STRUCTURE.json:26` and does so on an unchanged `git archive` of HEAD too (not caused by this change).
- `scripts/context/thin_tree_matrix.sh` on the committed revision `7a08343af` (`thin_tree_matrix_result.tsv`): a `git clone --no-local` with origin removed, twice; the second clone had all four carriers generated as the `cards` form (CLAUDE.md 746,803 B full, 163,129 B thin). The 32 INVALID or UNVERIFIED rows of `docs/qa/ctx_wp5b_f7/thin_carrier_red_runs_round2.tsv` (list: `docs/qa/ctx_wp5b_f7/invalid_unverified_rows.txt`) were run in both clones, one at a time, fake HOME, per-run cap 600 s.

## Results

Of the 32 rows (20 + 9 + 1 + 2; the matrix prints the last verdict line twice, one script):

| Verdict | Count | Scripts |
| --- | --- | --- |
| SAME-PASS (rc 0 full and thin; the row is now resolved) | 20 | link_check, consumer_migrate_red, setup_prompt_latest_present, superspec_exclusion_topology, consumer_setup_bytes, chaos_stress, round2, round5, pdftotext dependency, install_agent_extensions, link_authority, install determinism, e2e, security, canonical_root_layout, setup_prompt round3, round4, round5_stops, round7, no_head_red_builder |
| BOTH-FAIL-SAME-RC (same rc in both states, so NOT a thin-carrier effect; the INVALID cause is the environment or the test itself) | 9 | test_io_trace_red (77), cm_decisions_override_valid_mutation_test (1), superspec_exclusion_test (77), decisions round10, round11, round4, install test_agent, pi-constitution test_cli, setup_prompt_behaviour |
| FULL-ONLY-FAIL | 1 | decisions round3 (full: pass 185 fail 2; thin: pass 187 fail 0; the cause is not investigated: UNCONFIRMED, possibly time or order dependent) |
| CAPPED (cap 600 s) | 2 | docs/test_no_dead_methodology_link.sh (full rc 0 in 294 s, thin hit the cap: UNVERIFIED, possibly a real thin slowdown), install/test_setup_script.sh (both states hit the cap) |

THIN-ONLY-FAIL: 0. The 9 BOTH-FAIL rows were not diagnosed; their last output lines are in the TSV.

## Honest gaps

- 20 of the 47 adapt rows remain `adapt` (pi-constitution.ts, status-summary-archive test, two fastcycle tests, cm_canonical_root_clarity, thin_carrier_delivery mutation test, prove_thin_carrier_matrix, sync_governance_twins, setup.sh, test_session_usage, decisions repo_guard, test_no_dead_methodology_link, six tests/layout scripts, tests/sync). `cm_carrier_script_classes.sh --list-adapt` prints them. Several pass on a thinned tree as they are (the matrix above covers some of them), but the gate still names them for review.
- The real carriers are not flipped (WP9). No router (WP3) and no hooks (WP4, WP10) exist, so `context_mode.sh progressive` and `dual` are refused with exit 3.
- No preview of the thin outputs is committed (determinism is proven by test only).
- Whether Claude Code follows `@` imports inside `.claude/rules` is UNCONFIRMED.
- `status_summary_archive.py` writes a relative pointer in the Status cell that would be off by `../../` when the full text lives in `carriers/full/` (WP9 item).
- Not run: the full suite, the full gate sweep, an independent review.

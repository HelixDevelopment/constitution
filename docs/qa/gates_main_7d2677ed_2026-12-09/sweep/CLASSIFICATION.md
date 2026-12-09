# Full gate sweep on main 7d2677ed: what failed and why

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active |

## How the population was measured

- Instrument: every `scripts/gates/cm_*.sh` that is not a `_mutation_test.sh`, `_selftest.sh` or other `_test.sh`
  helper, run one at a time, niced, inside `bwrap --unshare-net`, on a clean worktree of main `7d2677ed`
  (`<base-worktree>`), each with a 300 s timeout.
- Population: 357 gate scripts ran (`results.tsv`, one row each: gate, exit code, seconds).
- Control needle: the count of rows in `results.tsv` equals the count of names in the enumerated population
  (357 = 357), and a known-failing gate (`cm_gate_mutation_class.sh`, named in the task) appears with exit 1.
- Exit-code census: 256 PASS (0), 49 FAIL (1), 12 BLIND (2), 11 SKIP (3), 5 REFUSE (4), 24 timeout (124).

The sweep is limited by host load (25 to 80 during the run) and by topology. A timeout is "not measured", never a
pass. This worktree has no initialised submodules and no consumer layout, so gates that need those report
FAIL or BLIND here. That says nothing about the main checkout (UNCONFIRMED there).

## Fixed in this branch (root cause, then fix)

| Gate | Root cause | Fix |
| --- | --- | --- |
| `cm_gate_mutation_class` | Five gates landed without a row in the mutation-class table, so `unknown` rose to 50 against a ceiling of 45. | Each pair was read and run, then declared `condition`; the ceiling is unchanged (`a2dcc7f5`). |
| `cm_item_obsolete_details` | CON-669 was closed Obsolete with no `**Obsolete-Details:**` row: `close --status obsolete` and `obsolete-details` are two separate steps. | The details row was added from the item's own disposition and the docs regenerated (`a2dcc7f5`); an atomic engine close is owed. |
| `cm_item_reopened_details` | `reopen --when` stored any non-empty value, so CON-651 carried a timestamp where the reader gate requires `YYYY-MM-DD`. | The engine now refuses anything but a calendar date (test-first); the CON-651 record was corrected, original kept in history (`a2dcc7f5`). |
| `cm_canonical_mirror_body_lockstep`, `cm_covenant_114_230_propagation` | The §11.4.230 mirror body drifted from canon. | Mirror brought back into lockstep (`a2dcc7f5`). |
| `cm_cli_agent_plugins_wired` | `skills/tiered-code-retrieval/register.sh` missing. | File added (`a2dcc7f5`). |
| `cm_doc_color_grouping_discipline` | c67a0d89 normalised table separator rows to the spaced form in the generated files but not in the generator, which still printed the unspaced form. | Generator fixed, docs regenerated (`a2dcc7f5`). |
| `cm_codegraph_mcp_health` | A `${VAR}` in the MCP config was not expanded. | Expansion added, with a test (`a2dcc7f5`). |
| `cm_code_retrieval_policy` | The probe printed `TOOLS:` even when the server never answered `tools/list`, so a silent server read as an empty tool list. | The probe prints `NORESP`, which takes the existing BLIND path (`a2dcc7f5`). |
| `cm_gate_env_reads_allowlisted` | 19 environment reads in 4 gates were not in the allow-list. Its paired test mutant M9 used a `sed` anchor that a later reformat removed, so M9 no longer changed anything. | Rows added with their kind; the M9 anchor was rewritten. |
| `cm_repro_first_anchor_wired`, `cm_state_fields_anchor_wired` | They accepted only a deferral row. After the gates they wait for were built and the rows were retired (§11.4.227(A)), they failed. The fix that retired the rows broke its own checker (§11.4.120). | They now accept either one deferral row or a retirement record that names an implemented gate that has its paired test. |
| `cm_installer_script_modes` | Two test scripts were committed without the executable bit. | Mode set to 100755. |
| `cm_setup_prompt_latest_present` | The follow-up loop read every `*.md`, including the `README.md` index, which has no front matter. | It now reads the installer's own `[0-9]*_*.md` set. A fixture for the README index was added to the paired test. |
| `cm_helix_deps_ref_matches_gitlink` | `helix-deps.yaml` refs for claude_toolkit and design-toolkit lagged their gitlinks. | Refs updated. The gate is BLIND here because submodules are not initialised (topology). |
| `cm_reopens_doc_exists_when_count_gt_zero` | CON-651 was reopened, but it had no `Reopens.md`. | `docs/issues/CON-651/Reopens.md` (+ html/pdf) written from the DB history. |
| `cm_resolve_by_name_not_index`, `cm_shell_exec_redirection_scoped` | Each gate scanned every tracked file, including its own file and its own paired test. Those two files quote the forbidden form as a control needle and as fixtures. They mention the defect; they do not contain it (§11.4.201(7)(a)). Both were added in one commit (`c635501b`). UNCONFIRMED: they may have passed while untracked, because the scan uses `git ls-files`. | Exactly those two paths are skipped. The C0 needle still proves the detector works. New paired cases: G7 (a pattern that appears only in the carrier files gives a PASS) and G8 (the same text at a sibling path gives a FAIL). |
| `cm_killpg_pgid_guard` | `scripts/bench/retrieval_bench.py` called `os.killpg(os.getpgid(p.pid), 9)` with no check that the pgid is greater than 1 (§11.4.263). | The pgid is bound to a name first. Signalling happens only if it is an int > 1 and is not our own group. A new behaviour test checks that the timeout bound still holds and that a mocked pgid of 0, 1, or our own group is never signalled. |
| `cm_gate_reconciled_not_fake_passed` | Seven deferral rows still named gates that now exist with paired tests (NEW_STALE_DEFERRAL). | Rows retired in a `RETIRED 2026-12-09` block. Each gate and its paired test was run first (`../retire/`). |
| `cm_gate_ledger_ratchet` (timeout in the sweep; FAIL on the base when run alone) | The name extractor kept a stem of a name wrapped in an indented line, dropped three real gate names by heuristic, and 4656a920 stopped emitting 9 stems without citing them. | Join fix, `~` candidates kept only with a canonical gate file or a deferral row, 9 removal citations; digit-ending drop rule removed (it hid a new gate, mutation T2); test `tests/gates/test_gate_ledger_wrapped_name.sh` (8 cases). |

## Not fixed: classified and owed

| Gate | Class | Why not fixed here |
| --- | --- | --- |
| `cm_status_summary_revision_header` | generator conflict | Commit `318e1ec5` backfilled a Revision header that the generator does not write. Regenerating the file would lower Revision from 2 to 1, and `doc_revision_bump.sh` refuses a file that has two header forms. This needs a generator change. |
| `cm_sync_upstreams_ff_only` | needs review | New calls in `sync_upstreams` need their own allow-list/oracle review. |
| `cm_python_lint_ratchet` (511 > 434), `cm_script_docs_ratchet` (189 > 19), `cm_unchecked_throwing_call_ratchet` (2011 > 1395), `cm_zero_findings_monotone_ratchet` (551 > 549) | ratchet grew | Backlog that other work streams added. Each needs its own items. |
| `cm_dangerous_combination_fail_closed` | judgment | `decisions_engine.py:291` uses `except BaseException: pass` as a last resort when stderr itself is gone; it then returns 1. Narrowing that handler changes failure behaviour and needs review. |
| `cm_payg_default_cheap_tier`, `cm_jev_detection`, `cm_agent_extension_surface_complete` | host state | They read host provider config or installed files, not the tree. |
| `cm_oracle_strategy_named_and_independent`, `cm_canonical_root_clarity`, `cm_chain_entry_union_rule`, `cm_chain_integrity_detects_alteration`, `cm_continuum_resume_engine_present`, `cm_dependency_pointer_preflight_fail_closed`, `cm_control_needle_required` | topology | Uninitialised submodules or no consumer layout in a vehicle worktree. |
| `cm_docs_composite_sync`, `cm_fixed_column_alignment`, `cm_universal_markdown_export_sync` | mtime | A fresh checkout gives every file the same mtime, so the "html older than md" check is undecided here. |
| `cm_lumen_scoped_fresh` | topology | The generator emits entries only for directories that exist on disk. A worktree has no `.git/` directory, `.remember/`, caches and so on. UNCONFIRMED whether it passes in the main checkout. |
| `cm_readme_doc_entrypoint_complete`, `cm_doc_reachability` | backlog | 63 orphans against a baseline of 18 (45 new). |
| `cm_opendesign_ui_system`, `cm_mechanism_observed_refusing`, `cm_dependency_register_verdicts`, `cm_extracted_tool_documented_and_tested`, `cm_full_suite_manifest_complete`, `cm_doc_revision_header_present`, `cm_installer_no_push_no_force`, `cm_status_custody_sweep`, `cm_bridge_layer_presence` | backlog | Each needs its own investigation item. `cm_installer_no_push_no_force` flags a new `find` call that is not allow-listed. |
| 24 timeouts (exit 124) | not measured | Under host load, 300 s was not enough. These gates were not judged. |
| `cm_unreferenced_gate_bound_or_retired` | backlog | REFUSE: 67 of 713 gate files are bound to no seam, rule, deferral or retirement (measured on the fixed tree; exit 2 in the base sweep, count there not re-measured). Each needs binding or a cited retirement. |
| exit 2/3/4 rows | BLIND/SKIP/REFUSE | Listed in `results.tsv`. SKIP and REFUSE are the gates' honest outcomes without consumer data. |

Latent class: the other `*_anchor_wired` gates (`pr_delivery`, `release_gate`, `github_issues_source`,
`geo_substitute`, `scope_and_image_noworse`) still accept only a deferral row. They will fail the same way the
day their deferral is retired.

The re-run of every gate that returned 1, 2 or 4 (`after/`) is not in the tree after the host reset; it is owed.

# CON-653 round 3 evidence (fixes of review r2: R2-A..R2-G)

All runs on tip + round-3 working tree, host overloaded (load 30-60), `nice -n 10`, hermetic (§11.4.289: local sentinel repositories, no network).

| File | What |
| --- | --- |
| `test_git_env_wrappers_run1.log`, `_run2.log` | wrapper test: 14 checks (7 positive checks + 7 paired mutants incl. reviewer W3..W7), pass=14 fail=0, twice |
| `test_issue_sync_hook_git_env_run1.log`, `_run2.log` | hook test: bare git dir + work tree without `.git`; pass=4 fail=0, twice |
| `hook_red_r1_hooks.log` | the same test against the round-1 (defective) hooks: pass=1 fail=3, so case 1 now discriminates (R2-B) |
| `test_git_env_scrub_migrate_run1.log`, `_run2.log` | migrator test: 30 checks incl. reviewer M3/M4/M7/M8 mutants, pass=30 fail=0, twice |
| `run_test_git_env_class_fast.log` | class suite `--fast`, complete: passed=170 failed=1 skipped=2. The FAIL is C1 (census exit 1: known residue `plugins/pi-constitution/pi-constitution.ts`, unclassified `tests/testing/test_pi_frontmatter_writer.mutants`); SKIPs: B1 cm_anchor_record_complete.sh (continuum submodule not checked out), B1 cm_agent_type_label.sh (`--fast`). The non-`--fast` leg was not run (load). New cases C2r3d, C2r3d2, C2r3d3 (R3-D) pass. |

The class suite was run once with `--fast` after the final source change plus once earlier in the round (identical counts apart from the pre-fix R4-2 regression described in the findings doc).

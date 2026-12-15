# Gates failing on `main` 7d2677ed — root causes, fixes and evidence (2026-12-09)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Last modified | 2026-12-15T17:00:00Z |

Scope: the four gates named by the conductor (`cm_gate_mutation_class`, `cm_item_obsolete_details`,
`cm_item_reopened_details`, `cm_reporting_directives`) plus a full sweep of every
`scripts/gates/cm_*.sh` that is not a `*_mutation_test.sh` (population 357, enumerated from the tree,
the row count of `sweep/results.tsv`). Every gate ran niced, sequentially, inside `bwrap --unshare-net`, with no
network. Paths are replaced by `<worktree>`, `<base-worktree>`, `<scratch>`, `<live-checkout>` and
`<home>`.

Directories: `red/` = output on the broken artifact (main 7d2677ed, either the base worktree or the
pre-fix code); `green/` = output after the fix in this vehicle; `mutation_runs/` = the paired mutation
tests behind the five new coverage rows; `sweep/` = the full sweep table and per-gate classification
([sweep/CLASSIFICATION.md](sweep/CLASSIFICATION.md)).

Revision 4 (2026-12-15) answers the independent review of this vehicle (round 2, verdict NO-GO, findings F1 to
F12). Its evidence lives outside the tree, in `<review-evidence>` (`/mnt/DATA7TB/claude-tmp/reviews/gates_main_r2/`
on the host that ran it), with a `SHA256SUMS` file; each section below names the files. The section
"Review round 2 (2026-12-15)" at the end lists every finding and what was done.

## Named gates

### cm_gate_mutation_class — FIXED

* RED (`red/cm_gate_mutation_class.txt`): `RATCHET_EXCEEDED metric=unknown actual=50 ceiling=45`.
* Root cause: five gates landed on `main` without a row in
  `scripts/gates/gate_mutation_class_coverage.tsv`, so each counted as `unknown`
  (`cm_covenant_114_305_propagation`, `cm_review_finding_class_recorded`,
  `cm_idempotency_db_level_unique_guard`, `cm_multitrack_fallback_monitor`,
  `cm_multitrack_bootstrap_idempotent`). The ratchet is right to refuse: `unknown` may only fall.
* Fix: each of the five pairs was READ and EXECUTED (logs in `mutation_runs/`, all rc 0) and declared
  `condition` with the evidence cited in the row. The ceiling was not touched.
  `cm_jev_token_reduction` was deliberately not declared: its mutants edit the evidence records, so it
  reads as `artefact`, and `artefact` is already at its ceiling of 4 (operator decision needed).
* GREEN: `green/cm_gate_mutation_class.txt` (unknown 45 = ceiling 45, HINT-CROSSCHECK disagrees=0),
  `green/cm_gate_mutation_class_mutation_test.txt` rc 0.

### cm_item_obsolete_details — FIXED (data) — engine defect OWED

* RED: `red/cm_item_obsolete_details.txt` — CON-669 is Obsolete with no `**Obsolete-Details:**`.
* Root cause: `workable-items close --status obsolete` deliberately leaves the §11.4.90 detail row to a
  separate `obsolete-details` step (crud.go, obsolete.go header). That two-step is not atomic, so an
  item can close bare. CON-669 closed that way.
* Fix (data): `obsolete-details CON-669 --since 2026-12-07 --reason not-reproducible --superseding
  CON-642 --evidence docs/qa/con669_retest_producibility_2026_12_07/MEASUREMENTS.md`.
  INTERPRETATION: the reason and superseding item are taken from the item's own disposition (premise
  refuted, residual re-attributed to CON-642).
* OWED: make `close --status obsolete` refuse without the details (one transaction). Not done here.
* GREEN: `green/cm_item_obsolete_details.txt`, `green/cm_item_obsolete_details_mutation_test.txt`.

### cm_item_reopened_details — FIXED (engine + data)

* RED: `red/cm_item_reopened_details.txt` — CON-651 `On: 2026-12-08T05:25:16Z`, the gate needs
  `YYYY-MM-DD` (§11.4.34).
* Root cause: `reopenCmd` checked only that `--when` was non-empty and stored it verbatim, so the
  engine wrote a tracker its own reader gate rejects.
* Fix: `mutate.go` refuses (exit usage, nothing written) any `--when` that is not exactly a calendar
  date; test-first `reopen_when_date_test.go` (RED `red/workable_items_reopen_when_date.txt`: 5 of 6
  refusal cases exited 0; GREEN `green/workable_items_reopen_when_date.txt`, all 7 cases). Data: the
  CON-651 body line `On:` set to `2026-12-08`.
* Correction (review r2 F3): revision 3 also set history row 1310 `on_date` to `2026-12-08` by editing the
  row in place (row 1360 records that). History rows are append-only, so on 2026-12-15 row 1310 was restored
  to its original value `2026-12-08T05:25:16Z` (read from commit 7d2677ed) and row 1361 (CON-651, `Updated`)
  records the restore. Check against 7d2677ed: no base row is edited or removed; rows 1359 to 1361 are
  appended. Backup before the change and the check output: `<review-evidence>/workable_items.db.pre_f3.bak`,
  `<review-evidence>/f3_db_restore.txt`. [Reopens.md](../../issues/CON-651/Reopens.md) and its HTML/PDF
  siblings now say the same.
* Engine binaries: see "F2" in the review-round-2 section (rebuilt from this source).
* GREEN: `green/cm_item_reopened_details.txt`, `green/cm_item_reopened_details_mutation_test.txt`.

### cm_reporting_directives — NOT REPRODUCED

PASS in every condition tried (bwrap and not; cwd = scratch, home, live checkout, base worktree; stdin
closed or piped; `LC_ALL=C` and `C.UTF-8`; the live checkout's own copy; its mutation test rc 0). The
only failure seen used a synthetic `PYTHONIOENCODING=ascii`, where the single-colon expansion returns
`noop`. UNCONFIRMED that this is the failure seen on main; no change was made.
Evidence: `red/cm_reporting_directives.txt` (a PASS on the base), `green/cm_reporting_directives.txt`.

## Further gates fixed from the sweep

### cm_canonical_mirror_body_lockstep — FIXED

* RED: `red/cm_canonical_mirror_body_lockstep.txt` — §11.4.230 body in `CLAUDE.md` diverges.
* Root cause: commit 7b1b6669 raised the §11.4.58 concurrent-agent cap 6 → 30 (operator mandate
  2026-12-08) in `Constitution.md` and `AGENTS.md` only. `CLAUDE.md`, `GEMINI.md` and `QWEN.md` (the
  §11.4.157 lockstep set) kept `≤6`.
* Fix: the same one-token change in the three mirrors. GREEN: `green/cm_canonical_mirror_body_lockstep*.txt`.

### cm_cli_agent_plugins_wired — FIXED

* RED: `red/cm_cli_agent_plugins_wired.txt` — `tiered-code-retrieval — register.sh MISSING`;
  `plugins/helix/README.md` and `actions/generated/README.md` differ from a fresh generation.
* Root causes: (1) d14503fe (CON-648) added `skills/tiered-code-retrieval/SKILL.md` without the per-skill
  `register.sh` shim every other skill has; (2) c67a0d89 normalised table separators to `| --- |` in
  the GENERATED READMEs but not in the generator, which still printed `|---|---|---|`.
* Fix: the shim (same template as `skills/constitution/register.sh`); the generator now prints
  `| --- | --- | --- |`, and a fresh generation is byte-identical to the committed files.
* GREEN: `green/cm_cli_agent_plugins_wired*.txt`.

### cm_codegraph_mcp_health — FIXED (gate defect)

* RED: `red/cm_codegraph_mcp_health.txt` — H3 `wrapper path ... does not exist:
  <base-worktree>/${CLAUDE_PROJECT_DIR:-.}/scripts/...`, H8 rc 127.
* Root cause: since 91f5d341 the project `.mcp.json` declares the wrapper as
  `${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh`. The MCP client expands that; the
  health tool did not, so it checked and launched a literal path that cannot exist, on every checkout.
* Fix: `effective_cmd(srv, project)` expands `${VAR}` and `${VAR:-default}` like the client, with
  `CLAUDE_PROJECT_DIR` = the project under test; an unset reference with no default is refused (H1
  FAIL), never expanded to an empty string. Test-first `scripts/codegraph/tests/test_mcp_health_expand.py`
  (RED `red/codegraph_mcp_health_expand_unit.txt`, GREEN `green/codegraph_mcp_health_expand_unit.txt`);
  mutant "return text unexpanded" killed 7 of 8 cases, the golden-FALSE case stays PASS.
* A fresh worktree has no index, so the gate still cannot PASS there (topology). The read-only probe
  against the live checkout's index is in `red/` and `green/` as `codegraph_mcp_health_live_index.txt`.

### cm_code_retrieval_policy — misclassification FIXED; still not PASS without an index

* RED: `red/cm_code_retrieval_policy.txt` — `C6 FAIL(codegraph_status absent from )`.
* Root cause: the probe printed `TOOLS:` even when the server never answered `tools/list` (the wrapper
  exits 3 with no index), so the gate's BLIND branch was dead and a silent server read as an empty
  tool list (§11.4.201(6)).
* Fix: the probe prints `NORESP` when no id-2 response arrives, which takes the existing BLIND path.
  The exit code in an index-less worktree stays non-zero, by the gate's own design.

## Second pass: the rest of the sweep

Each entry: RED file, root cause, fix, GREEN file. Directory `retire/` holds the runs that justified the
deferral retirements.

### cm_gate_env_reads_allowlisted — FIXED (allow-list rows + stale mutant anchor)

* RED: `red/cm_gate_env_reads_allowlisted.txt`. GREEN: `green/cm_gate_env_reads_allowlisted.txt`; negative
  control (one new row removed, gate FAILs again): `green/cm_gate_env_reads_allowlisted_row_removed_negctrl.txt`.
* Root cause: 19 reads in four gates were never classified. In the same paired test, the `sed` anchor of
  mutant M9 named a line that a later reformat removed, so M9 changed nothing (a decoration mutant).
* Fix: 19 rows, each with its closed-set kind and reason; M9 re-anchored on the line that now carries the
  logic.

### cm_repro_first_anchor_wired, cm_state_fields_anchor_wired — FIXED (fix broke its own gate, §11.4.120)

* RED: `red/cm_repro_first_anchor_wired.txt`, `red/cm_state_fields_anchor_wired.txt`.
* Root cause: both gates accepted only a deferral row. Retiring that row once the gate existed (§11.4.227(A))
  turned them red.
* Fix: an OWED id is accounted for by exactly one deferral row naming a gate the anchor block names, or by a
  `RETIRED` record `(was OWED-…)` pointing at an implemented gate with its paired test. GREEN:
  `green/cm_*_anchor_wired*.txt`.
* Correction (review r2 F10, and a defect found while answering F6): revision 3 said both mutation tests kill
  mutants on both branches. That was not measured. On the golden tree OWED-GATE-174 is retired, so the
  repro-first test reached the retired branch only; and in both tests the fixture did not carry the retired
  gates' scripts, so the GREEN control itself failed (`<review-evidence>/red_repro_first_mutation_golden_tripped.txt`,
  `red_state_fields_mutation_golden_tripped_partial.txt`). Both are fixed in revision 4; see F6 and F10 below.

### cm_installer_script_modes — FIXED. Two test scripts were committed 100644; set to 100755.

### cm_setup_prompt_latest_present — FIXED

* Root cause: the follow-up loop read `README.md`, the index of the follow-up directory, as a follow-up.
  The installer itself reads `[0-9]*_*.md` only.
* Fix: same glob as the installer, plus a README-index fixture in the paired test
  (`red/cm_setup_prompt_index_readme_fixture_old_vs_new.txt`).

### cm_helix_deps_ref_matches_gitlink — DRIFT FIXED; BLIND here (no initialised submodules)

### cm_reopens_doc_exists_when_count_gt_zero — FIXED

CON-651 had a reopen in the DB and no `Reopens.md`; written from the DB history:
[docs/issues/CON-651/Reopens.md](../../issues/CON-651/Reopens.md).

### cm_resolve_by_name_not_index, cm_shell_exec_redirection_scoped — FIXED (carrier self-match)

* RED: `red/cm_*_mutation_old_gate.txt` (new G7 fails, L1 live fails on the gate as on main).
* Root cause: each gate scanned its own file and its own paired test, which quote the forbidden form as the
  control needle and fixtures (§11.4.201(7)(a)).
* Fix: exactly those two files are skipped; C0 still certifies the detector; G7 (carrier only, PASS) and G8
  (sibling copy, FAIL) pin the exclusion. Revision 4 (review r2 F7) matches the two files by the path tail
  `scripts/gates/<file>`, so they are also skipped when the constitution is vendored under a consumer root;
  G9 (vendored carrier, PASS) and G10 (same file name outside `scripts/gates/`, FAIL) pin that. GREEN: `green/cm_resolve_by_name_not_index*.txt`,
  `green/cm_shell_exec_redirection_scoped*.txt`.

### cm_killpg_pgid_guard — FIXED in revision 4 (was wrongly listed FIXED in revisions 1 to 3)

* Correction (review r2 F1): revisions 1 to 3 listed this gate FIXED while its own GREEN log
  (`green/cm_killpg_pgid_guard.txt` then; since review r3 N9 it is
  `red/cm_killpg_pgid_guard_rev1_not_green_exit1.txt`, bytes unchanged, sha256 `d8c90803…8015`: its first line
  still reads "GREEN" but its body is the failing run) ended `exit=1` with 26 unguarded call sites. That log was taken with
  `--quiet`, and the base sweep had stopped the gate at its 300 s limit (exit 124), so the full site list was never
  read. The `retrieval_bench.py` fix below was real but was only one of the causes.
* Full run without `--quiet` and without a time limit, before the revision-4 fixes: exit 1, 26 unguarded, 57
  guarded, 18 allowed, 531 s (`killpg_run1_before_fix.txt`). 3 of the 26 were in this vehicle's own new test; 23
  were already on `main` (`7d2677ed` and `a420d8c7`).
* Root causes and fixes, by class:
  * An unguarded call (revision 1, kept): `scripts/bench/retrieval_bench.py` `run()` called
    `os.killpg(os.getpgid(p.pid), 9)` with no `pgid > 1` check. The pgid is now read right after `Popen`, bound to
    a name, and signalled only when it is an int > 1 and not our own group. Test
    `tests/bench/test_retrieval_bench_run_pgid_guard.py`. RED: `red/cm_killpg_pgid_guard.txt`,
    `red/retrieval_bench_run_pgid_guard.txt`; GREEN: `green/retrieval_bench_run_pgid_guard.txt` and, for F11,
    `green_f11_retrieval_bench_pgid_run{1,2,3}.txt` in `<review-evidence>`.
  * Allow markers lost by a formatter. `tests/sync/test_unit.py` had its `killpg-gate:allow` markers on the wrong
    lines (a reformat split the lines they sat on), and lint commit `4c05e489` merged the two adjacent literals of
    mutant `M32` in `tests/sync/test_mutations.py` back into one call string. Markers moved back to the lines that
    carry the finding.
  * Unmarked fixture text in test paths: `tests/testing/run_live_harness_mutants.py`,
    `tests/opencode_live/unit_mutants.py` and this vehicle's `tests/bench/test_retrieval_bench_run_pgid_guard.py`
    (mock and mutation-anchor strings). Audited markers added, each with its reason.
  * A gate defect: a string tuple joined into one record was printed as ALLOWED and still reported unguarded.
    The gate now drops a joined record only when every line it spans carries its own marker; a record that runs
    on to an unmarked line is still reported. Test-first: `GF-J1`, `GF-J3` (pass) and `F-J2` (fail) in the mutation
    test; RED on the gate as on HEAD (all three exit 1), GREEN after (0, 0, 1); a mutant that honours a marker on the
    first line only is killed by `F-J2` (`f1_red_green_joined_marker_v2.txt`).
  * A real call without a direction-correct guard: `tests/install/test_round8.sh:179` now checks
    `[ "$pid" -gt 1 ]` before `kill -s "$sig" -- "-$pid"`.
  * A bare shell word read as a reference: the mutant label `m8-killpg-limit-removed` in
    `docs/qa/docs_lane_2026_12_06/mutate.sh` is now quoted (same value; the recorded `run.txt` stays true).
  * A frozen byte copy of the gate stored as `.sh`: `docs/qa/con034_con036_con047_con066_2026_12_06/fixtures/
    con047_repro_killpg_guard_appended.sh` (13 sites; the same reason `scripts/gates` is pruned). Renamed to
    `.sh.txt`, bytes unchanged (sha256 `6167b003…f73a` before and after); a dated note is appended to `CON-047.md`.
* Also found and fixed while proving the gate: `cm_killpg_pgid_guard_scope_selftest.sh` failed 5 checks (R7 race
  swaps, the R7 control needle, mutants `rm1parse` and `rm5hash`) with the gate as on HEAD and with the fixed gate
  alike (`killpg_scope_selftest_head_gate.txt`, `killpg_scope_selftest_after_fix.txt`). Root cause: commit
  `c635501b` rewrote `rm -rf -- "${1:?}/flag"` into `"${1:?}:?}:?}/flag"`, which removes nothing, so a git shim
  reused from an earlier case never swapped the file. The same mangled form was in
  `scripts/codegraph/tests/test_mcpro1_shape.sh`; both are fixed and no `:?}:?}` is left in the tree.
* After the fixes: PASS, 58 call sites all guarded, 26 allowed by the audited marker, exit 0, 273 s (`killpg_run3_final.txt`; copy `green/cm_killpg_pgid_guard_rev4.txt`); scope selftest SCOPE TEST PASS, exit 0, 412 s
  (`killpg_scope_selftest_after_flag_fix.txt`); mutation test META PASS, exit 0, 703 s (GF-J1, GF-J3, F-J2 all OK) (`killpg_mutation_test_final.txt`; copies `green/cm_killpg_pgid_guard_mutation_test_rev4.txt` and
  `green/cm_killpg_pgid_guard_scope_selftest_rev4.txt`).
* The gate takes longer than the 300 s the base sweep allowed it (273 s to 531 s here, load 10 to 77), so a sweep
  with that limit reports it as a timeout, not a verdict. OWED: decide the sweep limit or speed up the gate.

### cm_gate_reconciled_not_fake_passed — FIXED (7 stale deferral rows retired)

Each of the 7 gates and its paired test was run first (`retire/summary.tsv`); see the `RETIRED 2026-12-09`
block in `scripts/gates/gate_ledger_deferrals.tsv`. GREEN: `green/cm_gate_reconciled_not_fake_passed.txt`.

### cm_gate_reconciled_not_fake_passed — retirement block written (resume after host reset)

The `RETIRED 2026-12-09` block named above was not in the tree when work resumed after the host reset
(`grep "RETIRED 2026-12-09"` returned nothing; the gate still FAILed with `stale=7`). It is now written:
7 rows removed by exact field-1 equality, each listed with its former OWED id. RED (resume state):
`red/cm_gate_reconciled_not_fake_passed.txt` (fail=7); GREEN: `green/cm_gate_reconciled_not_fake_passed.txt`
(fail=0), paired test `green/cm_gate_reconciled_not_fake_passed_mutation_test.txt` rc 0.

### cm_gate_ledger_ratchet — FIXED (extractor dropped real names and kept a wrapped stem)

* RED on the base worktree (main 7d2677ed): `red/cm_gate_ledger_ratchet.txt` — `LEDGER: unimplemented=2
  baseline=0 fails=12` (two phantom UNIMPLEMENTED stems plus 11 prev-names "vanished" with no citation). The
  base sweep had this gate as a timeout (exit 124), so it was not measured there.
* Root causes, all in `scripts/gates/gate_ledger.sh` `extract_names`, introduced by 4656a920 / cbdb1669:
  1. The line-wrap join appended the continuation line WITH its indentation, so a name wrapped inside an
     indented list item (`CM-AF-RELIABILITY-CHECK-` / `  WIRED`, Constitution.md:4554) became a stem, and the
     trailing dash was stripped only after the prefix filter ran. Two phantom UNIMPLEMENTED rows.
  2. The two drop heuristics (a name ending in digits is an anchor reference; a dash-prefix of another name is
     an abbreviation) also dropped REAL gates: `CM-CLOSURE` (implemented, `scripts/gates/cm_closure.sh`, a prefix
     of `CM-CLOSURE-VOCAB-TYPE-AWARE`), `CM-EVIDENCE-LAYER-MATCH-108` (registered deferral OWED-GATE-023) and
     `CM-UI-CATALOGUE-COVERAGE-100` (registered deferral OWED-GATE-132). Two of them then read as "vanished".
  3. 4656a920 changed what the extractor emits without citing, in `gate_ledger_removals.tsv`, the 9 slash-group
     and range stems (`CM-COVENANT-114-163` and so on) it stopped emitting (§11.4.120: the fix broke its own gate).
* Fix: the join drops the continuation's leading whitespace; trailing punctuation is stripped before the prefix
  test; a token either heuristic would drop is emitted as a `~` candidate and kept only when a tracked gate file
  with the canonical name `cm_<name>.sh` exists or a deferral row registers it — a token mention in a carrier
  script is not enough (gate_ledger.sh itself quotes the stems). The 9 stems are cited as `parse-artefact-stem`
  removals with their git-log citation. No baseline was raised and no deferral was added.
* Test-first: `tests/gates/test_gate_ledger_wrapped_name.sh` (7 cases, now 8). RED on the pre-fix engine:
  `red/gate_ledger_wrapped_name_test.txt` (W1, W2, W4 fail), then `red/gate_ledger_dropped_real_names_test.txt`
  (P1, P2 fail after the join fix; P3, the carrier golden-FALSE, failed against the first weak candidate rule and
  forced the canonical-file-name rule). GREEN: `green/gate_ledger_wrapped_name_test.txt` 7/7;
  `green/cm_gate_ledger_ratchet.txt` (`unimplemented=0 baseline=0 fails=0`); `gate_ledger.sh selfcheck` PASS.
  The pre-fix engine IS the paired mutant of each case (revert the hunk, the named case fails).
* Paired mutation test exposed a further hole (`scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh` T2):
  its probe gate name ends in a process id, and the unconditional "a name ending in digits is an anchor
  reference" rule dropped it, so a brand-new gate with no implementation and no deferral was silently ignored.
  Whether T2 also fails on the base is UNCONFIRMED (not run there). Fix: the digit rule is removed; bare
  anchor stems are still dropped because each is a dash-prefix of its `-PROPAGATION` name (measured on the real
  corpus: the only digit-ending non-prefix tokens are `CM-EVIDENCE-LAYER-MATCH-108` and
  `CM-UI-CATALOGUE-COVERAGE-100`, both registered deferrals). Test-first: case P4 added; RED
  `red/gate_ledger_digit_name_dropped_test.txt` (P4 fails), GREEN 8/8 in `green/gate_ledger_wrapped_name_test.txt`;
  ratchet re-run PASS; mutation-test result in `green/cm_gate_ledger_ratchet_mutation_test.txt`.
* Revision 4 (review r2 F4, F5). The reviewer's mutants RM1 (candidate kept without `is_tracked`), RM2
  (substring deferral match) and RM4 (no trailing-punctuation strip before the prefix test) survived the
  8-case test; they are adopted as cases R1, R2 and R3. F5: a candidate with no strong evidence was dropped
  silently, so a NEW gate whose name is a dash-prefix of an existing one disappeared from the ledger (case R4,
  `CM-ZQ-9` next to `CM-ZQ-9-LONG`). The rule is now: a dash-prefix candidate is dropped only when it ends in
  digits and its `<name>-PROPAGATION` is also named (an anchor reference); every other candidate is kept, as
  IMPLEMENTED or DEFERRED on strong evidence, otherwise UNIMPLEMENTED. Measured on the real corpus: 6
  candidates (`CM-CLOSURE`, implemented, and `CM-COVENANT-114-{216,239,254,257,262}`, each next to its
  `-PROPAGATION` name). Case P3 now expects `CM-AF-UI-DRIVEN` UNIMPLEMENTED (it was ABSENT) because of this
  rule; R1 to R3 also expect UNIMPLEMENTED where the reviewer expected ABSENT, and each still kills its mutant.
  Every case also requires exactly one ledger row per name. RED on the merge-commit engine:
  `<review-evidence>/red_gate_ledger_test_final.txt` (P3, R1, R2, R3, R4 fail, 5 of 12); GREEN 12/12
  `green_gate_ledger_test.txt`; mutants RM1 to RM7 each killed (`reviewer_mutants_vs_new_engine.txt`);
  `gate_ledger.sh selfcheck` PASS (`gate_ledger_selfcheck.txt`).

### Class check: other `*_anchor_wired` gates

Only `cm_repro_first_anchor_wired` and `cm_state_fields_anchor_wired` failed for the retired-row cause. The
other six (`pr_delivery`, `release_gate`, `github_issues_source`, `geo_substitute`, `scope_and_image_noworse`,
`provisional_done`) PASS on main (sweep rows exit 0) because every OWED id they require (175, 176, 180–185, 193)
still has exactly one deferral row (counted 2026-12-09). They will fail the same way the day those rows are
retired. Revision 4 moved `owed_accounted` into `scripts/lib/owed_accounted.sh` (whole-token name match) and
calls it from the two gates above (review r2 F6). The other six still check their rows inline; converting them
is OWED (see the review-round-2 section).

### §11.4.230 mirror divergence on main — OWED item text

On `main` 7d2677ed the §11.4.230 body in `CLAUDE.md`, `GEMINI.md` and `QWEN.md` still says `≤6` concurrent
agents while `Constitution.md` and `AGENTS.md` say 30 (7b1b6669 edited only two of the five lockstep files).
This vehicle (`a2dcc7f5`) aligns the three mirrors; main stays divergent until the vehicle lands.
Proposed item: "Lockstep edit of a §11.4.157 mirror set is not enforced at commit time: 7b1b6669 changed
§11.4.230 in 2 of 5 files and only the full gate sweep caught it. Make the commit seam run
`cm_canonical_mirror_body_lockstep` for any staged change to a lockstep file." Roadmap item: UNFILED - owed.

## Sweep

See `sweep/results.tsv` (gate, rc, seconds) and [sweep/CLASSIFICATION.md](sweep/CLASSIFICATION.md). The
`sweep/after/` re-run named in revisions 1 to 3 was lost before the host reset (UNCONFIRMED whether it was ever
written). Revision 4 ran it again: [sweep/after/results.tsv](sweep/after/results.tsv), with key outputs in
`sweep/after/out/`. All 90 gates that did not return 0 or 3 were run again. Results: 35 PASS, 37 FAIL, 13 BLIND,
5 REFUSE, and no timeouts. 16 FAILs and 19 timeouts now PASS. 5 timeouts now FAIL and are classified in
[sweep/CLASSIFICATION.md](sweep/CLASSIFICATION.md) (revision 3).

## UNCONFIRMED / owed

See the hand-back of this vehicle; the list is repeated in `sweep/CLASSIFICATION.md`.

## Review round 2 (2026-12-15)

The independent review of this vehicle returned NO-GO with findings F1 to F12. `<review-evidence>` below is
`/mnt/DATA7TB/claude-tmp/reviews/gates_main_r2/` on the host that ran the fixes; its `SHA256SUMS` lists every
file. Before the fixes, github/main `a420d8c7` was merged into the vehicle by a merge commit (`6f216480`).

| Finding | What was done | Evidence in `<review-evidence>` |
| --- | --- | --- |
| F1 `cm_killpg_pgid_guard` listed FIXED while its own log said exit 1 | FIXED in revision 4: before, exit 1 with 26 unguarded (3 in this vehicle, 23 already on `7d2677ed`); after, PASS, 58 guarded, 26 allowed, exit 0; mutation test META PASS; scope selftest PASS | `killpg_run1_before_fix.txt`, `killpg_run3_final.txt`, `killpg_mutation_test_final.txt`, `killpg_scope_selftest_head_gate.txt`, `killpg_scope_selftest_after_flag_fix.txt`, `f1_red_green_joined_marker_v2.txt` |
| F2 `reopen --when` refusal only in source | FIXED: both tracked names rebuilt from this tree with the recipe that reproduces the old `workable-items-linux` byte-for-byte (`GOEXPERIMENT=nodwarf5 go build -trimpath -buildvcs=false -ldflags=-buildid=`, go1.26.8; old source `35e7f0d5` gives `3c70485a…`, the tracked value); new binary `472e7e37…` under both names, two builds equal; `.source.sha256` set to `8c06db17…` (formula re-checked: `35e7f0d5` gives the old recorded `f55330f8…`). `TestReopenCmd_WhenMustBeCalendarDate` 7/7 PASS. Live probe on a DB copy: `--when 2026-12-15T10:00:00Z` accepted by both old binaries (RED, rc 0, item moved), refused by the new one (GREEN, rc 1 = `exitUsage`, item unchanged); plain date accepted (golden-FALSE). `validate` OK on the real DB copy with old and new (666 items). Not reproducible: the tracked `workable-items` `fdf20d7d…` from `e9f4b079` (its source builds `77c7589c…` with the recipe). | `green/f2_live_cli_probe.txt`, `green/f2_go_test_reopen_when.txt`, `green/f2_installed_binaries.txt`, `green/f2_validate_old_vs_new.txt` |
| F3 history row 1310 edited in place | Restored to `2026-12-08T05:25:16Z`; row 1361 appended; no base row edited or removed (see `cm_item_reopened_details` above). | `f3_db_restore.txt`, `workable_items.db.pre_f3.bak` |
| F4 reviewer mutants RM1, RM2, RM4 survived | Adopted as cases R1, R2, R3 of `tests/gates/test_gate_ledger_wrapped_name.sh`; each kills its mutant. | `red_gate_ledger_test_final.txt`, `green_gate_ledger_test.txt`, `reviewer_mutants_vs_new_engine.txt` |
| F5 a new gate that is a dash-prefix of another disappeared | Candidate rule changed (see `cm_gate_ledger_ratchet` above); case R4. | same as F4 |
| F6 `owed_accounted()` duplicated, substring match | `scripts/lib/owed_accounted.sh` (whole-token match), test-first `tests/gates/test_owed_accounted_lib.sh` (RED 9/12 with the old function: S1, S2, S3 fail; GREEN 12/12). Both gates source it; both mutation tests gained a dash-prefix mutant per branch. Run against the gates as on HEAD (old inline function): repro-first exit 1 with 2 survivors (the two dash-prefix mutants), state-fields exit 1 with 3 survivors (dash-prefix mutants for OWED-GATE-177, 178, 179). Against the new gates: repro-first PASS, 199 RED/BLIND and 6 GREEN cases, exit 0; state-fields PASS, 275 RED/BLIND and 8 GREEN cases, exit 0. | `red_owed_accounted_lib_predecessor.txt`, `green_owed_accounted_lib.txt`, `red_*_mutation_old_gate.txt`, `green_*_mutation.txt` |
| F7 carrier paths fixed to one root layout | Path-tail match plus fixtures G9 and G10 in both gates' mutation tests (RED: G9 fails on the old gate; GREEN 13/13; a basename-only mutant is killed by G10). | `f7_red_*.txt`, `f7_green_*.txt`, `f7_mutant_basename_*.txt`, `f7_gate_*.txt` |
| F8 this README was an orphan | Linked from [docs/qa/README.md](../README.md), together with `sweep/CLASSIFICATION.md`. | — |
| F9 Roadmap-Item trailers | No tracked item exists for this work and this worker cannot file one. Revision-4 commits carry `Roadmap-Item: UNFILED - owed (...)`. The earlier commits `a2dcc7f5` and `17e15407` are not rewritten; filing the item is the conductor's. | — |
| F10 "both branches" was not measured | The repro-first mutation test now also runs every OWED-GATE-174 mutant on a fixture where 174 is deferred again, with its own GREEN control. Both tests now copy the retired gates' scripts into the fixture; without them the GREEN control failed (this was already so before this round, so the earlier "both branches" claim was never measured). Measured now: the deferred-branch fixture's GREEN control passes and its mutants are killed within the 199/6 run above. | `red_repro_first_mutation_golden_tripped.txt`, `green_*_mutation.txt` |
| F11 `retrieval_bench.run()` read the group id after `wait()` | The group id is read right after `Popen`, while the child is unreaped. Test-first: `test_normal_exit_reaps_grandchild` and a non-vacuous `test_signals_real_child_group` (RED: both fail; GREEN 6/6, three runs). | `red_f11_retrieval_bench_pgid.txt`, `green_f11_retrieval_bench_pgid_run{1,2,3}.txt` |
| §11.4.252 (found by the sweep re-run, not a review finding) | `cm_dangerous_combination_fail_closed` flagged two lines this vehicle wrote: `retrieval_bench.py` and its test suppressed every `OSError` around `os.killpg`, `PermissionError` included. Both now suppress only `ProcessLookupError`, with a visible `guardrails:allow` waiver. Any other error is raised (`96148de2`). RED: the gate on `scripts/bench` and `tests/bench` gave exit 1. GREEN: exit 0 with two WAIVED notes. The bench test passed 6/6. `cm_killpg_pgid_guard` on `scripts/bench` passed. On the whole tree the gate went from 431 to 429 findings. All 429 left are blamed to `main` ([sweep/after/](sweep/after/cm_dangerous_combination_fail_closed_at_tip.txt)). | `f252_red.txt`, `f252_green.txt`, `f252_bench_test.txt`, `dangerous_at_tip.txt`, `dangerous_blame_vehicle_files.txt` |
| F12 empty `paired_red.norm`, `paired_run1.norm`, `paired_run2.norm` at the repository root | Not removed here (they came from `main` commit `53807a3d`, "Auto-commit"; removing a shipped file needs its own item, §11.4.122/§11.4.124). OWED. | — |

### Heavy checks after the fixes (revision 4)

Each gate and its paired mutation test ran one at a time, niced, inside `bwrap --unshare-net`, after a load wait
(load 4 to 19): [heavy_r4/results.tsv](heavy_r4/results.tsv).

* PASS (exit 0): `cm_gate_ledger_ratchet` (`LEDGER: unimplemented=0 baseline=0 fails=0`) and its mutation test,
  `cm_gate_mutation_class`, `cm_gate_reconciled_not_fake_passed`, `cm_cli_agent_plugins_wired`, `cm_item_reopened_details`,
  `cm_reopens_doc_exists_when_count_gt_zero`, `cm_canonical_mirror_body_lockstep`, `cm_repro_first_anchor_wired`,
  `cm_state_fields_anchor_wired`, `cm_resolve_by_name_not_index`, `cm_shell_exec_redirection_scoped`, each with its
  mutation test; `cm_codegraph_mcp_health`, `cm_code_retrieval_policy` and `cm_helix_deps_ref_matches_gitlink` mutation
  tests; `tests/gates/test_gate_ledger_wrapped_name.sh` 12/12 and `tests/gates/test_owed_accounted_lib.sh` 12/12.
* Topology, same as recorded above (no index, submodules not initialised in a fresh worktree):
  `cm_codegraph_mcp_health` FAIL (H3/H8 "no CodeGraph index"), `cm_code_retrieval_policy` FAIL (3),
  `cm_helix_deps_ref_matches_gitlink` BLIND.
* `cm_gate_env_reads_allowlisted` FAILED with two STALE rows: `config/gate_env_allowlist.tsv` still listed the `eval`
  of the inline `owed_accounted()` in `cm_repro_first_anchor_wired.sh` and `cm_state_fields_anchor_wired.sh`, which
  the F6 change moved into `scripts/lib/owed_accounted.sh` (no `eval` there, no environment read). Both rows removed;
  the gate is PASS, `stale=0` ([after](heavy_r4/cm_gate_env_reads_allowlisted_after_stale_fix.txt)); the closure
  test that its mutation test uses as a baseline is rc 0, 36 PASS, control PASS
  ([after](heavy_r4/test_gate_env_census_closure_after_stale_fix.txt)).
* `cm_gate_env_reads_allowlisted_mutation_test.sh` is META FAIL with 7 cases
  ([run](heavy_r4/cm_gate_env_reads_allowlisted_mutation_test.txt), started before the row fix). Two ("golden real
  tree", "baseline closure test rc=1") came from the stale rows. The other five are already so on `main` `a420d8c7`
  (every file they depend on is unchanged from `main`): mutants N3b, N6b and R3 do not apply because a formatter split
  or rewrote the census lines their `sed` anchors name (for example `if exp.startswith("<", st):` is now three lines);
  N2b does not apply to `cm_jev_detection.sh`; R2 applies and survives. Also stale on `main`: the baseline check
  wants closure rc 3 (one tracked KNOWN-FAIL case), but CON-047 removed that case on 2026-12-06, so a healthy tree is
  rc 0 and the check fails. OWED, see below; this vehicle did not re-derive these mutants.

### Owed (no CON id minted; `Roadmap-Item: UNFILED - owed`)

* `cm_gate_env_reads_allowlisted_mutation_test.sh`: re-derive mutants N3b, N6b, R3 and N2b against the current
  (reformatted) source, find why R2 survives, and change the baseline check to accept rc 0 now that the closure
  test has no KNOWN-FAIL case; then run the test to META PASS. Pre-existing on `main` `a420d8c7`.
* A `sed` mutation anchor that does not apply is reported, but nothing stops a formatter from breaking it: the
  same formatter class broke the killpg markers above. A check that every mutation anchor still applies to its
  target, run whenever a target file is reformatted, would catch both.
* F5/F7/F11/F12 items to be filed by the conductor, citing this section.
* F12: decide and remove the three empty `paired_*.norm` files at the repository root.
* The other six `*_anchor_wired` gates (`pr_delivery`, `release_gate`, `github_issues_source`, `geo_substitute`,
  `scope_and_image_noworse`, `provisional_done`) still check deferral rows inline with a substring match; move
  them to `scripts/lib/owed_accounted.sh` (they will fail the day their rows are retired, §11.4.120).
* `docs/issues/<id>/Reopens.md` has no generator; it is written by hand.
* `workable-items close --status obsolete` should refuse without the §11.4.90 details (one transaction).
* The commit seam should run `cm_canonical_mirror_body_lockstep` for any staged lockstep file.
* `docs/findings/zero_findings_ledger.jsonl` row `ZF-0812` still names the old
  `con047_repro_killpg_guard_appended.sh` path (renamed to `.sh.txt` here); the ledger is written by the sweep
  script, so it is not hand-edited. Re-run the findings sweep after this lands.
* The base sweep's 300 s limit is shorter than `cm_killpg_pgid_guard` takes (273 s to 531 s measured here): raise
  the limit for this gate or make it faster, so a sweep reports a verdict rather than a timeout.
* Audited `# killpg-gate:allow` markers sit on the line that carries the finding; a reformat that splits or merges
  lines (commit `4c05e489`) moves the finding off its marker and the gate fails again. A formatter-safe marker form
  (for example a marker on the statement's first line honoured for the whole statement) is a gate design question.
* The tracked `scripts/workable-items/bin/workable-items` built in `e9f4b079` (`fdf20d7d…`) could not be
  reproduced from its own source with the recipe that reproduces `35e7f0d5`; the build recipe should be written
  down next to the binaries so every rebuild records it.
* `cm_unreferenced_gate_bound_or_retired` rewrites the tracked `scripts/gates/wiring_sweep_result.tsv` when it runs.
  The sweep left it modified, and it was restored with `git restore`. A gate that writes a tracked file is a §11.4.121
  finding.
* The sweep re-run turned five former timeouts into measured FAILs: `cm_every_finding_closed_or_tracked`,
  `cm_label_sync_hooks`, `cm_readme_doc_entrypoint_complete`, `cm_tracked_symlink_not_absolute` and
  `cm_dangerous_combination_fail_closed` (429 left on `main`). Each needs an item.
* `docs/workable_items.db.bak-con678` is tracked; whether it should be is a §11.4.122 question for the operator.
* `retrieval_bench.run()`: after the leader is reaped its pid may in principle be reused before `killpg`; the
  window is between `wait()` and `killpg()`. Not observed; UNCONFIRMED whether it matters in practice.

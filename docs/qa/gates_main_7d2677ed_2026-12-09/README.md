# Gates failing on `main` 7d2677ed — root causes, fixes and evidence (2026-12-09)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Last modified | 2026-12-09T21:00:00Z |

Scope: the four gates named by the conductor (`cm_gate_mutation_class`, `cm_item_obsolete_details`,
`cm_item_reopened_details`, `cm_reporting_directives`) plus a full sweep of every
`scripts/gates/cm_*.sh` that is not a `*_mutation_test.sh` (population 357, enumerated from the tree,
the row count of `sweep/results.tsv`). Every gate ran niced, sequentially, inside `bwrap --unshare-net`, with no
network. Paths are replaced by `<worktree>`, `<base-worktree>`, `<scratch>`, `<live-checkout>` and
`<home>`.

Directories: `red/` = output on the broken artifact (main 7d2677ed, either the base worktree or the
pre-fix code); `green/` = output after the fix in this vehicle; `mutation_runs/` = the paired mutation
tests behind the five new coverage rows; `sweep/` = the full sweep table and per-gate classification.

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
  CON-651 body line and history row 1310 `on_date` set to `2026-12-08`; an `Updated` history row keeps
  the original value verbatim and points here.
* OWED: the tracked engine binaries were NOT rebuilt (they are not reproducible from this source; see
  UNCONFIRMED), so the binary in the tree still accepts a timestamp until the next sanctioned rebuild.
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
  `RETIRED` record `(was OWED-…)` pointing at an implemented gate with its paired test. Both mutation tests
  now kill mutants on both branches. GREEN: `green/cm_*_anchor_wired*.txt`.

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
* Fix: exactly those two paths are skipped; C0 still certifies the detector; G7 (carrier only, PASS) and G8
  (sibling copy, FAIL) pin the exclusion. GREEN: `green/cm_resolve_by_name_not_index*.txt`,
  `green/cm_shell_exec_redirection_scoped*.txt`.

### cm_killpg_pgid_guard — FIXED (§11.4.263 unguarded process-group kill)

* RED: `red/cm_killpg_pgid_guard.txt`, `red/retrieval_bench_run_pgid_guard.txt`.
* Root cause: `scripts/bench/retrieval_bench.py` `run()` called `os.killpg(os.getpgid(p.pid), 9)` with no
  `pgid > 1` check.
* Fix: pgid bound to a name; signalled only when it is an int > 1 and not our own group. New test
  `tests/bench/test_retrieval_bench_run_pgid_guard.py` (timeout bound held with a grandchild; pgid 0/1/own
  never signalled). GREEN: `green/cm_killpg_pgid_guard.txt`, `green/retrieval_bench_run_pgid_guard.txt`.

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

### Class check: other `*_anchor_wired` gates

Only `cm_repro_first_anchor_wired` and `cm_state_fields_anchor_wired` failed for the retired-row cause. The
other six (`pr_delivery`, `release_gate`, `github_issues_source`, `geo_substitute`, `scope_and_image_noworse`,
`provisional_done`) PASS on main (sweep rows exit 0) because every OWED id they require (175, 176, 180–185, 193)
still has exactly one deferral row (counted 2026-12-09). They will fail the same way the day those rows are
retired. OWED: move `owed_accounted` into one shared library and call it from all eight gates (§11.4.251).

### §11.4.230 mirror divergence on main — OWED item text

On `main` 7d2677ed the §11.4.230 body in `CLAUDE.md`, `GEMINI.md` and `QWEN.md` still says `≤6` concurrent
agents while `Constitution.md` and `AGENTS.md` say 30 (7b1b6669 edited only two of the five lockstep files).
This vehicle (`a2dcc7f5`) aligns the three mirrors; main stays divergent until the vehicle lands.
Proposed item: "Lockstep edit of a §11.4.157 mirror set is not enforced at commit time: 7b1b6669 changed
§11.4.230 in 2 of 5 files and only the full gate sweep caught it. Make the commit seam run
`cm_canonical_mirror_body_lockstep` for any staged change to a lockstep file." Roadmap item: UNFILED - owed.

## Sweep

See `sweep/results.tsv` (gate, rc, seconds) and `sweep/CLASSIFICATION.md`. The `sweep/after/` re-run and
`sweep/population.txt` named in earlier revisions are NOT in the tree: they were lost or never written before
the host reset (UNCONFIRMED which). The re-run is owed; the population count (357) is the row count of `results.tsv`.

## UNCONFIRMED / owed

See the hand-back of this vehicle; the list is repeated in `sweep/CLASSIFICATION.md`.

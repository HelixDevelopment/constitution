# Gates failing on `main` 7d2677ed — root causes, fixes and evidence (2026-12-09)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Last modified | 2026-12-09T15:40:00Z |

Scope: the four gates named by the conductor (`cm_gate_mutation_class`, `cm_item_obsolete_details`,
`cm_item_reopened_details`, `cm_reporting_directives`) plus a full sweep of every
`scripts/gates/cm_*.sh` that is not a `*_mutation_test.sh` (population 357, enumerated from the tree,
see `sweep/population.txt`). Every gate ran niced, sequentially, inside `bwrap --unshare-net`, with no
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

## Sweep

See `sweep/results.tsv` (gate, rc, seconds) and `sweep/CLASSIFICATION.md`.

## UNCONFIRMED / owed

See the hand-back of this vehicle; the list is repeated in `sweep/CLASSIFICATION.md`.

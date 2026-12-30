# P4 — the 36 unguarded done-claims: proposal (no item changed)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-30 |
| Last modified | 2026-12-30T00:00:00Z |
| Status | proposal |
| Roadmap-Item | CON-PENDING-V74-DONE-CLAIMS |

## What this is

The sweep `scripts/gates/cm_status_custody_sweep.sh` reports `done=131 complete=50 evidence_only=0 incomplete=81 ratchet=45 new=36`
and `VERDICT: FAIL`. The 36 ids below are exactly the `RATCHET-GROWTH` findings of that run on `main` 49f577a13: each holds a
done/ready status, has no `guard_registry` row, and is not in `config/custody_ratchet.tsv` (§11.4.146(D3)(6), §11.4.135(5)).
This change alters no tracker row, no ratchet file and no gate; the sweep result is unchanged in strictness.

## What the engine allows (read from source, not assumed)

- `update --status` refuses a non-terminal status on an item located in Fixed (`mutate.go`); the only demotion route for such an
  item is `reopen`, which needs a §11.4.34 reason from a closed set plus an evidence path. No contrary evidence exists for these
  items, so a reopen would state something untrue and is not proposed.
- `Ready for testing` and `In testing` are in `done_ready_statuses` of `config/custody.conf`, so relabelling to PROVISIONAL-DONE
  (§11.4.290) does not leave the sweep set; it does not reduce the finding.
- An `evidence-only` closure (`docs/scripts/custody_schema.md`) is admissible only for a `Task` with no guard whose fix commit
  changed non-executable paths only. Whether any of the 9 Tasks qualifies is UNCONFIRMED: the fix commit of each was not
  identified in this change, and most titles describe code or tests.
- The ratchet may only shrink; adding these 36 to it is a widening and is not proposed.

## Per-item proposal

Paths: A and B and C as in the last column. Nothing is applied.

| Id | Type | Status | Location | Title | Proposed engine-supported path |
| --- | --- | --- | --- | --- | --- |
| CON-008 | Task | Completed | Fixed | killpg N-2: gitlink with no recorded name falls to the HEAD rule (docu | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-009 | Task | Completed | Fixed | atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay trus | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-046 | Bug | Fixed | Fixed | auto-commit tooling downgraded the Containers submodule pin (724d818); | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-096 | Bug | Fixed | Fixed | Two multitrack RED tests pinned to history fail when their dependency  | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-158 | Bug | Ready for testing | Issues | meta_test_verification.sh renamed a submodule and sed -i edited the tr | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-171 | Bug | Fixed | Fixed | fk_index_patch.py REUSED path removes <dst>.partial without a lock; a  | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-176 | Task | Completed | Fixed | fastcycle tests: patch-machinery whole-tree manifest does not pin the  | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-252 | Bug | Fixed | Fixed | SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-271 | Task | Completed | Fixed | README-link review F3: commits carry 'Roadmap-Item: none-doc-only', wh | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-313 | Bug | Fixed | Fixed | workable-items engine: close and sync md-to-db rewrite items.created_a | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-373 | Bug | Fixed | Fixed | Destructive-path guard allows 'sh -s foo' (code from stdin, P07) | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-399 | Task | Completed | Fixed | apply_restore_plan.sh applies plan rows one by one, not atomically acr | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-402 | Bug | Ready for testing | Issues | Ambient git variables (GIT_DIR, GIT_INDEX_FILE and the rest of the 14- | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-423 | Bug | Fixed | Fixed | history_secret_scan.sh exact-match pass deadlocks on a repository with | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-436 | Bug | Fixed | Fixed | history_secret_scan.sh: a ref that two remotes both name under refs/fe | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-443 | Task | Completed | Fixed | Drift-seam checks do not run on the pull-request landing path (GitHub  | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-446 | Bug | Ready for testing | Issues | land_vehicle publish step 6b runs the drift-check scripts from the veh | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-450 | Bug | Fixed | Fixed | CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the  | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-453 | Bug | Fixed | Fixed | gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-diff | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-496 | Task | Completed | Fixed | Declare pull-request delivery (§11.4.297) for this repository and its  | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-516 | Bug | Ready for testing | Issues | tag_and_release.sh verifies with git ls-remote, which reads the remote | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-517 | Bug | Ready for testing | Issues | tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub  | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-539 | Bug | Fixed | Fixed | tests/security: '! grep -v … / grep -q .' under pipefail false-passes  | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-585 | Bug | Ready for testing | Issues | Secret scanners skip a tag that points straight at a blob or tree (PR  | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-586 | Bug | Ready for testing | Issues | gitleaks_run_scan.sh: forced log options after the caller's -- and whi | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-589 | Bug | Ready for testing | Issues | gitleaks self-check ignores GITLEAKS_CONFIG and may fall back silently | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-590 | Bug | Fixed | Fixed | secret_canon.hits() misses credential keys with an unlisted tail word  | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-591 | Bug | Fixed | Fixed | Secret readers miss an unquoted IDENTIFIED BY value, heredoc values an | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-624 | Task | Completed | Fixed | Pull requests 48, 49 and 50 against anchor 11.4.301: no collision on m | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-638 | Feature | Implemented | Fixed | DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution con | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-647 | Task | Completed | Fixed | The readiness badge is a composite of the other badges, not the 11.4.2 | A: guard chain, or evidence-only closure only if a prose-only commit is proven |
| CON-652 | Bug | Fixed | Fixed | full-suite tree_ident: the submodule foreach command became TWO argv e | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-653 | Bug | Ready for testing | Issues | git-env census does not PASS on main: 171 tracked code files are UNSCR | B: guard chain, or engine update to In progress (leaves the done set; owner decision) |
| CON-673 | Bug | Fixed | Fixed | Route verdict-steering ambient env reads through cm_gate_env_set (gate | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-674 | Bug | Fixed | Fixed | Destructive-path guard: class H does not fire on the 2026-10-23 incide | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |
| CON-675 | Bug | Fixed | Fixed | Destructive-path guard allows a shell whose script word names the stdi | C: guard chain (record_custody_pairs.sh); no engine demotion exists for a Fixed-located item |

## Decisions for the operator

1. Class C (Bug/Feature in Fixed): earn custody with a registered guard and a RED/GREEN pair (`scripts/custody/record_custody_pairs.sh`),
   one item at a time; or record an operator decision to widen the ratchet by these ids (never done silently).
2. Class B (Ready for testing, in Issues): keep as is and guard, or move to `In progress` with `update --status` (honest, but a
   tracking regression).
3. Class A (Tasks): identify each fix commit; only a proven prose-only commit may take an evidence-only closure.

Not fabricated: no verdict pair, evidence file, job id or due date was created.

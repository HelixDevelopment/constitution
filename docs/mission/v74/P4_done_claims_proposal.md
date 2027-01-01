# P4 — the 36 unguarded done-claims: decision record and post-tag options

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-30 |
| Last modified | 2026-12-30T18:43:11Z |
| Status | decided: listed as owed in the V74 changelog; no tracker change |
| Roadmap-Item | CON-PENDING-V74-DONE-CLAIMS |

## Decision (operator, 2026-12-30)

List the 36 as owed in the V74 changelog. No ratchet widening and no guards before the tag; guards are post-tag work; the sweep
stays FAIL at the tag. This change alters no tracker row, no ratchet file and no gate.

## The 36 and the sweep

`scripts/gates/cm_status_custody_sweep.sh` on main prints `done=131 complete=50 incomplete=81 ratchet=45 new=36` and `VERDICT: FAIL`.
The 36 ids below are its `RATCHET-GROWTH` findings: done/ready status, no `guard_registry` row, not in `config/custody_ratchet.tsv`
(§11.4.146(D3)(6), §11.4.135(5)). The per-item evidence, candidate guards and classes A/A?/B/C are in
[triage_b11_unguarded_done_claims.md](triage_b11_unguarded_done_claims.md) (rev 2); this document does not repeat them.

## Engine routes (read from source)

- `update --status` refuses a non-terminal status on a Fixed-located item (mutate.go).
- `reopen` demotes but needs a §11.4.34 reason and an evidence path; none was identified (not searched exhaustively), so it is not proposed.
- `move --id X --db <db> --to Issues --status <non-terminal> --why <text>` (mutate.go after line 257) is a second route: a non-demotion
  relocation that does not inflate `reopens_count`. It applies to Fixed-located items (the 18 Bugs/Feature and the Tasks); for the 9 items already in Issues, `update --status` is the more direct route. Neither is used here
  because the operator chose to list the items as owed.
- `Ready for testing` and `In testing` are in `done_ready_statuses` (`config/custody.conf`), so a PROVISIONAL-DONE relabel does not leave the sweep set.
- An evidence-only closure is admissible only for a `Task` with no guard whose fix commit changed non-executable paths only. The triage
  candidates are CON-008, CON-271, CON-399, CON-496, CON-624; none was verified here. CON-009 has a recorded blocker in `P4_custody_evidence_floor.md` and in the triage doc; CON-423 (14/19) and CON-436 (2/9)
  appear only in the triage doc.

## Post-tag options per item (nothing applied)

P1 = registered guard plus a RED/GREEN pair via `scripts/custody/record_custody_pairs.sh`. P2/P3 = the `move` route above. P4 = evidence-only closure.

| Id | Type | Status | Location | Title | Post-tag options |
| --- | --- | --- | --- | --- | --- |
| CON-008 | Task | Completed | Fixed | killpg N-2: gitlink with no recorded name falls to the HEAD rule (doc… | P1 guard chain, or P4 evidence-only closure (triage candidate) |
| CON-009 | Task | Completed | Fixed | atm1220 surviving reviewer mutants A, C, G, H, I (baseline_replay tru… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-046 | Bug | Fixed | Fixed | auto-commit tooling downgraded the Containers submodule pin (724d818)… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-096 | Bug | Fixed | Fixed | Two multitrack RED tests pinned to history fail when their dependency… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-158 | Bug | Ready for testing | Issues | meta_test_verification.sh renamed a submodule and sed -i edited the t… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-171 | Bug | Fixed | Fixed | fk_index_patch.py REUSED path removes <dst>.partial without a lock; a… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-176 | Task | Completed | Fixed | fastcycle tests: patch-machinery whole-tree manifest does not pin the… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-252 | Bug | Fixed | Fixed | SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-271 | Task | Completed | Fixed | README-link review F3: commits carry 'Roadmap-Item: none-doc-only', w… | P1 guard chain, or P4 evidence-only closure (triage candidate) |
| CON-313 | Bug | Fixed | Fixed | workable-items engine: close and sync md-to-db rewrite items.created_… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-373 | Bug | Fixed | Fixed | Destructive-path guard allows 'sh -s foo' (code from stdin, P07) | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-399 | Task | Completed | Fixed | apply_restore_plan.sh applies plan rows one by one, not atomically ac… | P1 guard chain, or P4 evidence-only closure (triage candidate) |
| CON-402 | Bug | Ready for testing | Issues | Ambient git variables (GIT_DIR, GIT_INDEX_FILE and the rest of the 14… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-423 | Bug | Fixed | Fixed | history_secret_scan.sh exact-match pass deadlocks on a repository wit… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-436 | Bug | Fixed | Fixed | history_secret_scan.sh: a ref that two remotes both name under refs/f… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-443 | Task | Completed | Fixed | Drift-seam checks do not run on the pull-request landing path (GitHub… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-446 | Bug | Ready for testing | Issues | land_vehicle publish step 6b runs the drift-check scripts from the ve… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-450 | Bug | Fixed | Fixed | CON-402 git-env scrub preamble in fc_supervisor.py:239-240 breaks the… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-453 | Bug | Fixed | Fixed | gitleaks_run_scan.sh and history_secret_scan.sh: git attributes (-dif… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-496 | Task | Completed | Fixed | Declare pull-request delivery (§11.4.297) for this repository and its… | P1 guard chain, or P4 evidence-only closure (triage candidate) |
| CON-516 | Bug | Ready for testing | Issues | tag_and_release.sh verifies with git ls-remote, which reads the remot… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-517 | Bug | Ready for testing | Issues | tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-539 | Bug | Fixed | Fixed | tests/security: '! grep -v … \| grep -q .' under pipefail false-passe… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-585 | Bug | Ready for testing | Issues | Secret scanners skip a tag that points straight at a blob or tree (PR… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-586 | Bug | Ready for testing | Issues | gitleaks_run_scan.sh: forced log options after the caller's -- and wh… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-589 | Bug | Ready for testing | Issues | gitleaks self-check ignores GITLEAKS_CONFIG and may fall back silentl… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-590 | Bug | Fixed | Fixed | secret_canon.hits() misses credential keys with an unlisted tail word… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-591 | Bug | Fixed | Fixed | Secret readers miss an unquoted IDENTIFIED BY value, heredoc values a… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-624 | Task | Completed | Fixed | Pull requests 48, 49 and 50 against anchor 11.4.301: no collision on … | P1 guard chain, or P4 evidence-only closure (triage candidate) |
| CON-638 | Feature | Implemented | Fixed | DeepWiki 'Ask DeepWiki' badge auto-inserted for every Constitution co… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-647 | Task | Completed | Fixed | The readiness badge is a composite of the other badges, not the 11.4.… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-652 | Bug | Fixed | Fixed | full-suite tree_ident: the submodule foreach command became TWO argv … | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-653 | Bug | Ready for testing | Issues | git-env census does not PASS on main: 171 tracked code files are UNSC… | P1 guard chain, or P2 `move --to Issues --status <non-terminal>` (not used) |
| CON-673 | Bug | Fixed | Fixed | Route verdict-steering ambient env reads through cm_gate_env_set (gat… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-674 | Bug | Fixed | Fixed | Destructive-path guard: class H does not fire on the 2026-10-23 incid… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |
| CON-675 | Bug | Fixed | Fixed | Destructive-path guard allows a shell whose script word names the std… | P1 guard chain, or P3 `move --to Issues --status <non-terminal>` (not used) |

Not fabricated: no verdict pair, evidence file, job id or due date was created.

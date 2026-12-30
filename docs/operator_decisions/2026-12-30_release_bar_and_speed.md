# Relayed operator decisions, 2026-12-30: release-bar answers, known reds, speed versus stop

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-30 |
| Last modified | 2026-12-30T18:56:00Z |
| Status | active; **relayed, not verbatim**; interactive answers given by the operator on 2026-12-30 and relayed by the conductor |

## Table of contents

- [Release-bar answers A3 to A10](#release-bar-answers-a3-to-a10)
- [Known reds, done-claims, TMPDIR, Jev](#known-reds-done-claims-tmpdir-jev)
- [Speed versus stop-after-V74](#speed-versus-stop-after-v74)
- [What still stands and what was dropped](#what-still-stands-and-what-was-dropped)
- [Operator-only items still open](#operator-only-items-still-open)

Binding force is the operator's original answer, not this file. No credential value, host login or account name is recorded here
(§11.4.10, §11.4.303). Recorded under Roadmap-Item `CON-PENDING-V74-DECISIONS` (§11.4.66, §11.4.215).

## Release-bar answers A3 to A10

- **A3 (D5):** approved. GitVerse is left out of `--platforms`; the tag is still pushed to the GitVerse git remote and read back there.
- **A4 (CON-498):** the author-only reviewer list `report-and-merge` is confirmed (§11.4.297(D)).
- **A5:** §11.4.298 is stated N/A for V74 by this recorded decision (governance and tooling repository, no flashed hardware).
- **A7 (CON-668):** NOT an L7 entry (not an unmet §11.4.260 invariant); it rides as provisional.
- **A8:** the id allocator is not a V74 bar item.
- **A9:** pasted credentials: the operator rotates them. No value is recorded anywhere.
- **A10 (CON-645):** the request ledger is armed at project scope after a re-check; it is not tag-blocking.

## Known reds, done-claims, TMPDIR, Jev

- Known reds on `main` (the `footprint.py` class pin in `cm_carrier_script_classes`, and the script-docs ratchet) were FIXED in PR #174 (`d9de7ebaa`, merged).
- The 36 unguarded done-claims, two answers in order. First: "engine proposal PR first" (PR #172, `b9e232029`, a proposal document only, merged). FINAL answer, which replaced it: LIST THEM AS OWED IN THE V74 CHANGELOG (17 Fixed Bugs + 1 Feature, 9 Ready-for-testing Bugs, 9 Completed Tasks). No ratchet widening, no guard pairs before the tag, no tracker change; the custody sweep stays FAIL at the tag. PR #171 `7fe7f92ad` and #173 `5cc2d1a14` (speed plan; follow-ups `CON-PENDING-SPEED-PLAN-R2-1..3`) are merged too.
- Script-docs ratchet: accept ONE recorded raise of the ceiling from 19 (checked in) to the measured 142 (+123), shrink-only afterwards (PR #174, merged, tracked as CON-2014), instead of documenting the 129 scripts first. The V74 CHANGELOG MUST list the 142 undocumented scripts as owed (follow-up `CON-PENDING-V74-KNOWN-REDS-N1`): an explicit pre-tag step.
- Three pre-existing red docs gates on `main` (`cm_doc_reachability` with 2 orphans, `cm_dir_index_lists_every_doc`, `cm_doc_revision_header_present` for `docs/scripts/shell_allow_realprog.md`): DECIDED by the operator, "Fix by PR before the tag". Fixed in PR #175 (MERGED as `a4042bad9`, parity exit 0 on all 8 upstreams). Follow-ups `CON-PENDING-DOCS-REDS-F1..3`.
- TMPDIR for the final retest: wait for the repaired data disk (not the NVMe).
- Jev: the decision "retained thresholds only if the inputs fingerprint is unchanged" is confirmed. An agent may fast-forward the stale live checkout only (no other Jev state). The operator answered "Confirm decision, agent updates checkout", BUT auto mode DENIED the agent's fast-forward attempt: it was NOT executed and is still PENDING, needing a fresh operator approval or the operator doing it. The operator still runs `claude auth login` or sets `MAIN_LLM_ALIAS` themself.

## Speed versus stop-after-V74

The operator ruled that speed, performance and efficiency are ABSOLUTELY CRITICAL. After the V74 tag the remaining speed waves (S1a to S14) CONTINUE instead of stopping. This supersedes the 2026-12-22 stop-after-V74 order for speed work only; V75 materials are still pending from the operator.

## What still stands and what was dropped

- The operator chose "Start V74 now", skipping WP8/WP9/WP11: carriers stay big, deferred past V74.
- The ALL-CAPS stop notice was already sent.

## Operator-only items still open

- Platform tokens in `~/api_keys.sh`, by variable name only: `GITHUB_TOKEN_PR_WRITE` or `GITHUB_TOKEN` or `GH_TOKEN`, `GITLAB_TOKEN`, `M3W_GITEA_TOKEN`, `GITFLIC_TOKEN`.
- `docs/qa/release-evidence/huge_blockers.tsv` is ALREADY on `main` (PR #116: header `id<TAB>status<TAB>summary`, no open rows; operator 2026-12-23: no blocker open). The operator updates it only if a huge blocker appears; an agent must not seed rows.
- The Jev live `llm_catalog` checkout fast-forward (pending, see above; the operator does it or gives a fresh explicit approval) and `docs/qa/release-evidence/engine-written-qa-approval.txt` (absent; operator-only).
- CON-574 credential rotation; CON-645 hook arming (project scope, not tag-blocking); a Jev `claude auth login` or `MAIN_LLM_ALIAS` in `~/.config/jev/env`.
- Owed pre-tag: stale CONTINUATION HTML/PDF and Issues/Fixed twins (`cm_docs_composite_sync` FAILs with 4 pre-existing violations on `main`); regenerate via `scripts/render/render-governance-twins.sh` in a throwaway clone or list as owed in the changelog (`CON-PENDING-RESUME-FINAL-N1`).
- Review follow-ups to schedule after the tag: `CON-PENDING-SPEED-PLAN-R2-1..3` (#173), `CON-PENDING-DOCS-REDS-F1..3` (#175).
- Repair of the failing data disk (I/O errors, journal aborted, emergency read-only at 13:21 CET; fsck and remount are root-only), then a host reboot.
- The production cut authorisation, and the post-tag manual QA confirmation.

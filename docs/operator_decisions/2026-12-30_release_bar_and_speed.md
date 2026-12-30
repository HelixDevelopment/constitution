# Relayed operator decisions, 2026-12-30: release-bar answers, known reds, speed versus stop

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-30 |
| Last modified | 2026-12-30T00:00:00Z |
| Status | active; **relayed, not verbatim**; interactive answers given by the operator on 2026-12-30 and relayed by the conductor |

## Table of contents

- [Release-bar answers A3 to A10](#release-bar-answers-a3-to-a10)
- [Known reds, done-claims, TMPDIR, Jev](#known-reds-done-claims-tmpdir-jev)
- [Speed versus stop-after-V74](#speed-versus-stop-after-v74)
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

- Known reds on `main` (the `footprint.py` class pin in `cm_carrier_script_classes`, and the script-docs ratchet) are FIXED before the tag, in PR branch `task/v74-known-reds`.
- The 36 unguarded done-claims: the engine proposal PR comes first, branch `task/v74-done-claims`.
- TMPDIR for the final retest: wait for the repaired data disk (not the NVMe).
- Jev: the decision "retained thresholds only if the inputs fingerprint is unchanged" is confirmed. An agent may fast-forward the stale live checkout only (no other Jev state). The operator still runs `claude auth login` or sets `MAIN_LLM_ALIAS` themself.

## Speed versus stop-after-V74

The operator ruled that speed, performance and efficiency are ABSOLUTELY CRITICAL. After the V74 tag the remaining speed waves (S1a to S14) CONTINUE instead of stopping. This supersedes the 2026-12-22 stop-after-V74 order for speed work only; V75 materials are still pending from the operator.

## Operator-only items still open

- Platform tokens in `~/api_keys.sh`, by variable name only: `GITHUB_TOKEN_PR_WRITE` or `GITHUB_TOKEN` or `GH_TOKEN`, `GITLAB_TOKEN`, `M3W_GITEA_TOKEN`, `GITFLIC_TOKEN`.
- `docs/qa/release-evidence/huge_blockers.tsv`: header line `id<TAB>status<TAB>summary`, added via a PR, never zero-byte; an agent must not seed it.
- CON-574 rotation.
- Repair of the failing data disk (I/O errors, journal aborted, emergency read-only at 13:21 CET; fsck and remount are root-only), then a host reboot.
- The production cut authorisation, and the post-tag manual QA confirmation.

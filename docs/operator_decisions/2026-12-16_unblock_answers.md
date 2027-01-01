# Relayed operator decisions, 2026-12-16 (daytime and evening): unblocking V74

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Daytime answers](#daytime-answers)
- [Evening answers (23:15 CET)](#evening-answers-2315-cet)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Daytime answers

- The id allocator ships in V74 (lands first, then re-key hand-minted ids, file owed items, land `task/release-accept-pre-n`). SUPERSEDED: parked on 2026-12-22, see the 2026-12-21 record.
- Production-class bar = 98 items (`SCOPE_DECISION.md`), not 34. SUPERSEDED on 2026-12-20 by the smaller bar.
- CON-641 (SLSA L2) stays a precondition of the V74 production tag. SUPERSEDED 2026-12-20 (dropped from the bar).
- Scheduler on unreadable PSI or load average: fail CLOSED on the memory ceiling, log and continue for the others.
- Calibration promotion rule (P1, §11.4.285) is its own critical item, fixed in V74 before the tag. Audit: no tracked item found (W3-28).
- PR delivery always; disable the auto-commit mechanism for `main`.
- Remove the three empty `paired_*.norm` files and `docs/workable_items.db.bak-con678` via a PR; demote the 31 stale In-progress rows to Queued. **NOT executed** as of 2026-12-27 (audit W3-28): all four files are still tracked.

## Evening answers (23:15 CET)

- Old tracker values holding the local account name: mask through the workable-items engine with history rows, so tracker files need no gate pins.
- Rebuild the tracked binary `scripts/workable-items/bin/workable-items` with `-trimpath` and commit.
- The project toolkit `commit` and `commit-fully` commands get a guard that refuses to run on `main` in this repository.
- Calibration scheduler with unreadable memory pressure: exit 2 (visible unit failure).
- Id allocator floors (SQLite 3.37, git 2.44, Python 3.11) accepted.
- The operator display name and two e-mail addresses in five tracked files stay.

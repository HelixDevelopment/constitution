# Relayed operator decisions, 2026-12-20: release when QA-ready, smaller bar, tag order

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Release trigger (12:50 CET)](#release-trigger-1250-cet)
- [Answers via interactive questions](#answers-via-interactive-questions)
- [Evening answers (about 19:00 CET)](#evening-answers-about-1900-cet)
- [Still operator-only](#still-operator-only)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Release trigger (12:50 CET)

The operator said (quoted in the memory note, **verbatim there**): "You can release full prod. version as soon as version is fully manual qa ready!" Reading: tag production V74 once the QA-ready bar holds (§11.4.40 retest green, the agreed bar, §11.4.236 readiness verdict, manual-QA catalogue ready) without waiting for the operator's QA to finish; the changelog lists VERIFIED, PROVISIONAL, REOPENED and OVERDUE separately (§11.4.290(G)); QA findings become V75 scope. No seam is relaxed.

## Answers via interactive questions

- V74 QA-ready is the SMALLER bar of `docs/mission/v74/BAR_RECONCILE_PROPOSAL.md`, approved as proposed (six promotion candidates stay provisional, remaining open items PROVISIONAL in the changelog and move to V75).
- Tag first, human QA confirms after; CON-641 / HLBA-2 is replaced by a manual release-notes step and dropped from the bar.
- Release path: land S2 (the `-pre-N` fix, `task/release-accept-pre-n`) and use the engine; tag-first is an opt-in flag `--qa-after-tag` (`task/release-tag-before-qa`). Production declared a provisional-eligible release class for V74 only.

## Evening answers (about 19:00 CET)

- CON-650: `install.sh` refuses on `main` (exit 68); docs use the tag URL plus a published digest; the release engine writing the digest at tag time is an owed item.
- Allocator slice 4a: one more round, cap 3 (recorded under §11.4.276(H.5)). Pre-review checklist parked until after V74. D5: skip the GitVerse release leg for V74.
- The engine-written §11.4.185 QA record is approved under §11.4.66; the approval FILE (`docs/qa/release-evidence/engine-written-qa-approval.txt`) must still be created by the operator with real approved-by and decision fields; agents must not fabricate it.
- Make `--qa-after-tag` the default release path (small follow-up after its round-3 review).

## Still operator-only

The QA approval file (the huge-blockers register landed 2026-12-23, see that record), and the credential rotations CON-498, CON-574, CON-645.

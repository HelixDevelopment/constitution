# Relayed operator decisions, 2026-12-23: retest unblock answers

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Answers (about 16:20)](#answers-about-1620)
- [Still open then](#still-open-then)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Answers (about 16:20)

- Test 800 B2: update the test to expect relinking (the CON-655 behaviour stays).
- Environment-only retest failures: add environment pass-through to the retest launch (not SKIP).
- CON-668 is NOT an L7 invariant; provisional class, listed in the changelog.
- `huge_blockers.tsv`: the operator states no huge blocker is open; write a header-only file via a PR. The file `docs/qa/release-evidence/huge_blockers.tsv` is on `main` since PR #116 (commit `939b0fc05`), carrying the operator's answer "No blocker is open"; it is maintained by hand from now on.

## Still open then

Tokens, the CON-574 rotation, the re-mint test, the `landing_drift` allow-list and helper modules.

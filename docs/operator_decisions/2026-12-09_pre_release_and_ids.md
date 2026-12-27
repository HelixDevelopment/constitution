# Relayed operator decisions, 2026-12-09: masking, ids, cleanup, forks, tags, CodeGraph, order

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Morning answers](#morning-answers)
- [Afternoon answers (about 15:30 CET)](#afternoon-answers-about-1530-cet)
- [Later answers (about 15:55 CET)](#later-answers-about-1555-cet)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Morning answers

- Mask home-directory paths that contain the local user name in docs through new commits (no history rewrite).
- Id allocator (D-27) first, then re-mint the anchor and the owed items above the highest id seen (CON-691).
- A throwaway password in a serve log needs no rotation (`UNCONFIRMED:` which log; value not recorded here).
- Cleanup approved: delete only branches fully merged into `main` and listed scratch directories, through safe deletes; vehicles with unique commits stay.
- Kimi residuals and old Pi auth-hash branches: accept and document; the branches stay unpushed.
- Third-party forks, issues and PRs only through the operator's declared contribution account under the operator's organisation (the account name is deliberately not recorded here).
- Round-limit NO-GO default: structural replacement item with a fresh 5-round budget (REVERSED 2026-12-24).
- Live runs stay hermetic until the harness has GO and the operator names a window.
- Codeberg skipped until the full V74 release.

## Afternoon answers (about 15:30 CET)

- The release engine MUST accept `<release>-pre-<N>` tags (the published `helixconstitution-v74-pre-1` stays untouched); own reviewed PR.
- CodeGraph full rebuild approved through `codegraph_safe.sh` after a fresh §9.2 backup, only at low host load and after the investigator's root-cause report; then verify and ask the operator to reconnect MCP.
- Order: the operator does §11.4.185 manual QA, then tag `helixconstitution-v74`, then the Phase 7 LLM Catalog loop (update.sh from the released v74, live rounds until no issue, both repositories via PRs).
- 332 merged remote branches: leave and document; no remote deletions.

## Later answers (about 15:55 CET)

- Version scheme: tag `helixconstitution-v74`; next cycle v75.
- Round limit: the structural replacement with a fresh 5-round budget applies AUTOMATICALLY to every future round-5 NO-GO, report afterwards.
- Ids: link the CON-681 / CON-652 collisions, never renumber, next free id CON-2021, allocator N4 conservative default kept (the allocator was later parked, see 2026-12-21).
- CodeGraph full rebuild: wait for low load and the dynamic-limits fix, keep working, do not block the release on it.

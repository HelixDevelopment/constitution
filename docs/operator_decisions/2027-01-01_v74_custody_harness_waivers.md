# Relayed operator decisions, 2027-01-01: custody waiver and stale mutation harness for V74

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T16:00:00Z |
| Status | recorded as a FALLBACK record (PROVISIONAL: relayed by the conductor, not verbatim) |
| Roadmap-Item | CON-PENDING-V74-CUSTODY-RATCHET, CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS |

## Table of contents

- [Decisions](#decisions)
- [Status of this record](#status-of-this-record)
- [Custody waiver W-v74-01](#custody-waiver-w-v74-01)
- [Owed guard chains](#owed-guard-chains)
- [Stale mutation harness (plain red)](#stale-mutation-harness-plain-red)
- [What this does not give: a production tag](#what-this-does-not-give-a-production-tag)
- [Needs operator confirmation](#needs-operator-confirmation)
- [Not done](#not-done)

## Decisions

Genuine operator answers of 2027-01-01 (about 12:3x, relayed by the conductor, not verbatim): (a) custody ratchet: a waiver now, real guards later; (b) mutation harness `tests/test_run_full_suite_mutations.sh` (63 of 211 rows dead): repair it after the tag.

Later the same day the operator decided that the PRIMARY route to the V74 production tag is to make the custody units and the harness green by real work. This record and PR #201 stay only as a FALLBACK record of the allowances, fixed properly (round-2 review), not as the plan.

Supersession (stated, not silent): the 2026-12-30 record [2026-12-30_release_bar_and_speed.md](2026-12-30_release_bar_and_speed.md) holds a 'FINAL answer' on the release bar. The 2027-01-01 decisions (a) and (b) above supersede it only for the two items named here (the custody units and the mutation harness); every other answer of that record stands.

## Status of this record

- The custody waiver W-v74-01 is registered, but the gate judges it **REFUSED tracked-item-malformed** today: its tracked item is a placeholder id (`CON-PENDING-V74-CUSTODY-RATCHET`), and the gate's default stable-id shape is `^[A-Z][A-Z0-9]*-[0-9]{3,}$`. A first draft of this PR made the waiver look VALID by overriding that pattern and by adding a private tracked-item file listing the placeholders as Queued; the review found that artificial, and both were removed. The waiver becomes VALID only when a real item is filed through the sanctioned workable-items mechanism and its id replaces the placeholder in `waivers.tsv`. Filing was not done here: it rewrites `docs/workable_items.db` (binary) and regenerates Issues/Fixed and their exports, which would collide with the concurrent tracker refreshes; it is owed to whoever holds the tracker.
- The mutation harness has NO known-failures row any more (see below): it stays a plain red unit.

## Custody waiver W-v74-01

- Register: `docs/operator_decisions/waivers/waivers.tsv`; binding and roster in the same directory; judged by `scripts/gates/cm_waiver_rostered_expiry_tracked.sh`.
- Authoriser: `i@mvasic.ru` (rostered in `waivers/roster.tsv`; the roster is the same identity as `config/full_suite_operators.roster`, and a test compares them), citing the 2027-01-01 chat decision (a). Producer column: agent sessions, so the authoriser is not the producer in the register's sense (whether the operator reads producer identity that way is UNCONFIRMED, as for W-v73.4-01).
- Expiry: 2027-01-15, chosen as 14 days after 2027-01-01, the day the V74 tag is expected (the tag date is UNKNOWN when this is written). After the expiry the gate refuses the waiver (tested on a test-only binding, see the test header).
- Tracked item: placeholder `CON-PENDING-V74-CUSTODY-RATCHET` (see Status of this record).
- Scope: only the unit `scripts/custody/custody_sweep_mutation_test.sh`, only for helixconstitution-v74. It lowers no ratchet and edits no `config/custody_ratchet.tsv`.
- What it does NOT do: `scripts/run_full_suite.sh` does not read the waiver register, so the unit still reports its real verdict in the retest.

## Owed guard chains

The 36 done-claims with no registered guard chain (the `RATCHET-GROWTH` findings of `cm_status_custody_sweep.sh`; details in [P4_done_claims_proposal.md](../mission/v74/P4_done_claims_proposal.md)). Changelog-ready:

- CON-008: owed guard chain
- CON-009: owed guard chain
- CON-176: owed guard chain
- CON-271: owed guard chain
- CON-399: owed guard chain
- CON-443: owed guard chain
- CON-496: owed guard chain
- CON-624: owed guard chain
- CON-647: owed guard chain
- CON-638: owed guard chain
- CON-046: owed guard chain
- CON-096: owed guard chain
- CON-171: owed guard chain
- CON-252: owed guard chain
- CON-313: owed guard chain
- CON-373: owed guard chain
- CON-423: owed guard chain
- CON-436: owed guard chain
- CON-450: owed guard chain
- CON-453: owed guard chain
- CON-539: owed guard chain
- CON-590: owed guard chain
- CON-591: owed guard chain
- CON-652: owed guard chain
- CON-673: owed guard chain
- CON-674: owed guard chain
- CON-675: owed guard chain
- CON-158: owed guard chain
- CON-402: owed guard chain
- CON-653: owed guard chain
- CON-446: owed guard chain
- CON-516: owed guard chain
- CON-517: owed guard chain
- CON-585: owed guard chain
- CON-586: owed guard chain
- CON-589: owed guard chain

## Stale mutation harness (plain red)

`tests/test_run_full_suite_mutations.sh` has 211 mutation rows. Measured on the file: 211 rows, all 211 ids unique (so the earlier wording that M32 'occurs twice' was wrong as an id claim); the anchor text of M32 occurs twice in the engine (measured, so that row is not a unique anchor). The round-2 review counted 62 rows whose anchor is missing, and 62 plus M32 = 63, the '63 of 211'. That 62 was NOT re-measured here: a crude re-count with a simple unescape of the row text gave 74, which is UNCONFIRMED and most likely an artefact of that unescape, so the count stays the review's. Repair plan after the tag: re-anchor or retire each dead row, make M32's anchor unique.

A first draft put a row in `config/full_suite_known_failures.tsv` with signature `reason:rc_1`. The round-2 review showed it cannot match: the unit (about 149 self-tests over 211 rows) runs past the runner's 900 s default timer, so the verdict the engine gives is `TIMEOUT` with reason `per_unit_timeout_reached` (`judge()` in `scripts/full_suite/run_full_suite.py`), never `rc_1`; the row would have excused nothing while looking as if it did. Matching the real reason `per_unit_timeout_reached` would excuse ANY hang of the unit, so it was refused; a row in `config/full_suite_unit_timeouts.tsv` needs a measured completion time, and the unit was not run to completion here (heavy). Decision: the row is removed and the unit is recorded as a plain red in the retest, tracked as placeholder `CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS` (no known-failures row, no waiver). Its repair is the route to green.

## What this does not give: a production tag

`scripts/release/release_all.sh` accepts only a retest verdict of `PASS-FULL` or `PASS-FULL-WITH-TOPOLOGY-GAPS`. A waiver does not change any unit's verdict, and a known-failures row only reaches `PASS-FULL-WITH-KNOWN` (exit 7), which `release_all.sh` refuses. So neither a waiver nor a known failure gives V74 a production tag; the only route is making the units green. Hence the operator's primary-route decision above.

## Needs operator confirmation

`scripts/gates/cm_status_custody_sweep_mutation_test.sh` (manifest row near line 842) is a second custody unit that is red for the same cause. It is NOT in the scope of W-v74-01; whether the waiver should cover it is for the operator to confirm. Until then it is plain red.

## Not done

No change to `config/custody_ratchet.tsv`, to any ratchet, to the tracker or to the mutation harness itself; no real tracker item filed (see Status of this record).

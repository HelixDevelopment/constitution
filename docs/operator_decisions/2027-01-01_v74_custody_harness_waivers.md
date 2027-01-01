# Relayed operator decisions, 2027-01-01: custody waiver and stale mutation harness for V74

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T12:00:00Z |
| Status | recorded (PROVISIONAL: relayed by the conductor, not verbatim) |
| Roadmap-Item | CON-PENDING-V74-CUSTODY-RATCHET, CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS |

## Table of contents

- [Decisions](#decisions)
- [Custody waiver W-v74-01](#custody-waiver-w-v74-01)
- [Owed guard chains](#owed-guard-chains)
- [Known failure: stale mutation harness](#known-failure-stale-mutation-harness)
- [Not done](#not-done)

## Decisions

Genuine operator answers of 2027-01-01 (about 12:3x, relayed by the conductor, not verbatim): (a) custody ratchet: a waiver now, real guards later; (b) mutation harness `tests/test_run_full_suite_mutations.sh` (63 of 211 rows dead): record it as a known pre-existing red and repair it after the tag.

## Custody waiver W-v74-01

- Register: `docs/operator_decisions/waivers/waivers.tsv`; binding, roster and tracked-item store in the same directory; judged by `scripts/gates/cm_waiver_rostered_expiry_tracked.sh`.
- Authoriser: `i@mvasic.ru` (rostered in `waivers/roster.tsv`), citing the 2027-01-01 chat decision (a). Producer column: agent sessions, so the authoriser is not the producer in the register's sense (whether the operator reads producer identity that way is UNCONFIRMED, as for W-v73.4-01).
- Expiry: 2027-01-15, chosen as 14 days after 2027-01-01, the day the V74 tag is expected (the tag date is UNKNOWN when this is written). After the expiry the gate refuses the waiver (tested).
- Tracked item: CON-PENDING-V74-CUSTODY-RATCHET (a placeholder id; the tracker engine refuses a second hyphen in a tracker id, so the item is filed under its own id later and this record updated).
- Scope: only the unit `scripts/custody/custody_sweep_mutation_test.sh`, only for helixconstitution-v74. It lowers no ratchet and edits no `config/custody_ratchet.tsv`.
- What it does NOT do: `scripts/run_full_suite.sh` does not read the waiver register, so the unit still reports its real verdict in the retest; the waiver is the recorded, expiring allowance that the changelog cites.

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

## Known failure: stale mutation harness

Row in `config/full_suite_known_failures.tsv` for `tests/test_run_full_suite_mutations.sh`, tracked item CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS, expiry 2027-01-15. 63 of its 211 mutation rows have anchors that no longer occur in the engine; id M32 occurs twice. Repair plan after the tag: re-anchor or retire each dead row, make M32 unique, then remove the row. The signature `reason:rc_1` is UNCONFIRMED: the unit was not run for this change (heavy), so the verdict code it yields is assumed, not measured.

## Not done

No change to `config/custody_ratchet.tsv`, to any ratchet, to the tracker or to the mutation harness itself.

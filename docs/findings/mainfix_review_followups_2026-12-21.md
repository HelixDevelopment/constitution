# Main-spotted-fixes — owed follow-ups from review round 3 (2026-12-21)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T07:26:13Z |
| Status | three placeholder items open; none is a tracked workable item yet |

Review of branch `task/main-spotted-fixes` (protocol v2, round 3, verdict GO-with-follow-ups, all findings minor-class under §11.4.276(G.2)). Report: `/mnt/DATA7TB/claude-tmp/reviews/mainfix_r3/report.md`. The ids below are `CON-PENDING-*` placeholders used as `Roadmap-Item:` trailers; filing them in the tracker is owed (§11.4.197). R3-3, R3-4, R3-5 and R3-7 were fixed in the landing change; R3-1, R3-2 and R3-6 stay open.

## CON-PENDING-MAINFIX-R3-1 (test-instrumentation, minor)

`scripts/gates/cm_dependency_adoption_admitted.sh` DAA-A7 has no mutation pair. Reviewer mutants M5 (A7 BLIND changed to PASS when the sweep cannot run) and M6 (in `--sweep` mode the fingerprint taken from the supplied result instead of `--fingerprint`) survive every shipped test. Shipped behaviour was checked directly and is correct. Fix direction: a test that runs the gate without the sweep (expect BLIND, rc != 0) and one that runs it with `--sweep <forged ALLOW deadbeef>` (expect A7 FAIL).

## CON-PENDING-MAINFIX-R3-2 (test-instrumentation, minor)

Reviewer mutant M2 (the `rm -f` of a leftover file in `wiring_sweep_produce` removed) and M6b (produce prints the fingerprint recorded in the result instead of `--fingerprint`) survive. Fix direction: in the produce test, write a stale ALLOW file to the output path before the `fake_nowrite` case, and pin the independent source of the printed fingerprint.

## CON-PENDING-MAINFIX-R3-6 (test-instrumentation, nit)

TG3 of `scripts/gates/test_adoption_sweep_fresh.sh` moves an ignored leftover `wiring_sweep_result.tsv` into `$TMP` and back; an interrupted run loses it with the trap. Fix direction: copy instead of move.

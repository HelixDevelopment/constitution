# CON-487 + CON-488 — consumer_section helper: inherited counter and the two surviving reviewer mutants

HEAD at capture: ff5f6e16 — host Linux 7.0.0-44-generic, /bin/sh -> dash

## CON-488 reproduction on the pre-fix tree (before the fix, captured 2026-12-07)
Command: `FC_CONSUMER_SECTIONS_SKIPPED=-1 sh <probe that skips one section then calls fc_consumer_exit 0>`
```
--- P1 inherited=-1 + one real skip:
SKIP-SECTION: section B: consumer-project files absent under <tmp>/consumer: docs/absent_db.db reason=topology_unsupported
rc=0
--- P2 inherited=1 no skip:
SECTION-B ran
SKIP: 1 consumer-data section(s) skipped, every other section passed (not a full PASS) reason=topology_unsupported
rc=77
```
The first run skipped one section and still exited 0 (a false PASS); the second skipped nothing and exited 77 (a false SKIP). Both are the defect CON-488 reports.

## CON-488 RED — the new legs C10/C11 on a replica of the pre-fix library (init block removed = mutant H11)
```
## CON-488 RED on the pre-fix replica (init block removed = mutant H11)
NOT ok C10 inherited-negative-plus-one-skip-exits-77 rc=0 (a false PASS)
NOT ok C11 inherited-one-with-no-skip-exits-0 rc=77 (a false SKIP)
ok C12 inherited-non-numeric-plus-one-skip-exits-77 (rc=77)
test_consumer_section_con092_red: FAILED

## CON-488 GREEN on the fixed library (sh and bash)
test_consumer_section_con092_red: all ok
test_consumer_section_con092_red: all ok
```

## CON-487 — the two reviewer mutants against the current RED test (replicas of the mutant sources)
```
## mutant rv4 replica against the current RED test
NOT ok C13 skip-then-present-keeps-count-and-runs rc=77
test_consumer_section_con092_red: FAILED

## mutant rv7 replica against the current RED test
NOT ok C13 skip-then-present-keeps-count-and-runs rc=0
test_consumer_section_con092_red: FAILED

```
RV7 resets the skip counter when a LATER section is present, so the run reads exit 0 (a false PASS) where C13 expects 77; RV4 keeps a skip set for later sections, so C13 loses "S2 ran". Both were invisible before because no leg ran a skip-then-present pair. C14 (present-then-skip) guards the inverse order: a skip made AFTER a present section must not be swallowed either.

## Paired mutation sweep (real library passes, every mutant killed)
```
ok real library passes the RED test
ok mutant H1 missing-section-still-runs killed (rc=1)
ok mutant H2 skipped-exits-0 killed (rc=1)
ok mutant H11 counter-not-owned-so-inherited (CON-488) killed (rc=1)
ok mutant H12 corrupted-counter-reads-as-zero (CON-488) killed (rc=1)
ok mutant H3 fail-turned-into-skip killed (rc=1)
ok mutant H4 skip-not-counted killed (rc=1)
ok mutant H5 no-reason-code killed (rc=1)
ok mutant H6 dir-counts-as-absent killed (rc=1)
ok mutant H7 absolute-under-root killed (rc=1)
ok mutant H8 always-skip killed (rc=1)
ok mutant H9 sticky-section-skip (reviewer RV4) killed (rc=1)
ok mutant H10 skip-count-reset-on-present-section (reviewer RV7) killed (rc=1)
test_consumer_section_con092_mutations: all ok
```

## CON-487 attribution — the new legs are the killers (control-needled, no git history used: HEAD already holds the fixed copy per CON-054)
## CON-487 attribution: the same suite with the two new legs (C13/C14) removed, against the mutant replicas
mutant rv4 -> rc=0 (0 = SURVIVES, i.e. the blindness CON-487 reports)
mutant rv7 -> rc=0 (0 = SURVIVES, i.e. the blindness CON-487 reports)
control (blind replica on the real library) -> rc=0

With C13/C14 removed from a copy of the same suite, both mutants exit 0 (they survive, the blindness CON-487 reports); with the legs in place both are killed (rc=1, section above). The blind replica passes on the real library, so the instrument itself is working: the difference is the legs, not a broken harness.

## Required gates at the end of this lane's work
```
CM-PYTHON-LINT-RATCHET: PASS — TOTAL 371 <= ceiling 2980 (317 files; every dir: and rule: row within its ceiling)
✅ CM-DOC-REACHABILITY: PASS — 2035 document(s) in scope, 2035 reached from README.md, 0 orphan(s) (permitted: 0), 4842 edge(s) resolved (root=/home/milosvasic/Projects/constitution). Control needle: non-empty corpus and a readable start document, so the zero is a measurement and not a blind instrument.
```

## Files this lane changed
ff5f6e16 bug(CON-656): a "timeout 90" wrapper ran 14,295s at 98% CPU and starved the host
scripts/fastcycle/tests/lib/consumer_section.sh
scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh
scripts/fastcycle/tests/test_consumer_section_con092_red.sh

# Two heavy mutation tests are red on the base commit (CON-PENDING-CYCLE-TIME-REDBASE, placeholder)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T20:40:00Z |
| Status | active |

## Table of contents

- [Observation](#observation)
- [Not done here](#not-done-here)

## Observation

Measured 2026-12-21 on an unmodified clone of base commit `d15431ca` (not on the cycle-time branch), one run each:

- `scripts/gates/covenant_propagation_suite_accounting_mutation_test.sh` fails 4 checks (`NC`, `SA1`, `SA6`, `SA7`);
  the first, `NC: passing stub self-test -> rc=1 tally=116`, shows the one-row stub pack (`COVENANT_PROPAGATION_ANCHORS`)
  is not honoured in the sandbox copy, so the real 116-row pack runs (tally 116 instead of 0).
- `scripts/gates/suite_verdict_set_check_mutation_test.sh` fails 5 checks (the `RV5` pair among them) in the same way.
- The accounting test was re-run once in the ambient environment (not `env -i`) and fails the same 4 checks, so this
  is not an artefact of the contained environment.

Both are manifest class `heavy`, so the next full retest will report them. The cause is not investigated here (the override
seam for `covenant_propagation_suite.sh` is listed in `scripts/lib/gate_env_override.sh`; why the sandbox copy still ignores it is open).
Item id: placeholder `CON-PENDING-CYCLE-TIME-REDBASE`, not yet minted in the tracker (UNCONFIRMED whether a DB row exists).

## Not done here

No fix: the cycle-time pull request is deliberately not widened. A separate task must root-cause it (section 11.4.102),
reproduce first (section 11.4.292), and decide whether the suite's default root or the guard needs the change.

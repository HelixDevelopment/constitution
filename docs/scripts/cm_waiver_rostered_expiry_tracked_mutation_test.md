# cm_waiver_rostered_expiry_tracked_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:19:55Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §1.1 paired-mutation meta-test for `CM-WAIVER-ROSTERED-EXPIRY-TRACKED` (§11.4.271). Its job is
to prove the waiver gate is a genuine two-directional guard and not decoration.

It plants, one at a time, every way a waiver can be invalid — a blank authoriser, free text that
resolves to no roster identity, an authoriser who is also the producer, no expiry, an unparseable
expiry, an out-of-range date, an elapsed expiry, no tracked item, an unresolvable tracked item — and
asserts the gate fails for THAT reason. The reason is read from the machine `WAIVER:` line's code,
never from a substring of prose: a gate that fails for the wrong reason must not pass this harness.

It then proves the opposite direction, which matters just as much (§11.4.201(1)): a FULLY VALID
waiver must be ACCEPTED. A gate that refuses every waiver has replaced a bypass with a deadlock.

Finally it runs the classifier's own 19-arm corpus through `--selftest`, so the lib-level reasons and
the gate-level exit codes are proven together rather than separately.

## Prerequisites

- `bash`, `awk`, `mktemp`.
- `scripts/gates/cm_waiver_rostered_expiry_tracked.sh` and `scripts/lib/critical_blocker_gate.sh`.
- Nothing else. All fixtures are generated inside one temp directory the harness removes on exit.

## Usage examples

Run the whole harness:

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh
```

Read one arm's detail while debugging — the harness prints the gate's full output under a planted
defect:

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh 2>&1 | sed -n '/❌/,+12p'
```

## Edge cases

- **Empty register.** Asserted as a PASS with the emptiness stated, not as a SKIP: the binding is
  present and reports that nothing is waived, which is a measurement.
- **One bad row among several.** Asserted as a FAIL naming the bad row — a register is only a
  guarantee while every row holds.
- **No binding.** Asserted as exit 4 SKIP, and separately as exit 1 when `--require-register` is
  passed, so the release-seam reading is proven rather than assumed.
- **Wrong-shaped register.** Asserted as exit 2 and `VERDICT: ERROR`, never as "no rows".
- **Exactly one VERDICT line, last.** Every arm asserts this, because a caller that reads the tail
  for the verdict must be able to trust the tail.
- **Mode 000 registers.** The BLIND arm is skipped (with a printed note) when the harness runs as a
  user that mode 000 does not restrict; the harness says so rather than silently passing.

## Internal behaviour

Every fixture is a directory holding `roster.tsv`, `items.tsv`, a generated `waivers.tsv` and a
`binding.conf`; `--at 2026-06-01T00:00:00Z` pins the clock so an elapsed/valid expiry decision is
deterministic. The harness never touches a real register and never writes outside its temp tree.

## Related scripts

- `scripts/gates/cm_waiver_rostered_expiry_tracked.sh` — the gate under test.
- `scripts/lib/critical_blocker_gate.sh` — the classifier whose `--selftest` corpus is also run here.
- `docs/scripts/critical_blocker_gate.md` — the waiver contract itself.

## Last verified

2026-12-05 — 16 arms, 0 failures: 10 refusal arms (each for its own reason), the accept arm, the
empty-register arm, the one-bad-row arm, the SKIP arm, the `--require-register` arm, the BLIND arm,
plus the 19-arm classifier corpus.

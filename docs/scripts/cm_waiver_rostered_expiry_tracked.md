# cm_waiver_rostered_expiry_tracked.sh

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

`scripts/gates/cm_waiver_rostered_expiry_tracked.sh` is the ENFORCEMENT POINT for §11.4.271 —
the waiver mechanism. The classifier lives in `scripts/lib/critical_blocker_gate.sh`; this gate adds
only the three things a gate needs on top of it:

1. **binding discovery** — `--config`, then `$CM_WAIVER_CONFIG`, then the project default
   `docs/operator_decisions/waivers/binding.conf`;
2. **release-seam strictness** — `--require-register` turns "no register bound" from an honest SKIP
   into a FAIL, because a release seam must never read "I never bound a register" as "nothing to
   waive";
3. **the house exit convention** and the single machine-readable `VERDICT:` line.

A refused waiver means that gate reverts to BLOCKING (§11.4.271(E)): a lapsed or invalid waiver is
not an allow, it is a defect. A valid waiver passes — the gate is not allowed to be a deadlock.

## Prerequisites

- `scripts/lib/critical_blocker_gate.sh` beside the repo root (it is the classifier; the gate refuses
  to run BLIND without it).
- A consumer binding + the three TSVs described in `critical_blocker_gate.md`.
- Nothing else: no network, no credential, no database.

## Usage examples

Validate whatever binding this host declares (SKIPs honestly when none exists — the state of this
hub, which has no waiver register):

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked.sh
```

Validate a specific binding and a specific waiver against a fixed instant:

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked.sh \
  --config docs/operator_decisions/waivers/binding.conf --waiver WV-001 --at 2026-06-01T00:00:00Z
```

At a release seam, treat an unbound register as blocking:

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked.sh --require-register
```

Run the classifier's corpus through the gate:

```sh
scripts/gates/cm_waiver_rostered_expiry_tracked.sh --selftest
```

## Edge cases

- **No binding at all** → exit 4 SKIP with `feature_disabled_by_config`. This is the state of the
  constitution hub: it carries no waiver register, and it does not invent one.
- **`--require-register` with no binding** → exit 1 FAIL, `WAIVER: <unbound> REFUSED
  register-absent`. The machine line is emitted at the main level so a caller reading
  `WAIVER:`/`REFUSED` sees the same shape it sees for a refused waiver.
- **Classifier library absent** → exit 2 ERROR naming the missing path. A gate that silently passed
  because its engine vanished is the worst of the three outcomes.
- **Unknown argument** → exit 2 ERROR. No argument is silently ignored.
- **Exit status is the class.** The wrapper maps 0/1/2/4 straight through; it never re-derives the
  verdict from message text (§11.4.273: match structure, not substring).

## Internal behaviour

The wrapper forwards flags verbatim to the classifier, captures its combined output, strips the
classifier's own `VERDICT:` line, re-prints the evidence, and emits its own single `VERDICT:` line
last. `--print-example-config` and `--selftest` are `exec`'d straight into the classifier so there is
exactly one implementation of each.

## Related scripts

- `scripts/lib/critical_blocker_gate.sh` — the classifier and CLI this gate wraps.
- `scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh` — the paired §1.1 mutations.
- `scripts/post_update_hook.sh` — the live seam that invokes this gate on every constitution pull.

## Last verified

2026-12-05 — `bash -n` clean, `shellcheck -S warning` clean, exercised in all four exit classes
(PASS on a valid register, FAIL on each refused condition, SKIP unbound, ERROR on a wrong-shaped
register) by the paired mutation test.

# cm_state_tracker_mirror — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.294 |
| Script | `scripts/gates/cm_state_tracker_mirror` |

## Overview

Asserts §11.4.294(I): the external-tracker mirror carries BOTH workable-item states (reproduction and investigation) one-way from the database, and reports an offline run honestly.

## Checks

- **X2** the engine emits the `Reproduction:` description header line\n- **X3** the engine emits the `Investigation:` description header line\n- **X4** both state TAG names are declared\n- **X5** the content FINGERPRINT carries both state values INSIDE the fingerprint function body\n- **X6** an offline run is reported UNCONFIRMED, never "synced"\n- **X7** a sink-side read-back sampling at least three items exists — only evaluable when the mirror is ENABLED

## Edge cases

- X5 does not accept a token merely present somewhere in the engine: a fixture keeping the tokens in its description-header helper while dropping them from the fingerprint passed a token-only check (measured 2026-12-07, mutation T6 slipped through). The region from the fingerprint `def`/`func` to the next top-level definition is what is scanned.\n- With the mirror OFF (the §11.4.300(A) default) X7 is NOT evaluated and a `MIRROR-NOTE` line says so: no sink exists to read back. It is never PASSed and never FAILed.\n- A project with no mirror engine SKIPs (exit 3).

## Honest boundary

Proves the mirror MECHANISM carries the states. It does not prove a live tracker received them — that needs a credentialed live run (§11.4.289 separates the two, and this gate is the mechanism half).

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_state_tracker_mirror [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_state_tracker_mirror_mutation_test.sh`
- §11.4.294 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)


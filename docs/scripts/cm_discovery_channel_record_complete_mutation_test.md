# cm_discovery_channel_record_complete_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Paired gate | `CM-DISCOVERY-CHANNEL-RECORD-COMPLETE` (`scripts/gates/cm_discovery_channel_record_complete.sh`) |
| Anchor | §1.1 (paired mutation), §11.4.238(C)/(E), §11.4.240 |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Internals](#internals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Proves the gate is real: writes scratch stores with an invented channel, a missing caught-by, a `none` with no justification, a producer recording its own escape, and an empty store (BLIND); one case proves a justified `none` PASSes, so the disclosed-gap path is not refused. Every case changes the CONDITION the anchor states, never an
artefact the gate merely reads, and the gate's own source is never edited.

## Usage

```bash
bash scripts/gates/cm_discovery_channel_record_complete_mutation_test.sh
```

Output is one `PASS:`/`FAIL:` line per case and a final `SUMMARY pass=N fail=M`; exit `0` when every
case holds, `1` otherwise, `2` on an environment error.

## Internals

Each case builds its subject in a `mktemp -d` scratch directory (or substitutes a defective tool
through the gate's documented override variable), runs the gate against it, and asserts the exact
exit code. The scratch directory is removed on exit; the repository is never modified.

## Related scripts

- `scripts/gates/cm_discovery_channel_record_complete.sh` — the gate under test
- `docs/scripts/cm_discovery_channel_record_complete.md` — its guide

## Last verified

2026-12-06 — `SUMMARY` with zero failures on this tree.

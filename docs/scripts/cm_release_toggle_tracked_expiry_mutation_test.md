# cm_release_toggle_tracked_expiry_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Paired gate | `CM-RELEASE-TOGGLE-TRACKED-EXPIRY` (`scripts/gates/cm_release_toggle_tracked_expiry.sh`) |
| Anchor | §1.1 (paired mutation), §11.4.230(D.2), §11.4.197, §11.4.54 |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Internals](#internals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Proves the gate is real: builds scratch registries with no expiry, an elapsed expiry, an unknown removal item, an unresolvable location, and a lowercase-kebab name violation, plus a valid unexpired row that must PASS. Every case changes the CONDITION the anchor states, never an
artefact the gate merely reads, and the gate's own source is never edited.

## Usage

```bash
bash scripts/gates/cm_release_toggle_tracked_expiry_mutation_test.sh
```

Output is one `PASS:`/`FAIL:` line per case and a final `SUMMARY pass=N fail=M`; exit `0` when every
case holds, `1` otherwise, `2` on an environment error.

## Internals

Each case builds its subject in a `mktemp -d` scratch directory (or substitutes a defective tool
through the gate's documented override variable), runs the gate against it, and asserts the exact
exit code. The scratch directory is removed on exit; the repository is never modified.

## Related scripts

- `scripts/gates/cm_release_toggle_tracked_expiry.sh` — the gate under test
- `docs/scripts/cm_release_toggle_tracked_expiry.md` — its guide

## Last verified

2026-12-06 — `SUMMARY` with zero failures on this tree.

# test_skip_t119_t116_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-23 |
| Last modified | 2026-12-23T23:14:06Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

Paired proof for the per-section honest SKIPs in `test_token_stability_red.sh` (T119) and
`test_tool_deferral_red.sh` (T116) (`CON-PENDING-T119-T116-IMPL`). Both tests run from a throwaway consumer layout
(`<fx>/constitution/...`, so ROOT is `<fx>`): (A) absent artefacts give 77 with named `SKIP-SECTION` lines while the
artefact-free sections still ran, and a broken engine still FAILs; (B) broken artefacts (unparseable thresholds,
empty / dangling / unreadable stability directory, a deferral naming an unlistable capability, a dangling
deferral.yaml) FAIL because of that artefact; (C) an artefact only under the canon root FAILs as misplaced; (D)
good artefacts run everything and exit 0; (E) an unrelated file still SKIPs. T119 judges evidence PRESENCE only, so
no leg claims garbage evidence fails. Reviewed mutants (always exit 0, empty ignored, misplaced check off, T116
verdict neutered) each make a leg fail.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_skip_t119_t116_mutation.sh
```

## Exit codes

0 all checks held; 1 at least one failed.

## Related scripts

- [test_token_stability_red](test_token_stability_red.md)
- [test_tool_deferral_red](test_tool_deferral_red.md)

# test_skip_t119_t116_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-23 |
| Last modified | 2026-12-23T22:35:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

Paired proof for the honest-SKIP branch added to `test_token_stability_red.sh` (T119) and
`test_tool_deferral_red.sh` (T116), tracked as `CON-PENDING-T119-T116-IMPL`. It copies both tests into
throwaway fixture roots and checks: (A) absent prerequisite exits 77 with a `SKIP reason=topology_unsupported`
last line naming the tracker id; (B) a present-but-broken artefact is NOT skipped and FAILs (the SKIP cannot
mask it); (C) an unrelated file does not make either test pass. Making the guard unconditional makes B fail.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_skip_t119_t116_mutation.sh
```

## Exit codes

0 all checks held; 1 at least one failed.

## Related scripts

- [test_token_stability_red](test_token_stability_red.md)
- [test_tool_deferral_red](test_tool_deferral_red.md)

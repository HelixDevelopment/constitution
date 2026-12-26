# tests/context/test_carrier_generate.sh and test_carrier_generate_mutation.sh (WP5b)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The test builds scratch trees and checks: determinism, thin text properties (the `head -n 8` Helix-constitution regex of `scripts/setup.sh`, no pointer heading), lockstep refusal, flip and byte-exact rollback including symlinks, equal sorted multiset of anchor-body lines, a canon change surviving a flip and rollback, stale-layer refusal, injected-failure rollback, size limit, failing post-check undone, and `context_mode.sh`. The mutation test runs the same suite against deliberately broken copies of the generator and requires each to fail (no rollback, declaration not updated, a timestamp in the output, lockstep or limit removed, full text not kept, post-check or layer check removed, partly-full allowed, link not restored).

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
bash tests/context/test_carrier_generate.sh
bash tests/context/test_carrier_generate_mutation.sh   # about nine minutes
```

## Exit codes

`0` all checks pass (mutation: every mutation killed); `1` a check failed or a mutation survived.

## Edge cases

The test accepts `CG=` to point at a copy of the tool. The mutation test is heavy (full-suite tier).

## Related scripts

`docs/scripts/carrier_generate.md`, `docs/scripts/context_mode.md`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).

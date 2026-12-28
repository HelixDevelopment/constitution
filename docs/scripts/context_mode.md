# scripts/context/context_mode.sh — context mode switch (WP5b)

| Field | Value |
| --- | --- |
| Revision | 2 |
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

Shows or sets the context mode: `status`, `progressive`, `dual`, `monolith`. The mode is recorded in `<git-dir>/helix-context-mode`; `status` prints `router=present|invalid|absent` and flags a recorded mode that no longer holds as STALE. The router counts as present only when `scripts/context/router.py` is non-empty and parses (an empty file does not bypass the refusal). `progressive` and `dual` need the router (WP3, `scripts/context/router.py`), which is NOT landed: they are refused with exit 3 and the reason. `progressive` is also refused while the carriers are full (exit 1). `monolith` writes `.claude/rules/helix-monolith.md` (an existing file whose first line is not `HELIX-CTX MONOLITH` is operator-owned and is never overwritten or removed, exit 1; a symbolic link at `.claude`, `.claude/rules`, the rules file or the record file is refused, exit 1) that points at the full text of the carrier (whether Claude Code follows an `@` import in rules is UNCONFIRMED). An unknown `HELIX_CONSTITUTION_MODE` is exit 2.

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
bash scripts/context/context_mode.sh status
bash scripts/context/context_mode.sh monolith --root /path/to/tree
```

## Exit codes

`0` ok; `1` refused (carriers full); `2` bad input, unknown mode or an invalid record; `3` router absent (dependency not landed).

## Edge cases

Nothing here hooks a session: the hooks (WP4/WP10) are not landed.

## Related scripts

`scripts/context/carrier_generate.py`, `tests/context/test_carrier_generate.sh`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).

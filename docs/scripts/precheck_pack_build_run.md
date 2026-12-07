# precheck_pack_build_run.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:23:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`precheck_pack_build_run.py` is the **pack builder / dispatch verifier**: it validates a `precheck/v1` report
against its schema and, unless `--validate-only` is given, prints the two marker lines a review dispatch's
description must carry.

It is the counterpart to `precheck_pack_run.py` across the one contract they share, and both import
`precheck_common.py` so their `git diff` argv and change-id hash cannot drift.

## Prerequisites

- `python3`, a pack directory containing `precheck.json`.

## Usage examples

```bash
python3 scripts/fastcycle/review/lib/precheck_pack_build_run.py --pack-dir pack/
python3 scripts/fastcycle/review/lib/precheck_pack_build_run.py --pack-dir pack/ --validate-only
```

Output on success (the RB-002 convention):

```text
PRECHECK-PACK: <dir>/precheck.json
BATCH-ID: <batch_id>
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The pack is schema-valid **and** `all_pass` is true — dispatch-ready. |
| `1` | Schema-valid but `all_pass` is false — produced, but not yet dispatch-ready. |
| `2` | Usage error. |
| `3` | `<dir>/precheck.json` is missing, unreadable, or fails the schema check — "no usable pack here". |

The `3` row is the deliberate choice: a missing or malformed pack is **not** folded into the generic `2`, because
"there is no honest pack to verify" is a different fact from "you invoked this wrongly", and a caller needs to
distinguish them (the sibling run tool uses `4` for the same shape of distinction).

## Internal behaviour

- **Schema validation is explicit**, including `"batch_id"` being present and **not the literal `"UNKNOWN"`**, and
  `"all_pass"` being a real boolean. A pack whose id is `UNKNOWN` cannot be cited by a dispatch, so it is refused
  rather than passed through.
- **`--validate-only` suppresses the marker lines**, and that is load-bearing: the sh dispatcher's idempotent
  cache-check path must not print a possibly-stale marker **before** the cache is confirmed trustworthy.
  Printing a marker is a claim ("this pack is the one to dispatch"); the flag exists so a check can avoid making
  that claim.
- The marker lines are byte-stable because downstream tooling copies them verbatim into a review description;
  reformatting them silently breaks dispatch matching.

## Edge cases

- **A pack directory with a `precheck.json` from a different batch** validates on its own terms — the batch id is
  whatever the pack says; comparing it to an expected batch is the caller's job.
- **`all_pass: "true"` (a string)** fails the schema check → `3`, even though it is truthy.
- **Two marker copies in one description** is a downstream problem, not this tool's; it prints one pair.
- **`--validate-only` on a non-dispatch-ready pack** still exits `1`, so the flag changes the output, never the
  verdict.

## Related scripts

- `precheck_pack_run.py` — produces the report this validates.
- `precheck_common.py` — the shared primitives both sides must agree on.
- `scripts/hooks/review_dispatch_guard.sh` — the consumer of the marker-line convention.

# dec07_key_ref.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

`dec07_key_ref.py` is the T051 **reference** (non-production) implementation of VC-001's cache-key formula,
authored independently of `constitution/scripts/fastcycle/gates/verdict_cache.py` (T068), which did not exist
when this file was written. It is used only by `test_verdict_cache_red.sh`, to prove its fixture pairs under
`fixtures/verdict_cache/` are non-vacuous.

It never claims to **be** `verdict_cache.py`, and it is never the tool a T068 "GREEN" run invokes. The
separation is deliberate: a key function written by reading the implementation would agree with it by
construction, which is precisely the tautology §11.4.240/§11.4.245 forbid.

## Prerequisites

- `python3`.
- An envelope JSON carrying the observed inputs and their hashes, plus the gate script path as a second
  argument — the caller reads the script **bytes** separately and passes the path.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/dec07_key_ref.py fixtures/verdict_cache/envelope.json gate.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The 64-hex-character reference key was printed on stdout. |
| `1` | The envelope was malformed; nothing is printed (lines 73 and 83 return `1`). |

Only `0` and `1` are emitted. Note that `1` here means **malformed input**, not "a finding" in the C-001
sense — this is a reference computation, not a result-emitting tool, so the house table does not apply and a
caller must not read `1` as a verdict about the cache.

## Internal behaviour

The key preimage is, per VC-001 / data-model.md §5 / research.md DEC-07:

```text
SHA-256( gate-script BYTES || gate id
         || sorted (path, SHA-256) for every observed input
         || tool versions || allow-listed env
         || target fingerprint (or "hermetic")
         || mutation id (or "none") )
```

- **Field separator is U+001F (unit separator)**, matching the WS10 POC's own `"\x1f".join([...])`
  convention — reused for consistency rather than re-derived, because DEC-07's own "Source" line credits that
  POC as the mechanism T068 reuses.
- **`recorded_mtime`, `verdict`, `evidence`, and the `gate_script` PATH string are deliberately excluded** from
  the preimage. `recorded_mtime` is excluded per VC-002 ("content, not mtime, decides") and data-model.md §5's
  `recorded_at` field ("provenance only — not part of the key"); `verdict` and `evidence` are the **stored
  value**, never an input to their own lookup key. The path string is excluded because the **bytes** are what
  matter.
- Sorting the `(path, hash)` list is what makes two structurally identical input sets with different
  enumeration order produce one key.

## Edge cases

- **A symlinked observed input** is keyed by the caller's path string, not resolved — so two paths to the same
  bytes produce different keys. That is a property of the formula, not of this file.
- **A missing `mmproj`-style optional input** has no special casing; the caller either includes it or does not.
- **UNCONFIRMED:** the header does not state the canonical form of "tool versions" (single blob vs ordered
  list); a divergence there would be invisible to this reference.
- **Not covered:** concurrency, cache storage, or eviction — this file computes a key and nothing else.

## Related scripts

- `scripts/fastcycle/gates/verdict_cache.py` — the real T068 tool this reference is deliberately independent
  of.
- `bb_ref_bisect.py`, `dec15_flake_ref.py`, `dec17_drift_ref.py` — the same reference-implementation pattern
  for T056, T059 and T060.
- `test_verdict_cache_red.sh` — the only caller.

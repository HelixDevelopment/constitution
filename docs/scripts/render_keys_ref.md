# render_keys_ref.py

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

`render_keys_ref.py` is the T062 reference (non-production) implementation of T-C12's per-twin key formula,
authored independently of `constitution/scripts/fastcycle/docs/render_keys.py` — a later, separate task that
did not exist when this file was written. It is used **only** by `test_render_keys_red.sh`, to build and
verify its fixture pairs under `fixtures/render_keys/`. It never claims to **be** `render_keys.py` and is
never the tool a later GREEN run invokes (§11.4.240 producer ≠ verifier).

## Prerequisites

- `python3`.
- A fixture carrying the source bytes, a stylesheet identifier, and the exporter/`pandoc`/`weasyprint`
  version strings; the caller supplies these, the reference does not discover them.
- No `contracts/` file names this tool — the header records that absence as *confirmed by its own author*,
  following the same "confirmed no contract exists" pattern T057/T060/T061 document.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/render_keys_ref.py fixtures/render_keys/twin_a.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The reference key was printed (line 95 `return 0`). |
| `1` | Malformed input; nothing usable is printed (lines 80 and 94). |

As with `dec07_key_ref.py`, `1` here means **malformed input**, not "a finding" in the C-001 sense — this is a
reference computation, so a caller must not read `1` as a verdict about the twins.

## Internal behaviour

The contract is plan.md T-C12's Work line, quoted verbatim in the header:

```text
key = hash(source bytes || stylesheet || exporter version ||
           pandoc/weasyprint versions || format)
```

- **The concrete separator, hash algorithm and per-component string forms are DEFINED here**, following the
  house precedent set by `tests/lib/dec07_key_ref.py` — the header says this file reuses DEC-07's
  `SEP` + `canon_map` + "excluded fields" style *byte-for-byte, not independently re-derived*.
- **The header is explicit that this is UNCONFIRMED by the plan itself**, "binding-if-adopted" on T-C12's real
  implementer, and never silently assumed. That is the most important fact about this file: it is a
  *proposal* of the wire format, not a restatement of a decided one.
- **`stylesheet` is a path or identifier string**, not its bytes — so two byte-identical stylesheets at
  different paths produce different keys, unlike the source bytes.
- **The exporter version is a SHA-256 of the exporter script's own bytes**, which makes an exporter edit change
  every twin key even if the version string was not bumped.

## Edge cases

- **A missing `pandoc`/`weasyprint` version string** has no defined handling in the header; the caller must
  supply something, so `UNCONFIRMED:` whether `"unknown"` is canonical.
- **Format is part of the key**, so the same source rendered to HTML and PDF is two twins, never one.
- **A stylesheet at two paths** yields two keys for one visually identical output — a known consequence, not a
  defect.
- **Not covered:** batching, parallelism, or regeneration. T-C12's "content-addressed, parallel, batched twin
  regeneration" is the *context*, and this file computes one key.

## Related scripts

- `dec07_key_ref.py` — the DEC-07 key reference whose style this file deliberately reuses.
- `scripts/fastcycle/docs/render_keys.py` — the real T-C12 tool this reference precedes.
- `test_render_keys_red.sh` — the only caller.

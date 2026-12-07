# mutation_reuse.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:09:00Z |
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

`mutation_reuse.py` is the **mutation-result cache**: it stores the fact that a given mutation KILLED its gate,
keyed by a content hash, and answers HIT/MISS for a later identical mutation.

A mutation result is reusable only in the direction that is safe. A **KILLED** verdict proves the gate caught
that defect, and that proof does not decay with time. A **SURVIVED** verdict proves nothing durable — the gate
might have been improved since — so it is never stored as servable. The tool refuses it (`3`) rather than
storing it with a flag somebody could ignore.

Plan: gates/mutation caching (T057 owns the binding wire format for this tool).

## Prerequisites

- `python3`, a `--patch`, `--gate-script` and `--inputs` set to define the key.

## Usage examples

```bash
python3 scripts/fastcycle/gates/mutation_reuse.py put \
  --patch mut.patch --gate-script gate.sh --inputs src/ --key-dir keys/
python3 scripts/fastcycle/gates/mutation_reuse.py get \
  --patch mut.patch --gate-script gate.sh --inputs src/ --key-dir keys/
```

## Exit codes

| Subcommand | Code | Meaning |
| --- | --- | --- |
| `put` | `0` | Stored: `PUT key=<hex64> verdict=KILLED`. |
| `put` | `3` | **Refused**: `REFUSE key=<hex64> verdict_NOT_CACHEABLE=<v>` — the verdict was `SURVIVED`, empty, or anything else. |
| `get` | `0` | HIT: `HIT key=<hex64> verdict=KILLED evidence=<path>`. |
| `get` | `1` | MISS: `MISS key=<hex64>` (or `key=UNKNOWN` when the key could not even be computed). |
| either | `2` | Usage error. |

A HIT's stdout **never** contains `verdict=SURVIVED`: that is the cache's soundness invariant, and it is
enforced at write time so it cannot be violated by a caller.

## Internal behaviour

- **`key=UNKNOWN` is a distinct answer from `MISS`.** An unreadable `--patch`, `--gate-script` or `--inputs` means
  the question could not be asked; a `MISS` means it was asked and the answer is "not cached". Collapsing them
  makes a broken invocation look like a cold cache.
- **The key is a 64-hex content hash** over the patch, the gate script and the named inputs, so a gate edited
  after a recorded KILL produces a MISS instead of a false HIT.
- `get` prints an `evidence=<path>` on a HIT, so a caller that needs the original proof can cite it rather than
  asserting "it was cached".

## Edge cases

- **The same patch with a different gate script** is a different key — a KILL is only evidence for the gate that
  produced it.
- **A gate script that is a symlink to a changed target** changes the hashed content, hence the key.
- **An empty `--inputs` set** means the key depends on patch + gate only; legitimate, but the reuse is coarser.
- **A refusal (`3`) is not an error to retry** — the mutation genuinely produced an uncacheable verdict.

## Related scripts

- `scripts/fastcycle/gates/verdict_cache.py` — the sibling cache for whole-gate verdicts.
- `flake_ledger.py` — why a gate's verdict may not be reusable even when keyed identically.
- `scripts/fastcycle/gates/gate_audit.py` — the proof that a gate can FAIL at all, which a KILL record relies on.

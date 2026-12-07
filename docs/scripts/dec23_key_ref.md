# dec23_key_ref.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T12:45:05Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [⚠ Not the copy the test loads](#-not-the-copy-the-test-loads)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Envelope contract](#envelope-contract)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`dec23_key_ref.py` is an **independent, from-scratch reference implementation** of the DEC-23
mutation-reuse cache-key formula. It is an *oracle*, not a product tool: nothing in the build, the
gates or the test harness calls **this copy**.

Its purpose is to let `scripts/fastcycle/tests/test_mutation_reuse_red.sh` prove — before any claim is
made about `scripts/fastcycle/gates/mutation_reuse.py` (the real implementation) — that the fixtures
under `tests/fixtures/mutation_reuse/` genuinely encode the HIT/MISS scenarios their `README` and
`expected` files claim. That is the §11.4.245 oracle-independence discipline: the expected value must
come from an implementation that shares no code with the thing under test. This file was written to
implement the formula from the specification alone, precisely so that a bug in the real tool cannot
also appear in its own oracle.

DEC-23 re-executes a paired mutation only when a four-component key changes:

```text
hash( patch || target gate script || observed inputs || tool versions )
```

## ⚠ Not the copy the test loads

There are **two divergent copies** of this file in the tree:

| Path | Role |
| --- | --- |
| `scripts/fastcycle/lib/dec23_key_ref.py` | **this file** — never loaded by anything |
| `scripts/fastcycle/tests/lib/dec23_key_ref.py` | the copy `test_mutation_reuse_red.sh` actually runs |

This is a tracked, known defect, not an accident of this guide: see `docs/Issues.md` **CON-091**
("two orphan reference copies under `scripts/fastcycle/lib/` diverge from the copies the test uses
(awaiting operator decision O2)"), status `Operator-blocked`, type `Task`. The divergence is
behavioural, not cosmetic — for fixture `mr_good_killed_reuse/put_envelope.json` the used copy prints
`dc6819b0…` while this copy prints `4b6e4fc0…`, because this copy hashes canonical JSON whereas the
used copy and the real product tool (`gates/mutation_reuse.py`) join fields with `U+001F`.

**Do not build against this copy, and do not delete it before the operator decides** (§11.4.122 —
investigate before removing; §11.4.124). If you are looking for the oracle the tests use, read
`tests/lib/dec23_key_ref.py`.

## Prerequisites

- `python3` (stdlib only: `hashlib`, `json`, `sys`).
- A JSON **envelope** file as a positional argument.
- No environment variables are read.

## Usage examples

As a CLI — note that this is exactly how a test *would* drive an oracle:

```bash
# prints the 64-hex DEC-23 key for an envelope
python3 scripts/fastcycle/lib/dec23_key_ref.py \
  scripts/fastcycle/tests/fixtures/mutation_reuse/put_envelope.json

# no argument → usage on stderr, exit 2
python3 scripts/fastcycle/lib/dec23_key_ref.py

# missing/unreadable file, or an envelope missing a required field → exit 1
python3 scripts/fastcycle/lib/dec23_key_ref.py /nonexistent.json
```

As a library:

```python
from dec23_key_ref import build_key
key = build_key(envelope_dict)   # -> 64-char hex string
```

## Envelope contract

Required, and **inside** the key:

| Field | Type | Notes |
| --- | --- | --- |
| `patch_sha256` | hex64 string | The paired mutation's patch digest. |
| `gate_script_sha256` | hex64 string | The **target** gate script's digest. |
| `observed_inputs` | array of objects | Each `{"path": str, "sha256": hex64}`. `recorded_mtime` is **optional and ignored** — an mtime inside the key would make a cache miss on every touch. |
| `tool_versions` | object | `{"<tool>": "<version>"}`. |

Bookkeeping fields that are deliberately **outside** the key (changing them must not invalidate a
cache entry): `verdict`, `mutation_id`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Key printed on stdout. |
| `1` | Unreadable file, malformed JSON, or a missing/wrong-typed envelope field (`OSError`, `KeyError`, `TypeError`, `json.JSONDecodeError`). The message is prefixed `dec23_key_ref.py:` on stderr. |
| `2` | Wrong argument count. Usage: `dec23_key_ref.py <envelope.json>`. |

## Edge cases

- **`recorded_mtime` present.** Accepted and ignored. Two envelopes differing only in mtime produce
  the same key — this is asserted by the RED test's own control needle.
- **`tool_versions` key order.** Must not affect the key. The test explicitly reorders the object and
  fails if the key changes; that is the check that catches non-semantic JSON ordering leaking into a
  hash.
- **`verdict` / `mutation_id` changed.** Key unchanged, by design.
- **Extra unknown fields.** Not rejected; they are simply not part of the key.
- **This copy vs. the used copy.** Different hash for the same input (see the warning above). A
  fixture expectation generated by one copy will not match the other — which is the reason this is
  tracked as CON-091.

## Internal behaviour

1. Reads `argv[1]` as a path and loads it as JSON.
2. Extracts the four key components in a fixed order.
3. Serialises each component deterministically and concatenates them.
4. Returns / prints `sha256(...)` as lowercase hex.

## Related scripts

- `scripts/fastcycle/tests/lib/dec23_key_ref.py` — **the copy actually used** by the RED test.
- `scripts/fastcycle/tests/test_mutation_reuse_red.sh` — the only consumer of this oracle family
  (it resolves `$HERE/lib/dec23_key_ref.py`, i.e. the `tests/lib/` copy). It also asserts as a
  control needle that `gates/mutation_reuse.py` does **not** import this module.
- `scripts/fastcycle/gates/mutation_reuse.py` — the real DEC-23 implementation this oracle validates.
- `scripts/fastcycle/lib/tce_normalize_ref.py` — the sibling oracle for the trivial-equivalence half.
- `scripts/fastcycle/tests/fixtures/mutation_reuse/README.md` — the fixtures and their expected
  HIT/MISS outcomes.
- `docs/Issues.md` CON-091 — the tracked orphan-copy divergence.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/lib/dec23_key_ref.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/lib/dec23_key_ref.py` with no argument → usage on stderr, exit
`2`. The unused-copy claim is corroborated by `grep -rn 'fastcycle/lib/dec23_key_ref'`: the only hits
outside documentation are a hash row in `progressive/evidence/PREFLIGHT_MANIFEST.json` and the CON-091
tracker entries — no script loads it.

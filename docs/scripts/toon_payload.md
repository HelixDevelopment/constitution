# toon_payload.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T23:24:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/toon/toon_payload.py` encodes an in-process value as **TOON** (Token-Oriented Object Notation,
spec 4.4) so a prompt can carry the same structured data in fewer input tokens, with a **lossless
guarantee** and a **JSON fallback**.

TOON is a **prompt-side data representation, not a transport encoding**. No provider API accepts it as a
request body; every request we send is still JSON. The module therefore replaces nothing on the wire —
it is an opt-in helper for the text a caller embeds *inside* a prompt (a table of findings, a slice of
the tracker, a decision payload).

The guarantee is narrow and testable:

* `to_toon(value)` returns TOON whose decode is **exactly** `value` (verified before returning), or
  raises `ToonUnsupportedError` with a machine-readable `code` and a `path` locating the offender.
* `encode_for_prompt(value)` **never raises for a shape problem**: it falls back to compact JSON, keeps
  the caller's work moving, and records *why* in the returned `Encoded` record.

We consume the **official** implementation by reference — `toon-format` (MIT, PyPI,
<https://github.com/toon-format/toon-python>) — and never re-implement the format (§11.4.74). When that
library is absent the module degrades to JSON and reports `reason = "toon_unavailable"` instead of
failing the caller (§11.4.291).

## Prerequisites

* Python 3.10+.
* `pip install toon-format` — the official implementation (zero runtime dependencies, MIT). Without it the
  module still works, but every call takes the JSON path and says so.
* Nothing else: no network, no credentials, no files.

## Usage examples

Library use, the ordinary path:

```python
from toon_payload import encode_for_prompt

rec = encode_for_prompt({"rows": [{"id": 1, "name": "a,b"}, {"id": 2, "name": "c"}]})
rec.fmt            # "toon"
rec.text           # 'rows[2]{id,name}:\n  1,"a,b"\n  2,c'
rec.reason         # ""      -- no fallback
```

Measured choice: pass the caller's real tokenizer and the module picks whichever encoding is smaller on
that actual payload, so the decision is measured rather than assumed (§11.4.6):

```python
import tiktoken
enc = tiktoken.get_encoding("cl100k_base")
rec = encode_for_prompt(payload, token_counter=lambda s: len(enc.encode(s)))
rec.fmt, rec.tokens     # ("toon", 7459) -- or ("json", N) with reason "toon_not_smaller"
```

Graceful degradation: a shape the gate refuses still yields a usable body:

```python
rec = encode_for_prompt({"rows": [...], "cursor": (1, 2)})   # tuple is not the JSON data model
rec.fmt, rec.reason, rec.refusal    # ("json", "unsupported_shape", "unsupported_type")
```

Refusal when there is genuinely nothing lossless to send (a NaN cannot become valid JSON either):

```python
from toon_payload import ToonUnsupportedError
try:
    encode_for_prompt({"v": float("nan")})
except ToonUnsupportedError as exc:
    exc.code    # "non_finite_number"  -- TOON would have silently turned it into null
    exc.path    # "$.v"
```

CLI:

```bash
scripts/toon/toon_payload.py encode --in payload.json --out payload.toon   # FORMAT: toon | json <reason>
scripts/toon/toon_payload.py decode --in payload.toon --out back.json      # VERDICT: PASS
scripts/toon/toon_payload.py check  --in payload.json                      # VERDICT: PASS round-trip
scripts/toon/toon_payload.py selftest                                      # VERDICT: PASS selftest
```

Exit codes: `0` pass, `1` fail (decode error or round-trip mismatch), `2` usage error or a refusal
(`VERDICT: REFUSED <code>`).

## Edge cases

* **NaN / ±Infinity** — refused (`non_finite_number`). TOON's host-type normalisation (spec §3) maps
  them to `null`, i.e. a silent value change; and strict JSON cannot carry them either, so the caller
  must handle them, not the serializer.
* **Unpaired surrogates** — refused (`unpaired_surrogate`) in values *and* keys; they are not
  representable as UTF-8 and would corrupt any log or file the text reaches.
* **Non-string dict keys** — refused (`non_string_key`): JSON/TOON would silently rename `1` to `"1"`.
* **Tuples, sets, `bytes`, `Decimal`, `datetime`, arbitrary objects** — refused (`unsupported_type`).
  A tuple degrades to JSON (which renders it as an array, what `json.dumps` would have sent anyway); the
  rest have no JSON encoding at all, so the refusal escapes with the fallback failure named.
* **Whitespace-only and delimiter-bearing strings** — quoted and escaped by the encoder; they round-trip
  exactly. See `tests/toon/test_security.py`, which asserts this for every delimiter.
* **Key order inside uniform rows** — TOON reorders columns to the header's field order (spec §2/§9.3).
  Python dict equality is order-insensitive, so the data is identical; a caller that depends on *emitting*
  key order should compare text, not dicts.
* **A broken token counter** — never breaks the prompt: the module keeps TOON, reports `tokens = None`,
  and writes one line to stderr rather than pretending it measured a saving it did not.

## Internal behaviour

1. `_guard` walks the value and refuses anything outside the JSON data model **before** encoding, so
   TOON's own coercion can never silently change data.
2. `to_toon` calls `toon_format.dumps`, then **decodes it back** and compares (defence in depth against a
   future encoder regression). Measured 2026-12-04: the official encoder is lossless on every shape in the
   suite's probe space, so the check never changes an output today — it is retained as a tripwire, and the
   mutation driver records that honestly (`tests/toon/test_mutation.py`, mutant M12, EQUIVALENT + probe).
3. `encode_for_prompt` degrades only when the identical `json.dumps` call the caller would have made
   succeeds and is valid UTF-8; otherwise the refusal escapes, so no corrupt payload is ever handed back.
4. Delimiter is a header declaration (spec §11.1): `comma` (default), `tab`, `pipe`. Measured on this
   repository's payloads with cl100k/o200k, **comma wins on 7 of 8** payloads — the official README's
   "tabs often tokenize better" is tokenizer-dependent, so it is a measured choice here, not a default.

Determinism (§11.4.50): the same value yields byte-identical text, within a run and across processes with
different `PYTHONHASHSEED` values (`tests/toon/test_determinism.py`).

## Related scripts

* `scripts/toon/measure_toon_savings.py` — the JSON-vs-TOON measurement harness (real payloads, real
  tokenizer). Guide: [measure_toon_savings.md](measure_toon_savings.md).
* `scripts/toon/toon_measure_corpus.json` — consumer-owned corpus DATA for that harness.
* `tests/toon/run_all.sh` — every TOON suite in one command. Guide:
  [run_all_toon_tests.md](run_all_toon_tests.md).
* `docs/qa/toon_evaluation_2026-12-04/README.md` — the evaluation record: measurements, licence, verdict.

## Last verified

2026-12-04 — `tests/toon/run_all.sh` reports `run_all: PASS 7/7 classes` (2,218 assertions, 12 mutants
with 11 killed and 1 measured equivalent) against `toon-format` 1.2.0.

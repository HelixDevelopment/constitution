# scripts/toon — TOON prompt-payload component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/toon/` supports using TOON (Token-Oriented Object Notation) inside prompts, where fewer input tokens
mean a cheaper request. TOON here is prompt-side only: every provider API still receives JSON on the wire.
`toon_payload.py` is an encoder around the official `toon-format` package, imported by reference and never
re-implemented (§11.4.74). `measure_toon_savings.py` measures whether TOON actually saves tokens on this
repository's own payloads.

## Entry points

| File | Role |
| --- | --- |
| `toon_payload.py` | library and CLI ([guide](toon_payload.md)) |
| `measure_toon_savings.py` | JSON-versus-TOON token measurement ([guide](measure_toon_savings.md)) |
| `toon_measure_corpus.json` | the payload corpus, consumer-owned data |

## Usage

```bash
scripts/toon/toon_payload.py encode --in payload.json [--out FILE] [--delimiter comma|tab|pipe] [--format auto|toon|json]
scripts/toon/toon_payload.py decode --in payload.toon [--out out.json]
scripts/toon/toon_payload.py check --in payload.json [--delimiter comma|tab|pipe]
scripts/toon/toon_payload.py selftest
scripts/toon/measure_toon_savings.py [--corpus FILE] [--repo ROOT] [--tokenizer cl100k_base|o200k_base] \
    [--json-out FILE] [--iterations N] [--quiet]
```

In code: `to_toon(obj)` returns TOON that decodes to exactly `obj` or raises `ToonUnsupportedError` with a reason
code; `encode_for_prompt(obj)` falls back to compact JSON and records the reason (for example
`toon_unavailable` when the package is absent).

## Inputs and outputs

- `toon_payload.py`: any value in the JSON data model with string keys. The library is deterministic and has no side
  effects beyond process memory; the CLI writes a file only when `--out` names one (default stdout). Exit 0 PASS, 1 FAIL, 2 usage error or unsupported input.
- `measure_toon_savings.py`: the corpus and the files it names. Output is a Markdown table plus a verdict line,
  and `--json-out` writes the same figures. Exit 0 all payloads measured and round-tripped, 1 a payload failed to
  load or round-trip, 2 environment error. It needs `tiktoken`.

## Tests

`tests/toon/` holds `test_unit.py`, `test_property.py`, `test_integration.py`, `test_determinism.py`,
`test_security.py`, `test_perf.py`, `test_mutation.py` (heavy tier) and `run_all.sh`, the whole-directory
entry in `config/full_suite_manifest.tsv`.

## Honest limits

- Token counts use an OpenAI BPE as a common yardstick applied to both encodings; they are relative figures and
  are not any vendor's billing count.
- Only the JSON data model is accepted; anything else is refused rather than guessed.
- The saving depends on payload shape; the evaluation record is `docs/qa/toon_evaluation_2026-12-04/README.md`.
  This guide did not re-run it.

## Related guides

- [toon_payload](toon_payload.md), [measure_toon_savings](measure_toon_savings.md), [Script guides index](README.md)

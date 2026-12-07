# measure_toon_savings.py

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

`scripts/toon/measure_toon_savings.py` answers the only question that decides whether TOON deserves a
dependency: **does it spend fewer tokens than compact JSON on the payloads we actually build?** It
measures this repository's own artefacts with a real BPE tokenizer and reports per-payload and weighted
totals, so the answer is a captured number rather than a quoted vendor chart (§11.4.6, §11.4.289).

Every encoding is round-trip verified before its count is allowed into the table: a token count of a
lossy encoding is not a saving (§11.4.201). Each count is taken three times and must be byte-identical
(§11.4.50), and the same discipline is applied to the JSON baselines so a measured saving cannot be
run-to-run noise.

## Prerequisites

* Python 3.10+ with `tiktoken` (`pip install tiktoken`) — a real tokenizer is mandatory. The harness
  exits 2 rather than estimating with a bytes-per-token heuristic.
* The official `toon-format` library (via `toon_payload.py`).
* The corpus file and the payloads it names (default: `scripts/toon/toon_measure_corpus.json`).

## Usage examples

```bash
# default: every payload, cl100k_base, 3 determinism repeats
scripts/toon/measure_toon_savings.py

# cross-check a second tokenizer (the numbers must agree in direction, or the result is a tokenizer artefact)
scripts/toon/measure_toon_savings.py --tokenizer o200k_base

# capture machine-readable evidence for a QA record
scripts/toon/measure_toon_savings.py --json-out evidence/token_measurement_cl100k.json \
  > evidence/table_cl100k.md

# a consuming project measures ITS payloads by editing the corpus, never this code
scripts/toon/measure_toon_savings.py --corpus my-project/corpus.json --repo /path/to/project
```

Exit codes: `0` every payload measured and round-tripped, `1` a payload failed to load or failed its
round-trip, `2` environment error (missing corpus, missing tokenizer, missing payload file).

## Edge cases

* **A missing payload file** is an error naming the file, never a silently skipped row: a table with
  fewer rows than the corpus is a lie about coverage.
* **A payload that fails its round-trip** aborts with `1` and the payload name; it is never scored.
* **`--iterations 1`** is accepted but weakens the determinism claim, which the run line then reports.
* **A single payload dominating the total** is why the table shows per-payload rows first: the weighted
  total alone would hide that a 1,311-row ledger carries the result while small nested payloads lose
  (measured 2026-12-04: the two losing payloads are the 8-row prose table and the nested config).
* **Tokenizer honesty**: cl100k/o200k are OpenAI BPEs used as a stable common yardstick applied
  identically to both encodings, so the *relative* saving is meaningful even where a non-OpenAI model's
  absolute count would differ. Absolute numbers are never presented as a vendor's billing figure.

## Internal behaviour

1. The corpus (consumer DATA, §11.4.35) is loaded and every payload resolved:
   `jsonl` (array of records, optional `limit`), `json` (one document), `sqlite` (a query, optional
   `group_by` to build the keyed-uniform shape).
2. Baselines are produced twice and compared byte for byte; each is counted.
3. For each of the three spec delimiters the TOON text is produced `--iterations` times, required to be
   identical, decoded, and required to equal the input — then counted.
4. The smallest TOON count wins the row; savings are computed against compact and indented JSON.
5. A Markdown table plus a `VERDICT:` line is printed; `--json-out` writes the same numbers as captured
   evidence (§11.4.69).

Read-only on the repository: no payload is modified, nothing is written unless `--json-out` is given.

## Related scripts

* `scripts/toon/toon_payload.py` — the module under measurement.
  Guide: [toon_payload.md](toon_payload.md).
* `scripts/toon/toon_measure_corpus.json` — the payload corpus (edit this for another project).
* `tests/toon/test_perf.py` — the bounded performance assertions (a different question: is encoding cheap
  enough next to the request it feeds).
* `docs/qa/toon_evaluation_2026-12-04/README.md` — the captured measurement tables and the verdict.

## Last verified

2026-12-04 — cl100k_base and o200k_base both report `VERDICT: PASS`, 6 of 8 payloads smaller, weighted
saving 25.9% / 26.1% against compact JSON and 46.0% / 45.7% against indented JSON.

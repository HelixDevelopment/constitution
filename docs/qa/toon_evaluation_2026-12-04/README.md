# TOON evaluation — prompt-payload token savings (CON-645)

**Revision:** 2
**Last modified:** 2026-12-04T23:24:21Z

## Verdict

**ADOPT — for prompt-side payloads only, opt-in, never on the wire.**

TOON is smaller than compact JSON on **6 of 8** payloads this repository actually produces, by a
weighted **25.9%** (cl100k_base) / **26.1%** (o200k_base). It is *larger* on the 8-row prose table
(−5.1%) and on the nested MCP config (−3.2%), which is the honest boundary: TOON wins where rows are
uniform, and loses on small, deeply nested or non-uniform documents — exactly as the format's own
documentation warns. It is therefore wired as an **opt-in helper for building prompt payloads**
(`scripts/toon/toon_payload.py`) with a lossless guarantee and a JSON fallback, and **no transport
encoding anywhere was changed**: every provider request is still JSON.

## What TOON actually is (with sources read)

Read on 2026-12-04 from the upstream repositories (cloned, not quoted second-hand):

* `toon-format/toon` @ `604e4999` (2026-12-01), MIT, npm `@toon-format/toon` v4.4.0 — the TypeScript
  reference implementation and the authoritative `README.md` (810 lines) used for the claims below.
* `toon-format/spec` — `SPEC.md`, 1,163 lines, the normative specification (version 4.4).
* `toon-format/toon-python` @ release 1.2.0 (2026-10-18), MIT, PyPI `toon-format`, Python ≥3.10, **zero
  runtime dependencies** — the OFFICIAL Python implementation we consume by reference.

What it is: **a compact, human-readable encoding of the JSON data model** — indentation for nested
objects, CSV-style tabular forms for uniform rows — designed for text a model reads. It is a *lossless
representation of JSON*, not a superset or a replacement: the data model is identical, the syntax is
smaller. Root and per-value forms are selected by shape (inline / list / tabular / keyed-tabular), and
headers declare `[N]` (length) and `{fields}` (schema), which act as parse guardrails. File extension
`.toon`, provisional media type `text/toon`. Licence: **MIT** (all three repositories).

Stability: the spec says the format "is stable, but also an idea in progress"; the implementation is
versioned and conformance-tested against the official fixtures. Two risks recorded honestly: it is
young (v4.x, 2025–present) and it is *not* a vendor standard.

## Does any provider accept it on the wire?

**No.** Nothing in the TOON documentation, the spec, or any provider's API describes TOON as a request
body encoding; the format's own framing is a **translation layer for LLM input** — "Keep working with
dictionaries and lists in your code, and encode them as TOON only where a model reads them". Every
provider API we call (Anthropic, OpenAI, Gemini, OpenRouter hosts) takes JSON. The honest scope is
therefore *inside our prompts*: we serialise internal structured data as TOON so the request carries
fewer input tokens. That is the only claim made anywhere in this record.

## Measurements (the actual table)

`scripts/toon/measure_toon_savings.py`, corpus `scripts/toon/toon_measure_corpus.json`, tokenizer
`tiktoken` **cl100k_base**, 3 determinism repeats per encoding, every encoding round-trip verified
before scoring. Best of the three spec delimiters is shown per row.

| payload | shape | rows | JSON compact | JSON pretty | TOON (best) | best delim | vs JSON compact | vs JSON pretty |
| --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| `findings_ledger_full` | array of uniform objects | 1311 | 100,575 | 141,215 | 71,011 | comma | **+29.4%** | +49.7% |
| `findings_ledger_100` | array of uniform objects | 100 | 9,734 | 12,833 | 7,459 | comma | **+23.4%** | +41.9% |
| `findings_ledger_10` | array of uniform objects | 10 | 854 | 1,163 | 649 | comma | **+24.0%** | +44.2% |
| `discovery_channel` | 8 wide rows, prose fields | 8 | 915 | 1,155 | 962 | tab | **−5.1%** | +16.7% |
| `netgate_controls` | rows embedding shell scripts | 274 | 20,406 | 25,608 | 18,226 | comma | **+10.7%** | +28.8% |
| `workable_items_60` | tracker rows | 60 | 6,120 | 8,279 | 4,283 | comma | **+30.0%** | +48.3% |
| `workable_items_by_type` | keyed-uniform tables | 3 | 223 | 431 | 169 | comma | **+24.2%** | +60.8% |
| `jev_mcp_template` | nested, non-uniform config | 2 | 341 | 389 | 352 | comma | **−3.2%** | +9.5% |
| **TOTAL (weighted)** | — | 1,768 | **139,168** | 191,073 | **103,111** | — | **+25.9%** | **+46.0%** |

Cross-check with **o200k_base** (same corpus, same method): aggregate **+26.1%** vs compact, losses on
the same two payloads (−4.2%, −3.0%). Two independent tokenizers agreeing in direction is the evidence
that the saving is a property of the payloads, not of one tokenizer's vocabulary.

Raw artefacts (machine output, unedited):

* `evidence/table_cl100k.md`, `evidence/token_measurement_cl100k.json`, `evidence/log_cl100k.txt`
* `evidence/table_o200k.md`, `evidence/token_measurement_o200k.json`, `evidence/log_o200k.txt`

### What the numbers mean, and what they do not

* **Delimiter is tokenizer-dependent**: comma wins on 7 of 8 payloads here, while the upstream README
  claims tabs often tokenize better. We default to comma because it is measured on our data, and let the
  caller pass `tab`/`pipe`.
* **One payload dominates the aggregate**: the 1,311-row ledger is most of the total. The per-row view is
  the honest one, which is why the table lists every payload rather than only the total.
* **The gain does not come from JSON being pretty-printed**: the realistic baseline is *compact* JSON
  (that is what a caller would `json.dumps`). Against indented JSON the saving is ~46%, but nobody should
  ship indented JSON into a prompt and call that a TOON win.
* **Tokenizer caveat**: cl100k/o200k are OpenAI BPEs. The models we prompt span several vendors, and no
  public tokenizer reproduces every vendor's count exactly. Using ONE tokenizer for both encodings makes
  the relative saving valid; the absolute token counts are not a billing figure for any specific model.
* **Prompt-cache interaction is unmeasured** (see Open items).

## Test results

`tests/toon/run_all.sh` (2026-12-04) — `run_all: PASS 7/7 classes`:

| class | result |
| --- | --- |
| unit | PASS 185 FAIL 0 |
| property / fuzz (400 seeded structures) | PASS 1601 FAIL 0 |
| security (escaping, impersonation, count integrity) | PASS 366 FAIL 0 |
| determinism (N=3 within-run + 3 processes × distinct `PYTHONHASHSEED`) | PASS 33 FAIL 0 |
| integration (real ledger + tracker + CLI end-to-end) | PASS 28 FAIL 0 |
| performance (1311 rows encode+verify 89 ms; decode 137 ms; budget 5000 ms) | PASS 5 FAIL 0 |
| paired mutation (§1.1) | PASS 12 FAIL 0 of 12 — 11 mutants killed, 1 measured EQUIVALENT (`EQUIVALENCE: PROVEN over 204 values`) |

Evidence class (§11.4.226/§11.4.289): the tests run the **real** official encoder over **real**
repository payloads and the **real** CLI end to end; the only double is a character-count stand-in used
to prove that `encode_for_prompt` honours a supplied counter (documented in `test_unit.py`, unit class,
and it never stands in for the real measurement). **No live model request was made** — no provider
credentials were available in this run — so no claim of end-to-end LLM behaviour is made here; that is
the honest gap (§11.4.3 SKIP-with-reason `credentials_absent`), tracked below.

## Licence and dependency posture

`toon-format` (PyPI) / `toon-format/toon-python`: **MIT**, zero runtime dependencies, Python ≥3.10,
imported **by reference** (§11.4.74 — we do not re-implement the format). It is an *optional* dependency:
when absent, `toon_payload.py` degrades to JSON with `reason = "toon_unavailable"` and the caller is
unaffected, so no build or runtime path becomes hard-dependent on it.

Two residual risks, stated rather than buried: the format is young (v4.x, spec self-described as "an idea
in progress"), and consuming it means a small third-party surface in the prompt-building path. Both are
mitigated by the fallback and by the round-trip gate, not eliminated.

## Open items (not claimed done)

1. **No live LLM request** exercised a TOON payload end to end (no credentials); the accuracy question
   ("does a model read our TOON table as well as our JSON?") is therefore unmeasured for OUR data. The
   upstream benchmark (244 retrieval questions over 4 models: TOON 72.2% vs JSON 71.4%, ~42.6% fewer
   tokens) is cited as upstream evidence, not as ours.
2. **Prompt-cache interaction**: Anthropic-style prompt caching keys on exact prefixes. Switching a stable
   block from JSON to TOON changes that prefix once, which is fine, but a per-call decision that flips
   between TOON and JSON could defeat cache hits. Unmeasured; a caller should pin the format per block.
3. **No caller is wired yet**: the module is an opt-in library plus a CLI. The evaluation harness
   (`measure_toon_savings.py`, `tests/toon/`) is its first real consumer. Wiring a production prompt
   builder is a follow-up decision, not part of this record.
4. **Not added to the pre-build sweep**: the suites run from `tests/toon/run_all.sh`; registering them in
   `scripts/pre_build_verification.sh` is untracked follow-up work (no gate name is minted here).

## Reproducing this record

```bash
pip install toon-format tiktoken
scripts/toon/measure_toon_savings.py --tokenizer cl100k_base
scripts/toon/measure_toon_savings.py --tokenizer o200k_base
tests/toon/run_all.sh
```

Roadmap item: **CON-645**. Module guide: `docs/scripts/toon_payload.md`. Harness guide:
`docs/scripts/measure_toon_savings.md`. Suite guide: `docs/scripts/run_all_toon_tests.md`.

## Measured token tables

- [cl100k_base counts](evidence/table_cl100k.md)
- [o200k_base counts](evidence/table_o200k.md)

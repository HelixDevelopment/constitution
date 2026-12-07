# catalog-engine/validators/validate_catalog.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Self-validation of the catalog **DERIVER** (§11.4.107(10) / §11.4.138). It runs the parser on **both** bundled golden
fixtures and asserts the two opposite outcomes:

| fixture | asserted result |
| --- | --- |
| `golden_good` | `bluff_proofed=True` **and** `physical_evidence=True` |
| `golden_bad` | `bluff_proofed=False` **and** `physical_evidence=False` |

If the deriver reports the golden-**bad** fixture as bluff-proofed, then the deriver is itself a bluff instrument and
this validator FAILs with a non-zero exit.

This is the self-validating-oracle pattern: an instrument that passes its golden-bad fixture is not evidence of
anything, because a broken instrument and a clean corpus return the same confident answer.

## Prerequisites
- `python3` (stdlib only).
- The bundled `fixtures/` directory beside the engine (`scripts/catalog-engine/fixtures/`), which supplies
  `golden_good_test.sh` and `golden_bad_test.sh`. It imports `lib/parse_shell.py`.
- **No input arguments** — the fixtures are bundled, so the validator is hermetic and can run on any checkout.

## Usage examples
```bash
python3 scripts/catalog-engine/validators/validate_catalog.py
# VERDICT: GREEN — deriver is not bluffing
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | every assertion passed — the deriver is not bluffing |
| non-zero | at least one assertion FAILed (either direction), or the fixtures/parser could not be loaded |

## Edge cases
- **Both directions matter.** An assertion set that only checked the golden-good would pass a deriver that marks
  *everything* bluff-proofed; an assertion set that only checked the golden-bad would pass one that marks nothing.
  The two fixtures together are what pin the instrument.
- **The `feature_class` assertion is part of the oracle.** The golden-bad run asserts `bad.feature_class is None`, so a
  deriver that fabricates a taxonomy class for a fixture that carries none is caught here rather than in a consumer's
  catalog.
- **The fixtures are the parser's contract, so changing them changes the oracle.** Editing `golden_bad_test.sh` to
  look more like the good fixture silently weakens the validator; the §1.1 mutation for this pair is the change that
  makes the deriver pass its golden-bad.
- **This validates the DERIVER, not the catalog.** It proves the derivation logic distinguishes bluff-proofed from
  not; it says nothing about whether a *project's* test corpus is adequate.
- **A missing or unreadable fixture is a load failure, not a PASS** — the pattern the whole catalog-engine suite
  follows.

## Internal behaviour
1. Import `lib/parse_shell.py` from the sibling tree.
2. Parse `fixtures/golden_good_test.sh`, print a `[PASS]`/`[FAIL]` line per assertion
   (`good.bluff_proofed`, `good.physical_evidence`, `good.feature_class == audio_output`).
3. Parse `fixtures/golden_bad_test.sh`, print one line per assertion
   (`bad.bluff_proofed is False`, `bad.physical_evidence is False`, `bad.feature_class is None`).
4. Print `VERDICT: GREEN — deriver is not bluffing` and exit `0`, or a failing verdict and a non-zero exit.

## Related scripts
- `scripts/catalog-engine/lib/parse_shell.py` — the module under validation.
- `scripts/catalog-engine/fixtures/golden_good_test.sh`, `fixtures/golden_bad_test.sh` — the two fixtures (excluded
  from the §11.4.18 script-docs census by the fixtures fence, which is why neither has its own guide).
- `scripts/catalog-engine/generate_catalog.py` — the engine whose derivation this validates.
- `Constitution.md` §11.4.107(10), §11.4.138, §11.4.201.

## Last verified
2026-12-05T09:00:00Z — `python3 scripts/catalog-engine/validators/validate_catalog.py` → exit `0`, with
`[PASS] good.feature_class == audio_output`, `[PASS] bad.bluff_proofed is False`,
`[PASS] bad.physical_evidence is False`, `[PASS] bad.feature_class is None`, and
`VERDICT: GREEN — deriver is not bluffing`.

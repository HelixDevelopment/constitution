# review_translation.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/translation/review_translation.py` (a CLI; Python 3, stdlib only — `urllib`, no SDK).

## Overview

An INDEPENDENT per-language translation reviewer. It compares an English source against a translation using a
reviewer model from a DIFFERENT provider than the one that produced the translation (that independence is the
whole point), and emits a strict JSON verdict with per-criterion scores. A missing key or a failed call yields
`verdict=ERROR`, never a fake PASS.

The reviewer is prompted as a native speaker of the target language and judges five things: accuracy/fidelity,
fluency/naturalness, completeness (nothing omitted or invented), correct script and orthography, and whether any
English text was left untranslated (proper nouns, brands, code and URLs may legitimately remain). `PASS`
requires accuracy >= 4 AND fluency >= 4 AND completeness >= 4 AND `script_ok` AND NOT `untranslated_leftovers`.

## Prerequisites

- `python3` (stdlib only).
- An API key for the chosen provider, in the environment: `GROQ_API_KEY`, `OPENROUTER_API_KEY`,
  `MISTRAL_API_KEY`, `ZHIPU_API_KEY` or `COHERE_API_KEY`. Missing → `ERROR`, exit 2.
- Network access to that provider.

## Usage examples

```sh
python3 review_translation.py --src en/post.md --translated ru/post.md --lang ru
python3 review_translation.py --src en/post.md --translated ru/post.md --lang ru --article \
        --provider mistral --out _tests/evidence/translate/review/ru/post.json
REVIEW_PROVIDER=openrouter REVIEW_MODEL=meta-llama/llama-3.3-70b-instruct python3 review_translation.py --src … --translated … --lang ru
```

| Flag | Meaning |
| --- | --- |
| `--src FILE` | English source, required |
| `--translated FILE` | the translation to judge, required |
| `--lang CODE` | target language code; `en ru sr de es fr be zh kk hi ja ko ar fa tr uz az` have display names, anything else is passed through verbatim |
| `--article` | strip YAML frontmatter from BOTH files before reviewing (first `---`-fenced block) |
| `--provider NAME` | `groq` (default, also via `REVIEW_PROVIDER`), `openrouter`, `mistral`, `zhipu`, `cohere`; an unknown name is `ERROR` |
| `--model NAME` | overrides the provider's default model (`REVIEW_MODEL` also works) |
| `--out FILE` | where to write the JSON verdict (parent dirs created) |

## Outputs

A single minified-or-not JSON object on stdout and, with `--out`, in that file:

```json
{"verdict":"PASS|FAIL","accuracy":1-5,"fluency":1-5,"completeness":1-5,
 "script_ok":true, "untranslated_leftovers":false, "issues":["short issue"],
 "_lang":"ru","_provider":"groq","_model":"llama-3.3-70b-versatile","_translated":"…"}
```

The `_`-prefixed keys are added by the script, not by the model.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | `verdict=PASS` |
| 1 | `verdict=FAIL` (a real quality judgement) |
| 2 | `ERROR`: unknown provider, missing API key, every HTTP attempt failed, or the model's answer contained no JSON object |

## Edge cases — what a reader gets wrong

- **`ERROR` is not `FAIL`.** Exit 2 means the review did not happen; exit 1 means it happened and the translation
  was judged inadequate. A pipeline that maps both to "reject" hides reviewer outages as translation defects.
- **Independence is the CALLER's responsibility.** Nothing in this script knows which provider produced the
  translation, so nothing stops you from reviewing groq output with groq — the batch driver's
  `REVIEW_PROVIDER` is the only knob, and it defaults to groq (the same provider the pipeline uses by default).
  Set a different provider deliberately.
- **Both documents are truncated to 12 000 characters** before being sent (`src[:12000]`, `tr[:12000]`). A long
  article is reviewed only in its opening; a defect further down is invisible and still reports PASS.
- **`temperature: 0` is requested**, but providers do not guarantee determinism; the same pair can be judged
  differently across runs.
- **The JSON is extracted with a greedy `re.search(r"\{.*\}", content, re.S)`**; a model answer containing two
  objects, or prose with braces, can yield unparseable text and then `ERROR` (or, worse, the wrong object).
- **`ERROR` with no `--out` only appears on stdout** — a caller that only reads the file will see nothing.
- **`--article` strips frontmatter from both sides**, so a translation whose frontmatter is corrupt is not
  checked on that front at all.
- **`cohere` uses a different response shape** (`message.content[0].text`), handled explicitly; the other four
  use the OpenAI `choices[0].message.content`.
- **Retries**: up to 4 attempts, with backoff on 429/500/502/503/529 and on transport exceptions; other HTTP
  errors break out immediately with the body's first 160 bytes in `error`.

## Side effects

One or more HTTPS API calls (billed), and on `--out` a file write (creating parent directories).

## Internal behaviour

Parse args → read both files (UTF-8) → optional frontmatter strip → resolve provider endpoint, key env var and
model → build the system prompt (native reviewer, strict JSON schema, the PASS thresholds restated) and the user
message (source + translation) → POST with `urllib` and a 120 s timeout, retrying per the table above → extract
the JSON with a regex → merge the `_`-metadata → write `--out` → print → exit by verdict.

## Related scripts

| File | Relation |
| --- | --- |
| [review-translations](review-translations.md) | The batch driver that invokes this per language and aggregates a report |
| [translate-pipeline](translate-pipeline.md) | Produces the translation this reviews |
| [render-articles](render-articles.md) | Renders translated article sources to HTML |

## Last verified

2026-12-04 (source read in full; `--help` executed, output captured in the transcript. No review was run: that
needs a provider key and would be a billed call).

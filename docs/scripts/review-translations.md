# review-translations.md — guide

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

Source: `scripts/translation/review-translations.sh` (a CLI in `scripts/translation/`).

## Overview

Batch driver for the independent translation reviewer: for each translated article under
`<site-root>/_article_src/<lang>/`, it runs `review_translation.py` against the English source of the same slug
and appends one row per article to a Markdown report, then prints a PASS/FAIL/ERROR total.

**This script is NOT portable as written.** Two paths are hardcoded absolute macOS paths from the machine it was
authored on:

- `PY=/Volumes/T7/Projects/vasic/_tools/review_translation.py` — the reviewer it executes;
- `EVID=/Volumes/T7/Projects/vasic/_tests/evidence/translate/review/$site` — where the report and the per-article
  JSON verdicts are written.

On any other host it therefore cannot run at all: `mkdir -p` on the evidence path fails (or, if that path
somehow exists, `python3 "/Volumes/…" ` fails). This contradicts the invocation-directory rule the rest of the
connector follows, and it is recorded here rather than papered over. To use it elsewhere, copy it and repoint
both variables — or invoke `review_translation.py` directly.

## Prerequisites

- `bash`, `python3`.
- The reviewer at `$PY` (see above) and its provider key in the environment (`REVIEW_PROVIDER`, `REVIEW_MODEL`).
- A site tree laid out as `<site-root>/_article_src/<lang>/<slug>.md`, with the English source at
  `_article_src/en/<slug>.md`.

## Usage examples

```sh
REVIEW_PROVIDER=mistral bash review-translations.sh /path/to/site ru sr
```

| Argument | Meaning |
| --- | --- |
| `$1` | site root; required. The report directory is named after its basename (`$(basename "$root")`) |
| `$2…` | one or more language codes; each is globbed as `<root>/_article_src/<lang>/*.md` |

Measured on this host (no macOS volume mounted):

```text
…/review-translations.sh: line 11: 1: site-root required
→ exit 1
```

Note the exit code: the `${1:?}` form aborts the shell with status 1 (a shell expansion failure), not the 2 a
usage error usually gets.

## Outputs

| Path | Content |
| --- | --- |
| `$EVID/REVIEW-REPORT.md` | header naming the reviewer provider, a table `lang, slug, verdict, acc, flu, comp, script, issues`, and a `**Totals: PASS=… FAIL=… ERROR=…**` line |
| `$EVID/<lang>/<slug>.json` | the raw verdict JSON from `review_translation.py` (written only when the reviewer reached an answer) |
| stdout | `REVIEW DONE site=<name> PASS=<n> FAIL=<n> ERROR=<n> -> <REPORT>` |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every article was reviewed and every verdict was PASS |
| 1 | the site root was not given (shell `${1:?}` abort) |

There is **no non-zero exit for FAIL or ERROR verdicts** — the counts are printed and the report records them,
but the process exits 0 unless the root is missing. A gate that trusts this exit code will pass a batch in which
every translation failed review.

## Edge cases — what a reader gets wrong

- **The exit code is not a verdict.** Read `REVIEW DONE …` or parse the report; the totals are the signal.
- **A missing English source is counted as `ERROR(no-en-src)`**, not skipped — a translated file with no source
  is a defect in the tree, and it inflates the ERROR count.
- **A reviewer failure is also `ERROR`:** the JSON parse in the pipeline falls back to `ERROR|||||parse|`, so an
  unreachable provider looks identical to a malformed model answer.
- **`--article` is always passed** to the reviewer, so frontmatter is stripped from both sides.
- **`REVIEW_PROVIDER` is inherited from the environment** (default `groq`) and forwarded explicitly; nothing
  checks it differs from the provider that produced the translation.
- **The report is opened with `>` once and appended with `>>` afterwards**, so a second run overwrites the header
  and table but the JSON files from previous runs remain.
- **`issues` are truncated to 80 characters and `|` is replaced by `/`** so the Markdown table cannot break.
- **The hardcoded paths mean a re-run on a different machine silently writes to a path that does not exist**, and
  the failure appears as `ERROR` rows rather than a startup error.

## Side effects

Creates the (hardcoded) evidence directory tree, writes the report and one JSON per reviewed article, and makes
one billed reviewer API call per article.

## Internal behaviour

Read `$1` as the site root and shift → derive `site`, `EVID`, `REPORT` → write the report header → for each
language, glob the Markdown files → resolve the English source → run `python3 "$PY" --src … --translated … --lang
… --article --out …`, capturing stdout → re-parse that JSON with an inline `python3` one-liner into a
pipe-separated row → append the row and bump one of three counters → write the totals and print the summary.

## Related scripts

| File | Relation |
| --- | --- |
| [review_translation](review_translation.md) | The per-file reviewer this drives |
| [translate-pipeline](translate-pipeline.md) | Produces the translations being reviewed |
| [render-articles](render-articles.md) | Renders the same `_article_src` tree to HTML |

## Last verified

2026-12-04 (source read in full; the no-argument path executed — the output and exit code above are real. The
review loop was NOT run: it requires the hardcoded macOS checker path).

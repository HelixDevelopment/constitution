# render-articles.md — guide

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

Source: `scripts/translation/render-articles.sh` (a CLI in `scripts/translation/`).

## Overview

Renders article Markdown sources into standalone HTML fragments for a site's "Read more" modal. Convention:
sources live in `<site-root>/_article_src/<lang>/*.md` (the leading underscore keeps Jekyll from publishing them)
and the output goes to `<site-root>/articles/<lang>/<slug>.html` (no frontmatter, so it is served verbatim). For
each file it lifts `title`, `repo` and `tech` out of the frontmatter, converts the body with pandoc, and wraps
the result in an `<article class="hx-article">` fragment with a header block.

**It is gated by the constitution-wide formats-export switch.** Markdown → HTML export is disabled by default
(`config/formats_export.conf`, default false; operator order 2026-10-26), so on a default checkout this script
prints a SKIP line and exits 0 without rendering anything.

## Prerequisites

- `pandoc` on `PATH` (missing → exit 1, but only AFTER the export gate, so a disabled gate hides it).
- `bash`, `awk`.
- The source tree `<site-root>/_article_src/<lang>/` must exist; a missing directory prints `skip (no src dir)`
  and continues to the next language.
- `scripts/formats_export_lib.sh` (sourced relative to the script) and a readable `config/formats_export.conf`.

## Usage examples

```sh
DOCS_EXPORT=1 bash render-articles.sh /path/to/site ru sr
bash render-articles.sh /path/to/site en      # on a default checkout: SKIP, exit 0
```

| Argument | Meaning |
| --- | --- |
| `$1` | site root; required (`${1:?site-root required}` aborts with exit 1 when missing) |
| `$2…` | languages; each maps `_article_src/<lang>/` → `articles/<lang>/` |

Measured on this host with the export switch at its default:

```text
[formats-export] SKIP (render-articles): Markdown -> .html/.pdf/.docx export is DISABLED (constitution/config/formats_export.conf default false; operator order 2026-10-26) -- no format sibling is produced, demanded or checked; only .md documents are docs. Enable explicitly: DOCS_EXPORT=1 <command>, or 'enabled=1' in docs/context/doc_export.policy.
→ exit 0
```

## Outputs

`<site-root>/articles/<lang>/<slug>.html` per source, containing the `<article>` wrapper, an `<h1>` from `title`,
an optional `<p class="hx-article-tech">`, an optional repo link paragraph, then pandoc's HTML5 body. One line
per language on stdout: `rendered N fragment(s) -> <out>`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | rendered, OR the export gate is disabled (announced skip), OR nothing to do for that language |
| 1 | the site root was not given (shell abort), or `pandoc` is missing |

## Edge cases — what a reader gets wrong

- **Exit 0 usually means "nothing was rendered"**, because the export gate is off by default. A build that
  assumes fragments exist will find stale or absent files; check for the `[formats-export] SKIP` line.
- **The pandoc body goes through a FIXED temp path** (`/tmp/_art_body.html`). Two concurrent runs (or two
  languages rendered in parallel by different processes) overwrite each other's body, and a crashed run leaves
  the file behind for the next run to inherit if pandoc fails silently.
- **`title`/`repo`/`tech` are extracted with `awk` and NOT HTML-escaped**, so a title containing `&` or `<`
  produces invalid markup; `repo` has surrounding quotes stripped, the others do not.
- **Frontmatter stripping uses the same two-`---` convention as the translator**, so a body containing a bare
  `---` line shifts the split.
- **A missing `_article_src/<lang>` is a `skip`, not an error**, and the loop continues — a typo'd language code
  therefore looks like success.
- **`pandoc` is checked once, after the gate**; a host without pandoc and with the gate disabled exits 0, which
  is a lie about being able to render.

## Side effects

Creates `articles/<lang>/` directories, writes one HTML fragment per source, and writes `/tmp/_art_body.html`
(shared, not cleaned up).

## Internal behaviour

Clear git env vars → source `formats_export_lib.sh` → `formats_export_gate render-articles …` (disabled → exit 0)
→ require pandoc → read `$1` and shift → per language: create the output dir, per `*.md` extract the three
frontmatter fields, pipe the body through `pandoc -f markdown -t html5 -o /tmp/_art_body.html`, then assemble the
wrapper and concatenate the body file.

## Related scripts

| File | Relation |
| --- | --- |
| [translate-pipeline](translate-pipeline.md) | Produces `_article_src/<lang>/` content for this to render |
| [review_translation](review_translation.md) / [review-translations](review-translations.md) | Judge the translated sources |
| `scripts/formats_export_lib.sh` | The export switch this obeys |

## Last verified

2026-12-04 (source read in full; executed with no arguments on this host — the SKIP line above is real, exit 0).
No rendering was performed.

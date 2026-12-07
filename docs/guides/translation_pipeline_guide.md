# Translation Pipeline Guide — translate a file with the HelixTranslate engine, then prove it

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Task-shaped. If you want the reference (every flag, every exit code) read |

## Table of contents

- [Before you start](#before-you-start)
- [Task 1 — translate one plain Markdown file](#task-1-translate-one-plain-markdown-file)
- [Task 2 — translate an article without breaking its frontmatter](#task-2-translate-an-article-without-breaking-its-frontmatter)
- [Task 3 — review the translation with an independent model](#task-3-review-the-translation-with-an-independent-model)
- [Task 4 — review a whole site's translated articles](#task-4-review-a-whole-sites-translated-articles)
- [Task 5 — render translated articles to HTML fragments](#task-5-render-translated-articles-to-html-fragments)
- [What "done" looks like](#what-done-looks-like)

[the manual](../manuals/translation_pipeline_manual.md) instead; if something refused you and you
want to know why, read [the FAQ](../faq/translation_pipeline_faq.md).

This guide assumes you have never run the pipeline before. It takes you from "I have an English
Markdown file" to "I have a translated file whose provenance I can point at".

---

## Before you start

Three things must exist. Check them in this order — each failure has a different fix.

```bash
# 1. the engine (HelixTranslate's unified-translator), built somewhere on this host
ls -l "$HELIX_TRANSLATE_BIN"

# 2. an API credential for the primary provider, present in the environment (name only, never echo the value)
for v in GROQ_API_KEY MISTRAL_API_KEY; do [ -n "${!v}" ] && echo "$v: set" || echo "$v: MISSING"; done

# 3. the file you want to translate
head -3 my-article.md
```

`HELIX_TRANSLATE_BIN` is **required** — the script has no default and exits 2 without it. If the
engine is not built yet, build it from `git@github.com:HelixDevelopment/HelixTranslate.git`; there
is no fallback engine (§11.4.255).

## Task 1 — translate one plain Markdown file

```bash
export HELIX_TRANSLATE_BIN=/path/to/unified-translator
export TRANSLATE_EVIDENCE_DIR="$PWD/_tests/evidence/translate"   # optional; this is the default root

bash scripts/translation/translate-pipeline.sh \
  --in docs/readme-en.md \
  --out docs/readme-ru.md \
  --lang ru
```

The last stdout line tells you who produced it:

```
PROVIDER_USED=groq:llama-3.3-70b-versatile OUT=docs/readme-ru.md
```

**How to verify it worked** — all four, in this order:

1. exit status is 0;
2. the destination exists and is not empty (`test -s docs/readme-ru.md`);
3. the destination is not a copy of the source (`cmp -s docs/readme-en.md docs/readme-ru.md` must
   report a difference) and its head is not English;
4. the run log exists and names the provider:
   `tail -3 _tests/evidence/translate/readme-ru.ru.log` — you want the `engine SUCCESS via …` line
   and the byte count it recorded.

If the destination is missing but the exit status was 0, you did not run this script — check for a
wrapper that swallows the status.

## Task 2 — translate an article without breaking its frontmatter

Articles carry YAML frontmatter whose `slug`, `repo`, `tech` and `title` values are proper nouns,
URLs or language-neutral tags. Use `--article` so those bytes are carried over untouched.

```bash
bash scripts/translation/translate-pipeline.sh \
  --in  site/_article_src/en/why-we-built-this.md \
  --out site/_article_src/ru/why-we-built-this.md \
  --lang ru --article
```

The output is: the source's frontmatter lines, one blank line, the translated body.

**How to verify it worked:**

```bash
# the frontmatter of the two files must be byte-identical
diff <(awk 'NR==1,/^---$/ && NR>1' site/_article_src/en/why-we-built-this.md | head -20) \
     <(awk 'NR==1,/^---$/ && NR>1' site/_article_src/ru/why-we-built-this.md | head -20)
```

and the body must have changed. If the whole file is identical, the engine was not called — look
for a stale destination and a log line that says otherwise.

`--article` requires the first line to be exactly `---`. A file that starts with a comment or a
blank line is refused with exit 3 and nothing is written.

## Task 3 — review the translation with an independent model

Producing a translation is not the same as proving it (§11.4.256). Run the reviewer with a
provider/model **different** from the translator. The translator uses `groq`, so review with
`mistral`:

```bash
export MISTRAL_API_KEY=...            # set by name; never paste the value into a command you log

mkdir -p qa-results/translate-review
python3 scripts/translation/review_translation.py \
  --src docs/readme-en.md \
  --translated docs/readme-ru.md \
  --lang ru \
  --provider mistral \
  --out qa-results/translate-review/readme-ru.json
```

Exit `0` means PASS, `1` means FAIL, `2` means the review could not be performed at all. The JSON
is printed to stdout as well as written:

```json
{"verdict":"PASS","accuracy":5,"fluency":4,"completeness":5,"script_ok":true,
 "untranslated_leftovers":false,"issues":[],"_lang":"ru","_provider":"mistral", ...}
```

**How to verify the review is real, not decorative:**

- `_provider` in the JSON differs from the translator's provider in the translate log;
- `issues` is present (an empty array is a legitimate answer, a missing key is not);
- the exit status matches the verdict (`PASS` ⇒ 0).

A `FAIL` is a finding, not a blocker to retry past: re-run the translation, then re-review. Do not
hand-edit the translated file to make the review pass (§11.4.255 forbids hand translation) and do
not lower the thresholds.

## Task 4 — review a whole site's translated articles

```bash
bash scripts/translation/review-translations.sh site ru sr
```

**Read this before you try it.** The driver as shipped hardcodes two originating-host paths
(`/Volumes/T7/Projects/vasic/...`). On any other host it cannot find the reviewer and reports
errors per file. Two working options:

```bash
# Option A — copy the driver and fix the two variables
sed -e 's#^PY=.*#PY="'"$PWD"'/scripts/translation/review_translation.py"#' \
    -e 's#^EVID=.*#EVID="'"$PWD"'/qa-results/translate-review"#' \
    scripts/translation/review-translations.sh > /tmp/review-site.sh
bash /tmp/review-site.sh site ru sr

# Option B — drive the reviewer yourself, one file at a time (Task 3), in a loop over the tree
```

**How to verify it worked:** open the generated `REVIEW-REPORT.md` and read the totals line,
`**Totals: PASS=<n> FAIL=<n> ERROR=<n>**`. The driver itself always exits 0, so the totals line is
the verdict. `ERROR` counts are not PASSes.

## Task 5 — render translated articles to HTML fragments

```bash
bash scripts/translation/render-articles.sh site ru
```

This is gated by the repository's single formats-export switch. With the switch off (the default)
the script prints a skip notice and exits **0 without writing anything**.

```bash
# see what the switch says
cat config/formats_export.conf 2>/dev/null || echo "(no config — treated as off)"
```

**How to verify it worked:** the files must exist and be non-empty
(`ls -l site/articles/ru/*.html`), not merely "the command was quiet". If they are absent and the
exit status was 0, the switch was off — that is an honest skip, not a failure, and not a success
either.

## What "done" looks like

A translation task is complete when you can answer all four with a file path:

| Question | Evidence |
| --- | --- |
| Was it translated by the mandated engine? | the `PROVIDER_USED=` line and the per-file run log |
| Was the article's identity preserved? | a `diff` of the two frontmatters showing no change |
| Was it reviewed independently? | the reviewer's JSON with a `_provider` that differs from the translator's |
| Did the review pass? | exit 0 and `"verdict":"PASS"` |

Anything less is an un-evidenced translation, which §11.4.255 treats as absent.

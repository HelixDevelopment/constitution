# Translation Pipeline Manual — `scripts/translation/` (engine wiring, modes, exit codes, evidence)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Reference manual for the three scripts and one library in `scripts/translation/`. |

## Table of contents

- [1. What this directory is](#1-what-this-directory-is)
- [2. `translate-pipeline.sh`](#2-translate-pipelinesh)
  - [2.1 Invocation](#21-invocation)
  - [2.2 Modes](#22-modes)
  - [2.3 Languages and scripts](#23-languages-and-scripts)
  - [2.4 Engine and provider routing (closed, not configurable by flag)](#24-engine-and-provider-routing-closed-not-configurable-by-flag)
  - [2.5 Environment](#25-environment)
  - [2.6 Evidence written](#26-evidence-written)
  - [2.7 Exit codes](#27-exit-codes)
  - [2.8 Output contract](#28-output-contract)
- [3. `render-articles.sh`](#3-render-articlessh)
- [4. `review_translation.py`](#4-review_translationpy)
- [5. What this directory does not do](#5-what-this-directory-does-not-do)
- [6. Known limitations, stated rather than hidden](#6-known-limitations-stated-rather-than-hidden)
  - [6.1 `review-translations.sh` is not host-portable as shipped](#61-review-translationssh-is-not-host-portable-as-shipped)
  - [6.2 The directory README cites the wrong anchor](#62-the-directory-readme-cites-the-wrong-anchor)
  - [6.3 Article frontmatter is preserved, not validated](#63-article-frontmatter-is-preserved-not-validated)
- [7. Related documents](#7-related-documents)

Task-shaped instructions live in [the translation guide](../guides/translation_pipeline_guide.md);
the questions operators actually ask are in [the translation FAQ](../faq/translation_pipeline_faq.md).

Authority: §11.4.255 (the mandatory HelixTranslate pipeline), §11.4.256 (the independent
per-language review), §11.4.237 (context-and-spirit review), §11.4.18 (script documentation),
§11.4.35 (consumer data), §11.4.10 (credentials).

---

## 1. What this directory is

Four pieces, three of them runnable:

| File | Role | Runs? |
| --- | --- | --- |
| `translate-pipeline.sh` | Translates one Markdown/plain file with the HelixTranslate `unified-translator` engine; two modes (plain, article). | yes |
| `review-translations.sh` | Driver that walks a site's translated article tree and runs the reviewer for each file, aggregating a report. | yes — **see §6.1: it carries originating-host absolute paths** |
| `render-articles.sh` | Renders translated article Markdown into standalone HTML fragments via `pandoc`. | yes — gated by the formats-export switch |
| `review_translation.py` | The reviewer itself: one source/translation pair → one strict JSON verdict. | yes — called by the driver, or directly |
| `README.md` | The directory's own summary sheet. | no |

There is **no** in-pipeline translation of UI string catalogues, no pluralisation engine and no
glossary mechanism. The pipeline translates Markdown or plain text, one file at a time.

## 2. `translate-pipeline.sh`

### 2.1 Invocation

```
translate-pipeline.sh --in <src.md> --out <dst.md> --lang <ru|sr> [--article]
```

`--help` / `-h` prints the script's own header block and exits 0. Any other unknown argument is
exit 2 (`ERROR: unknown argument: <arg>` on stderr).

### 2.2 Modes

| Mode | Selection | What is translated | What is written |
| --- | --- | --- | --- |
| plain | default | the whole file | the engine's output, verbatim |
| article | `--article` | only the body after the second `---` fence | the original frontmatter lines **byte-identical**, then one blank line, then the translated body |

Article mode exists so that slugs, repository URLs, technology tags, titles and teasers — proper
nouns, URLs and language-neutral values — survive the round trip and links keep resolving. A
translated article is therefore **not** a pure engine output: the head of the file is the source's
own bytes. State that when you cite a translated article as evidence.

### 2.3 Languages and scripts

Only two target languages are wired: `ru` (script `cyrillic`) and `sr` (script `latin`). Every
other value — including a well-formed BCP-47 tag such as `de` or `zh-Hans` — is refused with exit
2 before the engine is called. The reviewer (§4) understands a much wider language set; the
pipeline does not.

### 2.4 Engine and provider routing (closed, not configurable by flag)

| Position | Provider | Model |
| --- | --- | --- |
| primary | `groq` | `llama-3.3-70b-versatile` |
| fallback | `mistral` | `mistral-large-latest` |

Per provider the engine is retried up to 3 times with a linear backoff of 5 s, 10 s and 15 s;
after three failures the next provider is tried. There is **no** configuration surface to change
these values — the variables at the top of the script are the contract, and a fork that changes
them is a §11.4.255 deviation that must be stated in configuration and logged.

### 2.5 Environment

| Variable | Required | Meaning |
| --- | --- | --- |
| `HELIX_TRANSLATE_BIN` | **yes** | Path to the HelixTranslate `unified-translator` binary. The script has **no** machine-specific default: an unset or non-executable value is exit 2. |
| `TRANSLATE_EVIDENCE_DIR` | no | Where the per-run log is appended. Default `<repo-root>/_tests/evidence/translate` (two levels above `scripts/translation/`). |

The directory's `README.md` still describes a `/Volumes/T7/...` default for `HELIX_TRANSLATE_BIN`;
the script itself no longer has one. The script is authoritative — see the FAQ.

### 2.6 Evidence written

One log per (destination basename, language): `<evidence-dir>/<basename-of-out>.<lang>.log`,
appended. Each line is `[<ISO-8601 local time with offset>] <message>`. The log records: the run
header (`in`, `out`, `lang`, `script`, `article`), every engine attempt with provider, model and
attempt number, each failure, the success line carrying the byte count of the produced file and
the provider that produced it, and the final `done` line.

The log is the §11.4.255 accuracy artifact. It records **which provider actually answered**, so a
reviewer can tell a canonical-routing run from a failover run.

### 2.7 Exit codes

| Code | Meaning | Destination written? |
| --- | --- | --- |
| 0 | a real, engine-produced translation | yes |
| 1 | every provider exhausted (6 engine attempts) | **no** |
| 2 | usage or precondition: missing/unknown argument, `--in` not a file, engine not executable, `--lang` not `ru`/`sr` | no |
| 3 | article mode only: no leading `---` fence, or the extracted body is empty | no |

Failure never writes a partial file: the engine output goes to a temporary directory and the
destination is only written after a successful attempt returned a **non-empty** file. A caller can
therefore treat "destination exists" as "the engine produced it". Do not weaken that by
pre-creating the destination.

### 2.8 Output contract

On success the script prints one line to stdout for a driver to capture:

```
PROVIDER_USED=<provider>:<model> OUT=<destination>
```

All progress goes to stderr (via the log tee), so stdout stays machine-readable.

## 3. `render-articles.sh`

```
render-articles.sh <site-root> <lang> [<lang> ...]
```

Sources `<site-root>/_article_src/<lang>/*.md`, writes `<site-root>/articles/<lang>/<slug>.html`.
`title`, `repo` and `tech` are read from the source frontmatter (the `repo` value has surrounding
quotes stripped); a missing `tech` or `repo` simply omits that header line. The body is produced by
`pandoc -f markdown -t html5` and wrapped in `<article class="hx-article">`.

Behavioural facts worth knowing before you rely on it:

- It sources `scripts/formats_export_lib.sh` and calls `formats_export_gate render-articles`. When
  the one formats-export switch is off (the default), the whole render is **announced and skipped
  with exit 0** — no HTML is written and nothing fails. A green exit here is not evidence that
  fragments were produced; check the switch, then check the files.
- `pandoc` is required only after that gate: absent `pandoc` prints `pandoc required` and exits 1.
- A language with no `_article_src/<lang>` directory prints `skip (no src dir): <path>` and
  continues to the next language; it is not an error.
- It writes an intermediate at the fixed path `/tmp/_art_body.html`, so two concurrent runs can
  interleave. Do not run it in parallel against different sites.

## 4. `review_translation.py`

```
review_translation.py --src EN.md --translated FILE.md --lang <code> [--article] \
    [--provider groq|openrouter|mistral|zhipu|cohere] [--model M] [--out path.json]
```

One real API call to the selected provider; no cached answers, no offline mode. The reviewer is
prompted as an independent **native** speaker of the target language and must judge fidelity,
fluency, completeness, correct script/orthography and whether untranslated source text was left
behind (proper nouns, brands, code and URLs may legitimately stay).

| Provider | Endpoint | Credential env var | Default model |
| --- | --- | --- | --- |
| `groq` | `https://api.groq.com/openai/v1/chat/completions` | `GROQ_API_KEY` | `llama-3.3-70b-versatile` |
| `openrouter` | `https://openrouter.ai/api/v1/chat/completions` | `OPENROUTER_API_KEY` | `meta-llama/llama-3.3-70b-instruct` |
| `mistral` | `https://api.mistral.ai/v1/chat/completions` | `MISTRAL_API_KEY` | `mistral-large-latest` |
| `zhipu` | `https://open.bigmodel.cn/api/paas/v4/chat/completions` | `ZHIPU_API_KEY` | `glm-4-flash` |
| `cohere` | `https://api.cohere.com/v2/chat` | `COHERE_API_KEY` | `command-r-plus-08-2024` |

Credential handling: the key is read from the environment by name only. A missing key is
`{"verdict":"ERROR","error":"missing <NAME>"}` with exit 2 — never a fabricated PASS, and never a
printed value.

Request shape: `temperature: 0`, one system message and one user message, each side truncated to
**12 000 characters**. A longer article is reviewed on its prefix only; that is a real limit, not a
formatting detail. Transport errors and HTTP 429/500/502/503/529 are retried up to 4 attempts with
backoff (8 s × attempt for those statuses, 5 s × attempt for other failures); a non-retryable HTTP
status breaks out immediately with `ERROR` and the first 160 bytes of the response body.

Verdict JSON (written to `--out` when given, and always printed):

```json
{"verdict":"PASS|FAIL","accuracy":1-5,"fluency":1-5,"completeness":1-5,
 "script_ok":true,"untranslated_leftovers":false,"issues":["short issue"],
 "_lang":"ru","_provider":"mistral","_model":"mistral-large-latest","_translated":"<path>"}
```

`PASS` is only possible when `accuracy >= 4 AND fluency >= 4 AND completeness >= 4 AND script_ok
AND NOT untranslated_leftovers`. The reviewer enforces that in the prompt; the script trusts the
returned verdict and **does not** re-check the thresholds itself.

Exit codes: `0` PASS · `1` FAIL · `2` ERROR (unknown provider, missing key, transport/HTTP failure,
or unparseable model output).

Independence (§11.4.256) is the caller's obligation: pick a provider/model different from the one
that produced the translation. The script records `_provider` and `_model` in the verdict so the
independence claim is checkable after the fact.

## 5. What this directory does not do

- No `--force`, no `--overwrite` guard, no dry-run: `translate-pipeline.sh` overwrites `--out`.
- No batching, no parallelism, no resumable queue. One file per invocation.
- No language detection and no source language other than English (`SOURCE_LANG="en"`).
- No automatic fallback to any translation source other than the HelixTranslate engine — by design
  (§11.4.255). A missing engine is a hard exit 2, never a passthrough copy of the source.
- No HTML/PDF export of the translated documents; `render-articles.sh` produces HTML **fragments**
  for a modal, not documents.

## 6. Known limitations, stated rather than hidden

### 6.1 `review-translations.sh` is not host-portable as shipped

The driver hardcodes two originating-host paths:

```
PY=/Volumes/T7/Projects/vasic/_tools/review_translation.py
EVID="/Volumes/T7/Projects/vasic/_tests/evidence/translate/review/$site"
```

On any host without `/Volumes/T7`, every reviewed file is recorded as
`ERROR(no-en-src)`-class failure or produces a parse error, because `python3` cannot open `$PY`.
The reviewer **itself** is portable (`scripts/translation/review_translation.py`); the driver is
not. Either copy the driver and point the two variables at this repository, or call the reviewer
directly. This is a §11.4.28 decoupling defect, not a usage mistake — treat it as such before
blaming the model.

The driver's other contracts: usage `review-translations.sh <site-root> <lang> [<lang> ...]`
(exit 2 via `${1:?site-root required}` when the root is omitted); `REVIEW_PROVIDER` selects the
reviewer provider (default `groq`); a missing English source is recorded as
`ERROR(no-en-src)`; it writes `REVIEW-REPORT.md` with one markdown table row per file plus a
`**Totals: PASS=.. FAIL=.. ERROR=..**` line, and prints `REVIEW DONE site=<s> PASS=.. FAIL=..
ERROR=.. -> <report>`; its own exit status is always 0 — the totals line is the verdict, so a
driver must parse it and must not trust the exit code.

### 6.2 The directory README cites the wrong anchor

`scripts/translation/README.md` refers to §11.4.133 throughout. The governing anchors are
§11.4.255 (canonical pipeline) and §11.4.256 (independent review); §11.4.237 adds the
context-and-spirit review bar. Cite the current anchors in new work; the README's §11.4.133 is a
stale pointer, not a second standard.

### 6.3 Article frontmatter is preserved, not validated

Article mode requires the first line to be `---` and takes everything up to the next `---` line as
frontmatter. A document whose body legitimately starts with a horizontal rule immediately after the
frontmatter will have that rule consumed as the closing fence if the frontmatter fence is missing.
There is no YAML parse, so malformed frontmatter is copied through unchanged.

## 7. Related documents

| Document | Why read it |
| --- | --- |
| [Translation Pipeline Guide](../guides/translation_pipeline_guide.md) | do a translation end to end, and prove it worked |
| [Translation Pipeline FAQ](../faq/translation_pipeline_faq.md) | missing engine, SKIP vs failure, reviewer independence, hardcoded paths |
| `scripts/translation/README.md` | the directory's own summary sheet (note §6.2: it cites §11.4.133, a stale pointer) |
| `Constitution.md` §11.4.255 / §11.4.256 / §11.4.237 | the mandates this manual implements |

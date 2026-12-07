# Translation Pipeline FAQ — engine missing, exit 3 in article mode, `ERROR` from the reviewer, and why a green exit is not a translation

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Answers are derived from the scripts' actual failure paths in |

## Table of contents

- [Setup and prerequisites](#setup-and-prerequisites)
  - [The script says `ERROR: engine not executable:` and exits 2. What is it looking for?](#the-script-says-error-engine-not-executable-and-exits-2-what-is-it-looking-for)
  - [I set `GROQ_API_KEY` but the translator still fails. Why?](#i-set-groq_api_key-but-the-translator-still-fails-why)
  - [Can I translate to German, Kazakh or Chinese?](#can-i-translate-to-german-kazakh-or-chinese)
- [The translation itself](#the-translation-itself)
  - [It exits 1 and there is no output file. Did it half-write something?](#it-exits-1-and-there-is-no-output-file-did-it-half-write-something)
  - [Exit 3 in `--article` mode, and nothing written. Which precondition failed?](#exit-3-in---article-mode-and-nothing-written-which-precondition-failed)
  - [Why is the translated article's head still English?](#why-is-the-translated-articles-head-still-english)
  - [The whole file came back identical to the source. Is that "no translation needed"?](#the-whole-file-came-back-identical-to-the-source-is-that-no-translation-needed)
  - [How do I know which provider actually translated my file?](#how-do-i-know-which-provider-actually-translated-my-file)
  - [Where does the log go, and can I move it?](#where-does-the-log-go-and-can-i-move-it)
  - [Can two translations run at once?](#can-two-translations-run-at-once)
- [The review](#the-review)
  - [`missing GROQ_API_KEY` — the translation worked, so why is the review broken?](#missing-groq_api_key-the-translation-worked-so-why-is-the-review-broken)
  - [The reviewer said PASS, but the translation is obviously awkward. How?](#the-reviewer-said-pass-but-the-translation-is-obviously-awkward-how)
  - [Is it acceptable to review with the same provider that translated?](#is-it-acceptable-to-review-with-the-same-provider-that-translated)
  - [`review-translations.sh` errors on every file. Is the reviewer broken?](#review-translationssh-errors-on-every-file-is-the-reviewer-broken)
  - [The driver printed `PASS=0 FAIL=0 ERROR=7` and still exited 0. Is that a pass?](#the-driver-printed-pass0-fail0-error7-and-still-exited-0-is-that-a-pass)
- [Rendering](#rendering)
  - [`render-articles.sh` exited 0 and wrote no HTML. Why?](#render-articlessh-exited-0-and-wrote-no-html-why)
  - [`pandoc required` — where does that come from?](#pandoc-required-where-does-that-come-from)
  - [`skip (no src dir)` for one of my languages. Failure?](#skip-no-src-dir-for-one-of-my-languages-failure)
- [Governance and policy](#governance-and-policy)
  - [Someone says I may use DeepL / Google Translate "just this once". May I?](#someone-says-i-may-use-deepl-google-translate-just-this-once-may-i)
  - [The translation is missing entirely but nothing failed. What happened?](#the-translation-is-missing-entirely-but-nothing-failed-what-happened)
  - [Which anchors actually govern this directory?](#which-anchors-actually-govern-this-directory)

`scripts/translation/` — read [the manual](../manuals/translation_pipeline_manual.md) for the full
contract and [the guide](../guides/translation_pipeline_guide.md) for the task walkthrough.

---

## Setup and prerequisites

### The script says `ERROR: engine not executable:` and exits 2. What is it looking for?

`HELIX_TRANSLATE_BIN`. The script starts with `ENGINE="${HELIX_TRANSLATE_BIN:-}"` and then refuses
with exit 2 when `[ -x "$ENGINE" ]` fails — so an unset variable and a path that exists but is not
executable produce the same refusal. Set it to the built `unified-translator` binary.

Note the message prints the value, so an empty message tail means the variable is not set at all.
`scripts/translation/README.md` claims a `/Volumes/T7/...` default; the script has none. If you set
nothing and expect it to work, you are reading the README, not the code.

### I set `GROQ_API_KEY` but the translator still fails. Why?

Because the pipeline does not use that variable. `translate-pipeline.sh` hands the provider name to
the **engine** (`-provider groq -model ...`) and the engine owns the credentialed call. The env vars
in `review_translation.py` (`GROQ_API_KEY`, `MISTRAL_API_KEY`, …) belong to the **reviewer**, a
separate process with its own HTTP client. Two different credential paths; fixing one does not fix
the other.

### Can I translate to German, Kazakh or Chinese?

Not with this pipeline. `--lang` accepts exactly `ru` and `sr`; anything else exits 2 with
`ERROR: --lang must be ru or sr`. The reviewer supports a much wider set (`LANG_NAMES` in
`review_translation.py` lists 17 languages), so "the reviewer knows German" does not mean "the
pipeline can produce German". Extending the pipeline means adding a language→script mapping and
proving the engine handles that script — real work, not a flag.

## The translation itself

### It exits 1 and there is no output file. Did it half-write something?

No. On exhaustion of both providers (3 attempts each, 6 total) the script prints
`TRANSLATION FAILED: <input>` and exits 1 **without** writing the destination. Engine output goes to
a temporary directory and is copied to `--out` only after a successful attempt returned a non-empty
file. That is deliberate: "destination exists" is the caller's proof that the engine produced it.

So: exit 1 + no file is the expected, honest failure shape. Exit 1 + an empty file would be a defect
worth reporting.

### Exit 3 in `--article` mode, and nothing written. Which precondition failed?

Two possibilities, both exit 3, both before any engine call:

- the first line of the input is not exactly `---` — the script logs
  `ERROR: --article given but no leading '---' frontmatter in <file>`;
- the body after the closing fence is empty — `ERROR: empty body extracted from <file>`.

A file that begins with a blank line, a BOM, a comment or a title before the frontmatter hits the
first case. A file that is only frontmatter hits the second.

### Why is the translated article's head still English?

By design. In `--article` mode the frontmatter is carried over **byte-identical** and only the body
is sent to the engine; the output is `frontmatter + blank line + translated body`. Slugs, repository
URLs, technology tags and titles stay in the source form so links and rendering keep working.

Consequence for evidence: a translated article is not a pure engine output. When you cite it as
proof of translation quality, say that its head is the source's own bytes.

### The whole file came back identical to the source. Is that "no translation needed"?

No — it means no translation happened. This pipeline never substitutes the source string; a
bypass like that is explicitly forbidden by §11.4.255. If the two files are byte-identical, either
you compared the wrong pair, or a wrapper copied the file, or you are looking at a stale
destination. Check the run log: a real run writes an `engine SUCCESS via <provider>:<model> (output
N bytes)` line with a byte count.

### How do I know which provider actually translated my file?

Read the run log, not the exit status. The script prints one stdout line,
`PROVIDER_USED=<provider>:<model> OUT=<path>`, and appends `engine SUCCESS via <provider>:<model>`
plus a per-attempt trail to `<evidence-dir>/<basename>.<lang>.log`. Primary is `groq`; the fallback
`mistral` only runs when the primary failed three times — and that difference matters, because a
fallback run is a deviation from canonical routing that must be stated rather than assumed.

### Where does the log go, and can I move it?

Default is `<repo-root>/_tests/evidence/translate`, computed as two directories above
`scripts/translation/`. Override with `TRANSLATE_EVIDENCE_DIR`. The log is one file per
(destination basename, language) and is **appended**, so re-running accumulates a history rather
than replacing it.

### Can two translations run at once?

For `translate-pipeline.sh`, yes: each invocation uses its own `mktemp -d`. For
`render-articles.sh`, **no**: it writes an intermediate at the fixed path `/tmp/_art_body.html`, so
concurrent runs can interleave their bodies into each other's fragments.

## The review

### `missing GROQ_API_KEY` — the translation worked, so why is the review broken?

Because they are separate programs. `review_translation.py` makes its own HTTP call and reads the
key from the provider's env var by name: `GROQ_API_KEY`, `OPENROUTER_API_KEY`, `MISTRAL_API_KEY`,
`ZHIPU_API_KEY`, `COHERE_API_KEY`. A missing key yields
`{"verdict":"ERROR","error":"missing <NAME>"}` and exit 2 — an honest refusal, never a PASS.

Exit 2 means **the review did not happen**. It is not a mitigation of a failure and not a soft pass;
the translation stays unreviewed until you run the review for real.

### The reviewer said PASS, but the translation is obviously awkward. How?

Two known ways:

1. **The reviewer ignored its own bar.** The `PASS` rule (accuracy ≥ 4, fluency ≥ 4, completeness
   ≥ 4, `script_ok`, no untranslated leftovers) is imposed in the prompt; the script trusts the
   returned verdict and never re-checks the numbers. A model that answers `PASS` with
   `"fluency":3` is inconsistent output the script does not police.
2. **Both sides were truncated at 12 000 characters.** The user message is
   `src[:12000]` and `tr[:12000]`. For a long article the reviewer literally never saw the tail. A
   PASS on a >12 KB article is a PASS on its prefix.

Both are real limits of the current implementation. When the answer matters, review in slices or
review a shorter artifact.

### Is it acceptable to review with the same provider that translated?

No. §11.4.256 requires an independent reviewer, and `review_translation.py` records `_provider` and
`_model` in the verdict so the claim is checkable afterwards. The translator's canonical provider is
`groq`, so review with `mistral` (or `openrouter`/`zhipu`/`cohere`) — a same-provider review is a
self-review wearing a JSON hat.

### `review-translations.sh` errors on every file. Is the reviewer broken?

Almost certainly not. The **driver** hardcodes two originating-host paths:

```
PY=/Volumes/T7/Projects/vasic/_tools/review_translation.py
EVID="/Volumes/T7/Projects/vasic/_tests/evidence/translate/review/$site"
```

On a host without `/Volumes/T7`, `python3` cannot open the reviewer, every `json` parse fails, and
each row lands as an error. The reviewer at `scripts/translation/review_translation.py` is
portable; the driver is not (§11.4.28 decoupling defect). Copy the driver and repoint the two
variables, or call the reviewer directly.

### The driver printed `PASS=0 FAIL=0 ERROR=7` and still exited 0. Is that a pass?

No. The driver's own exit status is always 0; the verdict is the totals line
`**Totals: PASS=… FAIL=… ERROR=…**` in `REVIEW-REPORT.md`. Seven errors is seven unreviewed files.
Any wrapper that gates on the driver's exit code is measuring nothing.

## Rendering

### `render-articles.sh` exited 0 and wrote no HTML. Why?

The formats-export gate. The script sources `scripts/formats_export_lib.sh` and calls
`formats_export_gate render-articles` before doing anything; when the repository's single
formats-export switch is off (the default) it **announces the skip and exits 0**. A zero here means
"the export switch is off", not "the fragments are current".

This is the §11.4.3 honest-SKIP shape, and it is why a SKIP must never be counted as a PASS in a
ledger: the same exit status covers "wrote 12 fragments" and "wrote nothing on purpose".

### `pandoc required` — where does that come from?

`render-articles.sh` after the gate: `command -v pandoc >/dev/null || { echo "pandoc required"; exit 1; }`.
Install pandoc, or accept that this leg is unavailable — but do not report the fragments as rendered.

### `skip (no src dir)` for one of my languages. Failure?

No. That is printed when `<site-root>/_article_src/<lang>` does not exist, and the loop continues
with the next language. If you expected that language to render, your source tree is mis-rooted
(the script takes the site root as `$1`, not the language directory).

## Governance and policy

### Someone says I may use DeepL / Google Translate "just this once". May I?

No. §11.4.255 permits exactly one engine — HelixTranslate via this pipeline. There is no
`--other-engine-OK` flag, no per-run exception, and hand-editing a translated string is also
forbidden. A translation from another source has unknown provenance, which is the entire thing the
anchor exists to prevent.

### The translation is missing entirely but nothing failed. What happened?

An unevidenced or unvalidated translation is treated as **absent** by §11.4.255. So the honest
reading of "the file is there but the run log is not, the reviewer never ran, and nobody can say
which provider produced it" is: there is no translation. Re-run the pipeline and keep the log.

### Which anchors actually govern this directory?

§11.4.255 (mandatory canonical pipeline), §11.4.256 (independent per-language review),
§11.4.237 (context-and-spirit review bar: accuracy is necessary, never sufficient). The directory's
own `README.md` cites §11.4.133 throughout — that is a stale pointer from before the renumbering,
not a second standard. Cite 255/256/237 in new work.

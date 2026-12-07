# translate-pipeline.md — guide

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

Source: `scripts/translation/translate-pipeline.sh` (a CLI in `scripts/translation/`).

## Overview

Translates one Markdown file into Russian (`ru`) or Serbian (`sr`) with the HelixTranslate
`unified-translator` engine, in one of two modes: **plain** (translate the whole file) or **article**
(`--article`: keep the YAML frontmatter BYTE-IDENTICAL and translate only the body after the closing `---`).
Frontmatter carries slugs, repo URLs, tech names and titles — proper nouns and URLs that must survive so links
and rendering keep working — so translating it would break the page.

Delivery is retry-then-fallback: provider `groq` / `llama-3.3-70b-versatile`, up to 3 attempts with linear
backoff (5 s, 10 s, 15 s), then provider `mistral` / `mistral-large-latest` with the same budget. The provider
that actually produced the output is recorded in the per-file log and echoed on stdout.

## Prerequisites

- `HELIX_TRANSLATE_BIN` pointing at an EXECUTABLE `unified-translator` binary. There is no machine-specific
  default: an empty/unset value fails the `-x` check and the run exits 2.
- `bash`, `awk`, `mktemp`, `wc`, `date`.
- Network access and provider API keys for the engine; the script does not read or validate keys itself.
- `TRANSLATE_EVIDENCE_DIR` optional (default `<repo>/_tests/evidence/translate`).

## Usage examples

```sh
export HELIX_TRANSLATE_BIN=/path/to/unified-translator
bash translate-pipeline.sh --in docs/a.md   --out docs/a.ru.md --lang ru
bash translate-pipeline.sh --in _article_src/en/post.md --out _article_src/ru/post.md --lang ru --article
bash translate-pipeline.sh -h      # prints the header comment block
```

| Flag | Meaning |
| --- | --- |
| `--in FILE` | source, must exist (else exit 2) |
| `--out FILE` | destination; its parent directory is created |
| `--lang ru\|sr` | required; anything else is exit 2. `ru` → engine script `cyrillic`, `sr` → `latin` |
| `--article` | frontmatter-preserving mode |
| `-h`, `--help` | dumps the `#`-comment header (note the first line printed is `!/usr/bin/env bash` — the sed strips `#` from the shebang line too) |

Measured:

```text
$ bash translate-pipeline.sh --help | head -1
!/usr/bin/env bash

$ bash translate-pipeline.sh
ERROR: --in required
→ exit 2

$ bash translate-pipeline.sh --in /etc/hostname --out /tmp/x.md --lang ru
ERROR: engine not executable: 
→ exit 2
```

## Outputs

| Path | Content |
| --- | --- |
| `<out>` | the translated file, written ONLY on success |
| `<TRANSLATE_EVIDENCE_DIR>/<basename-of-out>.<lang>.log` | appended per run: timestamps, in/out/lang/script, each `engine attempt: provider=… try=n/3`, `engine SUCCESS via provider:model (N bytes)`, or FAILED lines and the final failure |

stdout on success: `PROVIDER_USED=<provider>:<model> OUT=<path>`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the engine produced a non-empty output — a real translation |
| 1 | both providers exhausted (all retries failed) — the destination is NOT written |
| 2 | usage/config error: missing `--in`/`--out`/`--lang`, unknown argument, input missing, engine not executable, bad language |
| 3 | `--article` was given but the input has no leading `---`, or the extracted body is empty |

## Edge cases — what a reader gets wrong

- **The destination is removed before every attempt** (`rm -f "$out_f"`), so a failed run cannot leave a
  half-file behind; but it is removed inside a temp directory, and only copied to `--out` on success. The
  consequence is that an OLD translation at `--out` survives a failed run — a stale file, not a corrupt one.
- **Exit 1 vs exit 3 both mean "no output written"**, but 3 means the input shape was wrong (nothing was even
  sent to the engine).
- **`--article` treats the FIRST line for the fence check and the first TWO `---` lines for the split.** A body
  containing its own bare `---` line (a horizontal rule, frontmatter in a nested code block) makes the front/body
  awk split at the wrong place: the frontmatter captured stops at the first close, while the body's awk starts
  after the SECOND `---` occurrence in the file. If a document has a mid-body `---`, verify the output.
- **Frontmatter is preserved byte-for-byte and a blank line is inserted** between it and the translated body, so
  the output is not byte-identical to the source even in the frontmatter region.
- **Nothing checks the translation's quality.** A returned-but-garbage translation passes (exit 0, non-empty).
  The independent review is a separate step (`review-translation.py` / `review-translations.sh`).
- **`--lang` is limited to `ru` and `sr` by the `case`**, even though the reviewer knows more languages.
- **`-h` prints a mangled first line** (`!/usr/bin/env bash`) because the sed strips a leading `#` from the
  shebang as well; cosmetic, not a failure.
- **The engine's own keys are not validated** — a missing key surfaces as an engine failure and burns the
  retry budget on both providers before exiting 1.

## Side effects

Creates the evidence directory and its log, creates `--out`'s parent directory, makes provider API calls (each
retry is a real billed request), and removes a `mktemp -d` workspace on exit.

## Internal behaviour

Parse args → validate presence/executability/language → `run_engine` loops provider pairs × 3 attempts, calling
`"$ENGINE" -i in -o out -provider … -model … -source-lang en -target-lang <lang> -script <script>`, accepting
only exit 0 AND a non-empty output, with `sleep attempt*5` between tries → in article mode split frontmatter and
body with two `awk` programs, translate the body, reassemble → append to the log → print `PROVIDER_USED=…`.

## Related scripts

| File | Relation |
| --- | --- |
| [review_translation](review_translation.md) | The independent reviewer that judges this output |
| [review-translations](review-translations.md) | Batch driver for the reviewer |
| [render-articles](render-articles.md) | Renders translated article sources to HTML fragments |

## Last verified

2026-12-04 (source read in full; `--help`, the no-argument path and the missing-engine path executed — all three
outputs above are real. No translation was run: no engine binary on this host).

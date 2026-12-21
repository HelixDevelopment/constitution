# cm_exported_doc_visually_validated.sh — CM-EXPORTED-DOC-VISUALLY-VALIDATED gate guide

| Field | Value |
| --- | --- |
| Revision | 11 |
| Created | 2026-12-18 |
| Last modified | 2026-12-20T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The verdict table](#the-verdict-table)
- [Edge cases and honest limits](#edge-cases-and-honest-limits)
- [Related scripts](#related-scripts)

## Overview

`scripts/gates/cm_exported_doc_visually_validated.sh` is the §11.4.168 exported-document gate. For every Markdown
document that has an `.html` sibling it opens the rendered twin (and the `.pdf` twin when one exists) and checks
that it is not degenerate (smaller than the byte floor) and that it carries its own source's H1 text. It never
rewrites a twin. Modification-time parity is the `CM-DOCS-COMPOSITE-SYNC` gate's job; a stale twin is printed as an
advisory only. The in-source header (`--help`) is the authoritative description.

## Prerequisites

- `bash`, `find`, `sort`, `awk`, `mktemp`, `stat`, `timeout` (coreutils; without `timeout` the PDF extractor is unbounded and the gate prints one notice saying so).
- The HTML arm needs a `python3` that can `import tinyhtml5` (the HTML5 parser WeasyPrint itself uses). A host that exports with WeasyPrint has it; a host without it gets an HTML arm that is BLIND (a defect proven elsewhere is still a FAIL), never a pass. Discovery order, first usable wins: `CMXDVV_HTML_PYTHON` (a TEST-MODE override, see below; when honoured and unusable the arm is unmeasured: no fall-through), the interpreter named by the `weasyprint` shebang, `python3` on PATH. A candidate must be an absolute path to an executable file whose name (after `readlink -f`, every link resolved) is `python3` or `python3.N`, and `python3 -I -c 'import tinyhtml5'` must succeed under it; any other shebang (`env`, `sh`) is ignored and nothing is ever run through `env`. The helper runs as `python3 -I`, under `timeout` (`CMXDVV_HTML_TIMEOUT`, seconds, default 60) and `ulimit -v` (`CMXDVV_HTML_VMEM_KB`, default 3145728 KiB = 3 GiB: a margin, not a measured need; MEASURED 2026-12-20 with the weasyprint interpreter the helper self-check passes under 256 MiB and an 8 MiB twin parses under 1 GiB); without `timeout(1)` the arm is BLIND. The helper's own self-check must exit 0 AND print its `selfcheck ok …` line, else the arm is BLIND. **`CMXDVV_HTML_PYTHON` decides which program reads every twin, so it is a verdict-affecting input (round-6 review F1: an ambient shim named `python3` turned a FAIL twin into a PASS): it is routed through `scripts/lib/gate_env_override.sh` and honoured only under `HELIX_TEST_MODE=1` with a path under the temp root; otherwise it is ignored with a note on stderr. An honoured override is announced on the evidence line and at the end of the verdict line (`[TEST-MODE OVERRIDE …; never a production verdict]`).** (The guard names the gate from its path: run it by an absolute path or one containing `/scripts/gates/`.) The unmeasured reason names how many twins could not be read, the first one, and the helper's own stderr text. Every run prints one `HTML arm — interpreter …, tinyhtml5 <version> <module path>, helper self-check …` line. "No new dependency" is true only for hosts that export with WeasyPrint.
- `pdftotext` (poppler-utils) only for the PDF arm. It is not declared as a setup dependency (an open operator
  question, recorded in `docs/findings/g6_review_round3.md`); without it a defect-free tree with a PDF twin ends
  in BLIND, never in a pass.

## Usage examples

```bash
bash scripts/gates/cm_exported_doc_visually_validated.sh                  # this tree
bash scripts/gates/cm_exported_doc_visually_validated.sh --root /path/to/project --quiet
bash scripts/gates/cm_exported_doc_visually_validated.sh --no-pdf         # HTML arm only, PDF arm declared out of scope
bash scripts/gates/cm_exported_doc_visually_validated.sh --decide 2 1 1   # prints "1 FAIL": the precedence function alone
CMXDVV_PDFTOTEXT_TIMEOUT=60 bash scripts/gates/cm_exported_doc_visually_validated.sh   # extractor time limit, seconds: a positive integer, no leading zero (default 20)
```

Exit codes: `0` PASS, `1` FAIL (every defect named by path), `2` BLIND (not compliance, not a pass), `3` SKIP (the
tree declares no exported twin at all; fails closed in the sweep).

## The verdict table

Every verdict comes out of one function, `decide()`, from three facts (pairs found, defects proven, PDF arm
unmeasured): zero pairs is SKIP; a proven defect is FAIL even when the PDF arm could not run (the unmeasured arm is
disclosed in the FAIL line); a defect-free tree whose PDF arm could not run is BLIND; otherwise PASS. The expected
verdict of every combination of extractor state (ok, absent, broken-127, broken-garbage, broken-failrc,
exit0-empty, probe-partial, timeout), HTML outcome (clean, defect), PDF outcome (valid, defective, missing,
unreadable) and pair layout (0 pairs; 1 pair; 2 pairs with the varied pair first or last; 3 pairs with the varied pair in the middle, companions before and after, one of them with a defective PDF) is stated once in
`scripts/gates/cm_exported_doc_visually_validated_matrix.tsv`. The paired test builds each cell as a real fixture,
checks exit code, header token, machine line, counts, the first unmeasured PDF and text against the row, checks
`decide()` against the row's fact columns, executes the table's stated RULES against every row and checks the table is
complete. See [the mutation test guide](cm_exported_doc_visually_validated_mutation_test.md).

## What "the twin's own heading" means (HTML arm)

The identity of an HTML twin is a property of the HTML5 tree, not of rendered pixels: the text of the first `h1` element that is not inside a `template` and has no `title` class token (class tokens are split on ASCII whitespace and lower-cased; pandoc's title-metadata heading is made from the file name), in the tree tinyhtml5 builds with scripting off. `scripts/gates/lib/html_first_h1.py` computes it; the gate compares it with the source H1 after the folding half of `norm` (`norm_text`: case, punctuation and whitespace, no tag strip, no entity fold on the twin side). CSS is not considered. Honest boundary, measured: a hidden, `display:none` or closed-`<details>` `h1` counts (it is in the tree, not rendered); `<noscript>` counts; a heading inside `<select>` is dropped by tinyhtml5 where Chromium keeps it; conformance of tinyhtml5 is claimed only for 2.0.0 / 2.1.0 (dated 2026-12-20). The oracle is the 99-row table `cm_exported_doc_visually_validated_html_expect.tsv`, written from the HTML Standard before any parser ran on it, checked against Chromium 159 (`docs/findings/g6_html_oracle_chromium_159.tsv`) and against html5lib as a second walker of the same lineage. See [the identity guide](cm_exported_doc_visually_validated_html_identity.md).

## Edge cases and honest limits

- The extractor state is decided once with a control probe (a known PDF). One probe proves the extractor can read
  the probe file only; an extractor that passes it and then misreads a valid PDF yields a false PDF `H1-ABSENT`.
- Files are walked in `LC_ALL=C sort` order, so FAIL lines and the first unmeasured PDF do not depend on the caller's locale (the verdict never did).
- `CMXDVV_PDFTOTEXT_TIMEOUT` of `0` (which would switch the limit off) or with a leading zero is refused as BLIND USAGE; the default is 20 s. The limit is `timeout -k 2 N`. Since round 4 the extractor writes to a FILE inside the gate's single 0700 scratch directory (`cmxdvv_needle.<pid>.<random>`), never into a command substitution, so a TERM-ignoring grandchild that outlives the kill-after no longer holds the gate's output pipe: the gate returns at the limit with PDF-UNREADABLE ('timed out'). Case C8 pins that (25 s grandchild, return within 12 s). Not independently audited for other implementations.
- The walk reads the pair list into an array (`mapfile -d ''`, bash >= 4.4 required) and every external call carries `</dev/null`, so no extractor can consume the list; after the loop the gate asserts it saw every listed pair (`n_seen == total`), else BLIND UNVERIFIED. `find -H` follows a symlinked `--root`; sizes and mtimes use `stat -L` (a symlinked twin is measured by its target); directory names with a newline are measured, not passed.
- A source `.md` that cannot be read is UNVERIFIED (not NO-H1). The scratch directory and the EXIT trap are set up before any `mktemp`/`mkdir`, so a TERM during setup leaves nothing in TMPDIR.
- `PDF-UNREADABLE` means a proven-good extractor failed or timed out on that file; the cause is not determined.
- A document exported only to PDF (no HTML sibling) is not discovered.
- Only H1 identity is checked: a twin truncated after its H1 passes. Pixel fidelity is outside this gate.
- A PASS prints `PDF-CHECKED=<n>`, the number of PDF twins actually opened and compared; 0 means none were checked.

## Related scripts

- [`cm_exported_doc_visually_validated_mutation_test`](cm_exported_doc_visually_validated_mutation_test.md) — the paired §1.1 test
- `scripts/gates/cm_docs_composite_sync.sh` — owns modification-time parity (§11.4.60)

## Round-5 behaviour notes (G6S-R4)

- Every extractor invocation reads stdin from /dev/null; each PDF extraction writes to its own `mktemp` file in the 0700 scratch directory (removed after reading), so a writer left behind by one extraction cannot reach another pair's output. No scratch file means BLIND.
- Discovery uses `find -H`; symlinked directories and symlinked `.md` files inside the root are not followed. The path fence is applied to the root-relative path, so a `--root` that itself lies under `.fc_worktrees/` or `submodules/` is measured.
- A dangling or non-regular twin (symlink to /dev/stdin, FIFO) is a defect or UNVERIFIED, never skipped. A tiny HTML twin is DEGENERATE even when its source has no H1 or is unreadable.
- A path containing a newline is printed with the newline as the two characters `\n`.
- TERM/INT/HUP during scratch creation set a flag and exit after the trap is armed; nothing is left in TMPDIR.
- `--help` prints the header block.

## Round-6 behaviour notes (review protocol v2, G6S-R5)

- Every exit that can follow a recorded defect goes through `decide()`. A scratch file that cannot be made for the extractor output, or a walk that ends early, is an unmeasured arm: with a proven defect the verdict is FAIL (the unmeasured arm is disclosed), without one it is BLIND.
- Identity: an HTML twin passes only when the first `<h1>` element that is not pandoc's `<h1 class="title">` (built from the FILE NAME) equals the source H1 after normalisation; later `<h1>` elements are never identity. A PDF twin is read from the first 2 pages with `pdftotext -bbox-layout` (a wrapped title is one block of several lines). The largest type is measured over EVERY block, the title-metadata block included. The first block is skipped for matching only when it equals the file stem (or when several blocks share the largest type); the identity is the first remaining block in the largest type, and it must equal the H1 whole. A body cell reading the same words is not the heading. There is no line count, lead window, prefix or containment rule: front matter or a notice above the H1 does not change the verdict (G6V2-B-1), a longer sibling title that begins with the H1 FAILs (B-3). Two documents sharing one file name pass as each other's twin only when the other document's first H1 equals this H1; a twin with no H1-sized block on pages 1-2 FAILs (G6V2-C-2). HTML comments (`<!-- ... -->`) are cut out before the `<h1>` scan, so a commented-out `<h1>` is never identity (G6V2-D-2). Letters outside ASCII are compared; UTF-8 punctuation is folded like ASCII punctuation.
- The source H1 is read as `# T`, `#<TAB>T`, up to three leading spaces, or a setext line; YAML front matter and fenced code are skipped.
- `--root` or `--min-bytes` as the last argument is BLIND USAGE (it used to loop forever). The scratch-creating child ignores HUP, INT and TERM, so a signal sent to the whole process group (Ctrl-C) leaves nothing in TMPDIR.
- Known limits: (round 7: the entity limit of the twin side is gone, the parser decodes entities); only the first 2 pages are read, so a title that begins after page 2 is a false FAIL; the largest-type rule assumes the H1 is the largest type of the first 2 pages (true for the exporter's stylesheet, a different stylesheet is UNCONFIRMED); a CJK title that wraps is joined with a space and so may differ from the source (UNCONFIRMED, not measured); a source heading carrying inline Markdown (a link, emphasis) is compared as written after the same normalisation and may differ from the rendered text (follow-up `CON-PENDING-G6-R1-7-LINK-IN-H1`). The `grep` stages of the gate never exit early inside a pipeline (SIGPIPE under `pipefail`, G6V2-R1-1); the `grep ... >/dev/null` form relies on GNU grep 2.27 or later reading all of its input. There is no runtime negative control of the PDF matcher itself (only the extractor probe); that is a follow-up (`CON-PENDING-G6-V2-PDF-MATCHER-NEEDLE`).

## Round-7 behaviour notes (structural replacement, G6V2-E)

- The awk HTML scanner (`html_titles`, the comment cut, `sed -n 1p`) is deleted: hand-written comment stripping is not browser parsing (finding G6V2-E-1). The HTML arm asks an HTML5 parser; the gate keeps only interpreter discovery, limits and the verdict glue. The PDF arm is unchanged.
- Helper exit codes: 0 identity on stdout (one line), 3 no such `h1` (H1-ABSENT), 2 anything else (the arm is unmeasured: BLIND, or FAIL when a defect is proven elsewhere).
- The twin side no longer tag-strips or entity-folds: `&lt;b&gt;` in a heading is the text `<b>`, compared as text; the source side keeps `norm`.
- Known limit: a Markdown source heading with inline emphasis or links is still read as raw text by `h1_of` (follow-up `CON-PENDING-G6-SOURCE-H1-VIA-PANDOC`).

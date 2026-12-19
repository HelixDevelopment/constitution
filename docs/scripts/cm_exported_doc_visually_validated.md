# cm_exported_doc_visually_validated.sh — CM-EXPORTED-DOC-VISUALLY-VALIDATED gate guide

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19T17:00:00Z |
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
- Identity: an HTML twin passes only when some `<h1>` element's normalised text equals the source H1 (the title-metadata `<h1>` pandoc emits first does not hide the document's own); a PDF twin passes only when a run of whole extracted lines equals it AND that run starts within the first 4 non-empty lines of the extracted text (`PDF_LEAD_LINES`: a pandoc PDF opens with the file-stem title, then the H1). A twin of another document whose text merely contains the phrase, anywhere, FAILs. A longer twin that only contains the H1 is a defect (H1-ABSENT). Letters outside ASCII are compared; UTF-8 punctuation is folded like ASCII punctuation.
- The source H1 is read as `# T`, `#<TAB>T`, up to three leading spaces, or a setext line; YAML front matter and fenced code are skipped.
- `--root` or `--min-bytes` as the last argument is BLIND USAGE (it used to loop forever). The scratch-creating child ignores HUP, INT and TERM, so a signal sent to the whole process group (Ctrl-C) leaves nothing in TMPDIR.
- Known limits, unchanged: letters written as entities other than the five ASCII ones are folded to a space on the twin side; a PDF whose first lines carry a running header is compared by whole-line runs that must start within the first 4 non-empty lines, so a title that begins later than that is a false FAIL (a renderer with a longer header block needs `PDF_LEAD_LINES` raised). The `grep` stages of the gate never exit early inside a pipeline (SIGPIPE under `pipefail`, G6V2-R1-1).

# HTML identity oracle, helper and their tests — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T14:30:34Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Edge cases and honest limits](#edge-cases-and-honest-limits)
- [Related scripts](#related-scripts)

## Overview

The HTML arm of `CM-EXPORTED-DOC-VISUALLY-VALIDATED` asks an HTML5 parser for the identity of a twin. Four files make that checkable:

- `scripts/gates/lib/html_first_h1.py` — the helper. `python3 -I html_first_h1.py FILE` prints the identity (text of the first `h1` outside `template` without a `title` class token, whitespace collapsed to single ASCII spaces, tinyhtml5 tree, scripting off) on one line and exits 0; exit 3 means no such `h1`; exit 2 means anything else (unreadable file, byte cap `CMXDVV_HTML_MAX_BYTES` default 8388608, tinyhtml5 older than `CMXDVV_TINYHTML5_MIN` default 2.0.0, parser error, failed self-check). `--selfcheck` runs six golden strings, `--version` prints the parser version, module path and interpreter. A stderr line records the file, encoding and where the encoding came from (`bom`, `meta`, `default`). Both the search and the text collection are iterative, so a 20000-deep document does not overflow the stack.
- `scripts/gates/lib/html_identity_fixtures.py` — the single builder of every oracle fixture (`--tsv`, `--write DIR`, `--list`).
- `scripts/gates/cm_exported_doc_visually_validated_html_expect.tsv` — the oracle (99 rows: name, source H1, identity, verdict, sha256 of the fixture, visible-answer note, reason), written by hand from the HTML Standard with recorded exceptions (`n_select` pins tinyhtml5 parsing, `n_unclosed_h1` was corrected after a parser run, the `ex_title_*` strings were copied from a real exporter run; see the builder header), and the builder's emitted form.
- `scripts/gates/cm_exported_doc_visually_validated_html_oracle_test.sh` — builds every fixture, checks the TSV equals the builder, runs the gate once over all of them and compares each row's verdict. `--gate PATH`, `--report`, `--only NAME`.
- `scripts/gates/cm_exported_doc_visually_validated_html_helper_test.py` — the helper's own test: TSV and sha256 checks, in-process oracle, three-run determinism through the real process, exit codes, evidence lines, an html5lib second walker (same lineage, independent walker), 19 mutants of the helper source.

## Usage examples

```bash
python3 -I scripts/gates/lib/html_first_h1.py --selfcheck
bash scripts/gates/cm_exported_doc_visually_validated_html_oracle_test.sh --report
bash scripts/gates/cm_exported_doc_visually_validated_html_oracle_test.sh --gate /path/to/older_gate.sh   # replay a RED
python3 -I scripts/gates/cm_exported_doc_visually_validated_html_helper_test.py                           # about 11 minutes on a loaded host
```

Exit 0 on success, 1 when a row, check or mutant fails.

## Edge cases and honest limits

- The oracle test treats UNMEASURED as not PASS (round-6 review F2): when the gate prints `HTML arm CANNOT run` or a `DISCLOSURE: the HTML arm could not read …` line, every row without a FAIL line is `UNMEASURED` and counts as a mismatch. The absence of an `HTML arm — interpreter` line is deliberately NOT a third condition: an older gate does not print that line, and the RED replay of the oracle against such a gate must still read its verdicts. The helper test also pins the default byte cap (one byte over 8388608 is refused naming that value; a 3 MiB twin is parsed) and mutant M20 (default lowered) is killed by it.
- The `vis` column of `n_select` is `alpha report`: Chromium's `checkVisibility()` answer, while its DOM tree keeps the `h1` inside `select` (the reason text says so).

- The identity is a tree property. A hidden or `display:none` `h1` counts, `<noscript>` counts, and tinyhtml5 drops an `h1` inside `<select>` where Blink keeps it. The oracle was run through Chromium 159.0.8154.58 (97 non-deep rows, `docs/findings/g6_html_oracle_chromium_159.tsv`): neither the DOMParser nor the iframe tree equals the oracle on four rows, all explained: `n_ent_nbsp` (the page script's `\s` collapses NBSP, the helper keeps it), `n_select` (above), `n_utf16le` and `n_meta1251` (the probe page decodes bytes as UTF-8). The hand-written table, not Chromium, is the oracle. html5lib shares tinyhtml5's lineage and is a second walker, not a second engine.
- The case fold is ASCII only, on both sides, because the gate's `norm` folds ASCII only.
- Fixtures are at least 1024 bytes (the gate's byte floor); the deep rows are skipped by the html5lib walker.
- The helper test's mutants run in-process against the helper source; M19 (NBSP collapse) is killed by `n_ent_nbsp`.

## Related scripts

- [`cm_exported_doc_visually_validated`](cm_exported_doc_visually_validated.md) — the gate
- [`cm_exported_doc_visually_validated_reviewer_mutants_test`](cm_exported_doc_visually_validated_reviewer_mutants_test.md) — replays the gate-glue mutants H1..H5

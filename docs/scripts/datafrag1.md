# datafrag1 (runner patch) — guide

| Field | Value |
| --- | --- |
| Revision | 12 |
| Created | 2026-09-28 |
| Last modified | 2026-12-04T15:47:29Z |
| Status | active |

## Table of contents

- [Behavioural test](#behavioural-test)
- [Overview](#overview)
- [Upstream shapes (why the patch has two of them)](#upstream-shapes-why-the-patch-has-two-of-them)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Behaviour (source-traced)](#behaviour-source-traced)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Revision 2 note: since 2026-11-05 (CON-164, operator decision Option A) this patch is also out of
`fk_index_patch.py`'s own default set (`UNTESTED` in `runner_patches/__init__.py`); it is applied only when named
in `--patches`, and `codegraph_safe.sh --patches all` no longer reaches it.

Revision 12 note: the patch was BROKEN on the installed CodeGraph 1.6.4 (its constant anchor occurred 0x) and is
now re-derived as **shape C**, and it finally has a behavioural test —
`scripts/codegraph/tests/test_datafrag1_shape.sh` (8 cases, ~15 s, RED-verified). Whether it is promoted out of
`UNTESTED` into the default patch set is still a separate operator decision (CON-164); the patch itself stays
opt-in by name.

Source: `constitution/scripts/codegraph/runner_patches/datafrag1.py` (163 lines). A **module driven by
`fk_index_patch.py`**, not a command. Citations are `datafrag1.py:<line>` unless another file is named. Machinery
guide: [fk_index_patch](fk_index_patch.md).

## Behavioural test

`tests/test_datafrag1_shape.sh` — 8 cases against the REAL installed package:

| Case | Asserts |
| --- | --- |
| S1 | builds (rc 0); receipt is `CREATED`, the key ends `-datafrag1`, and a NON-EMPTY shape was detected (the shape TEXT is not matched, so a future shape D cannot break this case) |
| S2 | the classifier is in the BUILT artifact at BOTH call sites, no stale `const MAX_FILE_SIZE` re-declaration, and the artifact passes `node --check` |
| S3 | **RUNTIME** bulk path (`indexAll`): a 240000-byte digit-only `.h` becomes a skip row (0 nodes + `data_fragment_skipped`), a NUL-containing `.c` becomes `binary_content_skipped`, while a 210018-byte DECLARATION, a 1000-byte digit fragment (below the 200 KiB gate) and a normal `.py` are not skipped |
| S4 | **RUNTIME** single-file path (`indexFiles` → `indexFile` → `indexFileWithContent`, the `sync` path with no parse timeout): the same guarantees |
| S5 | control: STOCK records no skip code for the same NUL file, so S3/S4 measure datafrag1's behaviour, not an inherited upstream one (the >=200 KiB fragment half is deliberately NOT run on stock: parsing it is the multi-minute hard-kill hazard this patch removes) |
| S6 | fail-closed: an upstream with NEITHER the shape-A/B constant NOR the shape-C require is REFUSED (rc 2, both shapes named) — never a silent skip of the fix |
| S7 | fail-closed: an already-patched tree is refused (rc 2, marker guard) |
| S8 | paired §1.1 mutations: dropping the shape-C branch makes the build REFUSE; disabling the size/extension gate or the NUL check makes S3/S4 FAIL on the runner built from the mutant |

The "not skipped" assertions are backed by a control needle: each runtime case first requires at least one row to
carry one of the two codes, so an "absent" reading can never come from a blind reader (§11.4.273).

## Overview

Stock CodeGraph hands raw number-fragment C headers (comma-separated byte lists with no enclosing declaration) to
tree-sitter, where each burns three 20 s hard-kill windows plus a retry, and it parses binary MPEG-TS `.ts` files as
TypeScript. The single-file path used by `sync` (`indexFileWithContent`) parses on the main thread with no timeout at
all (docstring lines 3-8).

datafrag1 classifies such files before parsing and stores them as **skip rows**: the file row exists with 0 nodes and
one warning-severity error carrying a code, exactly like the vendor's `size_exceeded` path, so the file stays in the
index (§11.4.78) and the vendor's `healZeroNodeRows` keeps it (zero nodes WITH errors = deliberate skip marker).

Classification rule (docstring lines 10-16, 63-100):

| Class | Condition | Code |
| --- | --- | --- |
| Data fragment | path ends in `.h .c .cc .cpp .hpp .inc .cxx .hxx`, size `>= 200 KiB` (204800), and the first character after leading whitespace and `/* */` / `//` comments, within the first 20,000 characters, is a digit `0-9` | `data_fragment_skipped` |
| Binary | decoded content contains a NUL character (`\u0000`), any extension | `binary_content_skipped` |

The docstring records that numeric-ratio heuristics were rejected (869 candidates, 866 parsed fine) and that the rule
matched exactly the 3 timing-out files across 584,604 (docstring lines 12-13).

## Upstream shapes (why the patch has two of them)

The patch is dispatched by ANCHOR COUNTS, never by a version string (`plan`, lines 134-163):

| Shape | Upstream | Helper insertion point | Evidence |
| --- | --- | --- | --- |
| A/B | `<= 1.6.2` | the module's own `const MAX_FILE_SIZE = 1024 * 1024;` — the patch replaces it and re-declares it (`HELPER`, line 102) | historical (see revision 10) |
| **C** | **`>= 1.6.4`** | after `const file_limits_1 = require("../file-limits");` — the patch inserts the helper there and declares NO limit of its own (`HELPER_C`, line 104) | measured 2026-12-04 on installed 1.6.4 |

Shape C evidence, quoted from the installed 1.6.4 package
`.../@colbymchenry/codegraph-linux-x64/lib/dist/`:

```text
file-limits.js:44   exports.MAX_SOURCE_FILE_SIZE_BYTES = 1024 * 1024;
extraction/index.js:75   const file_limits_1 = require("../file-limits");
extraction/index.js:1698   if (stats.size > file_limits_1.MAX_SOURCE_FILE_SIZE_BYTES) {   (bulk loop)
extraction/index.js:1975   if (stats.size > file_limits_1.MAX_SOURCE_FILE_SIZE_BYTES) {   (indexFileWithContent)
```

`const MAX_FILE_SIZE` occurs 0x there, which is exactly the pre-revision-11 refusal. The two BEHAVIOURAL anchors were
UNCHANGED in 1.6.4 and still occur exactly once — `await feed(filePath, content, stats);` (line 1713) and
`const result = (0, tree_sitter_1.extractFromSource)(relativePath, content, language, frameworkNames);` (line 2003) —
so only the helper's insertion point moved. The shape-C helper must NOT re-declare `MAX_FILE_SIZE`: nothing in the
1.6.4 module declares or reads one, so re-declaring would be dead code and a future duplicate-declaration hazard
(S2 asserts its absence and runs `node --check`).

1.6.4 also skips MPEG-TS natively (`isMpegTsBytes`, extraction/index.js:1656 and 1936), so the NUL rule now covers
the NON-MPEG-TS binary files the vendor still hands to tree-sitter; the two skip codes remain the patch's own (S5 is
the control that proves it).

## Prerequisites

Reads `lib/dist/extraction/index.js`. Python stdlib plus `runner_patches/common.py`. Opt-in by name; applied third in
REGISTRY order. The source must reference `cooperative_yield_1.createYielder` (plan lines 131-132), used by the
single-file branch.

## Usage

Only through `fk_index_patch.py`, naming the patch explicitly:

```sh
python3 scripts/codegraph/fk_index_patch.py --patches datafrag1 --dst <scratch dir>
```

`VERIFIED (ran 2026-12-04 against the installed 1.6.4; saw: status CREATED, runner_key 1.6.4-datafrag1, anchors
'file-limits require (shape C)', 'bulk loop: await feed(...)', 'indexFileWithContent: extractFromSource(...)', shape
'C (>=1.6.4: size limit read from lib/dist/file-limits.js; classifier inserted after the file-limits require)')`.

To run the behavioural suite: `bash scripts/codegraph/tests/test_datafrag1_shape.sh` (see the table above).

## Behaviour (source-traced)

`plan(view)` (lines 134-163):

1. Refuse `source is ALREADY patched` if `__helixDataFragClassify` is present (lines 136-137).
2. NOT_NEEDED if the file already contains both `data_fragment_skipped` and `binary_content_skipped` (lines 138-139).
3. Refuse if `cooperative_yield_1.createYielder` is not referenced (lines 140-141).
4. Decide the shape from anchor counts (lines 142-149): shape A/B needs `const MAX_FILE_SIZE` exactly once; shape C
   needs that 0x AND the file-limits require exactly once; anything else REFUSES naming both shapes.
5. Three `replace_once` edits (lines 150-156):
   - **helper anchor** — shape A/B: `const MAX_FILE_SIZE = 1024 * 1024;` replaced by itself plus the classifier;
     shape C: `const file_limits_1 = require("../file-limits");` replaced by itself plus the classifier;
   - **bulk loop anchor** `await feed(filePath, content, stats);` — classify first; on a hit call `storeResult` with
     0 nodes, 0 edges, 0 refs and one `{severity: 'warning', code}` error, then `continue`; otherwise `feed` as
     before (lines 106-118);
   - **single-file anchor** `const result = extractFromSource(...)` in `indexFileWithContent` — on a hit call
     `this.storeExtractionResult(...)` with the skip result and return it (lines 119-132).
6. `detail.shape` records which shape was applied (lines 157-163), so the receipt says what upstream shape the runner
   was built from.

The classifier (lines 63-100) returns `null` for non-string content, checks NUL first (any extension), then applies
the extension and size gate, then scans up to 20,000 characters skipping whitespace and comments. If the scan runs
out of the window inside a comment (unterminated `/*` or `//` within the window) or hits only whitespace, it returns
`null` (not a fragment).

## Edge cases

| Condition | Result |
| --- | --- |
| Stock 1.6.4 (shape C) | APPLIED, 3 anchors, `detail.shape` names shape C — `VERIFIED (ran 2026-12-04)` |
| Stock 1.6.0-1.6.2 (shape A/B) | APPLIED, 3 anchors, `detail.shape` names shape A/B — historical (revision 10) |
| Plan again on the already-patched text | **Refuse**: `datafrag1: source is ALREADY patched — --src must be the pristine package` (S7) |
| Upstream text already mentions both skip codes | NOT_NEEDED: `extraction/index.js already records data_fragment_skipped / binary_content_skipped` |
| Neither shape present (unknown future upstream) | **Refuse**: `datafrag1: neither shape A/B ('const MAX_FILE_SIZE', 0x) nor shape C ('const file_limits_1 = require("../file-limits");', 0x) occurs exactly once in lib/dist/extraction/index.js — upstream shape changed, re-derive the patch` (S6) |
| `cooperative_yield_1.createYielder` gone | **Refuse**: `datafrag1: extraction/index.js no longer references cooperative_yield_1.createYielder` |

A pure-digit non-C file or a fragment below 200 KiB is **not** skipped (classifier rules above; S3 asserts the
1000-byte control); such files still go to the parser. A NUL-containing file is skipped regardless of extension or
size.

## Related scripts

[fk_index_patch](fk_index_patch.md), siblings [fkidx1](fkidx1.md), [lockfix1](lockfix1.md), [resolve1](resolve1.md),
[resolve2](resolve2.md), [mcpro1](mcpro1.md), [codegraph_safe](codegraph_safe.md), [owed_report](owed_report.md).

## Last verified

2026-12-04 against the installed CodeGraph 1.6.4 platform package: build (`CREATED`, shape C) plus
`tests/test_datafrag1_shape.sh` S1-S8 all PASS (~15 s), and the same suite RED-verified (build REFUSED, suite exit 1)
against a shape-C-blind copy of the module. The real runner cache and every `.codegraph` were untouched: every case
builds and indexes inside a private `mktemp -d` work dir.

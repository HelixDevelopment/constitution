"""datafrag1 — record data-fragment / binary files as skip rows instead of parsing them.

Stock v1.6.0 hands three raw number-fragment C headers (comma-separated byte
lists with no enclosing declaration) to tree-sitter, where each burns the
3 x 20 s hard-kill window plus a retry, and parses binary MPEG-TS `.ts` files as
TypeScript (finding F6). The single-file path used by `sync`
(indexFileWithContent) parses on the main thread with no timeout at all.

Rule (S1 measurement, matched exactly the 3 timing-out files across 584,604):
  * DATA FRAGMENT: path ends in .h/.c/.cc/.cpp/.hpp/.inc/.cxx/.hxx, size >=
    200 KiB, and the first character after leading whitespace and C comments
    (within the first 20,000 characters) is a digit  -> data_fragment_skipped
  * BINARY: any selected source file whose decoded content contains a NUL
    character -> binary_content_skipped
Numeric-ratio heuristics were REJECTED (869 false candidates, 866 parse fine).

Matching files are stored exactly like the vendor's `size_exceeded` path: the
file row is present with 0 nodes and one warning-severity error carrying the
code, so the file stays IN the index (constitution §11.4.78) and the vendor's
healZeroNodeRows keeps it (zero nodes WITH errors = deliberate skip marker).
Both extraction paths are patched: the bulk parse loop (index/init) and
indexFileWithContent (sync / single-file re-index).

Two upstream SHAPES are supported, dispatched by anchor counts (never by version string):
  * shape A/B (<= 1.6.2) — the module declares its own `const MAX_FILE_SIZE = 1024 * 1024;`;
    the classifier is inserted there and re-declares that constant it replaces.
  * shape C (>= 1.6.4, measured 2026-12-04) — the limit MOVED to lib/dist/file-limits.js:44
    (`exports.MAX_SOURCE_FILE_SIZE_BYTES = 1024 * 1024;`) and is reached through
    `const file_limits_1 = require("../file-limits");`; the classifier is inserted after that
    require and declares no limit of its own. Both behavioural anchors were unchanged.
Test: tests/test_datafrag1_shape.sh (8 cases — build, artifact, RUNTIME on both extraction
paths, stock control, two fail-closed shape refusals, three paired §1.1 mutants).
"""
from .common import NotNeeded, PatchPlan, Refuse

PATCH_ID = "datafrag1"
SUMMARY = "store data-fragment / NUL-binary source files as skip rows (no parse, no timeout)"
EXTRACT = "lib/dist/extraction/index.js"

# ---- shape A/B: CodeGraph <= 1.6.2 --------------------------------------------------------------
CONST_ANCHOR = "const MAX_FILE_SIZE = 1024 * 1024;"
# ---- shape C: CodeGraph >= 1.6.4 (measured 2026-12-04 on the installed v1.6.4) -------------------
# 1.6.4 moved the file-size limit into its own module so the shape-A/B constant is gone:
#   lib/dist/file-limits.js:44   exports.MAX_SOURCE_FILE_SIZE_BYTES = 1024 * 1024;
# and extraction/index.js now reaches it through a require (line 75):
#   const file_limits_1 = require("../file-limits");
#   ...if (stats.size > file_limits_1.MAX_SOURCE_FILE_SIZE_BYTES) {   (lines 1698, 1975)
# `const MAX_FILE_SIZE` therefore occurs 0x and the shape-A/B helper insertion point cannot be
# used. Both BEHAVIOURAL anchors of this patch (the bulk loop's `await feed(...)` at line 1713 and
# indexFileWithContent's `extractFromSource(...)` at line 2003) are UNCHANGED in 1.6.4, so only the
# helper's insertion point moves. The shape-C helper does NOT re-declare the limit any more:
# nothing in this module declares or reads a local MAX_FILE_SIZE, so re-declaring it would be dead
# code (and, if upstream re-introduced that name, a duplicate-declaration syntax error).
HELPER_ANCHOR_C = 'const file_limits_1 = require("../file-limits");'
BULK_ANCHOR = "                await feed(filePath, content, stats);"
SINGLE_ANCHOR = ("        const result = (0, tree_sitter_1.extractFromSource)"
                 "(relativePath, content, language, frameworkNames);")

_HELPER_BODY = r'''// helix-datafrag1 (constitution/scripts/codegraph/runner_patches/datafrag1.py)
const __HELIX_DF_EXT = /\.(h|c|cc|cpp|hpp|inc|cxx|hxx)$/;
const __HELIX_DF_MIN_BYTES = 200 * 1024;
const __HELIX_DF_WINDOW = 20000;
function __helixDataFragClassify(filePath, content, size) {
    if (typeof content !== 'string')
        return null;
    if (content.indexOf('\u0000') !== -1)
        return { code: 'binary_content_skipped', message: `File contains NUL bytes; binary content not parsed (${size} bytes)` };
    if (!(size >= __HELIX_DF_MIN_BYTES) || !__HELIX_DF_EXT.test(filePath))
        return null;
    const n = Math.min(content.length, __HELIX_DF_WINDOW);
    let i = 0;
    while (i < n) {
        const ch = content[i];
        if (/\s/.test(ch)) {
            i++;
        }
        else if (content.startsWith('/*', i)) {
            const j = content.indexOf('*/', i + 2);
            if (j < 0 || j >= n)
                return null;
            i = j + 2;
        }
        else if (content.startsWith('//', i)) {
            const j = content.indexOf('\n', i + 2);
            if (j < 0 || j >= n)
                return null;
            i = j + 1;
        }
        else {
            break;
        }
    }
    if (i >= n)
        return null;
    const c = content.charCodeAt(i);
    if (c >= 48 && c <= 57)
        return { code: 'data_fragment_skipped', message: `Raw number data fragment (first significant char is a digit, ${size} bytes); not parsed` };
    return null;
}'''

# shape A/B: the helper REPLACES the vendor's `const MAX_FILE_SIZE` line, so it re-declares it.
HELPER = "const MAX_FILE_SIZE = 1024 * 1024;\n" + _HELPER_BODY
# shape C: inserted after the file-limits require; declares no limit of its own (see above).
HELPER_C = HELPER_ANCHOR_C + "\n" + _HELPER_BODY

BULK_NEW = r'''                const __hdf = __helixDataFragClassify(filePath, content, stats.size); // helix-datafrag1
                if (__hdf) {
                    await storeResult(filePath, content, stats, {
                        nodes: [],
                        edges: [],
                        unresolvedReferences: [],
                        errors: [{ message: __hdf.message, filePath, severity: 'warning', code: __hdf.code }],
                        durationMs: 0,
                    });
                    continue;
                }
                await feed(filePath, content, stats);'''

SINGLE_NEW = r'''        const __hdf = __helixDataFragClassify(relativePath, content, stats.size); // helix-datafrag1
        if (__hdf) {
            const skipped = {
                nodes: [],
                edges: [],
                unresolvedReferences: [],
                errors: [{ message: __hdf.message, filePath: relativePath, severity: 'warning', code: __hdf.code }],
                durationMs: 0,
            };
            await this.storeExtractionResult(relativePath, content, language, stats, skipped, (0, cooperative_yield_1.createYielder)());
            return skipped;
        }
        const result = (0, tree_sitter_1.extractFromSource)(relativePath, content, language, frameworkNames);'''


def plan(view):
    text = view.read(EXTRACT)
    if "__helixDataFragClassify" in text:
        raise Refuse("datafrag1: source is ALREADY patched — --src must be the pristine package")
    if "data_fragment_skipped" in text and "binary_content_skipped" in text:
        raise NotNeeded("extraction/index.js already records data_fragment_skipped / binary_content_skipped")
    if "cooperative_yield_1.createYielder" not in text:
        raise Refuse("datafrag1: extraction/index.js no longer references cooperative_yield_1.createYielder")
    # Shape dispatch, decided by anchors that must occur EXACTLY once (never by version string):
    # shape A/B declares its own limit; shape C requires it from lib/dist/file-limits.js.
    n_const = text.count(CONST_ANCHOR)
    n_req = text.count(HELPER_ANCHOR_C)
    shape_c = n_const == 0 and n_req == 1
    if not shape_c and n_const != 1:
        raise Refuse(f"datafrag1: neither shape A/B ('const MAX_FILE_SIZE', {n_const}x) nor shape C "
                     f"('{HELPER_ANCHOR_C}', {n_req}x) occurs exactly once in {EXTRACT} "
                     f"\u2014 upstream shape changed, re-derive the patch")
    p = PatchPlan(PATCH_ID)
    if shape_c:
        p.replace_once(view, EXTRACT, HELPER_ANCHOR_C, HELPER_C, "file-limits require (shape C)")
    else:
        p.replace_once(view, EXTRACT, CONST_ANCHOR, HELPER, "const MAX_FILE_SIZE")
    p.replace_once(view, EXTRACT, BULK_ANCHOR, BULK_NEW, "bulk loop: await feed(...)")
    p.replace_once(view, EXTRACT, SINGLE_ANCHOR, SINGLE_NEW, "indexFileWithContent: extractFromSource(...)")
    p.detail = {"shape": ("C (>=1.6.4: size limit read from lib/dist/file-limits.js; classifier inserted after "
                           "the file-limits require)") if shape_c else (
                               "A/B (<=1.6.2: classifier replaces the module's own MAX_FILE_SIZE constant)"),
                "extensions": "h|c|cc|cpp|hpp|inc|cxx|hxx", "min_bytes": 200 * 1024, "window_chars": 20000,
                "codes": ["data_fragment_skipped", "binary_content_skipped"]}
    return p

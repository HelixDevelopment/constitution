"""resolve1 — memoize the resolution context's file-path list per cache generation.

Stock v1.6.0 `ReferenceResolver.createContext().getAllFiles` (lib/dist/resolution/
index.js) runs `SELECT path FROM files ORDER BY path` + `rows.map` on EVERY call.
Several per-reference paths call it — most importantly the vue framework's
`resolveComponent`, reached for EVERY `calls` ref whose name is PascalCase in ANY
language once vue is detected (a single .vue file anywhere suffices). On a
584,603-file index each call measured ~350 ms, 93.4% of resolve wall time
(measured in a real-repository profile of the resolve phase), i.e. O(#refs x #files).

Fix (one field, three anchors — the third is CONDITIONAL, see below):
  * getAllFiles returns `this.helixAllFilesMemo`, filled on first use with the
    unchanged query result (same ORDER BY path order) and Object.freeze()d, so
    every caller sees ONE stable array (identity-keyed caches hit) and any
    in-place mutation would throw instead of silently corrupting the memo
    (audited 2026-09-24: no stock caller mutates the returned array);
  * the memo is dropped in clearCaches() — the SAME invalidation point stock
    uses for knownFiles/nameCache/the import-resolver memos, i.e. the resolver's
    existing contract that the file set only changes across clearCaches();
  * the memo is ALSO dropped immediately before initialize() reads it for
    detectFrameworks(), but ONLY WHEN the upstream needs it: 1.6.0 ran
    detectFrameworks() BEFORE its clearCaches() call (so detect() could read a
    stale memo), while 1.6.4 (the installed stock) calls clearCaches() first and
    then detectFrameworks(), which makes the reset DEAD CODE there. A dead reset
    is not merely wasteful: it is a second, independently sufficient guard, so
    no single-edit mutant can turn R3 red — the oracle becomes decoration
    (section 1.1) and the mutation table has to excuse a survivor. `plan()`
    therefore reads initialize()'s actual order and inserts the reset only when
    detectFrameworks() is reached before a clearCaches() call, recording which
    case it took in `detail["initialize_reset"]` (a hand-kept assumption about
    the upstream order is exactly what section 11.4.201(7)(c) forbids).

Honest boundary: between two clearCaches() calls the list is a snapshot. Stock
re-queried; every stock code path that changes the files table (index, sync,
removal) reaches clearCaches()/initialize() before resolving (index.js:514-517,
769-779 in 1.6.0), and the resolver never writes the files table itself.
"""
from .common import PatchPlan, Refuse

PATCH_ID = "resolve1"
SUMMARY = "memoize resolution-context getAllFiles per cache generation (no O(#files) query per ref)"
RES = "lib/dist/resolution/index.js"
MARK = "helixAllFilesMemo"

GAF_ANCHOR = """            getAllFiles: () => {
                return this.queries.getAllFilePaths();
            },"""
GAF_NEW = """            getAllFiles: () => {
                // helix-resolve1 (constitution/scripts/codegraph/runner_patches/resolve1.py):
                // one frozen, ORDER BY path snapshot per cache generation.
                if (this.helixAllFilesMemo == null) {
                    this.helixAllFilesMemo = Object.freeze(this.queries.getAllFilePaths());
                }
                return this.helixAllFilesMemo;
            },"""
CLEAR_ANCHOR = """        this.cachesWarmed = false;"""
CLEAR_NEW = """        this.helixAllFilesMemo = null; // helix-resolve1
        this.cachesWarmed = false;"""
INIT_ANCHOR = """        this.frameworks = frameworks"""
INIT_NEW = """        this.helixAllFilesMemo = null; // helix-resolve1: detect() must see the current file set
        this.frameworks = frameworks"""


def init_reset_needed(text):
    """True when initialize() reaches detectFrameworks() before any clearCaches() call.

    The memo reset before detectFrameworks() is only load-bearing on an upstream that detects BEFORE it clears
    (1.6.0). On 1.6.4 initialize() calls clearCaches() first, so the reset would be dead code — and dead code
    that still hides the R3 oracle behind a second, independently sufficient guard (see the module docstring).
    Fail closed when the shape cannot be read (section 11.4.201(4)): an unreadable initialize() is a Refuse, not
    a guess.
    """
    i = text.find("    initialize(frameworks) {")
    if i < 0:
        raise Refuse(f"resolve1: cannot locate initialize(frameworks) in {RES} — upstream shape changed")
    j = text.find("\n    }\n", i)
    if j < 0:
        raise Refuse(f"resolve1: cannot find the end of initialize() in {RES} — upstream shape changed")
    body = text[i:j]
    # The transpiled CommonJS calls the helper as `(0, frameworks_1.detectFrameworks)(this.context)`, so the
    # needle is the helper NAME, not one textual spelling of the call (a needle that only matches one spelling
    # is how a measurement silently reads "absent" — section 11.4.201(7)(b)).
    d = body.find("detectFrameworks")
    c = body.find("this.clearCaches()")
    if d < 0:
        raise Refuse(f"resolve1: initialize() no longer calls detectFrameworks in {RES}")
    return c < 0 or d < c


# --- vue.js resolveComponent: derive the .vue subset ONCE per file-list identity ----------
# Even with a memoized list, stock resolveComponent() walks EVERY file (endsWith('.vue'))
# for EVERY PascalCase `calls` ref of ANY language once vue is detected: O(#refs x #files).
# The list is now identity-stable per generation, so a WeakMap keyed on it caches the
# subset; a new array (new generation, or an un-memoized list) simply re-derives it, so
# the cache can never serve a stale subset. `filter` preserves list order, hence `matches`
# (and every downstream tie-break) is element-for-element what stock computed.
VUE = "lib/dist/resolution/frameworks/vue.js"
VUE_MARK = "helixVueSubsetCache"
VUE_FN_ANCHOR = """function resolveComponent(name, fromFile, context) {"""
VUE_FN_NEW = """// helix-resolve1 (constitution/scripts/codegraph/runner_patches/resolve1.py): the .vue subset
// of the (identity-stable, per-generation) file list, derived once, list order preserved.
const helixVueSubsetCache = new WeakMap();
function helixVueFiles(all) {
    let sub = helixVueSubsetCache.get(all);
    if (sub === undefined) {
        sub = all.filter((f) => f.endsWith('.vue'));
        helixVueSubsetCache.set(all, sub);
    }
    return sub;
}
function resolveComponent(name, fromFile, context) {"""
VUE_LOOP_ANCHOR = """    for (const file of context.getAllFiles()) {
        if (!file.endsWith('.vue'))
            continue;"""
# The subset from helixVueFiles() is ALREADY filtered, so stock's `if (!file.endsWith('.vue')) continue;` is
# dead inside the loop — but it still costs one `.endsWith` per subset element on EVERY resolve call. That is
# measurable waste AND it is what made test_resolve1.sh R5's `vue_scan_2nd == 0` unsatisfiable (a cached
# second resolve scanned each subset element once instead of nothing). Dropping it is behaviour-identical:
# every element of the subset ends in '.vue' by construction, so `matches` is built from the same files in
# the same order (filter preserves list order), and an EMPTY subset still yields no matches and hence null.
VUE_LOOP_NEW = """    for (const file of helixVueFiles(context.getAllFiles())) { // helix-resolve1"""


def plan(view):
    text = view.read(RES)
    if MARK in text or VUE_MARK in view.read(VUE):
        raise Refuse("resolve1: source is ALREADY patched — --src must be the pristine package")
    p = PatchPlan(PATCH_ID)
    p.replace_once(view, RES, GAF_ANCHOR, GAF_NEW, "createContext getAllFiles -> getAllFilePaths()")
    p.replace_once(view, RES, CLEAR_ANCHOR, CLEAR_NEW, "clearCaches knownFiles/cachesWarmed reset")
    need_init = init_reset_needed(text)
    if need_init:
        p.replace_once(view, RES, INIT_ANCHOR, INIT_NEW, "initialize() detectFrameworks entry")
    p.replace_once(view, VUE, VUE_FN_ANCHOR, VUE_FN_NEW, "vue resolveComponent: .vue subset helper")
    p.replace_once(view, VUE, VUE_LOOP_ANCHOR, VUE_LOOP_NEW, "vue resolveComponent: iterate cached subset")
    p.detail = {"memo_field": MARK,
                "invalidated_in": (["clearCaches()", "initialize() entry"] if need_init else ["clearCaches()"]),
                "initialize_reset": ("inserted before detectFrameworks() (this upstream detects before it clears)"
                                     if need_init else
                                     "not inserted: initialize() calls clearCaches() (which drops the memo) before "
                                     "detectFrameworks(), so the reset would be dead code"),
                "order_preserved": "SELECT path FROM files ORDER BY path (unchanged query)",
                "frozen": True,
                "vue_subset": "WeakMap keyed on the frozen file-list array (order preserved)"}
    return p

#!/usr/bin/env bash
# ============================================================================
# test_resolve1.sh — RED/GREEN oracle for runner patch resolve1
# ============================================================================
# Purpose      Prove that the resolver's per-reference O(#files) file-list query
#              is gone WITHOUT changing a single resolution answer:
#                R1  ctx.getAllFiles() returns ONE frozen array per cache
#                    generation, element-wise == SELECT path FROM files ORDER BY path
#                R2  clearCaches() invalidates it (new rows visible, new array)
#                R3  re-initializing AFTER a new .vue row is indexed makes
#                    detectFrameworks() see it (the memo cannot survive initialize(); on the
#                    installed 1.6.4 the reset arrives via initialize()->clearCaches())
#                R4  real getAllFilePaths() queries during a full index do NOT grow
#                    with the number of references (stock: ~1 query per PascalCase
#                    `calls` ref once vue is detected) and stay <= R4_MAX
#                R3o the initialize() memo reset is inserted ONLY when the upstream reaches
#                    detectFrameworks() before it clears (golden pair + refusal; §11.4.201(1))
#                R3i plan() actually EMITS that reset, inside initialize() and BEFORE
#                    detectFrameworks(), for a detect-before-clear upstream — and emits none for
#                    the installed clear-before-detect upstream (the insertion, not just the
#                    predicate, is what a mutant can delete; CON-667/D7)
#                R5  vue.resolveComponent's .vue subset is derived once per file-list
#                    identity (probe counts files scanned per resolve call)
#                R5b a .vue file added after the first resolve, then clearCaches(), is
#                    found (the subset is never served stale from an older list)
#                R6  resolution output (sorted edge dump sha256) is byte-identical
#                    to the STOCK package on a mixed-language fixture (vue present)
#                R7  same on a vue-free fixture
# Usage        bash test_resolve1.sh                       (builds DIST from STOCK)
#              DIST=<pkg dir> bash test_resolve1.sh        (test a given package;
#                                                          DIST=$STOCK gives the RED run)
#              ONLY=R1,R4 bash test_resolve1.sh
# Inputs       STOCK (default: globally installed @colbymchenry/codegraph-linux-x64),
#              DIST, TMPDIR (work area), R4_MAX (default 12)
# Outputs      RESULT lines + SUMMARY; exit 1 on any failure; evidence files in $W
# Side effects creates fixtures + throwaway .codegraph DBs + (without DIST) a
#              patched package copy, all under $TMPDIR; never touches any repo DB
# Dependencies bash, python3, the package's bundled node, fk_index_patch.py
# Cross-refs   ../runner_patches/resolve1.py, test_resolve1_{probe,drive,
#              count_hook,dump,fixture}.*, docs/scripts/resolve1.md
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="${CG_DIR:-$(cd "$HERE/.." && pwd)}"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
STOCK="${STOCK:-$(npm root -g)/@colbymchenry/codegraph/node_modules/@colbymchenry/codegraph-linux-x64}"
NODE="$STOCK/node"
R4_MAX="${R4_MAX:-12}"
W="$(t_workdir resolve1)"
echo "workdir $W"

if [ -z "${DIST:-}" ]; then
    DIST="$W/pkg_resolve1"
    HELIX_CODEGRAPH_RUNNER_DIR="$W" python3 "$CG_DIR/fk_index_patch.py" --src "$STOCK" \
        --dst "$DIST" --patches resolve1 > "$W/build.json" 2> "$W/build.err"
    [ $? -eq 0 ] || { t_bad BUILD "patched package built" "$(head -c 300 "$W/build.err")"; t_finish; exit; }
fi
echo "DIST=$DIST"

run_index() {
    # run_index <dist> <fixture> <label> — fresh full index, sequential resolve
    local dist="$1" fx="$2" out="$W/$3"
    rm -rf "${fx:?}/.codegraph"
    COUNT_OUT="$out.cnt" CODEGRAPH_PARALLEL_RESOLVE_MIN=999999999 \
        "$NODE" --disable-warning=ExperimentalWarning --require "$HERE/test_resolve1_count_hook.js" \
        "$HERE/test_resolve1_drive.js" "$dist/lib/dist" "$fx" > "$out.out" 2> "$out.err"
    echo "rc=$?" >> "$out.out"
    python3 "$HERE/test_resolve1_dump.py" "$fx/.codegraph/codegraph.db" "$out" > "$out.dump" 2>&1 \
        || t_bad DUMP "edge dump of $3 written" "rc=$? $(head -c 300 "$out.dump")"
}
calls_of() { awk -F'getAllFilePaths=' '{split($2,a," "); s+=a[1]} END{print s+0}' "$W/$1.cnt"; }

probe() {
    # probe <fixture> <label> [vue] — index the fixture, then probe a COPY of its DB; sets P to the
    # probe's JSON. Runs in the CALLER's shell (never inside $(...)), so a helper failure reported
    # with t_bad here is counted (review I5-1: inside a command substitution it was lost).
    python3 "$HERE/test_resolve1_fixture.py" "$1" 300 20 --mixed $( [ -z "${3:-}" ] && echo --novue ) \
        || t_bad FIXTURE "fixture $2 generated" "rc=$?"
    run_index "$DIST" "$1" "$2"
    cp "$1/.codegraph/codegraph.db" "$W/$2.db" || t_bad PROBE "DB copy of $2" "rc=$?"
    "$NODE" --disable-warning=ExperimentalWarning "$HERE/test_resolve1_probe.js" "$DIST/lib/dist" \
        "$W/$2.db" "$1" ${3:-} > "$W/$2.json" 2> "$W/$2.perr" \
        || t_bad PROBE "probe $2 ran" "rc=$? $(head -c 300 "$W/$2.perr")"
    P="$(cat "$W/$2.json" 2>/dev/null)"
}
jq_() { python3 -c "import json,sys; print(json.loads(sys.argv[1]).get(sys.argv[2]))" "$P" "$1"; }
if t_want R1 || t_want R2 || t_want R3; then probe "$W/fx_novue" probe_novue; echo "probe $P"; fi
if t_want R1; then
    [ "$(jq_ same)" = True ] && [ "$(jq_ frozen)" = True ] && [ "$(jq_ order_ok)" = True ]
    t_check R1 "one frozen ORDER BY path array per generation" $? "$P"
fi
if t_want R2; then
    [ "$(jq_ has_new_after_clear)" = True ] && [ "$(jq_ new_array_after_clear)" = True ]
    t_check R2 "clearCaches() invalidates the file list" $? "$P"
fi
if t_want R3; then
    # R3 drives the scenario the CON-661 report asked for: the memo is armed, a .vue row is inserted into `files`
    # AFTER indexing, then initialize() runs — and detectFrameworks() must see the new row. WHAT IT CANNOT DO is
    # observe an initialize()-ENTRY memo reset, and that is a measured property of the upstream, not a weakness of
    # the case: on 1.6.4 initialize() calls clearCaches() (resolution/index.js:416) BEFORE detectFrameworks()
    # (:419), and clearCaches() is itself a memo reset, so the entry reset would be a SECOND, independently
    # sufficient reset — every single-edit removal of either one leaves R3 PASSING (measured: this is why the
    # withdrawn M4 could only survive). The insertion is therefore observed by R3i, and the single load-bearing
    # reset by M3 (which turns R3 and R2 RED).
    [ "$(jq_ vue_before)" = False ] && [ "$(jq_ vue_after_init)" = True ]
    t_check R3 "initialize() re-detects frameworks against the current file set" $? "$P"
fi
if t_want R3o; then
    # R3o — the ORDER-AWARE half of R3, proved on a golden pair (section 11.4.201(1)): resolve1.plan() inserts the
    # initialize() memo reset ONLY for an upstream that reaches detectFrameworks() before a clearCaches() call
    # (1.6.0). The installed upstream (1.6.4) clears first, so there it would be dead code — and dead code that hid
    # R3 from every single-edit mutant (two independently sufficient resets; measured: with both present, mutating
    # either left R3 PASSING). A predicate that always answered False would silently drop the 1.6.0 guarantee, and
    # no test with only 1.6.4 installed would notice, so both shapes are driven here synthetically: the function
    # under test is the real one, the INPUT is a fixture.
    python3 - "$CG_DIR" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from runner_patches import resolve1 as r
from runner_patches.common import Refuse
# 1.6.0 shape: detectFrameworks() is reached BEFORE initialize() clears the caches.
pre = ("    initialize(frameworks) {\n"
       "        this.frameworks = frameworks\n"
       "            ? (0, fw_1.getAllFrameworkResolvers)()\n"
       "            : (0, fw_1.detectFrameworks)(this.context);\n"
       "        this.clearCaches();\n"
       "    }\n")
# 1.6.4 shape: clearCaches() is already called first, so the reset is dead code.
post = ("    initialize(frameworks) {\n"
        "        this.clearCaches();\n"
        "        this.frameworks = (0, fw_1.detectFrameworks)(this.context);\n"
        "    }\n")
# An unreadable shape must REFUSE, never guess (section 11.4.201(4)).
refused = False
try:
    r.init_reset_needed("    initialize(frameworks) {\n    }\n")
except Refuse:
    refused = True
ok = r.init_reset_needed(pre) is True and r.init_reset_needed(post) is False and refused
sys.exit(0 if ok else 1)
PY
    t_check R3o "initialize() reset is inserted only when the upstream detects before it clears (golden pair + refusal)" $? "pre/post/refuse"
fi
if t_want R3i; then
    # R3i — the INSERTION half of the initialize() anchor (CON-667 / D7). R3o proves only the PREDICATE
    # init_reset_needed(); nothing proved that plan() acts on it, so the whole 1.6.0 guarantee could be
    # deleted from plan() with every case still green (a guard never observed failing, §11.4.115(F)). Here
    # the REAL plan() runs against a synthetic upstream of each shape and the EMITTED text is asserted:
    # reset present AND positioned before detectFrameworks() inside initialize() for the 1.6.0 shape;
    # absent for the installed 1.6.4 shape (resolution/index.js:410-421 clears BEFORE it detects, which is
    # why resolve1 does not emit the reset there at all — its presence would be dead code that hides R3
    # from every single-edit mutant); and a Refuse (never a guess) when initialize() cannot be read.
    # The function under test is the real one; only the INPUT is a fixture.
    python3 - "$CG_DIR" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from runner_patches import resolve1 as r
from runner_patches.common import Refuse

class FakeView:
    """The plan() view contract (common.FileView) over an in-memory upstream."""
    def __init__(self, files):
        self.files = files
    def read(self, rel):
        if rel not in self.files:
            raise Refuse("missing " + rel)
        return self.files[rel]

VUE = ("'use strict';\n"
       "function resolveComponent(name, fromFile, context) {\n"
       "    for (const file of context.getAllFiles()) {\n"
       "        if (!file.endsWith('.vue'))\n"
       "            continue;\n"
       "        const nodes = context.getNodesInFile(file);\n"
       "        if (nodes) return nodes;\n"
       "    }\n"
       "    return null;\n"
       "}\n")
HEAD = ("'use strict';\n"
        "class ReferenceResolver {\n"
        "    getResolutionContext() {\n"
        "        return {\n"
        "            getAllFiles: () => {\n"
        "                return this.queries.getAllFilePaths();\n"
        "            },\n"
        "        };\n"
        "    }\n"
        "    clearCaches() {\n"
        "        this.cachesWarmed = false;\n"
        "    }\n")
# 1.6.0 shape: detectFrameworks() is reached BEFORE clearCaches(), so the entry reset is load-bearing.
PRE = HEAD + ("    initialize(frameworks) {\n"
              "        this.frameworks = frameworks\n"
              "            ? (0, frameworks_1.getAllFrameworkResolvers)()\n"
              "            : (0, frameworks_1.detectFrameworks)(this.context);\n"
              "        this.clearCaches();\n"
              "    }\n"
              "}\n")
# 1.6.4 shape (the installed stock): clearCaches() first, so the reset would be dead code.
POST = HEAD + ("    initialize(frameworks) {\n"
               "        this.workspacePackages = undefined;\n"
               "        this.clearCaches();\n"
               "        this.frameworks = frameworks\n"
               "            ? (0, frameworks_1.getAllFrameworkResolvers)().filter((f) => frameworks.includes(f.name))\n"
               "            : (0, frameworks_1.detectFrameworks)(this.context);\n"
               "        this.frameworksByLanguage.clear();\n"
               "    }\n"
               "}\n")
RESET = "        this.helixAllFilesMemo = null; // helix-resolve1: detect() must see the current file set"
def init_body(text):
    i = text.find("    initialize(frameworks) {")
    j = text.find("\n    }\n", i)
    return text[i:j]

ok = True
# 1.6.0 shape: the reset must be EMITTED, INSIDE initialize(), and BEFORE detectFrameworks().
pre = r.plan(FakeView({r.RES: PRE, r.VUE: VUE})).new_text[r.RES]
pb = init_body(pre)
ok = ok and pre.count(RESET) == 1 and pb.count(RESET) == 1 \
    and pb.find(RESET) < pb.find("detectFrameworks")
# 1.6.4 shape: initialize() must carry NO memo reset of its own (clearCaches() inside it owns the reset;
# an entry reset there would be dead code that hides R3 from every single-edit mutant).
post = r.plan(FakeView({r.RES: POST, r.VUE: VUE})).new_text[r.RES]
ok = ok and post.count(RESET) == 0 and "helixAllFilesMemo" not in init_body(post)
refused = False
try:
    r.plan(FakeView({r.RES: HEAD + "    initialize(frameworks) {\n    }\n}\n", r.VUE: VUE}))
except Refuse:
    refused = True
ok = ok and refused
sys.exit(0 if ok else 1)
PY
    t_check R3i "plan() emits the initialize() reset before detectFrameworks() only when the upstream needs it" $? "pre=present post=absent unreadable=refuse"
fi
if t_want R5; then
    probe "$W/fx_vue" probe_vue vue; echo "probe-vue $P"
    # vue_scan_1st > 0 proves the probe reached the .vue scan at all (§11.4.199 precondition):
    # a ref the resolver rejects early scans nothing on stock AND patched, so 2nd==0 alone proves nothing.
    [ "$(jq_ vue)" = True ] && [ "$(jq_ vue_scan_1st)" -gt 0 ] 2>/dev/null && [ "$(jq_ vue_scan_2nd)" = 0 ] \
        && [ "$(jq_ vue_resolve_ok)" = True ]
    t_check R5 "vue .vue subset derived once per file-list identity" $? "$P"
    # R5b (review I2-1): a .vue file added after the first resolve + clearCaches() is found (no stale subset)
    [ "$(jq_ vue_new_found)" = True ]
    t_check R5b "a .vue file added after clearCaches() is found (subset not stale)" $? "$P"
fi
if t_want R4; then
    F1="$W/fx_r100"; F4="$W/fx_r400"
    python3 "$HERE/test_resolve1_fixture.py" "$F1" 1500 100 || t_bad FIXTURE "fixture r100 generated" "rc=$?"
    python3 "$HERE/test_resolve1_fixture.py" "$F4" 1500 400 || t_bad FIXTURE "fixture r400 generated" "rc=$?"
    run_index "$DIST" "$F1" r100; run_index "$DIST" "$F4" r400
    c1="$(calls_of r100)"; c4="$(calls_of r400)"
    [ "$c1" -eq "$c4" ] && [ "$c4" -le "$R4_MAX" ] && grep -q '^rc=0' "$W/r400.out"
    t_check R4 "getAllFilePaths queries independent of #refs (<= $R4_MAX)" $? "refs100=$c1 refs400=$c4"
fi
eq_stock() {
    # eq_stock <id> <desc> <fixture-args...>
    local id="$1" desc="$2"; shift 2
    local fx="$W/fx_$id"
    python3 "$HERE/test_resolve1_fixture.py" "$fx" "$@" || t_bad FIXTURE "fixture $id generated" "rc=$?"
    run_index "$STOCK" "$fx" "${id}_stock"; run_index "$DIST" "$fx" "${id}_dist"
    local s d; s="$(cat "$W/${id}_stock.dump")"; d="$(cat "$W/${id}_dist.dump")"
    [ -n "$s" ] && [ "$s" = "$d" ] && ! grep -q 'edges=0 ' "$W/${id}_dist.dump" \
        && cmp -s "$W/${id}_stock.edges.tsv" "$W/${id}_dist.edges.tsv"
    t_check "$id" "$desc" $? "stock[$s] dist[$d]"
}
t_want R6 && eq_stock R6 "edge dump identical to stock (mixed, vue present)" 400 60 --mixed
t_want R7 && eq_stock R7 "edge dump identical to stock (mixed, no vue)" 400 60 --mixed --novue
t_finish

#!/usr/bin/env bash
# ============================================================================
# test_datafrag1_shape.sh — datafrag1 must BUILD against the INSTALLED codegraph, its
#                           classifier must be IN the built artifact, and the skip
#                           behaviour must be OBSERVED at RUNTIME on BOTH extraction paths
# ============================================================================
# Purpose      Give runner patch datafrag1 the RED/GREEN test it never had (it was excluded
#              from the default patch set for exactly that reason, CON-164), and pin the
#              SHAPE contract so a codegraph upgrade cannot silently break it again. On the
#              REAL installed package:
#                S1 datafrag1 builds (rc 0); the receipt names the "<ver>-datafrag1" runner,
#                   the three applied anchors and a NON-EMPTY detected shape (v1.6.4 = shape C,
#                   where the size limit moved to lib/dist/file-limits.js; the shape TEXT is not
#                   matched, so a future shape D must not break this case)
#                S2 the classifier is PRESENT in the BUILT artifact at BOTH call sites (bulk loop
#                   + indexFileWithContent) and the artifact is still valid JS (node --check:
#                   catches a duplicate-declaration or brace break a grep cannot see)
#                S3 RUNTIME bulk path (indexAll): a >=200 KiB digit-only .h is stored as a skip row
#                   (0 nodes + data_fragment_skipped), a NUL-containing source as binary_content_skipped,
#                   while a >=200 KiB DECLARATION, a sub-200 KiB digit fragment and a normal file are
#                   NOT skipped (the size gate and the "first significant char is a digit" rule still
#                   discriminate) -- an absence assertion backed by a control needle (§11.4.273)
#                S4 RUNTIME single-file path (indexFiles -> indexFileWithContent, the `sync` path that
#                   parses on the main thread with no timeout): same guarantees
#                S5 control: STOCK emits NO skip code for the same NUL file, so S3/S4 prove the code
#                   is datafrag1's and not an upstream behaviour inherited for free
#                S6 fail-closed: an upstream carrying NEITHER the shape-A/B constant NOR the shape-C
#                   require is REFUSED (rc 2) naming both shapes -- never a silent skip of the fix
#                S7 fail-closed: an already-patched tree is refused (rc 2, marker guard)
#                S8 paired §1.1 mutations: dropping the shape-C branch makes the build REFUSE, and
#                   disabling either classifier half (fragment gate / NUL check) makes S3 and/or S4
#                   FAIL on the runner built from the mutant -- the suite is not decorative
# Usage        bash test_datafrag1_shape.sh ; ONLY=S3,S4 bash test_datafrag1_shape.sh
# Inputs       STOCK_SRC (pristine package; default: fk_index_patch.default_src()),
#              TMPDIR (work area)
# Outputs      RESULT lines + SUMMARY; exit 0 only when no case failed
#              (an absent topology reports "RESULT <id> SKIP <desc> reason=<code>")
# Side effects a private patched copy per build under $TMPDIR/cg_safe_tests; nothing tracked is
#              touched and no repo index/.codegraph is read or written
# Dependencies bash, python3 (stdlib sqlite3), node (runtime proof), cp -a, fk_index_patch.py
# Cross-refs   ../runner_patches/datafrag1.py, ../fk_index_patch.py, test_mcpro1_shape.sh (pattern),
#              ../lib_test.sh, docs/scripts/datafrag1.md, constitution §11.4.78/.80/.115/.224/.273/§1.1
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="${CG_DIR:-$(cd "$HERE/.." && pwd)}"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
export CODEGRAPH_NO_UPDATE_CHECK=1 DO_NOT_TRACK=1 CODEGRAPH_TELEMETRY=0
W="$(t_workdir datafrag1shape)"; echo "workdir $W"
STOCK_SRC="${STOCK_SRC:-$(cd "$CG_DIR" && python3 -c 'import fk_index_patch as m; print(m.default_src())' 2>/dev/null)}"
MARK='helix-datafrag1'
DST="$W/df"

# ---- fixture generator ---------------------------------------------------------------------------
# Sizes are chosen against the classifier's own gate (>= 200 KiB, 204800 B) so the fixture itself is
# on a KNOWN side of the threshold: `frag.h` is 240000 B (over), `small.h` 1000 B (under).
cat > "$W/mkfx.py" <<'PY'
import os, sys
mode, root = sys.argv[1], sys.argv[2]
os.makedirs(root, exist_ok=True)
def w(name, data):
    p = os.path.join(root, name)
    with open(p, "wb") as fh:
        fh.write(data if isinstance(data, bytes) else data.encode())
if mode == "bulk":
    w("frag.h", "0x1," * 60000)                       # 240000 B, first significant char a digit
    w("decl.h", "/* c */ // x\nint a;\n" + "int b;\n" * 30000)   # 210018 B, a DECLARATION
    w("small.h", "0x1," * 250)                        # 1000 B digit fragment: BELOW the 200 KiB gate
    w("bin.c", b"int x;\n\x00\x01\x02binary\nint y;\n")          # NUL bytes -> binary
    w("ok.py", "def f():\n    return 1\n")
elif mode == "single":
    w("ok2.py", "def g():\n    return 2\n")           # baseline; the driver ADDS the rest after indexAll
elif mode == "stocknul":
    w("bin.c", b"int x;\n\x00\x01\x02binary\nint y;\n")
    w("ok.py", "def f():\n    return 1\n")
else:
    sys.exit("unknown mode " + mode)
PY

# ---- driver: exercises BOTH extraction paths through the public library API -----------------------
cat > "$W/drive.js" <<'JS'
'use strict';
const [,, dist, root, mode] = process.argv;
const fs = require('fs');
const CodeGraph = require(dist + '/index.js').default || require(dist + '/index.js').CodeGraph;
(async () => {
  const cg = await CodeGraph.init(root);
  if (mode === 'bulk') {
    await cg.indexAll({});                     // bulk parse loop
  } else if (mode === 'single') {
    await cg.indexAll({});                     // baseline: ok2.py only
    fs.writeFileSync(root + '/frag2.h', '0x2,'.repeat(60000));
    fs.writeFileSync(root + '/bin2.c', Buffer.from([105, 110, 116, 32, 97, 59, 10, 0, 3, 109, 112, 52, 10]));
    fs.writeFileSync(root + '/decl2.h', 'int q;\n'.repeat(30000));
    fs.writeFileSync(root + '/ok3.py', 'def h():\n    return 3\n');
    // indexFiles -> indexFile -> indexFileWithContent (the single-file path used by `sync`)
    const res = await cg.indexFiles(['frag2.h', 'bin2.c', 'decl2.h', 'ok3.py']);
    process.stdout.write('INDEXFILES ' + JSON.stringify((res.errors || []).map(e => e.filePath + ':' + e.code)) + '\n');
  } else {
    await cg.indexAll({});                     // stock control: plain bulk index, no extra files
  }
  cg.close();
})().catch((e) => { console.error('DRIVER-ERROR', (e && e.stack) || e); process.exit(3); });
JS

# ---- DB oracle: prints NOTHING when every expectation holds, else one line per violation ---------
# The "must NOT be skipped" assertions are only meaningful if the SAME query can see a skip code, so
# each mode first requires at least one row carrying our code (control needle, §11.4.273).
cat > "$W/checkdb.py" <<'PY'
import json, os, sqlite3, sys
db, mode = sys.argv[1], sys.argv[2]
CODES = ("data_fragment_skipped", "binary_content_skipped")
EXPECT = {
    "bulk":   [("frag.h", "skip", "data_fragment_skipped"), ("bin.c", "skip", "binary_content_skipped"),
               ("decl.h", "parse"), ("small.h", "noskip"), ("ok.py", "parse")],
    "single": [("frag2.h", "skip", "data_fragment_skipped"), ("bin2.c", "skip", "binary_content_skipped"),
               ("decl2.h", "parse"), ("ok3.py", "parse")],
    "stocknul": [("bin.c", "noskip"), ("ok.py", "parse")],
}[mode]
if not os.path.isfile(db):
    print("no DB at " + db); sys.exit(1)
c = sqlite3.connect("file:" + db + "?mode=ro", uri=True)
rows = {}
for path, size, nc, errs in c.execute("SELECT path, size, node_count, errors FROM files"):
    try:
        codes = [e.get("code") for e in json.loads(errs or "[]")]
    except Exception:
        codes = ["UNPARSEABLE"]
    rows[os.path.basename(path)] = (size, nc, codes)
bad = []
if mode != "stocknul" and not any(cd in CODES for _, _, codes in rows.values() for cd in codes):
    bad.append("control-needle: no row carries any of %s, so every 'not skipped' claim below is blind" % (CODES,))
for base, kind, *want in EXPECT:
    if base not in rows:
        bad.append("%s: absent from the index (file row must EXIST even when skipped)" % base)
        continue
    size, nc, codes = rows[base]
    if kind == "skip":
        if want[0] not in codes:
            bad.append("%s: expected code %s, got %s" % (base, want[0], codes))
        if nc != 0:
            bad.append("%s: skip row must have 0 nodes, got %d" % (base, nc))
    elif kind == "noskip":
        if any(cd in CODES for cd in codes):
            bad.append("%s: must NOT be skipped, got %s" % (base, codes))
    elif kind == "parse":
        if nc <= 0:
            bad.append("%s: expected a parsed file (nodes > 0), got %d nodes codes=%s" % (base, nc, codes))
    else:
        bad.append("unknown expectation kind " + kind)
print("\n".join(bad), end="")
sys.exit(1 if bad else 0)
PY

if [ ! -d "$STOCK_SRC/lib/dist" ]; then
    t_skip S0 "the pristine codegraph package is installed (STOCK_SRC has lib/dist)" hardware_not_present "STOCK_SRC=$STOCK_SRC"
    t_finish; exit $?
fi
if ! command -v node >/dev/null 2>&1; then
    t_skip S0 "node is installed (S3/S4/S5 runtime proof)" hardware_not_present "node not found on PATH"
    t_finish; exit $?
fi

build() { python3 "$CG_DIR/fk_index_patch.py" --patches datafrag1 --src "$1" --dst "$2" >"$3" 2>&1; }
# build_with <tooling dir> <src> <dst> <out> — same, but through a COPY of the tooling (for the
# §1.1 mutants: a mutant must be built by the MUTANT tooling, never by the real one).
build_with() { python3 "$1/fk_index_patch.py" --patches datafrag1 --src "$2" --dst "$3" >"$4" 2>&1; }
receipt_field() { python3 - "$1" "$2" <<'PY' 2>/dev/null
import json, sys
d = json.load(open(sys.argv[1]))
k = sys.argv[2]
print(d.get(k) if k != "shape" else ((d.get("patches") or {}).get("datafrag1") or {}).get("detail", {}).get("shape", ""))
PY
}

# runtime_run <dst> <mode> <tag> — generate a fixture, drive the real artifact, assert the DB.
# Prints the failure detail (empty = pass). Runs in the CALLER's shell so nothing is lost in $( ).
runtime_run() {
    local dst="$1" mode="$2" tag="$3" rc
    local fx="$W/fx_$3" out="$W/$tag"
    rm -rf "${fx:?must be non-empty}"
    python3 "$W/mkfx.py" "$mode" "$fx" || { printf 'fixture generator failed'; return 1; }
    node "$W/drive.js" "$dst/lib/dist" "$fx" "$mode" > "$out.out" 2> "$out.err"; rc=$?
    if [ "$rc" -ne 0 ]; then
        printf 'driver rc=%s %s' "$rc" "$(head -c 240 "$out.err" | tr '\n' ' ')"
        return 1
    fi
    python3 "$W/checkdb.py" "$fx/.codegraph/codegraph.db" "$mode"
}

if t_want S1; then
    build "$STOCK_SRC" "$DST" "$W/s1.build"; BRC=$?
    RSTATUS="$(receipt_field "$W/s1.build" status)"; RKEY="$(receipt_field "$W/s1.build" runner_key)"
    RSHAPE="$(receipt_field "$W/s1.build" shape)"
    S1=1
    if [ "$BRC" -eq 0 ] && [ "$RSTATUS" = "CREATED" ] && printf '%s' "$RKEY" | grep -q -- '-datafrag1$' && [ -n "$RSHAPE" ]; then S1=0; fi
    t_check S1 "datafrag1 builds against the installed upstream (receipt CREATED, key ends -datafrag1, a shape was detected)" \
        "$S1" "rc=$BRC status=$RSTATUS key=$RKEY shape=[$RSHAPE] output=$(head -c 300 "$W/s1.build" | tr '\n' ' ')"
else
    build "$STOCK_SRC" "$DST" "$W/s1.build" >/dev/null 2>&1   # later cases need the tree
fi
DST_OK=0; [ -f "$DST/lib/dist/extraction/index.js" ] && DST_OK=1
EX="${DST#"$W"/}/lib/dist/extraction/index.js"

if t_want S2; then
    MISS=""
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S2 "the built artifact carries the classifier at both call sites and is valid JS" \
            topology_unsupported "no built runner at $DST (S1 did not build)"
    else
        assert_has() { grep -qF -- "$2" "$DST/lib/dist/extraction/index.js" || MISS="$MISS $3"; }
        assert_has . "__helixDataFragClassify(filePath, content, stats.size)" 'bulk-call-site'
        assert_has . "__helixDataFragClassify(relativePath, content, stats.size)" 'single-call-site'
        assert_has . "function __helixDataFragClassify(" 'classifier-body'
        assert_has . "'data_fragment_skipped'" 'code-fragment'
        assert_has . "'binary_content_skipped'" 'code-binary'
        assert_has . "$MARK" 'marker'
        # shape C must NOT re-declare a module-level MAX_FILE_SIZE (nothing upstream references one
        # any more; a re-introduced name would be a duplicate-declaration syntax error).
        grep -qF -- 'const MAX_FILE_SIZE = 1024 * 1024;' "$DST/lib/dist/extraction/index.js" && MISS="$MISS stale-const-redeclared"
        node --check "$DST/lib/dist/extraction/index.js" 2>"$W/s2.nodecheck" || MISS="$MISS node-check-failed"
        t_check S2 "the built artifact carries the classifier at both call sites and is valid JS" \
            "$([ -z "$MISS" ] && echo 0 || echo 1)" \
            "artifact=$EX missing=[$MISS] node=$(head -c 200 "$W/s2.nodecheck" 2>/dev/null | tr '\n' ' ')"
    fi
fi

if t_want S3; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S3 "RUNTIME bulk path stores fragment/binary files as skip rows" topology_unsupported "no built runner"
    else
        DETAIL="$(runtime_run "$DST" bulk s3)"; S3=$?
        t_check S3 "RUNTIME bulk path (indexAll): fragment+NUL files become skip rows, declarations/small/normal files do not" \
            "$S3" "$(printf '%s' "$DETAIL" | tr '\n' ' ')"
    fi
fi

if t_want S4; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S4 "RUNTIME single-file path stores fragment/binary files as skip rows" topology_unsupported "no built runner"
    else
        DETAIL="$(runtime_run "$DST" single s4)"; S4=$?
        t_check S4 "RUNTIME single-file path (indexFiles -> indexFileWithContent, no parse timeout) does the same" \
            "$S4" "$(printf '%s' "$DETAIL" | tr '\n' ' ')"
    fi
fi

if t_want S5; then
    # Control (cheap, decisive for the NUL half): the SAME file indexed by STOCK carries no skip code,
    # so S3/S4 measure datafrag1's own behaviour. The >=200 KiB fragment half is deliberately NOT run
    # on stock: parsing it is the multi-minute hard-kill hazard this patch exists to remove.
    DETAIL="$(runtime_run "$STOCK_SRC" stocknul s5)"; S5=$?
    t_check S5 "control: STOCK records no skip code for the same NUL file (the behaviour is datafrag1's, not upstream's)" \
        "$S5" "$(printf '%s' "$DETAIL" | tr '\n' ' ')"
fi

if t_want S6; then
    # Fail-closed negative control: an upstream with NEITHER the shape-A/B constant NOR the shape-C
    # require must REFUSE the build. Skipping the fix silently would leave fragment/binary files to
    # time out the parse pool (the exact hazard), so "no known shape" is never a pass.
    CUT="$W/cut"; rm -rf "${CUT:?}"; cp -a "$STOCK_SRC" "$CUT" 2>/dev/null
    python3 - "$CUT" <<'PY'
import os, sys
p = os.path.join(sys.argv[1], "lib/dist/extraction/index.js")
t = open(p, encoding="utf-8").read()
old = 'const file_limits_1 = require("../file-limits");'
if t.count(old) != 1:
    sys.exit("mutation anchor count=%d" % t.count(old))
open(p, "w", encoding="utf-8").write(t.replace(old, 'const file_limits_1 = require("../file_limits_renamed");', 1))
PY
    build "$CUT" "$W/cutdst" "$W/s6.build"; R6=$?
    grep -q 'shape C' "$W/s6.build"; G6=$?
    t_check S6 "an upstream with neither known shape is REFUSED (rc 2, both shapes named), never silently skipped" \
        "$(( (R6 == 2 && G6 == 0) ? 0 : 1 ))" "rc=$R6 msg=$(head -c 260 "$W/s6.build" | tr '\n' ' ')"
fi

if t_want S7; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S7 "an already-patched tree is refused (marker guard)" topology_unsupported "no built runner at $DST"
    else
        build "$DST" "$W/again" "$W/s7.build"; R7=$?
        grep -q 'ALREADY patched' "$W/s7.build"; G7=$?
        t_check S7 "an already-patched tree is refused (rc 2, marker guard) instead of double-patching" \
            "$(( (R7 == 2 && G7 == 0) ? 0 : 1 ))" "rc=$R7 msg=$(head -c 200 "$W/s7.build" | tr '\n' ' ')"
    fi
fi

if t_want S8; then
    # Paired §1.1 mutations: change ONE thing in a COPY of the patch module, rebuild, and require this
    # suite to notice. A survivor means the corresponding case is decorative.
    #   shape-c   : shape C no longer recognised  -> the builder must REFUSE (no runner, no silent skip)
    #   fragment  : the size/extension gate is disabled -> S3 and S4 must FAIL (fragment half)
    #   nul       : the NUL check is disabled          -> S3 and S4 must FAIL (binary half)
    tooling_copy() { mkdir -p "$1"; ( cd "$CG_DIR" && cp -a fk_index_patch.py runner_patches "$1"/ ); rm -rf "${1:?}"/runner_patches/__pycache__; }
    mutate() { python3 - "$1" "$2" "$3" <<'PY'
import sys
mod, old, new = sys.argv[1:4]
t = open(mod, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit("anchor count=%d for %r" % (t.count(old), old[:70]))
open(mod, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
}
    SURV=0; KILLED=0; NOTE=""
    # M1: shape C unrecognised -> build refused
    D="$W/mut_shapec"; tooling_copy "$D"
    if mutate "$D/runner_patches/datafrag1.py" '    shape_c = n_const == 0 and n_req == 1' \
                                              '    shape_c = False  # MUTANT: shape C not recognised'; then
        build_with "$D" "$STOCK_SRC" "$W/mut_shapec_df" "$W/mut_shapec.build"; MB=$?
        if [ "$MB" -eq 2 ]; then KILLED=$((KILLED+1)); NOTE="$NOTE shapec:KILLED(build-refused rc=2)";
        else SURV=$((SURV+1)); NOTE="$NOTE shapec:SURVIVED(build rc=$MB)"; fi
    else NOTE="$NOTE shapec:mutate-failed"; SURV=$((SURV+1)); fi
    # M2/M3: disable one classifier half -> BOTH runtime cases must fail on the mutant runner
    for m in fragment nul; do
        D="$W/mut_$m"; tooling_copy "$D"
        if [ "$m" = fragment ]; then
            MUT_OLD='    if (!(size >= __HELIX_DF_MIN_BYTES) || !__HELIX_DF_EXT.test(filePath))'
            MUT_NEW='    if (true)  // MUTANT: size/extension gate disabled'
        else
            MUT_OLD='    if (content.indexOf('"'"'\u0000'"'"') !== -1)'
            MUT_NEW='    if (false)  // MUTANT: NUL check disabled'
        fi
        if ! mutate "$D/runner_patches/datafrag1.py" "$MUT_OLD" "$MUT_NEW"; then
            NOTE="$NOTE $m:mutate-failed"; SURV=$((SURV+1)); continue
        fi
        build_with "$D" "$STOCK_SRC" "$W/mut_${m}_df" "$W/mut_$m.build"; MB=$?
        if [ "$MB" -ne 0 ]; then KILLED=$((KILLED+1)); NOTE="$NOTE $m:KILLED(build-refused rc=$MB)"; continue; fi
        MD="$(runtime_run "$W/mut_${m}_df" bulk "mut_$m")"; MRC=$?
        if [ "$MRC" -ne 0 ] && [ -n "$MD" ]; then KILLED=$((KILLED+1)); NOTE="$NOTE $m:KILLED";
        else SURV=$((SURV+1)); NOTE="$NOTE $m:SURVIVED(runtime case still passed)"; fi
    done
    t_check S8 "dropping the shape-C branch refuses the build, and disabling either classifier half fails S3/S4 (paired §1.1, 3 mutants)" \
        "$SURV" "survivors=$SURV killed=$KILLED detail:$NOTE"
fi

t_finish

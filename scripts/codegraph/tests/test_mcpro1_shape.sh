#!/usr/bin/env bash
# ============================================================================
# test_mcpro1_shape.sh — mcpro1 must BUILD against the INSTALLED codegraph, and its
#                        read-only guarantees must be present in the built runner
# ============================================================================
# Purpose      Guard the runner-patch SHAPE contract (CON-637). A codegraph upgrade
#              that moves or rewrites the anchors makes mcpro1 refuse to build
#              ("anchor ... occurs 0x — upstream shape changed, re-derive the patch"),
#              and then every read-only MCP path degrades. This suite asserts, on the
#              REAL installed package:
#                S1 mcpro1 builds (rc 0) and its receipt names the "<ver>-mcpro1" runner,
#                   the applied patch set, and the detected upstream shape
#                S2 every read-only guarantee is PRESENT in the BUILT runner (db open
#                   read-only + never migrate, initialize throws, no write lock, no
#                   watcher, no catch-up sync, no writer slot, no writable fallback
#                   engine, every engine forced read-only) and, at RUNTIME, the daemon
#                   opt-out is forced true
#                S3 fail-closed: an already-patched tree is refused (marker guard)
#                S4 fail-closed: an upstream where the daemon opt-out no longer exists
#                   in ANY known location is REFUSED, never silently skipped
#                S5 at RUNTIME the built runner refuses `index` (exit 78) and still
#                   answers `--version` (exit 0)
#                S6 paired §1.1 mutation proof: removing any ONE guarantee from the
#                   patch module makes S2 FAIL on the runner built from it
# Usage        bash test_mcpro1_shape.sh ; ONLY=S2 bash test_mcpro1_shape.sh
# Inputs       STOCK_SRC (the pristine package; default: fk_index_patch.default_src()),
#              TMPDIR
# Outputs      RESULT lines + SUMMARY; exit 0 only when no case failed
#              (a case whose topology is absent reports "RESULT <id> SKIP <desc> reason=<code>")
# Side effects a private patched copy under $TMPDIR/cg_safe_tests; nothing tracked is touched
# Dependencies bash, python3, node (S2's runtime probe + S5), git
# Cross-refs   ../runner_patches/mcpro1.py, ../fk_index_patch.py, test_codegraph_mcp.sh,
#              test_mcp_readonly.sh, docs/scripts/mcpro1.md, constitution §11.4.79/.80/.224/§1.1
# ============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="${CG_DIR:-$(cd "$HERE/.." && pwd)}"
. "$HERE/lib_test.sh"
export CODEGRAPH_NO_UPDATE_CHECK=1 DO_NOT_TRACK=1 CODEGRAPH_TELEMETRY=0
W="$(t_workdir mcpro1shape)"; echo "workdir $W"
STOCK_SRC="${STOCK_SRC:-$(cd "$CG_DIR" && python3 -c 'import fk_index_patch as m; print(m.default_src())' 2>/dev/null)}"
MARK='helix-mcpro1'

if [ ! -d "$STOCK_SRC/lib/dist" ]; then
    t_skip S0 "the pristine codegraph package is installed (STOCK_SRC has lib/dist)" hardware_not_present "STOCK_SRC=$STOCK_SRC"
    t_finish; exit $?
fi
if ! command -v node >/dev/null 2>&1; then
    t_skip S0 "node is installed (S2 runtime probe, S5 CLI allowlist)" hardware_not_present "node not found on PATH"
    t_finish; exit $?
fi

DST="$W/ro"
build() { python3 "$CG_DIR/fk_index_patch.py" --patches mcpro1 --src "$1" --dst "$2" >"$3" 2>&1; }

s2_assert() {
    # s2_assert <built runner dir> — print the missing read-only guarantees (empty = all present).
    # Asserts EFFECTS the runner must show, never the anchor text the patch consumed.
    local dst="$1" MISS="" f DAEMON DP
    if [ ! -d "$dst/lib/dist" ]; then printf 'no-built-runner'; return 1; fi
    has() { grep -qF -- "$2" "$dst/$1" || MISS="$MISS $3"; }
    has lib/dist/db/index.js   'helixLegacyOpen'                            'db-open-wrapper'
    has lib/dist/db/index.js   'readOnly: true'                             'db-open-readonly'
    has lib/dist/db/index.js   'helixLegacyInitialize'                      'initialize-throws'
    has lib/dist/utils.js      'helixLegacyAcquire'                         'lock-acquire-throws'
    has lib/dist/utils.js      'helixLegacyRelease'                         'lock-release-noop'
    has lib/dist/mcp/engine.js 'helixLegacyStartWatching'                   'watcher-noop'
    has lib/dist/mcp/engine.js 'helixLegacyCatchUpSync'                     'catchupsync-noop'
    has lib/dist/mcp/engine.js 'readOnly: true, watch: false, queryPool: false' 'engine-forced-readonly'
    has lib/dist/mcp/index.js  'helixLegacyMakeFallbackEngine'              'fallback-readonly'
    has lib/dist/mcp/index.js  'const writerRoot = null;'                   'no-writer-slot'
    for f in lib/dist/db/index.js lib/dist/utils.js lib/dist/mcp/engine.js lib/dist/mcp/index.js lib/dist/bin/codegraph.js; do
        has "$f" "$MARK" "marker-$f"
    done
    # RUNTIME proof of the daemon opt-out (not a grep): with CODEGRAPH_NO_DAEMON unset, the patched
    # daemon opt-out must answer true, i.e. `serve --mcp` can never spawn or attach a daemon.
    DP=""
    for f in "$dst/lib/dist/mcp/daemon-paths.js" "$dst/lib/dist/mcp/index.js"; do
        if [ -f "$f" ]; then has "${f#"$dst"/}" "$MARK" "marker-${f#"$dst"/}"; fi
    done
    [ -f "$dst/lib/dist/mcp/daemon-paths.js" ] && DP="$dst/lib/dist/mcp/daemon-paths.js" || DP="$dst/lib/dist/mcp/index.js"
    DAEMON="$(env -u CODEGRAPH_NO_DAEMON node -e '
const m = require(process.argv[1]);
process.stdout.write(typeof m.daemonOptOutSet === "function" ? String(m.daemonOptOutSet()) : "no-export");
' "$DP" 2>/dev/null)"
    [ "$DAEMON" = "true" ] || MISS="$MISS daemon-optout-runtime($(basename "$DP")=$DAEMON)"
    printf '%s' "$MISS"
    [ -z "$MISS" ]
}

if t_want S1; then
    build "$STOCK_SRC" "$DST" "$W/s1.build"; BRC=$?
    RKEY="$(python3 - "$W/s1.build" <<'PY' 2>/dev/null
import json, sys
d = json.load(open(sys.argv[1]))
print("%s|%s|%s" % (d.get("status"), d.get("runner_key"),
                    ((d.get("patches") or {}).get("mcpro1") or {}).get("detail", {}).get("shape", "")))
PY
)"
    # receipt must be CREATED | <key ending -mcpro1> | <a NON-EMPTY detected shape>; BRE, so `|` is a
    # literal separator. The shape TEXT is not matched on purpose: a future shape D must not break S1.
    S1=1
    [ "$BRC" -eq 0 ] && printf '%s' "$RKEY" | grep -q '^CREATED|.*-mcpro1|.' && S1=0
    t_check S1 "mcpro1 builds against the installed upstream (receipt names the -mcpro1 runner and the detected shape)" \
        "$S1" "rc=$BRC receipt=[$RKEY] output=$(head -c 300 "$W/s1.build" | tr '\n' ' ')"
else
    build "$STOCK_SRC" "$DST" "$W/s1.build" >/dev/null 2>&1   # later cases need the tree
fi
DST_OK=0; [ -d "$DST/lib/dist" ] && DST_OK=1

if t_want S2; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S2 "the built runner carries every read-only guarantee" topology_unsupported "no built runner at $DST (S1 did not build)"
    else
        MISS="$(s2_assert "$DST")"; S2=$?
        t_check S2 "the built runner carries every read-only guarantee (source shapes + daemon opt-out forced true at runtime)" \
            "$S2" "missing=[$MISS]"
    fi
fi

if t_want S3; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S3 "an already-patched tree is refused (marker guard)" topology_unsupported "no built runner at $DST"
    else
        build "$DST" "$W/again" "$W/s3.build"; R3=$?
        grep -q 'ALREADY patched' "$W/s3.build"; G3=$?
        t_check S3 "an already-patched tree is refused (rc 2, marker guard) instead of double-patching" \
            "$(( (R3 == 2 && G3 == 0) ? 0 : 1 ))" "rc=$R3 msg=$(head -c 200 "$W/s3.build" | tr '\n' ' ')"
    fi
fi

if t_want S4; then
    # Fail-closed negative control: an upstream in which the daemon opt-out exists nowhere we know
    # how to patch must REFUSE the build. Silently skipping that guarantee would leave a "read-only"
    # runner that can still spawn a writing daemon.
    CUT="$W/cut"; rm -rf "${CUT:?must be non-empty}"; cp -a "$STOCK_SRC" "$CUT" 2>/dev/null
    python3 - "$CUT" <<'PY'
import os, sys
cut = sys.argv[1]
for rel in ("lib/dist/mcp/index.js", "lib/dist/mcp/daemon-paths.js"):
    p = os.path.join(cut, rel)
    if not os.path.isfile(p):
        continue
    t = open(p, encoding="utf-8").read()
    if "function daemonOptOutSet() {" in t:
        open(p, "w", encoding="utf-8").write(t.replace("function daemonOptOutSet() {", "function helixRenamedDaemonOptOut() {"))
PY
    build "$CUT" "$W/cutdst" "$W/s4.build"; R4=$?
    grep -q 'daemonOptOutSet' "$W/s4.build"; G4=$?
    t_check S4 "an upstream where the daemon opt-out declaration is gone is REFUSED (rc 2), never silently skipped" \
        "$(( (R4 == 2 && G4 == 0) ? 0 : 1 ))" "rc=$R4 msg=$(head -c 240 "$W/s4.build" | tr '\n' ' ')"
fi

if t_want S5; then
    if [ "$DST_OK" -eq 0 ]; then
        t_skip S5 "the built runner refuses index (78) and answers --version (0)" topology_unsupported "no built runner at $DST"
    else
        mkdir -p "$W/s5proj"
        # The direct-stock invocation below is the SUBJECT UNDER TEST, not a bypass: $DST is the runner this
        # test just BUILT from the patch, and S5 asserts that runner REFUSES 'index'. Removing the call to
        # satisfy the guard would delete the assertion (section 11.4.201(1)): the guard is told here.
        ( cd "$W/s5proj" && "$DST/bin/codegraph" index >/dev/null 2>"$W/s5.err" ); I=$?  # codegraph-guard: allow S5 invokes the built read-only runner as its subject under test
        "$DST/bin/codegraph" --version >/dev/null 2>&1; V=$?
        grep -q 'READ-ONLY' "$W/s5.err"; G=$?
        t_check S5 "the built runner refuses 'index' (exit 78, names READ-ONLY) and answers '--version' (exit 0)" \
            "$(( (I == 78 && G == 0 && V == 0) ? 0 : 1 ))" "index_rc=$I version_rc=$V msg=$(head -c 200 "$W/s5.err" | tr '\n' ' ')"
    fi
fi

if t_want S6; then
    # Paired §1.1 mutation: remove ONE guarantee from a COPY of the patch module, rebuild, and
    # require S2 to catch it. A survivor means S2 is blind to that guarantee (decorative test).
    tooling_copy() { mkdir -p "$1"; ( cd "$CG_DIR" && cp -a fk_index_patch.py runner_patches "$1"/ ); rm -rf "${1:?}:?}"/runner_patches/__pycache__; }
    mutate() { python3 - "$1" "$2" "$3" <<'PY'
import sys
mod, old, new = sys.argv[1:4]
t = open(mod, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit("anchor count=%d for %r" % (t.count(old), old[:60]))
open(mod, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
}
    SURV=0; KILLED=0; NOTE=""
    for m in engine daemon; do
        D="$W/mut_$m"; tooling_copy "$D"
        if [ "$m" = engine ]; then
            mutate "$D/runner_patches/mcpro1.py" '        p.replace_once(view, ENGINE, ENGINE_OPTS_ANCHOR_C, ENGINE_OPTS_NEW_C,
                       "MCPEngine options -> every engine read-only (no watch/pool/writer lock)")' \
                                                   '        pass  # MUTANT: engine read-only guarantee removed' || { NOTE="$NOTE $m:mutate-failed"; SURV=$((SURV+1)); continue; }
        else
            mutate "$D/runner_patches/mcpro1.py" '        p.replace_once(view, MCPDP, DAEMON_ANCHOR_C, DAEMON_NEW, "daemonOptOutSet -> always direct")' \
                                                   '        pass  # MUTANT: daemon opt-out guarantee removed' || { NOTE="$NOTE $m:mutate-failed"; SURV=$((SURV+1)); continue; }
        fi
        python3 "$D/fk_index_patch.py" --patches mcpro1 --src "$STOCK_SRC" --dst "$W/mut_${m}_ro" >"$W/mut_$m.build" 2>&1; MB=$?
        if [ "$MB" -ne 0 ]; then KILLED=$((KILLED+1)); NOTE="$NOTE $m:build-refused(rc=$MB)"; continue; fi
        s2_assert "$W/mut_${m}_ro" >"$W/mut_$m.miss" 2>&1; SA=$?
        if [ "$SA" -ne 0 ]; then KILLED=$((KILLED+1)); NOTE="$NOTE $m:KILLED"; else SURV=$((SURV+1)); NOTE="$NOTE $m:SURVIVED"; fi
    done
    t_check S6 "removing a single read-only guarantee from the patch module makes S2 FAIL (paired §1.1, 2 mutants)" \
        "$SURV" "survivors=$SURV killed=$KILLED detail:$NOTE"
fi

t_finish

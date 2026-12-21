#!/usr/bin/env bash
# ============================================================================
# test_unit_safe.sh — UNIT tests for codegraph_safe.sh (stub binaries only)
# ============================================================================
# Purpose      Prove every refusal / routing / verification branch of the
#              launcher with STUB codegraph binaries (stubs are allowed ONLY in
#              unit tests, constitution §11.4.27). Written BEFORE the launcher
#              (§11.4.224 / §11.4.115 test-first): the RED run is recorded in
#              ../TEST_EVIDENCE.txt.
# Usage        bash test_unit_safe.sh            (all cases)
#              ONLY=U01,U10 bash test_unit_safe.sh (subset — mutation harness)
#              CG_DIR=<dir> selects the code under test (default: ..)
# Inputs       tests/fixtures/stub_cg (node stub carrying the real process
#              identity: argv0=node, script=*/lib/dist/bin/codegraph.js),
#              tests/fixtures/stub_{patch,probe}_tool.sh
# Outputs      RESULT lines (lib_test.sh); exit 1 when any case fails
# Side effects creates/removes work dirs under $TMPDIR/cg_safe_tests; starts and
#              reaps short-lived stub processes (identity-checked before signals)
# Dependencies bash, node (node:sqlite), python3
# Cross-refs   ../codegraph_safe.sh, run_all.sh, test_mutation.sh
# U64         the preflight's REAL df read (no stub df; memory faked): free_bytes numeric, equal to an
#             independent df of the same target (review I3-1)
# U65         the preflight's df read names the target path itself (stub df logs its argument; review I3-4,
#             reviewer mutant N3b: df on $HOME passed U64 because HOME and the target share a filesystem)
# U47-U63     consumer-data MemAvailable floor (limits file key min_mem_avail_gib = the only mechanism that can LOWER it;
#             env CG_SAFE_MIN_MEM_AVAIL_KB may only RAISE it; lower bound 16 GiB = 2 x heap floor; strict decimal
#             grammar; regular-file/size/duplicate/nested/empty refusals; sanitised echo; byte-identical default output;
#             real live-writer refusal). They run against a COPY of the tooling whose /proc/meminfo read is redirected
#             and with a stub `df`, so the memory dimension is isolated and the result does not depend on the host's
#             real memory/disk. Paired mutations: test_memfloor_mutations.sh (MF1-MF8 + reviewer-adopted R01-R15, R16-R24 round-2, R26-R29 round-2 re-review, R30-R35 round-2.1 review WF31).
#             RED-first (round 2: all new cases RED on the round-1 code, recorded in the evidence pack); U48, U49, U50 and U60
#             pass on the round-1 code by design (golden-TRUE equality, file lowering, env raise, real live-writer refusal): they are
#             regression guards that must STAY green; the other 11 cases are RED on the round-1 code (U62, added after the round-2 re-review, is a regression guard for already-correct behaviour; U63 and the S-1/T-1..T-3 additions to U56/U58 came with the round-2.1 review WF31, RED on the pre-fix code).
# U31-U43     BULK-vs-incremental classification of `sync` (pending-refs volume, --bulk,
#             --pending-threshold, --patches, verify pending_zero); paired mutations in
#             test_bulk_classify_mutations.sh. Written RED-first.
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="${CG_DIR:-$(cd "$HERE/.." && pwd)}"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
FIX="$HERE/fixtures"
SAFE="$CG_DIR/codegraph_safe.sh"
SPAWNED=""

cleanup() {
    local p
    for p in $SPAWNED; do
        t_kill_codegraph_pid "$p"
        # carrier processes (bash/sleep) started by this file only: verify the
        # recorded pid is still OUR child-shaped carrier before signalling
        case "$p" in ''|*[!0-9]*) continue ;; esac
        [ "$p" -gt 1 ] || continue
        if tr '\0' ' ' 2>/dev/null < "/proc/$p/cmdline" | grep -q '^bash -c sleep 300; : '; then
            kill -TERM "$p" 2>/dev/null
        fi
    done
}
trap cleanup EXIT

# ---------------------------------------------------------------- env setup --
setup() {
    # setup <name> → sets W (work dir) and P (project dir) and exports stub env
    W="$(t_workdir "$1")"
    P="$W/proj"
    mkdir -p "$P/src"
    echo 'int a(void){return 1;}' > "$P/src/a.c"
    cp -a "$FIX/stub_cg" "$W/stub"
    python3 - "$W/stub" <<'PY'
import hashlib, json, os, sys
d = sys.argv[1]
sha = hashlib.sha256(open(os.path.join(d, "lib/dist/db/index.js"), "rb").read()).hexdigest()
json.dump({"patch_id": "fkidx1", "codegraph_version": "1.6.0", "patched_dbjs_sha256": sha},
          open(os.path.join(d, "RUNNER_RECEIPT.json"), "w"))
PY
    export CODEGRAPH_BIN="$W/stub/bin/codegraph_stock"
    export CG_SAFE_PATCH_TOOL="$FIX/stub_patch_tool.sh"
    export CG_SAFE_PROBE_TOOL="$FIX/stub_probe_tool.sh"
    export STUB_RUNNER_BIN="$W/stub/bin/codegraph"
    export STUB_CALL_LOG="$W/calls.log"
    : > "$STUB_CALL_LOG"
    unset STUB_PATCH_RC STUB_PROBE_RC STUB_FILES STUB_STATE STUB_REPORTED STUB_ACCOUNTED \
          STUB_SLEEP_MS STUB_EXIT STUB_RUNNER_VERSION STUB_STATUS_FILES \
          STUB_SYNC_HOLD STUB_RESOLVE_PENDING CG_SAFE_PENDING_BULK_MIN CG_SAFE_PATCHES \
          CG_SAFE_TEST_FREE_BYTES CG_SAFE_TEST_MEMAVAIL_KB CG_SAFE_TEST_THREADS_USED \
          CG_SAFE_MIN_MEM_AVAIL_KB CG_SAFE_LIMITS_FILE
    export STUB_SLEEP_MS=1500
}

run_safe() {
    # run_safe <args...> → OUT, RC
    OUT="$(bash "$SAFE" --project "$P" --poll-s 1 --watch-interval 1 --tripwire-interval 1 "$@" 2>&1)"
    RC=$?
}

calls_has() { grep -q -- "$1" "$STUB_CALL_LOG"; }
no_bulk_calls() { ! grep -Eq '^(stock|runner) (init|index|sync)' "$STUB_CALL_LOG"; }

spawn_cg_identity() {
    # a live process carrying the real codegraph identity (node … /lib/dist/bin/codegraph.js)
    STUB_SLEEP_MS=60000 node "$W/stub/lib/dist/bin/codegraph.js" sleep >/dev/null 2>&1 &
    LIVE=$!
    SPAWNED="$SPAWNED $LIVE"
    sleep 0.3
}

# ------------------------------------------------------- hermetic host view --
# U01-U46 test routing/refusal/verification branches, not the host: they run against a COPY of
# the tooling whose /proc/meminfo read is redirected to a fake file (MemTotal 64 GiB, MemAvailable
# 48 GiB) and with a stub `df` (default 999999999999 bytes free; CG_FAKE_DF_AVAIL sets it per case),
# exactly the mechanism U47-U63 use. Without this a busy or small host (MemAvailable < 32 GiB or
# free disk < 60 GiB) fails ~32 cases with `PREFLIGHT FAIL memory|disk` that say nothing about the
# code. The stub df also feeds the disk tripwire child, so U17 sets a value ABOVE the 60 GiB
# preflight floor and BELOW its 400 GiB tripwire: the low-disk condition stays real for the code
# under test, it just no longer depends on this host's disk. Thread headroom is NOT faked (real
# /proc read; U14 lowers it with CG_SAFE_TEST_THREADS_USED). The real tool path is restored before
# U47 (whose control U48 needs the real file).
HERM_DIR="$(t_workdir herm)"; mkdir -p "$HERM_DIR/tool" "$HERM_DIR/bin"
cp -r "$CG_DIR"/. "$HERM_DIR/tool/"; rm -rf "${HERM_DIR:?}/tool/__pycache__"
mkdir -p "$HERM_DIR/lib"; cp "$CG_DIR/../lib/host_capacity.sh" "$HERM_DIR/lib/"   # codegraph_safe.sh sources ../lib/host_capacity.sh
sed -i 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' "$HERM_DIR/tool/codegraph_safe.sh"
# the memory is measured by the cgroup-aware capacity library: redirect its meminfo and cgroup reads as well (no cgroup
# limit in the hermetic view — the live session's slice must not decide a routing case)
# review r9 I: a MISSING cgroup file is unmeasurable (refused), so "no cgroup limit" is a readable file with no v2 line
printf '1:name=systemd:/\n' > "$HERM_DIR/proccg"
sed -i -e 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' -e "s#/proc/self/cgroup#\${CG_FAKE_PROCCG:-$HERM_DIR/proccg}#g" \
    -e 's#/sys/fs/cgroup#${CG_FAKE_CGROOT:-/sys/fs/cgroup}#g' "$HERM_DIR/lib/host_capacity.sh"
# The stub answers ONLY the invocation the real code makes (`df -B1 --output=avail <existing path>`) and
# refuses anything else (review I3-1: an argument-blind stub let a broken real df call pass unseen).
printf '#!/bin/sh\nif [ "$#" -ne 3 ] || [ "$1" != -B1 ] || [ ! -e "$3" ]; then echo "stub df: unexpected args: $*" >&2; exit 2; fi\ncase "$2" in --output=size) printf "Size\\n%%s\\n" "${CG_FAKE_DF_SIZE:-99999999999999}"; exit 0 ;; --output=avail) ;; *) echo "stub df: unexpected args: $*" >&2; exit 2 ;; esac\nif [ -n "${CG_FAKE_DF_AVAIL_AFTER:-}"  ] && [ -e "${CG_FAKE_DF_MARK:?}" ]; then printf "Avail\\n%%s\\n" "$CG_FAKE_DF_AVAIL_AFTER"; exit 0; fi\n[ -z "${CG_FAKE_DF_MARK:-}" ] || : > "$CG_FAKE_DF_MARK"\nprintf "Avail\\n%%s\\n" "${CG_FAKE_DF_AVAIL:-999999999999}"\n' > "$HERM_DIR/bin/df"; chmod +x "$HERM_DIR/bin/df"
printf 'MemTotal: 67108864 kB\nMemAvailable: 50331648 kB\n' > "$HERM_DIR/meminfo"
# control (§11.4.273): every /proc/meminfo read of the real tool is redirected in the copy, and the
# stub df answers; a copy that still read the host would make the hermetic claim false.
if [ "$(grep -c 'CG_FAKE_MEMINFO' "$HERM_DIR/tool/codegraph_safe.sh")" != "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" ] \
   || ! grep -q 'CG_FAKE_PROCCG' "$HERM_DIR/lib/host_capacity.sh" || [ "$(grep -c 'CG_FAKE_MEMINFO' "$HERM_DIR/lib/host_capacity.sh")" != "$(grep -c '/proc/meminfo' "$CG_DIR/../lib/host_capacity.sh")" ] \
   || [ "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" -lt 1 ] \
   || [ "$(CG_FAKE_DF_AVAIL=123 "$HERM_DIR/bin/df" -B1 --output=avail . | tail -n 1)" != 123 ] \
   || "$HERM_DIR/bin/df" -B1 --output=pcent . >/dev/null 2>&1; then
    t_bad HERMETIC "hermetic copy redirects every /proc/meminfo read and the stub df answers" \
        "copy=$(grep -c 'CG_FAKE_MEMINFO' "$HERM_DIR/tool/codegraph_safe.sh") real=$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")"
fi
SAFE_REAL="$SAFE"; PATH_REAL="$PATH"
SAFE="$HERM_DIR/tool/codegraph_safe.sh"
export PATH="$HERM_DIR/bin:$PATH" CG_FAKE_MEMINFO="$HERM_DIR/meminfo"

# ------------------------------------------------------------------- cases --
if t_want U01; then setup u01; export STUB_PATCH_RC=2
    run_safe --wait init
    [ "$RC" -eq 5 ] && no_bulk_calls && printf '%s' "$OUT" | grep -q REFUSED
    t_check U01 "runner REFUSED (patch exit 2) -> exit 5, stock NEVER used" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
fi

if t_want U02; then setup u02; export STUB_PATCH_RC=3 STUB_PROBE_RC=0
    run_safe --wait init
    [ "$RC" -eq 0 ] && calls_has '^stock init' && calls_has '^probe_tool' && ! calls_has '^runner init'
    t_check U02 "NOT_NEEDED + probe SAFE -> stock init allowed" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')"
fi

if t_want U03; then setup u03; export STUB_PATCH_RC=3 STUB_PROBE_RC=1
    run_safe --wait init
    [ "$RC" -eq 5 ] && no_bulk_calls
    t_check U03 "NOT_NEEDED + probe HAZARD -> exit 5, nothing run" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U04; then setup u04; export STUB_PATCH_RC=3 STUB_PROBE_RC=2
    run_safe --wait index
    [ "$RC" -eq 5 ] && no_bulk_calls
    t_check U04 "NOT_NEEDED + probe CANNOT_EVALUATE -> exit 5 (fail closed)" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U05; then setup u05; export STUB_PATCH_RC=0
    run_safe --wait init
    [ "$RC" -eq 0 ] && calls_has '^runner init' && ! calls_has '^stock init'
    t_check U05 "runner READY -> patched runner used for init, not stock" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')"
fi

if t_want U06; then setup u06; export STUB_PATCH_RC=0 STUB_RUNNER_VERSION=9.9.9
    run_safe --wait init
    [ "$RC" -eq 5 ] && no_bulk_calls
    t_check U06 "runner version != stock version -> exit 5" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U07; then setup u07; export STUB_PATCH_RC=0; rm -f "$W/stub/RUNNER_RECEIPT.json"
    run_safe --wait init
    [ "$RC" -eq 5 ] && no_bulk_calls
    t_check U07 "runner without valid RUNNER_RECEIPT.json -> exit 5 (stock-as-runner impossible)" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U08; then setup u08; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null; : > "$STUB_CALL_LOG"
    run_safe status
    [ "$RC" -eq 0 ] && calls_has '^stock status' && ! calls_has '^patch_tool'
    t_check U08 "status on populated DB -> stock, runner tool not consulted" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U09; then setup u09; export STUB_PATCH_RC=0
    run_safe --wait sync; r1=$RC
    a=0; calls_has '^runner sync' || a=1
    : > "$STUB_CALL_LOG"
    run_safe --wait sync; r2=$RC
    b=0; calls_has '^stock sync' || b=1; calls_has '^patch_tool' && b=1
    [ "$r1" -eq 0 ] && [ "$r2" -eq 0 ] && [ "$a" -eq 0 ] && [ "$b" -eq 0 ]
    t_check U09 "sync: missing DB -> bulk via runner; populated DB -> stock" $? "r1=$r1 r2=$r2 a=$a b=$b calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
fi

if t_want U10; then setup u10; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    spawn_cg_identity; echo "$LIVE" > "$P/.codegraph/codegraph.lock"; : > "$STUB_CALL_LOG"
    run_safe --wait index; r1=$RC
    run_safe --wait sync; r2=$RC
    [ "$r1" -eq 3 ] && [ "$r2" -eq 3 ] && no_bulk_calls && [ -f "$P/.codegraph/codegraph.lock" ]
    t_check U10 "live codegraph lock holder -> index AND sync refused (exit 3), lock untouched" $? "r1=$r1 r2=$r2 calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
    t_kill_codegraph_pid "$LIVE"
fi

if t_want U11; then setup u11; export STUB_PATCH_RC=0
    mkdir -p "$P/.codegraph"; bash -c 'exit 0' & dead=$!; wait "$dead"
    echo "$dead" > "$P/.codegraph/codegraph.lock"
    run_safe --wait init; r1=$RC
    run_safe --wait --reap-dead-lock init; r2=$RC
    grep -q "REAPED pid=$dead" "$P/.codegraph/index_runs/lock_reap.log" 2>/dev/null; g=$?
    [ "$r1" -eq 4 ] && [ "$r2" -eq 0 ] && [ "$g" -eq 0 ]
    t_check U11 "dead-pid lock: refused w/o flag (4); reaped+logged with --reap-dead-lock" $? "r1=$r1 r2=$r2 g=$g out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
fi

if t_want U12; then setup u12; export STUB_PATCH_RC=0
    mkdir -p "$P/.codegraph"
    bash -c 'sleep 300; :' /x/lib/dist/bin/codegraph.js & car=$!; SPAWNED="$SPAWNED $car"; sleep 0.2
    echo "$car" > "$P/.codegraph/codegraph.lock"
    run_safe --wait init; r1=$RC
    run_safe --wait --reap-dead-lock init; r2=$RC
    st="$(t_pid_state "$car")"
    [ "$r1" -eq 4 ] && [ "$r2" -eq 0 ] && [ "$st" = "S" ]
    t_check U12 "carrier (alive, argv mentions codegraph.js, not node) is NOT a live indexer; reap never signals it" $? "r1=$r1 r2=$r2 carrier_state=$st"
fi

if t_want U13; then setup u13; export STUB_PATCH_RC=0
    mkdir -p "$P/.codegraph"; echo 1 > "$P/.codegraph/codegraph.lock"
    run_safe --wait init; r1=$RC
    echo garbage > "$P/.codegraph/codegraph.lock"
    run_safe --wait init; r2=$RC
    [ "$r1" -eq 4 ] && [ "$r2" -eq 4 ] && no_bulk_calls
    t_check U13 "lock pid<=1 / non-numeric -> stale, refused w/o flag (4)" $? "r1=$r1 r2=$r2"
fi

if t_want U14; then setup u14; export STUB_PATCH_RC=0
    CG_SAFE_TEST_FREE_BYTES=1 run_safe --wait init; r1=$RC
    CG_SAFE_TEST_MEMAVAIL_KB=1 run_safe --wait init; r2=$RC
    CG_SAFE_TEST_THREADS_USED=999999999 run_safe --wait init; r3=$RC
    ok=0; no_bulk_calls || ok=1
    CG_SAFE_TEST_FREE_BYTES=1 run_safe status; r4=$RC
    [ "$r1" -eq 6 ] && [ "$r2" -eq 6 ] && [ "$r3" -eq 6 ] && [ "$ok" -eq 0 ] && [ "$r4" -eq 0 ]
    t_check U14 "preflight: low disk / mem / thread headroom -> exit 6 for bulk; non-bulk unaffected" $? "r1=$r1 r2=$r2 r3=$r3 ok=$ok r4=$r4"
fi

if t_want U15; then setup u15
    OUT="$(CG_SAFE_TEST_FREE_BYTES=999999999999999999 bash "$SAFE" --project "$P" preflight 2>&1)"; RC=$?
    fb="$(printf '%s\n' "$OUT" | sed -n 's/^free_bytes=//p')"
    [ -n "$fb" ] && [ "$fb" != "999999999999999999" ]
    t_check U15 "test override can only LOWER a measurement (cannot fake free disk)" $? "rc=$RC free_bytes=$fb"
fi

if t_want U16; then setup u16; export STUB_PATCH_RC=0 STUB_SLEEP_MS=40000
    run_safe --wait --stall-min 0.05 init
    lp="$(cat "$P/.codegraph/codegraph.lock" 2>/dev/null)"
    [ "$RC" -eq 7 ] && printf '%s' "$OUT" | grep -q STALL
    t_check U16 "no progress -> watcher STALL surfaces as exit 7 (stall never looks healthy)" $? "rc=$RC out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
    t_kill_codegraph_pid "$lp"
fi

if t_want U17; then setup u17; export STUB_PATCH_RC=0 STUB_SLEEP_MS=40000
    # the preflight floor now includes the tripwire (review F4), so the preflight sees 500 GiB free (>= 400 GiB tripwire +
    # 60 GiB allowance) and every later df (the tripwire child) sees 200 GiB: the disk "fills" after the preflight
    # host-limit: test-fixture simulated host or tool input for a derivation test
    CG_FAKE_DF_AVAIL=$((500 * 1073741824)) CG_FAKE_DF_AVAIL_AFTER=$((200 * 1073741824)) CG_FAKE_DF_MARK="$W/df.mark" \
        run_safe --wait --tripwire-min-gib 400 init  # host-limit: test-fixture simulated host or tool input for a derivation test
    lp="$(cat "$P/.codegraph/codegraph.lock" 2>/dev/null)"
    st="$(t_pid_state "${lp:-0}")"
    [ "$RC" -eq 8 ] && [ "$st" = "T" ]
    t_check U17 "free disk below tripwire -> indexer SIGSTOPped (not killed), exit 8" $? "rc=$RC state=$st out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
    t_kill_codegraph_pid "$lp"
fi

if t_want U18; then setup u18; export STUB_PATCH_RC=0 STUB_STATE=partial
    run_safe --wait init
    [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q 'index_state'
    t_check U18 "index_state != complete -> exit 1" $? "rc=$RC out=$(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')"
fi

if t_want U19; then setup u19; export STUB_PATCH_RC=0 STUB_REPORTED=5
    run_safe --wait init; r1=$RC
    setup u19b; export STUB_PATCH_RC=0 STUB_ACCOUNTED=9
    run_safe --wait init; r2=$RC
    setup u19c; export STUB_PATCH_RC=0; run_safe --wait init >/dev/null
    STUB_STATUS_FILES=77 run_safe verify; r3=$RC
    [ "$r1" -eq 1 ] && [ "$r2" -eq 1 ] && [ "$r3" -eq 1 ]
    t_check U19 "files count != reported (log / metadata / status) -> exit 1" $? "r1=$r1 r2=$r2 r3=$r3"
fi

if t_want U20; then setup u20; export STUB_PATCH_RC=0 STUB_FILES="src/a.c,secrets/creds.py"
    run_safe --wait init; r1=$RC; o1="$OUT"
    setup u20b; export STUB_PATCH_RC=0 STUB_FILES="src/a.c,config/.env.prod"
    run_safe --wait init; r2=$RC
    setup u20c; export STUB_PATCH_RC=0 STUB_FILES="src/a.c,src/dotenv_loader.py,src/environment.py,lib/build_rules.py"
    run_safe --wait init; r3=$RC
    [ "$r1" -eq 1 ] && printf '%s' "$o1" | grep -q 'SCOPE' && [ "$r2" -eq 1 ] && [ "$r3" -eq 0 ]
    t_check U20 "secret-class path indexed -> exit 1; carrier names (dotenv_loader, environment) -> PASS" $? "r1=$r1 r2=$r2 r3=$r3 out=$(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')"
fi

if t_want U21; then setup u21; export STUB_PATCH_RC=0 STUB_FILES="/abs/root/src/a.c,/abs/root/lib/b.py"
    run_safe --wait init
    [ "$RC" -eq 1 ] && printf '%s' "$OUT" | grep -q BLIND
    t_check U21 "instrument blind (absolute paths defeat anchored globs) -> control needle FAILs it" $? "rc=$RC out=$(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')"
fi

if t_want U22; then setup u22; export STUB_PATCH_RC=0
    mkdir -p "$P/docs/codegraph"; printf '# Status\n' > "$P/docs/codegraph/Status.md"
    run_safe --wait init; r1=$RC
    grep -q 'verdict: PASS' "$P/docs/codegraph/Status.md"; g=$?
    setup u22b; export STUB_PATCH_RC=0
    run_safe --wait init; r2=$RC; o2="$OUT"
    [ "$r1" -eq 0 ] && [ "$g" -eq 0 ] && [ "$r2" -eq 0 ] && printf '%s' "$o2" | grep -q 'LEDGER: SKIP'
    t_check U22 "ledger appended when Status.md exists; SKIP-with-reason when absent (run not failed)" $? "r1=$r1 g=$g r2=$r2"
fi

if t_want U23; then setup u23; export STUB_PATCH_RC=0 STUB_SLEEP_MS=12000
    # CON-661 determinism fix: this case flips on host noise, not on behaviour (measured: 1 FAIL / 1 PASS on
    # the same tree while nine other units ran). Two causes, both removed here:
    #   (i) the bound was measured in WHOLE seconds (`date +%s`) against a 4 000 ms stub, i.e. zero slack at
    #       1 s granularity -- a loaded host pushed `dt` to 4 and the case failed; measured in milliseconds now.
    #   (ii) the stub slept 4 000 ms while the assertion allows < 3 000 ms, so a launch delayed by a busy
    #       scheduler could erase the whole margin; the stub sleeping 12 000 ms keeps the margin 4x the bound.
    #   (iii) the launch itself (preflight + python + index kickoff) measured dt_ms=3 571 on a loaded re-run,
    #       so an ABSOLUTE bound cannot hold on this host. The bound is now HALF the stub's sleep, which is
    #       what the case actually claims -- the launch did not wait for the child; a non-detached launch
    #       blocks the full 12 s and is still caught.
    # The claim is unchanged and still discriminating: a NON-detached launch would block for the full 12 s.
    t0=$(date +%s%3N); run_safe init; r1=$RC; dt=$(( $(date +%s%3N) - t0 ))
    pidf="$(ls "$P"/.codegraph/index_runs/run_*.pids 2>/dev/null | head -1)"
    # (iv) the wait for the detached child is a host-limit: a fixed 20 s let a 12 s stub outlive it at load 80
    #     on 16 cores (verify REFUSED on the still-live lock). The bound is the 20 s base scaled by the measured
    #     load and core count (scripts/lib/host_capacity.sh, x1..x10); HELIX_TIMEOUT_SCALE overrides it.
    wmax="$( . "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/lib/host_capacity.sh" && hc_timeout 20 )" || wmax=20   # host-limit: constant test watchdog base when the capacity library cannot load
    case "$wmax" in ''|*[!0-9]*) wmax=20 ;; esac
    i=0; while [ -f "$P/.codegraph/codegraph.lock" ] && [ "$i" -lt "$wmax" ]; do sleep 1; i=$((i + 1)); done   # host-limit: test-fixture poll step of the lock wait in this test helper
    run_safe verify; r2=$RC
    [ "$r1" -eq 0 ] && [ "$dt" -lt $((STUB_SLEEP_MS / 2)) ] && [ -n "$pidf" ] && [ "$r2" -eq 0 ]
    t_check U23 "detached launch returns at once with a pids record; later 'verify' PASSes" $? "r1=$r1 dt_ms=$dt pidf=$pidf r2=$r2 out=$(printf '%s' "$OUT" | tail -3 | tr '\n' ' ')"
fi

if t_want U24; then setup u24; export STUB_PATCH_RC=0 STUB_EXIT=3
    run_safe --wait init
    [ "$RC" -eq 1 ]
    t_check U24 "indexer exits non-zero -> exit 1 (never masked)" $? "rc=$RC"
fi

if t_want U25; then setup u25
    run_safe bogus-op
    [ "$RC" -eq 2 ]
    t_check U25 "unknown op -> exit 2" $? "rc=$RC"
fi

if t_want U26; then setup u26; export STUB_PATCH_RC=0
    mkdir -p "$P/.codegraph"; spawn_cg_identity; echo "$LIVE" > "$P/.codegraph/codegraph.lock"
    run_safe --reap-dead-lock unlock
    [ "$RC" -eq 3 ] && [ "$(cat "$P/.codegraph/codegraph.lock")" = "$LIVE" ] && [ "$(t_pid_state "$LIVE")" != "-" ]
    t_check U26 "'unlock' never removes a LIVE indexer lock, even with --reap-dead-lock" $? "rc=$RC"
    t_kill_codegraph_pid "$LIVE"
fi

spawn_park() {
    # spawn_park <cwd> <argv...> — live process with the real codegraph identity and the
    # given argv, holding NO lock (proves the /proc root scan, independent of the lock file)
    local cwd="$1"; shift
    ( cd "$cwd" && STUB_PARK=1 STUB_SLEEP_MS=60000 exec node "$W/stub/lib/dist/bin/codegraph.js" "$@" ) >/dev/null 2>&1 &
    PARK=$!
    SPAWNED="$SPAWNED $PARK"
    sleep 0.3
}

if t_want U27; then setup u27; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null; : > "$STUB_CALL_LOG"
    spawn_park "$W" sync "$P"
    run_safe --wait init; r1=$RC; t_kill_codegraph_pid "$PARK"
    mkdir -p "$P/src/deep"; spawn_park "$P/src/deep" serve --mcp
    run_safe --wait index; r2=$RC
    run_safe status; r3=$RC; t_kill_codegraph_pid "$PARK"
    [ "$r1" -eq 3 ] && [ "$r2" -eq 3 ] && [ "$r3" -eq 0 ] && no_bulk_calls
    t_check U27 "/proc scan: live 'sync <root>' or 'serve' (cwd below root) w/o lock -> writers refused (3); read op still allowed next to serve" $? "r1=$r1 r2=$r2 r3=$r3 calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U28; then setup u28; export STUB_PATCH_RC=0
    run_safe --wait --expected-count 3 --tolerance-pct 2 init; r1=$RC
    run_safe --expected-count 100 --tolerance-pct 2 verify; r2=$RC
    run_safe --expected-count 3 --tolerance-pct 2 verify; r3=$RC
    [ "$r1" -eq 0 ] && [ "$r2" -eq 1 ] && [ "$r3" -eq 0 ]
    t_check U28 "--expected-count N --tolerance-pct P enforced on the files table" $? "r1=$r1 r2=$r2 r3=$r3"
fi

if t_want U29; then setup u29; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    spawn_park "$W" index "$P"
    run_safe status; r1=$RC; t_kill_codegraph_pid "$PARK"
    [ "$r1" -eq 3 ]
    t_check U29 "read op refused while a live bulk writer (index) targets the root (DB mid-rewrite)" $? "r1=$r1"
fi

if t_want U30; then setup u30; export STUB_PATCH_RC=0
    mkdir -p "$P/.codegraph"
    flock -n "$P/.codegraph/.helix_index.flock" sleep 30 & fl=$!
    sleep 0.3
    run_safe --wait init; r1=$RC
    # the flock holder is `flock`/`sleep` we started; validate before signalling
    case "$fl" in ''|*[!0-9]*) ;; *) [ "$fl" -gt 1 ] && tr '\0' ' ' 2>/dev/null < "/proc/$fl/cmdline" | grep -q '^flock -n ' && kill -TERM "$fl" 2>/dev/null ;; esac
    [ "$r1" -eq 3 ] && no_bulk_calls
    t_check U30 "wrapper flock .codegraph/.helix_index.flock held by another launcher -> exit 3" $? "r1=$r1"
fi

# =========================================================================== #
# U31-U43 — BULK classification of `sync` by pending-reference volume          #
# Defect (2026-09-24): ANY sync on a DB with nodes>0 ran STOCK + FOREGROUND     #
# even with ~40M pending unresolved refs (no fkidx1/resolve1, no watcher, no    #
# tripwire) and died on the caller's timeout.                                   #
# =========================================================================== #
seed_pending() {
    # seed_pending <N> [status] — real unresolved_refs table + idx_unresolved_status (schema.sql subset)
    python3 - "$P/.codegraph/codegraph.db" "$1" "${2:-pending}" <<'PYSEED'
import sqlite3, sys
db, n, status = sys.argv[1], int(sys.argv[2]), sys.argv[3]
c = sqlite3.connect(db)
c.execute("create table if not exists unresolved_refs(id integer primary key autoincrement, from_node_id text not null, "
          "reference_name text not null, reference_kind text not null, line integer not null, col integer not null, "
          "candidates text, file_path text not null default '', language text not null default 'unknown', "
          "status text not null default 'pending', name_tail text not null default '')")
c.execute("create index if not exists idx_unresolved_status on unresolved_refs(status)")
c.executemany("insert into unresolved_refs(from_node_id, reference_name, reference_kind, line, col, status) "
              "values ('n1', ?, 'calls', 1, 1, ?)", ((f"r{i}", status) for i in range(n)))
c.commit()
PYSEED
}

db_exec() {
    # db_exec <sql> — one statement against the fixture project's DB
    python3 - "$P/.codegraph/codegraph.db" "$1" <<'PYEXEC'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()
PYEXEC
}

pids_files() { ls "$P/.codegraph/index_runs"/run_*.pids 2>/dev/null | sort; }

newest_new_pids() {
    # newest_new_pids <listing-before> — a run_*.pids file created after that listing was taken
    local f
    for f in $(pids_files); do printf '%s\n' "$1" | grep -qxF "$f" || { printf '%s\n' "$f"; return 0; }; done
    return 1
}

is_supervised_bulk() {
    # is_supervised_bulk <listing-before> — the op ran through the DETACHED supervisor with watcher + tripwire armed
    local np; np="$(newest_new_pids "$1")" || return 1
    grep -q '^watcher=' "$np" && grep -q '^tripwire=' "$np"
}

if t_want U31; then setup u31; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 150000
    before="$(pids_files)"; : > "$STUB_CALL_LOG"
    export STUB_SYNC_HOLD=1 STUB_RESOLVE_PENDING=1
    run_safe --wait sync
    sup=1; is_supervised_bulk "$before" && sup=0
    [ "$RC" -eq 0 ] && calls_has '^runner sync' && ! calls_has '^stock sync' && [ "$sup" -eq 0 ] \
        && printf '%s' "$OUT" | grep -q 'sync classification: BULK' && printf '%s' "$OUT" | grep -q 'VERDICT PASS'
    t_check U31 "sync with pending refs >= 150000 -> BULK: patched runner, detached supervisor, watcher+tripwire armed; not stock/foreground" $? "rc=$RC supervised=$((1-sup)) calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | grep -E 'classification|VERDICT|incremental' | tr '\n' ' ' | cut -c1-200)"
fi

if t_want U32; then setup u32; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 149999
    before="$(pids_files)"; : > "$STUB_CALL_LOG"
    export STUB_RESOLVE_PENDING=1
    run_safe --wait sync
    newp=0; newest_new_pids "$before" >/dev/null && newp=1
    [ "$RC" -eq 0 ] && calls_has '^stock sync' && ! calls_has '^runner sync' && ! calls_has '^patch_tool' && [ "$newp" -eq 0 ] \
        && printf '%s' "$OUT" | grep -q 'sync classification: INCREMENTAL'
    t_check U32 "golden-false: 149999 pending (< threshold) stays INCREMENTAL (stock, foreground, patch tool untouched)" $? "rc=$RC new_supervisor=$newp calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | grep -E 'classification|VERDICT' | tr '\n' ' ' | cut -c1-200)"
fi

if t_want U33; then setup u33; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 10
    export STUB_SYNC_HOLD=1 STUB_RESOLVE_PENDING=1
    : > "$STUB_CALL_LOG"; run_safe --wait sync; ra=$RC; a=0; calls_has '^stock sync' || a=1; calls_has '^runner sync' && a=1
    seed_pending 10; : > "$STUB_CALL_LOG"; run_safe --wait --pending-threshold 10 sync; rb=$RC; b=0; calls_has '^runner sync' || b=1; calls_has '^stock sync' && b=1
    seed_pending 10; : > "$STUB_CALL_LOG"; CG_SAFE_PENDING_BULK_MIN=10 run_safe --wait sync; rc_=$RC; c=0; calls_has '^runner sync' || c=1
    seed_pending 10; : > "$STUB_CALL_LOG"; CG_SAFE_PENDING_BULK_MIN=999999 run_safe --wait --pending-threshold 10 sync; rd=$RC; d=0; calls_has '^runner sync' || d=1
    run_safe --pending-threshold 0 sync; e1=$RC
    run_safe --pending-threshold abc sync; e2=$RC
    [ "$ra" -eq 0 ] && [ "$rb" -eq 0 ] && [ "$rc_" -eq 0 ] && [ "$rd" -eq 0 ] && [ "$a$b$c$d" = "0000" ] && [ "$e1" -eq 2 ] && [ "$e2" -eq 2 ]
    t_check U33 "threshold: default keeps 10 pending incremental; --pending-threshold 10 and CG_SAFE_PENDING_BULK_MIN=10 -> BULK; flag beats env; 0/abc -> exit 2" $? "rc=$ra,$rb,$rc_,$rd a=$a b=$b c=$c d=$d e=$e1,$e2"
fi

if t_want U34; then setup u34; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    before="$(pids_files)"; : > "$STUB_CALL_LOG"
    export STUB_SYNC_HOLD=1
    run_safe --wait --bulk sync; r1=$RC
    sup=1; is_supervised_bulk "$before" && sup=0
    run_safe --bulk status; r2=$RC
    run_safe --bulk verify; r3=$RC
    [ "$r1" -eq 0 ] && calls_has '^runner sync' && ! calls_has '^stock sync' && [ "$sup" -eq 0 ] \
        && [ "$r2" -eq 2 ] && [ "$r3" -eq 2 ]
    t_check U34 "--bulk forces the supervised patched path for sync on a healthy DB (0 pending); rejected (2) on read ops" $? "r1=$r1 r2=$r2 r3=$r3 supervised=$((1-sup)) calls=$(tr '\n' ';' < "$STUB_CALL_LOG")"
fi

if t_want U35; then setup u35; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 200000 failed
    : > "$STUB_CALL_LOG"
    run_safe --wait sync
    [ "$RC" -eq 0 ] && calls_has '^stock sync' && ! calls_has '^runner sync' && printf '%s' "$OUT" | grep -q 'sync classification: INCREMENTAL'
    t_check U35 "golden-false: 200000 status='failed' rows (retry tail) + 0 pending stays INCREMENTAL — only status='pending' counts" $? "rc=$RC calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | grep -E 'classification|VERDICT' | tr '\n' ' ' | cut -c1-200)"
fi

if t_want U36; then setup u36; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    export STUB_SYNC_HOLD=1 STUB_RESOLVE_PENDING=1
    db_exec "drop index idx_unresolved_status"
    : > "$STUB_CALL_LOG"; run_safe --wait sync; ra=$RC
    a=0; calls_has '^runner sync' || a=1; calls_has '^stock sync' && a=1
    printf '%s' "$OUT" | grep -q 'UNKNOWN' || a=1
    db_exec "drop table unresolved_refs"
    : > "$STUB_CALL_LOG"; run_safe --wait sync; rb=$RC
    b=0; calls_has '^runner sync' || b=1; calls_has '^stock sync' && b=1
    printf '%s' "$OUT" | grep -q 'UNKNOWN' || b=1
    [ "$a" -eq 0 ] && [ "$b" -eq 0 ] && [ "$ra" -eq 0 ] && [ "$rb" -eq 1 ]
    t_check U36 "pending probe cannot evaluate (index missing / table missing) -> UNKNOWN -> BULK (conservative), stated in output; a table-less DB then fails verify (1)" $? "ra=$ra rb=$rb a=$a b=$b"
fi

if t_want U37; then setup u37; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 400000
    o1="$(python3 "$CG_DIR/codegraph_safe_helper.py" pending "$P" --threshold 150000 2>&1)"; c1=$?
    db_exec "delete from unresolved_refs where id > 5"
    o2="$(python3 "$CG_DIR/codegraph_safe_helper.py" pending "$P" --threshold 150000 2>&1)"; c2=$?
    [ "$c1" -eq 1 ] && printf '%s' "$o1" | grep -q 'counted=150001' && printf '%s' "$o1" | grep -q 'verdict=AT_OR_ABOVE' \
        && [ "$c2" -eq 0 ] && printf '%s' "$o2" | grep -q 'counted=5' && printf '%s' "$o2" | grep -q 'verdict=BELOW'
    t_check U37 "probe is BOUNDED: 400000 pending rows are counted only up to threshold+1 (150001), never a full COUNT(*); exact below threshold" $? "c1=$c1 o1=$o1 | c2=$c2 o2=$o2"
fi

if t_want U38; then setup u38; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null;                                d1="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    : > "$STUB_CALL_LOG"; run_safe --wait --patches fkidx1,lockfix1,resolve1 index >/dev/null; d2="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    : > "$STUB_CALL_LOG"; CG_SAFE_PATCHES=fkidx1 run_safe --wait index >/dev/null;              d3="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    : > "$STUB_CALL_LOG"; run_safe --wait --patches all index >/dev/null;                       d4="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    : > "$STUB_CALL_LOG"; run_safe --wait --patches default index >/dev/null;                   d5="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    : > "$STUB_CALL_LOG"; run_safe --patches 'x;y' index; e1=$RC; n1="$(grep -c '^patch_tool' "$STUB_CALL_LOG")"
    run_safe --patches '' index; e2=$RC
    run_safe --patches 'Fkidx1' index; e3=$RC
    [ "$d1" = "patch_tool --print-bin" ] && [ "$d2" = "patch_tool --patches fkidx1,lockfix1,resolve1 --print-bin" ] \
        && [ "$d3" = "patch_tool --patches fkidx1 --print-bin" ] && [ "$d4" = "patch_tool --print-bin" ] && [ "$d5" = "patch_tool --print-bin" ] \
        && [ "$e1" -eq 2 ] && [ "$e2" -eq 2 ] && [ "$e3" -eq 2 ] && [ "$n1" -eq 0 ]
    t_check U38 "patch set: default = the patch tool's registry default, forwarded as no --patches (one source of truth, runner_patches DEFAULT_EXCLUDED; CON-211); 'default' and 'all' = the same; --patches / CG_SAFE_PATCHES pass through; malformed -> exit 2" $? "d1=[$d1] d2=[$d2] d3=[$d3] d4=[$d4] d5=[$d5] e=$e1,$e2,$e3 n1=$n1"
fi

# U82 (review r6, U38 non-determinism): the detached supervisor writes its result file and only THEN exits, and until it
# exits it still holds the wrapper flock it inherited (fd 9). A --wait that returned as soon as the result file appeared
# let the NEXT writer (U38 runs five back to back) find the flock held and exit 3 "another codegraph_safe.sh holds" — on a
# busy host the supervisor's exit lags the file by more than the poll gap. The window is widened here deterministically:
# a private copy of the hermetic tool sleeps 3 s after the normal-path write_result, so the result exists while the
# flock is still held. --wait must return only after the supervisor has exited (bounded), so the back-to-back writer runs.
if t_want U82; then setup u82; export STUB_PATCH_RC=0
    mkdir -p "$W/tool" "$W/lib"; cp -r "$HERM_DIR/tool/." "$W/tool/"; cp "$HERM_DIR/lib/host_capacity.sh" "$W/lib/"
    sed -i 's#^\(    write_result "\$RES" "\$code" "\$summary"\)$#\1; sleep 3   \# U82-DELAY#' "$W/tool/codegraph_safe.sh"   # host-limit: test-fixture delay injected into a private copy (U82)
    nd="$(grep -c 'U82-DELAY' "$W/tool/codegraph_safe.sh")"
    SAFE_U82_SAVED="$SAFE"; SAFE="$W/tool/codegraph_safe.sh"
    run_safe --wait init >/dev/null; r1=$RC
    : > "$STUB_CALL_LOG"; run_safe --wait index; r2=$RC; o2="$OUT"
    d2="$(grep '^patch_tool' "$STUB_CALL_LOG" | tail -n 1)"
    SAFE="$SAFE_U82_SAVED"
    # control (§11.4.273): the delay was inserted exactly once, else the case proves nothing
    [ "$nd" = 1 ] && [ "$r1" -eq 0 ] && [ "$r2" -eq 0 ] && [ "$d2" = "patch_tool --print-bin" ] \
        && ! printf '%s' "$o2" | grep -q 'holds .*helix_index.flock'
    t_check U82 "--wait returns only after the detached supervisor exited (its inherited flock released): a back-to-back writer is never refused while the result file already exists" $? "delay_lines=$nd r1=$r1 r2=$r2 d2=[$d2] o2=$(printf '%s' "$o2" | tail -n 2 | tr '\n' ' ' | cut -c1-200)"
fi

# U83 (review r7 N8): the supervisor-exit wait after the result file is DERIVED (hc_timeout of a 30 s reference base, so a
# slow or loaded host waits longer), and when it expires --wait still returns the run's OWN exit code with exactly ONE
# documented WARN line that names the derived budget (the next writer is then refused with exit 3, never run concurrently).
# A private copy delays the supervisor exit by 6 s (longer than the up-to-1 s --wait poll gap plus a 2 s budget, measured
# r7: a 3 s delay let the 2 s budget race the exit). CG_SAFE_TEST_SVEXIT_BASE_S (test-only base) = 1 with
# HELIX_TIMEOUT_SCALE=100 derives exactly 1 s and --wait returns while the supervisor still holds the flock (the bound is
# honoured, not overrun); = 1 with HELIX_TIMEOUT_SCALE=200 derives 2 s (the scale is applied); = 0 is not a valid base and
# is ignored (reference 30 s, which outlasts the 6 s delay: no WARN); with hc_timeout missing from the library the wait
# falls back to the base with ONE NOTICE line (the base 1 s then expires). Review r7 branch sweep (mutant H33): a base of
# more than 6 digits is ignored as well (reference 30 s: neither a NOTICE nor a WARN); accepted, a 20-digit base would
# make hc_timeout refuse (more than 18 digits) and print the NOTICE.
if t_want U83; then setup u83; export STUB_PATCH_RC=0
    mkdir -p "$W/tool" "$W/lib"; cp -r "$HERM_DIR/tool/." "$W/tool/"; cp "$HERM_DIR/lib/host_capacity.sh" "$W/lib/"
    sed -i 's#^\(    write_result "\$RES" "\$code" "\$summary"\)$#\1; sleep 6   \# U83-DELAY#' "$W/tool/codegraph_safe.sh"   # host-limit: test-fixture delay injected into a private copy (U83)
    nd="$(grep -c 'U83-DELAY' "$W/tool/codegraph_safe.sh")"
    SAFE_U83_SAVED="$SAFE"; SAFE="$W/tool/codegraph_safe.sh"
    # review r9 F: every case's rc, whole output and left-over stub lock are captured, and dumped when the case fails
    u83n=0
    u83() { export CG_SAFE_TEST_SVEXIT_BASE_S="$1" HELIX_TIMEOUT_SCALE="$2"; run_safe --wait "$3"; unset CG_SAFE_TEST_SVEXIT_BASE_S HELIX_TIMEOUT_SCALE
        u83n=$((u83n + 1)); printf 'rc=%s lock=%s op=%s\n%s\n' "$RC" "$(cat "$P/.codegraph/codegraph.lock" 2>/dev/null || echo none)" "$3" "$OUT" > "$W/u83_case$u83n.log"; }
    u83warn() { printf '%s\n' "$OUT" | grep -c "^codegraph_safe: WARN: supervisor [0-9][0-9]* still alive $1 s after its result file"; }
    u83held() { if flock -n "$P/.codegraph/.helix_index.flock" true 2>/dev/null; then echo free; else echo held; fi; }
    # after an expired wait the delayed supervisor still holds the wrapper flock: settle (flock free) before the next writer
    u83settle() { local i=0 lim; lim="$( . "$HERM_DIR/lib/host_capacity.sh" && hc_timeout 10 )" || lim=10; case "$lim" in ''|*[!0-9]*) lim=10 ;; esac   # host-limit: test-fixture derived settle bound of this test helper
        while [ "$(u83held)" = held ] && [ "$i" -lt $((lim * 10)) ]; do sleep 0.1; i=$((i + 1)); done; }   # host-limit: test-fixture poll step of the settle loop
    u83 1 100 init; r1=$RC; w1="$(u83warn 1)"; h1="$(u83held)"; o1="$OUT"; u83settle
    u83 1 200 index; r2=$RC; w2="$(u83warn 2)"; o2="$OUT"; u83settle
    u83 0 100 index; r3=$RC; w3="$(printf '%s\n' "$OUT" | grep -c 'WARN: supervisor')"; o3="$OUT"; u83settle
    u83 99999999999999999999 100 index; r5=$RC; w5="$(printf '%s\n' "$OUT" | grep -c 'WARN: supervisor')"   # host-limit: test-fixture a 20-digit test base (must be ignored)
    n5="$(printf '%s\n' "$OUT" | grep -c 'NOTICE: supervisor-exit wait')"; o5="$OUT"; u83settle
    sed -i 's#^hc_timeout() (#hc_timeout_u83_renamed() (#' "$W/lib/host_capacity.sh"; nr="$(grep -c '^hc_timeout_u83_renamed() (' "$W/lib/host_capacity.sh")"
    u83 1 100 index; r4=$RC; w4="$(u83warn 1)"; n4="$(printf '%s\n' "$OUT" | grep -c "^codegraph_safe: NOTICE: supervisor-exit wait not derivable (.*); using the 1 s reference base$")"; o4="$OUT"; u83settle
    SAFE="$SAFE_U83_SAVED"
    # review r9 F: a stub bulk op that dies mid-way (here: a duplicate file row) must not leave codegraph.lock behind,
    # else one failed case is read as a "stale lock" by every later writer (the observed cascade)
    mkdir -p "$W/crash/.codegraph"
    STUB_FILES=dup.c,dup.c STUB_SLEEP_MS=0 STUB_ROLE=runner node "$W/stub/lib/dist/bin/codegraph.js" index "$W/crash" > "$W/u83_crash.log" 2>&1; rcx=$?   # host-limit: test-fixture stub crash run with no sleep
    lkx=absent; [ -e "$W/crash/.codegraph/codegraph.lock" ] && lkx=left
    # controls (§11.4.273): the delay was inserted exactly once and the library rename hit exactly one line
    [ "$rcx" -ne 0 ] && grep -q 'UNIQUE constraint' "$W/u83_crash.log" && [ "$lkx" = absent ] && [ "$nd" = 1 ] && [ "$nr" = 1 ] && [ "$r1" -eq 0 ] && [ "$w1" = 1 ] && [ "$h1" = held ] && [ "$r2" -eq 0 ] && [ "$w2" = 1 ] \
        && [ "$r3" -eq 0 ] && [ "$w3" = 0 ] && [ "$r5" -eq 0 ] && [ "$w5" = 0 ] && [ "$n5" = 0 ] \
        && [ "$r4" -eq 0 ] && [ "$w4" = 1 ] && [ "$n4" = 1 ]
    t_check U83 "supervisor-exit wait DERIVED by hc_timeout: base 1 s x1 expires with ONE WARN naming 1 s and returns while the flock is still held, x2 names 2 s, base 0 and a 20-digit base are ignored (reference 30 s, no WARN, no NOTICE), hc_timeout missing = ONE NOTICE + the base; --wait returns the run's own exit code (0)" $? "delay=$nd rename=$nr r1=$r1 w1=$w1 h1=$h1 r2=$r2 w2=$w2 r3=$r3 w3=$w3 r5=$r5 w5=$w5 n5=$n5 r4=$r4 w4=$w4 n4=$n4 rcx=$rcx lock=$lkx o=$(printf '%s%s%s%s%s' "$o1" "$o2" "$o3" "$o5" "$o4" | grep -E 'WARN|NOTICE' | tr '\n' ' ' | cut -c1-400)"
    if [ "$r1$r2$r3$r5$r4" != 00000 ]; then for f in "$W"/u83_case*.log; do printf '%s %s\n' '--- U83' "$f" >&2; cat "$f" >&2; done; fi
fi

if t_want U39; then setup u39; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 5
    run_safe verify; r1=$RC; o1="$OUT"
    db_exec "delete from unresolved_refs"; seed_pending 300 failed
    run_safe verify; r2=$RC; o2="$OUT"
    # end-to-end: a BULK sync that leaves pending refs behind must FAIL its verdict
    db_exec "delete from unresolved_refs"; seed_pending 150000
    export STUB_SYNC_HOLD=1
    run_safe --wait sync; r3=$RC; o3="$OUT"
    [ "$r1" -eq 1 ] && printf '%s' "$o1" | grep -q 'VERIFY pending_zero FAIL' \
        && [ "$r2" -eq 0 ] && printf '%s' "$o2" | grep -q 'VERIFY pending_zero PASS' \
        && [ "$r3" -eq 1 ] && printf '%s' "$o3" | grep -q 'VERIFY pending_zero FAIL'
    t_check U39 "verify asserts pending==0 (failed-tail rows OK, pending rows FAIL) — also on the post-BULK verdict" $? "r=$r1,$r2,$r3 o1=$(printf '%s' "$o1" | grep pending_zero | cut -c1-90) o3=$(printf '%s' "$o3" | grep -E 'pending_zero|VERDICT' | tr '\n' ' ' | cut -c1-160)"
fi

if t_want U40; then setup u40; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    run_safe verify; r1=$RC; o1="$OUT"
    db_exec "insert into project_metadata values ('indexed_with_version','1.6.0',0)"
    db_exec "insert into project_metadata values ('indexed_with_extraction_version','7',0)"
    run_safe verify; r2=$RC; o2="$OUT"
    [ "$r1" -eq 0 ] && printf '%s' "$o1" | grep -q 'VERIFY_NOTE version_stamp ABSENT' && printf '%s' "$o1" | grep -q 'stale' \
        && [ "$r2" -eq 0 ] && printf '%s' "$o2" | grep -q 'VERIFY_NOTE version_stamp PRESENT'
    t_check U40 "known gap made explicit: missing indexed_with_version stamp -> VERIFY_NOTE ABSENT (status will say stale), NOT a FAIL; present -> PRESENT" $? "r=$r1,$r2 o1=$(printf '%s' "$o1" | grep NOTE | cut -c1-160) o2=$(printf '%s' "$o2" | grep NOTE | cut -c1-90)"
fi

if t_want U41; then setup u41; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    H="$CG_DIR/codegraph_safe_helper.py"
    seed_pending 3
    python3 "$H" pending "$P" --threshold 3 >/dev/null 2>&1; a1=$?      # exactly at threshold -> AT_OR_ABOVE
    python3 "$H" pending "$P" --threshold 4 >/dev/null 2>&1; a2=$?      # below
    db_exec "drop index idx_unresolved_status"
    python3 "$H" pending "$P" --threshold 3 >/dev/null 2>&1; a3=$?      # cannot evaluate
    python3 "$H" pending "$W/no_such_project" --threshold 3 >/dev/null 2>&1; a4=$?   # no DB
    python3 "$H" pending >/dev/null 2>&1; a5=$?                         # usage
    python3 "$H" pending "$P" --threshold 0 >/dev/null 2>&1; a6=$?      # usage
    python3 "$H" pending "$P" --threshold x >/dev/null 2>&1; a7=$?      # usage
    [ "$a1" -eq 1 ] && [ "$a2" -eq 0 ] && [ "$a3" -eq 3 ] && [ "$a4" -eq 3 ] && [ "$a5" -eq 2 ] && [ "$a6" -eq 2 ] && [ "$a7" -eq 2 ]
    t_check U41 "helper 'pending' exit contract: >=threshold 1 (inclusive), below 0, UNKNOWN 3 (missing index / no DB), usage 2" $? "codes=$a1,$a2,$a3,$a4,$a5,$a6,$a7"
fi

if t_want U42; then setup u42; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    j="$(python3 "$CG_DIR/codegraph_safe_helper.py" dbinfo "$P")"
    printf '%s' "$j" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("nodes_present") is True and "nodes" not in d else 1)'; a=$?
    # bound proof: `nodes` becomes a VIEW over 300M generated rows — a COUNT(*) would run for tens of seconds, a LIMIT-1 probe is instant
    db_exec "drop table nodes"
    db_exec "create view nodes as with recursive c(x) as (select 1 union all select x+1 from c where x < 300000000) select x as id from c"
    # CON-668 (CON-661 D16): the bound here is a HANG GUARD, not a performance assertion, so it must not
    # be tighter than a busy host's process startup. Measured on this 16-core host at load ~33: startup
    # (python + sqlite open) alone exceeded the old 10 s bound, producing rc 124 with a CORRECT helper --
    # a false-positive FAIL (§11.4.201(1)) and a §11.4.50 non-determinism. What the case really asserts is
    # the JSON shape below (`nodes_present` true, no counted `nodes` key), which is load-independent; the
    # wall bound only catches a HANG. Its value is measured, not invented: the fixture's `nodes` view is
    # engine-bounded (python sqlite3 3.46 caps this recursive CTE at 1e6 rows, so even a full COUNT costs
    # ~0.6 s, while the sqlite3 CLI 3.50 engine needs >120 s -- both measured 2026-12-05), and the probe
    # itself costs ~0.0001 s. 60 s therefore cannot mask a regression AND cannot fire on load. DATA via
    # U42_PROBE_HANG_S.
    U42_HANG_S="${U42_PROBE_HANG_S:-60}"
    u42_t0="${EPOCHREALTIME:-}"
    j2="$(timeout "$U42_HANG_S" python3 "$CG_DIR/codegraph_safe_helper.py" dbinfo "$P")"; b=$?
    c=1; printf '%s' "$j2" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("nodes_present") is True else 1)' && c=0
    [ "$a" -eq 0 ] && [ "$b" -eq 0 ] && [ "$c" -eq 0 ]
    t_check U42 "dbinfo never COUNTs the nodes table (14.9M rows): nodes_present via a LIMIT-1 probe, instant even over the recursive nodes view" $? "a=$a b=$b(124=hang past ${U42_HANG_S}s) c=$c dbinfo=$j"
fi

if t_want U43; then setup u43; export STUB_PATCH_RC=0
    run_safe --wait init >/dev/null
    seed_pending 150000
    export STUB_SYNC_HOLD=1 STUB_RESOLVE_PENDING=1
    run_safe --wait sync >/dev/null
    resf="$(ls -t "$P/.codegraph/index_runs"/run_*.result 2>/dev/null | head -n 1)"
    [ -f "$resf" ] && [ "$(sed -n '1p' "$resf")" = "EXIT=0" ] && grep -q 'op=sync' "$resf" && grep -q 'VERIFY pending_zero PASS' "$resf"
    t_check U43 "BULK sync result file carries op=sync, pending_zero PASS and EXIT=0 (auditable evidence)" $? "resf=$resf head=$(sed -n '1,3p' "$resf" 2>/dev/null | tr '\n' ' ' | cut -c1-160)"
fi

# U44/U45 (2026-09-25, BOB-XXX): host-adaptive V8 heap budget. A stock-launched
# indexer inherits Node's DEFAULT old-space limit (~4 GiB regardless of host
# RAM); on a 584K-file/49M-edge repo the resolve phase OOM-aborts (rc=134)
# after finishing file parsing, discarding the whole bulk run (reproduced
# live 2026-09-25, see docs/codegraph/Status.md). preflight() now computes
# and reports a heap_mb budget (half of MemAvailable, floored 8 GiB so it is
# always meaningfully above stock, capped 64 GiB per §12.6), and the caller
# propagates it via NODE_OPTIONS=--max-old-space-size=$heap_mb before
# launching the detached supervisor.
# NOTE: heap_mb is asserted independently of the overall PREFLIGHT PASS/FAIL
# verdict (exit 0 vs exit 6) — disk-free-space is a SEPARATE gate whose real
# value depends on the test host's filesystem and is not what these two
# cases exercise; conflating them would make the test flaky across hosts/CI.
if t_want U44; then setup u44
    OUT="$(CG_SAFE_TEST_MEMAVAIL_KB=$((32 * 1048576)) bash "$SAFE" --project "$P" preflight 2>&1)"
    hm="$(printf '%s\n' "$OUT" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
    [ "$hm" = "16384" ]
    t_check U44 "heap_mb = half of MemAvailable (32 GiB avail -> 16384 MiB, above floor/below cap, exact formula)" $? "heap_mb=$hm out=$(printf '%s' "$OUT" | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi

if t_want U45; then setup u45
    OUT="$(CG_SAFE_TEST_MEMAVAIL_KB=$((10 * 1048576)) bash "$SAFE" --project "$P" preflight 2>&1)"
    hm="$(printf '%s\n' "$OUT" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
    # 10 GiB avail also fails the separate 32 GiB preflight memory floor —
    # heap_mb is still computed+printed unconditionally, floored at 8192.
    [ "$hm" = "8192" ]
    t_check U45 "heap_mb floors at 8192 MiB when half-of-available would go lower (never below stock-plus-headroom)" $? "heap_mb=$hm out=$(printf '%s' "$OUT" | tr '\n' ' ')"
fi

if t_want U46; then setup u46
    # heap_mb ceiling is 60% of MemTotal (§12.6), computed fresh — NEVER a
    # fixed number (operator mandate 2026-09-25: "do not set caps for
    # codegraph and lumen"). CG_SAFE_TEST_MEMAVAIL_KB can only LOWER the real
    # measurement (U88 pins both directions; U15 pins the same for the disk knob), so this cannot inflate "available" to force the
    # clamp against a real-sized total; instead it shrinks BOTH overrides so
    # the floor (8192) fires first (5 GiB avail -> half=2560 < 8192 ->
    # floored to 8192), then a smaller-still 60%-of-total cap (10 GiB total
    # -> 6144 MiB) clamps that floored value back DOWN — proving the cap is
    # a real, independently-computed ceiling, not merely inert alongside the
    # floor, and that it is NOT the old hardcoded 65536.
    # 2026-12-09 (host-adaptive heap floor): the heap floor is now DERIVED (25% of MemTotal, 2560 MiB on a 10 GiB
    # host), so it can never exceed the 60% cap any more; the cap is still proven real by an availability (20 GiB,
    # half = 10240 MiB) above what the 10 GiB total allows: the final heap is clamped DOWN to 6144.
    # review F3: the total is now the MEASURED one (fake meminfo), the test override may only lower the heap cap
    # host-limit: test-fixture simulated host or tool input for a derivation test
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((10 * 1048576)) $((20 * 1048576)) > "$W/meminfo"
    OUT="$(CG_FAKE_MEMINFO="$W/meminfo" bash "$SAFE" --project "$P" preflight 2>&1)"
    hm="$(printf '%s\n' "$OUT" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
    hc="$(printf '%s\n' "$OUT" | sed -n 's/^heap_cap_mb=\([0-9]*\)$/\1/p')"
    hf="$(printf '%s\n' "$OUT" | sed -n 's/^heap_floor_mb=\([0-9]*\)$/\1/p')"
    [ "$hc" = "6144" ] && [ "$hm" = "6144" ] && [ "$hf" = "2560" ]
    t_check U46 "heap_mb clamps to §12.6's real 60%-of-MemTotal ceiling (6144 MiB on a 10 GiB host); heap floor derived 2560 MiB, never a hardcoded number" $? "heap_mb=$hm heap_cap_mb=$hc heap_floor_mb=$hf out=$(printf '%s' "$OUT" | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi

# end of the hermetic host view: U47-U63 manage their own redirected copy (rich_setup) and the
# U48 control reads the real /proc/meminfo, so restore the real tool path and environment.
SAFE="$SAFE_REAL"; export PATH="$PATH_REAL"; unset CG_FAKE_MEMINFO CG_FAKE_DF_AVAIL

# ----------------------------------------------------------------------------
# U47-U63: MemAvailable floor (see header). `rich_pf <MemAvailable-kB> [VAR=VAL ...]` runs the preflight op of a COPY of the tooling whose
# /proc/meminfo read is redirected to a fake file (MemTotal 64 GiB) and with a stub `df` (disk plentiful) and headroom 0, so the ONLY
# resource dimension under test is memory. A control proves the redirected copy still reads the real file when no override is given.
RICH_DIR=""
GK=1048576
rich_setup() {
    [ -n "$RICH_DIR" ] && return 0
    RICH_DIR="$(t_workdir rich)"; mkdir -p "$RICH_DIR/tool" "$RICH_DIR/bin"
    cp -r "$CG_DIR"/. "$RICH_DIR/tool/"; rm -rf "$RICH_DIR/tool/__pycache__"
    mkdir -p "$RICH_DIR/lib"; cp "$CG_DIR/../lib/host_capacity.sh" "$RICH_DIR/lib/"
    sed -i 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' "$RICH_DIR/tool/codegraph_safe.sh"
    # the memory is measured by the capacity library (cgroup-aware): fake its meminfo and its cgroup sources too. Unset
    # CG_FAKE_PROCCG => a cgroup file with no v2 line => no cgroup limit (the live session's slice never leaks into a case)
    sed -i -e 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' -e "s#/proc/self/cgroup#\${CG_FAKE_PROCCG:-$HERM_DIR/proccg}#g" \
        -e 's#/sys/fs/cgroup#${CG_FAKE_CGROOT:-/sys/fs/cgroup}#g' "$RICH_DIR/lib/host_capacity.sh"
    grep -q 'CG_FAKE_PROCCG' "$RICH_DIR/lib/host_capacity.sh" && grep -q 'CG_FAKE_CGROOT' "$RICH_DIR/lib/host_capacity.sh" || return 1
    # CG_FAKE_DF_LOG (U65, review I3-4): when set, the stub appends the path it was asked about, so a case can
    # assert the preflight measured the TARGET and not some other existing path (reviewer mutant N3b: df on $HOME)
    printf '#!/bin/sh\nif [ "$#" -ne 3 ] || [ "$1" != -B1 ] || [ ! -e "$3" ]; then echo "stub df: unexpected args: $*" >&2; exit 2; fi\ncase "$2" in --output=size) printf "Size\\n%%s\\n" "${CG_FAKE_DF_SIZE:-99999999999999}"; exit 0 ;; --output=avail) ;; *) echo "stub df: unexpected args: $*" >&2; exit 2 ;; esac\n[ -z "${CG_FAKE_DF_LOG:-}" ] || printf "%%s\\n" "$3" >> "$CG_FAKE_DF_LOG"\nprintf "Avail\\n%%s\\n" "${CG_FAKE_DF_AVAIL_V:-999999999999}"\n' > "$RICH_DIR/bin/df"; chmod +x "$RICH_DIR/bin/df"
    [ "$(grep -c 'CG_FAKE_MEMINFO' "$RICH_DIR/tool/codegraph_safe.sh")" = "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" ]
}
rich_pf() {
    local kb="$1"; shift
    printf 'MemTotal: 67108864 kB\nMemAvailable: %s kB\n' "$kb" > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" \
        bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1)"; RC=$?
}
pf_val() { printf '%s\n' "$OUT" | sed -n "s/^$1=\(.*\)$/\1/p"; }
has_line() { printf '%s\n' "$OUT" | grep -qxF -- "$1"; }
has_txt() { printf '%s\n' "$OUT" | grep -qF -- "$1"; }
heap_ok() { local hm; hm="$(pf_val heap_mb)"; case "$hm" in ''|*[!0-9]*) return 1 ;; esac; [ $((hm * 1024)) -le $(($1 / 2)) ] && [ "$hm" -ge 8192 ]; }
no_writer_side_effects() { [ ! -e "$P/.codegraph/.helix_index.flock" ] && [ ! -e "$P/.codegraph/index_runs" ]; }
no_shell_noise() { ! printf '%s' "$OUT" | grep -qE 'value too great|syntax error|unbound variable|integer expression|invalid arithmetic|unary operator'; }
refused() {   # refused <label-for-detail> : memory-floor refusal, nothing PASSed, no writer side effects, no shell noise
    [ "$RC" -ne 0 ] && has_txt 'PREFLIGHT FAIL memory-floor' && ! has_txt 'PREFLIGHT PASS' && [ "$(pf_val min_mem_avail_kb)" = unresolved ] && no_writer_side_effects && no_shell_noise
}
lim() { printf '%s' "$2" > "$W/$1"; printf '%s' "$W/$1"; }   # lim <name> <content> -> path
s200() { printf '%s' "$1" | cut -c1-200; }   # the tool echoes a path through san (cut -c1-200): compare against that, so a deep TMPDIR cannot falsely fail a case

if t_want U47; then setup u47; rich_setup
    rich_pf $((31 * GK))
    n="$(printf '%s\n' "$OUT" | grep -cE '^(min_mem_avail_source=|.*\(floor:)')"
    has_line "mem_avail_kb=$((31 * GK))" && has_line "min_mem_avail_kb=$((32 * GK))" && has_line "PREFLIGHT FAIL memory: MemAvailable $((31 * GK)) kB < 32 GiB" && [ "$n" -eq 0 ] && [ "$RC" -eq 6 ]  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    t_check U47 "no knob: output is the pre-knob output (floor 32 GiB, exact FAIL line, NO source line, NO floor suffix, exit 6)" $? "rc=$RC n=$n out=$(printf '%s' "$OUT" | grep -E 'mem|floor' | tr '\n' ' ')"
fi
if t_want U48; then setup u48; rich_setup
    rich_pf $((32 * GK))
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && ! has_txt 'PREFLIGHT FAIL memory' && heap_ok $((32 * GK))
    r1=$?
    # control: the redirected copy reads the REAL /proc/meminfo when CG_FAKE_MEMINFO is unset
    real="$(sed -n 's/^MemAvailable:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)"
    o2="$(env -u CG_FAKE_MEMINFO PATH="$RICH_DIR/bin:$PATH" bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1 | sed -n 's/^mem_avail_kb=//p')"
    d=$((real - o2)); [ "$d" -lt 0 ] && d=$((-d)); [ "$d" -lt $((GK / 2)) ]; r2=$?
    t_check U48 "golden-TRUE: MemAvailable == default floor (32 GiB) PASSes with heap <= half of available; redirected copy still reads the real meminfo (control)" $((r1 + r2)) "r1=$r1 r2=$r2 real=$real copy=$o2"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U49; then setup u49; rich_setup
    f="$(lim l.yaml $'# consumer data\nmin_mem_avail_gib: 20\nother: 1\n')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"; sf="$(s200 "$f")"
    has_line "min_mem_avail_kb=$((20 * GK))" && has_line "min_mem_avail_source=$sf min_mem_avail_gib" && has_line "PREFLIGHT FAIL memory: MemAvailable $((19 * GK)) kB < 20 GiB (floor: $sf min_mem_avail_gib)" && [ "$RC" -eq 6 ]  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    r1=$?
    rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && [ "$(pf_val heap_mb)" = 10240 ] && heap_ok $((20 * GK))
    r2=$?
    t_check U49 "limits file min_mem_avail_gib: 20 lowers the floor: 19 GiB refused with exact line, 20 GiB PASS (equality) with heap 10240 <= half" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U50; then setup u50; rich_setup
    f="$(lim l.yaml $'min_mem_avail_gib: 20\n')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    rich_pf $((23 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((24 * GK))
    has_line "min_mem_avail_kb=$((24 * GK))" && has_line 'min_mem_avail_source=env CG_SAFE_MIN_MEM_AVAIL_KB' && has_txt '< 24 GiB (floor: env CG_SAFE_MIN_MEM_AVAIL_KB)' && [ "$RC" -eq 6 ]  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    r1=$?
    rich_pf $((24 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((24 * GK))
    [ "$RC" -eq 0 ]; r2=$?
    rich_pf $((39 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=$((40 * GK))     # no file: env raises the 32 GiB default
    has_txt '< 40 GiB (floor: env CG_SAFE_MIN_MEM_AVAIL_KB)' && [ "$RC" -eq 6 ]; r3=$?
    rich_pf $((32 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=$((32 * GK))     # env == default: accepted, source stays `default` (not relabelled env)
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && has_line 'min_mem_avail_source=default' && ! has_txt 'min_mem_avail_source=env'; r4=$?
    rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((20 * GK))   # env == file value: source stays the FILE
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_source=$(s200 "$f") min_mem_avail_gib" && ! has_txt 'min_mem_avail_source=env'; r5=$?
    t_check U50 "env RAISES the floor (24 GiB over a 20 GiB file; 40 GiB over the default); env == base accepted and the source line is NOT relabelled env" $((r1 + r2 + r3 + r4 + r5)) "r=$r1$r2$r3$r4$r5 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)"
fi
if t_want U51; then setup u51; rich_setup
    f="$(lim l.yaml $'min_mem_avail_gib: 20\n')"; bad=0; why=""  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    for kb in $((16 * GK)) $((19 * GK)) 20971519 1 0; do
        rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$kb
        { [ "$RC" -ne 0 ] && refused && has_txt 'may only RAISE'; } || { bad=1; why="$why [file20 env=$kb rc=$RC]"; }
    done
    for kb in $((20 * GK)) $((31 * GK)) 08388608; do                # no file: lowering below the 32 GiB default
        rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=$kb
        { refused && has_txt 'may only RAISE'; } || { bad=1; why="$why [nofile env=$kb rc=$RC]"; }
    done
    t_check U51 "env may NEVER lower the floor (below a file value or below the default): refused loudly, nothing runs" $bad "$why"
fi
if t_want U52; then setup u52; rich_setup
    bad=0; why=""
    for v in "" " 20" "abc" "-5" "+5" "1e3" "0x10" "20 GiB" "1234567890123" "99999999999999999999" "20.5"; do
        rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB="$v"
        { refused && has_txt 'not a plain decimal kB integer'; } || { bad=1; why="$why [env='$v' rc=$RC]"; }
    done
    i=0
    for v in "" "abc" "-5" "12345" "20 x" "'20'" "20.5" "0x14" "1e3" "99999999999999999999" "17592186044421"; do
        i=$((i + 1)); f="$(lim l$i.yaml "min_mem_avail_gib: $v"$'\n')"
        rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
        { refused && has_txt 'plain decimal GiB integer'; } || { bad=1; why="$why [file='$v' rc=$RC]"; }
    done
    t_check U52 "non-decimal / empty / signed / float / hex / over-long values (env kB and file GiB, incl. 2^44+5 overflow) are REFUSED, no shell noise, no writer side effects" $bad "$why"
fi
if t_want U53; then setup u53; rich_setup
    f="$(lim a.yaml $'min_mem_avail_gib: 010\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    refused && has_txt 'floor 10485760 kB' && ! has_txt '8388608'; r1=$?                         # 010 = 10 (base 10), NOT octal 8
    f="$(lim b.yaml $'min_mem_avail_gib: 09\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    refused && has_txt 'floor 9437184 kB'; r2=$?                                                  # 09 refused cleanly (below bound), no octal error
    f="$(lim c.yaml $'min_mem_avail_gib: 0020\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; r3=$?  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    f="$(lim d.yaml $'min_mem_avail_gib: 020\n')"; rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    has_line "min_mem_avail_kb=$((20 * GK))" && [ "$RC" -eq 6 ]; r4=$?  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    rich_pf $((32 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=033554432                                       # env leading zero: decimal 33554432 == default -> accepted
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((32 * GK))" && no_shell_noise; r5=$?  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=08388608                                        # decimal 8388608 < default: refused as lowering, no octal arithmetic error
    refused && has_txt '8388608 kB'; r6=$?
    t_check U53 "leading zeros are DECIMAL (010=10, 020=20, 0020=20, 09 refused cleanly, env 033554432==32 GiB, env 08388608 refused) - no octal, no arithmetic error, no writer fall-through" $((r1+r2+r3+r4+r5+r6)) "r=$r1$r2$r3$r4$r5$r6 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)"
fi
if t_want U54; then setup u54; rich_setup
    bad=0; why=""
    for g in 16 20 32; do      # heap invariant: whenever the floor lets a run PASS, heap_mb <= MemAvailable/2 and >= the heap floor
        f="$(lim h$g.yaml "min_mem_avail_gib: $g"$'\n')"; rich_pf $((g * GK)) CG_SAFE_LIMITS_FILE="$f"
        { [ "$RC" -eq 0 ] && heap_ok $((g * GK)); } || { bad=1; why="$why [floor=$g rc=$RC heap=$(pf_val heap_mb)]"; }
    done
    for g in 15 8 4 1 0; do    # below 2 x heap floor (16 GiB): refused even when the host has plenty
        f="$(lim b$g.yaml "min_mem_avail_gib: $g"$'\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
        { refused && has_txt 'lower bound'; } || { bad=1; why="$why [floor=$g rc=$RC]"; }
    done
    f="$(lim r.yaml $'min_mem_avail_gib: 4\n')"; rich_pf $((5 * GK)) CG_SAFE_LIMITS_FILE="$f"   # the reviewer's S3 case: floor 4, available 5 -> must NOT PASS (host-limit: test-fixture fixture value of the preflight unit test, not a host limit)
    { [ "$RC" -ne 0 ] && ! has_txt 'PREFLIGHT PASS'; } || { bad=1; why="$why [S3 floor4/avail5 passed]"; }
    f="$(lim m.yaml $'min_mem_avail_gib: 9999\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"  # huge but legal floor: plain refusal at the memory check, no overflow (host-limit: test-fixture fixture value of the preflight unit test, not a host limit)
    { has_txt '< 9999 GiB' && [ "$RC" -eq 6 ] && no_shell_noise; } || { bad=1; why="$why [floor9999 rc=$RC]"; }
    # host-limit: test-fixture simulated host or tool input for a derivation test
    t_check U54 "lower bound = 16 GiB (2 x heap floor): floors 16/20/32 PASS with heap_mb <= MemAvailable/2; 15/8/4/1/0 refused; floor 4 + 5 GiB never PASSes; 9999 GiB handled" $bad "$why"
fi
if t_want U55; then setup u55; rich_setup
    f="$(lim d1.yaml $'min_mem_avail_gib: 8\nmin_mem_avail_gib: 64\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    refused && has_txt 'duplicate'; r1=$?
    f="$(lim d2.yaml $'min_mem_avail_gib: 20\nmin_mem_avail_gib: 20\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    refused && has_txt 'duplicate'; r2=$?
    t_check U55 "duplicate min_mem_avail_gib keys (different or identical values) are REFUSED (no first-wins / last-wins ambiguity)" $((r1 + r2)) "r=$r1$r2"
fi
if t_want U56; then setup u56; rich_setup
    bad=0; why=""
    chk() { rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$2"; refused && has_txt "$3" || { bad=1; why="$why [$1 rc=$RC]"; }; }
    mkdir -p "$W/adir"; chk directory "$W/adir" 'not a regular file'
    chk devnull /dev/null 'not a regular file'
    chk missing "$W/nope.yaml" 'not a regular file'
    : > "$W/empty.yaml"; chk empty-file "$W/empty.yaml" 'empty'
    { printf 'min_mem_avail_gib: 20\n'; head -c 70000 /dev/zero | tr '\0' 'x'; printf '\n'; } > "$W/big.yaml"; chk oversize "$W/big.yaml" '64 KiB'
    printf '  min_mem_avail_gib: 20\n' > "$W/ind.yaml"; chk indented "$W/ind.yaml" 'top-level'
    printf 'limits:\n  min_mem_avail_gib: 20\n' > "$W/nest.yaml"; chk nested "$W/nest.yaml" 'top-level'
    printf 'min_mem_avail_gib:\n' > "$W/ev.yaml"; chk empty-value "$W/ev.yaml" 'plain decimal GiB'
    printf 'min_mem_avail_gib:   # nothing\n' > "$W/ev2.yaml"; chk empty-value-comment "$W/ev2.yaml" 'plain decimal GiB'
    rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE=; { refused && has_txt 'set but empty'; } || { bad=1; why="$why [env-empty rc=$RC]"; }
    mkfifo "$W/fifo"; OUT="$(env CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_LIMITS_FILE="$W/fifo" PATH="$RICH_DIR/bin:$PATH" timeout 8 bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1)"; RC=$?
    { [ "$RC" -ne 124 ] && [ "$RC" -ne 0 ] && has_txt 'not a regular file'; } || { bad=1; why="$why [fifo rc=$RC]"; }
    if [ "$(id -u)" -ne 0 ]; then printf 'min_mem_avail_gib: 20\n' > "$W/unr.yaml"; chmod 000 "$W/unr.yaml"; chk unreadable "$W/unr.yaml" 'not readable'; chmod 600 "$W/unr.yaml"; fi
    printf '\tmin_mem_avail_gib: 20\n' > "$W/tab.yaml"; chk tab-indented "$W/tab.yaml" 'top-level'          # T-2: TAB is indentation too ([[:space:]], not a literal blank)
    printf 'limits:\n\tmin_mem_avail_gib: 20\n' > "$W/tabn.yaml"; chk tab-nested "$W/tabn.yaml" 'top-level'
    # S-1: the size gates measure the TARGET of a symlink (a symlink to a regular file is an ACCEPTED form, U57), never the link itself
    ln -s "$W/empty.yaml" "$W/lnk-empty.yaml"; chk symlink-to-empty "$W/lnk-empty.yaml" 'empty'
    ln -s "$W/big.yaml" "$W/lnk-big.yaml"; chk symlink-to-oversize "$W/lnk-big.yaml" '64 KiB'
    ln -s "$W/lnk-big.yaml" "$W/lnk-big2.yaml"; chk symlink-chain-to-oversize "$W/lnk-big2.yaml" '64 KiB'
    mkdir -p "$P/config/index"
    ln -s "$W/empty.yaml" "$P/config/index/writer_limits.yaml"; rich_pf $((64 * GK))
    { refused && has_txt 'empty'; } || { bad=1; why="$why [convention-symlink-to-empty rc=$RC]"; }
    rm -f "$P/config/index/writer_limits.yaml"; ln -s "$W/big.yaml" "$P/config/index/writer_limits.yaml"; rich_pf $((64 * GK))
    { refused && has_txt '64 KiB'; } || { bad=1; why="$why [convention-symlink-to-oversize rc=$RC]"; }
    rm -f "$P/config/index/writer_limits.yaml"
    # T-3: the exact 64 KiB boundary (65536 accepted, 65537 refused), sanity-checked with the byte count itself
    { printf 'min_mem_avail_gib: 20\n'; head -c 65513 /dev/zero | tr "\0" "x"; printf "\n"; } > "$W/b65536.yaml"
    { printf 'min_mem_avail_gib: 20\n'; head -c 65514 /dev/zero | tr "\0" "x"; printf "\n"; } > "$W/b65537.yaml"
    [ "$(wc -c < "$W/b65536.yaml")" -eq 65536 ] && [ "$(wc -c < "$W/b65537.yaml")" -eq 65537 ] || { bad=1; why="$why [boundary fixture sizes wrong]"; }
    rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$W/b65536.yaml"
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [65536-accepted rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    chk boundary-65537 "$W/b65537.yaml" '64 KiB'
    t_check U56 "limits-file classes REFUSED loudly: directory, /dev/null, missing, FIFO (no hang), empty, >64 KiB (exact boundary 65536 ok / 65537 refused), indented (space + TAB), nested, empty value, set-but-empty env, unreadable; symlink to an empty / oversize file refused via env AND convention path (S-1)" $bad "$why"
fi
if t_want U57; then setup u57; rich_setup
    bad=0; why=""
    printf 'min_mem_avail_gib: 20 # consumer\r\nother: 1\r\n' > "$W/crlf.yaml"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$W/crlf.yaml"
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [crlf+comment rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    printf '# min_mem_avail_gib: 20\nsingle_writer: true\n' > "$W/comm.yaml"; rich_pf $((31 * GK)) CG_SAFE_LIMITS_FILE="$W/comm.yaml"
    { has_line "min_mem_avail_kb=$((32 * GK))" && has_line "PREFLIGHT FAIL memory: MemAvailable $((31 * GK)) kB < 32 GiB" && ! has_txt 'min_mem_avail_source'; } || { bad=1; why="$why [commented-out honoured]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    printf 'single_writer: true\n' > "$W/nokey.yaml"; rich_pf $((31 * GK)) CG_SAFE_LIMITS_FILE="$W/nokey.yaml"
    { has_line "min_mem_avail_kb=$((32 * GK))" && ! has_txt 'min_mem_avail_source' && [ "$RC" -eq 6 ]; } || { bad=1; why="$why [nokey rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    ln -s "$W/crlf.yaml" "$W/link.yaml"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$W/link.yaml"
    { [ "$RC" -eq 0 ]; } || { bad=1; why="$why [symlink-to-regular rc=$RC]"; }
    t_check U57 "accepted forms: CRLF + trailing comment, symlink to a regular file; a commented-out key is NOT honoured; a file without the key leaves the default (no source line)" $bad "$why"
fi
if t_want U58; then setup u58; rich_setup
    bad=0; why=""
    inj=$'x\nheap_mb=1\nPREFLIGHT PASS\n\033[31m'
    rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB="$inj"
    { [ "$(printf '%s\n' "$OUT" | grep -c '^PREFLIGHT PASS$')" -eq 0 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^heap_mb=1$')" -eq 0 ] && ! printf '%s' "$OUT" | grep -q "$(printf '\033')"; } || { bad=1; why="$why [env-injection]"; }
    rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$W/nope"$'\nPREFLIGHT PASS\nheap_mb=1'
    { [ "$(printf '%s\n' "$OUT" | grep -c '^PREFLIGHT PASS$')" -eq 0 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^heap_mb=1$')" -eq 0 ] && [ "$RC" -ne 0 ]; } || { bad=1; why="$why [path-injection]"; }
    nlf="$W/ok"$'\nPREFLIGHT PASS\nheap_mb=1\n\033[31m'; printf 'min_mem_avail_gib: 20\n' > "$nlf"       # an EXISTING, VALID file whose NAME carries the injection (T-1): the source echo must be sanitised
    rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$nlf"
    { [ "$RC" -eq 6 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^PREFLIGHT PASS$')" -eq 0 ] && [ "$(printf '%s\n' "$OUT" | grep -c '^heap_mb=1$')" -eq 0 ] && ! printf '%s' "$OUT" | grep -q "$(printf '\033')" && has_txt 'min_mem_avail_source='; } || { bad=1; why="$why [existing-file-path-injection rc=$RC]"; }
    if [ "${#W}" -lt 120 ]; then has_txt '?PREFLIGHT PASS?heap_mb=1?' || { bad=1; why="$why [sanitised-path-not-echoed]"; }; fi
    printf 'min_mem_avail_gib: x\nPREFLIGHT PASS\n' > "$W/v2.yaml"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$W/v2.yaml"
    { [ "$(printf '%s\n' "$OUT" | grep -c '^PREFLIGHT PASS$')" -eq 0 ]; } || { bad=1; why="$why [file-value-injection]"; }
    t_check U58 "untrusted env / path (missing AND existing file) / file values are sanitised before echo: no forged 'PREFLIGHT PASS' / 'heap_mb=' line, no ESC byte" $bad "$why"
fi
if t_want U59; then setup u59; rich_setup
    # The convention file's ABSOLUTE path is echoed through san (cut -c1-200), so the case must compare against that
    # truncated text (CON-212): the project is placed deep enough that the path IS truncated, which makes the case
    # pin the truncation itself instead of depending on how deep the host's TMPDIR happens to be.
    DP="$W/$(printf 'd%.0s' $(seq 1 120))/$(printf 'e%.0s' $(seq 1 120))/proj"; mkdir -p "$DP"; cp -a "$P/." "$DP/"; P="$DP"
    mkdir -p "$P/config/index"; printf 'min_mem_avail_gib: 20\n' > "$P/config/index/writer_limits.yaml"
    conv="$P/config/index/writer_limits.yaml"
    rich_pf $((19 * GK)); r1=0
    { [ "${#conv}" -gt 231 ] && has_line "min_mem_avail_kb=$((20 * GK))" && has_line "min_mem_avail_source=$(s200 "$conv") min_mem_avail_gib"; } || r1=1  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    # host-limit: test-fixture simulated host or tool input for a derivation test
    printf 'min_mem_avail_gib: 24\n' > "$W/other.yaml"; rich_pf $((23 * GK)) CG_SAFE_LIMITS_FILE="$W/other.yaml"; r2=0; has_line "min_mem_avail_kb=$((24 * GK))" || r2=1
    rm -f "$P/config/index/writer_limits.yaml"; mkdir "$P/config/index/writer_limits.yaml"; rich_pf $((64 * GK)); r3=0; refused && has_txt 'not a regular file' || r3=1
    rmdir "$P/config/index/writer_limits.yaml"; r4=0
    ln -s "$W/no-such-target.yaml" "$P/config/index/writer_limits.yaml" && [ -L "$P/config/index/writer_limits.yaml" ] && [ ! -e "$P/config/index/writer_limits.yaml" ] || r4=1
    rich_pf $((64 * GK))   # dangling symlink AT the convention path: must be refused, not ignored (a fixture failure is recorded on r4 itself, T-4)
    { refused && has_txt 'not a regular file'; } || r4=1; rm -f "$P/config/index/writer_limits.yaml"
    t_check U59 "convention file <project>/config/index/writer_limits.yaml is discovered without any env; an explicit CG_SAFE_LIMITS_FILE overrides it; a non-regular convention path (directory, DANGLING SYMLINK) is refused" $((r1 + r2 + r3 + r4)) "r=$r1$r2$r3$r4"
fi
if t_want U60; then setup u60; rich_setup; export STUB_PATCH_RC=0
    lw() {   # lw <extra env...> : real `init` through the redirected copy; OUT/RC
        printf 'MemTotal: 67108864 kB\nMemAvailable: %s kB\n' $((64 * GK)) > "$W/meminfo"
        OUT="$(env PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" --poll-s 1 --watch-interval 1 --tripwire-interval 1 --wait init 2>&1)"; RC=$?
    }
    lw; ctl=$RC; ctlout="$OUT"                                       # control: no live writer, rich host -> NOT refused by the guard and NOT by preflight
    rm -f "$P/.codegraph/codegraph.lock"; : > "$STUB_CALL_LOG"
    mkdir -p "$P/.codegraph"; spawn_cg_identity; echo "$LIVE" > "$P/.codegraph/codegraph.lock"
    lw; a=$RC; lw CG_SAFE_LIMITS_FILE="$(lim lim16.yaml $'min_mem_avail_gib: 16\n')"; b=$RC  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    [ "$ctl" -ne 3 ] && [ "$ctl" -ne 6 ] && [ "$a" -eq 3 ] && [ "$b" -eq 3 ] && no_bulk_calls && [ "$(t_pid_state "$LIVE")" != "-" ]
    t_check U60 "REAL live writer (lock holder with codegraph identity): init refused with exit 3 both with the default floor and with the lowered floor; control without a writer is neither 3 nor 6" $? "ctl=$ctl a=$a b=$b ctlout=$(printf '%s' "$ctlout" | tail -2 | tr '\n' ' ')"
    t_kill_codegraph_pid "$LIVE"
fi
if t_want U61; then setup u61; rich_setup
    # the read-only preflight op never reaches writer code on ANY refused/odd value (no flock file, no index_runs, no 'host preflight FAILED' die line)
    bad=0; why=""
    for v in 08 09 0 abc "" 17592186044421; do
        f="$(lim p.yaml "min_mem_avail_gib: $v"$'\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
        { no_writer_side_effects && no_shell_noise && ! has_txt 'host preflight FAILED'; } || { bad=1; why="$why [$v]"; }
    done
    t_check U61 "preflight op on bad file values creates no flock/index_runs, prints no bulk-path die line (S2)" $bad "$why"
fi

if t_want U62; then setup u62; rich_setup
    bad=0; why=""
    f="$(lim p1.yaml $'min_mem_avail_gib: 20\nmin_mem_avail_gib_x: 5\n')"; rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"     # a PREFIX key is not a duplicate of the real key (host-limit: test-fixture fixture value of the preflight unit test, not a host limit)
    { has_line "min_mem_avail_kb=$((20 * GK))" && [ "$RC" -eq 6 ] && ! has_txt 'duplicate'; } || { bad=1; why="$why [prefix-key rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    f="$(lim p2.yaml $'min_mem_avail_gib_x: 5\nmin_mem_avail_gib: 20\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [prefix-key-first rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    f="$(lim z.yaml $'min_mem_avail_gib: 00020\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"                    # zero-padded beyond 4 chars: 5 chars but decimal 20 (host-limit: test-fixture fixture value of the preflight unit test, not a host limit)
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [00020 rc=$RC]"; }  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    f="$(lim z2.yaml $'min_mem_avail_gib: 0000000\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"                 # all zeros = 0 < bound: refused cleanly (host-limit: test-fixture fixture value of the preflight unit test, not a host limit)
    { refused && has_txt 'lower bound'; } || { bad=1; why="$why [zeros rc=$RC]"; }
    t_check U62 "prefix keys (min_mem_avail_gib_x) are not duplicates of the real key; zero-padded values longer than 4 chars are decimal (00020 = 20)" $bad "$why"
fi

if t_want U63; then setup u63; rich_setup
    # S-1 class sibling: db_bytes (the free-disk requirement) must measure the TARGET of a symlinked codegraph.db, not the link
    mkdir -p "$P/.codegraph"; head -c 3145728 /dev/zero > "$W/real.db"; ln -s "$W/real.db" "$P/.codegraph/codegraph.db"
    rich_pf $((64 * GK))
    [ "$(pf_val db_bytes)" = 3145728 ]
    t_check U63 "symlinked .codegraph/codegraph.db: db_bytes is the TARGET size (3145728), not the link size" $? "db_bytes=$(pf_val db_bytes)"
fi

if t_want U64; then setup u64; rich_setup
    # review I3-1: the REAL disk read of the preflight (codegraph_safe.sh `df -B1 --output=avail <target>`), with
    # only memory faked. No stub df on PATH: free_bytes must be the number the real df reports for the same target
    # (control needle: an independent real df read of that target, taken right after; equal within 1 GiB, since
    # other writers on the volume move it between the two reads).
    printf 'MemTotal: 67108864 kB\nMemAvailable: %s kB\n' $((64 * GK)) > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 \
        bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1)"; RC=$?
    fb="$(pf_val free_bytes)"; tgt="$P/.codegraph"; [ -d "$tgt" ] || tgt="$P"
    ref="$(df -B1 --output=avail "$tgt" 2>/dev/null | tail -n 1 | tr -d ' ')"
    case "$fb$ref" in ''|*[!0-9]*) false ;; *) d=$((fb - ref)); [ "${d#-}" -lt 1073741824 ] ;; esac
    t_check U64 "preflight's real df read: free_bytes is numeric and matches an independent df of the same target (no stub df)" $? \
        "free_bytes=$fb ref=$ref rc=$RC out=$(printf '%s' "$OUT" | head -c 300 | tr '\n' ' ')"
fi

if t_want U65; then setup u65; rich_setup
    # review I3-4 (reviewer mutant N3b): the stub df records each path it is asked about; the preflight's df read
    # must name the target (.codegraph when it exists, else the project), never another existing directory such
    # as $HOME, which shares a filesystem with the target on most hosts and so passed U64 unseen.
    mkdir -p "$P/.codegraph"; : > "$W/df.log"
    rich_pf $((64 * GK)) CG_FAKE_DF_LOG="$W/df.log"
    want="$(cd "$P/.codegraph" && pwd -P)"; got="$(head -n 1 "$W/df.log")"
    gotr="$( [ -n "$got" ] && cd "$got" 2>/dev/null && pwd -P )"
    [ "$(pf_val free_bytes)" = 999999999999 ] && [ -n "$got" ] && [ "$gotr" = "$want" ]
    t_check U65 "preflight's df read names the target (.codegraph), not another path" $? \
        "df_paths=$(tr '\n' ' ' < "$W/df.log") want=$want free_bytes=$(pf_val free_bytes) rc=$RC"
fi

# ----------------------------------------------------------------------------
# U66-U70 (operator mandate 2026-12-09, §12.11 / §11.4.6): the MemAvailable floor, the heap floor and the disk floor
# are DERIVED from the measured host, never a literal tuned to one machine. `rich_pf_host <MemTotal-kB> <MemAvailable-kB>
# [VAR=VAL ...]` is rich_pf with a chosen MemTotal (rich_pf pins 64 GiB, on which the derived values equal the historical
# 32 GiB / 8192 MiB / 16 GiB numbers, so U47-U63 are unchanged). Proven miss: a 30 GiB host could never pass the old
# 32 GiB floor.
rich_pf_host() {
    local tk="$1" kb="$2"; shift 2
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' "$tk" "$kb" > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" \
        bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1)"; RC=$?
}
if t_want U66; then setup u66; rich_setup
    rich_pf_host $((30 * GK)) $((16 * GK))
    [ "$(pf_val min_mem_avail_kb)" = $((15 * GK)) ] && ! has_txt 'PREFLIGHT FAIL memory' && [ "$(pf_val heap_mb)" = 8192 ] && [ "$RC" -eq 0 ]
    t_check U66 "30 GiB host: derived default floor 15 GiB (50% of MemTotal, never the 32 GiB literal) PASSes with 16 GiB available; heap 8192" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U67; then setup u67; rich_setup
    rich_pf_host $((4 * GK)) $((3 * GK))
    [ "$(pf_val min_mem_avail_kb)" = $((2 * GK)) ] && [ "$(pf_val heap_mb)" = 1536 ] && [ "$(pf_val heap_floor_mb)" = 1024 ] && [ "$RC" -eq 0 ]; r1=$?
    o1="$OUT"; rich_pf_host $((1 * GK)) $((1 * GK))     # 1 GiB host: 25% = 256 MiB is clamped UP to the 512 MiB lower clamp
    [ "$(pf_val heap_floor_mb)" = 512 ] && [ "$(pf_val min_mem_avail_kb)" = $((1 * GK)) ]; r2=$?
    OUT="$o1$OUT"
    t_check U67 "4 GiB host: floor 2 GiB, heap floor 1024 MiB (25% of MemTotal), heap 1536 (half of available) - PASS; 1 GiB host: heap floor clamped up to 512 MiB, floor 1 GiB" $((r1+r2)) "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U68; then setup u68; rich_setup
    rich_pf_host $((4 * GK)) $((1 * GK))
    has_line "PREFLIGHT FAIL memory: MemAvailable $((1 * GK)) kB < 2 GiB" && [ "$RC" -eq 6 ]  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    t_check U68 "4 GiB host with 1 GiB available: refused against the DERIVED 2 GiB floor (exact line names the derived number)" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL' | tr '\n' ' ')"   # host-limit: test-fixture description of a simulated host
fi
if t_want U69; then setup u69; rich_setup
    rich_pf_host $((1024 * GK)) $((900 * GK))
    [ "$(pf_val min_mem_avail_kb)" = $((32 * GK)) ] && [ "$(pf_val heap_floor_mb)" = 8192 ] && [ "$RC" -eq 0 ]
    t_check U69 "1 TiB host: derived floor clamps at 32 GiB and heap floor at 8192 MiB (upper clamps, not host-tuned literals)" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"   # host-limit: test-fixture description of a simulated host
fi
if t_want U70; then setup u70; rich_setup
    # host-limit: test-fixture simulated host or tool input for a derivation test
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((23 * 1073741824))
    # host-limit: test-fixture simulated host or tool input for a derivation test
    r1=1; [ "$(pf_val min_free_bytes)" = $((22 * 1073741824)) ] && [ "$(pf_val tripwire_bytes)" = $((20 * 1073741824)) ] && ! has_txt 'PREFLIGHT FAIL disk' && r1=0
    # host-limit: test-fixture simulated host or tool input for a derivation test
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((21 * 1073741824))
    r2=1; has_txt 'PREFLIGHT FAIL disk' && [ "$RC" -eq 6 ] && r2=0    # review F4: between the tripwire and the floor is REFUSED
    # host-limit: test-fixture simulated host or tool input for a derivation test
    t_check U70 "40 GiB volume: disk floor = 20 GiB tripwire + 2 GiB derived allowance (5% of the volume) - 23 GiB free PASSes, 21 GiB (above the tripwire, below the floor) refused" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | grep -E 'free|disk|tripwire' | tr '\n' ' ')"
fi

# U71-U75 (review r1 F1-F5, F15): cgroup-aware memory, scarcer-only test override, tripwire-aware disk floor, thread reserve.
cg_fixture() {   # cg_fixture <max-kB|max> <current-kB> : a v2 tree whose limit sits on the ANCESTOR app.slice
    local d="$W/cg"; mkdir -p "$d/app.slice/s.scope"; printf '0::/app.slice/s.scope\n' > "$W/proccg"
    if [ "$1" = max ]; then printf 'max\n'; else printf '%s\n' $(($1 * 1024)); fi > "$d/app.slice/memory.max"
    printf 'max\n' > "$d/app.slice/memory.high"; printf '%s\n' $(($2 * 1024)) > "$d/app.slice/memory.current"
    printf 'inactive_file 0\n' > "$d/app.slice/memory.stat"
    printf 'max\n' > "$d/app.slice/s.scope/memory.max"; printf 'max\n' > "$d/app.slice/s.scope/memory.high"
    printf '0\n' > "$d/app.slice/s.scope/memory.current"
}
if t_want U71; then setup u71; rich_setup
    # 64 GiB host, 60 GiB MemAvailable host-wide, but the session's ANCESTOR slice is capped at 24 GiB with 23.5 GiB charged
    cg_fixture $((24 * GK)) $((23 * GK + GK / 2))
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg"
    r1=1; [ "$(pf_val mem_total_kb)" = $((24 * GK)) ] && [ "$(pf_val mem_avail_kb)" = $((GK / 2)) ] \
        && [ "$(pf_val min_mem_avail_kb)" = $((12 * GK)) ] && has_txt 'PREFLIGHT FAIL memory' && [ "$RC" -eq 6 ] && r1=0
    o1="$OUT"; cg_fixture max 0; printf 'garbage\n' > "$W/cg/app.slice/memory.high"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg"
    r2=1; [ "$(pf_val mem_avail_kb)" = unreadable ] && has_txt 'PREFLIGHT FAIL memory' && [ "$RC" -ne 0 ] && r2=0
    OUT="$o1$OUT"
    t_check U71 "cgroup-aware memory: an ancestor slice cap (24 GiB, 0.5 GiB headroom) wins over host MemTotal/MemAvailable and REFUSES; a malformed limit file is FAIL, never guessed" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL' | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U72; then setup u72; rich_setup
    rich_pf_host $((64 * GK)) $((10 * GK)) CG_SAFE_TEST_MEMTOTAL_KB=$((4 * GK))   # host-limit: test-fixture simulated host sizes for a derivation test
    [ "$(pf_val min_mem_avail_kb)" = $((32 * GK)) ] && has_txt 'PREFLIGHT FAIL memory' && [ "$RC" -eq 6 ] && [ "$(pf_val heap_cap_mb)" = 2457 ]
    t_check U72 "CG_SAFE_TEST_MEMTOTAL_KB is scarcer-only: a 4 GiB override on a 64 GiB host never lowers the 32 GiB floor (still FAIL with 10 GiB available) and only lowers the heap cap" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
if t_want U73; then setup u73; rich_setup
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((64 * GK)) > "$W/meminfo"
    u73_size=$((40 * 1073741824)); u73_avail=$((8 * 1073741824))   # host-limit: test-fixture simulated volume size and free space
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 \
        CG_FAKE_DF_SIZE=$u73_size CG_FAKE_DF_AVAIL_V=$u73_avail \
        bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" --tripwire-min-gib 5 preflight 2>&1)"; RC=$?  # host-limit: test-fixture simulated host or tool input for a derivation test
    # host-limit: test-fixture simulated host or tool input for a derivation test
    r1=1; [ "$(pf_val min_free_bytes)" = $((7 * 1073741824)) ] && ! has_txt 'PREFLIGHT FAIL disk' && r1=0
    # RM6: a DB larger than 5% of the volume (4 GiB on 40 GiB): allowance = 2 x DB = 8 GiB, floor = 20 + 8 GiB
    # host-limit: test-fixture simulated host or tool input for a derivation test
    mkdir -p "$P/.codegraph"; truncate -s $((4 * 1073741824)) "$P/.codegraph/codegraph.db"
    # host-limit: test-fixture simulated host or tool input for a derivation test
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((27 * 1073741824))
    # host-limit: test-fixture simulated host or tool input for a derivation test
    r2=1; [ "$(pf_val min_free_bytes)" = $((28 * 1073741824)) ] && has_txt 'PREFLIGHT FAIL disk' && r2=0
    rm -f "${P:?}/.codegraph/codegraph.db"
    # host-limit: test-fixture simulated host or tool input for a derivation test
    t_check U73 "disk floor follows the tripwire (5 GiB -> 7 GiB floor) and 2 x the existing DB (4 GiB DB -> 28 GiB floor, 27 GiB free refused)" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | grep -E 'free|disk|db_' | tr '\n' ' ')"
fi
if t_want U74; then setup u74; rich_setup
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    OUT="$(env -u CG_SAFE_MIN_THREAD_HEADROOM PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" \
        taskset -c 0 bash -c 'ulimit -Su 4096; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r1=1; [ "$(pf_val thread_limit)" = 4096 ] && [ "$(pf_val min_thread_headroom)" = 1024 ] && r1=0
    o1="$OUT"
    OUT="$(env -u CG_SAFE_MIN_THREAD_HEADROOM PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" \
        taskset -c 0 bash -c 'ulimit -Su 100000 2>/dev/null || exit 77; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"; rc=$?  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r2=1; if [ "$rc" -eq 77 ]; then r2=0; echo "  note U74: RLIMIT_NPROC hard limit below 100000 - large-limit leg not run"; else [ "$(pf_val min_thread_headroom)" = 5000 ] && r2=0; fi  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    OUT="$o1$OUT"
    # host-limit: test-fixture simulated host or tool input for a derivation test
    t_check U74 "thread reserve: ulimit -u 4096 keeps the historical 1024 (review F5: never 204); a 100000 limit raises it to 5% = 5000" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | grep -E 'thread' | tr '\n' ' ')"
fi
if t_want U75; then setup u75; rich_setup
    # host-limit: test-fixture simulated host input for a derivation test
    # 30 GiB + 200 MiB host: the derived floor (50% of total) is 15831040 kB, not a whole GiB, so the kB form of the message is used
    rich_pf_host $((30 * GK + 200 * 1024)) $((10 * GK))
    [ "$(pf_val min_mem_avail_kb)" = 15831040 ] && has_line "PREFLIGHT FAIL memory: MemAvailable $((10 * GK)) kB < 15831040 kB" && [ "$RC" -eq 6 ]
    t_check U75 "kB form of the memory FAIL message: a derived floor that is not a whole GiB (30.2 GiB host -> 15831040 kB) is printed in kB as the exact line, with no floor-source suffix" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL' | tr '\n' ' ')"
fi

# U76 (review r2 F-A): the thread preflight also honours the cgroup pids budget of the chain (pids.max is what makes
# fork/clone fail inside a scope). Fixture: the scope allows 6000 with 208 charged (headroom 5792, reserve 1024 on 1 core):
# PASS; then 5400 charged (headroom 600 < 1024): FAIL threads with exit 6; a malformed pids.max is FAIL, never guessed.
if t_want U76; then setup u76; rich_setup
    cg_fixture max 0; printf '6000\n' > "$W/cg/app.slice/s.scope/pids.max"; printf '208\n' > "$W/cg/app.slice/s.scope/pids.current"
    printf 'max\n' > "$W/cg/app.slice/pids.max"; printf '9000\n' > "$W/cg/app.slice/pids.current"
    # host-limit: test-fixture simulated host or tool input for a derivation test
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0
    r1=1; [ "$(pf_val cgroup_pids_free)" = 5792 ] && [ "$(pf_val cgroup_pids_limit)" = 6000 ] && [ "$(pf_val min_pids_headroom)" = 1024 ] \
        && ! has_txt 'PREFLIGHT FAIL threads' && r1=0
    o1="$OUT"; printf '5400\n' > "$W/cg/app.slice/s.scope/pids.current"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r2=1; [ "$(pf_val cgroup_pids_free)" = 600 ] && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 600 < 1024 (pids.max 6000) — §12.12" && [ "$RC" -eq 6 ] && r2=0
    o2="$OUT"; printf 'lots\n' > "$W/cg/app.slice/s.scope/pids.max"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    # review r3 R3-B / CM4: the malformed pids.max must reach the pids branch (each controller is measured on its own),
    # so the exact unreadable-budget line is printed while the memory measurement still succeeds
    r3=1; [ "$RC" -eq 6 ] && [ "$(pf_val cgroup_pids_free)" = unreadable ] \
        && has_line "PREFLIGHT FAIL threads: cgroup pids budget unreadable (pids.max/pids.current of the chain)" \
        && [ "$(pf_val mem_avail_kb)" = $((60 * GK)) ] && ! has_txt 'PREFLIGHT PASS' && no_shell_noise && r3=0
    OUT="$o1$o2$OUT"
    t_check U76 "cgroup pids budget: scope pids.max 6000 with 208 charged passes (5792 >= 1024); 5400 charged is FAIL threads (600 < 1024, exit 6); a malformed pids.max is the pids-unreadable FAIL while memory is still measured" $((r1 + r2 + r3)) "r1=$r1 r2=$r2 r3=$r3 out=$(printf '%s' "$OUT" | grep -E 'pids|thread|mem_avail|FAIL' | tr '\n' ' ')"
fi
# U78 (review r3 R3-A / R3-B): the thread reserve grows with each level's own pids.max, so the binding level is the one
# with the least slack (free - its own reserve), not the least raw headroom. Fixture 2 of the review (1 core): scope 6000
# with 4600 charged (free 1400, reserve 1024, slack 376); the ancestor app.slice 40000 with 38100 charged (free 1900,
# reserve 2000, slack -100): the ANCESTOR binds and the preflight FAILs (exit 6). CM2: free == reserve (6000 with 4976
# charged: 1024 == 1024) PASSES. CM5: CG_SAFE_MIN_THREAD_HEADROOM=3000 raises the pids reserve too (free 2500 < 3000 FAILs).
u78_cg() {   # u78_cg <scope-current> <slice-max|max> <slice-current>
    cg_fixture max 0; printf '6000\n' > "$W/cg/app.slice/s.scope/pids.max"; printf '%s\n' "$1" > "$W/cg/app.slice/s.scope/pids.current"
    printf '%s\n' "$2" > "$W/cg/app.slice/pids.max"; printf '%s\n' "$3" > "$W/cg/app.slice/pids.current"
}
if t_want U78; then setup u78; rich_setup
    u78_cg 4600 40000 38100   # host-limit: test-fixture review r3 fixture 2 (pids charged per level)
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r1=1; [ "$(pf_val cgroup_pids_free)" = 1900 ] && [ "$(pf_val cgroup_pids_limit)" = 40000 ] && [ "$(pf_val min_pids_headroom)" = 2000 ] \
        && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 1900 < 2000 (pids.max 40000) — §12.12" && [ "$RC" -eq 6 ] && r1=0
    o1="$OUT"; u78_cg 4976 max 0   # host-limit: test-fixture free exactly equal to the reserve (1024)
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r2=1; [ "$(pf_val cgroup_pids_free)" = 1024 ] && [ "$(pf_val min_pids_headroom)" = 1024 ] && ! has_txt 'PREFLIGHT FAIL' && [ "$RC" -eq 0 ] && r2=0
    o2="$OUT"; u78_cg 3500 max 0   # host-limit: test-fixture free 2500 below a raised reserve of 3000
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" CG_SAFE_MIN_THREAD_HEADROOM=3000 taskset -c 0  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
    r3=1; [ "$(pf_val min_pids_headroom)" = 3000 ] && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 2500 < 3000 (pids.max 6000) — §12.12" && [ "$RC" -eq 6 ] && r3=0
    OUT="$o1$o2$OUT"
    t_check U78 "pids binding level = least slack over the chain: an ancestor (1900 free, reserve 2000 of pids.max 40000) binds over a scope with less raw headroom (1400 free, reserve 1024) and FAILs; free == reserve PASSES; the env raise applies to the pids reserve" $((r1 + r2 + r3)) "r1=$r1 r2=$r2 r3=$r3 out=$(printf '%s' "$OUT" | grep -E 'pids|thread|FAIL' | tr '\n' ' ')"
fi
# U79 (review r3 R3-G): CG_SAFE_MIN_THREAD_HEADROOM of more than 18 digits is FAIL with its own message (never "is not a
# decimal", never a shell "integer expression" error); 18 digits is a valid (huge) raise; leading zeros are decimal.
if t_want U79; then setup u79; rich_setup
    u78_cg 208 max 0
    u79() { rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" CG_SAFE_MIN_THREAD_HEADROOM="$1" taskset -c 0; }  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    u79 123456789012345678901234   # host-limit: test-fixture 24-digit raise value
    r1=1; [ "$RC" -ne 0 ] && has_line "PREFLIGHT FAIL threads: CG_SAFE_MIN_THREAD_HEADROOM '123456789012345678901234' is too large (more than 18 digits)" \
        && ! has_txt 'is not a decimal' && no_shell_noise && ! has_txt 'PREFLIGHT PASS' && r1=0
    o1="$OUT"; u79 999999999999999999   # host-limit: test-fixture 18-digit raise value
    r2=1; [ "$RC" -eq 6 ] && [ "$(pf_val min_thread_headroom)" = 999999999999999999 ] && [ "$(pf_val min_pids_headroom)" = 999999999999999999 ] \
        && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 5792 < 999999999999999999 (pids.max 6000) — §12.12" \
        && ! has_txt 'CG_SAFE_MIN_THREAD_HEADROOM' && no_shell_noise && r2=0
    o2="$OUT"; u79 0003000   # host-limit: test-fixture leading zeros
    # (the RLIMIT reserve stays the live derived value, 5% of the host's ulimit -u, above 3000; the pids reserve of the
    # 6000 limit is 1024, so the raise shows there)
    r3=1; [ "$(pf_val min_pids_headroom)" = 3000 ] && ! has_txt 'PREFLIGHT FAIL' && no_shell_noise && r3=0
    o3="$OUT"; u79 12a
    r4=1; [ "$RC" -ne 0 ] && has_line "PREFLIGHT FAIL threads: CG_SAFE_MIN_THREAD_HEADROOM '12a' is not a decimal" && no_shell_noise && r4=0
    OUT="$o1$o2$o3$OUT"
    t_check U79 "CG_SAFE_MIN_THREAD_HEADROOM: 24 digits is 'too large' FAIL without shell noise; 18 digits is a valid raise; 0003000 = 3000; 12a is 'not a decimal'" $((r1 + r2 + r3 + r4)) "r1=$r1 r2=$r2 r3=$r3 r4=$r4 out=$(printf '%s' "$OUT" | grep -E 'thread|pids|FAIL' | tr '\n' ' ')"  # host-limit: test-fixture fixture value of the preflight unit test, not a host limit
fi
# U80 (review r3, consequence of the per-controller walk): an unreadable core count (malformed cpu.max of the chain) is a
# threads FAIL, never the silent 1-core fallback that would shrink every derived thread reserve; memory is still measured.
if t_want U80; then setup u80; rich_setup
    u78_cg 208 max 0; printf '1 x\n' > "$W/cg/app.slice/cpu.max"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg"
    [ "$RC" -eq 6 ] && has_line "PREFLIGHT FAIL threads: core count unreadable (nproc or cgroup cpu.max of the chain)" \
        && [ "$(pf_val mem_avail_kb)" = $((60 * GK)) ] && ! has_txt 'PREFLIGHT PASS' && no_shell_noise
    t_check U80 "a malformed cgroup cpu.max is a threads FAIL (core count unreadable), not a 1-core fallback; memory is still measured" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'core|thread|mem_avail|FAIL' | tr '\n' ' ')"
fi
# U81 (review r4 F-A): the LIVE chain shape — three limited pids levels with an unlimited level between them (measured
# 2026-12-15: scope 6000 -> app.slice 16384 -> user@1000.service max -> user-1000.slice 40000 -> user.slice max). 1 core:
# reserves 1024 / 1024 / 2000. The outermost limited level binds: 1900 free of 40000 is FAIL threads (exit 6) even though
# the scope (5000 free) and app.slice (14000 free) are far from their limits; 2100 free PASSES. Kills RV-P2 (the preflight
# drops the outermost of 3+ levels) and RV-P4 (the capacity library's walk stops at the middle `max` level).
u81_cg() {   # u81_cg <user-1000.slice pids.current>
    local d="$W/cg5" r=/user.slice/user-1000.slice/user@1000.service/app.slice/s.scope
    mkdir -p "$d$r"; printf '0::%s\n' "$r" > "$W/proccg5"
    printf '6000\n' > "$d$r/pids.max"; printf '1000\n' > "$d$r/pids.current"   # host-limit: test-fixture live-shape scope
    printf '16384\n' > "$d${r%/*}/pids.max"; printf '2384\n' > "$d${r%/*}/pids.current"   # host-limit: test-fixture live-shape app.slice
    printf 'max\n' > "$d/user.slice/user-1000.slice/user@1000.service/pids.max"; printf '2570\n' > "$d/user.slice/user-1000.slice/user@1000.service/pids.current"
    printf '40000\n' > "$d/user.slice/user-1000.slice/pids.max"; printf '%s\n' "$1" > "$d/user.slice/user-1000.slice/pids.current"   # host-limit: test-fixture live-shape outermost limited level
    printf 'max\n' > "$d/user.slice/pids.max"; printf '2596\n' > "$d/user.slice/pids.current"
}
if t_want U81; then setup u81; rich_setup
    u81_cg 38100   # host-limit: test-fixture 1900 free below the 2000 reserve of pids.max 40000
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg5" CG_FAKE_CGROOT="$W/cg5" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r1=1; [ "$(pf_val cgroup_pids_free)" = 1900 ] && [ "$(pf_val cgroup_pids_limit)" = 40000 ] && [ "$(pf_val min_pids_headroom)" = 2000 ] \
        && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 1900 < 2000 (pids.max 40000) — §12.12" && [ "$RC" -eq 6 ] && r1=0
    o1="$OUT"; u81_cg 37900   # host-limit: test-fixture 2100 free above the 2000 reserve
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg5" CG_FAKE_CGROOT="$W/cg5" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r2=1; [ "$(pf_val cgroup_pids_free)" = 2100 ] && [ "$(pf_val cgroup_pids_limit)" = 40000 ] && ! has_txt 'PREFLIGHT FAIL' && [ "$RC" -eq 0 ] && r2=0
    # review r4 nit: pids.max 0 on a level is a real limit (nothing may fork there), not an unreadable budget
    o2="$OUT"; printf '0\n' > "$W/cg5/user.slice/user-1000.slice/user@1000.service/app.slice/pids.max"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg5" CG_FAKE_CGROOT="$W/cg5" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    r3=1; [ "$RC" -eq 6 ] && has_line "PREFLIGHT FAIL threads: cgroup pids.max is 0 on a level of the chain (no process may be created) — §12.12" \
        && ! has_txt 'cgroup pids budget unreadable' && r3=0
    OUT="$o1$o2$OUT"
    t_check U81 "live chain shape (3 limited pids levels, an unlimited level in the middle): the outermost level binds - 1900 free of 40000 (reserve 2000) is FAIL threads exit 6, 2100 free PASSES; a pids.max of 0 is its own FAIL, not 'unreadable'" $((r1 + r2 + r3)) "r1=$r1 r2=$r2 r3=$r3 out=$(printf '%s' "$OUT" | grep -E 'pids|thread|FAIL' | tr '\n' ' ')"
fi
# U77 (review r2 P-1): CG_SAFE_MIN_THREAD_HEADROOM may only RAISE the derived thread reserve, never lower it (scarcer-only):
# with ulimit -u 4096 the derived reserve is 1024; env 0 keeps 1024, env 3000 raises it; a non-decimal value is FAIL.
if t_want U77; then setup u77; rich_setup
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    u77() { OUT="$(env PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM="$1" \
        taskset -c 0 bash -c 'ulimit -Su 4096; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"; RC=$?; }  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    u77 0; r1=1; [ "$(pf_val min_thread_headroom)" = 1024 ] && r1=0; o1="$OUT"
    u77 3000; r2=1; [ "$(pf_val min_thread_headroom)" = 3000 ] && r2=0; o2="$OUT"
    u77 abc; r3=1; [ "$RC" -ne 0 ] && has_txt 'PREFLIGHT FAIL threads: CG_SAFE_MIN_THREAD_HEADROOM' && r3=0
    OUT="$o1$o2$OUT"
    t_check U77 "CG_SAFE_MIN_THREAD_HEADROOM is raise-only: 0 keeps the derived 1024, 3000 raises it, a non-decimal value is FAIL" $((r1 + r2 + r3)) "r1=$r1 r2=$r2 r3=$r3 out=$(printf '%s' "$OUT" | grep -E 'thread|FAIL' | tr '\n' ' ')"
fi

# U84 (review r7 N9): an RLIMIT_NPROC that `ulimit -u` reports as neither a decimal nor 'unlimited' (or a decimal of more
# than 18 digits) is FAIL threads with its own line, exit 6, never the silent historical 1024 reserve and never shell noise
# from the headroom arithmetic; 'unlimited' keeps the derived reserve max(1024, 64 x cores) with no RLIMIT comparison and
# PASSes (control). `ulimit -u` is faked by an exported bash function that shadows the builtin for -u only.
if t_want U84; then setup u84; rich_setup
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    u84() { OUT="$(env PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 U84_NPROC="$1" \
        taskset -c 0 bash -c 'ulimit() { if [ "${1-}" = -u ]; then printf "%s\n" "$U84_NPROC"; else builtin ulimit "$@"; fi; }; export -f ulimit; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"; RC=$?; }  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1 and the case is deterministic
    u84 unlimited; r1=1; [ "$(pf_val thread_limit)" = unlimited ] && [ "$(pf_val min_thread_headroom)" = 1024 ] && ! has_txt 'PREFLIGHT FAIL' && [ "$RC" -eq 0 ] && no_shell_noise && r1=0; o1="$OUT"
    u84 12x; r2=1; has_line "PREFLIGHT FAIL threads: RLIMIT_NPROC unreadable (ulimit -u printed '12x')" && [ "$(pf_val thread_limit)" = unreadable ] \
        && [ "$(pf_val min_thread_headroom)" = unresolved ] && [ "$RC" -eq 6 ] && ! has_txt 'PREFLIGHT PASS' && no_shell_noise && r2=0; o2="$OUT"
    u84 ''; r3=1; has_line "PREFLIGHT FAIL threads: RLIMIT_NPROC unreadable (ulimit -u printed '')" && [ "$RC" -eq 6 ] && no_shell_noise && r3=0; o3="$OUT"
    u84 1234567890123456789; r4=1; has_line "PREFLIGHT FAIL threads: RLIMIT_NPROC unreadable (ulimit -u printed '1234567890123456789')" && [ "$RC" -eq 6 ] && no_shell_noise && r4=0   # host-limit: test-fixture a 19-digit RLIMIT_NPROC (outside int64-safe range)
    OUT="$o1$o2$o3$OUT"
    t_check U84 "ulimit -u neither decimal nor 'unlimited' (12x, empty, 19 digits) is its own FAIL threads line, exit 6, no shell noise, reserve 'unresolved'; 'unlimited' keeps the derived 1024 and PASSes" $((r1 + r2 + r3 + r4)) "r1=$r1 r2=$r2 r3=$r3 r4=$r4 out=$(printf '%s' "$OUT" | grep -E 'thread|FAIL|PASS' | tr '\n' ' ' | cut -c1-400)"
fi

# U85 (review r8 F8/F9): (a) the library's own NOTICE survives the --wait path (the call site no longer discards stderr): with an
# invalid HELIX_TIMEOUT_SCALE the library prints its NOTICE and the --wait output carries it; (b) the test-only CG_SAFE_TEST_SVEXIT_BASE_S may only SHORTEN the reference base: the real
# `case` line is evaluated with 1/29/30/31/900/0/abc and must yield 1/29/30/30/30/30/30 (a production run can never be
# lengthened by the hook).
if t_want U85; then setup u85; export STUB_PATCH_RC=0
    mkdir -p "$W/tool" "$W/lib"; cp -r "$HERM_DIR/tool/." "$W/tool/"; cp "$HERM_DIR/lib/host_capacity.sh" "$W/lib/"
    nr=1   # (no library edit: an invalid HELIX_TIMEOUT_SCALE makes the library itself print its NOTICE)
    SAFE_U85_SAVED="$SAFE"; SAFE="$W/tool/codegraph_safe.sh"
    HELIX_TIMEOUT_SCALE=abc run_safe --wait init; r1=$RC; o1="$OUT"
    SAFE="$SAFE_U85_SAVED"
    n1="$(printf '%s\n' "$o1" | grep -c "host_capacity: NOTICE hc_timeout_scale_pct: HELIX_TIMEOUT_SCALE='abc' is not a decimal")"
    cl="$(grep -m1 '^case "${CG_SAFE_TEST_SVEXIT_BASE_S:-}" in' "$HERM_DIR/tool/codegraph_safe.sh")"; ncl="$(printf '%s' "$cl" | grep -c 'CG_SAFE_TEST_SVEXIT_BASE_S')"
    got=""; for v in 1 29 30 31 900 0 abc; do got="$got $( svb=30; CG_SAFE_TEST_SVEXIT_BASE_S="$v"; eval "$cl"; printf '%s' "$svb")"; done   # host-limit: test-fixture reference base of the evaluated override line
    [ "$nr" = 1 ] && [ "$ncl" = 1 ] && [ "$r1" -eq 0 ] && [ "$n1" -ge 1 ] && [ "$got" = " 1 29 30 30 30 30 30" ]; u85rc=$?   # status captured BEFORE OUT is reassigned (an assignment resets $?)
    OUT="$o1"
    t_check U85 "library NOTICE surfaced on --wait (an invalid HELIX_TIMEOUT_SCALE) and the test base override is shorter-only (1/29/30/31/900/0/abc -> 1 29 30 30 30 30 30)" "$u85rc" "rename=$nr rc=$r1 notice=$n1 case-lines=$ncl got=[$got] o=$(printf '%s' "$o1" | grep -E 'NOTICE' | head -2 | tr '\n' ' ' | cut -c1-300)"
fi

# U86 (review r8 F1): the MEASURED core count reaches every derived limit of the preflight (call-site pins; before this case a
# constant `cores=1` or a literal 1 at the thread-reserve / pids-binding call survived because every other case pins the
# preflight to one CPU). A stub `nproc` reports 48 cores and a faked `ulimit -u` of 20000 (5% = 1000): the thread reserve is
# max(1024, 64 x 48 = 3072, 1000) = 3072 and the cgroup pids level (scope 6000, 4600 charged: free 1400) binds with the SAME
# reserve 3072 and FAILs; with one core the reserve would be 1024 and the case would PASS.
if t_want U86; then setup u86; rich_setup
    mkdir -p "$W/nbin"; printf '#!/bin/sh\necho 48\n' > "$W/nbin/nproc"; chmod +x "$W/nbin/nproc"   # host-limit: test-fixture stub nproc reporting 48 cores
    printf 'ulimit() { if [ "${1-}" = -u ]; then echo 20000; else builtin ulimit "$@"; fi; }\n' > "$W/ulim.sh"   # host-limit: test-fixture faked RLIMIT_NPROC of 20000
    cg_fixture max 0; printf '12000\n' > "$W/cg/app.slice/s.scope/pids.max"; printf '10600\n' > "$W/cg/app.slice/s.scope/pids.current"
    printf 'max\n' > "$W/cg/app.slice/pids.max"; printf '0\n' > "$W/cg/app.slice/pids.current"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" BASH_ENV="$W/ulim.sh" PATH="$W/nbin:$RICH_DIR/bin:$PATH"
    nprocstub="$("$W/nbin/nproc")"
    [ "$nprocstub" = 48 ] && [ "$(pf_val min_thread_headroom)" = 3072 ] && [ "$(pf_val min_pids_headroom)" = 3072 ] && [ "$(pf_val cgroup_pids_free)" = 1400 ] \
        && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 1400 < 3072 (pids.max 12000) — §12.12" && [ "$RC" -eq 6 ] && no_shell_noise
    t_check U86 "measured core count (stub nproc 48) reaches the thread reserve (3072) and the pids-binding reserve (3072): 1400 free FAILs, exit 6" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'headroom|pids|FAIL' | tr '\n' ' ' | cut -c1-400)"
fi

# U87 (review dynlim_r1 F7): the preflight thread census is the library's hc_measure_threads_used (one implementation of the
# measurement): a `ps` that fails, or that prints nothing, is its own FAIL threads line (exit 6) and `threads_used=unreadable`,
# never zero threads used (which handed the §12.12 headroom check the whole RLIMIT_NPROC). A `ps` that works (3 threads) is
# the control: it PASSes the same preflight with `threads_used=3`.
if t_want U87; then setup u87; rich_setup
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    mkdir -p "$W/psf" "$W/pse" "$W/psok"
    printf '#!/bin/sh\nexit 1\n' > "$W/psf/ps"; printf '#!/bin/sh\nexit 0\n' > "$W/pse/ps"
    printf '#!/bin/sh\nprintf "  1\\n  2\\n  3\\n"\n' > "$W/psok/ps"; chmod +x "$W/psf/ps" "$W/pse/ps" "$W/psok/ps"
    u87() { rich_pf_host $((64 * GK)) $((60 * GK)) PATH="$1:$RICH_DIR/bin:$PATH"; }
    u87 "$W/psf"; r1=1; has_txt "PREFLIGHT FAIL threads: thread census unreadable (ps failed or printed nothing)" && [ "$(pf_val threads_used)" = unreadable ] && [ "$RC" -eq 6 ] && ! has_txt 'PREFLIGHT PASS' && no_shell_noise && r1=0; o1="$OUT"
    u87 "$W/pse"; r2=1; has_txt "PREFLIGHT FAIL threads: thread census unreadable (ps failed or printed nothing)" && [ "$(pf_val threads_used)" = unreadable ] && [ "$RC" -eq 6 ] && no_shell_noise && r2=0; o2="$OUT"
    u87 "$W/psok"; r3=1; [ "$(pf_val threads_used)" = 3 ] && ! has_txt 'thread census unreadable' && no_shell_noise && r3=0
    # r4 (class: the census answer is validated, not only the exit status): ps works but the line count comes back non-numeric
    # (a grep stand-in answers `-c ''` with text, exit 0): the census is unreadable, never a number that is not one.
    mkdir -p "$W/psnn"; cp "$W/psok/ps" "$W/psnn/ps"
    printf '#!/bin/sh\nif [ "$1" = "-c" ] && [ -z "$2" ]; then echo abc; exit 0; fi\nexec %s "$@"\n' "$(command -v grep)" > "$W/psnn/grep"; chmod +x "$W/psnn/ps" "$W/psnn/grep"
    u87 "$W/psnn"; r4=1; has_txt "PREFLIGHT FAIL threads: thread census unreadable (ps failed or printed nothing)" && [ "$(pf_val threads_used)" = unreadable ] && [ "$RC" -eq 6 ] && no_shell_noise && r4=0; o4="$OUT"
    OUT="$o1$o2$o4$OUT"
    t_check U87 "a failing ps and an empty ps are FAIL threads (census unreadable, exit 6, threads_used=unreadable); a non-numeric census answer is the same; a working ps (3 threads) is read as threads_used=3" $((r1 + r2 + r3 + r4)) "r1=$r1 r2=$r2 r3=$r3 r4=$r4 out=$(printf '%s' "$OUT" | grep -E 'thread|FAIL|PASS' | tr '\n' ' ' | cut -c1-400)"
fi

# U88 (review dynlim_r3 F1; reviewer mutants RC1, RC2, RC3, RC12): every test/operator knob of the preflight is pinned in BOTH
# directions. The scarcer-only knobs (CG_SAFE_TEST_MEMAVAIL_KB = min, CG_SAFE_TEST_MEMTOTAL_KB = min, CG_SAFE_TEST_THREADS_USED
# = max) must never make the host look ROOMIER than measured (an env var that bypasses the memory floor, the section 12.6 heap
# ceiling or the section 12.12 thread check); the raise-only reserve knob CG_SAFE_MIN_THREAD_HEADROOM must never LOWER the derived
# reserve. Each leg also drives the allowed direction, so a mutant that ignores the knob dies too.
if t_want U88; then setup u88; rich_setup
    mkdir -p "$W/ps3"; printf '#!/bin/sh\nprintf "  1\\n  2\\n  3\\n"\n' > "$W/ps3/ps"; chmod +x "$W/ps3/ps"   # host-limit: test-fixture ps stand-in printing a census of 3 threads
    # a) MEMAVAIL knob ABOVE the measurement (50 GiB on 10 GiB measured): the measurement is kept, the floor still refuses
    rich_pf_host $((64 * GK)) $((10 * GK)) CG_SAFE_TEST_MEMAVAIL_KB=$((50 * GK))   # host-limit: test-fixture simulated host sizes for a direction test
    r1=1; [ "$(pf_val mem_avail_kb)" = $((10 * GK)) ] && has_txt 'PREFLIGHT FAIL memory' && ! has_txt 'PREFLIGHT PASS' && [ "$RC" -eq 6 ] && r1=0; o1="$OUT"
    #    ... and BELOW the measurement it is taken (5 GiB on 10 GiB measured)
    rich_pf_host $((64 * GK)) $((10 * GK)) CG_SAFE_TEST_MEMAVAIL_KB=$((5 * GK))   # host-limit: test-fixture simulated host sizes for a direction test
    r1b=1; [ "$(pf_val mem_avail_kb)" = $((5 * GK)) ] && r1b=0; o1b="$OUT"
    # b) MEMTOTAL knob ABOVE the measurement (1 TiB on 64 GiB): the heap ceiling stays 60% of the MEASURED total (39321 MiB)
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_SAFE_TEST_MEMTOTAL_KB=$((1024 * GK))   # host-limit: test-fixture simulated host sizes for a direction test
    r2=1; [ "$(pf_val heap_cap_mb)" = 39321 ] && [ "$(pf_val mem_total_kb)" = $((64 * GK)) ] && r2=0; o2="$OUT"   # host-limit: test-fixture expected 60% of 64 GiB in MiB
    # c) THREADS_USED knob BELOW the census (0 on a census of 3): the census is kept; ABOVE it (100) the knob raises it
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_SAFE_TEST_THREADS_USED=0 PATH="$W/ps3:$RICH_DIR/bin:$PATH"
    r3=1; [ "$(pf_val threads_used)" = 3 ] && r3=0; o3="$OUT"
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_SAFE_TEST_THREADS_USED=100 PATH="$W/ps3:$RICH_DIR/bin:$PATH"   # host-limit: test-fixture knob value above the census
    r3b=1; [ "$(pf_val threads_used)" = 100 ] && r3b=0; o3b="$OUT"
    # d) the raise-only reserve knob BETWEEN 1 and the derived reserve (ulimit -u 4096 -> 1024): the derived reserve is kept
    u88t() { OUT="$(env PATH="$W/ps3:$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM="$1" \
        taskset -c 0 bash -c 'ulimit -Su 4096; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"; RC=$?; }  # host-limit: test-fixture pins the preflight to CPU 0 and RLIMIT_NPROC to 4096 so the derived reserve is deterministic
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    u88t 1; r4=1; [ "$(pf_val min_thread_headroom)" = 1024 ] && r4=0; o4="$OUT"   # host-limit: test-fixture derived reserve for a 4096 RLIMIT_NPROC on one core
    u88t 1025; r4b=1; [ "$(pf_val min_thread_headroom)" = 1025 ] && r4b=0   # host-limit: test-fixture raise just above the derived reserve
    OUT="$o1$o1b$o2$o3$o3b$o4$OUT"
    t_check U88 "knob directions: MEMAVAIL above measured is ignored (FAIL stays) and below is taken; MEMTOTAL above measured leaves the heap cap at 60% of measured; THREADS_USED below the census is ignored and above raises; MIN_THREAD_HEADROOM below the derived reserve keeps it and above raises it" $((r1 + r1b + r2 + r3 + r3b + r4 + r4b)) "r1=$r1 r1b=$r1b r2=$r2 r3=$r3 r3b=$r3b r4=$r4 r4b=$r4b out=$(printf '%s' "$OUT" | grep -E 'mem|heap|thread|FAIL' | tr '\n' ' ' | cut -c1-400)"
fi

# U89 (review dynlim_r3 F1b; reviewer mutants RC4-RC7, RC15): each floor comparison of the preflight is pinned at value == floor - 1
# (refused) AND at value == floor (accepted), for the thread headroom, the cgroup pids headroom, MemAvailable and the disk floor;
# and an unreadable TOTAL memory (meminfo without MemTotal while MemAvailable reads) is its own FAIL with exit 6, never the
# old "2 x available" guess.
if t_want U89; then setup u89; rich_setup
    mkdir -p "$W/ps3"; printf '#!/bin/sh\nprintf "  1\\n  2\\n  3\\n"\n' > "$W/ps3/ps"; chmod +x "$W/ps3/ps"   # host-limit: test-fixture ps stand-in printing a census of 3 threads
    # thread headroom: ulimit -u 4096, one core => reserve 1024; used 3073 => head 1023 (FAIL), used 3072 => head 1024 (PASS)
    u89t() { OUT="$(env PATH="$W/ps3:$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_SAFE_MIN_THREAD_HEADROOM=0 CG_SAFE_TEST_THREADS_USED="$1" \
        taskset -c 0 bash -c 'ulimit -Su 4096; exec bash "$0" --project "$1" preflight' "$RICH_DIR/tool/codegraph_safe.sh" "$P" 2>&1)"; RC=$?; }  # host-limit: test-fixture pins the preflight to CPU 0 and RLIMIT_NPROC to 4096
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((64 * GK)) $((60 * GK)) > "$W/meminfo"
    u89t 3073; r1=1; has_line "PREFLIGHT FAIL threads: headroom 1023 < 1024 (ulimit -u 4096, used 3073) — §12.12" && [ "$RC" -eq 6 ] && r1=0; o1="$OUT"   # host-limit: test-fixture one thread below the derived reserve
    u89t 3072; r2=1; ! has_txt 'PREFLIGHT FAIL threads' && r2=0; o2="$OUT"   # host-limit: test-fixture exactly the derived reserve
    # cgroup pids headroom: slice free = reserve - 1 (1023) FAILs; free == reserve (1024) PASSES (u78_cg: scope pids.max 6000)
    u78_cg 4977 max 0   # host-limit: test-fixture free 1023, one below the reserve 1024
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_PROCCG="$W/proccg" CG_FAKE_CGROOT="$W/cg" taskset -c 0  # host-limit: test-fixture pins the preflight to CPU 0 so the measured core count is 1
    r3=1; [ "$(pf_val cgroup_pids_free)" = 1023 ] && has_line "PREFLIGHT FAIL threads: cgroup pids headroom 1023 < 1024 (pids.max 6000) — §12.12" && [ "$RC" -eq 6 ] && r3=0; o3="$OUT"
    # MemAvailable floor (32 GiB on a 64 GiB host): floor - 1 kB FAILs, == floor PASSES the memory check
    rich_pf_host $((64 * GK)) $((32 * GK - 1))   # host-limit: test-fixture one kB below the derived 32 GiB floor
    r4=1; has_line "PREFLIGHT FAIL memory: MemAvailable $((32 * GK - 1)) kB < 32 GiB" && [ "$RC" -eq 6 ] && r4=0; o4="$OUT"   # host-limit: test-fixture one kB below the derived 32 GiB floor in the expected FAIL text
    rich_pf_host $((64 * GK)) $((32 * GK))   # host-limit: test-fixture exactly the derived 32 GiB floor
    r5=1; ! has_txt 'PREFLIGHT FAIL memory' && r5=0; o5="$OUT"
    # disk floor (40 GiB volume, 20 GiB tripwire, 2 GiB allowance = 22 GiB): floor - 1 byte FAILs, == floor PASSES the disk check
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((22 * 1073741824 - 1))   # host-limit: test-fixture one byte below the 22 GiB floor
    r6=1; has_txt "PREFLIGHT FAIL disk: free $((22 * 1073741824 - 1)) < required $((22 * 1073741824))" && [ "$RC" -eq 6 ] && r6=0; o6="$OUT"   # host-limit: test-fixture 22 GiB floor on a 40 GiB volume
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((22 * 1073741824))   # host-limit: test-fixture exactly the 22 GiB floor
    r7=1; ! has_txt 'PREFLIGHT FAIL disk' && r7=0; o7="$OUT"
    # total memory unreadable (no MemTotal line) while MemAvailable reads: FAIL with its own line, exit 6, never a guess
    printf 'MemAvailable: %s kB\n' $((60 * GK)) > "$W/mi_nototal"   # host-limit: test-fixture meminfo without MemTotal
    rich_pf_host $((64 * GK)) $((60 * GK)) CG_FAKE_MEMINFO="$W/mi_nototal"
    r8=1; [ "$(pf_val mem_total_kb)" = unreadable ] && has_txt 'PREFLIGHT FAIL memory: total memory unreadable' && ! has_txt 'PREFLIGHT PASS' && [ "$RC" -eq 6 ] && r8=0
    OUT="$o1$o2$o3$o4$o5$o6$o7$OUT"
    t_check U89 "floor boundaries: thread headroom, cgroup pids headroom, MemAvailable and disk each FAIL at floor-1 and are accepted at the floor; a meminfo without MemTotal is FAIL 'total memory unreadable' (exit 6)" $((r1 + r2 + r3 + r4 + r5 + r6 + r7 + r8)) "r1=$r1 r2=$r2 r3=$r3 r4=$r4 r5=$r5 r6=$r6 r7=$r7 r8=$r8 out=$(printf '%s' "$OUT" | grep -E 'FAIL|PASS' | tr '\n' ' ' | cut -c1-400)"
fi

t_finish

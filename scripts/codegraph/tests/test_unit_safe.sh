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
# U47-U63     operator overrides of the COMPUTED MemAvailable floor (limits file key min_mem_avail_gib may raise it, or lower it
#             only with operator_decision; env CG_SAFE_MIN_MEM_AVAIL_KB may only RAISE it; lower bound = need_heap + native; strict decimal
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
sed -i -e 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' -e 's#/proc/pressure/memory#${CG_FAKE_PSI:-/proc/pressure/memory}#g' "$HERM_DIR/tool/codegraph_safe.sh"
# The stub answers ONLY the invocation the real code makes (`df -B1 --output=avail <existing path>`) and
# refuses anything else (review I3-1: an argument-blind stub let a broken real df call pass unseen).
printf '#!/bin/sh\nif [ "$#" -ne 3 ] || [ "$1" != -B1 ] || [ ! -e "$3" ]; then echo "stub df: unexpected args: $*" >&2; exit 2; fi\ncase "$2" in --output=size) printf "Size\\n%%s\\n" "${CG_FAKE_DF_SIZE:-99999999999999}"; exit 0 ;; --output=avail) ;; *) echo "stub df: unexpected args: $*" >&2; exit 2 ;; esac\nprintf "Avail\\n%%s\\n" "${CG_FAKE_DF_AVAIL:-999999999999}"\n' > "$HERM_DIR/bin/df"; chmod +x "$HERM_DIR/bin/df"
printf 'MemTotal: 67108864 kB\nMemAvailable: 50331648 kB\n' > "$HERM_DIR/meminfo"
# memory pressure (PSI) is faked too: zero pressure, so a busy host never decides a routing case
printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=0\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' > "$HERM_DIR/psi"
# control (§11.4.273): every /proc/meminfo read of the real tool is redirected in the copy, and the
# stub df answers; a copy that still read the host would make the hermetic claim false.
if [ "$(grep -c 'CG_FAKE_MEMINFO' "$HERM_DIR/tool/codegraph_safe.sh")" != "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" ] \
   || [ "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" -lt 1 ] \
   || [ "$(grep -c 'CG_FAKE_PSI' "$HERM_DIR/tool/codegraph_safe.sh")" != "$(grep -c '/proc/pressure/memory' "$CG_DIR/codegraph_safe.sh")" ] \
   || [ "$(grep -c '/proc/pressure/memory' "$CG_DIR/codegraph_safe.sh")" -lt 1 ] \
   || [ "$(CG_FAKE_DF_AVAIL=123 "$HERM_DIR/bin/df" -B1 --output=avail . | tail -n 1)" != 123 ] \
   || "$HERM_DIR/bin/df" -B1 --output=pcent . >/dev/null 2>&1; then
    t_bad HERMETIC "hermetic copy redirects every /proc/meminfo read and the stub df answers" \
        "copy=$(grep -c 'CG_FAKE_MEMINFO' "$HERM_DIR/tool/codegraph_safe.sh") real=$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")"
fi
SAFE_REAL="$SAFE"; PATH_REAL="$PATH"
SAFE="$HERM_DIR/tool/codegraph_safe.sh"
export PATH="$HERM_DIR/bin:$PATH" CG_FAKE_MEMINFO="$HERM_DIR/meminfo" CG_FAKE_PSI="$HERM_DIR/psi"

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
    # 200 GiB free: above the 60 GiB preflight floor, below the 400 GiB tripwire (see hermetic host view)
    CG_FAKE_DF_AVAIL=$((200 * 1073741824)) run_safe --wait --tripwire-min-gib 400 init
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
    # wait for the detached run to FINISH (its .result record), not for the lock to vanish: on a loaded host the stub
    # may not have created the lock yet, so a lock-absent check returned at once and 'verify' met a live init
    # (measured: 5 of 5 runs on the unchanged baseline at load ~70). Bounded at 180 s.
    i=0; until ls "$P"/.codegraph/index_runs/run_*.result >/dev/null 2>&1 || [ "$i" -ge 1800 ]; do sleep 0.1; i=$((i + 1)); done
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
    t_check U34 "--bulk forces the supervised patched path for sync on a healthy DB (0 pending); rejected (2) on read ops" $? "r1=$r1 r2=$r2 r3=$r3 supervised=$((1-sup)) calls=$(tr '\n' ';' < "$STUB_CALL_LOG") out=$(printf '%s' "$OUT" | tail -n 2 | tr '\n' ' ' | cut -c1-300) idx=$(tail -n 4 "$P"/.codegraph/index_runs/index_*.log 2>/dev/null | tr '\n' ' ' | cut -c1-400)"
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
    t_check U44 "heap_mb = half of MemAvailable (32 GiB avail -> 16384 MiB, above floor/below cap, exact formula)" $? "heap_mb=$hm out=$(printf '%s' "$OUT" | tr '\n' ' ')"
fi

if t_want U45; then setup u45
    OUT="$(CG_SAFE_TEST_MEMAVAIL_KB=$((10 * 1048576)) bash "$SAFE" --project "$P" preflight 2>&1)"
    hm="$(printf '%s\n' "$OUT" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
    # 10 GiB avail also fails the separate computed preflight memory floor —
    # heap_mb is still computed+printed unconditionally, floored at need_heap (8192 on a host of 32 GiB or more).
    [ "$hm" = "8192" ]
    t_check U45 "heap_mb floors at 8192 MiB when half-of-available would go lower (never below stock-plus-headroom)" $? "heap_mb=$hm out=$(printf '%s' "$OUT" | tr '\n' ' ')"
fi

if t_want U46; then setup u46
    # heap_mb ceiling is 60% of MemTotal (§12.6), computed fresh — NEVER a
    # fixed number (operator mandate 2026-09-25: "do not set caps for
    # codegraph and lumen"). CG_SAFE_TEST_MEMAVAIL_KB can only LOWER the real
    # measurement (U15), so this cannot inflate "available" to force the
    # clamp against a real-sized total; instead it shrinks BOTH overrides so
    # the floor (8192) fires first (5 GiB avail -> half=2560 < 8192 ->
    # floored to 8192), then a smaller-still 60%-of-total cap (10 GiB total
    # -> 6144 MiB) clamps that floored value back DOWN — proving the cap is
    # a real, independently-computed ceiling, not merely inert alongside the
    # floor, and that it is NOT the old hardcoded 65536.
    # 2026-12-09 (host-adaptive heap floor): the heap floor is now DERIVED (25% of MemTotal, 2560 MiB on a 10 GiB
    # host), so it can never exceed the 60% cap any more; the cap is still proven real by an availability (20 GiB,
    # half = 10240 MiB) above what the 10 GiB total allows: the final heap is clamped DOWN to 6144.
    # 2026-12-09 (computed memory model, review r1 round 2): the ceiling is cap - native (the default native of the
    # workload, 25% of need_heap = 640 MiB, must fit beside the heap): 6144 - 640 = 5504 MiB.
    OUT="$(CG_SAFE_TEST_MEMAVAIL_KB=$((20 * 1048576)) CG_SAFE_TEST_MEMTOTAL_KB=$((10 * 1048576)) bash "$SAFE" --project "$P" preflight 2>&1)"
    hm="$(printf '%s\n' "$OUT" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
    hc="$(printf '%s\n' "$OUT" | sed -n 's/^heap_cap_mb=\([0-9]*\)$/\1/p')"
    hf="$(printf '%s\n' "$OUT" | sed -n 's/^heap_floor_mb=\([0-9]*\)$/\1/p')"
    [ "$hc" = "6144" ] && [ "$hm" = "5504" ] && [ "$hf" = "2560" ]
    t_check U46 "heap_mb clamps to §12.6's real 60%-of-MemTotal cap minus native (6144 - 640 = 5504 MiB on a 10 GiB host); heap floor derived 2560 MiB, never a hardcoded number" $? "heap_mb=$hm heap_cap_mb=$hc heap_floor_mb=$hf out=$(printf '%s' "$OUT" | tr '\n' ' ')"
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
    sed -i -e 's#/proc/meminfo#${CG_FAKE_MEMINFO:-/proc/meminfo}#g' -e 's#/proc/pressure/memory#${CG_FAKE_PSI:-/proc/pressure/memory}#g' "$RICH_DIR/tool/codegraph_safe.sh"
    printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=0\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' > "$RICH_DIR/psi_zero"
    # CG_FAKE_DF_LOG (U65, review I3-4): when set, the stub appends the path it was asked about, so a case can
    # assert the preflight measured the TARGET and not some other existing path (reviewer mutant N3b: df on $HOME)
    printf '#!/bin/sh\nif [ "$#" -ne 3 ] || [ "$1" != -B1 ] || [ ! -e "$3" ]; then echo "stub df: unexpected args: $*" >&2; exit 2; fi\ncase "$2" in --output=size) printf "Size\\n%%s\\n" "${CG_FAKE_DF_SIZE:-99999999999999}"; exit 0 ;; --output=avail) ;; *) echo "stub df: unexpected args: $*" >&2; exit 2 ;; esac\n[ -z "${CG_FAKE_DF_LOG:-}" ] || printf "%%s\\n" "$3" >> "$CG_FAKE_DF_LOG"\nprintf "Avail\\n%%s\\n" "${CG_FAKE_DF_AVAIL_V:-999999999999}"\n' > "$RICH_DIR/bin/df"; chmod +x "$RICH_DIR/bin/df"
    [ "$(grep -c 'CG_FAKE_MEMINFO' "$RICH_DIR/tool/codegraph_safe.sh")" = "$(grep -c '/proc/meminfo' "$CG_DIR/codegraph_safe.sh")" ] \
        && [ "$(grep -c 'CG_FAKE_PSI' "$RICH_DIR/tool/codegraph_safe.sh")" = "$(grep -c '/proc/pressure/memory' "$CG_DIR/codegraph_safe.sh")" ]
}
rich_pf() {
    local kb="$1"; shift
    printf 'MemTotal: 67108864 kB\nMemAvailable: %s kB\n' "$kb" > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_FAKE_PSI="$RICH_DIR/psi_zero" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" \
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
    rich_pf 17616075   # 64 GiB host, unmeasured: computed floor = 2 x (native 2 GiB + reserve 6710886 kB) = 17616076 kB
    n="$(printf '%s\n' "$OUT" | grep -cE '^(min_mem_avail_source=|.*\(floor:)')"
    has_line "mem_avail_kb=17616075" && has_line "min_mem_avail_kb=17616076" && has_line "PREFLIGHT FAIL memory: MemAvailable 17616075 kB < 17616076 kB (computed: 2 x (native 2097152 + reserve 6710886 kB))" && [ "$n" -eq 0 ] && [ "$RC" -eq 6 ]
    t_check U47 "no knob, 64 GiB host: computed floor 17616076 kB, exact FAIL line naming every term (one unit: kB), NO source line, NO floor suffix, exit 6" $? "rc=$RC n=$n out=$(printf '%s' "$OUT" | grep -E 'mem|floor' | tr '\n' ' ')"
fi
if t_want U48; then setup u48; rich_setup
    rich_pf 17616076
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && ! has_txt 'PREFLIGHT FAIL memory' && heap_ok 17616076
    r1=$?
    # control: the redirected copy reads the REAL /proc/meminfo when CG_FAKE_MEMINFO is unset
    real="$(sed -n 's/^MemAvailable:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)"
    o2="$(env -u CG_FAKE_MEMINFO PATH="$RICH_DIR/bin:$PATH" bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1 | sed -n 's/^mem_avail_kb=//p')"
    d=$((real - o2)); [ "$d" -lt 0 ] && d=$((-d)); [ "$d" -lt $((GK / 2)) ]; r2=$?
    t_check U48 "golden-TRUE: MemAvailable == computed floor (17616076 kB) PASSes with heap <= half of available; redirected copy still reads the real meminfo (control)" $((r1 + r2)) "r1=$r1 r2=$r2 real=$real copy=$o2"
fi
if t_want U49; then setup u49; rich_setup
    f="$(lim l.yaml $'# consumer data\nmin_mem_avail_gib: 20\nother: 1\n')"
    rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"; sf="$(s200 "$f")"
    has_line "min_mem_avail_kb=$((20 * GK))" && has_line "min_mem_avail_source=$sf min_mem_avail_gib" && has_line "PREFLIGHT FAIL memory: MemAvailable $((19 * GK)) kB < 20 GiB (floor: $sf min_mem_avail_gib)" && [ "$RC" -eq 6 ]
    r1=$?
    rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && [ "$(pf_val heap_mb)" = 10240 ] && heap_ok $((20 * GK))
    r2=$?
    t_check U49 "limits file min_mem_avail_gib: 20 lowers the floor: 19 GiB refused with exact line, 20 GiB PASS (equality) with heap 10240 <= half" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
fi
if t_want U50; then setup u50; rich_setup
    f="$(lim l.yaml $'min_mem_avail_gib: 20\n')"
    rich_pf $((23 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((24 * GK))
    has_line "min_mem_avail_kb=$((24 * GK))" && has_line 'min_mem_avail_source=env CG_SAFE_MIN_MEM_AVAIL_KB' && has_txt '< 24 GiB (floor: env CG_SAFE_MIN_MEM_AVAIL_KB)' && [ "$RC" -eq 6 ]
    r1=$?
    rich_pf $((24 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((24 * GK))
    [ "$RC" -eq 0 ]; r2=$?
    rich_pf $((39 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=$((40 * GK))     # no file: env raises the computed floor
    has_txt '< 40 GiB (floor: env CG_SAFE_MIN_MEM_AVAIL_KB)' && [ "$RC" -eq 6 ]; r3=$?
    rich_pf 17616076 CG_SAFE_MIN_MEM_AVAIL_KB=17616076     # env == computed floor: accepted, source stays `computed` (not relabelled env)
    [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && has_line 'min_mem_avail_source=computed' && ! has_txt 'min_mem_avail_source=env'; r4=$?
    rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$((20 * GK))   # env == file value: source stays the FILE
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_source=$(s200 "$f") min_mem_avail_gib" && ! has_txt 'min_mem_avail_source=env'; r5=$?
    t_check U50 "env RAISES the floor (24 GiB over a 20 GiB file; 40 GiB over the default); env == base accepted and the source line is NOT relabelled env" $((r1 + r2 + r3 + r4 + r5)) "r=$r1$r2$r3$r4$r5 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)"
fi
if t_want U51; then setup u51; rich_setup
    f="$(lim l.yaml $'min_mem_avail_gib: 20\n')"; bad=0; why=""
    for kb in $((16 * GK)) $((19 * GK)) 20971519 1 0; do
        rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f" CG_SAFE_MIN_MEM_AVAIL_KB=$kb
        { [ "$RC" -ne 0 ] && refused && has_txt 'may only RAISE'; } || { bad=1; why="$why [file20 env=$kb rc=$RC]"; }
    done
    for kb in $((16 * GK)) 17616075 08388608; do                    # no file: lowering below the computed floor (17616076 kB)
        rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=$kb
        { refused && has_txt 'may only RAISE'; } || { bad=1; why="$why [nofile env=$kb rc=$RC]"; }
    done
    t_check U51 "env may NEVER lower the floor (below a file value or below the computed floor): refused loudly, nothing runs" $bad "$why"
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
    # 010 with a recorded decision: decimal 10 GiB == the 10 GiB lower bound (need_heap 8 + native 2) -> accepted;
    # octal 010 = 8 GiB would be below the lower bound and refused, so acceptance proves base 10.
    f="$(lim a.yaml $'min_mem_avail_gib: 010\noperator_decision: OD-test\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=10485760" && no_shell_noise; r1=$?
    f="$(lim b.yaml $'min_mem_avail_gib: 09\noperator_decision: OD-test\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
    refused && has_txt 'floor 9437184 kB' && no_shell_noise; r2=$?                                # 09 refused cleanly (below bound), no octal error
    f="$(lim c.yaml $'min_mem_avail_gib: 0020\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; r3=$?
    f="$(lim d.yaml $'min_mem_avail_gib: 020\n')"; rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"
    has_line "min_mem_avail_kb=$((20 * GK))" && [ "$RC" -eq 6 ]; r4=$?
    rich_pf $((32 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=033554432                                       # env leading zero: decimal 33554432 (32 GiB) raises the computed floor -> accepted
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((32 * GK))" && no_shell_noise; r5=$?
    rich_pf $((64 * GK)) CG_SAFE_MIN_MEM_AVAIL_KB=08388608                                        # decimal 8388608 < computed floor: refused as lowering, no octal arithmetic error
    refused && has_txt 'CG_SAFE_MIN_MEM_AVAIL_KB=8388608 kB would LOWER' && no_shell_noise; r6=$?
    t_check U53 "leading zeros are DECIMAL (010=10, 020=20, 0020=20, 09 refused cleanly, env 033554432==32 GiB, env 08388608 refused) - no octal, no arithmetic error, no writer fall-through" $((r1+r2+r3+r4+r5+r6)) "r=$r1$r2$r3$r4$r5$r6 out=$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)"
fi
if t_want U54; then setup u54; rich_setup
    bad=0; why=""
    for g in 20 32; do         # heap invariant: whenever a raised floor lets a run PASS, heap_mb <= MemAvailable/2 and >= the heap floor
        f="$(lim h$g.yaml "min_mem_avail_gib: $g"$'\n')"; rich_pf $((g * GK)) CG_SAFE_LIMITS_FILE="$f"
        { [ "$RC" -eq 0 ] && heap_ok $((g * GK)); } || { bad=1; why="$why [floor=$g rc=$RC heap=$(pf_val heap_mb)]"; }
    done
    f="$(lim w16.yaml $'min_mem_avail_gib: 16\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"   # below the computed floor, no decision
    { refused && has_txt 'would LOWER the computed floor'; } || { bad=1; why="$why [floor=16 no-decision rc=$RC]"; }
    for g in 9 4 1 0; do       # below need_heap + native (8 + 2 = 10 GiB): refused even WITH a recorded operator decision
        f="$(lim b$g.yaml "min_mem_avail_gib: $g"$'\noperator_decision: OD-test\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
        { refused && has_txt 'lower bound'; } || { bad=1; why="$why [floor=$g rc=$RC]"; }
    done
    f="$(lim r.yaml $'min_mem_avail_gib: 4\noperator_decision: OD-test\n')"; rich_pf $((5 * GK)) CG_SAFE_LIMITS_FILE="$f"   # the reviewer's S3 case: floor 4, available 5 -> must NOT PASS
    { [ "$RC" -ne 0 ] && ! has_txt 'PREFLIGHT PASS'; } || { bad=1; why="$why [S3 floor4/avail5 passed]"; }
    f="$(lim m.yaml $'min_mem_avail_gib: 9999\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"  # huge but legal floor: plain refusal at the memory check, no overflow
    { has_txt '< 9999 GiB' && [ "$RC" -eq 6 ] && no_shell_noise; } || { bad=1; why="$why [floor9999 rc=$RC]"; }
    t_check U54 "64 GiB host: raised floors 20/32 PASS with heap_mb <= MemAvailable/2; 16 without a decision refused; lower bound = need_heap + native (10 GiB): 9/4/1/0 refused even with a decision; floor 4 + 5 GiB never PASSes; 9999 GiB handled" $bad "$why"
fi
if t_want U55; then setup u55; rich_setup
    f="$(lim d1.yaml $'min_mem_avail_gib: 8\nmin_mem_avail_gib: 64\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"
    refused && has_txt 'duplicate'; r1=$?
    f="$(lim d2.yaml $'min_mem_avail_gib: 20\nmin_mem_avail_gib: 20\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"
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
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [65536-accepted rc=$RC]"; }
    chk boundary-65537 "$W/b65537.yaml" '64 KiB'
    t_check U56 "limits-file classes REFUSED loudly: directory, /dev/null, missing, FIFO (no hang), empty, >64 KiB (exact boundary 65536 ok / 65537 refused), indented (space + TAB), nested, empty value, set-but-empty env, unreadable; symlink to an empty / oversize file refused via env AND convention path (S-1)" $bad "$why"
fi
if t_want U57; then setup u57; rich_setup
    bad=0; why=""
    printf 'min_mem_avail_gib: 20 # consumer\r\nother: 1\r\n' > "$W/crlf.yaml"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$W/crlf.yaml"
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [crlf+comment rc=$RC]"; }
    printf '# min_mem_avail_gib: 20\nsingle_writer: true\n' > "$W/comm.yaml"; rich_pf 17616075 CG_SAFE_LIMITS_FILE="$W/comm.yaml"
    { has_line "min_mem_avail_kb=17616076" && has_line "PREFLIGHT FAIL memory: MemAvailable 17616075 kB < 17616076 kB (computed: 2 x (native 2097152 + reserve 6710886 kB))" && ! has_txt 'min_mem_avail_source'; } || { bad=1; why="$why [commented-out honoured]"; }
    printf 'single_writer: true\n' > "$W/nokey.yaml"; rich_pf 17616075 CG_SAFE_LIMITS_FILE="$W/nokey.yaml"
    { has_line "min_mem_avail_kb=17616076" && ! has_txt 'min_mem_avail_source' && [ "$RC" -eq 6 ]; } || { bad=1; why="$why [nokey rc=$RC]"; }
    ln -s "$W/crlf.yaml" "$W/link.yaml"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$W/link.yaml"
    { [ "$RC" -eq 0 ]; } || { bad=1; why="$why [symlink-to-regular rc=$RC]"; }
    t_check U57 "accepted forms: CRLF + trailing comment, symlink to a regular file; a commented-out key is NOT honoured; a file without the key leaves the computed floor (no source line)" $bad "$why"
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
    { [ "${#conv}" -gt 231 ] && has_line "min_mem_avail_kb=$((20 * GK))" && has_line "min_mem_avail_source=$(s200 "$conv") min_mem_avail_gib"; } || r1=1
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
        OUT="$(env PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_FAKE_PSI="$RICH_DIR/psi_zero" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" --poll-s 1 --watch-interval 1 --tripwire-interval 1 --wait init 2>&1)"; RC=$?
    }
    lw; ctl=$RC; ctlout="$OUT"                                       # control: no live writer, rich host -> NOT refused by the guard and NOT by preflight
    rm -f "$P/.codegraph/codegraph.lock"; : > "$STUB_CALL_LOG"
    mkdir -p "$P/.codegraph"; spawn_cg_identity; echo "$LIVE" > "$P/.codegraph/codegraph.lock"
    lw; a=$RC; lw CG_SAFE_LIMITS_FILE="$(lim lim20.yaml $'min_mem_avail_gib: 20\n')"; b=$RC
    [ "$ctl" -ne 3 ] && [ "$ctl" -ne 6 ] && [ "$a" -eq 3 ] && [ "$b" -eq 3 ] && no_bulk_calls && [ "$(t_pid_state "$LIVE")" != "-" ]
    t_check U60 "REAL live writer (lock holder with codegraph identity): init refused with exit 3 both with the computed floor and with a limits-file floor; control without a writer is neither 3 nor 6" $? "ctl=$ctl a=$a b=$b ctlout=$(printf '%s' "$ctlout" | tail -2 | tr '\n' ' ')"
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
    f="$(lim p1.yaml $'min_mem_avail_gib: 20\nmin_mem_avail_gib_x: 5\n')"; rich_pf $((19 * GK)) CG_SAFE_LIMITS_FILE="$f"     # a PREFIX key is not a duplicate of the real key
    { has_line "min_mem_avail_kb=$((20 * GK))" && [ "$RC" -eq 6 ] && ! has_txt 'duplicate'; } || { bad=1; why="$why [prefix-key rc=$RC]"; }
    f="$(lim p2.yaml $'min_mem_avail_gib_x: 5\nmin_mem_avail_gib: 20\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [prefix-key-first rc=$RC]"; }
    f="$(lim z.yaml $'min_mem_avail_gib: 00020\n')"; rich_pf $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"                    # zero-padded beyond 4 chars: 5 chars but decimal 20
    { [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))"; } || { bad=1; why="$why [00020 rc=$RC]"; }
    f="$(lim z2.yaml $'min_mem_avail_gib: 0000000\n')"; rich_pf $((64 * GK)) CG_SAFE_LIMITS_FILE="$f"                 # all zeros = 0 < computed floor, no decision: refused cleanly
    { refused && has_txt 'would LOWER the computed floor'; } || { bad=1; why="$why [zeros rc=$RC]"; }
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
# [VAR=VAL ...]` is rich_pf with a chosen MemTotal (rich_pf pins 64 GiB: computed floor 17616076 kB, heap floor 8192 MiB,
# lower bound 10 GiB). Proven miss: a 30 GiB host could never pass the old 32 GiB literal floor.
# U71-U87 (review r1 round 2): the COMPUTED memory model (cap 60%, reserve, ledger-measured need_heap/native, floor,
# heap clamp), its policy DATA, the run ledger, the systemd memory scope, the memory tripwire and the heap probe.
# Paired mutations: test_memlimit_mutations.sh (A1-A7 reviewer, M01-M14 author, NC).
# U88: 1 GiB host, the only class on which the 512 MiB lower clamp of the heap floor acts (memfloor mutant H04).
rich_pf_host() {
    local tk="$1" kb="$2"; shift 2
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' "$tk" "$kb" > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE -u CG_SAFE_MIN_MEM_AVAIL_KB PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_FAKE_PSI="$RICH_DIR/psi_zero" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" \
        bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" preflight 2>&1)"; RC=$?
}
if t_want U66; then setup u66; rich_setup
    rich_pf_host $((30 * GK)) $((16 * GK))
    [ "$(pf_val min_mem_avail_kb)" = 12976128 ] && ! has_txt 'PREFLIGHT FAIL memory' && [ "$(pf_val heap_mb)" = 8192 ] && [ "$RC" -eq 0 ]
    t_check U66 "30 GiB host: computed floor 12976128 kB (never the 32 GiB literal) PASSes with 16 GiB available; heap 8192 (half of available)" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U67; then setup u67; rich_setup
    rich_pf_host $((4 * GK)) $((4 * GK))
    # need_heap 1 GiB (heap floor 25%) + native 256 MiB; reserve 2 GiB (the policy minimum) -> floor 2 x (0.25 + 2) GiB = 4718592 kB > MemTotal
    [ "$(pf_val min_mem_avail_kb)" = 4718592 ] && [ "$(pf_val heap_floor_mb)" = 1024 ] && [ "$RC" -eq 6 ] \
        && has_line "PREFLIGHT FAIL memory: MemAvailable $((4 * GK)) kB < 4718592 kB (computed: 2 x (native 262144 + reserve 2097152 kB))"
    t_check U67 "4 GiB host: heap floor 1024 MiB (25% of MemTotal), but the 2 GiB reserve makes the computed floor (4718592 kB) larger than the host: refused even when idle" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U68; then setup u68; rich_setup
    rich_pf_host $((8 * GK)) $((7 * GK)); r1=1
    [ "$(pf_val min_mem_avail_kb)" = $((5 * GK)) ] && [ "$(pf_val heap_mb)" = 3584 ] && [ "$RC" -eq 0 ] && r1=0
    rich_pf_host $((8 * GK)) $((5 * GK - 1)); r2=1
    has_line "PREFLIGHT FAIL memory: MemAvailable $((5 * GK - 1)) kB < $((5 * GK)) kB (computed: 2 x (native 524288 + reserve 2097152 kB))" && [ "$RC" -eq 6 ] && r2=0
    t_check U68 "8 GiB host: computed floor 5 GiB, heap 3584 MiB at 7 GiB available PASS; 1 kB below the floor refused (exact line names the computed terms)" $((r1 + r2)) "r=$r1$r2 rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL' | tr '\n' ' ')"
fi
if t_want U69; then setup u69; rich_setup
    rich_pf_host $((1024 * GK)) $((900 * GK))
    [ "$(pf_val min_mem_avail_kb)" = 218942668 ] && [ "$(pf_val heap_floor_mb)" = 8192 ] && [ "$(pf_val heap_mb)" = 460800 ] && [ "$RC" -eq 0 ]
    t_check U69 "1 TiB host: reserve scales with the host (10% = 107374182 kB), floor 2 x (native + reserve) = 218942668 kB, heap floor clamps at 8192 MiB, heap 460800 MiB (half of 900 GiB)" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U70; then setup u70; rich_setup
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((5 * 1073741824))
    r1=1; [ "$(pf_val min_free_bytes)" = $((2 * 1073741824)) ] && ! has_txt 'PREFLIGHT FAIL disk' && r1=0
    rich_pf_host $((64 * GK)) $((64 * GK)) CG_FAKE_DF_SIZE=$((40 * 1073741824)) CG_FAKE_DF_AVAIL_V=$((1 * 1073741824))
    r2=1; has_txt 'PREFLIGHT FAIL disk' && [ "$RC" -eq 6 ] && r2=0
    t_check U70 "40 GiB volume: derived disk floor 2 GiB (5% of the volume) - 5 GiB free PASSes (old 60 GiB literal refused it), 1 GiB free refused" $((r1 + r2)) "r1=$r1 r2=$r2 out=$(printf '%s' "$OUT" | grep -E 'free|disk' | tr '\n' ' ')"
fi


# ----------------------------------------------------------------------------
# U71-U84 (review r1 of vehicle/cg-writer-limits, F1/F2; operator rule 2026-12-09: ALL host limits are dynamic):
# the MemAvailable floor is COMPUTED per host AND per workload, never a tracked host-specific number:
#   cap      = MemTotal * 60%                                   (§12.6, constitutional, not data)
#   reserve  = max(reserve_min_kb, MemTotal * reserve_pct%)     (mem_policy.conf DATA)
#   need_heap, native = from the run ledger <project>/.codegraph/index_runs/mem_ledger.tsv (max over the last
#            ledger_window usable rows: need_heap = peak main-isolate heap * (100+need_heap_margin_pct)%, native =
#            peak RSS - peak heap), else need_heap = derived heap floor and native = need_heap * native_default_pct%
#   floor    = max(need_heap + native + reserve, 2 x (native + reserve)); heap = clamp(MemAvailable/2, need_heap, cap - native)
#   PASS iff MemAvailable >= floor and need_heap + native <= cap ("host too small for this workload" otherwise)
# A limits file may only RAISE the floor, or lower it with a recorded `operator_decision:` printed on every run.
# The bulk run is launched in a `systemd-run --user --scope -p MemoryMax=... -p MemorySwapMax=0` scope when
# available (honest SKIP-with-reason otherwise) and watched by a memory tripwire (exit 9).
mled() { mkdir -p "$P/.codegraph/index_runs"; printf '%s\n' "$@" > "$P/.codegraph/index_runs/mem_ledger.tsv"; }
mrow() { printf 'v1\t%s\t%s\t%s\tvmhwm\t0' "$1" "$2" "$3"; }   # mrow <id> <peak_heap_kb> <peak_rss_kb>
if t_want U71; then setup u71; rich_setup
    rich_pf_host $((30 * GK)) $((23 * GK))
    [ "$(pf_val mem_cap_kb)" = $((18 * GK)) ] && [ "$(pf_val mem_reserve_kb)" = $((3 * GK)) ] && [ "$(pf_val mem_need_heap_kb)" = 7864320 ] \
        && [ "$(pf_val mem_native_kb)" = 1966080 ] && [ "$(pf_val mem_native_source)" = default ] \
        && [ "$(pf_val min_mem_avail_kb)" = 12976128 ] && [ "$(pf_val heap_mb)" = 11776 ] && [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS'
    t_check U71 "30 GiB host, unmeasured: cap 18 GiB, reserve 3 GiB, need_heap 7.5 GiB, native 1.875 GiB (default), computed floor 12976128 kB, heap 11776 MiB, PASS at 23 GiB" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL|PASS' | tr '\n' ' ')"
fi
if t_want U72; then setup u72; rich_setup
    rich_pf_host $((30 * GK)) 12976128; r1=1; [ "$RC" -eq 0 ] && has_line 'PREFLIGHT PASS' && r1=0
    rich_pf_host $((30 * GK)) 12976127; r2=1
    has_line 'PREFLIGHT FAIL memory: MemAvailable 12976127 kB < 12976128 kB (computed: need_heap 7864320 + native 1966080 + reserve 3145728 kB)' && [ "$RC" -eq 6 ] && r2=0
    t_check U72 "computed-floor boundary: 12976128 kB PASS, 12976127 kB refused with the exact line naming every term (one unit: kB)" $((r1 + r2)) "r=$r1$r2 out=$(printf '%s' "$OUT" | grep -E 'FAIL|PASS' | tr '\n' ' ')"
fi
if t_want U73; then setup u73; rich_setup
    mled "$(mrow old1 $((9 * GK)) $((12 * GK)))" "$(mrow a $((1 * GK)) $((2 * GK)))" "$(mrow b $((4 * GK)) $((6 * GK)))" \
         "$(mrow c $((2 * GK)) $((3 * GK)))" "$(mrow d $((1 * GK)) $((2 * GK)))" "$(mrow e $((1 * GK)) $((2 * GK)))"
    rich_pf_host $((16 * GK)) $((15 * GK))
    [ "$(pf_val mem_native_source)" = measured ] && [ "$(pf_val mem_need_heap_kb)" = $((5 * GK)) ] && [ "$(pf_val mem_native_kb)" = $((2 * GK)) ] \
        && [ "$(pf_val mem_reserve_kb)" = $((2 * GK)) ] && [ "$(pf_val min_mem_avail_kb)" = $((9 * GK)) ] && [ "$(pf_val heap_mb)" = 7680 ] && [ "$RC" -eq 0 ]
    t_check U73 "16 GiB host, measured: need_heap = 1.25 x peak heap (4 GiB -> 5 GiB), native = peak RSS - heap (2 GiB), max over the last 5 rows only (a 9 GiB row 6 rows back is ignored), floor 9 GiB, PASS at 15 GiB" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U74; then setup u74; rich_setup
    mled "$(mrow big $((6 * GK)) $((9 * GK)))"
    rich_pf_host $((16 * GK)) $((16 * GK))
    has_txt 'PREFLIGHT FAIL memory: host too small for this workload' && [ "$RC" -eq 6 ] && ! has_txt 'PREFLIGHT PASS'
    t_check U74 "measured workload larger than the §12.6 cap (need_heap 7.5 + native 3 GiB > cap 9.6 GiB): refused as host too small, even with all memory free" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL' | tr '\n' ' ')"
fi
if t_want U75; then setup u75; rich_setup
    rich_pf_host $((256 * GK)) $((21 * GK)); r1=1; [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory: MemAvailable' && r1=0
    rich_pf_host $((256 * GK)) $((200 * GK)); r2=1; [ "$RC" -eq 0 ] && [ "$(pf_val heap_mb)" = 102400 ] && r2=0
    t_check U75 "256 GiB host: 21 GiB available (92% used) REFUSED by the computed floor (reserve 25.6 GiB); 200 GiB available PASS with heap 100 GiB" $((r1 + r2)) "r=$r1$r2 out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U76; then setup u76; rich_setup
    rich_pf_host $((16 * GK)) $((15 * GK))
    [ "$(pf_val min_mem_avail_kb)" = $((7 * GK)) ] && [ "$(pf_val heap_mb)" = 7680 ] && [ "$RC" -eq 0 ]
    t_check U76 "16 GiB host idle (15 GiB), unmeasured: floor 7 GiB (heap floor 4 + native 1 + reserve 2), heap 7680 MiB, PASS (the old 20 GiB file could never pass here)" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U77; then setup u77; rich_setup
    f="$(lim r.yaml $'min_mem_avail_gib: 20\n')"
    rich_pf_host $((30 * GK)) $((20 * GK)) CG_SAFE_LIMITS_FILE="$f"; r1=1; [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))" && r1=0
    f="$(lim l.yaml $'min_mem_avail_gib: 10\n')"
    rich_pf_host $((30 * GK)) $((23 * GK)) CG_SAFE_LIMITS_FILE="$f"; r2=1; refused && has_txt 'would LOWER the computed floor' && has_txt 'operator_decision' && r2=0
    f="$(lim d.yaml $'min_mem_avail_gib: 10\noperator_decision: OD-test lowered for a small host\n')"
    rich_pf_host $((30 * GK)) $((11 * GK)) CG_SAFE_LIMITS_FILE="$f"; r3=1
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((10 * GK))" && has_line 'min_mem_avail_operator_decision=OD-test lowered for a small host' && r3=0
    f="$(lim b.yaml $'min_mem_avail_gib: 9\noperator_decision: OD-test too low\n')"
    rich_pf_host $((30 * GK)) $((23 * GK)) CG_SAFE_LIMITS_FILE="$f"; r4=1; refused && has_txt 'lower bound' && r4=0
    f="$(lim e.yaml $'min_mem_avail_gib: 10\noperator_decision:   \n')"
    rich_pf_host $((30 * GK)) $((23 * GK)) CG_SAFE_LIMITS_FILE="$f"; r5=1; refused && r5=0
    t_check U77 "limits file: 20 GiB RAISES the computed floor; 10 GiB without operator_decision REFUSED; with one, accepted and the decision printed; 9 GiB below need_heap+native refused (lower bound); empty decision refused" $((r1+r2+r3+r4+r5)) "r=$r1$r2$r3$r4$r5 out=$(printf '%s' "$OUT" | grep -E 'mem|FAIL|decision' | tr '\n' ' ' | cut -c1-300)"
fi
if t_want U78; then setup u78; rich_setup
    cp "$RICH_DIR/tool/mem_policy.conf" "$W/pol.bak" 2>/dev/null; r0=1; [ -f "$W/pol.bak" ] && r0=0
    sed -i 's/^reserve_pct=.*/reserve_pct=20/' "$RICH_DIR/tool/mem_policy.conf" 2>/dev/null
    rich_pf_host $((30 * GK)) $((23 * GK)); r1=1; [ "$(pf_val mem_reserve_kb)" = $((6 * GK)) ] && r1=0
    rm -f "$RICH_DIR/tool/mem_policy.conf"
    rich_pf_host $((30 * GK)) $((23 * GK)); r2=1; [ "$RC" -ne 0 ] && has_txt 'PREFLIGHT FAIL mem-policy' && ! has_txt 'PREFLIGHT PASS' && r2=0
    printf 'reserve_pct=abc\n' > "$RICH_DIR/tool/mem_policy.conf"
    rich_pf_host $((30 * GK)) $((23 * GK)); r3=1; [ "$RC" -ne 0 ] && has_txt 'PREFLIGHT FAIL mem-policy' && r3=0
    cp "$W/pol.bak" "$RICH_DIR/tool/mem_policy.conf" 2>/dev/null
    t_check U78 "mem_policy.conf is DATA that is really read (reserve_pct 20 -> 6 GiB reserve); missing or malformed policy fails closed" $((r0+r1+r2+r3)) "r=$r0$r1$r2$r3"
fi
if t_want U79; then setup u79; rich_setup
    mled 'garbage' "$(printf 'v1\tx\tnotanumber\t5\tvmhwm\t0')" "$(printf 'v1\tz\t0\t0\tvmhwm\t0')"
    rich_pf_host $((30 * GK)) $((23 * GK))
    [ "$(pf_val mem_native_source)" = default ] && [ "$(pf_val mem_ledger_bad_lines)" = 3 ] && [ "$(pf_val min_mem_avail_kb)" = 12976128 ] && [ "$RC" -eq 0 ]
    t_check U79 "unusable ledger rows (garbage, non-numeric, zero) are counted and ignored; the conservative defaults stay in force" $? "out=$(printf '%s' "$OUT" | grep -E 'mem' | tr '\n' ' ')"
fi
# bulk-launch cases: a stub systemd-run logs its argv; `--` separates the command it then executes
sr_stub() { printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\nwhile [ "$#" -gt 0 ] && [ "$1" != -- ]; do shift; done\n[ "$#" -gt 0 ] && shift\nexec "$@"\n' "$W/sr.log" > "$W/systemd-run"; chmod +x "$W/systemd-run"; : > "$W/sr.log"; }
lwh() {   # lwh <MemTotal-kB> <MemAvailable-kB> [VAR=VAL...] : real --wait init through the redirected copy
    local tk="$1" kb="$2"; shift 2
    printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' "$tk" "$kb" > "$W/meminfo"
    OUT="$(env -u CG_SAFE_LIMITS_FILE PATH="$RICH_DIR/bin:$PATH" CG_FAKE_MEMINFO="$W/meminfo" CG_FAKE_PSI="$RICH_DIR/psi_zero" CG_SAFE_MIN_THREAD_HEADROOM=0 "$@" bash "$RICH_DIR/tool/codegraph_safe.sh" --project "$P" --poll-s 1 --watch-interval 1 --tripwire-interval 1 --wait init 2>&1)"; RC=$?
}
if t_want U80; then setup u80; rich_setup; export STUB_PATCH_RC=0; sr_stub
    lwh $((30 * GK)) $((23 * GK)) CG_SAFE_SYSTEMD_RUN="$W/systemd-run"
    # heap 11776 MiB + native 1966080 kB = 14024704 kB; x 1.25 = 17530880 kB = 17951621120 bytes (< cap 18 GiB)
    run="$(grep -v -- '-- true$' "$W/sr.log" | tail -n 1)"
    case " $run " in *' --user '*) ;; *) run="";; esac
    [ "$RC" -eq 0 ] && [ -n "$run" ] && printf '%s' "$run" | grep -q -- '--scope' && printf '%s' "$run" | grep -q -- '-p MemoryMax=17951621120' \
        && printf '%s' "$run" | grep -q -- '-p MemorySwapMax=0' && has_txt 'mem_scope=ACTIVE memory_max_bytes=17951621120'
    t_check U80 "bulk run launched inside systemd-run --user --scope with MemoryMax = 1.25 x (heap + native) and MemorySwapMax=0" $? "rc=$RC run=$run out=$(printf '%s' "$OUT" | grep -E 'scope|VERDICT|FAIL' | tr '\n' ' ')"
fi
if t_want U81; then setup u81; rich_setup; export STUB_PATCH_RC=0
    lwh $((30 * GK)) $((23 * GK)) CG_SAFE_SYSTEMD_RUN="$W/no-such-systemd-run"
    [ "$RC" -eq 0 ] && has_txt 'mem_scope=SKIP reason=' && ! has_txt 'mem_scope=ACTIVE'
    t_check U81 "no systemd-run: honest mem_scope=SKIP with a reason, the run still completes under the memory tripwire" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'scope|VERDICT|FAIL' | tr '\n' ' ')"
fi
if t_want U82; then setup u82; rich_setup; export STUB_PATCH_RC=0
    lwh $((30 * GK)) $((23 * GK)) CG_SAFE_SYSTEMD_RUN="$W/no-such-systemd-run"
    l="$P/.codegraph/index_runs/mem_ledger.tsv"
    [ "$RC" -eq 0 ] && [ -f "$l" ] && [ "$(wc -l < "$l")" -eq 1 ] && awk -F'\t' 'NF==6 && $1=="v1" && $3+0>0 && $4+0>0 && $4+0>=$3+0 && $5=="vmhwm" && $6=="0" {ok=1} END{exit !ok}' "$l"
    t_check U82 "a completed bulk run appends one machine row to the run ledger: measured peak main-isolate heap and peak RSS (VmHWM), rc" $? "rc=$RC ledger=$(cat "$l" 2>/dev/null | tr '\t\n' ',;') out=$(printf '%s' "$OUT" | grep -E 'MEM_LEDGER|VERDICT' | tr '\n' ' ')"
fi
if t_want U83; then setup u83; rich_setup; export STUB_PATCH_RC=0
    export STUB_SLEEP_MS=30000
    # flip MemAvailable only once the indexer has demonstrably started (its log shows the scan), never on a fixed timer
    ( n=0; until grep -qs 'Indexed ' "$P"/.codegraph/index_runs/index_*.log || [ "$n" -ge 600 ]; do sleep 0.1; n=$((n + 1)); done
      printf 'MemTotal: %s kB\nMemAvailable: %s kB\n' $((30 * GK)) $((1 * GK)) > "$W/meminfo" ) &
    flip=$!
    lwh $((30 * GK)) $((23 * GK)) CG_SAFE_SYSTEMD_RUN="$W/no-such-systemd-run"
    wait "$flip" 2>/dev/null; export STUB_SLEEP_MS=1500
    l="$P/.codegraph/index_runs/mem_ledger.tsv"
    [ "$RC" -eq 9 ] && has_txt 'MEMORY TRIPWIRE' && awk -F'\t' '$1=="v1" && $6=="143" {ok=1} END{exit !ok}' "$l" 2>/dev/null
    t_check U83 "memory tripwire: MemAvailable falls below half the reserve during the run -> indexer stopped (identity-checked SIGTERM), its measured peak recorded with rc 143, exit 9" $? "rc=$RC ledger=$(tr '\t\n' ',;' < "$l" 2>/dev/null) sv=$(tail -n 3 "$P"/.codegraph/index_runs/supervisor_*.log 2>/dev/null | tr '\n' ' ') idx=$(tail -n 6 "$P"/.codegraph/index_runs/index_*.log 2>/dev/null | tr '\n' ' ' | cut -c1-400) out=$(printf '%s' "$OUT" | tail -n 2 | tr '\n' ' ')"
fi
if t_want U84; then setup u84
    o="$W/heap.json"
    CG_SAFE_HEAP_PROBE_OUT="$o" node --require "$CG_DIR/heap_probe.cjs" -e 'const a=[];for(let i=0;i<200000;i++)a.push({i,s:"x".repeat(50)});setTimeout(()=>{},300)' >/dev/null 2>&1
    v="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(int(d["peak_heap_used_kb"]) if int(d["samples"])>=1 else "")' "$o" 2>/dev/null)"
    case "$v" in ''|*[!0-9]*) false ;; *) [ "$v" -gt 10000 ] ;; esac
    t_check U84 "heap_probe.cjs records the peak main-isolate heap (> 10 MB after a ~20 MB allocation) to CG_SAFE_HEAP_PROBE_OUT" $? "v=$v"
fi
if t_want U85; then setup u85
    o="$W/heap.json"
    # the program writes a marker once it runs (after the preloaded probe); SIGTERM goes only after that, well inside the first 1 s
    CG_SAFE_HEAP_PROBE_OUT="$o" node --require "$CG_DIR/heap_probe.cjs" -e 'const a=[];for(let i=0;i<50000;i++)a.push({i});require("fs").writeFileSync(process.argv[1],"r");setTimeout(()=>{},30000)' "$W/ready" >/dev/null 2>&1 &
    np=$!; n=0; until [ -e "$W/ready" ] || [ "$n" -ge 300 ]; do sleep 0.1; n=$((n + 1)); done
    [ -e "$o" ] && rm -f "$o"   # a 1 s interval flush may already exist on a slow host: the case must prove the SIGTERM flush
    kill -TERM "$np" 2>/dev/null; wait "$np"; nrc=$?
    v="$(python3 -c 'import json,sys; print(int(json.load(open(sys.argv[1]))["peak_heap_used_kb"]))' "$o" 2>/dev/null)"
    case "$v" in ''|*[!0-9]*) false ;; *) [ "$v" -gt 0 ] && [ "$nrc" -eq 143 ] ;; esac
    t_check U85 "heap_probe.cjs flushes on SIGTERM (not only on its 1 s timer) and the process still dies by SIGTERM (rc 143)" $? "v=$v rc=$nrc"
fi
if t_want U86; then setup u86; rich_setup
    mkdir -p "$P/config/index"
    printf 'min_mem_avail_gib: 20   # raised for this project\n' > "$P/config/index/writer_limits.yaml"
    rich_pf_host $((30 * GK)) $((21 * GK))
    [ "$RC" -eq 0 ] && has_line "min_mem_avail_kb=$((20 * GK))" && has_line "min_mem_avail_source=$(s200 "$P/config/index/writer_limits.yaml") min_mem_avail_gib"
    t_check U86 "production path: <project>/config/index/writer_limits.yaml is auto-discovered with no env, a trailing comment is tolerated (20 GiB raises the floor), the resolved path is printed" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'min_mem|FAIL' | tr '\n' ' ')"
fi

if t_want U87; then setup u87; rich_setup
    # native-heavy workload on a 16 GiB host: need_heap 1.25 GiB, native 3 GiB, reserve 2 GiB
    mled "$(mrow n1 $((1 * GK)) $((4 * GK)))"
    rich_pf_host $((16 * GK)) $((16 * GK)); r1=1
    # floor = 2 x (native + reserve) = 10 GiB (> need_heap + native + reserve = 6.25 GiB); heap = min(8 GiB, cap 10066329 - 3 GiB) = 6758 MiB;
    # scope (6758 MiB + 3 GiB) x 1.25 = 12582400 kB > cap -> capped at 10066329 kB
    [ "$RC" -eq 0 ] && [ "$(pf_val min_mem_avail_kb)" = $((10 * GK)) ] && [ "$(pf_val heap_mb)" = 6758 ] && [ "$(pf_val mem_scope_max_kb)" = 10066329 ] && r1=0
    rich_pf_host $((16 * GK)) $((10 * GK - 1)); r2=1; [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory: MemAvailable' && r2=0
    t_check U87 "native-heavy workload: floor = 2 x (native + reserve) = 10 GiB, heap capped at cap - native (6758 MiB), scope MemoryMax capped at the 60% cap; 1 kB below the floor refused" $((r1 + r2)) "r=$r1$r2 out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi
if t_want U88; then setup u88; rich_setup
    rich_pf_host $((1 * GK)) $((1 * GK))
    # 1 GiB host: 25% of MemTotal is 256 MiB, BELOW the 512 MiB lower clamp of the heap floor -> heap floor 512 MiB.
    # Smallest host class the floor's lower clamp actually acts on (U67's 4 GiB host gives 1024 MiB, unclamped).
    # (a host too small refuses before heap_floor_mb is printed, so the unmeasured need_heap = floor x 1024 is read)
    [ "$(pf_val mem_need_heap_kb)" = 524288 ] && [ "$(pf_val mem_native_kb)" = 131072 ] && [ "$RC" -eq 6 ] \
        && has_txt 'PREFLIGHT FAIL memory: host too small'
    t_check U88 "1 GiB host: heap floor clamped UP to 512 MiB (25% would be 256 MiB); the host is refused" $? "rc=$RC out=$(printf '%s' "$OUT" | grep -E 'mem|heap|FAIL' | tr '\n' ' ')"
fi

# U89-U90 (resume pass 2026-12-09, operator rule "limits derived from live MemAvailable / PSI / cgroup / nproc"): memory
# PRESSURE (PSI, /proc/pressure/memory) gates the preflight and arms the memory tripwire. Thresholds are policy DATA
# (mem_policy.conf psi_some_avg10_max_pct / psi_full_avg10_max_pct / psi_trip_full_avg10_pct); a missing PSI file is an
# honest SKIP (kernel without CONFIG_PSI), a readable but unparsable one fails closed.
psi_file() { printf 'some avg10=%s avg60=0.00 avg300=0.00 total=1\nfull avg10=%s avg60=0.00 avg300=0.00 total=1\n' "$1" "$2" > "$W/psi"; }
if t_want U89; then setup u89; rich_setup
    psi_file 0.00 0.00; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"
    r1=1; [ "$RC" -eq 0 ] && [ "$(pf_val mem_psi_some_avg10_x100)" = 0 ] && [ "$(pf_val mem_psi_full_avg10_x100)" = 0 ] && ! has_txt 'PREFLIGHT FAIL' && r1=0
    o="$OUT"
    psi_file 10.00 2.00; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"     # exactly at both limits: PASS (strict >)
    r2=1; [ "$RC" -eq 0 ] && [ "$(pf_val mem_psi_some_avg10_x100)" = 1000 ] && ! has_txt 'PREFLIGHT FAIL' && r2=0; o="$o$OUT"
    psi_file 10.01 0.00; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"
    r3=1; [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory-pressure: PSI some avg10 10.01' && r3=0; o="$o$OUT"
    psi_file 0.00 2.01; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"
    r4=1; [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory-pressure: PSI full avg10 2.01' && r4=0; o="$o$OUT"
    rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/no-such-psi"
    r5=1; [ "$RC" -eq 0 ] && has_txt 'mem_psi=SKIP reason=' && ! has_txt 'PREFLIGHT FAIL' && r5=0; o="$o$OUT"
    printf 'garbage\n' > "$W/psi"; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"
    r6=1; [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory-pressure: PSI unparsable' && r6=0; o="$o$OUT"
    psi_file 'x.yz' 0.00; rich_pf_host $((64 * GK)) $((48 * GK)) CG_FAKE_PSI="$W/psi"   # right shape, non-numeric value
    [ "$RC" -eq 6 ] && has_txt 'PREFLIGHT FAIL memory-pressure: PSI unparsable' || r6=1; o="$o$OUT"
    OUT="$o"
    t_check U89 "memory pressure gates the preflight: PSI 0/0 and exactly 10.00/2.00 PASS; some 10.01 or full 2.01 REFUSED (exit 6, value named); no PSI file -> honest SKIP; unparsable (garbage, or avg10=x.yz) -> FAIL" $((r1+r2+r3+r4+r5+r6)) "r=$r1$r2$r3$r4$r5$r6 out=$(printf '%s' "$OUT" | grep -E 'psi|FAIL' | tr '\n' ' ' | cut -c1-600)"
fi
if t_want U90; then setup u90; rich_setup; export STUB_PATCH_RC=0
    export STUB_SLEEP_MS=30000
    psi_file 0.00 0.00
    # MemAvailable stays plentiful; only memory PRESSURE rises, once the indexer has demonstrably started
    ( n=0; until grep -qs 'Indexed ' "$P"/.codegraph/index_runs/index_*.log || [ "$n" -ge 600 ]; do sleep 0.1; n=$((n + 1)); done
      psi_file 60.00 40.00 ) &
    flip=$!
    lwh $((30 * GK)) $((23 * GK)) CG_SAFE_SYSTEMD_RUN="$W/no-such-systemd-run" CG_FAKE_PSI="$W/psi"
    wait "$flip" 2>/dev/null; export STUB_SLEEP_MS=1500
    [ "$RC" -eq 9 ] && has_txt 'MEMORY TRIPWIRE' && has_txt 'PSI full avg10 40.00'
    t_check U90 "memory tripwire also trips on memory PRESSURE: PSI full avg10 rises above the policy trip level while MemAvailable stays high -> indexer stopped, exit 9, the PSI value named" $? "rc=$RC sv=$(tail -n 3 "$P"/.codegraph/index_runs/supervisor_*.log 2>/dev/null | tr '\n' ' ') out=$(printf '%s' "$OUT" | tail -n 2 | tr '\n' ' ')"
fi

t_finish

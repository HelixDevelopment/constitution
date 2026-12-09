#!/usr/bin/env bash
# ============================================================================
# codegraph_safe.sh — the ONLY sanctioned entry for CodeGraph init / index / sync
# ============================================================================
# Purpose
#   Make the 2026-09-23 CodeGraph failure modes impossible by construction:
#   (1) stock init/index on a fresh DB drops the FK child-key indexes in the
#       bulk window -> INSERT OR REPLACE cascades scan 24M-row tables (full-scan hazard):
#       bulk ops ONLY run through the patched runner from fk_index_patch.py, or
#       through stock AFTER fk_cascade_probe.py proves stock safe; a REFUSED
#       runner is NEVER silently replaced by stock;
#   (2) `codegraph … || true` masking: every failure is a non-zero exit here;
#   (3) a stall that looks alive: index_watch.py proves progress, a STALL is
#       exit 7;
#   (4) unbounded growth filling the volume: disk_tripwire.sh SIGSTOPs the
#       indexer below --tripwire-min-gib (exit 8) + a host preflight;
#   (5) the fix vanishing after an upgrade: the runner is re-derived per stock
#       version and its receipt/version are checked on every bulk run;
#   (6) the v1.6.0 stale-lock bug (a lock older than 2 min is deleted regardless
#       of PID liveness): this wrapper checks the lock holder's REAL /proc argv
#       and refuses while it lives, whatever the lock's age; a lock whose holder
#       is provably dead is reaped ONLY with --reap-dead-lock, and logged;
#   (7) the 2026-09-24 misclassification: `sync` on ANY populated DB used to run
#       STOCK + FOREGROUND (no fkidx1/resolve1 patches, no watcher, no tripwire) even
#       with ~40M pending unresolved refs, and died on the caller's timeout. `sync`
#       is now BULK (patched runner, detached supervisor, watcher, tripwire) when the
#       DB is missing/empty/unreadable, when --bulk is given, when the number of
#       status='pending' unresolved_refs is >= the threshold (default 150000, the
#       resolver-pool.js default), or when that number cannot be evaluated cheaply
#       (UNKNOWN is never read as "small"). The count is a BOUNDED probe (an index
#       range read of at most threshold+1 entries, never COUNT(*) on a 47M-row table)
#       and every sync prints `sync classification: BULK|INCREMENTAL (reason=...)`.
# Usage
#   codegraph_safe.sh [options] <op>
#   ops (writers): init | index | sync      ops (readers): status | verify
#   ops (other):   preflight | unlock
#   options:
#     --project DIR          project root (default: git toplevel of $PWD, else $PWD)
#     --bulk                 force the supervised bulk path for `sync` (writers only;
#                            init/index are always bulk; exit 2 with a read op)
#     --pending-threshold N  sync is BULK when pending unresolved refs >= N, N >= 1
#                            (default $CG_SAFE_PENDING_BULK_MIN, else 150000)
#     --patches IDS          `default`, or a comma list of runner patches to apply
#                            (default $CG_SAFE_PATCHES, else `default`). `default` (and
#                            its older synonym `all`) passes NO --patches to the patch
#                            tool, so the set is the patch tool's registry default
#                            (runner_patches/__init__.py, today fkidx1,resolve1,resolve2;
#                            lockfix1/datafrag1 only by name) — one source of truth,
#                            see below. fkidx1 must be in the set (the receipt gate
#                            requires it, else exit 5)
#     --wait                 block until a detached bulk run finishes (poll)
#     --poll-s N             --wait poll period, seconds (default 10)
#     --watch-interval N     index_watch.py sample period, seconds (default 60)
#     --stall-min M          minutes without progress that count as a STALL (default 10)
#     --tripwire-min-gib N   pause the indexer below N GiB free, N in [5,500] (default 20)
#     --tripwire-interval N  tripwire sample period, seconds (default 30)
#     --reap-dead-lock       remove a lock whose holder is provably not a live
#                            codegraph process (decision logged); never a live one
#     --expected-count N --tolerance-pct P   verify files count within P% of N
#     --status-doc FILE      ledger file (default <project>/docs/codegraph/Status.md;
#                            absent -> SKIP-with-reason, run not failed)
#     --scope-baseline FILE  scope classes (default scope_baseline.txt beside this script)
#     --scope-exceptions FILE  narrow per-exact-path exceptions for the secret_named/
#                            secrets_dir heuristic classes ONLY (default
#                            scope_exceptions.txt beside this script; absent file ->
#                            no exceptions, the strictest posture — never an error)
# Patch set: fkidx1 (oracle fk_cascade_probe.py + test_unit_safe.sh), resolve1
#   (tests/test_resolve1*.sh + mutations) and resolve2 (tests/test_resolve2*.sh + mutations)
#   have tests. lockfix1 and datafrag1 have ZERO tests, so a multi-hour bulk job must not
#   silently run them: they are opt-in by name via --patches / CG_SAFE_PATCHES, and since
#   2026-11-05 (CON-164 Option A) they are out of the patch tool's own registry default
#   too, so `--patches all` no longer reaches them either. (lockfix1 is also redundant
#   here: this wrapper already refuses to start while a live codegraph holds the lock.)
#   Since 2026-11-06 (CON-211) this wrapper has NO patch list of its own: its default is
#   the registry default above (runner key 1.6.2-fkidx1-resolve1-resolve2 on 1.6.2, measured 2026-11-06).
#   The old wrapper list fkidx1,resolve1 existed only because the registry default then
#   still carried lockfix1/datafrag1; resolve2 (the swift-objc bridge heap-OOM fix) was
#   never deliberately excluded. `--patches fkidx1,resolve1` still selects the old runner.
# Inputs (environment)
#   CODEGRAPH_BIN            stock CLI (default: `codegraph` on PATH)
#   CG_SAFE_PENDING_BULK_MIN default sync BULK threshold, pending refs (default 150000)
#   CG_SAFE_PATCHES          default --patches value (default `default` = registry default)
#   CG_SAFE_PENDING_PROBE_BUDGET_S  wall-clock budget of the pending probe (default 30)
#   CG_SAFE_PATCH_TOOL       default fk_index_patch.py beside this script
#   CG_SAFE_PROBE_TOOL       default fk_cascade_probe.py beside this script
#   CG_SAFE_MIN_THREAD_HEADROOM  default DERIVED: clamp(5% of RLIMIT_NPROC, 64, 1024) free thread slots (§12.12)
#   The MemAvailable floor is COMPUTED per host and workload (docs/scripts/codegraph_safe.md, "Memory floor"):
#   cap = 60% of MemTotal (§12.6); reserve = max(reserve_min_kb, reserve_pct% of MemTotal); need_heap and
#   native from the run ledger <project>/.codegraph/index_runs/mem_ledger.tsv (mem_policy.conf defaults
#   beside this script until measured); floor = max(need_heap + native + reserve, 2 x (native + reserve));
#   heap = clamp(MemAvailable/2, need_heap, cap - native). All values in kB.
#   CG_SAFE_LIMITS_FILE      optional operator override (key `min_mem_avail_gib: N`, optional `operator_decision: <text>`);
#                            default <project>/config/index/writer_limits.yaml when present. It may RAISE the computed
#                            floor; it may LOWER it (never below need_heap + native) only with an operator_decision line,
#                            printed on every run. Set-but-empty / non-regular / empty / > 64 KiB / duplicate / nested /
#                            non-numeric => preflight REFUSED (exit 6); the resolved path is printed as min_mem_avail_source=
#   CG_SAFE_MIN_MEM_AVAIL_KB MemAvailable floor in kB, plain decimal; may only RAISE the floor (exit 6 otherwise)
#   CG_SAFE_SYSTEMD_RUN      systemd-run binary for the bulk memory scope (default: systemd-run on PATH)
#   TEST-ONLY overrides (they can only make a resource look SCARCER, never richer):
#   CG_SAFE_TEST_FREE_BYTES     free = min(measured, value)
#   CG_SAFE_TEST_MEMAVAIL_KB    MemAvailable = min(measured, value)
#   CG_SAFE_TEST_THREADS_USED   threads used = max(measured, value)
# Outputs
#   stdout/stderr report; <project>/.codegraph/index_runs/:
#     index_<UTC>.log (verbose indexer log), run_<id>.pids, run_<id>.result,
#     watch_<id>.log, tripwire_<id>.log, supervisor_<id>.log, lock_reap.log
#   ledger entry appended to the Status doc when it exists
# Exit codes
#   0 success / verified            1 indexer failed or verification FAILED
#                                     (verification includes pending_zero: no
#                                     status='pending' refs may remain; and index_state
#                                     complete — see VERIFY_NOTE version_stamp in the
#                                     helper for the known interrupted-then-synced gap)
#   2 usage error / unknown op      3 live writer (lock holder, /proc scan) or
#                                     wrapper flock held by another launcher
#   4 stale lock present, not reaped (re-run with --reap-dead-lock)
#   5 safe runner unavailable (patch REFUSED / probe not SAFE / receipt or
#     version mismatch) — stock is NEVER used as a fallback
#   6 host preflight failed (disk / memory / thread headroom)
#   7 STALL detected by index_watch.py (indexer left running for inspection)
#   8 disk tripwire tripped (indexer SIGSTOPped, resume with kill -CONT <pid>)
#   9 memory tripwire tripped (MemAvailable below the trip level, or PSI full avg10 above it, twice; indexer SIGTERMed)
# Side effects
#   creates <project>/.codegraph/{index_runs/,.helix_index.flock}; runs the
#   indexer detached (own session) with watcher + tripwire; may remove a
#   provably-dead lock (--reap-dead-lock); appends to the ledger. An INCREMENTAL
#   sync (small backlog only) runs stock in the foreground under the flock.
# Dependencies
#   bash, flock, setsid, nohup, df, python3, codegraph_safe_helper.py,
#   index_watch.py, disk_tripwire.sh, fk_index_patch.py, fk_cascade_probe.py
# Cross-references
#   docs/scripts/codegraph_safe.md, tests/run_all.sh, codegraph_guard.sh,
#   the 2026-09-23 bulk-window incident; tests/test_unit_safe.sh U31-U43 + tests/test_bulk_classify_mutations.sh; constitution §11.4.78 / §11.4.80 / §11.4.174 / §11.4.180 /
#   §11.4.201 / §11.4.232 / §11.4.263 / §11.4.273 / §12.6 / §12.12
# ============================================================================
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
HERE="$(dirname "$SELF")"
HELPER="$HERE/codegraph_safe_helper.py"
WATCH="$HERE/index_watch.py"
TRIPWIRE="$HERE/disk_tripwire.sh"
PATCH_TOOL="${CG_SAFE_PATCH_TOOL:-$HERE/fk_index_patch.py}"
PROBE_TOOL="${CG_SAFE_PROBE_TOOL:-$HERE/fk_cascade_probe.py}"
STOCK="${CODEGRAPH_BIN:-codegraph}"
GIB=1073741824

say() { printf 'codegraph_safe: %s\n' "$*"; }
die() { local c="$1"; shift; printf 'codegraph_safe: %s\n' "$*" >&2; exit "$c"; }

run_tool() {
    # run_tool <file> <args...> — execute directly when executable, else via its interpreter
    local f="$1"; shift
    if [ -x "$f" ]; then "$f" "$@"; else
        case "$f" in *.py) python3 "$f" "$@" ;; *) bash "$f" "$@" ;; esac
    fi
}

# ============================================================ supervisor mode ==
# Invoked detached by the launcher (own session) with its state in CG_SV_* env.
# Holds the inherited wrapper flock (fd 9) for the whole bulk op.
supervise() {
    local P="$CG_SV_PROJECT" RUNS="$CG_SV_RUNS" ID="$CG_SV_ID" LOG="$CG_SV_LOG"
    local PIDS="$RUNS/run_$ID.pids" RES="$RUNS/run_$ID.result"
    local WLOG="$RUNS/watch_$ID.log" TWLOG="$RUNS/tripwire_$ID.log"
    local t0 t1 IDX holder i st rc code summary
    t0=$(date +%s)
    echo "supervisor=$$" >> "$PIDS"
    # shellcheck disable=SC2086
    "$CG_SV_RUNNER" $CG_SV_ARGS >> "$LOG" 2>&1 9>&- &
    IDX=$!
    echo "indexer_launch=$IDX" >> "$PIDS"
    holder=""
    i=0
    while [ "$i" -lt 300 ]; do
        local lp
        lp="$(head -c 32 "$P/.codegraph/codegraph.lock" 2>/dev/null | tr -d ' \n\r')"
        case "$lp" in ''|*[!0-9]*) ;; *)
            if [ "$lp" -gt 1 ] && python3 "$HELPER" identity "$lp" >/dev/null 2>&1; then holder="$lp"; break; fi ;;
        esac
        st="$(pstate "$IDX")"; [ "$st" = "-" ] || [ "$st" = "Z" ] && break
        sleep 0.1; i=$((i + 1))
    done
    if [ -z "$holder" ] && python3 "$HELPER" identity "$IDX" >/dev/null 2>&1; then holder="$IDX"; fi
    echo "indexer=${holder:-none}" >> "$PIDS"
    if [ -n "$holder" ]; then
        python3 "$WATCH" --project "$P" --interval "$CG_SV_WATCH_INT" --stall-min "$CG_SV_STALL_MIN" >> "$WLOG" 2>&1 9>&- &
        echo "watcher=$!" >> "$PIDS"
        bash "$TRIPWIRE" --pid "$holder" --dir "$P/.codegraph" --min-gib "$CG_SV_TW_GIB" \
            --interval "$CG_SV_TW_INT" --log "$TWLOG" >/dev/null 2>&1 9>&- &
        echo "tripwire=$!" >> "$PIDS"
    else
        echo "WARN: no live indexer identity observed; watcher/tripwire not armed" >> "$LOG"
    fi
    local hwm=0 v ma low=0 trip="${CG_SV_MEM_TRIP_KB:-0}" ptrip="${CG_SV_PSI_TRIP_X100:-0}" why pv pfull pfraw
    case "$ptrip" in ''|*[!0-9]*) ptrip=0 ;; esac
    while :; do
        st="$(pstate "$IDX")"
        { [ "$st" = "-" ] || [ "$st" = "Z" ]; } && break
        if [ -n "$holder" ]; then   # peak RSS of the indexer process (VmHWM, kB); worker threads are part of it
            v="$(sed -n 's/^VmHWM:[[:space:]]*\([0-9]*\).*/\1/p' "/proc/$holder/status" 2>/dev/null)"
            case "$v" in ''|*[!0-9]*) ;; *) [ "$v" -le "$hwm" ] || hwm="$v" ;; esac
        fi
        # memory tripwire: MemAvailable below the trip level, OR memory pressure (PSI full avg10) above the policy trip
        # level, on 2 consecutive samples -> stop the indexer (identity-checked). No PSI file: MemAvailable alone.
        ma="$(sed -n 's/^MemAvailable:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)"; why=""
        case "$ma" in ''|*[!0-9]*) ;; *) if [ "$trip" -gt 0 ] && [ "$ma" -lt "$trip" ]; then why="MemAvailable ${ma} kB < ${trip} kB"; fi ;; esac
        if [ -z "$why" ] && [ "$ptrip" -gt 0 ] && pv="$(read_mem_psi 2>/dev/null)"; then
            read -r _ pfull _ pfraw <<< "$pv"
            if [ "$pfull" -gt "$ptrip" ]; then why="PSI full avg10 ${pfraw} > $((ptrip / 100))"; fi
        fi
        if [ -n "$why" ]; then low=$((low + 1)); else low=0; fi
        if [ "$low" -ge 2 ]; then
            local tgt="${holder:-$IDX}" how="not signalled: identity check failed"
            if [ "$tgt" -gt 1 ] && python3 "$HELPER" identity "$tgt" >/dev/null 2>&1; then kill -TERM "$tgt" 2>/dev/null && how="SIGTERM sent"; fi
            # give the indexer up to 10 s to exit so its heap probe can flush (it does so on SIGTERM)
            local w=0; while [ "$w" -lt 100 ]; do st="$(pstate "$IDX")"; { [ "$st" = "-" ] || [ "$st" = "Z" ]; } && break; sleep 0.1; w=$((w + 1)); done
            local tml; tml="$(mem_ledger_row "$hwm" 143)"; printf '%s\n' "$tml"
            case "$tml" in
                *appended*) tml="the measured peak (RSS ${hwm} kB) was recorded in the run ledger, so the next preflight requires more memory" ;;
                *) tml="NOT recorded in the run ledger (${tml#MEM_LEDGER: }); the next preflight uses the same estimate" ;;
            esac
            write_result "$RES" 9 "MEMORY TRIPWIRE: ${why} on 2 consecutive samples — indexer pid=${tgt} ${how}; ${tml}"
            return 0
        fi
        if [ -f "$TWLOG.TRIPPED" ]; then
            write_result "$RES" 8 "TRIPPED: free disk below ${CG_SV_TW_GIB} GiB — indexer pid=${holder} SIGSTOPped (resume: kill -CONT ${holder}); see $TWLOG"
            return 0
        fi
        if tail -n 1 "$WLOG" 2>/dev/null | grep -q ' STALL_'; then
            write_result "$RES" 7 "STALL: index_watch.py reports no progress for ${CG_SV_STALL_MIN} min — indexer pid=${holder} left running for inspection: $(tail -n 1 "$WLOG")"
            return 0
        fi
        sleep 1
    done
    wait "$IDX"; rc=$?
    t1=$(date +%s)
    local mled; mled="$(mem_ledger_row "$hwm" "$rc")"
    local vout code_v scope_out code_s rep sf
    rep="$(grep -aoE 'Indexed [0-9,]+ files' "$LOG" | tail -n 1 | tr -dc '0-9')"
    sf="$(stock_status_files "$P")"
    vout="$(python3 "$HELPER" verify "$P" --reported "$rep" --status-files "$sf" $CG_SV_EXPECT_ARGS 2>&1)"; code_v=$?
    scope_out="$(python3 "$HELPER" scope "$P" "$CG_SV_BASELINE" "$CG_SV_SCOPE_EXCEPTIONS" 2>&1)"; code_s=$?
    code=0
    [ "$rc" -eq 0 ] || code=1
    [ "$code_v" -eq 0 ] || code=1
    [ "$code_s" -eq 0 ] || code=1
    local verdict=PASS; [ "$code" -eq 0 ] || verdict=FAIL
    local files; files="$(printf '%s\n' "$vout" | sed -n 's/^VERIFY_FILES //p')"
    local ledger
    ledger="$(ledger_append "$CG_SV_STATUS_DOC" "$ID" "$CG_SV_OP" "$CG_SV_VERSION" "$CG_SV_RUNNER" "$verdict" \
        "files=${files:-?} reported=${rep:-?} status_files=${sf:-?} indexer_rc=$rc" "index_s=$((t1 - t0))")"
    summary="$(printf 'RUN %s op=%s runner=%s indexer_rc=%s duration_s=%s\n%s\n%s\n%s\n%s\nVERDICT %s' \
        "$ID" "$CG_SV_OP" "$CG_SV_RUNNER" "$rc" "$((t1 - t0))" "$vout" "$scope_out" "$ledger" "$mled" "$verdict")"
    write_result "$RES" "$code" "$summary"
}

read_mem_psi() {
    # read_mem_psi -> "<some avg10 x100> <full avg10 x100> <some avg10 as read> <full avg10 as read>" from the kernel's memory
    # pressure file (PSI). rc 2: file absent or unreadable (kernel without CONFIG_PSI: the caller reports an honest SKIP);
    # rc 1: readable but not the documented "some|full avg10=<n>[.<nn>] ..." form (the caller fails closed).
    local f="/proc/pressure/memory"
    [ -r "$f" ] || return 2
    LC_ALL=C awk '
        ($1 == "some" || $1 == "full") {
            for (i = 2; i <= NF; i++) if ($i ~ /^avg10=[0-9]{1,6}(\.[0-9]{1,2})?$/) {
                v = substr($i, 7); n = split(v, a, "."); d = (n > 1 ? a[2] "00" : "00")
                x[$1] = a[1] * 100 + substr(d, 1, 2); raw[$1] = v }
        }
        END { if (!("some" in x) || !("full" in x)) exit 1; printf "%d %d %s %s\n", x["some"], x["full"], raw["some"], raw["full"] }' "$f" 2>/dev/null
}
mem_ledger_row() {
    # mem_ledger_row <peak_rss_kb> <indexer_rc> : append one machine row to <project>/.codegraph/index_runs/mem_ledger.tsv
    #   v1 <run id> <peak main-isolate heap kB (heap_probe.cjs)> <peak RSS kB (VmHWM)> vmhwm <indexer rc>
    # read back by compute_mem_model. A run whose heap or RSS was not measured writes NO row (never a guessed value).
    local rss="$1" rc="$2" heap="" f="$CG_SV_RUNS/mem_ledger.tsv"
    if [ -n "${CG_SV_HEAP_PROBE_OUT:-}" ] && [ -f "$CG_SV_HEAP_PROBE_OUT" ]; then
        heap="$(python3 -c 'import json,sys; v=int(json.load(open(sys.argv[1]))["peak_heap_used_kb"]); print(v if v > 0 else "")' "$CG_SV_HEAP_PROBE_OUT" 2>/dev/null)"
    fi
    case "$heap" in ''|*[!0-9]*) echo "MEM_LEDGER: SKIP (peak heap not measured: heap probe output missing or unreadable)"; return 0 ;; esac
    case "$rss" in ''|*[!0-9]*|0) echo "MEM_LEDGER: SKIP (peak RSS not measured: no indexer identity observed)"; return 0 ;; esac
    [ "$rss" -ge "$heap" ] || rss="$heap"
    printf 'v1\t%s\t%s\t%s\tvmhwm\t%s\n' "$CG_SV_ID" "$heap" "$rss" "$rc" >> "$f"
    echo "MEM_LEDGER: peak_heap_kb=$heap peak_rss_kb=$rss rc=$rc appended to $f"
}

write_result() {
    local f="$1" c="$2" msg="$3"
    printf 'EXIT=%s\n%s\n' "$c" "$msg" > "$f.tmp" && mv -f "$f.tmp" "$f"
}

pstate() {
    local s
    case "$1" in ''|*[!0-9]*) echo "-"; return ;; esac
    s="$(cat "/proc/$1/stat" 2>/dev/null)" || { echo "-"; return; }
    s="${s##*) }"
    echo "${s%% *}"
}

stock_status_files() {
    "$STOCK" status "$1" 2>/dev/null 9>&- | sed -n 's/^[[:space:]]*Files:[[:space:]]*\([0-9,]*\).*/\1/p' | head -n 1 | tr -d ','
}

ledger_append() {
    # ledger_append <doc> <id> <op> <version> <runner> <verdict> <counts> <durations>
    local doc="$1"
    if [ -z "$doc" ] || [ ! -f "$doc" ]; then
        echo "LEDGER: SKIP (no ledger file at '${doc:-<unset>}'; pass --status-doc to record runs)"
        return 0
    fi
    {
        printf '\n## %s — codegraph_safe.sh run %s\n\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$2"
        printf -- '- op: %s\n- codegraph version: %s\n- runner: %s\n- verdict: %s\n- counts: %s\n- durations: %s\n' \
            "$3" "$4" "$5" "$6" "$7" "$8"
    } >> "$doc"
    echo "LEDGER: appended to $doc"
}

if [ "${1:-}" = "__supervise" ]; then
    supervise
    exit 0
fi

# ================================================================ arg parsing ==
PROJECT="" WAIT=0 POLL=10 WATCH_INT=60 STALL_MIN=10 TW_GIB=20 TW_INT=30 REAP=0
FORCE_BULK=0 PEND_MIN="${CG_SAFE_PENDING_BULK_MIN:-150000}" PATCHES="${CG_SAFE_PATCHES:-default}"
EXPECTED="" TOL="" STATUS_DOC="" BASELINE="$HERE/scope_baseline.txt" SCOPE_EXCEPTIONS="$HERE/scope_exceptions.txt" OP=""
need() { [ $# -ge 2 ] && [ -n "$2" ] || die 2 "option $1 needs a value"; }
while [ $# -gt 0 ]; do
    case "$1" in
        --project) need "$@"; PROJECT="$2"; shift 2 ;;
        --wait) WAIT=1; shift ;;
        --bulk) FORCE_BULK=1; shift ;;
        --pending-threshold) need "$@"; PEND_MIN="$2"; shift 2 ;;
        --patches) [ $# -ge 2 ] || die 2 "option --patches needs a value"; PATCHES="$2"; shift 2 ;;
        --poll-s) need "$@"; POLL="$2"; shift 2 ;;
        --watch-interval) need "$@"; WATCH_INT="$2"; shift 2 ;;
        --stall-min) need "$@"; STALL_MIN="$2"; shift 2 ;;
        --tripwire-min-gib) need "$@"; TW_GIB="$2"; shift 2 ;;
        --tripwire-interval) need "$@"; TW_INT="$2"; shift 2 ;;
        --reap-dead-lock) REAP=1; shift ;;
        --expected-count) need "$@"; EXPECTED="$2"; shift 2 ;;
        --tolerance-pct) need "$@"; TOL="$2"; shift 2 ;;
        --status-doc) need "$@"; STATUS_DOC="$2"; shift 2 ;;
        --scope-baseline) need "$@"; BASELINE="$2"; shift 2 ;;
        --scope-exceptions) need "$@"; SCOPE_EXCEPTIONS="$2"; shift 2 ;;
        -h|--help) sed -n '2,/^set -u$/p' "$SELF" | sed '$d'; exit 0 ;;
        -*) die 2 "unknown option: $1" ;;
        *) [ -z "$OP" ] || die 2 "only one op allowed (got '$OP' and '$1')"; OP="$1"; shift ;;
    esac
done
[ -n "$OP" ] || die 2 "no op given (init|index|sync|status|verify|preflight|unlock)"
case "$OP" in init|index|sync|status|verify|preflight|unlock) ;; *) die 2 "unknown op: $OP" ;; esac
for v in "$POLL" "$WATCH_INT" "$TW_GIB" "$TW_INT"; do
    case "$v" in ''|*[!0-9]*) die 2 "numeric option expected, got '$v'" ;; esac
done
case "$STALL_MIN" in ''|*[!0-9.]*) die 2 "--stall-min must be a number" ;; esac
case "$PEND_MIN" in ''|*[!0-9]*) die 2 "pending threshold must be an integer >= 1, got '$PEND_MIN'" ;; esac
[ "$PEND_MIN" -ge 1 ] 2>/dev/null || die 2 "pending threshold must be an integer >= 1, got '$PEND_MIN'"
case "$PATCHES" in
    default|all) ;;
    ''|*[!a-z0-9,]*|,*|*,|*,,*) die 2 "--patches / CG_SAFE_PATCHES must be 'default' (or 'all') or a comma list of patch ids [a-z0-9], got '$PATCHES'" ;;
esac
if [ "$FORCE_BULK" -eq 1 ]; then
    case "$OP" in status|verify|preflight|unlock) die 2 "--bulk only applies to writer ops (init|index|sync), not '$OP'" ;; esac
fi
if [ "$TW_GIB" -lt 5 ] || [ "$TW_GIB" -gt 500 ]; then die 2 "--tripwire-min-gib must be in [5,500]"; fi
if [ -n "$EXPECTED" ]; then case "$EXPECTED" in *[!0-9]*) die 2 "--expected-count must be an integer" ;; esac; fi
if [ -n "$TOL" ]; then case "$TOL" in *[!0-9.]*) die 2 "--tolerance-pct must be a number" ;; esac; fi

if [ -z "$PROJECT" ]; then
    PROJECT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
[ -d "$PROJECT" ] || die 2 "project dir does not exist: $PROJECT"
P="$(cd "$PROJECT" && pwd -P)"
CGD="$P/.codegraph"
RUNS="$CGD/index_runs"
LOCK="$CGD/codegraph.lock"
[ -n "$STATUS_DOC" ] || STATUS_DOC="$P/docs/codegraph/Status.md"
EXPECT_ARGS=""
[ -n "$EXPECTED" ] && EXPECT_ARGS="--expected $EXPECTED --tolerance-pct ${TOL:-0}"

# ================================================== memory-floor resolution ==
# The MemAvailable floor is COMPUTED per host AND per workload (review r1 of vehicle/cg-writer-limits F1/F2; operator rule
# 2026-12-09: every host limit is dynamic, for weaker and stronger hosts; §12.6, §12.11, §11.4.6). compute_mem_model sets,
# all in kB (one unit):
#   MM_CAP_KB      = MemTotal * 60%                                       (§12.6 budget cap; constitutional, not data)
#   MM_RESERVE_KB  = max(reserve_min_kb, MemTotal * reserve_pct%)         (kept free for the rest of the host)
#   MM_NEED_HEAP_KB, MM_NATIVE_KB from the run ledger <project>/.codegraph/index_runs/mem_ledger.tsv (rows written by the
#                    supervisor after each bulk run: peak main-isolate heap from heap_probe.cjs, peak RSS = VmHWM). Over
#                    the last ledger_window usable rows: need_heap = max peak heap * (100 + need_heap_margin_pct)%,
#                    native = max (peak RSS - peak heap), each at least heap_min_kb / native_min_kb. With no usable row
#                    (conservative defaults until measured): need_heap = the derived heap floor (derive_mem_limits),
#                    native = need_heap * native_default_pct%.
#   MM_FLOOR_KB    = max(need_heap + native + reserve, 2 x (native + reserve)), the smallest MemAvailable at which
#                    heap + native + reserve <= MemAvailable with heap = max(MemAvailable/2, need_heap).
#   heap (preflight) = clamp(MemAvailable/2, need_heap, cap - native); refused as "host too small for this workload"
#                    when need_heap + native > cap.
# The ratios and minimums are DATA in mem_policy.conf beside this script (missing/malformed => preflight FAIL).
# resolve_mem_floor then applies the optional overrides and sets FLOOR_KB / FLOOR_SRC / FLOOR_KNOB / FLOOR_BAD
# (non-empty = REFUSE, fail closed):
#   (1) limits file: env CG_SAFE_LIMITS_FILE (set-but-empty is refused), else <project>/config/index/writer_limits.yaml when it
#       exists; key `min_mem_avail_gib: <int>` may RAISE the computed floor; a value BELOW it is accepted only together with a
#       non-empty top-level `operator_decision: <text>` (a recorded operator decision), which is echoed on every run as
#       min_mem_avail_operator_decision=; the resolved path is echoed as min_mem_avail_source= on every run;
#   (2) env CG_SAFE_MIN_MEM_AVAIL_KB — may only RAISE the floor (a lower value is REFUSED, never ignored).
# Lower bound of any floor = need_heap + native (the workload itself cannot run below it). Grammar is strict line-based (not a
# YAML parser): `min_mem_avail_gib : 20`, a quoted key, a flow mapping or a BOM-prefixed file is NOT recognised and leaves the
# computed floor in force (the safe direction). Values are validated as plain decimal digits BEFORE any arithmetic (no octal:
# 010 = 10; no overflow: <= 4 digits GiB / <= 12 digits kB); the limits file must be a regular, non-empty file <= 64 KiB (the
# size of the symlink TARGET: stat -L) with at most one top-level key of each kind (duplicates / indented-nested / empty value /
# non-numeric are REFUSED). Every untrusted value is sanitised (san) before it is echoed.
HEAP_FLOOR_MAX_MB=8192          # host-limit: constant upper clamp of the derived heap floor (dynamic-limits vehicle)
HEAP_FLOOR_MB=$HEAP_FLOOR_MAX_MB
derive_mem_limits() {   # derive_mem_limits <MemTotal-kB> : HEAP_FLOOR_MB = clamp(MemTotal * 25%, 512 MiB, 8192 MiB)
    local t="$1" h
    case "$t" in ''|*[!0-9]*) return 1 ;; esac
    h=$(( t * 25 / 100 / 1024 )); [ "$h" -ge 512 ] || h=512; [ "$h" -le "$HEAP_FLOOR_MAX_MB" ] || h="$HEAP_FLOOR_MAX_MB"
    HEAP_FLOOR_MB="$h"
}
HC_LIB="$HERE/../lib/host_capacity.sh"
MEM_POLICY_FILE="$HERE/mem_policy.conf"
FLOOR_KEY="min_mem_avail_gib"
DECISION_KEY="operator_decision"
FLOOR_CONV_FILE="config/index/writer_limits.yaml"
san() { printf '%s' "$1" | LC_ALL=C tr -c '[:print:]' '?' | cut -c1-200; }
dec_int() {   # dec_int <string> <max-significant-digits> -> prints the base-10 value; rc 1 if not plain digits / too long
    local v="$1" max="$2"
    case "$v" in ''|*[!0-9]*) return 1 ;; esac
    v="${v#"${v%%[!0]*}"}"; [ -n "$v" ] || v=0
    [ "${#v}" -le "$max" ] || return 1
    printf '%s' "$v"
}
load_mem_policy() {   # sets POL_<key> for every required key; POL_BAD non-empty => fail closed
    POL_BAD=""
    local k v line n
    [ -f "$MEM_POLICY_FILE" ] && [ -r "$MEM_POLICY_FILE" ] || { POL_BAD="$(san "$MEM_POLICY_FILE") missing or unreadable"; return 0; }
    for k in reserve_min_kb reserve_pct native_default_pct need_heap_margin_pct heap_min_kb native_min_kb ledger_window \
             scope_margin_pct mem_trip_pct_of_reserve psi_some_avg10_max_pct psi_full_avg10_max_pct psi_trip_full_avg10_pct; do
        n="$(grep -c "^$k=" "$MEM_POLICY_FILE")"
        [ "${n:-0}" -eq 1 ] || { POL_BAD="key $k must appear exactly once (found ${n:-0})"; return 0; }
        line="$(grep "^$k=" "$MEM_POLICY_FILE" | tr -d '\r')"
        v="$(dec_int "${line#*=}" 12)" || { POL_BAD="key $k is not a plain decimal integer: '$(san "${line#*=}")'"; return 0; }
        case "$k" in
            *_pct|*_pct_of_reserve) [ "$v" -le 100 ] || { POL_BAD="key $k must be <= 100 (got $v)"; return 0; } ;;
            ledger_window) [ "$v" -ge 1 ] || { POL_BAD="key ledger_window must be >= 1"; return 0; } ;;
        esac
        printf -v "POL_$k" '%s' "$((10#$v))"
    done
}
read_mem_ledger() {   # read_mem_ledger <ledger> <window> -> "usable max_heap_kb max_native_kb bad_lines"
    [ -f "$1" ] || { echo "0 0 0 0"; return 0; }
    LC_ALL=C awk -F'\t' -v W="$2" '
        /^[[:space:]]*$/ { next }
        NF == 6 && $1 == "v1" && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && length($3) <= 12 && length($4) <= 12 && $3 + 0 > 0 && $4 + 0 >= $3 + 0 {
            k++; h[k] = $3 + 0; nt[k] = $4 - $3; next }
        { bad++ }
        END { s = k - W + 1; if (s < 1) s = 1; mh = 0; mn = 0
              for (i = s; i <= k; i++) { if (h[i] > mh) mh = h[i]; if (nt[i] > mn) mn = nt[i] }
              printf "%d %d %d %d\n", (k >= 1 ? 1 : 0), mh, mn, bad + 0 }' "$1"
}
compute_mem_model() {   # compute_mem_model <MemTotal-kB> : sets MM_* (see the section header); MM_BAD non-empty => FAIL
    local t="$1" usable mh mn bad
    MM_BAD=""
    MM_CAP_KB=$(( t * 60 / 100 ))
    MM_RESERVE_KB=$(( t * POL_reserve_pct / 100 )); [ "$MM_RESERVE_KB" -ge "$POL_reserve_min_kb" ] || MM_RESERVE_KB="$POL_reserve_min_kb"
    read -r usable mh mn bad < <(read_mem_ledger "$CGD/index_runs/mem_ledger.tsv" "$POL_ledger_window")
    MM_LEDGER_BAD="${bad:-0}"
    if [ "${usable:-0}" = 1 ]; then
        MM_SOURCE=measured
        MM_NEED_HEAP_KB=$(( mh * (100 + POL_need_heap_margin_pct) / 100 ))
        [ "$MM_NEED_HEAP_KB" -ge "$POL_heap_min_kb" ] || MM_NEED_HEAP_KB="$POL_heap_min_kb"
        MM_NATIVE_KB="$mn"; [ "$MM_NATIVE_KB" -ge "$POL_native_min_kb" ] || MM_NATIVE_KB="$POL_native_min_kb"
    else
        MM_SOURCE=default
        MM_NEED_HEAP_KB=$(( HEAP_FLOOR_MB * 1024 ))
        MM_NATIVE_KB=$(( MM_NEED_HEAP_KB * POL_native_default_pct / 100 ))
    fi
    MM_FLOOR_KB=$(( MM_NEED_HEAP_KB + MM_NATIVE_KB + MM_RESERVE_KB ))
    MM_FLOOR_HOW="computed: need_heap $MM_NEED_HEAP_KB + native $MM_NATIVE_KB + reserve $MM_RESERVE_KB kB"
    if [ $(( 2 * (MM_NATIVE_KB + MM_RESERVE_KB) )) -gt "$MM_FLOOR_KB" ]; then
        MM_FLOOR_KB=$(( 2 * (MM_NATIVE_KB + MM_RESERVE_KB) ))
        MM_FLOOR_HOW="computed: 2 x (native $MM_NATIVE_KB + reserve $MM_RESERVE_KB kB)"
    fi
    if [ $(( MM_NEED_HEAP_KB + MM_NATIVE_KB )) -gt "$MM_CAP_KB" ]; then
        MM_BAD="host too small for this workload: need_heap $MM_NEED_HEAP_KB + native $MM_NATIVE_KB kB > cap $MM_CAP_KB kB (60% of MemTotal, §12.6)"
    fi
}
resolve_mem_floor() {
    FLOOR_KB="$MM_FLOOR_KB"; FLOOR_SRC="computed"; FLOOR_BAD=""; FLOOR_KNOB=0; FLOOR_DECISION=""
    local lf="" size content n val gib ekb fk
    if [ "${CG_SAFE_LIMITS_FILE+x}" = x ]; then
        lf="$CG_SAFE_LIMITS_FILE"
        [ -n "$lf" ] || { FLOOR_BAD="CG_SAFE_LIMITS_FILE is set but empty"; return 0; }
    elif [ -e "$P/$FLOOR_CONV_FILE" ] || [ -L "$P/$FLOOR_CONV_FILE" ]; then
        lf="$P/$FLOOR_CONV_FILE"
    fi
    if [ -n "$lf" ]; then
        [ -f "$lf" ] || { FLOOR_BAD="limits file is not a regular file: $(san "$lf")"; return 0; }
        [ -r "$lf" ] || { FLOOR_BAD="limits file is not readable: $(san "$lf")"; return 0; }
        size="$(stat -L -c %s -- "$lf" 2>/dev/null)"   # -L: measure the TARGET (a symlink is accepted, so its link size must never stand in for the file)
        case "$size" in ''|*[!0-9]*) FLOOR_BAD="cannot stat limits file: $(san "$lf")"; return 0 ;; esac
        [ "$size" -gt 0 ] || { FLOOR_BAD="limits file is empty: $(san "$lf")"; return 0; }
        [ "$size" -le 65536 ] || { FLOOR_BAD="limits file larger than 64 KiB: $(san "$lf")"; return 0; }
        content="$(LC_ALL=C tr -d '\r' < "$lf")" || { FLOOR_BAD="cannot read limits file: $(san "$lf")"; return 0; }
        n="$(printf '%s\n' "$content" | grep -c "^[[:space:]]\+$DECISION_KEY:")"
        [ "${n:-0}" -eq 0 ] || { FLOOR_BAD="$DECISION_KEY must be a top-level key (indented/nested key found) in $(san "$lf")"; return 0; }
        n="$(printf '%s\n' "$content" | grep -c "^$DECISION_KEY:")"
        if [ "${n:-0}" -gt 1 ]; then FLOOR_BAD="duplicate $DECISION_KEY keys in $(san "$lf")"; return 0; fi
        if [ "${n:-0}" -eq 1 ]; then
            val="$(printf '%s\n' "$content" | sed -n "s/^$DECISION_KEY:[[:space:]]*//p" | sed 's/[[:space:]]*$//')"
            [ -n "$val" ] || { FLOOR_BAD="$DECISION_KEY is empty in $(san "$lf") — name the recorded operator decision"; return 0; }
            FLOOR_DECISION="$(san "$val")"
        fi
        n="$(printf '%s\n' "$content" | grep -c "^[[:space:]]\+$FLOOR_KEY:")"
        [ "${n:-0}" -eq 0 ] || { FLOOR_BAD="$FLOOR_KEY must be a top-level key (indented/nested key found) in $(san "$lf")"; return 0; }
        n="$(printf '%s\n' "$content" | grep -c "^$FLOOR_KEY:")"
        if [ "${n:-0}" -gt 1 ]; then FLOOR_BAD="duplicate $FLOOR_KEY keys in $(san "$lf")"; return 0; fi
        if [ "${n:-0}" -eq 1 ]; then
            val="$(printf '%s\n' "$content" | sed -n "s/^$FLOOR_KEY:[[:space:]]*//p" | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//')"
            gib="$(dec_int "$val" 4)" || { FLOOR_BAD="$FLOOR_KEY is empty or not a plain decimal GiB integer (<= 4 digits): '$(san "$val")'"; return 0; }
            fk=$((10#$gib * 1048576))
            if [ "$fk" -lt "$MM_FLOOR_KB" ] && [ -z "$FLOOR_DECISION" ]; then
                FLOOR_BAD="limits file floor $fk kB ($(san "$lf") $FLOOR_KEY) is below the computed floor $MM_FLOOR_KB kB and would LOWER the computed floor; a file may only raise it, or lower it with a top-level $DECISION_KEY: <recorded operator decision>"
                return 0
            fi
            FLOOR_KB="$fk"; FLOOR_SRC="$(san "$lf") $FLOOR_KEY"; FLOOR_KNOB=1
        fi
    fi
    if [ "${CG_SAFE_MIN_MEM_AVAIL_KB+x}" = x ]; then
        ekb="$(dec_int "$CG_SAFE_MIN_MEM_AVAIL_KB" 12)" || { FLOOR_BAD="CG_SAFE_MIN_MEM_AVAIL_KB is not a plain decimal kB integer (<= 12 digits): '$(san "$CG_SAFE_MIN_MEM_AVAIL_KB")'"; return 0; }
        if [ "$((10#$ekb))" -lt "$FLOOR_KB" ]; then
            FLOOR_BAD="env CG_SAFE_MIN_MEM_AVAIL_KB=$ekb kB would LOWER the floor below $FLOOR_KB kB ($FLOOR_SRC); env may only RAISE it — lower it with $FLOOR_KEY + $DECISION_KEY in the limits file"; return 0
        fi
        FLOOR_KNOB=1
        [ "$((10#$ekb))" -eq "$FLOOR_KB" ] || { FLOOR_KB=$((10#$ekb)); FLOOR_SRC="env CG_SAFE_MIN_MEM_AVAIL_KB"; }
    fi
    if [ "$FLOOR_KB" -lt $(( MM_NEED_HEAP_KB + MM_NATIVE_KB )) ]; then
        FLOOR_BAD="floor $FLOOR_KB kB ($FLOOR_SRC) is below the $(( MM_NEED_HEAP_KB + MM_NATIVE_KB )) kB lower bound (need_heap + native of this workload)"
    fi
    return 0
}

# ================================================================ preflight ==
preflight() {
    # prints measurements; returns 0 PASS / 1 FAIL
    local target="$CGD" free db_bytes min_free mem ov tl used head minh vol_size total_kb ok=0
    [ -d "$target" ] || target="$P"
    free="$(df -B1 --output=avail "$target" 2>/dev/null | tail -n 1 | tr -d ' ')"
    case "$free" in ''|*[!0-9]*) echo "free_bytes=unreadable"; return 1 ;; esac
    ov="${CG_SAFE_TEST_FREE_BYTES:-}"
    case "$ov" in ''|*[!0-9]*) ;; *) [ "$ov" -lt "$free" ] && free="$ov" ;; esac
    db_bytes=0
    for f in "$CGD/codegraph.db" "$CGD/codegraph.db-wal"; do
        [ -f "$f" ] && db_bytes=$((db_bytes + $(stat -L -c %s "$f")))
    done
    # disk floor DERIVED from the volume (scripts/lib/host_capacity.sh hc_derive_disk_floor_bytes):
    # max(2 x DB, min(5% of the volume, 60 GiB), 1 GiB); unreadable volume size or missing library => FAIL (fail closed).
    vol_size="$(df -B1 --output=size "$target" 2>/dev/null | tail -n 1 | tr -d ' ')"
    if [ ! -r "$HC_LIB" ]; then echo "PREFLIGHT FAIL capacity-lib: $HC_LIB not readable"; return 1; fi
    # shellcheck source=../lib/host_capacity.sh
    . "$HC_LIB"
    min_free="$(hc_derive_disk_floor_bytes "$vol_size" "$db_bytes")" || { echo "volume_size_bytes=unreadable"; echo "PREFLIGHT FAIL disk: volume size unreadable"; return 1; }
    echo "volume_size_bytes=$vol_size"
    echo "free_bytes=$free"; echo "db_bytes=$db_bytes"; echo "min_free_bytes=$min_free"
    [ "$free" -ge "$min_free" ] || { echo "PREFLIGHT FAIL disk: free $free < required $min_free"; ok=1; }
    mem="$(sed -n 's/^MemAvailable:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)"
    case "$mem" in ''|*[!0-9]*) echo "mem_avail_kb=unreadable"; return 1 ;; esac
    ov="${CG_SAFE_TEST_MEMAVAIL_KB:-}"
    case "$ov" in ''|*[!0-9]*) ;; *) [ "$ov" -lt "$mem" ] && mem="$ov" ;; esac
    # MemAvailable floor: COMPUTED per host and workload (compute_mem_model), optionally raised (or, with a recorded
    # operator decision, lowered) by consumer DATA via resolve_mem_floor (see the memory-floor section header).
    total_kb="$(sed -n 's/^MemTotal:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)"
    ov="${CG_SAFE_TEST_MEMTOTAL_KB:-}"
    case "$ov" in ''|*[!0-9]*) ;; *) total_kb="$ov" ;; esac
    case "$total_kb" in ''|*[!0-9]*) echo "mem_total_kb=unreadable"; echo "PREFLIGHT FAIL memory: MemTotal unreadable"; return 1 ;; esac
    echo "mem_avail_kb=$mem"
    echo "mem_total_kb=$total_kb"
    load_mem_policy
    if [ -n "$POL_BAD" ]; then echo "PREFLIGHT FAIL mem-policy: refusing — $POL_BAD"; return 1; fi
    derive_mem_limits "$total_kb"
    compute_mem_model "$total_kb"
    echo "mem_cap_kb=$MM_CAP_KB"; echo "mem_reserve_kb=$MM_RESERVE_KB"
    echo "mem_need_heap_kb=$MM_NEED_HEAP_KB"; echo "mem_native_kb=$MM_NATIVE_KB"; echo "mem_native_source=$MM_SOURCE"
    echo "mem_ledger_bad_lines=$MM_LEDGER_BAD"; echo "mem_computed_floor_kb=$MM_FLOOR_KB"
    if [ -n "$MM_BAD" ]; then echo "min_mem_avail_kb=unresolved"; echo "PREFLIGHT FAIL memory: $MM_BAD"; return 1; fi
    resolve_mem_floor
    if [ -n "$FLOOR_BAD" ]; then
        echo "min_mem_avail_kb=unresolved"
        echo "PREFLIGHT FAIL memory-floor: refusing — $FLOOR_BAD"; ok=1
    else
        echo "min_mem_avail_kb=$FLOOR_KB"
        [ "$FLOOR_KNOB" -eq 0 ] || echo "min_mem_avail_source=$FLOOR_SRC"
        if [ -n "$FLOOR_DECISION" ]; then
            echo "min_mem_avail_operator_decision=$FLOOR_DECISION"
            [ "$FLOOR_KB" -ge "$MM_FLOOR_KB" ] || echo "WARN: floor LOWERED below the computed $MM_FLOOR_KB kB by operator decision: $FLOOR_DECISION"
        fi
        if [ "$mem" -lt "$FLOOR_KB" ]; then
            if [ "$FLOOR_KNOB" -eq 0 ]; then echo "PREFLIGHT FAIL memory: MemAvailable ${mem} kB < ${FLOOR_KB} kB ($MM_FLOOR_HOW)"
            elif [ $((FLOOR_KB % 1048576)) -eq 0 ]; then echo "PREFLIGHT FAIL memory: MemAvailable ${mem} kB < $((FLOOR_KB / 1048576)) GiB (floor: $FLOOR_SRC)"
            else echo "PREFLIGHT FAIL memory: MemAvailable ${mem} kB < ${FLOOR_KB} kB (floor: $FLOOR_SRC)"; fi
            ok=1
        fi
    fi
    tl="$(ulimit -u)"
    used="$(ps -L --no-headers -u "$(id -u)" 2>/dev/null | wc -l)"
    ov="${CG_SAFE_TEST_THREADS_USED:-}"
    case "$ov" in ''|*[!0-9]*) ;; *) [ "$ov" -gt "$used" ] && used="$ov" ;; esac
    # default thread headroom DERIVED from RLIMIT_NPROC (hc_derive_thread_reserve: clamp(5% of the limit, 64, 1024)); env wins
    minh="${CG_SAFE_MIN_THREAD_HEADROOM:-$(hc_derive_thread_reserve "$tl" 2>/dev/null || echo 1024)}"
    echo "thread_limit=$tl"; echo "threads_used=$used"; echo "min_thread_headroom=$minh"
    if [ "$tl" != "unlimited" ]; then
        head=$((tl - used))
        [ "$head" -ge "$minh" ] || { echo "PREFLIGHT FAIL threads: headroom $head < $minh (ulimit -u $tl, used $used) — §12.12"; ok=1; }
    fi
    # Host-adaptive V8 heap budget (--max-old-space-size of the MAIN isolate; never the stock ~4 GiB default, which OOM-aborted
    # the resolve phase of a 584K-file repository, rc=134): heap = clamp(MemAvailable/2, need_heap, cap - native), with cap the
    # §12.6 budget (60% of MemTotal) and native the measured or default non-heap memory of the workload (compute_mem_model).
    # This is NOT a process memory limit: the bulk launch adds a systemd scope MemoryMax and a memory tripwire for that.
    local heap_kb scope_kb
    heap_kb=$(( mem / 2 ))
    [ "$heap_kb" -ge "$MM_NEED_HEAP_KB" ] || heap_kb="$MM_NEED_HEAP_KB"
    [ "$heap_kb" -le $(( MM_CAP_KB - MM_NATIVE_KB )) ] || heap_kb=$(( MM_CAP_KB - MM_NATIVE_KB ))
    CG_SAFE_HEAP_MB=$(( heap_kb / 1024 ))
    scope_kb=$(( (CG_SAFE_HEAP_MB * 1024 + MM_NATIVE_KB) * (100 + POL_scope_margin_pct) / 100 ))
    [ "$scope_kb" -le "$MM_CAP_KB" ] || scope_kb="$MM_CAP_KB"
    echo "heap_mb=$CG_SAFE_HEAP_MB"
    echo "heap_floor_mb=$HEAP_FLOOR_MB"
    echo "heap_cap_mb=$(( MM_CAP_KB / 1024 ))"
    echo "mem_scope_max_kb=$scope_kb"
    echo "mem_trip_kb=$(( MM_RESERVE_KB * POL_mem_trip_pct_of_reserve / 100 ))"
    # memory PRESSURE (PSI avg10, percent of the last 10 s some / all tasks stalled on memory): refuse a bulk run on a host
    # that is already stalling; thresholds are policy DATA. A kernel without PSI is an honest SKIP; a malformed file FAILs.
    local psi psr ps pf psraw pfraw
    psi="$(read_mem_psi)"; psr=$?
    echo "mem_psi_trip_x100=$(( POL_psi_trip_full_avg10_pct * 100 ))"
    case "$psr" in
        0)  read -r ps pf psraw pfraw <<< "$psi"
            echo "mem_psi_some_avg10_x100=$ps"; echo "mem_psi_full_avg10_x100=$pf"
            if [ "$ps" -gt $(( POL_psi_some_avg10_max_pct * 100 )) ]; then
                echo "PREFLIGHT FAIL memory-pressure: PSI some avg10 $psraw > $POL_psi_some_avg10_max_pct (mem_policy.conf psi_some_avg10_max_pct)"; ok=1
            fi
            if [ "$pf" -gt $(( POL_psi_full_avg10_max_pct * 100 )) ]; then
                echo "PREFLIGHT FAIL memory-pressure: PSI full avg10 $pfraw > $POL_psi_full_avg10_max_pct (mem_policy.conf psi_full_avg10_max_pct)"; ok=1
            fi ;;
        2)  echo "mem_psi=SKIP reason=memory pressure file not readable (kernel without PSI); MemAvailable checks only" ;;
        *)  echo "mem_psi=unparsable"; echo "PREFLIGHT FAIL memory-pressure: PSI unparsable (memory pressure file is not in the documented form)"; ok=1 ;;
    esac
    return "$ok"
}

# ============================================================ lock handling ==
lock_check() {
    # lock_check writer|reader|unlock — exits 3/4 as documented, or returns 0
    local mode="$1" content pid idn reason
    [ -f "$LOCK" ] || return 0
    content="$(head -c 64 "$LOCK" 2>/dev/null | tr -d ' \n\r')"
    reason=""
    case "$content" in
        ''|*[!0-9]*) reason="non-numeric lock content" ;;
        *) pid="$content"
           if [ "$pid" -le 1 ]; then reason="lock pid <= 1"
           else
               idn="$(python3 "$HELPER" identity "$pid" 2>/dev/null)"
               case "$idn" in
                   OK\ *)
                       local lop; lop="$(printf '%s' "$idn" | awk '{print $2}')"
                       if [ "$mode" = reader ]; then
                           case "$lop" in init|index|sync) die 3 "REFUSED: live codegraph $lop (pid=$pid) holds $LOCK — the DB is being rewritten" ;; esac
                           return 0
                       fi
                       die 3 "REFUSED: live codegraph process pid=$pid ($idn) holds $LOCK — whatever the lock's age, it is NOT stale (v1.6.0 stale-lock bug guard)"
                       ;;
                   gone) reason="holder pid=$pid is dead" ;;
                   *) reason="holder pid=$pid alive but not a codegraph process (${idn:-unknown})" ;;
               esac
           fi ;;
    esac
    if [ "$mode" = reader ]; then
        say "WARN: stale lock at $LOCK ($reason) — read op continues"
        return 0
    fi
    if [ "$REAP" -ne 1 ]; then
        die 4 "stale lock at $LOCK ($reason); re-run with --reap-dead-lock to remove it (the decision is logged)"
    fi
    # re-verify immediately before removal: never remove a lock a live codegraph now holds
    content="$(head -c 64 "$LOCK" 2>/dev/null | tr -d ' \n\r')"
    case "$content" in ''|*[!0-9]*) ;; *)
        if [ "$content" -gt 1 ] && python3 "$HELPER" identity "$content" >/dev/null 2>&1; then
            die 3 "REFUSED: lock re-check found live codegraph pid=$content"
        fi ;;
    esac
    mkdir -p "$RUNS"
    rm -f "$LOCK"
    printf '%s REAPED pid=%s reason="%s" lock=%s by=codegraph_safe.sh(pid=%s)\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${content:-?}" "$reason" "$LOCK" "$$" >> "$RUNS/lock_reap.log"
    say "reaped stale lock (pid=${content:-?}: $reason); logged to $RUNS/lock_reap.log"
    return 0
}

scan_or_refuse() {
    # scan_or_refuse writer|reader — /proc scan for live codegraph writers on this root
    local mode="$1" out tries=1
    [ "$mode" = reader ] && tries=3
    while :; do
        out="$(python3 "$HELPER" scan "$P" "$mode" 2>&1)" && return 0
        tries=$((tries - 1))
        [ "$tries" -gt 0 ] || die 3 "REFUSED: live codegraph writer on $P: $(printf '%s' "$out" | tr '\n' ' ')"
        sleep 0.5
    done
}

take_flock() {
    mkdir -p "$RUNS"
    { exec 9>>"$CGD/.helix_index.flock"; } 2>/dev/null || die 2 "cannot open $CGD/.helix_index.flock"
    flock -n 9 || die 3 "REFUSED: another codegraph_safe.sh holds $CGD/.helix_index.flock"
}

verify_now() {
    local rep="" lastlog sf rc1 rc2
    lastlog="$(ls -t "$RUNS"/index_*.log 2>/dev/null | head -n 1)"
    [ -n "$lastlog" ] && rep="$(grep -aoE 'Indexed [0-9,]+ files' "$lastlog" | tail -n 1 | tr -dc '0-9')"
    sf="$(stock_status_files "$P")"
    # shellcheck disable=SC2086
    python3 "$HELPER" verify "$P" --reported "$rep" --status-files "$sf" $EXPECT_ARGS; rc1=$?
    python3 "$HELPER" scope "$P" "$BASELINE" "$SCOPE_EXCEPTIONS"; rc2=$?
    [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ]
}

stock_version() { "$STOCK" --version 2>/dev/null 9>&- | head -n 1 | tr -d ' \r'; }

resolve_runner() {
    # sets RUNNER or exits 5 — stock is never used unless the probe PROVES it safe
    local out rc sv rv rdir
    sv="$(stock_version)"
    [ -n "$sv" ] || die 5 "cannot read stock codegraph version via '$STOCK --version'"
    VERSION="$sv"
    local pargs="--print-bin"
    case "$PATCHES" in default|all) ;; *) pargs="--patches $PATCHES --print-bin" ;; esac
    # shellcheck disable=SC2086
    out="$(run_tool "$PATCH_TOOL" $pargs 2>&1 9>&-)"; rc=$?
    case "$rc" in
        0)  RUNNER="$(printf '%s\n' "$out" | tail -n 1)"
            [ -x "$RUNNER" ] || die 5 "REFUSED: runner path from patch tool is not executable: $RUNNER"
            rdir="$(cd "$(dirname "$RUNNER")/.." && pwd)"
            python3 "$HELPER" receipt "$rdir" "$sv" >/dev/null 2>&1 \
                || die 5 "REFUSED: runner $RUNNER has no valid RUNNER_RECEIPT.json for stock version $sv"
            rv="$("$RUNNER" --version 2>/dev/null 9>&- | head -n 1 | tr -d ' \r')"
            [ "$rv" = "$sv" ] || die 5 "REFUSED: runner version '$rv' != stock version '$sv' — re-derive the runner (fk_index_patch.py)"
            ;;
        2)  die 5 "REFUSED: fk_index_patch.py could not derive a safe runner (exit 2): $(printf '%s' "$out" | tail -n 2 | tr '\n' ' ') — bulk indexing with stock is FORBIDDEN (2026-09-23 incident); a human must re-evaluate the upstream build" ;;
        3)  local pout prc
            pout="$(run_tool "$PROBE_TOOL" --work-dir "$RUNS/probe" --json-out "$RUNS/probe_verdict.json" 2>&1 9>&-)"; prc=$?
            [ "$prc" -eq 0 ] || die 5 "REFUSED: patch tool says NOT_NEEDED but fk_cascade_probe.py did not prove stock safe (exit $prc): $(printf '%s' "$pout" | tail -n 1)"
            RUNNER="$STOCK"
            ;;
        *)  die 5 "REFUSED: patch tool exited $rc: $(printf '%s' "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
}

# ======================================================================= ops ==
case "$OP" in
    preflight)
        preflight && { echo "PREFLIGHT PASS"; exit 0; }
        exit 6 ;;
    unlock)
        take_flock
        lock_check unlock
        say "no stale lock remains at $LOCK"; exit 0 ;;
    status)
        lock_check reader
        scan_or_refuse reader
        "$STOCK" status "$P"; rc=$?
        [ "$rc" -eq 0 ] || exit 1
        exit 0 ;;
    verify)
        lock_check reader
        scan_or_refuse reader
        verify_now && { echo "VERDICT PASS"; exit 0; }
        echo "VERDICT FAIL"; exit 1 ;;
esac

# --------------------------------------------------------------- writers ------
take_flock
lock_check writer
scan_or_refuse writer

# sync classification (2026-09-24 defect: a populated DB was ALWAYS "incremental", even with ~40M
# pending refs). INCREMENTAL only when the DB is populated AND the pending-refs backlog is provably
# below the threshold; everything else (forced, empty/unreadable DB, big backlog, backlog UNKNOWN)
# takes the supervised, patched, detached BULK path.
BULK=1
if [ "$OP" = sync ]; then
    if [ "$FORCE_BULK" -eq 1 ]; then
        say "sync classification: BULK (reason=--bulk requested)"
    else
        dbj="$(python3 "$HELPER" dbinfo "$P")"
        if printf '%s' "$dbj" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["exists"] and d["nodes_present"] and not d["error"] else 1)'; then
            pout="$(python3 "$HELPER" pending "$P" --threshold "$PEND_MIN" 2>&1)"; prc=$?
            case "$prc" in
                0) BULK=0; say "sync classification: INCREMENTAL (reason=pending<threshold; $pout)" ;;
                1) say "sync classification: BULK (reason=pending>=threshold; $pout)" ;;
                *) say "sync classification: BULK (reason=pending-probe UNKNOWN — the backlog cannot be proven small, taking the supervised path; $pout)" ;;
            esac
        else
            say "sync classification: BULK (reason=database missing, empty or unreadable: $dbj)"
        fi
    fi
fi

if [ "$BULK" -eq 0 ]; then
    ts="$(date -u +%Y%m%dT%H%M%SZ)"
    slog="$RUNS/sync_$ts.log"
    say "incremental sync on a populated DB (stock, foreground, flock held): log $slog"
    "$STOCK" sync "$P" > "$slog" 2>&1 9>&-; rc=$?
    tail -n 5 "$slog"
    [ "$rc" -eq 0 ] || die 1 "codegraph sync exited $rc — see $slog"
    if python3 "$HELPER" verify "$P" && python3 "$HELPER" scope "$P" "$BASELINE" "$SCOPE_EXCEPTIONS"; then
        ledger_append "$STATUS_DOC" "sync_$ts" sync "$(stock_version)" "$STOCK" PASS "incremental" "-"
        echo "VERDICT PASS"; exit 0
    fi
    ledger_append "$STATUS_DOC" "sync_$ts" sync "$(stock_version)" "$STOCK" FAIL "incremental" "-"
    echo "VERDICT FAIL"; exit 1
fi

pf="$(preflight)"; prc=$?
printf '%s\n' "$pf"
[ "$prc" -eq 0 ] || die 6 "host preflight FAILED — bulk $OP refused (§12.6 / §12.12)"
HEAP_MB="$(printf '%s\n' "$pf" | sed -n 's/^heap_mb=\([0-9]*\)$/\1/p')"
SCOPE_KB="$(printf '%s\n' "$pf" | sed -n 's/^mem_scope_max_kb=\([0-9]*\)$/\1/p')"
TRIP_KB="$(printf '%s\n' "$pf" | sed -n 's/^mem_trip_kb=\([0-9]*\)$/\1/p')"
PSI_TRIP_X100="$(printf '%s\n' "$pf" | sed -n 's/^mem_psi_trip_x100=\([0-9]*\)$/\1/p')"
case "$SCOPE_KB$TRIP_KB$PSI_TRIP_X100" in ''|*[!0-9]*) die 6 "host preflight did not report mem_scope_max_kb / mem_trip_kb — refusing rather than launching without a memory bound" ;; esac
case "$HEAP_MB" in ''|*[!0-9]*) die 6 "host preflight did not report a usable heap_mb — refusing rather than launching with an unmeasured/stock heap limit" ;; esac
say "V8 heap budget: --max-old-space-size=$HEAP_MB (host-adaptive, §12.11)"

VERSION=""
RUNNER=""
resolve_runner
say "runner: $RUNNER (stock version $VERSION)"

case "$OP" in
    init) ARGS="init -y -v $P" ;;
    index) ARGS="index -v $P" ;;
    sync) ARGS="sync $P" ;;
esac
case "$P" in *[[:space:]]*) die 2 "project path with whitespace is not supported: $P" ;; esac

ID="$(date -u +%Y%m%dT%H%M%SZ)_$$"
LOGF="$RUNS/index_$(date -u +%Y%m%dT%H%M%SZ).log"
rm -f "$RUNS/watch_state.json"
: > "$RUNS/run_$ID.pids"
# Propagate the host-adaptive heap budget to the indexer child (inherited by
# the detached supervisor -> "$CG_SV_RUNNER" launch below). Additive to any
# NODE_OPTIONS the caller already set, never clobbers it.
export NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--max-old-space-size=$HEAP_MB"
# Peak main-isolate heap of this run, for the run ledger (compute_mem_model). Preloaded only from a path NODE_OPTIONS
# can carry unquoted; otherwise an honest SKIP (the ledger then gets no row for this run, the defaults stay in force).
HEAP_PROBE="$HERE/heap_probe.cjs" HEAP_PROBE_OUT="$RUNS/heap_$ID.json"
case "$HEAP_PROBE" in
    *[[:space:]\"\'\\]*) say "heap probe: SKIP reason=path not representable in NODE_OPTIONS"; HEAP_PROBE_OUT="" ;;
    *) if [ -r "$HEAP_PROBE" ]; then export NODE_OPTIONS="$NODE_OPTIONS --require=$HEAP_PROBE"; say "heap probe: $HEAP_PROBE -> $HEAP_PROBE_OUT"
       else say "heap probe: SKIP reason=$HEAP_PROBE not readable"; HEAP_PROBE_OUT=""; fi ;;
esac
# the probe (inside the indexer) reads CG_SAFE_HEAP_PROBE_OUT; never inherit a caller's value
if [ -n "$HEAP_PROBE_OUT" ]; then export CG_SAFE_HEAP_PROBE_OUT="$HEAP_PROBE_OUT"; else unset CG_SAFE_HEAP_PROBE_OUT; fi
# Process memory bound (§12.6 protection 5): run the supervisor and everything it starts in a transient user scope with
# MemoryMax = (heap + native) * (100 + scope_margin_pct)% (never above the 60% cap) and no swap, so a wrong estimate ends
# the scope, not the session. Where systemd-run --user cannot create such a scope: honest SKIP with the reason; the
# memory tripwire (supervisor, exit 9) runs in both cases.
SR="${CG_SAFE_SYSTEMD_RUN:-systemd-run}" SCOPE_B=$((SCOPE_KB * 1024)) LAUNCH=()
if ! command -v "$SR" >/dev/null 2>&1; then
    say "mem_scope=SKIP reason=$(san "$SR") not found"
elif serr="$(timeout 20 "$SR" --user --scope --quiet -p "MemoryMax=$SCOPE_B" -p MemorySwapMax=0 -p OOMPolicy=continue -- true 2>&1 9>&-)"; then
    LAUNCH=("$SR" --user --scope --quiet -p "MemoryMax=$SCOPE_B" -p MemorySwapMax=0 -p OOMPolicy=continue --)
    say "mem_scope=ACTIVE memory_max_bytes=$SCOPE_B swap_max=0"
else
    say "mem_scope=SKIP reason=$(san "$(printf '%s' "$serr" | head -n 1)")"
fi
say "memory tripwire: stop the indexer when MemAvailable < $TRIP_KB kB or PSI full avg10 > $((PSI_TRIP_X100 / 100)) on 2 consecutive samples (exit 9)"
export CG_SV_PROJECT="$P" CG_SV_RUNS="$RUNS" CG_SV_ID="$ID" CG_SV_LOG="$LOGF" CG_SV_RUNNER="$RUNNER" \
       CG_SV_ARGS="$ARGS" CG_SV_WATCH_INT="$WATCH_INT" CG_SV_STALL_MIN="$STALL_MIN" CG_SV_TW_GIB="$TW_GIB" \
       CG_SV_TW_INT="$TW_INT" CG_SV_EXPECT_ARGS="$EXPECT_ARGS" CG_SV_BASELINE="$BASELINE" \
       CG_SV_SCOPE_EXCEPTIONS="$SCOPE_EXCEPTIONS" \
       CG_SV_STATUS_DOC="$STATUS_DOC" CG_SV_OP="$OP" CG_SV_VERSION="$VERSION" CG_SV_HEAP_MB="$HEAP_MB" \
       CG_SV_MEM_TRIP_KB="$TRIP_KB" CG_SV_PSI_TRIP_X100="$PSI_TRIP_X100" CG_SV_HEAP_PROBE_OUT="$HEAP_PROBE_OUT"
setsid nohup "${LAUNCH[@]}" bash "$SELF" __supervise < /dev/null >> "$RUNS/supervisor_$ID.log" 2>&1 &
SVPID=$!
say "run $ID started detached: log $LOGF"
say "pids: $RUNS/run_$ID.pids  result: $RUNS/run_$ID.result"
# return only once the indexer is observed (lock holder identified) or the run already ended,
# so a caller never races a not-yet-started indexer
i=0
while [ "$i" -lt 600 ]; do
    grep -q '^indexer=' "$RUNS/run_$ID.pids" 2>/dev/null && break
    [ -f "$RUNS/run_$ID.result" ] && break
    st="$(pstate "$SVPID")"; { [ "$st" = "-" ] || [ "$st" = "Z" ]; } && break
    sleep 0.1; i=$((i + 1))
done
say "indexer: $(sed -n 's/^indexer=//p' "$RUNS/run_$ID.pids" | head -n 1)"
if [ "$WAIT" -ne 1 ]; then
    say "not waiting (use --wait, or later: $SELF --project $P verify)"
    exit 0
fi
RES="$RUNS/run_$ID.result"
while [ ! -f "$RES" ]; do
    sv="$(sed -n 's/^supervisor=//p' "$RUNS/run_$ID.pids" | head -n 1)"
    [ -n "$sv" ] || sv="$SVPID"
    st="$(pstate "$sv")"
    if { [ "$st" = "-" ] || [ "$st" = "Z" ]; } && [ ! -f "$RES" ]; then
        sleep 1
        [ -f "$RES" ] || die 1 "supervisor $sv ended without a result — see $RUNS/supervisor_$ID.log"
    fi
    sleep "$POLL"
done
code="$(sed -n '1s/^EXIT=//p' "$RES")"
sed -n '2,200p' "$RES"
case "$code" in ''|*[!0-9]*) die 1 "unreadable result file $RES" ;; esac
exit "$code"

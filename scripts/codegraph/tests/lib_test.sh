# shellcheck shell=bash
# ============================================================================
# lib_test.sh — tiny assertion library shared by the codegraph_safe test suite
# ============================================================================
# Purpose      Uniform RESULT lines + exit status for every test file so that
#              run_all.sh can tabulate and hash them deterministically (§11.4.50).
# Usage        . "$(dirname "$0")/lib_test.sh"   (sourced; defines functions only)
# Inputs       ONLY=<comma list of case ids>  run a subset (used by the mutation
#              harness); CG_DIR=<dir> code under test (default: parent of tests/).
# Outputs      "RESULT <id> PASS|FAIL <desc>" lines on stdout, plus
#              "RESULT <id> SKIP <desc> reason=<code>" for a case whose required
#              topology is ABSENT (§11.4.69 closed reason set: topology_unsupported,
#              hardware_not_present). A SKIP is visible, carries its reason, and is
#              NOT a pass (it never hides a product failure: a case runs its real
#              assertions whenever its topology is present). t_finish exits 1 when
#              any case failed; skipped cases are counted separately.
# Side effects t_workdir() creates a private dir under $TMPDIR/cg_safe_tests and
#              RECORDS it (one file per script, `${TMPDIR}/.cg_safe_workdirs.$$`);
#              t_workdir_cleanup() removes every recorded dir and is called by
#              t_finish() and by the two test files that install their own EXIT trap.
#              KEEP_WORKDIR=1 disables the removal and prints which dirs were kept.
#              Removal matches only `<scratch>/cg_safe_tests/<name>.XXXXXX` (§11.4.287).
#              t_kill_descendants()/t_kill_cg_servers() send signals; both validate
#              pid > 1 and match a process's REAL argv (§11.4.263, §11.4.196(D)).
#              No exec, no redirection of the caller's shell (except that one trap
#              in the two files that install it — §11.4.67(6)).
# Dependencies bash, /proc, df (only inside the callers that use it).
# Cross-refs   run_all.sh, constitution §11.4.224 / §11.4.50 / §11.4.69 / §11.4.201 / §11.4.232 / §11.4.273 / §11.4.287.
# ============================================================================

T_FAILS=0
T_COUNT=0
T_SKIPS=0
T_WORKDIR_FILE=""

t_want() {
    # t_want <id> — true when the case is selected by $ONLY (or ONLY is empty)
    [ -z "${ONLY:-}" ] && return 0
    case ",${ONLY}," in *",$1,"*) return 0 ;; esac
    return 1
}

t_ok() {
    # t_ok <id> <desc>
    T_COUNT=$((T_COUNT + 1))
    printf 'RESULT %s PASS %s\n' "$1" "$2"
}

t_bad() {
    # t_bad <id> <desc> <detail>
    T_COUNT=$((T_COUNT + 1))
    T_FAILS=$((T_FAILS + 1))
    printf 'RESULT %s FAIL %s\n' "$1" "$2"
    printf '  detail[%s]: %s\n' "$1" "$3"
}

t_check() {
    # t_check <id> <desc> <condition-exit-status> <detail>
    if [ "$3" -eq 0 ]; then t_ok "$1" "$2"; else t_bad "$1" "$2" "$4"; fi
}

t_skip() {
    # t_skip <id> <desc> <reason-code> <detail>
    # Report a case whose REQUIRED TOPOLOGY is absent (§11.4.69): visible SKIP with a
    # closed reason code, never FAIL (a FAIL there makes the suite impossible to green
    # on a clean checkout) and never a PASS (a SKIP is not evidence that anything works).
    # Fail-closed on the reason code itself: a code outside the closed set is a harness
    # defect and is reported as a FAIL, so no invented reason can ever look legitimate.
    case "${3:-}" in
        topology_unsupported|hardware_not_present) ;;
        *) t_bad "$1" "$2 (SKIP refused: reason '${3:-}' is outside the closed §11.4.69 set)" "$4"; return 1 ;;
    esac
    T_COUNT=$((T_COUNT + 1))
    T_SKIPS=$((T_SKIPS + 1))
    printf 'RESULT %s SKIP %s reason=%s\n' "$1" "$2" "$3"
    printf '  detail[%s]: %s\n' "$1" "$4"
}

t_finish() {
    if [ "$T_SKIPS" -gt 0 ]; then
        printf 'SUMMARY cases=%s failed=%s passed=%s skipped=%s\n' \
            "$T_COUNT" "$T_FAILS" "$((T_COUNT - T_FAILS - T_SKIPS))" "$T_SKIPS"
    else
        printf 'SUMMARY cases=%s failed=%s\n' "$T_COUNT" "$T_FAILS"
    fi
    local ok=1
    [ "$T_FAILS" -eq 0 ] && ok=0
    t_workdir_cleanup
    return "$ok"
}

t_workdir() {
    # t_workdir <name> — fresh private work dir under $TMPDIR (callers set TMPDIR
    # to their scratch area; the suite never assumes /tmp), recorded for cleanup at t_finish().
    #
    # WHY the recording goes through a FILE and not a shell variable: every caller uses `W="$(t_workdir x)"`, and
    # a command substitution runs in a SUBSHELL — an array appended there is lost to the parent, and an EXIT trap
    # installed there fires the moment the subshell ends and deletes the directory the caller is about to use
    # (measured: `cp: cannot create directory .../tripwire.XndLwz/stub: No such file or directory`). `$$` is the
    # parent's pid inside a subshell, so one file per script is shared by all of its subshells.
    #
    # WHY there is cleanup at all: every call copies the ~282 MB stock package and/or builds a multi-hundred-MB
    # runner and nothing ever removed them — measured 2026-12-05, /tmp (a 16 GiB tmpfs) held 12 GiB of
    # `cg_safe_tests/*` trees, so a §11.4.40 full retest filled it and every member of this suite began failing
    # with `cp: error writing …: Disk quota exceeded`. That is the library leaving the host full, not a product
    # failure. KEEP_WORKDIR=1 keeps the dirs (and says so) for debugging.
    local base="${TMPDIR:-/tmp}/cg_safe_tests" d
    [ -n "$T_WORKDIR_FILE" ] || T_WORKDIR_FILE="${TMPDIR:-/tmp}/.cg_safe_workdirs.$$"
    mkdir -p "$base"
    d="$(mktemp -d "$base/$1.XXXXXX")"
    printf '%s\n' "$d" >> "$T_WORKDIR_FILE"
    printf '%s\n' "$d"
}

t_workdir_cleanup() {
    # Remove every work dir this script recorded (t_workdir). Called from t_finish() and from the two test files
    # that install their own EXIT trap. Only a path this library created under `<scratch>/cg_safe_tests/` is
    # removed (§11.4.287: never a bare `rm -rf` of a variable — the case pattern requires the workdir's own
    # mktemp name component, so an empty value, `/`, or a bare base cannot match).
    # The file name is DERIVED here as well as in t_workdir(): t_workdir runs inside `$(...)`, so the variable it
    # sets never reaches this shell — but `$$` is the parent's pid in a subshell and TMPDIR is inherited, so both
    # agree on the path without one shell having to hand the other a variable.
    local d f="${T_WORKDIR_FILE:-}"
    [ -n "$f" ] || f="${TMPDIR:-/tmp}/.cg_safe_workdirs.$$"
    if [ "${KEEP_WORKDIR:-0}" = "1" ]; then
        [ -n "$f" ] && [ -s "$f" ] && printf 'kept work dirs (KEEP_WORKDIR=1): %s\n' "$(tr '\n' ' ' < "$f")" >&2
        return 0
    fi
    [ -n "$f" ] && [ -f "$f" ] || return 0
    while IFS= read -r d; do
        case "$d" in
            ""|/|*/..|*/.) continue ;;
            */cg_safe_tests/?*) rm -rf -- "${d:?must be non-empty}" ;;
        esac
    done < "$f"
    rm -f -- "$f"
    return 0
}

t_pid_state() {
    # t_pid_state <pid> — single-letter scheduler state from /proc (R/S/T/Z...), or "-"
    local s
    s="$(cat "/proc/$1/stat" 2>/dev/null)" || { echo "-"; return; }
    s="${s##*) }"
    printf '%s\n' "${s%% *}"
}

t_kill_descendants() {
    # t_kill_descendants <pid> — TERM every descendant of <pid> (and print how many), depth-first from the
    # leaves up. Killing a shell that forked a long-lived child leaves the CHILD alive and reparented to init,
    # which is a leak the parent's own death does not close (§11.4.232 "neighbouring process outlives its
    # unit"): measured 2026-12-05 on test_tripwire.sh — `bash -c 'sleep 300; :'` forked `sleep 300`, the
    # cleanup killed only the shell, and every run left one `sleep 300` orphan (the full-suite `leaked=1`).
    # Identity is the ppid field read from /proc/<pid>/stat (fields after the last ')' so a comm containing
    # spaces cannot shift it), never a name match.
    local root="${1:-}" p pid s ppid lv killed=0 guard=0
    local -a level=() next=()
    case "$root" in ''|*[!0-9]*) printf '0\n'; return 0 ;; esac
    [ "$root" -gt 1 ] || { printf '0\n'; return 0; }
    level=("$root")
    while [ "${#level[@]}" -gt 0 ] && [ "$guard" -lt 12 ]; do
        guard=$((guard + 1)); next=()
        for p in /proc/[0-9]*; do
            pid="${p#/proc/}"
            case "$pid" in ''|*[!0-9]*) continue ;; esac
            s="$(cat "/proc/$pid/stat" 2>/dev/null)" || continue
            s="${s##*) }"
            set -- $s
            ppid="${2:-}"
            [ -n "$ppid" ] || continue
            for lv in "${level[@]}"; do
                if [ "$ppid" = "$lv" ]; then
                    next+=("$pid")
                    break
                fi
            done
        done
        level=("${next[@]}")
        for pid in "${level[@]}"; do
            if [ "$pid" -gt 1 ] && kill -TERM "$pid" 2>/dev/null; then killed=$((killed + 1)); fi
        done
    done
    printf '%s\n' "$killed"
}

t_kill_codegraph_pid() {
    # t_kill_codegraph_pid <pid> — cleanup helper. Validates pid > 1 (§11.4.263) and
    # the real /proc cmdline identity (§11.4.174) before any signal.
    local pid="$1"
    case "$pid" in ''|*[!0-9]*) return 0 ;; esac
    [ "$pid" -gt 1 ] || return 0
    tr '\0' '\n' 2>/dev/null < "/proc/$pid/cmdline" | grep -q '/lib/dist/bin/codegraph\.js$' || return 0
    kill -CONT "$pid" 2>/dev/null
    kill -TERM "$pid" 2>/dev/null
    return 0
}

t_kill_cg_servers() {
    # t_kill_cg_servers <dir> — terminate every own-uid codegraph MCP server that is serving a project under
    # <dir>, plus every DESCENDANT of one, and print how many processes it killed.
    #
    # Why this is not just `kill $(cat daemon.pid)`: stock `codegraph serve --mcp` with CODEGRAPH_NO_DAEMON=0
    # DETACHES — the launcher the probe waited on exits, the server is reparented to pid 1, and stock UNLINKS
    # .codegraph/daemon.pid, so the pid file is gone while the server keeps running. Measured 2026-12-05: the two
    # controls in test_mcp_readonly.sh (R11, R14) each left a stock server plus its wedged-process watchdog child
    # alive after the unit finished — the "leaked=2" the full-suite runner reported. Identity is the process's REAL
    # argv (§11.4.196(D), §11.4.201(7)(a)): argv[0] must be a `node` (stock and the built runner both ship their
    # own), one argument must literally END in /lib/dist/bin/codegraph.js, and the value after `--path` must resolve
    # inside <dir> — so a server belonging to another project, another agent or another fixture is never signalled.
    # Descendants are collected BEFORE any signal because killing a parent reparents its children to pid 1, after
    # which they can no longer be attributed to the server that spawned them.
    # Signal order: TERM, brief wait, then KILL for survivors (§11.4.263: pid > 1 only).
    local dir="${1:-}" real p pid ppid i n is_cg path_ok
    local -a argv=() hits=() victims=()
    local -A parent=() chosen=()
    [ -n "$dir" ] || { printf '0\n'; return 0; }
    real="$(readlink -m "$dir")"
    for p in /proc/[0-9]*; do
        pid="${p#/proc/}"
        case "$pid" in ''|*[!0-9]*) continue ;; esac
        [ "$pid" -gt 1 ] || continue
        [ "$pid" = "$$" ] && continue
        [ -r "$p/cmdline" ] || continue
        argv=()
        mapfile -d '' -t argv < "$p/cmdline" 2>/dev/null || continue
        n="${#argv[@]}"
        [ "$n" -ge 3 ] || continue
        parent["$pid"]="$(awk '{print $4}' "$p/stat" 2>/dev/null)"
        case "$(basename "${argv[0]}")" in node) ;; *) continue ;; esac
        is_cg=0; path_ok=0
        for ((i = 0; i < n; i++)); do
            case "${argv[i]}" in */lib/dist/bin/codegraph.js) is_cg=1 ;; esac
            if [ "${argv[i]}" = "--path" ] && [ $((i + 1)) -lt "$n" ]; then
                case "$(readlink -m "${argv[i + 1]}")" in "$real"|"$real"/*) path_ok=1 ;; esac
            fi
        done
        [ "$is_cg" -eq 1 ] && [ "$path_ok" -eq 1 ] && hits+=("$pid")
    done
    [ "${#hits[@]}" -eq 0 ] && { printf '0\n'; return 0; }
    # close the hit set over descendants (one pass per level; the watchdog depth is 1, the loop is bounded anyway)
    victims=("${hits[@]}")
    for pid in "${hits[@]}"; do chosen["$pid"]=1; done
    local changed=1 guard=0
    while [ "$changed" -eq 1 ] && [ "$guard" -lt 8 ]; do
        changed=0; guard=$((guard + 1))
        for pid in "${!parent[@]}"; do
            [ -n "${chosen[$pid]:-}" ] && continue
            ppid="${parent[$pid]:-}"
            if [ -n "$ppid" ] && [ -n "${chosen[$ppid]:-}" ]; then
                chosen["$pid"]=1; victims+=("$pid"); changed=1
            fi
        done
    done
    for pid in "${victims[@]}"; do kill -TERM "$pid" 2>/dev/null; done
    sleep 1
    for pid in "${victims[@]}"; do
        # 0 is a live-but-unreaped state: treat anything still present as alive and escalate
        [ -d "/proc/$pid" ] && kill -KILL "$pid" 2>/dev/null
    done
    sleep 0.3
    local killed=0
    for pid in "${victims[@]}"; do
        [ -d "/proc/$pid" ] || killed=$((killed + 1))
    done
    printf '%s\n' "$killed"
}

#!/usr/bin/env bash
# scripts/custody/guards/con128_supervisor_watch_orphan_live.sh
#
# Purpose : LIVE regression guard for CON-128 — `multitrack_supervisor.sh watch`
#           slept with a FOREGROUND `sleep` and installed no signal traps, so a
#           SIGTERM killed the shell and left its `sleep` child running,
#           reparented to init, for a whole interval (review F-PRE-1). The defect
#           is a real signal arriving at a real long-running process, so this
#           guard OBSERVES that: it starts the artifact as a live daemon, sends a
#           real SIGTERM, and then reads /proc for a surviving child whose argv is
#           exactly `sleep <token>`. Nothing is inferred from the source text.
#
#           The interval token is per-run (20000..89999), so a `sleep` left over
#           from some unrelated process on the shared host cannot be mistaken for
#           this run's orphan, and the guard's own grep cannot match itself
#           (§11.4.196(D): the match is on the argv read from /proc, never on a
#           `pgrep -f` substring).
#
# Usage   : con128_supervisor_watch_orphan_live.sh --artifact <path>
#                                [--iterations <n>]
#           --artifact   the supervisor under test. The CON-128 custody pair
#                        points this at the artifact the live deployment target
#                        installed, so the guard runs the DEPLOYED bytes.
#           --iterations live signal scenarios to run (default 1). The custody
#                        harness supplies §11.4.50 determinism itself by invoking
#                        this guard three times with an identical verdict.
#
# Inputs  : the artifact file; /bin/sh and bash; /proc.
# Outputs : one `PASS`/`FAIL` line per assertion plus a `VERDICT:` line; every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable).
# Side-effects: one mktemp station for the daemon's state, removed on exit through
#           `safe_rm_rf` (§11.4.287). Any orphan the guard finds is terminated
#           with a validated pid > 1 (§11.4.263) so a RED run leaves nothing
#           behind.
# Deps    : bash, sha256sum, mktemp, sleep, kill, /proc.
#
# Cross-refs: CON-128 / review F-PRE-1; the battery that owns this property's
#           mutation coverage is scripts/multitrack/
#           test_multitrack_supervisor_watch_orphan.sh (it builds its own RED and
#           GREEN from git history); THIS guard is the live-artifact observation
#           the custody chain invokes, so it judges exactly the bytes it is
#           handed and never a revision it chose itself.
#           §11.4.115(F) (machine-written verdicts), §11.4.50 (determinism),
#           §11.4.263 (never signal pid <= 1), §11.4.196(D) (match the real
#           cmdline, never a substring), §11.4.292 (reproduce live first).
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the environment variable names the artifact itself declares.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ARTIFACT=""
ITERATIONS=1
SIGNAL_AT=1.5              # how long the daemon runs before the SIGTERM
ORPHAN_GRACE=0.4           # how long the orphan has to be visible in /proc

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --iterations)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --iterations needs a value"; exit 2; }; ITERATIONS="$1" ;;
        --iterations=*) ITERATIONS="${1#--iterations=}" ;;
        -h|--help) sed -n '2,48p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

case "$ITERATIONS" in ''|*[!0-9]*) echo "VERDICT: FAIL --iterations must be a positive integer"; exit 2 ;; esac
[ "$ITERATIONS" -ge 1 ] || { echo "VERDICT: FAIL --iterations must be >= 1"; exit 2; }
[ -n "$ARTIFACT" ] || { echo "VERDICT: FAIL --artifact is required (the guard does not guess its subject)"; exit 2; }
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }

# §11.4.287: the station is removed through the sanctioned helper.
SAFE_RM="$(cd "$HERE/../../lib" && pwd)/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con128-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

got_sha="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"

# ── G0: the artifact is a runnable file, and its hash names the bytes observed ─
if [ -x "$ARTIFACT" ]; then
    ok "G0 the artifact under observation is executable (sha256 ${got_sha:0:16})"
else
    bad "G0 the artifact is not executable, so the daemon cannot be started" "$ARTIFACT"
fi

# ── G1 control needle (§11.4.201(7)(b)): with no signal, one iteration runs ────
# Without this, "no orphan after SIGTERM" could be produced by a daemon that never
# started at all — the signal test would then be measuring nothing.
ctl_state="$STATION/ctl-state"
mkdir -p "$ctl_state" || { echo "VERDICT: FAIL could not lay out the station"; exit 2; }
ctl_out="$(MT_REPO_ROOT="$STATION" MT_RULER_STATE_DIR="$ctl_state" \
           MT_SESSIONS_DIR="$STATION/ctl-sessions" \
           timeout 60 "$ARTIFACT" watch --once 2>&1)"; ctl_rc=$?
if [ "$ctl_rc" -eq 0 ]; then
    ok "G1 control: the artifact runs one watch iteration to completion when no signal arrives (rc 0)"
else
    bad "G1 control: the artifact fails even without a signal, so the signal test proves nothing" \
        "rc ${ctl_rc}: $(printf '%s' "$ctl_out" | head -2 | tr '\n' ' ')"
fi

# ── G2 the reported defect: a REAL SIGTERM must take the sleep child with it ──
# The orphan is looked up by the EXACT argv read from /proc, never by a
# `pgrep -f` substring that another process could satisfy by merely mentioning it.
orphan_pids() { # $1 = the exact "sleep <token>" argv this run started
    local want="$1" p cmd
    for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        cmd="$(tr '\0' ' ' <"$p/cmdline" 2>/dev/null)"
        [ "$cmd" = "$want" ] && printf '%s\n' "${p#/proc/}"
    done
}

for i in $(seq 1 "$ITERATIONS"); do
    # A per-run token keeps this run's sleep distinct from every other sleep on
    # the host — and from the ones earlier iterations of this guard started.
    token=$(( (RANDOM % 70000) + 20000 ))
    run_state="$STATION/run-${i}-state"
    mkdir -p "$run_state" || { echo "VERDICT: FAIL could not lay out iteration ${i}"; exit 2; }
    MT_REPO_ROOT="$STATION" MT_RULER_STATE_DIR="$run_state" \
        MT_SESSIONS_DIR="$STATION/run-${i}-sessions" \
        "$ARTIFACT" watch --interval "$token" >"$STATION/run-${i}.log" 2>&1 &
    wp=$!
    case "$wp" in ''|*[!0-9]*) wp=0 ;; esac
    if [ "$wp" -gt 1 ]; then
        sleep "$SIGNAL_AT"
        kill -s TERM "$wp" 2>/dev/null || true
        sleep "$ORPHAN_GRACE"
    fi
    wait "$wp" 2>/dev/null; daemon_rc=$?
    survivors="$(orphan_pids "sleep ${token} ")"
    if [ -n "$survivors" ]; then
        bad "G2.${i} the daemon's sleep child outlived a SIGTERM to the daemon (CON-128)" \
            "orphan pid(s) $(printf '%s' "$survivors" | tr '\n' ' ')(daemon rc ${daemon_rc}; the sleep must be signalled with the daemon)"
        # §11.4.263: a validated pid > 1, never a group, never pid <= 1.
        for op in $survivors; do
            case "$op" in ''|*[!0-9]*) continue ;; esac
            [ "$op" -gt 1 ] && kill -s TERM "$op" 2>/dev/null
        done
    else
        ok "G2.${i} a SIGTERM to the daemon takes its sleep child with it (CON-128, daemon rc ${daemon_rc})"
    fi
done

if [ "$fail" -eq 0 ]; then
    printf 'VERDICT: PASS %d live observation(s) held on %s (sha256 %s)\n' \
        "$pass" "$ARTIFACT" "${got_sha:0:16}"
    exit 0
fi
printf 'VERDICT: FAIL %d of %d live observation(s) failed on %s\n' \
    "$fail" "$((pass + fail))" "$ARTIFACT"
exit 1

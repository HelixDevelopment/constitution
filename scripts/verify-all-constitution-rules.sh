#!/usr/bin/env bash
# scripts/verify-all-constitution-rules.sh — the §11.4.32 post-constitution-pull
# validation sweep. THIS IS THE ENFORCEMENT ENGINE §11.4.32 names.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.32: "Whenever a consuming project's constitution submodule is fetched +
# pulled with ANY content change, the consuming project MUST execute a full-
# project + recursive-submodule validation sweep BEFORE the new constitution HEAD
# is treated as canonical." The anchor names this script as its implementation
# and calls it "the enforcement engine for every other §11.4.x and CONST-NNN rule
# — without it, new rules cascade as anchors but never get enforced".
#
# AUDIT CONTEXT (CON-671, docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md F1):
# until this file landed, `scripts/verify-all-constitution-rules.sh` did not exist
# while TWELVE tracked files cited it. The engine §11.4.32 calls load-bearing was
# a citation. That is the §11.4.227(A) state the corpus calls "worse than
# nothing": a rule reported in force with nothing enforcing it.
#
# ── What it runs ─────────────────────────────────────────────────────────────
# The check set is DATA, not a hand-listed set of script names inside this file
# (§11.4.251): config/constitution_rules_sweep.tsv declares, per row, the check
# id, the rule it enforces, whether it is a DELEGATED gate or a BUILT-IN audit,
# the runner, and the paired §1.1 mutation test. Today that set is §11.4.32's own
# six: the governance-cascade family, CONST-051(C) nested-own-org, CONST-053
# .gitignore, CONST-052 naming, CONST-050(A) no-fakes-in-production, CONST-035
# anti-bluff pairing.
#
# ── Anti-bluff: this sweep cannot report PASS without having seen something ───
# Three instrument probes run BEFORE any check (§11.4.201(7), §11.4.273):
#   1. the registry is readable, well-formed, and declares at least one check —
#      an EMPTY check set is BLIND, never PASS (the exact failure this task
#      exists to fix: "a sweep that reports PASS because it ran zero gates");
#   2. a synthetic always-PASS runner is mapped to PASS and a synthetic
#      always-FAIL runner to FAIL, through the SAME executor used for real
#      checks — proving the verdict mapper can tell the two apart;
#   3. a synthetic row pointing at a runner that does not exist maps to BLIND,
#      never PASS — proving absence cannot be laundered into success.
# Each built-in audit additionally proves its own matcher with a positive and a
# negative needle before it reports (scripts/lib/constitution_rule_audits.sh).
# If any probe misbehaves the whole sweep is BLIND (exit 2) and no verdict line
# for the real checks is emitted as trustworthy.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/verify-all-constitution-rules.sh [options]
#     --root DIR          tree to sweep (default: the repository above this script)
#     --registry FILE     check registry (default: <root>/config/constitution_rules_sweep.tsv)
#     --exceptions FILE   exception file for the built-in audits
#                         (default: <root>/config/constitution_rules_sweep_exceptions.tsv)
#     --only ID[,ID…]     run only the named check id(s) — the meta-test's hook
#     --timeout SECS      per-check timeout in WHOLE seconds, 1..9999999 (default 900; the
#                         cascade family is the slow member — measured ~7.5 min on this
#                         tree). Anything else (1.5, 08, 1e2, 2s, 0, -1, empty) is a usage
#                         error (exit 4) before any check runs.
#     --max-offenders N   offenders printed per built-in audit (default 25)
#     --timing-store F|off  per-check timing JSONL, append-only. Default: a per-user file OUTSIDE the
#                         audited tree (${XDG_STATE_HOME:-$HOME/.local/state}/helix-constitution/gate_timing/);
#                         when that default cannot be prepared the store is OFF with a visible
#                         `NOTE timing store off (<reason>)` and the verdict is unaffected. An EXPLICIT
#                         FILE that cannot be written is BLIND. `off` disables it. Report:
#                         scripts/gates/gate_timing_report.sh
#     --json-out FILE     write the machine-readable verdict artifact
#     --pre-update-ref ID the constitution commit BEFORE the update being validated (a full 40- or 64-hex object id;
#                         the post-update hook passes the range's old commit it already validated). It is forwarded ONLY to
#                         registry rows whose args column carries the token @PRE_UPDATE_REF@ (e.g. CM-HOST-LIMITS-DERIVED:
#                         `--pre-update-ref @PRE_UPDATE_REF@`); the token and its flag are dropped from a row's args when
#                         no id was given. A value that is not a full hex id is a usage error (exit 4).
#     --list              print the declared check ids and exit
#     --quiet             suppress the human table (machine lines still print)
#     --help              this text
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Human:  one `<check-id>  <VERDICT>  <detail>` row per check + a RESULT line.
#   Machine:
#     SWEEP|<check_id>|<verdict>|<rc>|<rule>            one per check
#     SWEEP-RESULT|<verdict>|checks=<n>|pass=<n>|fail=<n>|blind=<n>|skip=<n>|timeout=<n>|store_fail=<n>
#     A check that exceeds --timeout gets the explicit verdict TIMEOUT (counts toward RESULT FAIL, never PASS);
#     processes it left in its process group are then killed (never pgid <= 1 or the sweep's own group) and a
#     `NOTE <id> exceeded <N>s ...` line goes to stderr.
#     PASS is affirmative: every declared check ran to a verdict AND all of them passed; fewer
#     checks run than the registry declares is BLIND.
#     plus the delegated gate's / built-in audit's own `AUDIT|…` lines, echoed
#     verbatim so nothing the check said is lost.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only against the audited tree. Probe fixtures live in mktemp and are
#   removed on exit. Files written: --json-out when asked, and the timing store
#   (default under the user's state directory, outside the audited tree; --timing-store off or FILE).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash 4+, coreutils (timeout/mktemp/cmp), git (for HEAD identity), awk.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS          every declared check passed
#   1 FAIL          at least one check FAILED or TIMED OUT (this is the §11.4.32(3) signal:
#                   the fails populate the tracker as Reopened/Bug)
#   2 BLIND         a check could not be run or an instrument probe failed —
#                   NEVER a pass; includes "registry empty", "executor
#                   untrusted", the checks that ran differ from the declared set
#                   (a malformed row, a cut-short registry snapshot), a lost timing
#                   record (unless a FAIL already decided) and an unwritable
#                   explicit --timing-store
#   4 PARTIAL-SKIP  no check failed, but at least one was SKIPped (topology
#                   absent, e.g. no hub engine checked out) — a partial sweep,
#                   never a §11.4.32 PASS
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.32 (this anchor), §11.4.201(1)(7), §11.4.273, §11.4.227(A), §1.1,
#   §11.4.164 (the post-pull hook that invokes it: scripts/post_update_hook.sh),
#   checks: config/constitution_rules_sweep.tsv,
#   built-ins: scripts/lib/constitution_rule_audits.sh,
#   meta-test: tests/constitution/test_verify_all_constitution_rules.sh and
#              tests/constitution/test_verify_all_constitution_rules_mutation.sh,
#   guide: docs/scripts/verify-all-constitution-rules.md
#
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$SELF_DIR/.." && pwd)"
REGISTRY=""
EXCEPTIONS=""
ONLY=""
TIMEOUT=900
MAX_OFFENDERS=25
JSON_OUT=""
QUIET=0
LIST_ONLY=0   # set only by --list; never read from the environment (GT-R3-2)
LAST_PGID=""; REAP_PGID=""
LIB="$SELF_DIR/lib/constitution_rule_audits.sh"
TIMING_LIB="$SELF_DIR/lib/gate_timing_store.sh"
TIMING_STORE=""

die_usage() { printf 'verify-all-constitution-rules: %s\n' "$*" >&2; exit 4; }

PRE_UPDATE_REF=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root)          [ $# -ge 2 ] || die_usage "--root needs a value"; ROOT="$2"; shift 2 ;;
        --registry)      [ $# -ge 2 ] || die_usage "--registry needs a value"; REGISTRY="$2"; shift 2 ;;
        --exceptions)    [ $# -ge 2 ] || die_usage "--exceptions needs a value"; EXCEPTIONS="$2"; shift 2 ;;
        --only)          [ $# -ge 2 ] || die_usage "--only needs a value"; ONLY="$2"; shift 2 ;;
        --timeout)       [ $# -ge 2 ] || die_usage "--timeout needs a value"; TIMEOUT="$2"; shift 2 ;;
        --max-offenders) [ $# -ge 2 ] || die_usage "--max-offenders needs a value"; MAX_OFFENDERS="$2"; shift 2 ;;
        --timing-store)  [ $# -ge 2 ] || die_usage "--timing-store needs a value"; TIMING_STORE="$2"; shift 2 ;;
        --json-out)      [ $# -ge 2 ] || die_usage "--json-out needs a value"; JSON_OUT="$2"; shift 2 ;;
        --pre-update-ref) [ $# -ge 2 ] || die_usage "--pre-update-ref needs a value"; PRE_UPDATE_REF="$2"; shift 2 ;;
        --quiet)         QUIET=1; shift ;;
        --list)          LIST_ONLY=1; shift ;;
        --help|-h)       awk 'NR>1 && /^#/ {sub(/^# ?/,""); print; next} NR>1 {exit}' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
        *)               die_usage "unknown argument: $1" ;;
    esac
done

# --pre-update-ref is validated ONCE: a full object id (40 or 64 lowercase hex), so the later substitution into a row's
# args can never carry anything else (the value is word-split unquoted into the gate's argv).
if [ -n "$PRE_UPDATE_REF" ]; then
    [[ "$PRE_UPDATE_REF" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || die_usage "--pre-update-ref must be a full 40- or 64-hex object id (got '$PRE_UPDATE_REF')"
fi
# --timeout is validated ONCE: a whole number of seconds, so no later arithmetic or printf
# ever sees unvalidated text (a fractional value once aborted the registry loop into PASS).
case "$TIMEOUT" in ''|*[!0-9]*|0*) die_usage "--timeout must be a whole number of seconds 1..9999999 (got '$TIMEOUT')" ;; esac
[ "${#TIMEOUT}" -le 7 ] || die_usage "--timeout must be a whole number of seconds 1..9999999 (got '$TIMEOUT')"

[ -d "$ROOT" ] || { printf 'BLIND verify-all-constitution-rules — root is not a directory: %s\n' "$ROOT"; exit 2; }
[ -n "$REGISTRY" ] || REGISTRY="$ROOT/config/constitution_rules_sweep.tsv"
[ -n "$EXCEPTIONS" ] || EXCEPTIONS="$ROOT/config/constitution_rules_sweep_exceptions.tsv"

# --list prints the declared check ids and exits: the cheap way to see the sweep's
# scope without paying for the checks (the cascade family alone is ~7.5 min).
if [ "${LIST_ONLY:-0}" = "1" ]; then
    [ -r "$REGISTRY" ] || { printf 'BLIND verify-all-constitution-rules — registry unreadable: %s\n' "$REGISTRY"; exit 2; }
    awk -F'\t' '/^[[:space:]]*#/ || NF<4 {next} $1=="check_id" || $3=="kind" {next} {print $1}' "$REGISTRY"
    exit 0
fi

# ── the executor: run one check, return its exit status ─────────────────────
# Both kinds are executed as `bash <target> …` — never by trusting a shebang or
# an exec bit, because this repository invokes its gates as `bash <file>` and
# requiring +x would be a §11.4.201(1) false-positive refusal.
#
# Both `timeout` sites ignore SIGTTIN/SIGTTOU first, in the background subshell that runs
# them (CON-314's mechanism class, tests/install/test_timeout_tty.sh). Why they are
# not provably non-interactive: `timeout` without --foreground puts itself and the
# check into a NEW process group, which is a BACKGROUND group of the caller's
# terminal, and the check's stdin would still be the caller's — so when a
# human runs this sweep from a terminal, a check's stdin WOULD BE that terminal (it is /dev/null now). A check
# that then touches it (a read, tcsetattr) makes the kernel signal the whole group;
# uutils timeout does not ignore those signals, is stopped with the check and never
# fires its timer, so the sweep hangs with no verdict. The check set is DATA
# (config/constitution_rules_sweep.tsv), so no per-runner argument can close this
# for future rows: the ignore is set before the timer instead.
run_check() {
    local kind="$1" runner="$2" args="$3" target rc cap
    LAST_OUT=""; LAST_PGID=""; REAP_PGID=""
    if [ "$kind" != "builtin" ]; then
        case "$runner" in
            /*) target="$runner" ;;
            *)  target="$ROOT/$runner" ;;
        esac
        if [ ! -f "$target" ]; then
            printf 'RUNNER-ABSENT %s\n' "$runner"
            LAST_OUT="RUNNER-ABSENT $runner"
            return 2
        fi
    fi
    # Output goes to a FILE, never through $(...): a grandchild that inherits a capture
    # pipe's write end and outlives the check would hold the read open until it dies
    # (footgun I7, docs/guides/shell_instrument_footguns.md). timeout(1) signals its own
    # group; --kill-after bounds the DIRECT child only: timeout returns as soon as that child
    # is gone, so a grandchild that ignores TERM can outlive it. timeout runs in the background
    # so its pid (= its own process-group id, it calls setpgid(0,0)) is known, and reap_group()
    # kills that group after a TIMEOUT verdict (guarded: pgid > 1 and not the sweep's own, §11.4.263).
    cap="$(mktemp "$CAPDIR/cap.XXXXXX")" || { LAST_OUT="BLIND capture file could not be created"; return 2; }
    if [ "$kind" = "builtin" ]; then
        # shellcheck disable=SC2086
        ( trap '' TTIN TTOU; trap - INT QUIT; CRA_REGISTRY="$REGISTRY" exec timeout --kill-after=5 "$TIMEOUT" bash "$LIB" "$runner" \
              --root "$ROOT" --exceptions "$EXCEPTIONS" --max-offenders "$MAX_OFFENDERS" ) >"$cap" 2>&1 </dev/null &
        LAST_PGID=$!
        wait "$LAST_PGID"; rc=$?; REAP_PGID="$LAST_PGID"; LAST_PGID=""
    else
        # shellcheck disable=SC2086
        ( trap '' TTIN TTOU; trap - INT QUIT; cd "$ROOT" && exec timeout --kill-after=5 "$TIMEOUT" bash "$target" $args ) >"$cap" 2>&1 </dev/null &
        LAST_PGID=$!
        wait "$LAST_PGID"; rc=$?; REAP_PGID="$LAST_PGID"; LAST_PGID=""
    fi
    LAST_OUT="$(cat -- "$cap")"
    rm -f -- "$cap"
    return "$rc"
}

# After a TIMEOUT verdict: kill what the timed-out check left behind in timeout's own process group
# (the group id is timeout's pid). Only a numeric id > 1 that is not the sweep's own group is ever
# signalled (§11.4.263: never pgid <= 1); an empty group is a harmless ESRCH. Prints a NOTE either way.
SELF_PGID="$(sed 's/^.*) //' "/proc/$$/stat" 2>/dev/null | cut -d' ' -f3)"
[ -n "$SELF_PGID" ] || SELF_PGID="$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ')"
reap_group() {
    local pg="${1:-}"
    case "$pg" in ''|*[!0-9]*) return 1 ;; esac
    [ "$pg" -gt 1 ] || return 1
    case "$SELF_PGID" in ''|*[!0-9]*) return 1 ;; esac
    [ "$pg" -ne "$SELF_PGID" ] || return 1
    [ "$pg" -ne "$$" ] || return 1
    kill -KILL -- "-$pg" 2>/dev/null || return 1
    return 0
}

# Map a check's exit status to a verdict. Deliberately explicit: any unexpected status is
# FAIL, never a silent PASS. `timeout`'s own 124 and its --kill-after 137 become TIMEOUT only
# in the loop, when the budget really elapsed (a gate's inner timeout also exits 124).
verdict_of() {
    local kind="$1" rc="$2"
    case "$rc" in
        0)   printf 'PASS' ;;
        1)   printf 'FAIL' ;;
        2)   printf 'BLIND' ;;
        3)   printf 'SKIP' ;;
        4)   if [ "$kind" = "builtin" ]; then printf 'BLIND'; else printf 'SKIP'; fi ;;
        *)   printf 'FAIL' ;;
    esac
}

# ── probe 1: the registry declares something, and declares it legally ───────
probe_registry() {
    [ -r "$REGISTRY" ] || { PROBE_FAIL="registry unreadable: $REGISTRY"; return 2; }
    local rows bad
    rows="$(awk -F'\t' '/^[[:space:]]*#/ || NF<4 {next} $1=="check_id" || $3=="kind" {next} {print}' "$REGISTRY")"
    if [ -z "$rows" ]; then
        PROBE_FAIL="registry declares zero checks — an empty check set is not a clean sweep"
        return 2
    fi
    bad="$(printf '%s\n' "$rows" | awk -F'\t' '$3!="gate" && $3!="builtin" {print $1" (kind "$3")"}')"
    if [ -n "$bad" ]; then
        PROBE_FAIL="registry rows with an unknown kind: $(printf '%s' "$bad" | tr '\n' ' ')"
        return 2
    fi
    return 0
}

# ── probe 2/3: the executor distinguishes PASS, FAIL and BLIND ──────────────
probe_executor() {
    local tmpd v rc
    tmpd="$(mktemp -d)" || { PROBE_FAIL="mktemp failed"; return 2; }
    printf '#!/usr/bin/env bash\nexit 0\n' > "$tmpd/zz_probe_pass.sh"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$tmpd/zz_probe_fail.sh"
    # All three probes go through the SAME executor the real checks use, so the
    # thing proved is the thing that runs.
    run_check gate "$tmpd/zz_probe_pass.sh" "" >/dev/null 2>&1; rc=$?
    v="$(verdict_of gate "$rc")"
    [ "$v" = "PASS" ] || { PROBE_FAIL="executor mapped a passing runner (rc=$rc) to $v"; rm -rf -- "${tmpd:?must be non-empty}"; return 2; }
    run_check gate "$tmpd/zz_probe_fail.sh" "" >/dev/null 2>&1; rc=$?
    v="$(verdict_of gate "$rc")"
    [ "$v" = "FAIL" ] || { PROBE_FAIL="executor mapped a failing runner (rc=$rc) to $v"; rm -rf -- "$tmpd"; return 2; }
    run_check gate "$tmpd/zz_absent_runner.sh" "" >/dev/null 2>&1; rc=$?
    v="$(verdict_of gate "$rc")"
    [ "$v" = "BLIND" ] || { PROBE_FAIL="an absent runner (rc=$rc) mapped to $v — absence must be BLIND"; rm -rf -- "$tmpd"; return 2; }
    rm -rf -- "$tmpd"
    return 0
}

CAPDIR="$(mktemp -d)" || { printf 'BLIND verify-all-constitution-rules — mktemp failed\n'; exit 2; }
[ -n "$CAPDIR" ] && [ -d "$CAPDIR" ] || { printf 'BLIND verify-all-constitution-rules — mktemp gave no directory\n'; exit 2; }
trap 'rm -rf -- "${CAPDIR:?}"' EXIT
# Ctrl-C / TERM: kill the running check's group (it is in its own group, so the terminal's SIGINT never
# reaches it), then exit 130; the EXIT trap removes the capture dir (round-2 GT-R2-4).
on_signal() {
    trap '' INT TERM
    reap_group "${LAST_PGID:-}" || true
    printf 'NOTE sweep interrupted: the running check group was killed\n' >&2
    exit 130
}
LAST_PGID=""   # never inherited from the environment: on_signal signals this group (GT-R3-2)
trap on_signal INT TERM

# the timing store: resolved + proven writable BEFORE any check runs.
# EXPLICIT file unwritable = BLIND (a requested instrument is dead). The DEFAULT store lives outside the
# audited tree; if it cannot be prepared (no state dir, read-only home) it is OFF with a visible NOTE and
# the verdict is unaffected — an unavailable convenience must not turn PASS into BLIND (§11.4.201(1)).
ZERO_COUNTS='checks=0|pass=0|fail=0|blind=0|skip=0|timeout=0|store_fail=0'
STORE_ON=0; STORE_NOTE=""
if [ "$TIMING_STORE" != "off" ]; then
    [ -r "$TIMING_LIB" ] || { printf 'BLIND verify-all-constitution-rules — timing library missing: %s\n' "$TIMING_LIB"; printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"; exit 2; }
    # shellcheck source=lib/gate_timing_store.sh
    . "$TIMING_LIB"
    if [ -n "$TIMING_STORE" ]; then
        if ! gts_probe "$TIMING_STORE"; then
            printf 'BLIND verify-all-constitution-rules — timing store not writable: %s (pass --timing-store off to disable explicitly)\n' "$TIMING_STORE"
            printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
            exit 2
        fi
        STORE_ON=1
    elif TIMING_STORE="$(gts_default_store "$ROOT")" && gts_probe "$TIMING_STORE"; then
        STORE_ON=1
    else
        STORE_NOTE="default per-user store unavailable (no usable state directory)"
        printf 'NOTE timing store off (%s); pass --timing-store FILE to require one\n' "$STORE_NOTE" >&2
    fi
fi

PROBE_FAIL=""
if ! probe_registry; then
    printf 'BLIND verify-all-constitution-rules — instrument probe 1 failed: %s\n' "$PROBE_FAIL"
    printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
    exit 2
fi
if ! probe_executor; then
    printf 'BLIND verify-all-constitution-rules — instrument probe 2/3 failed: %s\n' "$PROBE_FAIL"
    printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
    exit 2
fi

# ── run the declared checks ─────────────────────────────────────────────────
HEAD="$(git -C "$ROOT" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)"
n_pass=0; n_fail=0; n_blind=0; n_skip=0; n_checks=0; n_timeout=0; n_storefail=0
# ONE parse of the registry (awk, tab-split, empty fields kept) into a snapshot; the loop below reads that
# snapshot, never the registry, so the declared set and the run set cannot come from two parsers that
# disagree (round-2 GT-R2-1: awk keeps empty fields and an unterminated last line, bash `read` does not).
# OK rows carry the 7 columns; a row with an empty id/rule/kind/runner or fewer than 4 columns is a BAD
# row: it is run as a BLIND check, never skipped. Separator US (0x1f) is non-whitespace, so empty
# fields survive the read; a trailing "." column keeps the last field.
SNAP="$CAPDIR/registry.snap"
awk -F'\t' -v only="$ONLY" 'BEGIN{n=split(only,a,","); for(i=1;i<=n;i++) o[a[i]]=1; US=sprintf("%c",31)}
    /^[[:space:]]*#/ || /^[[:space:]]*$/ {next}
    $1=="check_id" || $3=="kind" {next}
    only!="" && $1!="" && !($1 in o) {next}
    NF<4 || $1=="" || $2=="" || $3=="" || $4=="" {
        r = (NF<4) ? "fewer than 4 columns" : ($1=="" ? "empty check_id" : ($2=="" ? "empty rule" : ($3=="" ? "empty kind" : "empty runner")))
        print "BAD" US NR US $1 US r; next }
    $3!="gate" && $3!="builtin" {next}
    {print "OK" US $1 US $2 US $3 US $4 US $5 US $6 US $7 US "."}' "$REGISTRY" > "$SNAP" 2>"$CAPDIR/awk.err" || : > "$CAPDIR/awk.failed"
declared="$(grep -c '' "$SNAP" 2>/dev/null)"
# a failed or killed awk (resource limit, full disk, read error) leaves a short snapshot that would agree with itself
[ ! -e "$CAPDIR/awk.failed" ] || declared=""
case "$declared" in
    ''|*[!0-9]*) declared="" ;;
esac
# every snapshot line must be a well-formed OK/BAD record; anything else (a broken awk) = not computable
if [ -n "$declared" ] && [ "$(LC_ALL=C grep -c -E "^(OK|BAD)$(printf '\037')" "$SNAP")" != "$declared" ]; then declared=""; fi
if [ -z "$declared" ]; then
    printf 'BLIND verify-all-constitution-rules — the declared check count could not be computed%s\n' "$([ ! -s "$CAPDIR/awk.err" ] || printf ' (awk: %s)' "$(head -c 200 "$CAPDIR/awk.err" | tr '\n' ' ')")"
    printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
    exit 2
fi
# the declared id set (BAD rows by line number), compared at the end with the ids that ran
DECL_IDS="$CAPDIR/declared.ids"; RAN_IDS="$CAPDIR/ran.ids"; : > "$RAN_IDS"
LC_ALL=C awk -F"$(printf '\037')" '$1=="OK"{print $2; next} {print "bad-line-" $2}' "$SNAP" | LC_ALL=C sort > "$DECL_IDS"
json_rows=""
LAST_OUT=""
# monotonic ms: /proc/uptime (CLOCK_BOOTTIME, 10 ms steps) so a wall-clock step cannot skew a duration;
# falls back to the wall clock where /proc is absent. Durations are clamped to >= 0.
now_ms() {
    local u
    if [ -r /proc/uptime ] && read -r u _ < /proc/uptime && [ -n "$u" ]; then
        printf '%s' "$(( 10#${u%.*} * 1000 + 10#${u#*.} * 10 ))"
    elif [ -n "${EPOCHREALTIME:-}" ]; then local t="${EPOCHREALTIME/[.,]/}"; printf '%s' "$((t / 1000))"
    else printf '%s' "$(( $(date +%s%N) / 1000000 ))"; fi
}

[ "$QUIET" -eq 1 ] || {
    printf 'verify-all-constitution-rules (§11.4.32) — root=%s head=%s\n' "$ROOT" "$HEAD"
    printf 'registry=%s\n' "$REGISTRY"
    printf '%-34s %-6s %s\n' 'CHECK' 'VERDICT' 'DETAIL'
    printf '%-34s %-6s %s\n' '----------------------------------' '------' '------'
}

while IFS=$(printf '\037') read -r tag id rule kind runner paired notes args _dot || [ -n "${tag:-}" ]; do
    # a record without the end marker was cut short: run it as a malformed row, never with partial fields
    if [ "$tag" = "OK" ] && [ "${_dot:-}" != "." ]; then tag="BAD"; id="$(grep -c '' "$RAN_IDS" 2>/dev/null || echo 0)"; rule=""; kind="snapshot record cut short"; fi
    if [ "$tag" = "BAD" ]; then
        # BAD record: id=line number, rule=the row's check_id (may be empty), kind=reason
        n_checks=$((n_checks + 1)); n_blind=$((n_blind + 1))
        printf 'bad-line-%s\n' "$id" >> "$RAN_IDS"
        bad_name="${rule:-line$id}"
        [ "$QUIET" -eq 1 ] || printf '%-34s %-6s %s\n' "$bad_name" "BLIND" "malformed registry row ($kind)"
        printf 'SWEEP|%s|BLIND|2|malformed registry row (%s)\n' "$bad_name" "$kind"
        continue
    fi
    printf '%s\n' "$id" >> "$RAN_IDS"
    [ "${args:--}" = "-" ] && args=""
    # @PRE_UPDATE_REF@ (see --pre-update-ref): substituted when an id was given, else the flag and its token are dropped
    case "$args" in
        *@PRE_UPDATE_REF@*)
            if [ -n "$PRE_UPDATE_REF" ]; then args="${args//@PRE_UPDATE_REF@/$PRE_UPDATE_REF}"
            else args="${args//--pre-update-ref @PRE_UPDATE_REF@/}"; fi ;;
    esac

    n_checks=$((n_checks + 1))
    t0_ms="$(now_ms)"
    run_check "$kind" "$runner" "$args"
    rc=$?
    wall_ms=$(( $(now_ms) - t0_ms )); [ "$wall_ms" -ge 0 ] || wall_ms=0
    verdict="$(verdict_of "$kind" "$rc")"
    # 124 = timeout(1) fired, 137 = it had to KILL the check: TIMEOUT only when the budget really
    # elapsed (200 ms clock slack); else it was the gate's own inner timeout / a real SIGKILL = FAIL.
    case "$rc" in 124|137) [ "$wall_ms" -lt $((TIMEOUT * 1000 - 200)) ] || verdict="TIMEOUT" ;; esac
    if [ "$verdict" = "TIMEOUT" ]; then
        if reap_group "$REAP_PGID"; then
            printf 'NOTE %s exceeded %ss (rc=%s): leftover processes of its group were killed\n' "$id" "$TIMEOUT" "$rc" >&2
        else
            printf 'NOTE %s exceeded %ss (rc=%s): its process group had no survivors (or could not be signalled safely)\n' "$id" "$TIMEOUT" "$rc" >&2
        fi
    fi
    detail="$(printf '%s\n' "$LAST_OUT" | grep -E '^(PASS|FAIL|BLIND|SKIP|RUNNER-ABSENT) ' | tail -1)"
    [ -n "$detail" ] || detail="rc=$rc"
    detail="$(printf '%s' "$detail" | cut -c1-150)"

    case "$verdict" in
        PASS)  n_pass=$((n_pass + 1)) ;;
        FAIL)  n_fail=$((n_fail + 1)) ;;
        BLIND) n_blind=$((n_blind + 1)) ;;
        SKIP)  n_skip=$((n_skip + 1)) ;;
        TIMEOUT) n_timeout=$((n_timeout + 1)) ;;
    esac
    if [ "$STORE_ON" -eq 1 ]; then
        if ! gts_append "$TIMING_STORE" "$id" "$kind" "$runner" "$(gts_tier "$ROOT" "$runner")" \
                "$verdict" "$rc" "$wall_ms" "$TIMEOUT" "$HEAD"; then
            n_storefail=$((n_storefail + 1))
            printf 'STORE-WRITE-FAILED|%s|%s\n' "$id" "$TIMING_STORE" >&2
        fi
    fi

    [ "$QUIET" -eq 1 ] || printf '%-34s %-6s %s\n' "$id" "$verdict" "$detail"
    printf 'SWEEP|%s|%s|%s|%s\n' "$id" "$verdict" "$rc" "$rule"
    # echo the check's own machine lines AND its directed FAIL entries verbatim —
    # §11.4.32(3) requires a FAIL naming the rule and the offending path, and the
    # sweep must not swallow it (§11.4.6: what a check said is part of the claim).
    printf '%s\n' "$LAST_OUT" | grep -E '^(AUDIT|AUDIT-CONFIG-ERROR|NOT-CHECKED|NOTE|FAIL:)' || true

    esc_detail="$(printf '%s' "$detail" | sed 's/\\/\\\\/g; s/"/\\"/g')"
    esc_rule="$(printf '%s' "$rule" | sed 's/"/\\"/g')"
    [ -z "$json_rows" ] || json_rows="$json_rows,"
    json_rows="$json_rows
    {\"id\":\"$id\",\"rule\":\"$esc_rule\",\"kind\":\"$kind\",\"verdict\":\"$verdict\",\"rc\":$rc,\"detail\":\"$esc_detail\"}"
done < "$SNAP"
# NOTE: the declared id set and the ids that ran are compared below; a loop that ended early or a check that
# consumed the snapshot leaves the sets different, which is BLIND.
MISMATCH=""
if [ "$n_checks" -ne "$declared" ]; then MISMATCH="count"
elif ! LC_ALL=C sort "$RAN_IDS" | cmp -s - "$DECL_IDS"; then MISMATCH="ids"; fi

# --only naming an undeclared check is a BLIND (a typo must not read as a pass)
if [ -n "$ONLY" ] && [ "$n_checks" -eq 0 ]; then
    printf 'BLIND verify-all-constitution-rules — --only %s matched no declared check\n' "$ONLY"
    printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
    exit 2
fi
if [ "$n_checks" -eq 0 ]; then
    printf 'BLIND verify-all-constitution-rules — no check ran; an empty run is not a clean sweep\n'
    printf 'SWEEP-RESULT|BLIND|%s\n' "$ZERO_COUNTS"
    exit 2
fi

if [ "$n_fail" -gt 0 ] || [ "$n_timeout" -gt 0 ]; then
    RESULT="FAIL"; rc_out=1
elif [ "$n_storefail" -gt 0 ]; then
    RESULT="BLIND"; rc_out=2   # the timing instrument lost records: never a PASS
elif [ "$n_blind" -gt 0 ] || [ -n "$MISMATCH" ]; then
    RESULT="BLIND"; rc_out=2   # fewer checks ran than the registry declares: BLIND whatever the counters say
elif [ "$n_skip" -gt 0 ]; then
    RESULT="PARTIAL-SKIP"; rc_out=4
elif [ "$n_pass" -ne "$n_checks" ]; then
    RESULT="BLIND"; rc_out=2   # PASS is affirmative: every check passed (the declared count was checked above)
else
    RESULT="PASS"; rc_out=0
fi

[ "$QUIET" -eq 1 ] || printf '\n'
printf 'SWEEP-RESULT|%s|checks=%d|pass=%d|fail=%d|blind=%d|skip=%d|timeout=%d|store_fail=%d\n' \
    "$RESULT" "$n_checks" "$n_pass" "$n_fail" "$n_blind" "$n_skip" "$n_timeout" "$n_storefail"

if [ -n "$JSON_OUT" ]; then
    {
        printf '{\n'
        printf '  "schema": "constitution.rules_sweep.v1",\n'
        printf '  "anchor": "11.4.32",\n'
        printf '  "root": "%s",\n' "$(printf '%s' "$ROOT" | sed 's/"/\\"/g')"
        printf '  "head": "%s",\n' "$HEAD"
        printf '  "registry": "%s",\n' "$(printf '%s' "$REGISTRY" | sed 's/"/\\"/g')"
        printf '  "result": "%s",\n' "$RESULT"
        printf '  "counts": {"checks": %d, "pass": %d, "fail": %d, "blind": %d, "skip": %d, "timeout": %d, "store_fail": %d},\n' \
            "$n_checks" "$n_pass" "$n_fail" "$n_blind" "$n_skip" "$n_timeout" "$n_storefail"
        printf '  "checks": [%s\n  ]\n' "$json_rows"
        printf '}\n'
    } > "$JSON_OUT" 2>/dev/null || printf 'WARN verify-all-constitution-rules — could not write %s\n' "$JSON_OUT" >&2
fi

case "$RESULT" in
    FAIL)
        [ "$n_timeout" -eq 0 ] || printf '\nTIMEOUT — %d check(s) exceeded %ss and were killed (never a PASS).\n' "$n_timeout" "$TIMEOUT"
        printf '\nFAIL — %d of %d check(s) failed. Per §11.4.32(4) each FAIL populates the\n' "$((n_fail + n_timeout))" "$n_checks"
        printf 'tracker as Status Reopened / Type Bug, and the new constitution HEAD MUST NOT be\n'
        printf 'treated as canonical until every one is resolved with positive evidence.\n' ;;
    BLIND)
        printf '\nBLIND — %d check(s) ran of %d declared (%d reported BLIND, %d lost timing record(s)%s). A BLIND is never a PASS:\n' "$n_checks" "$declared" "$n_blind" "$n_storefail" "$([ "$MISMATCH" != ids ] || printf ', the ids that ran differ from the declared ids')"
        printf 'fix the instrument (missing gate, unreadable input, failed probe) and re-run.\n' ;;
    PARTIAL-SKIP)
        printf '\nPARTIAL-SKIP — %d check(s) skipped for absent topology (nothing to inspect).\n' "$n_skip"
        printf 'This is a partial sweep, never a §11.4.32 PASS.\n' ;;
    PASS)
        printf '\nPASS — all %d declared check(s) ran and passed on %s.\n' "$n_checks" "$HEAD" ;;
esac

exit "$rc_out"

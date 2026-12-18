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
#     --timeout SECS      per-check timeout (default 900; the cascade family is
#                         the slow member — measured ~7.5 min on this tree)
#     --max-offenders N   offenders printed per built-in audit (default 25)
#     --json-out FILE     write the machine-readable verdict artifact
#     --list              print the declared check ids and exit
#     --quiet             suppress the human table (machine lines still print)
#     --help              this text
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Human:  one `<check-id>  <VERDICT>  <detail>` row per check + a RESULT line.
#   Machine:
#     SWEEP|<check_id>|<verdict>|<rc>|<rule>            one per check
#     SWEEP-RESULT|<verdict>|checks=<n>|pass=<n>|fail=<n>|blind=<n>|skip=<n>
#     plus the delegated gate's / built-in audit's own `AUDIT|…` lines, echoed
#     verbatim so nothing the check said is lost.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only against the audited tree. Probe fixtures live in mktemp and are
#   removed on exit. The only file written is --json-out when asked.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash 4+, coreutils (timeout/mktemp), git (for HEAD identity), awk.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS          every declared check passed
#   1 FAIL          at least one check FAILED (this is the §11.4.32(3) signal:
#                   the fails populate the tracker as Reopened/Bug)
#   2 BLIND         a check could not be run or an instrument probe failed —
#                   NEVER a pass; includes "registry empty" and "executor
#                   untrusted"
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
LIB="$SELF_DIR/lib/constitution_rule_audits.sh"

die_usage() { printf 'verify-all-constitution-rules: %s\n' "$*" >&2; exit 4; }

while [ $# -gt 0 ]; do
    case "$1" in
        --root)          [ $# -ge 2 ] || die_usage "--root needs a value"; ROOT="$2"; shift 2 ;;
        --registry)      [ $# -ge 2 ] || die_usage "--registry needs a value"; REGISTRY="$2"; shift 2 ;;
        --exceptions)    [ $# -ge 2 ] || die_usage "--exceptions needs a value"; EXCEPTIONS="$2"; shift 2 ;;
        --only)          [ $# -ge 2 ] || die_usage "--only needs a value"; ONLY="$2"; shift 2 ;;
        --timeout)       [ $# -ge 2 ] || die_usage "--timeout needs a value"; TIMEOUT="$2"; shift 2 ;;
        --max-offenders) [ $# -ge 2 ] || die_usage "--max-offenders needs a value"; MAX_OFFENDERS="$2"; shift 2 ;;
        --json-out)      [ $# -ge 2 ] || die_usage "--json-out needs a value"; JSON_OUT="$2"; shift 2 ;;
        --quiet)         QUIET=1; shift ;;
        --list)          LIST_ONLY=1; shift ;;
        --help|-h)       sed -n '2,90p' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
        *)               die_usage "unknown argument: $1" ;;
    esac
done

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
# Both `timeout` sites ignore SIGTTIN/SIGTTOU first, in the substitution that runs
# them (CON-314's mechanism class, tests/install/test_timeout_tty.sh). Why they are
# not provably non-interactive: `timeout` without --foreground puts itself and the
# check into a NEW process group, which is a BACKGROUND group of the caller's
# terminal, and a command substitution redirects stdout, never stdin — so when a
# human runs this sweep from a terminal, a check's stdin IS that terminal. A check
# that then touches it (a read, tcsetattr) makes the kernel signal the whole group;
# uutils timeout does not ignore those signals, is stopped with the check and never
# fires its timer, so the sweep hangs with no verdict. The check set is DATA
# (config/constitution_rules_sweep.tsv), so no per-runner argument can close this
# for future rows: the ignore is set before the timer instead.
run_check() {
    local kind="$1" runner="$2" args="$3" target out rc
    if [ "$kind" = "builtin" ]; then
        target="$LIB"
        # shellcheck disable=SC2086
        out="$(trap '' TTIN TTOU; CRA_REGISTRY="$REGISTRY" timeout "$TIMEOUT" bash "$target" "$runner" \
                 --root "$ROOT" --exceptions "$EXCEPTIONS" --max-offenders "$MAX_OFFENDERS" 2>&1)"
        rc=$?
    else
        case "$runner" in
            /*) target="$runner" ;;
            *)  target="$ROOT/$runner" ;;
        esac
        if [ ! -f "$target" ]; then
            printf 'RUNNER-ABSENT %s\n' "$runner"
            LAST_OUT="RUNNER-ABSENT $runner"
            return 2
        fi
        # shellcheck disable=SC2086
        out="$(trap '' TTIN TTOU; cd "$ROOT" && timeout "$TIMEOUT" bash "$target" $args 2>&1)"
        rc=$?
    fi
    LAST_OUT="$out"
    return "$rc"
}

# args_accepted <runner> <args>: true only when EVERY space-separated token of the
# registry `args` value is a case label of the runner script (`token)` or `a|token)`),
# the shape every gate here uses to parse its arguments. A token the runner never
# names is either prose pasted into the wrong column or an argument of another gate.
args_accepted() {
    local runner="$1" args="$2" target tok esc rc=0
    case "$runner" in /*) target="$runner" ;; *) target="$ROOT/$runner" ;; esac
    [ -f "$target" ] || return 0   # an absent runner is reported BLIND by run_check
    # Comment lines are dropped (a comment naming `gates)` is not an argument arm), each
    # token is escaped (never read as a regex) and the loop runs with globbing off.
    local code; code="$(grep -v '^[[:space:]]*#' "$target" 2>/dev/null)"
    set -f
    for tok in $args; do
        case "$tok" in *[\*\?\[]*) rc=1; break ;; esac   # a glob token would be expanded by the runner call
        esc="$(printf '%s' "$tok" | sed 's/[][\.*^$(){}?+|\/]/\\&/g')"
        printf '%s\n' "$code" | grep -Eq "(^|[[:space:]|(])${esc}[|)]" || { rc=1; break; }
    done
    set +f
    return "$rc"
}

# Map a check's exit status to a verdict. Deliberately explicit: `timeout`'s 124
# and any unexpected status are FAIL, never a silent PASS.
verdict_of() {
    local kind="$1" rc="$2"
    case "$rc" in
        0)   printf 'PASS' ;;
        1)   printf 'FAIL' ;;
        2)   printf 'BLIND' ;;
        3)   printf 'SKIP' ;;
        4)   if [ "$kind" = "builtin" ]; then printf 'BLIND'; else printf 'SKIP'; fi ;;
        124) printf 'FAIL' ;;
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

PROBE_FAIL=""
if ! probe_registry; then
    printf 'BLIND verify-all-constitution-rules — instrument probe 1 failed: %s\n' "$PROBE_FAIL"
    printf 'SWEEP-RESULT|BLIND|checks=0|pass=0|fail=0|blind=0|skip=0\n'
    exit 2
fi
if ! probe_executor; then
    printf 'BLIND verify-all-constitution-rules — instrument probe 2/3 failed: %s\n' "$PROBE_FAIL"
    printf 'SWEEP-RESULT|BLIND|checks=0|pass=0|fail=0|blind=0|skip=0\n'
    exit 2
fi

# ── run the declared checks ─────────────────────────────────────────────────
HEAD="$(git -C "$ROOT" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)"
n_pass=0; n_fail=0; n_blind=0; n_skip=0; n_checks=0
json_rows=""
LAST_OUT=""

[ "$QUIET" -eq 1 ] || {
    printf 'verify-all-constitution-rules (§11.4.32) — root=%s head=%s\n' "$ROOT" "$HEAD"
    printf 'registry=%s\n' "$REGISTRY"
    printf '%-34s %-6s %s\n' 'CHECK' 'VERDICT' 'DETAIL'
    printf '%-34s %-6s %s\n' '----------------------------------' '------' '------'
}

while IFS=$'\t' read -r id rule kind runner paired notes args; do
    case "${id:-}" in ''|'#'*) continue ;; esac
    [ "$id" = "check_id" ] && continue
    [ -n "${runner:-}" ] || continue
    case "$kind" in gate|builtin) ;; *) continue ;; esac
    if [ -n "$ONLY" ]; then
        case ",$ONLY," in *",$id,"*) ;; *) continue ;; esac
    fi
    [ "${args:--}" = "-" ] && args=""

    n_checks=$((n_checks + 1))
    # An `args` value the runner does not accept would make the gate exit on
    # "unknown argument" and check nothing (triage 2026-12-17: 24 rows). Refuse to
    # run such a row: BLIND, never a pass and never a mis-argumented execution.
    if [ "$kind" = "gate" ] && [ -n "$args" ] && ! args_accepted "$runner" "$args"; then
        LAST_OUT="BLIND registry row $id: args [$args] are not accepted by $runner (the args column holds runner arguments only; notes belong in column 6)"
        rc=2
    else
        run_check "$kind" "$runner" "$args"
        rc=$?
    fi
    verdict="$(verdict_of "$kind" "$rc")"
    detail="$(printf '%s\n' "$LAST_OUT" | grep -E '^(PASS|FAIL|BLIND|SKIP|RUNNER-ABSENT) ' | tail -1)"
    [ -n "$detail" ] || detail="rc=$rc"
    detail="$(printf '%s' "$detail" | cut -c1-150)"

    case "$verdict" in
        PASS)  n_pass=$((n_pass + 1)) ;;
        FAIL)  n_fail=$((n_fail + 1)) ;;
        BLIND) n_blind=$((n_blind + 1)) ;;
        SKIP)  n_skip=$((n_skip + 1)) ;;
    esac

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
done < "$REGISTRY"

# --only naming an undeclared check is a BLIND (a typo must not read as a pass)
if [ -n "$ONLY" ] && [ "$n_checks" -eq 0 ]; then
    printf 'BLIND verify-all-constitution-rules — --only %s matched no declared check\n' "$ONLY"
    printf 'SWEEP-RESULT|BLIND|checks=0|pass=0|fail=0|blind=0|skip=0\n'
    exit 2
fi
if [ "$n_checks" -eq 0 ]; then
    printf 'BLIND verify-all-constitution-rules — no check ran; an empty run is not a clean sweep\n'
    printf 'SWEEP-RESULT|BLIND|checks=0|pass=0|fail=0|blind=0|skip=0\n'
    exit 2
fi

if [ "$n_fail" -gt 0 ]; then
    RESULT="FAIL"; rc_out=1
elif [ "$n_blind" -gt 0 ]; then
    RESULT="BLIND"; rc_out=2
elif [ "$n_skip" -gt 0 ]; then
    RESULT="PARTIAL-SKIP"; rc_out=4
else
    RESULT="PASS"; rc_out=0
fi

[ "$QUIET" -eq 1 ] || printf '\n'
printf 'SWEEP-RESULT|%s|checks=%d|pass=%d|fail=%d|blind=%d|skip=%d\n' \
    "$RESULT" "$n_checks" "$n_pass" "$n_fail" "$n_blind" "$n_skip"

if [ -n "$JSON_OUT" ]; then
    {
        printf '{\n'
        printf '  "schema": "constitution.rules_sweep.v1",\n'
        printf '  "anchor": "11.4.32",\n'
        printf '  "root": "%s",\n' "$(printf '%s' "$ROOT" | sed 's/"/\\"/g')"
        printf '  "head": "%s",\n' "$HEAD"
        printf '  "registry": "%s",\n' "$(printf '%s' "$REGISTRY" | sed 's/"/\\"/g')"
        printf '  "result": "%s",\n' "$RESULT"
        printf '  "counts": {"checks": %d, "pass": %d, "fail": %d, "blind": %d, "skip": %d},\n' \
            "$n_checks" "$n_pass" "$n_fail" "$n_blind" "$n_skip"
        printf '  "checks": [%s\n  ]\n' "$json_rows"
        printf '}\n'
    } > "$JSON_OUT" 2>/dev/null || printf 'WARN verify-all-constitution-rules — could not write %s\n' "$JSON_OUT" >&2
fi

case "$RESULT" in
    FAIL)
        printf '\nFAIL — %d of %d check(s) failed. Per §11.4.32(4) each FAIL populates the\n' "$n_fail" "$n_checks"
        printf 'tracker as Status Reopened / Type Bug, and the new constitution HEAD MUST NOT be\n'
        printf 'treated as canonical until every one is resolved with positive evidence.\n' ;;
    BLIND)
        printf '\nBLIND — %d of %d check(s) could not be decided. A BLIND is never a PASS:\n' "$n_blind" "$n_checks"
        printf 'fix the instrument (missing gate, unreadable input, failed probe) and re-run.\n' ;;
    PARTIAL-SKIP)
        printf '\nPARTIAL-SKIP — %d check(s) skipped for absent topology (nothing to inspect).\n' "$n_skip"
        printf 'This is a partial sweep, never a §11.4.32 PASS.\n' ;;
    PASS)
        printf '\nPASS — all %d declared check(s) ran and passed on %s.\n' "$n_checks" "$HEAD" ;;
esac

exit "$rc_out"

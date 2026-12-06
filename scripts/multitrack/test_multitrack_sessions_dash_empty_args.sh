#!/bin/sh
# =============================================================================
# test_multitrack_sessions_dash_empty_args.sh — CON-071 regression guard.
# -----------------------------------------------------------------------------
# Purpose:
#   Prove that multitrack_sessions.sh prints its intended diagnostic (usage /
#   "missing <arg>") instead of dying silently when it is invoked with an EMPTY
#   positional-parameter list under a POSIX shell whose failed `shift` is a
#   FATAL special-builtin error (dash, /bin/sh on Debian/Ubuntu).
#
#   The pre-fix code used `shift 2>/dev/null || true`. Two distinct facts:
#     (a) `shift 2>/dev/null` is `shift 1` — the `2` binds to the redirection,
#         not to shift's operand. Verified empirically in dash AND bash
#         (`set -- A B C; shift 2>/dev/null; echo "$*"` -> "B C").
#     (b) `|| true` CANNOT rescue a failed `shift` in dash: `shift` is a POSIX
#         SPECIAL BUILTIN, so a non-interactive shell EXITS on its error before
#         the `||` list is ever evaluated (`{ shift 2>/dev/null; } || true`
#         dies too). Only a `$#` guard can prevent the error.
#   Combined: `multitrack_sessions.sh` with no arguments printed NOTHING and
#   exited 2, and `spawn` / `drive` / `resume` with no operand did the same,
#   because each of those functions ran `shift` with $# == 0.
#
# Usage:
#   sh scripts/multitrack/test_multitrack_sessions_dash_empty_args.sh
#   Exit 0 = all legs PASS, 1 = a leg FAILED. A self-check leg asserts the
#   `shift`-is-fatal-for-empty-lists premise of the shell under test, so the
#   suite is SKIPPED (exit 77) rather than silently vacuous on a shell where
#   the premise does not hold.
#
# Inputs:
#   MT_SESSIONS — override the script under test (used by the paired mutation
#   leg, which points this suite at a mutated copy).
#
# Outputs:
#   Human-readable PASS/FAIL lines plus a final "PASS=<n> FAIL=<n> SKIP=<n>".
#
# Side-effects:
#   None outside a private mktemp work directory, removed on exit.
#
# Dependencies:
#   POSIX sh, mktemp, sed, grep.
#
# Cross-references:
#   scripts/multitrack/multitrack_sessions.sh (the subject),
#   docs/scripts/multitrack_sessions.md (§11.4.18 companion guide),
#   ATM item CON-071.
# Last verified: 2026-12-06
# =============================================================================
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
SUBJECT="${MT_SESSIONS:-$HERE/multitrack_sessions.sh}"
SHELL_UNDER_TEST="${MT_SHELL:-sh}"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mts_emptyargs.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT INT TERM

PASS=0
FAIL=0
SKIP=0

pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$*"; }
skip() { SKIP=$((SKIP + 1)); printf 'SKIP: %s\n' "$*"; }

# ---------------------------------------------------------------------------
# Premise self-check: on THIS shell, does `shift` with $# == 0 kill the shell
# even behind `|| true`? If not, the suite proves nothing here and must SKIP.
# ---------------------------------------------------------------------------
premise_shift_fatal() {
    "$SHELL_UNDER_TEST" -c 'f() { shift 2>/dev/null || true; echo reached; }; f' \
        >/dev/null 2>&1
    # rc != 0 means the shell aborted before echoing "reached".
    [ $? -ne 0 ]
}

# run_case <description> <expected-substring> <expected-rc> <args...>
run_case() {
    _desc="$1"; _needle="$2"; _want_rc="$3"; shift 3
    "$SHELL_UNDER_TEST" "$SUBJECT" "$@" >"$WORK/out" 2>"$WORK/err"
    _rc=$?
    if [ "$_rc" != "$_want_rc" ]; then
        fail "$_desc: expected rc=$_want_rc, got rc=$_rc (stdout+stderr: $(tr '\n' '|' <"$WORK/out")$(tr '\n' '|' <"$WORK/err"))"
        return 1
    fi
    if ! grep -qF -- "$_needle" "$WORK/out" "$WORK/err" 2>/dev/null; then
        fail "$_desc: no '$_needle' in output (stdout+stderr: $(tr '\n' '|' <"$WORK/out")$(tr '\n' '|' <"$WORK/err"))"
        return 1
    fi
    pass "$_desc (rc=$_rc, contains '$_needle')"
    return 0
}

if [ ! -f "$SUBJECT" ]; then
    printf 'FAIL: subject not found: %s\n' "$SUBJECT"
    printf 'PASS=0 FAIL=1 SKIP=0\n'
    exit 1
fi

if ! premise_shift_fatal; then
    skip "premise: $SHELL_UNDER_TEST does not abort on an empty-list failed shift"
else
    pass "premise: $SHELL_UNDER_TEST aborts on an empty-list failed shift (CON-071 shape is live)"

    # (1) no arguments at all -> usage on stderr, rc 2 (NOT a silent death).
    run_case "no arguments prints usage" "usage: multitrack_sessions.sh" 2
    # (2) bare `spawn` -> the intended missing-argument diagnostic.
    run_case "bare spawn reports the missing track alias" "spawn: missing <track-alias>" 2 spawn
    # (3) bare `drive` -> the intended missing-session diagnostic.
    run_case "bare drive reports the missing session id" "missing <session_id>" 2 drive
    # (4) bare `resume` -> the intended missing-session diagnostic.
    run_case "bare resume reports the missing session id" "missing <session_id>" 2 resume
    # (5) -h prints usage, rc 0 (the "$cmd non-empty -> return 0" branch).
    run_case "-h prints usage" "usage: multitrack_sessions.sh" 0 -h
fi

# ---------------------------------------------------------------------------
# Paired §1.1 mutation: reintroduce the pre-fix `shift 2>/dev/null || true`
# in the mutated copy and prove THIS suite goes RED on it (the test can fail).
# ---------------------------------------------------------------------------
MUT="$WORK/mutated.sh"
if sed -e 's/^\( *\)_cmd="${1:-}"; if \[ \$# -gt 0 \]; then shift; fi/\1_cmd="${1:-}"; shift 2>\/dev\/null || true/' \
       -e 's/^\( *\)_alias_track="${1:-}"; if \[ \$# -gt 0 \]; then shift; fi/\1_alias_track="${1:-}"; shift 2>\/dev\/null || true/' \
       -e 's/^\( *\)_sid="${1:-}"; if \[ \$# -gt 0 \]; then shift; fi/\1_sid="${1:-}"; shift 2>\/dev\/null || true/' \
       "$SUBJECT" >"$MUT" 2>/dev/null &&
   ! cmp -s "$SUBJECT" "$MUT"; then
    MT_SESSIONS="$MUT" "$SHELL_UNDER_TEST" "$0" >"$WORK/mut.out" 2>&1
    _mrc=$?
    if [ "$_mrc" -eq 0 ]; then
        fail "mutation: restoring the pre-fix fixless shift left this suite GREEN (guard cannot catch CON-071)"
    else
        pass "mutation: restoring the pre-fix shift makes this suite RED (rc=$_mrc) — the guard bites"
    fi
else
    skip "mutation: could not build the pre-fix mutated copy (subject shape changed?)"
fi

printf 'MTS_SESSIONS=%s SHELL=%s\n' "$SUBJECT" "$SHELL_UNDER_TEST"
printf 'PASS=%d FAIL=%d SKIP=%d\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ] || exit 1
exit 0

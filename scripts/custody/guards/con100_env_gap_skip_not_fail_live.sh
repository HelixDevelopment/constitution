#!/usr/bin/env bash
# scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh
#
# Purpose : LIVE regression guard for CON-100 — `scripts/fastcycle/tests/
#           test_host_attribute_red.sh` FAILED on a host where the `btrfs` binary
#           is not installed. The attribute needle cannot run there, so the test
#           was reporting a MISSING INSTRUMENT as a product defect: three FAIL
#           lines reading `btrfs_binary_unavailable`, SUMMARY `pass=1 fail=3`,
#           exit 1. The fix classifies that shape as an ENVIRONMENT GAP and ends
#           the run with the runner's SKIP status (exit 77, last line
#           `SKIP reason=hardware_not_present`).
#
#           The defect is a property of a REAL test process on a REAL host, so
#           this guard OBSERVES that: it runs the DEPLOYED artifact as a real
#           bash process and reads that process's exit status and its own verdict
#           lines. Nothing here is inferred from the source text — the same bytes
#           read as an ordinary `bad "..."` call either way, and only a live run
#           says whether the run ended as a FAIL or as a SKIP.
#
#           The deployed test resolves its support tree from its own location
#           (`FC_ROOT/../../..`), so this guard lays out a station: the artifact
#           BYTE-IDENTICALLY (sha256 verified) under
#           <station>/scripts/fastcycle/tests/ beside the repository's own
#           `scripts/fastcycle/` tree (host/, lib/, tests/lib/ and the needles it
#           needs). The support tree is a dependency, not the subject.
#
# Usage   : con100_env_gap_skip_not_fail_live.sh [--artifact <path>]
#           --artifact   the test under test. Default: the repository's own
#                        scripts/fastcycle/tests/test_host_attribute_red.sh. The
#                        CON-100 custody pair points this at the artifact the live
#                        deployment target installed, so the guard runs the
#                        DEPLOYED bytes, never the working tree.
#
# Inputs  : the artifact file; the repository's `scripts/fastcycle/` tree; a host
#           on which `btrfs` is NOT installed and the needle volume is not btrfs
#           (the precondition of the defect — see the refusal in preflight).
# Outputs : one PASS/FAIL line per assertion plus a `VERDICT:` line, and the
#           captured run output on failure. Every verdict-bearing line carries
#           its own assertion id so the harness can compare verdict signatures
#           across iterations (§11.4.50).
# Exit    : 0 the deployed test skipped the env gap instead of failing it |
#           1 it still failed the env gap (the defect) | 2 environment/usage
#           error (artifact absent, support tree absent, or the host HAS a
#           working btrfs binary, in which case the gap cannot be observed here
#           and a PASS would be a bluff — the guard refuses rather than lie).
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete). The station
#           is the test's REPO_ROOT, so the test's own scratch writes stay in it.
# Deps    : bash, sha256sum, mktemp, grep, sed, tail; the host's `btrfs` MUST be
#           absent.
# Cross-refs: CON-100; the subject scripts/fastcycle/tests/
#           test_host_attribute_red.sh; scripts/custody/probes/
#           live_artifact_probe.sh and scripts/custody/probes/live_items.tsv (the
#           live target driver and its per-item DATA row); §11.4.69 (closed
#           reason-code set, `hardware_not_present`), §11.4.3 (SKIP-with-reason),
#           §11.4.115(F), §11.4.50, §11.4.201, §11.4.289(D), §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the support tree this repository declares.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/tests/test_host_attribute_red.sh}"
SUPPORT="${REPO}/scripts/fastcycle"
SKIP_REASON_EXPECTED="hardware_not_present"
SKIP_EXIT=77

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -d "$SUPPORT" ]  || { echo "VERDICT: FAIL the support tree is absent: $SUPPORT"; exit 2; }

# ── Precondition: the defect exists only where the needle's instrument is ABSENT.
# A host that HAS a working btrfs binary would make the pre-fix artifact pass for
# a different reason, so a PASS here would prove nothing (§11.4.201(1)/(4)).
if command -v btrfs >/dev/null 2>&1; then
    echo "VERDICT: ENV-GAP-ABSENT this host has a working btrfs binary ($(command -v btrfs)), so the CON-100 defect cannot be observed here — refusing rather than reporting a PASS about a gap that is not present"
    exit 2
fi

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
[ -r "$SAFE_RM" ] && . "$SAFE_RM"
safe_rm_rf() {
    if command -v _safe_rm_rf >/dev/null 2>&1; then _safe_rm_rf "$@"; return $?; fi
    if [ $# -gt 0 ] && [ -n "${1:-}" ] && [ "$1" != "/" ]; then rm -rf -- "${1:?}"; return $?; fi
    return 2
}

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con100-live.XXXXXX")" || {
    echo "VERDICT: FAIL cannot create a station under ${TMPDIR:-/tmp}"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT INT TERM

mkdir -p "$STATION/scripts/fastcycle/tests"
# Only the DEPENDENCY subtrees travel: the `scripts/fastcycle` tree also holds
# test fixtures that include a DELIBERATELY broken symlink (the dangling-link
# fixture), and a byte-copy of it cannot complete. The subject is the test; the
# libraries and the needle programs are what it must be able to resolve.
for sub in host lib tests/lib; do
    [ -d "$SUPPORT/$sub" ] || { echo "VERDICT: FAIL the support subtree $sub is absent under $SUPPORT"; exit 2; }
    mkdir -p "$STATION/scripts/fastcycle/$(dirname "$sub")"
    cp -a "$SUPPORT/$sub" "$STATION/scripts/fastcycle/$sub" || {
        echo "VERDICT: FAIL could not lay out the support subtree $sub in the station"; exit 2; }
done
DEPLOYED="$STATION/scripts/fastcycle/tests/test_host_attribute_red.sh"
cp -- "$ARTIFACT" "$DEPLOYED" || {
    echo "VERDICT: FAIL could not deploy the artifact into the station"; exit 2; }

SRC_SHA="$(sha256sum "$ARTIFACT" | awk '{print $1}')"
DST_SHA="$(sha256sum "$DEPLOYED" | awk '{print $1}')"
RUNLOG="$STATION/run.log"

( cd "$STATION" && timeout 600 bash "$DEPLOYED" ) >"$RUNLOG" 2>&1
RUN_EXIT=$?

FAILS=0
ok()  { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

# A1 — the deployed bytes are the bytes under test (§11.4.115(F) fingerprint).
if [ "$SRC_SHA" = "$DST_SHA" ] && [ -n "$SRC_SHA" ]; then
    ok "A1 deployed artifact is byte-identical (sha256=$SRC_SHA)"
else
    bad "A1 deployed artifact differs from the artifact under test (src=$SRC_SHA deployed=$DST_SHA)"
fi

SUMMARY_LINE="$(grep -E '^SUMMARY ' "$RUNLOG" | tail -1)"
PASS_COUNT="$(grep -cE '^PASS:' "$RUNLOG")"
FAIL_COUNT="$(grep -cE '^FAIL:' "$RUNLOG")"

# A2 — positive needle: the test really EXECUTED its assertions in the station.
# A run that never got that far cannot say anything about the env gap.
if [ -n "$SUMMARY_LINE" ] && [ "$PASS_COUNT" -ge 1 ]; then
    ok "A2 the deployed test executed its assertions ($SUMMARY_LINE; pass_lines=$PASS_COUNT)"
else
    bad "A2 the deployed test did not execute its assertions (summary='${SUMMARY_LINE:-none}' pass_lines=$PASS_COUNT)"
fi

# A3 — the defect itself: no assertion may FAIL because the instrument is missing.
if [ "$FAIL_COUNT" -eq 0 ]; then
    ok "A3 no assertion failed on this host (fail_lines=$FAIL_COUNT)"
else
    bad "A3 $FAIL_COUNT assertion(s) failed on a host whose only problem is a MISSING INSTRUMENT"
    grep -E '^FAIL:' "$RUNLOG" | head -3 | sed 's/^/      /'
fi

# A4 — and the run must END as an honest SKIP with a code from the closed §11.4.69
# set, never as a success and never as a bare failure.
LAST_LINE="$(grep -vE '^[[:space:]]*$' "$RUNLOG" | tail -1)"
if [ "$RUN_EXIT" -eq "$SKIP_EXIT" ] && [ "$LAST_LINE" = "SKIP reason=${SKIP_REASON_EXPECTED}" ]; then
    ok "A4 the run ended as SKIP reason=${SKIP_REASON_EXPECTED} (exit=$RUN_EXIT)"
else
    bad "A4 the run did not end as an env-gap SKIP (exit=$RUN_EXIT last_line='$LAST_LINE' expected_exit=$SKIP_EXIT expected_line='SKIP reason=${SKIP_REASON_EXPECTED}')"
fi

# A5 — negative control: the classifier is not blanket. The test's own self-check
# asserts that a REAL needle mismatch is still FAILED, not skipped; if that
# assertion did not run or did not pass, a PASS in A3/A4 would be worthless.
if grep -qE '^PASS: self-check: env-gap SKIP classifier .*refuses a real needle mismatch' "$RUNLOG"; then
    ok "A5 control needle: the same classifier still FAILS a real needle mismatch (self-check PASSed)"
else
    bad "A5 control needle absent: the env-gap classifier has no proof that it refuses a real mismatch, so A3/A4 are unproven"
fi

if [ "$FAILS" -eq 0 ]; then
    echo "VERDICT: PASS the deployed test skips the missing btrfs instrument (exit=$RUN_EXIT, ${SUMMARY_LINE:-no-summary})"
    exit 0
fi
echo "VERDICT: FAIL $FAILS of 5 assertions failed (artifact sha256=$SRC_SHA run_exit=$RUN_EXIT)"
exit 1

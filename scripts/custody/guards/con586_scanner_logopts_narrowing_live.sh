#!/usr/bin/env bash
# scripts/custody/guards/con586_scanner_logopts_narrowing_live.sh
#
# Purpose : LIVE regression guard for CON-586 — scripts/gitleaks/gitleaks_run_scan.sh ("S") accepted a caller
#           `-- --log-opts "<value>"` that narrows what git reads, and placed its own
#           forced options after the caller's `--` (where git reads them as paths)
#           or failed to refuse white space in the value: the secret in history was
#           never read and the run reported CLEAN (rc 0) — a false PASS.
#
#           The defect is a property of a REAL scan of a REAL git repository with
#           the real pinned gitleaks, not of the script text, so the guard
#           EXECUTES the deployed artifact (scripts/gitleaks/gitleaks_run_scan.sh
#           "S") as a real bash process against throwaway repositories and reads
#           its exit status (0 clean, 1 finding, 2 refused, 3 inconclusive).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             L0  accept-direction needle: a repository with no secret -> rc 0;
#             L1  positive needle: the secret in history is FOUND by the default
#                 scan and by an explicit `-- --log-opts --all` (rc 1).
#           Observation (load-bearing): L2a-L2e pass a --log-opts value that NARROWS
#             what git reads (an impossible --since date, --max-count=1, --author,
#             HEAD only, a value with white space and a `--` that smuggles a second
#             option) on a repository whose history holds the secret. The deployed
#             scan must NOT exit 0 (fixed: exit 2, the value is refused). Pre-fix
#             the value was passed to git, the forced options landed after it, and
#             the run said rc 0. L3 re-runs one L2 case (determinism).
#
# Usage   : con586_scanner_logopts_narrowing_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes.
#
# Inputs  : the artifact file; the real gitleaks on PATH or $GITLEAKS; git,
#           python3, timeout, mktemp, sha256sum; scripts/custody/guards/lib/
#           scanner_s_live.sh; scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus CASES and VERDICT lines.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (artifact absent, a prerequisite or the real
#           gitleaks missing — a PASS would be a bluff, §11.4.3).
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287). The artifact is never written.
# Deps    : bash, git, python3, timeout, mktemp, sha256sum, gitleaks.
# Cross-refs: CON-586 (PR #19 review F4; fixed in fb57b414, so `fb57b414^` is the artifact this
#           guard never passed); tests/security/test_scanner_cluster.sh cases C1, C2.
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (live target driver and
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.289(D), §11.4.292,
#           §11.4.273 / §11.4.201(7)(b), §11.4.201(1).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251): $CUSTODY_GUARD_REPO wins, then
# `git rev-parse --show-toplevel` of this guard, then the guard's relative fallback.
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/gitleaks/gitleaks_run_scan.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
# shellcheck source=lib/scanner_s_live.sh
. "${HERE}/lib/scanner_s_live.sh" || { echo "VERDICT: FAIL cannot load the shared scanner harness"; exit 2; }
ss_init 'con586' || exit 2

tmpd="${SS_STATION}/r"; mkdir -p "$tmpd"

# L0 accept-direction needle: a clean repository, the default scan completes clean.
ss_base "$tmpd/clean"
ss_scan "$tmpd/clean"
ss_want "L0: control needle -- a repository with no secret: a clean scan" 0

# L1 positive needle: the secret is in history (a commit that is NOT the newest) and
# the DEFAULT scan finds it.
ss_histsec "$tmpd/hist" && git -C "$tmpd/hist" tag v1 && git -C "$tmpd/hist" branch side
SEC1="$SS_SEC"
ss_scan "$tmpd/hist"
ss_want "L1: positive needle -- the default scan finds the secret in history" 1
ss_scan "$tmpd/hist" -- --log-opts --all
ss_want "L1b: the explicit --log-opts --all scan still finds it" 1

# ── L2: the defect — a log option that narrows what git reads must never read clean ──
# Each value changes WHAT the scan reads (an impossible date, a result-count cap,
# white space that smuggles a second option, a single branch, HEAD only) while the
# secret sits in history. The deployed scan must not say clean (fixed: exit 2, the
# value is refused; pre-fix it was handed to git and the run said rc 0).
narrow_case() {  # narrow_case <label> <value>
    ss_scan "$tmpd/hist" -- --log-opts "$2"
    if [ "$SS_RC" = 0 ]; then
        ss_bad "$1: --log-opts [$2] read CLEAN (rc 0) on a repository whose history holds the secret" \
               "a narrowing option that turns a finding into a clean verdict is the CON-586 false PASS"
    else
        ss_want "$1: --log-opts [$2] is refused or never reads clean" 2 1 3
    fi
}
narrow_case "L2a" "--all --since=2999-01-01"
narrow_case "L2b" "--all --max-count=1"
narrow_case "L2c" "--all --author=nobody-matches-this"
narrow_case "L2d" "HEAD"
narrow_case "L2e" "--all  --  x"

# ── L3: determinism of one L2 verdict (§11.4.50) ────────────────────────────
ss_scan "$tmpd/hist" -- --log-opts "--all --since=2999-01-01"; a="$SS_RC"
ss_scan "$tmpd/hist" -- --log-opts "--all --since=2999-01-01"
if [ "$SS_RC" = "$a" ]; then ss_ok "L3: determinism -- the L2a verdict is identical on a second run (rc ${SS_RC})"
else ss_bad "L3: the L2a verdict changed between two runs (rc ${a} then ${SS_RC}), so neither is evidence"; fi

ss_finish

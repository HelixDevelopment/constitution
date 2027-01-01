#!/usr/bin/env bash
# scripts/custody/guards/con589_scanner_config_single_source_live.sh
#
# Purpose : LIVE regression guard for CON-589 — scripts/gitleaks/gitleaks_run_scan.sh ("S") ran its attribute self-check
#           with gitleaks' DEFAULT configuration while the real scan used
#           GITLEAKS_CONFIG, and a GITLEAKS_CONFIG naming a missing file was
#           dropped without a word and the scan fell back to the default rules: the
#           configuration the caller named was not the configuration applied.
#
#           The defect is a property of a REAL scan of a REAL git repository with
#           the real pinned gitleaks, not of the script text, so the guard
#           EXECUTES the deployed artifact (scripts/gitleaks/gitleaks_run_scan.sh
#           "S") as a real bash process against throwaway repositories and reads
#           its exit status (0 clean, 1 finding, 2 refused, 3 inconclusive).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             L0  accept-direction needle: no config variable, no secret -> rc 0;
#             L1  positive needle: the secret in history is FOUND with no config
#                 variable (rc 1).
#           Observation (load-bearing): L2a GITLEAKS_CONFIG names a file that does
#             not exist -> the deployed scan must REFUSE (rc 2) and not fall back to
#             the default rules; L2b GITLEAKS_CONFIG names a real config that has no
#             rule for the secret -> the scan must not read CLEAN (rc != 0). Pre-fix
#             the self-check ignored GITLEAKS_CONFIG and a missing file was silently
#             dropped. L3 re-runs L2a (determinism).
#
# Usage   : con589_scanner_config_single_source_live.sh [--artifact <path>]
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
# Cross-refs: CON-589 (PR #19 review item 7; fixed in fb57b414, so `fb57b414^` is the
#           artifact this guard never passed); tests/security/test_scanner_cluster.sh D1-D6.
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
ss_init 'con589' || exit 2

tmpd="${SS_STATION}/r"; mkdir -p "$tmpd"

# L0 accept-direction needle: no config variable, no secret -> clean.
ss_base "$tmpd/clean"
ss_scan "$tmpd/clean"
ss_want "L0: control needle -- no GITLEAKS_CONFIG, no secret: a clean scan" 0

# L1 positive needle: the secret in history is found with no config variable.
ss_histsec "$tmpd/hist"
ss_scan "$tmpd/hist"
ss_want "L1: positive needle -- no GITLEAKS_CONFIG, the secret in history is found" 1

# ── L2: the defect — the scan's configuration must be the one the caller named ──
# L2a: GITLEAKS_CONFIG names a file that does not exist. Fixed: exit 2 (refused, the
# scanner never ran). Pre-fix the variable was silently dropped, the scan fell back
# to the default rules and ran (rc 1 here): the caller believed one configuration
# was applied and another was.
ss_scan "$tmpd/hist" GITLEAKS_CONFIG="${SS_STATION}/no/such/gitleaks.toml"
ss_want "L2a: GITLEAKS_CONFIG naming a missing file is refused, the scan does not fall back silently" 2

# L2b: GITLEAKS_CONFIG names a real config that has NO rule for the secret. The self-
# check and the real run must both use it, so the scan cannot pass clean about a
# secret its configuration is blind to: fixed refuses (exit 2) or calls it
# inconclusive (exit 3); pre-fix the self-check ran with the default rules, saw its
# needles, and the real run with the caller's config said rc 0.
printf '[extend]\nuseDefault = false\n\n[[rules]]\nid = "custody-never-matches"\ndescription = "a rule that matches nothing"\nregex = "custody_no_such_token_zzzzzz"\n' >"${SS_STATION}/blind.toml"
ss_scan "$tmpd/hist" GITLEAKS_CONFIG="${SS_STATION}/blind.toml"
if [ "$SS_RC" = 0 ]; then
    ss_bad "L2b: a GITLEAKS_CONFIG that cannot see the secret read CLEAN (rc 0) about a repository whose history holds it" \
           "the self-check and the real run did not use the same configuration: the CON-589 false PASS"
else
    ss_want "L2b: a config blind to the secret never reads clean" 1 2 3
fi

# ── L3: determinism of the L2a verdict (§11.4.50) ───────────────────────────
a="$SS_RC"
ss_scan "$tmpd/hist" GITLEAKS_CONFIG="${SS_STATION}/no/such/gitleaks.toml"; b="$SS_RC"
ss_scan "$tmpd/hist" GITLEAKS_CONFIG="${SS_STATION}/no/such/gitleaks.toml"
if [ "$SS_RC" = "$b" ]; then ss_ok "L3: determinism -- the L2a verdict is identical on a second run (rc ${SS_RC})"
else ss_bad "L3: the L2a verdict changed between two runs (rc ${b} then ${SS_RC}), so neither is evidence"; fi

ss_finish

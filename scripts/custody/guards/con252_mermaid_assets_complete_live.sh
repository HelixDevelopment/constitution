#!/usr/bin/env bash
# scripts/custody/guards/con252_mermaid_assets_complete_live.sh
#
# Purpose : LIVE regression guard for CON-252 — every mermaid block of the SPECKIT004 document has a non-degenerate rendered image (mmd-08 and mmd-09 were missing).
#           The defect is a property of the deployed document bytes, so the guard
#           hands the artifact to the repository's real docs-lane check
#           (docs/qa/docs_lane_2026_12_06/check.sh, the con252-* assertions) on a
#           station and reads that check's own assertion lines. The guard
#           itself runs on the host and reads document bytes; CON-252 is a Bug,
#           so the custody pair is recorded in the RUNTIME class through the live
#           target, which deploys the directory and runs this guard against it
#           (§11.4.226(1), record_custody_pairs.sh --evidence-class runtime).
# Usage   : con252_mermaid_assets_complete_live.sh [--artifact <path>]
#           --artifact  the file (or directory) under test; default: this repository's
#                       docs/optimization/.mermaid_assets.
# Inputs  : the artifact; the repository's docs-lane check and safe_rm.sh
#           (resolved through guard_paths.sh, $CUSTODY_GUARD_REPO first).
# Outputs : PASS/FAIL lines plus a final VERDICT: line.
# Exit    : 0 pass | 1 an assertion failed | 2 unusable input.
# Side-effects: one mktemp station, removed through safe_rm_rf (§11.4.287).
# Deps    : bash, grep, cp, mktemp; scripts/custody/guards/lib/docs_lane_item.sh.
# Cross-refs: CON-252; docs/qa/docs_lane_2026_12_06/check.sh;
#           docs/scripts/con252_mermaid_assets_complete_live.md (§11.4.18 guide); §11.4.115(F),
#           §11.4.50, §11.4.273.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh)"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved"; exit 2; }
# shellcheck disable=SC1091
. "${REPO}/scripts/custody/guards/lib/docs_lane_item.sh" || { echo "VERDICT: FAIL cannot load docs_lane_item.sh"; exit 2; }
ARTIFACT="${REPO}/docs/optimization/.mermaid_assets"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

docs_lane_item_run CON-252 docs/optimization/.mermaid_assets con252- 3 "$ARTIFACT" "$REPO" docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md
exit $?

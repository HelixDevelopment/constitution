#!/usr/bin/env bash
# scripts/custody/guards/con585_scanner_noncommit_ref_live.sh
#
# Purpose : LIVE regression guard for CON-585 — scripts/gitleaks/gitleaks_run_scan.sh ("S") skipped a ref that points
#           straight at a blob or a tree (a lightweight tag at a blob, a tag at a
#           tree, an annotated tag at a blob): `git log -p --all` never prints them,
#           so a secret held ONLY behind such a ref was never scanned and the run
#           reported CLEAN (rc 0) — a false PASS about history it did not read.
#
#           The defect is a property of a REAL scan of a REAL git repository with
#           the real pinned gitleaks, not of the script text, so the guard
#           EXECUTES the deployed artifact (scripts/gitleaks/gitleaks_run_scan.sh
#           "S") as a real bash process against throwaway repositories and reads
#           its exit status (0 clean, 1 finding, 2 refused, 3 inconclusive).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  precondition: `git log -p --all` does not show a secret that only
#                 a tag at a blob holds (else the defect cases prove nothing);
#             L0  accept-direction needle: ordinary commit tags, no secret -> the
#                 scan completes CLEAN (rc 0), so a later non-clean result is real;
#             L1  positive needle: the same secret in ORDINARY history -> rc 1.
#           Observation (load-bearing): L2a lightweight tag at a blob, L2b
#             lightweight tag at a tree, L2c annotated tag at a blob — each holding
#             the secret and nothing else reaching it. The deployed scan must NOT
#             exit 0 (fixed: the ref is wrapped and FOUND, rc 1, or refused as
#             INCONCLUSIVE, rc 3). Pre-fix the ref was skipped and the run said rc 0.
#             L3 re-runs L2a (determinism).
#
# Usage   : con585_scanner_noncommit_ref_live.sh [--artifact <path>]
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
# Cross-refs: CON-585 (PR #19 review F3; fixed in fb57b414, so `fb57b414^` is the artifact this
#           guard never passed); tests/security/test_scanner_cluster.sh cases N0, A1-A9.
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
ss_init 'con585' || exit 2

tmpd="${SS_STATION}/r"; mkdir -p "$tmpd"

# ── controls ────────────────────────────────────────────────────────────────
# N0 precondition: `git log -p --all` really does not show a secret that only a tag
# at a blob holds, so the L2 cases mean something on THIS git.
mk_blobtag() {  # mk_blobtag <repo> <kind> : secret blob reachable only through a non-commit ref
    local r="$1" kind="$2" b t
    ss_base "$r" || return 1
    SS_SEC="$(ss_tok)"
    b="$(printf 'TOKEN=%s\n' "$SS_SEC" | git -C "$r" hash-object -w --stdin)" || return 1
    case "$kind" in
        blob-light) git -C "$r" tag blobtag "$b" ;;
        tree-light) t="$(printf '100644 blob %s\ts.env\n' "$b" | git -C "$r" mktree)" && git -C "$r" tag treetag "$t" ;;
        blob-annot) git -C "$r" tag -a -m blobannot blobannot "$b" ;;
        *) return 1 ;;
    esac
}
mk_blobtag "$tmpd/pre" blob-light || { echo "VERDICT: FAIL could not build the N0 fixture"; exit 2; }
if ! git -C "$tmpd/pre" log -p --all 2>/dev/null | grep -qF -- "$SS_SEC"; then
    ss_ok "N0: precondition -- git log -p --all does not show a secret that only a tag at a blob holds"
else
    ss_bad "N0: git log -p --all shows the secret behind a tag at a blob, so the L2 cases prove nothing on this git"
fi

# L0 accept-direction needle: ordinary commit tags, no secret -> the scan completes clean.
ss_base "$tmpd/ok" && git -C "$tmpd/ok" tag v1 && git -C "$tmpd/ok" tag -a -m ann v2
ss_scan "$tmpd/ok"
ss_want "L0: control needle -- ordinary lightweight and annotated tags at commits, no secret: a clean scan" 0

# L1 positive needle: the same secret in ORDINARY history is found.
ss_histsec "$tmpd/hist" && git -C "$tmpd/hist" tag v1
ss_scan "$tmpd/hist"
ss_want "L1: positive needle -- the secret in ordinary history is found" 1

# ── L2: the defect — a ref straight at a blob or tree must never read clean ──
run_blob_case() {  # run_blob_case <id> <kind> <label>
    mk_blobtag "${tmpd}/$1" "$2" || { echo "VERDICT: FAIL could not build the $1 fixture"; exit 2; }
    ss_scan "${tmpd}/$1"
    if [ "$SS_RC" = 0 ]; then
        ss_bad "$3: the deployed scan said CLEAN (rc 0) about a repository whose secret sits behind a ${2}" \
               "a clean verdict over an unread ref is the CON-585 false PASS"
    else
        ss_want "$3: the deployed scan does not read clean -- a finding or an inconclusive verdict" 1 3
    fi
}
run_blob_case b1 blob-light "L2a: lightweight tag at a blob holding the secret"
run_blob_case b2 tree-light "L2b: lightweight tag at a tree holding the secret"
run_blob_case b3 blob-annot "L2c: annotated tag at a blob holding the secret"

# ── L3: determinism of the L2a verdict (§11.4.50) ───────────────────────────
first="$SS_RC"
ss_scan "${tmpd}/b1"
if [ "$SS_RC" = "$first" ]; then ss_ok "L3: determinism -- the L2a verdict is identical on a second run (rc ${SS_RC})"
else ss_bad "L3: the L2a verdict changed between two runs (rc ${first} then ${SS_RC}), so neither is evidence"; fi

ss_finish

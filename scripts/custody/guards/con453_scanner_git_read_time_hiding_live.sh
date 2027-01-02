#!/usr/bin/env bash
# scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh
#
# Purpose : LIVE regression guard for CON-453 — scripts/gitleaks/gitleaks_run_scan.sh ("S") read history through
#           gitleaks' own `git log -p`, which honours diff attributes (-diff, binary,
#           textconv, from any attribute source), grafts and .git/shallow and prints
#           no diff for a merge: a secret git hid at read time was never seen and
#           the run reported CLEAN (rc 0) — a false PASS. (This guard covers the S
#           half of the item; the history_secret_scan.sh half is covered by the
#           guards of the same fix commit 4989c322, CON-437.)
#
#           The defect is a property of a REAL scan of a REAL git repository with
#           the real pinned gitleaks, not of the script text, so the guard
#           EXECUTES the deployed artifact (scripts/gitleaks/gitleaks_run_scan.sh
#           "S") as a real bash process against throwaway repositories and reads
#           its exit status (0 clean, 1 finding, 2 refused, 3 inconclusive).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  precondition: a committed `-diff` attribute hides the secret from
#                 `git log -p` and `--text` shows it on THIS git;
#             L0  accept-direction needle: a repository with no secret -> rc 0;
#             L1  positive needle: no attribute, the secret in history -> rc 1.
#           Observation (load-bearing): the secret sits in history and git is made
#             to HIDE it from gitleaks' `git log -p` — L2a committed -diff, L2b the
#             `binary` macro, L2c a textconv diff driver, L2d .git/info/attributes,
#             L2e a caller core.attributesFile, L2f a secret only in a merge commit,
#             L2g .git/info/grafts, L2h .git/shallow. The deployed scan must FIND
#             it (rc 1); pre-fix every one read CLEAN (rc 0). L3 re-runs L2a.
#
# Usage   : con453_scanner_git_read_time_hiding_live.sh [--artifact <path>]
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
# Cross-refs: CON-453 (fixed in 4989c322, so `4989c322^` is the artifact this guard never
#           passed); tests/security/test_history_read_time_hiding.sh cases S0-S16.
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
ss_init 'con453' || exit 2

tmpd="${SS_STATION}/r"; mkdir -p "$tmpd"

tree_attr() {  # <repo> <line> -> tree id holding a .gitattributes with LINE
    local b; b="$(printf '%s\n' "$2" | git -C "$1" hash-object -w --stdin)" || return 1
    printf '100644 blob %s\t.gitattributes\n' "$b" | git -C "$1" mktree
}
# secret_case <label> <repo> [ENV=V ...]: the deployed scan must FIND the secret (rc 1)
secret_case() {
    local label="$1" r="$2"; shift 2
    ss_scan "$r" "$@"
    if [ "$SS_RC" = 0 ]; then
        ss_bad "$label: the deployed scan said CLEAN (rc 0) about a history that holds the secret" \
               "git hid the secret from gitleaks' git log -p: the CON-453 false PASS"
    else
        ss_want "$label: the secret is found" 1
    fi
}

# N0 precondition: a committed -diff attribute really hides the secret from `git log -p`
# and --text shows it, so the L2 cases mean something on THIS git.
ss_histsec "$tmpd/diff" '*.env -diff'; DIFF_SEC="$SS_SEC"
git -C "$tmpd/diff" log -p --all >"${SS_STATION}/l0"; git -C "$tmpd/diff" log -p --all --text >"${SS_STATION}/l1"
if ! grep -qF -- "$DIFF_SEC" "${SS_STATION}/l0" && grep -qF -- "$DIFF_SEC" "${SS_STATION}/l1"; then
    ss_ok "N0: precondition -- a committed -diff attribute hides the secret from git log -p; --text shows it"
else
    ss_bad "N0: the attribute does not hide the secret on this git, so the L2 cases prove nothing"
fi

# L0 accept-direction needle + L1 positive needle: no attribute -> found; clean repo -> clean.
ss_histsec "$tmpd/ctl"
ss_scan "$tmpd/ctl"
ss_want "L1: positive needle -- no attribute: the secret is found" 1
git init -q -b main "$tmpd/neg" && echo plain >"$tmpd/neg/p.txt" && git -C "$tmpd/neg" add . && git -C "$tmpd/neg" commit -qm neg
ss_scan "$tmpd/neg"
ss_want "L0: control needle -- a repository with no secret: a clean scan" 0

# ── L2: the defect — what git hides at read time must not hide a secret ────────
secret_case "L2a committed .gitattributes -diff" "$tmpd/diff"
ss_histsec "$tmpd/bin" '*.env binary';              secret_case "L2b committed binary macro" "$tmpd/bin"
ss_histsec "$tmpd/tcv" '*.env diff=custodytc';       git -C "$tmpd/tcv" config diff.custodytc.textconv true
secret_case "L2c diff driver textconv in the repository config" "$tmpd/tcv"
ss_histsec "$tmpd/info"; printf '*.env -diff\n' >"$tmpd/info/.git/info/attributes"
secret_case "L2d .git/info/attributes -diff" "$tmpd/info"
printf 's.env -diff\n' >"${SS_STATION}/caller.attr"; printf '[core]\n\tattributesFile = %s\n' "${SS_STATION}/caller.attr" >"${SS_STATION}/caller.cfg"
ss_histsec "$tmpd/gaf"
secret_case "L2e caller core.attributesFile" "$tmpd/gaf" GIT_CONFIG_GLOBAL="${SS_STATION}/caller.cfg"
# a secret only in a merge commit
r="$tmpd/merge"; git init -q -b main "$r" && echo a >"$r/a.txt" && git -C "$r" add . && git -C "$r" commit -qm base \
  && git -C "$r" checkout -q -b side && echo b >"$r/b.txt" && git -C "$r" add . && git -C "$r" commit -qm side \
  && git -C "$r" checkout -q main && echo c >"$r/c.txt" && git -C "$r" add . && git -C "$r" commit -qm c \
  && git -C "$r" merge -q --no-ff --no-commit side >/dev/null
SS_SEC="$(ss_tok)"; printf 'TOKEN=%s\n' "$SS_SEC" >"$r/s.env"; git -C "$r" add . && git -C "$r" commit -qm merge \
  && git -C "$r" rm -q s.env && git -C "$r" commit -qm drop
secret_case "L2f secret only in a merge commit" "$r"
ss_histsec "$tmpd/graft"; git -C "$tmpd/graft" rev-parse HEAD >"$tmpd/graft/.git/info/grafts"
secret_case "L2g .git/info/grafts hides the secret commit" "$tmpd/graft"
ss_histsec "$tmpd/shal"; git -C "$tmpd/shal" rev-parse HEAD >"$tmpd/shal/.git/shallow"
secret_case "L2h .git/shallow names a commit whose parents exist" "$tmpd/shal"

# ── L3: determinism of one L2 verdict (§11.4.50) ────────────────────────────
ss_scan "$tmpd/diff"; a="$SS_RC"; ss_scan "$tmpd/diff"
if [ "$SS_RC" = "$a" ]; then ss_ok "L3: determinism -- the L2a verdict is identical on a second run (rc ${SS_RC})"
else ss_bad "L3: the L2a verdict changed between two runs (rc ${a} then ${SS_RC}), so neither is evidence"; fi

ss_finish

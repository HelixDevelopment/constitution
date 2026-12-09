#!/usr/bin/env bash
# scripts/custody/guards/con438_caller_config_redirect_live.sh
#
# Purpose : LIVE regression guard for CON-438 — `scripts/security/
#           history_secret_scan.sh` did not clear the CALLER's config sources
#           (GIT_CONFIG_GLOBAL / GIT_CONFIG_SYSTEM / GIT_CONFIG_PARAMETERS /
#           GIT_CONFIG_COUNT+KEY_n/VALUE_n / GIT_ATTR_SOURCE), so a caller's
#           `[url "file://<decoy>"] insteadOf = file://<real>` moved the clone
#           onto a repository the run was never asked about, and the run
#           reported a CLEAN verdict (exit 0, value counted 0 times) about that
#           decoy.
#
#           The defect is a property of REAL processes reading REAL config, not
#           of the source text: the pre-fix script is textually reasonable and
#           only a live run under a caller config distinguishes the two
#           artifacts. The guard therefore EXECUTES the deployed artifact as a
#           real bash process and reads its own exit status; nothing is inferred
#           from the artifact's bytes.
#
#           Observation (P1), the load-bearing assertion:
#             with GIT_CONFIG_GLOBAL carrying the redirect and the scan asked
#             about the REAL repository (which holds the value), the deployed
#             scan must FIND the value (exit 1). Pre-fix it read the decoy and
#             exited 0 while counting the value 0 times.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             C1 accept-direction needle: the SAME bytes, the SAME URLs, the
#                SAME keys file, WITHOUT the caller config, must also exit 1 --
#                so P1 is caused by the redirect and not by a fixture that
#                cannot find the value at all.
#             C2 negative needle: the SAME redirect, the scan asked about a
#                repository that genuinely has no such value, must exit 0 -- so
#                "exit 1" is not blanket-true.
#             C3 determinism: P1 is run twice and must give the same exit code.
#
# Usage   : con438_caller_config_redirect_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes.
#
# Inputs  : the artifact file; git, python3, jq, sha256sum, timeout, mktemp;
#           scripts/lib/safe_rm.sh (the sanctioned delete helper).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact or helper is absent, or a
#           prerequisite binary is missing, in which case a PASS would be a
#           bluff (§11.4.3 — refuse, never fake).
# Side-effects: one mktemp station under $TMPDIR holding the three fixture
#           repositories, the keys file and the caller config; removed on exit
#           through `safe_rm_rf` (§11.4.287). The artifact is never written.
# Deps    : bash, git, python3, jq, sha256sum, timeout, mktemp.
# Cross-refs: CON-438 (fixed in ff5f6e16, so `ff5f6e16^` is the artifact this
#           guard never passed); CON-425 (the same script's replace-ref class);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F) (machine-written verdicts),
#           §11.4.50 (determinism), §11.4.289(D) (live target identity),
#           §11.4.292 (reproduce live first), §11.4.273 / §11.4.201(7)(b)
#           (control-needled instruments), §11.4.201(1) (accept direction).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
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
ARTIFACT="${REPO}/scripts/security/history_secret_scan.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,66p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in git python3 jq sha256sum timeout mktemp; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "VERDICT: FAIL ${bin} is missing, so the scan's prerequisites cannot exist on this host"; exit 2; }
done
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con438-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export HOME="${STATION}/home"
mkdir -p "$HOME" || { echo "VERDICT: FAIL could not build the station"; exit 2; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=con438 GIT_AUTHOR_EMAIL=con438@example.invalid
export GIT_COMMITTER_NAME=con438 GIT_COMMITTER_EMAIL=con438@example.invalid

# A value shaped like a github token, generated per run and never printed.
VALUE="ghp_$(python3 -I -c 'import secrets;print(secrets.token_hex(18))')"
[ "${#VALUE}" -ge 12 ] || { echo "VERDICT: FAIL could not generate the value"; exit 2; }

commit_file() { # <repo> <relative path> <content> <message>
    local r=$1 f=$2 c=$3 m=$4
    mkdir -p "$r/$(dirname "$f")"
    printf '%s\n' "$c" >"$r/$f"
    git -C "$r" add -- "$f" >/dev/null 2>&1
    git -C "$r" commit -q -m "$m" >/dev/null 2>&1
}

# ── the REAL repository: a commit that ADDS the value, then deletes it ──────
REAL="${STATION}/real"
git init -q --bare "$REAL" 2>/dev/null || { echo "VERDICT: FAIL could not init the real repository"; exit 2; }
SEED="${STATION}/seed-real"
git init -q "$SEED" 2>/dev/null || { echo "VERDICT: FAIL could not init the seed"; exit 2; }
commit_file "$SEED" app.conf "token = ${VALUE}"   "add the token"
commit_file "$SEED" app.conf "token = removed"    "remove the token"
git -C "$SEED" remote add origin "$REAL" >/dev/null 2>&1
git -C "$SEED" push -q origin HEAD:refs/heads/main >/dev/null 2>&1 || { echo "VERDICT: FAIL could not populate the real repository"; exit 2; }

# ── the DECOY repository: no such value anywhere ────────────────────────────
DECOY="${STATION}/decoy"
git init -q --bare "$DECOY" 2>/dev/null || { echo "VERDICT: FAIL could not init the decoy repository"; exit 2; }
SEED2="${STATION}/seed-decoy"
git init -q "$SEED2" 2>/dev/null || { echo "VERDICT: FAIL could not init the decoy seed"; exit 2; }
commit_file "$SEED2" app.conf "token = nothing here" "clean history"
git -C "$SEED2" remote add origin "$DECOY" >/dev/null 2>&1
git -C "$SEED2" push -q origin HEAD:refs/heads/main >/dev/null 2>&1 || { echo "VERDICT: FAIL could not populate the decoy repository"; exit 2; }

KEYS="${STATION}/keys.env"
printf 'CON438_TOKEN=%s\n' "$VALUE" >"$KEYS"
chmod 600 "$KEYS" || { echo "VERDICT: FAIL could not set the keys file mode"; exit 2; }

# The caller's redirect: the URL the scan is given resolves to the DECOY.
CFG="${STATION}/caller.gitconfig"
printf '[url "file://%s"]\n\tinsteadOf = file://%s\n' "$DECOY" "$REAL" >"$CFG"

SCRIPT_SHA="$(sha256sum "$ARTIFACT" | cut -d' ' -f1)"
printf 'ARTIFACT_SHA256: %s\n' "$SCRIPT_SHA"
printf 'REAL: %s\nDECOY: %s\n' "$REAL" "$DECOY"

# scan <scratch-suffix> <repo-url> [extra env assignments...]: run the DEPLOYED scan.
scan() {
    local tag=$1 url=$2; shift 2
    local scratch="${STATION}/scratch-${tag}"
    mkdir -p "$scratch"
    OUT="$(env -u GIT_CONFIG_PARAMETERS -u GIT_ATTR_SOURCE \
        SCRATCH="$scratch" OUT="${scratch}/report.tsv" "$@" \
        timeout 180 bash "$ARTIFACT" --keys-file "$KEYS" --exact-only "$url" 2>&1)"
    RC=$?
    printf '%s\n' "$OUT" >"${STATION}/scan-${tag}.out"
}

# ── P1: the caller's redirect must not move the scan off the real repository ─
scan p1 "file://${REAL}" GIT_CONFIG_GLOBAL="$CFG"
if [ "$RC" -eq 1 ]; then
    ok "P1 the deployed scan read the repository it was ASKED about (exit 1) although the caller config redirected that URL to the decoy"
elif [ "$RC" -eq 0 ]; then
    bad "P1 the deployed scan reported a CLEAN verdict (exit 0) while the caller config redirected the URL to the decoy -- the CON-438 defect"
else
    bad "P1 the deployed scan exited ${RC}, which is neither the finding (1) nor the false-clean (0) this observation distinguishes" "$(printf '%s' "$OUT" | tail -2)"
fi

# ── C1: accept direction -- without the caller config the same run finds it ──
scan c1 "file://${REAL}"
if [ "$RC" -eq 1 ]; then
    ok "C1 control needle: the same deployed bytes with NO caller config exit 1, so P1 is caused by the redirect and not by a fixture that cannot find the value"
else
    bad "C1 control needle FAILED: the same bytes without the caller config exited ${RC}, so P1 proves nothing about the redirect" "$(printf '%s' "$OUT" | tail -2)"
fi

# ── C2: negative needle -- the redirect onto a clean repository exits 0 ─────
scan c2 "file://${DECOY}"
if [ "$RC" -eq 0 ]; then
    ok "C2 negative needle: the same deployed bytes exit 0 for a repository that genuinely holds no such value, so P1's exit 1 is not blanket-true"
else
    bad "C2 negative needle FAILED: a clean repository exited ${RC}, so 'exit 1' would be blanket-true and P1 would mean nothing" "$(printf '%s' "$OUT" | tail -2)"
fi

# ── C3: determinism (§11.4.50) ──────────────────────────────────────────────
scan c3 "file://${REAL}" GIT_CONFIG_GLOBAL="$CFG"
if [ "$RC" -eq 1 ]; then
    ok "C3 the P1 observation is repeatable (exit 1 on a second run under the same caller config)"
else
    bad "C3 the P1 observation is NOT repeatable (second run exited ${RC})"
fi

printf '\nVERDICT: %s (%d assertions; deployed scan observed as a real process under a caller git config, artifact %s)\n' \
    "$([ "$fail" -eq 0 ] && echo PASS || echo FAIL)" "$((pass + fail))" "$SCRIPT_SHA"
[ "$fail" -eq 0 ] || exit 1
exit 0

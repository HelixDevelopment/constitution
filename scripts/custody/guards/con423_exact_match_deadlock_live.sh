#!/usr/bin/env bash
# scripts/custody/guards/con423_exact_match_deadlock_live.sh
#
# Purpose : LIVE regression guard for CON-423 — the exact-match pass of
#           `scripts/security/history_secret_scan.sh` wrote EVERY blob id into
#           the stdin pipe of `git cat-file --batch` before reading one reply.
#           On a repository with a few thousand blobs both pipe buffers filled
#           and git and the matcher waited for each other for ever: the scan
#           never ended (a scan that hangs reports nothing, so the operator
#           either kills it or never learns the verdict).
#
#           The defect is a property of TWO REAL PROCESSES and a REAL pipe, not
#           of the script text: the pre-fix script reads as correct. The guard
#           therefore EXECUTES the deployed artifact as a real bash process
#           against a real repository of NBLOBS distinct blobs (default 8000),
#           with the real pinned gitleaks on the scan path and a key file, under
#           `timeout`, and reads what the deployed script reports.
#
#           Observation (L2), the load-bearing assertion: the deployed scan of
#           the big repository ENDS inside the time bound (exit 124/137 is the
#           deadlock) and (L2b) counts the planted value in exactly the blobs
#           that hold it (every blob id was really read).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             L0  accept-direction needle: the SAME deployed bytes complete a
#                 scan of a one-blob repository (rc 0/1), so a later timeout is a
#                 real hang and not an unloadable script;
#             L1  positive needle: the planted value IS counted on the small
#                 repository (KEY_A = 1) and L1b a random absent value is
#                 counted 0, so "counted" is reachable and the matcher is not
#                 blanket-true;
#             L3  determinism: the L2 verdict and count are identical on a
#                 second run (§11.4.50).
#
# Usage   : con423_exact_match_deadlock_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes.
#           CON423_BLOBS / CON423_TIMEOUT override the repository size and the
#           per-run bound (defaults 8000 / 120 s).
#
# Inputs  : the artifact file; git, python3, sha256sum, timeout, mktemp, a pinned
#           gitleaks on PATH (or $GITLEAKS); scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line; every
#           verdict-bearing line carries its own case id.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact or helper is absent, a
#           prerequisite binary is missing or no gitleaks is available (a PASS
#           would be a bluff, §11.4.3 — refuse, never fake).
# Side-effects: one mktemp station under $TMPDIR holding the fixture
#           repositories, the keys file and the run outputs; removed on exit
#           through `safe_rm_rf` (§11.4.287). The artifact is never written.
# Deps    : bash, git, python3, sha256sum, timeout, mktemp, gitleaks.
# Cross-refs: CON-423 (fixed in 5fed41df, so `5fed41df^` is the artifact this
#           guard never passed); tests/security/test_history_secret_scan_deadlock.sh
#           (the gate-logic suite); scripts/custody/probes/live_artifact_probe.sh
#           and scripts/custody/probes/live_items.tsv (live target driver and
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.289(D), §11.4.292,
#           §11.4.273 / §11.4.201(7)(b), §11.4.201(1).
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
        -h|--help)    sed -n '2,78p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in git python3 sha256sum timeout mktemp; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "VERDICT: FAIL ${bin} is missing, so the scan's prerequisites cannot exist on this host"; exit 2; }
done
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con423-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export HOME="${STATION}/home"
mkdir -p "$HOME" || { echo "VERDICT: FAIL could not build the station"; exit 2; }
# Neutralise the caller's git configuration: this guard is about refs, not about
# a redirect, and CON-438's class must not leak into this instrument.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1


NBLOBS="${CON423_BLOBS:-8000}"
TMO="${CON423_TIMEOUT:-120}"
case "$NBLOBS$TMO" in *[!0-9]*|"") echo "VERDICT: FAIL CON423_BLOBS/CON423_TIMEOUT must be positive integers"; exit 2 ;; esac
GL="${GITLEAKS:-$(command -v gitleaks 2>/dev/null || true)}"
if [ -z "$GL" ] || [ ! -x "$GL" ]; then
    echo "VERDICT: FAIL no gitleaks on PATH: the deadlock sits after the scan step, so a scanner-free run would not reach it (§11.4.3 refuse, never fake)"
    exit 2
fi

rv() { python3 -I -c 'import secrets,sys;print(sys.argv[1]+secrets.token_hex(int(sys.argv[2])))' "$1" "$2"; }
KV="$(rv kv 12)"; KB="$(rv absent 12)"
KEYS="${STATION}/keys.sh"
printf 'export KEY_A=%s\nexport KEY_B=%s\n' "$KV" "$KB" >"$KEYS"; chmod 600 "$KEYS"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1

# ── fixtures: real repositories ─────────────────────────────────────────────
BIG="${STATION}/big"; SMALL="${STATION}/small"
git init -q "$BIG" && git init -q "$SMALL" || { echo "VERDICT: FAIL could not create the fixture repositories"; exit 2; }
# BIG: NBLOBS distinct blobs in one commit; KV sits in exactly the first and the last.
python3 -I - "$NBLOBS" "$KV" <<'PY' | git -C "$BIG" fast-import --quiet
import sys
n, kv = int(sys.argv[1]), sys.argv[2]
out = sys.stdout.buffer
def w(s): out.write(s.encode() if isinstance(s, str) else s)
w("commit refs/heads/main\ncommitter t <t@t> 946684800 +0000\ndata 3\nbig\n")
for i in range(n):
    body = "file %06d distinct filler line for the deadlock guard %d\n" % (i, i * 7919)
    if i == 0 or i == n - 1:
        body += "cfg=%s\n" % kv
    b = body.encode()
    w("M 100644 inline f/%06d.txt\ndata %d\n" % (i, len(b))); w(b); w("\n")
PY
git -C "$BIG" checkout -q main 2>/dev/null || true
nb="$(git -C "$BIG" cat-file --batch-all-objects --batch-check='%(objecttype)' | grep -c '^blob$')"
[ "$nb" -ge "$NBLOBS" ] || { echo "VERDICT: FAIL the big fixture holds ${nb} blobs, not ${NBLOBS}"; exit 2; }
# SMALL: one blob carrying KV once.
printf 'cfg=%s\n' "$KV" >"${SMALL}/one.txt"
git -C "$SMALL" add one.txt && git -C "$SMALL" commit -qm one || { echo "VERDICT: FAIL could not commit the small fixture"; exit 2; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# scan <label> <repo>: the FULL scan (scanner step then exact-match pass) of the
# DEPLOYED script, under a hard time bound; records rc, wall seconds and the
# keys file it wrote.
scan() {
    local label="$1" repo="$2" t0 t1
    SCAN_RC=0; SCAN_KEYS=""
    mkdir -p "${STATION}/scratch-${label}" "${STATION}/out-${label}"
    t0="$(date +%s)"
    timeout -k 5 "$TMO" env GITLEAKS="$GL" SCAN_ENGINE_GITLEAKS="$GL" \
        SCRATCH="${STATION}/scratch-${label}" OUT="${STATION}/out-${label}/report.tsv" \
        bash "$ARTIFACT" --keys-file "$KEYS" "$repo" \
        >"${STATION}/out-${label}/stdout.txt" 2>"${STATION}/out-${label}/stderr.txt" || SCAN_RC=$?
    t1="$(date +%s)"; SCAN_SECS=$((t1 - t0))
    [ -f "${STATION}/out-${label}/report.tsv.keys.tsv" ] && SCAN_KEYS="${STATION}/out-${label}/report.tsv.keys.tsv"
}
count_of() {
    [ -n "$SCAN_KEYS" ] || { printf 'no-keys-file'; return; }
    awk -F'\t' -v v="$1" '$1 == v { print $2; found = 1 } END { if (!found) printf "absent" }' "$SCAN_KEYS"
}
err_of() { head -c 240 "${STATION}/out-${1}/stderr.txt" 2>/dev/null | tr '\n' ' '; }

# ── L0: accept-direction needle — the deployed script RUNS at all ────────────
scan small "$SMALL"
case "$SCAN_RC" in
    0|1) ok "L0: control needle -- the deployed script completes a scan of the one-blob repository (rc ${SCAN_RC})" ;;
    *)   bad "L0: the deployed script did not complete a scan of the one-blob repository (rc ${SCAN_RC}: $(err_of small))" \
             "the instrument cannot run, so no later verdict would mean anything" ;;
esac

# ── L1: positive and negative needle of the matcher ──────────────────────────
ca="$(count_of KEY_A)"; cb="$(count_of KEY_B)"
if [ "$ca" = "1" ]; then ok "L1: positive needle -- KEY_A counted in exactly the 1 blob that holds it"
else bad "L1: KEY_A was counted '${ca}' on the one-blob repository, not 1" "so a big-repository count could not be trusted"; fi
if [ "$cb" = "0" ]; then ok "L1b: negative needle -- the absent KEY_B is counted 0"
else bad "L1b: the absent KEY_B was counted '${cb}', not 0" "the matcher over-matches or the keys file is unreadable"; fi

# ── L2: the defect — a scan of NBLOBS blobs must END ────────────────────────
scan big1 "$BIG"
rc1="$SCAN_RC"; cnt1="$(count_of KEY_A)"; secs1="$SCAN_SECS"
case "$rc1" in
    124|137) bad "L2: the deployed scan of ${NBLOBS} blobs did not end inside ${TMO}s (rc ${rc1})" \
                 "git cat-file and the matcher wait for each other on a full pipe: the CON-423 deadlock" ;;
    0|1)     ok "L2: the deployed scan of ${NBLOBS} blobs ended in ${secs1}s (rc ${rc1}, no deadlock)" ;;
    *)       bad "L2: the deployed scan ended with rc ${rc1}, neither a verdict nor a hang: $(err_of big1)" \
                 "an unreadable instrument is not a pass (§11.4.201(6))" ;;
esac
if [ "$cnt1" = "2" ]; then ok "L2b: KEY_A counted in exactly the 2 blobs that hold it (every blob id was really read)"
else bad "L2b: KEY_A was counted '${cnt1}' over ${NBLOBS} blobs, not 2" "the exact-match pass did not read every blob"; fi

# ── L3: determinism of the L2 verdict (§11.4.50) ─────────────────────────────
scan big2 "$BIG"
rc2="$SCAN_RC"; cnt2="$(count_of KEY_A)"
if [ "$rc1" = "$rc2" ] && [ "$cnt1" = "$cnt2" ]; then
    ok "L3: determinism -- rc and KEY_A count are identical on a second run (rc ${rc2}, count ${cnt2})"
else
    bad "L3: the big-repository verdict changed between two runs (rc ${rc1}/${cnt1} then ${rc2}/${cnt2}), so neither is evidence"
fi

printf 'CASES: pass=%s fail=%s\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1

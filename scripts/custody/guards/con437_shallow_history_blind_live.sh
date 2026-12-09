#!/usr/bin/env bash
# scripts/custody/guards/con437_shallow_history_blind_live.sh
#
# Purpose : LIVE regression guard for CON-437 — `history_secret_scan.sh` clones a
#           MIRROR of every remote and scans it. When a remote is itself a
#           shallow clone, the mirror is shallow too and `git log --all` stops at
#           the shallow commits, so the history before the graft is never
#           scanned. The scan then reported a CLEAN verdict (exit 0, "0 found")
#           about history it could not see at all — a silent clean verdict, which
#           is the one thing a history secret scan must never produce.
#
#           The defect is a property of REAL processes and REAL objects: real
#           `git init`/`commit`/`clone --depth 1`/`clone --mirror`, a real
#           `.git/shallow` graft written by git itself, and the scanner's own exit
#           status. The pre-fix source looks completely ordinary; only a genuinely
#           shallow source makes it blind, which is why the guard BUILDS one.
#
#           The fixture is the control in both directions:
#             E1 positive needle — the SAME scanner, SAME keys file, on the
#               NON-shallow upstream, MUST find the token (exit 1). So the token
#               really is in history and the instrument can see a finding; a
#               "clean" verdict on the shallow copy is therefore truncation, not
#               an empty repository.
#             L1 the defect — on the shallow source the scanner MUST refuse as
#               BLIND (exit 3) and must never report clean (exit 0).
#
# Usage   : con437_shallow_history_blind_live.sh [--artifact <path>]
#           --artifact   the history_secret_scan.sh under test. Default: this
#                        repository's scripts/security/history_secret_scan.sh.
#                        The CON-437 custody pair points this at the artifact the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes.
#
# Inputs  : the artifact file; git; the repository's scripts/lib/safe_rm.sh (a
#           dependency of the scanner, not the subject — the scanner resolves it
#           as $SELF_DIR/../lib/safe_rm.sh and accepts it from $SAFE_RM).
#           git runs with GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 so a
#           caller's config cannot shape the fixture.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, git is absent, the
#           fixture could not be made genuinely shallow, or the positive needle
#           found nothing, in which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR holding the fixture and the
#           scan scratch, removed on exit through `safe_rm_rf` (§11.4.287). The
#           scanner is read-only against every remote; it never pushes.
# Deps    : bash, git, python3, sha256sum, sha1sum, od, head, tr.
# Cross-refs: CON-437 (CON-425 review F3); the subject
#           scripts/security/history_secret_scan.sh; the fix that landed the
#           shallow refusal, 4989c322 (CON-453 absorbs the CON-437 shallow
#           signal — the items are distinct-but-similar, §11.4.214);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273,
#           §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the support helper this repository declares.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/security/history_secret_scan.sh}"
SUPPORT="${REPO}/scripts/lib/safe_rm.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -f "$SUPPORT" ] || { echo "VERDICT: FAIL the scanner's support helper is absent: $SUPPORT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing, so no shallow mirror can be made"; exit 2; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=con437-fixture GIT_AUTHOR_EMAIL=con437@example.invalid
export GIT_COMMITTER_NAME=con437-fixture GIT_COMMITTER_EMAIL=con437@example.invalid

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con437-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── the fixture: a token that lives ONLY in history, mirrored by a real
#    shallow clone so git itself truncates what a scan can reach ─────────────
SRC="${STATION}/upstream"
SHALLOW="${STATION}/shallow-source"
SCRATCH="${STATION}/scratch"
TOKEN="ghp_$(head -c 18 /dev/urandom | od -An -tx1 | tr -d ' \n')"

mkdir -p "$SCRATCH"
git init -q -b main "$SRC" || { echo "VERDICT: FAIL could not init the fixture"; exit 2; }
printf 'placeholder\n' > "$SRC/app.conf"
git -C "$SRC" add app.conf
git -C "$SRC" commit -qm "initial"
printf 'place%sholder\n' "$TOKEN" > "$SRC/app.conf"
git -C "$SRC" add app.conf
git -C "$SRC" commit -qm "add the configuration value"
printf 'placeholder\n' > "$SRC/app.conf"
git -C "$SRC" add app.conf
git -C "$SRC" commit -qm "remove the configuration value"
printf 'notes\n' > "$SRC/README"
git -C "$SRC" add README
git -C "$SRC" commit -qm "add notes"
git clone -q --depth 1 "file://$SRC" "$SHALLOW" 2>/dev/null || {
    echo "VERDICT: FAIL could not make the shallow clone"; exit 2; }

KEYS="${STATION}/keys.env"
printf 'CON437_PROBE_TOKEN=%s\n' "$TOKEN" > "$KEYS"
chmod 600 "$KEYS"

# ── E0 control needle: the source really IS shallow, measured by git ────────
SRC_COMMITS="$(git -C "$SRC" rev-list --all --count 2>/dev/null)"
SH_COMMITS="$(git -C "$SHALLOW" rev-list --all --count 2>/dev/null)"
if [ -e "$SHALLOW/.git/shallow" ] \
   && [ -n "${SRC_COMMITS:-}" ] && [ -n "${SH_COMMITS:-}" ] \
   && [ "$SH_COMMITS" -lt "$SRC_COMMITS" ]; then
    ok "E0: control needle -- the fixture source is genuinely shallow (git wrote .git/shallow; ${SH_COMMITS} of ${SRC_COMMITS} commits reachable), so the defect's precondition exists"
    NEEDLE_OK=1
else
    bad "E0: the fixture source is not genuinely shallow (graft=${SHALLOW}/.git/shallow, reachable ${SH_COMMITS:-?} of ${SRC_COMMITS:-?} commits) -- the defect cannot be observed here, refusing rather than passing"
    NEEDLE_OK=0
fi

# scan <url> <out-stem> -> the scanner's own exit status
scan() {
    SCRATCH="$SCRATCH" SAFE_RM="$SUPPORT" OUT="${STATION}/$2.tsv" \
        bash "$ARTIFACT" --keys-file "$KEYS" --exact-only "$1" \
        >"${STATION}/$2.log" 2>&1
    return $?
}

# ── E1 positive needle: on the FULL history the same scan finds the token ───
scan "file://$SRC" needle-full; FULL_RC=$?
case "$FULL_RC" in
    1) ok "E1: positive needle -- the same scan over the FULL history of the fixture finds the token (exit 1), so it is really in history and the instrument can see a finding" ;;
    *) bad "E1: the scan over the FULL history returned ${FULL_RC} instead of 1 (findings) -- the fixture or the instrument is blind here, so L1 would prove nothing" "$(tail -1 "${STATION}/needle-full.log" 2>/dev/null)" ;;
esac

# ── L1 the defect: on the SHALLOW source the scan must refuse, never pass ───
L1_CLEAN=0
L1_BLIND=0
L1_OTHER=0
for _ in 1 2 3; do
    scan "file://$SHALLOW" shallow
    case $? in
        0) L1_CLEAN=$((L1_CLEAN + 1)) ;;
        3) L1_BLIND=$((L1_BLIND + 1)) ;;
        *) L1_OTHER=$((L1_OTHER + 1)) ;;
    esac
done
if [ "$L1_CLEAN" -eq 0 ] && [ "$L1_BLIND" -eq 3 ]; then
    ok "L1: a shallow source is refused as BLIND 3/3 times (exit 3), never reported clean -- the truncation cannot pass as a clean history"
elif [ "$L1_CLEAN" -gt 0 ]; then
    bad "L1: a shallow source is reported CLEAN ${L1_CLEAN}/3 times (exit 0) while the token sits in the history it cannot reach -- the silent clean verdict (the CON-437 defect)" "$(grep -m1 'exact-match:' "${STATION}/shallow.log" 2>/dev/null)"
else
    bad "L1: a shallow source produced neither a clean verdict nor the BLIND refusal (other=${L1_OTHER}/3) -- the outcome is not the one the fix promises" "$(tail -1 "${STATION}/shallow.log" 2>/dev/null)"
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: the fixture source is not genuinely shallow)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1), git $(git --version | awk '{print $3}'))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1

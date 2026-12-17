#!/usr/bin/env bash
# scripts/custody/guards/con312_installer_sigpipe_live.sh
#
# Purpose : LIVE regression guard for CON-312 — `hi_push_changed` decided whether
#           a push happened by grepping the pre-run and post-run remote marks. The
#           reader was a pipeline into `grep -q`, and the installer runs under
#           `set -o pipefail`: on a mark set large enough that the writer is still
#           writing when grep exits on its first match, the writer dies of SIGPIPE
#           (141) and pipefail turns the match into a non-match. Two user-visible
#           consequences, both reproduced below: an unchanged remote reads as "a
#           push happened" (a false refusal) and a missing fingerprint tool — the
#           `Z` fail-closed line — becomes invisible, which is a false PASS of a
#           fail-closed check.
#
#           The defect is a property of REAL processes: a real shell running the
#           real function, a real pipeline, a real SIGPIPE and a real 141 in
#           PIPESTATUS. Nothing here is inferred from the source text — the
#           pre-fix reader is a correct match in the plain sense, and only a
#           large enough writer makes it lose the race.
#
#           The size is the CAUSE and it is therefore pinned by a control: the
#           control needle proves this host can SEE a SIGPIPE death (a reader
#           that exits first really does leave 141 in PIPESTATUS), and the
#           positive needle proves the function is not blanket-false (a genuinely
#           moved ref is still read as a push).
#
# Usage   : con312_installer_sigpipe_live.sh [--artifact <path>]
#           --artifact   the install_constitution.sh under test. Default: this
#                        repository's scripts/install_constitution.sh. The CON-312
#                        custody pair points this at the artifact the live
#                        deployment target has installed, so the guard sources the
#                        DEPLOYED bytes.
#
# Inputs  : the artifact file; bash; grep; yes. The artifact is sourced with
#           HELIX_INSTALLER_LIB_MODE=1, its own documented test switch, so only
#           its functions run and nothing is installed.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, it does not define
#           `hi_push_changed`, or this host cannot show a SIGPIPE death at all, in
#           which case a PASS would be a bluff.
# Side-effects: none — nothing is written, nothing is installed, no process is
#           left behind.
# Deps    : bash, grep, yes.
# Cross-refs: CON-312; the subject scripts/install_constitution.sh; the item's own
#           post-fix suite tests/install/test_sigpipe.sh and the pre-fix-capable
#           instrument docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh;
#           docs/qa/con-312/VERIFICATION.md; scripts/custody/probes/
#           live_artifact_probe.sh and scripts/custody/probes/live_items.tsv (the
#           live target driver and its per-item DATA row); §11.4.115(F),
#           §11.4.50, §11.4.273, §11.4.289(D), §11.4.292.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path, its own lib-mode switch and the mark syntax it declares.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/install_constitution.sh}"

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

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

# ── E0 control needle: can this host SEE a SIGPIPE death at all? ────────────
# If a reader that exits first does not leave 141 in PIPESTATUS here, then no
# zero below says anything about the defect, and a PASS would be a bluff.
NEEDLE_HITS=0
for _ in 1 2 3; do
    yes 2>/dev/null | grep -q y
    [ "${PIPESTATUS[0]}" = 141 ] && NEEDLE_HITS=$((NEEDLE_HITS + 1))
done
if [ "$NEEDLE_HITS" -eq 3 ]; then
    ok "E0: control needle -- a reader that exits first leaves 141 in PIPESTATUS (3/3), so this host can see a SIGPIPE death"
    NEEDLE_OK=1
else
    bad "E0: a reader that exits first left 141 in PIPESTATUS only ${NEEDLE_HITS}/3 times -- this host cannot show a SIGPIPE death, so a PASS here would be a bluff (refusing)"
    NEEDLE_OK=0
fi

# ── load the DEPLOYED installer's functions only ────────────────────────────
# `hi_err` prints on stdout so the caller can read a fail-closed message the way
# the installer's own users do; `hi_warn` is silenced.
# shellcheck source=/dev/null
if ! HELIX_INSTALLER_LIB_MODE=1 . "$ARTIFACT" >/dev/null 2>&1; then
    echo "VERDICT: FAIL sourcing the deployed installer failed: $ARTIFACT"; exit 2
fi
set -uo pipefail
command -v hi_push_changed >/dev/null 2>&1 || {
    echo "VERDICT: FAIL the deployed installer does not define hi_push_changed: $ARTIFACT"; exit 2; }
hi_warn() { :; }
hi_err()  { printf 'ERR %s\n' "$*"; }

SHA_A=0123456789abcdef0123456789abcdef01234567
SHA_B=1123456789abcdef0123456789abcdef01234567

# marks_small: two repositories, a few refs. marks_large: the same shape but
# 20 000 remote-tracking refs after the first one, so the R-line loop's reader is
# still writing when it matches on the first ref — the size is the defect's cause.
marks_small() {
    printf 'D 0 /p\n'
    local j
    for j in 1 2 3; do printf 'R 0 refs/remotes/origin/b%s %s 0\n' "$j" "$SHA_A"; done
    printf 'N 0 origin\nL 0 origin sha256sum:aa\nD 1 /p/s\n'
    for j in 1 2; do printf 'R 1 refs/remotes/origin/c%s %s 0\n' "$j" "$SHA_A"; done
    printf 'N 1 origin\nL 1 origin sha256sum:bb\n'
}
marks_large() {
    printf 'R 0 refs/remotes/origin/first %s 0\n' "$SHA_A"
    printf 'L 0 origin sha256sum:aa\nN 0 origin\n'
    local j
    for j in $(seq 0 19999); do printf 'R 0 refs/remotes/origin/x%s %s 1\n' "$j" "$SHA_A"; done
}

# ── E1 positive needle: a genuinely moved ref must still read as a push ─────
MARK_SMALL="$(marks_small)"
MOVED="${MARK_SMALL/b1 $SHA_A/b1 $SHA_B}"
POS=0
for _ in 1 2 3; do hi_push_changed "$MARK_SMALL" "$MOVED" && POS=$((POS + 1)); done
if [ "$POS" -eq 3 ]; then
    ok "E1: positive needle -- a genuinely moved ref still reads as a push (3/3), so the function is not blanket-false"
else
    bad "E1: a genuinely moved ref read as a push only ${POS}/3 times -- the function is blanket-false here, so L1 would prove nothing"
fi

# ── L1 the defect: an UNCHANGED remote must never read as a push ────────────
MARK_LARGE="$(marks_large)"
FALSE_PUSH=0
for _ in 1 2 3; do hi_push_changed "$MARK_LARGE" "$MARK_LARGE" && FALSE_PUSH=$((FALSE_PUSH + 1)); done
if [ "$FALSE_PUSH" -eq 0 ]; then
    ok "L1: an unchanged remote over ${#MARK_LARGE} bytes of marks never reads as a push (0/3) -- the match survives the pipe"
else
    bad "L1: an unchanged remote reads as a push ${FALSE_PUSH}/3 times over ${#MARK_LARGE} bytes of marks (SIGPIPE under pipefail turns the match into a non-match: the CON-312 false refusal)"
fi

# ── L2 the defect's worst half: the Z fail-closed line must be SEEN ─────────
# A remote answered but no fingerprint tool exists: the run must be refused. When
# the pipeline loses the race the Z line is invisible and the check silently
# passes -- a false PASS of a fail-closed check.
MARK_Z="$(printf 'Z 0 origin\n');${MARK_LARGE}"
Z_SEEN=0
for _ in 1 2 3; do
    out="$(hi_push_changed "$MARK_Z" "$MARK_Z")"; rc=$?
    [ "$rc" -eq 0 ] && [ "${out#*no cksum or sha256sum}" != "$out" ] && Z_SEEN=$((Z_SEEN + 1))
done
if [ "$Z_SEEN" -eq 3 ]; then
    ok "L2: the Z fail-closed line is seen over ${#MARK_Z} bytes of marks (3/3) -- the missing fingerprint tool refuses the run"
else
    bad "L2: the Z fail-closed line is seen only ${Z_SEEN}/3 times over ${#MARK_Z} bytes of marks -- a missing fingerprint tool passes silently (the CON-312 false pass)"
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: this host cannot show a SIGPIPE death)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1), bash ${BASH_VERSION})"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1

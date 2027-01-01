#!/usr/bin/env bash
# scripts/custody/guards/con402_release_tag_git_env_live.sh
#
# Purpose : LIVE regression guard for CON-402 — a script that runs a WRITING git command
#           under a caller that set GIT_DIR (a wrapper, a hook) wrote into the caller's
#           repository instead of the one it was pointed at: GIT_DIR beats `git -C` and
#           `cd`. `scripts/release_tag.sh` is the smallest writing member of the class:
#           it runs `git tag -a` in the current directory, so under an ambient GIT_DIR the
#           release tag landed in a FOREIGN repository. The fix (3281d92ef) clears the
#           14-name class at file level before the first git call.
#
#           The defect is a real bash process's effect on two real repositories, so the
#           guard RUNS the deployed artifact and READS BOTH repositories afterwards. It
#           never greps for the scrub line: a scrub that is present but ineffective (or a
#           different fix that achieves the same) is judged by what the tag did.
#
#           Observation: a station holds a TARGET repository (one commit, the artifact
#           installed at `scripts/release_tag.sh` beside the repository's real
#           `release_prefix.sh`) and a SENTINEL repository (one commit). The artifact is
#           run from the target with GIT_DIR aimed at the sentinel. Measured polarity
#           (2026-12-22): the pre-fix blob (`git:3281d92ef^:scripts/release_tag.sh`)
#           creates the tag in the SENTINEL and none in the target; the current file
#           creates it in the target and leaves the sentinel's refs untouched.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact is the release-tag script (it runs
#                 `git tag -a` and resolves its prefix from release_prefix.sh).
#             C0  control run: the SAME artifact with NO ambient git variable must tag
#                 the target and leave the sentinel alone, so a failure under GIT_DIR is
#                 caused by the variable and not by a station that cannot tag.
#             N0  positive needle: a plain `git tag` with the same GIT_DIR MUST land in
#                 the sentinel, so the station can see the redirect the class is about.
#             N2  determinism: the artifact run is repeated and must agree (§11.4.50).
#
# Usage   : con402_release_tag_git_env_live.sh [--artifact <path>]
#           --artifact  the release-tag script under test. Default: this repository's
#                       `scripts/release_tag.sh`. The custody pair points this at the file
#                       the live deployment target installed, so the guard grades the
#                       DEPLOYED bytes.
#
# Inputs  : the artifact file; the repository's `scripts/release_prefix.sh`; git, sha256sum,
#           mktemp; scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Verdict-bearing
#           lines carry a case id and a fixed word, never a path or a commit id, so three
#           iterations are byte-identical apart from the one ARTIFACT_SHA256 line, which
#           is evidence, not verdict.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 the artifact or a prerequisite is unusable (a PASS there would be a bluff).
# Side-effects: one mktemp station under $TMPDIR with two throwaway repositories, removed on
#           exit through `safe_rm_rf` (§11.4.287). The real repository is never written.
# Deps    : bash, git, sha256sum, mktemp.
# Cross-refs: CON-402 (the item), CON-653 (the census item of the same class), the subject
#           `scripts/release_tag.sh`, its pre-fix revision `3281d92ef^`,
#           `scripts/release_prefix.sh`, `scripts/validation/git_env_class_census.py` (the
#           closed-world census), `tests/test_git_env_class.sh`, the RED evidence
#           `docs/qa/gitenv_class_2026_11_14/red2/`,
#           `scripts/custody/probes/live_artifact_probe.sh` and `live_items.tsv`,
#           `docs/scripts/con402_release_tag_git_env_live.md` (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273,
#           §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only repository-specific
#           value and it is a parameter (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/release_tag.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in git sha256sum mktemp; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

PREFIX_SH="${REPO}/scripts/release_prefix.sh"
[ -f "$PREFIX_SH" ] || { echo "VERDICT: FAIL the prefix resolver is absent: $PREFIX_SH"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con402-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export HELIX_RELEASE_PREFIX=custody
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact is the release-tag script ──────────────────────────────
if grep -q 'git tag -a' "$ARTIFACT" 2>/dev/null && grep -q 'release_prefix.sh' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact runs git tag -a and resolves its prefix from release_prefix.sh, so it is the CON-402 subject"
else
    bad "E0: the artifact does not run git tag -a through release_prefix.sh" "refusing to grade a file that is not the release-tag script"
fi

# mkrepo DIR: a repository with one commit.
mkrepo() {
    git -c init.defaultBranch=main init --quiet "$1" >/dev/null 2>&1 || return 1
    printf 'x\n' > "$1/f"
    git -C "$1" add f >/dev/null 2>&1 || return 1
    git -C "$1" -c commit.gpgsign=false commit --quiet -m seed >/dev/null 2>&1 || return 1
}
# install DIR: the artifact and the real prefix resolver at scripts/ of a target repository.
install_into() {
    mkdir -p "$1/scripts" && cp "$ARTIFACT" "$1/scripts/release_tag.sh" && cp "$PREFIX_SH" "$1/scripts/release_prefix.sh"
}
tags_of() { git -C "$1" tag -l 2>/dev/null | tr '\n' ' '; }

# C0: the same artifact with NO ambient git variable tags the target and leaves the sentinel alone.
TC="${STATION}/tc"; SC="${STATION}/sc"
mkrepo "$TC" && mkrepo "$SC" && install_into "$TC" || { echo "VERDICT: FAIL could not build the control station"; exit 2; }
( cd "$TC" && bash scripts/release_tag.sh 9.9.9 ) >/dev/null 2>&1
if [ "$(tags_of "$TC")" = "custody-9.9.9 " ] && [ -z "$(tags_of "$SC")" ]; then
    ok "C0: control -- with no ambient git variable the artifact tags the target and leaves the sentinel alone"
else
    bad "C0: the control run did not tag the target cleanly" "the station cannot tag, so a GIT_DIR verdict would mean nothing"
fi

# N0: positive needle — a plain `git tag` under the same GIT_DIR lands in the sentinel.
TN="${STATION}/tn"; SN="${STATION}/sn"
mkrepo "$TN" && mkrepo "$SN" || { echo "VERDICT: FAIL could not build the needle station"; exit 2; }
( cd "$TN" && GIT_DIR="$SN/.git" git tag -a needle -m needle ) >/dev/null 2>&1
if [ "$(tags_of "$SN")" = "needle " ] && [ -z "$(tags_of "$TN")" ]; then
    ok "N0: positive needle -- an unscrubbed git tag under GIT_DIR lands in the sentinel, so the station can see the redirect"
else
    bad "N0: the needle tag did not land in the sentinel" "the instrument cannot see the class (§11.4.201(6))"
fi

# observe N: one artifact run under GIT_DIR aimed at a fresh sentinel; prints "target=<tags> sentinel=<tags>".
observe() {
    local t="${STATION}/t$1" s="${STATION}/s$1"
    mkrepo "$t" && mkrepo "$s" && install_into "$t" || { echo "STATION-FAILED"; return 1; }
    ( cd "$t" && GIT_DIR="$s/.git" bash scripts/release_tag.sh 1.2.3 ) >/dev/null 2>&1
    printf 'target=[%s] sentinel=[%s]' "$(tags_of "$t")" "$(tags_of "$s")"
}

# A0: the defect surface — under GIT_DIR the tag belongs in the target and the sentinel stays clean.
obs1="$(observe 1)"
case "$obs1" in
    'target=[custody-1.2.3 ] sentinel=[]')
        ok "A0: under an ambient GIT_DIR the release tag landed in the target repository and the sentinel gained no tag" ;;
    STATION-FAILED) echo "VERDICT: FAIL could not build the observation station"; exit 2 ;;
    *) bad "A0: under an ambient GIT_DIR the release tag went to the wrong repository: ${obs1}" "the CON-402 defect: GIT_DIR redirected a write into a foreign repository" ;;
esac

# N2: determinism — the same observation twice must agree.
obs2="$(observe 2)"
if [ "$obs2" = "$obs1" ]; then
    ok "N2: the live observation is repeatable"
else
    bad "N2: the live observation is not repeatable" "first ${obs1}, second ${obs2} (§11.4.50)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed release-tag script wrote only into the repository it was run in, under an ambient GIT_DIR)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1

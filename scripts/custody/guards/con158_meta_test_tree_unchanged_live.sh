#!/usr/bin/env bash
# scripts/custody/guards/con158_meta_test_tree_unchanged_live.sh
#
# Purpose : LIVE regression guard for CON-158 — `scripts/validation/meta_test_verification.sh`
#           (the paired-mutation meta-test of the verification gate) RENAMED the real
#           `submodules/verification` directory in place and ran `sed -i` on the
#           TRACKED `run_verification.sh`, with no trap. Every moment between a change
#           and its restore was a window in which the checked tree was not the tree
#           the operator committed (measured 2026-11-06: a TERM at 0.02 s left the
#           submodule renamed, at 0.12 / 0.25 / 0.30 s left the tracked gate
#           mutated). The fix (5b34751b0) builds a scratch root of symlinks and a
#           copy of the gate under $TMPDIR and mutates only that.
#
#           The defect is the meta-test's OWN behaviour as a real bash process on a
#           real tree, so this guard RUNS the deployed artifact on a throwaway
#           constitution tree and WATCHES that tree while the meta-test runs. It
#           never greps the source: the pre-fix and the fixed file both "mention" the
#           same mutations, and only the tree's state during the run tells them apart.
#
#           Observation: a fake tree (git repo, the REAL gate, one directory per
#           required submodule) is built in a station; the artifact is installed as
#           its `scripts/validation/meta_test_verification.sh` and run in the
#           background with TMPDIR pointed at the station; this guard polls the tree
#           every 10 ms and records whether it was EVER seen not-pristine (the
#           submodule directory absent, the gate bytes different from the baseline, or
#           a `.mut.bak` file present). Measured polarity (2026-12-22): the pre-fix
#           blob (`git:5b34751b0^:scripts/validation/meta_test_verification.sh`) is
#           seen not-pristine while it runs; the current file never is.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact is the meta-test of the verification
#                 gate (it names run_verification.sh and the submodules directory).
#             C0  the fake tree's own gate passes before any mutation, so a later
#                 meta-test failure is not a sandbox that cannot run the gate.
#             N0  positive needle: the watcher MUST call a tree whose submodule was
#                 renamed NOT pristine, so a quiet artifact later is a measurement and
#                 not a dead watcher.
#             N1  golden-FALSE carrier: the watcher MUST call an untouched tree
#                 pristine, so an "arm everything" watcher cannot pass this guard.
#             N2  determinism: the artifact run is repeated and must agree (§11.4.50).
#
# Usage   : con158_meta_test_tree_unchanged_live.sh [--artifact <path>]
#           --artifact  the meta-test under test. Default: this repository's
#                       `scripts/validation/meta_test_verification.sh`. The custody
#                       pair points this at the file the live deployment target
#                       installed, so the guard grades the DEPLOYED bytes.
#
# Inputs  : the artifact file; the repository's `scripts/validation/run_verification.sh`
#           (the real gate the meta-test exercises); git, timeout, sha256sum, cmp;
#           scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Verdict-bearing
#           lines carry a case id and a fixed word, never a temporary path or a poll
#           count, so three iterations are byte-identical apart from the one
#           ARTIFACT_SHA256 line, which is evidence, not verdict.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 the artifact or a prerequisite is unusable (a PASS there would be a
#           bluff, §11.4.3).
# Side-effects: one mktemp station under $TMPDIR (fake trees, the meta-test's TMPDIR),
#           removed on exit through `safe_rm_rf` (§11.4.287). The real repository and
#           the deployment root are never written.
# Deps    : bash, git, timeout, sha256sum, cmp, mktemp.
# Cross-refs: CON-158 (the item), the subject
#           `scripts/validation/meta_test_verification.sh`, its pre-fix revision
#           `5b34751b0^`, `scripts/validation/run_verification.sh` (the gate),
#           `scripts/validation/test_meta_test_verification_r1_regression.sh` (the
#           item's own, far larger regression test),
#           `scripts/custody/probes/live_artifact_probe.sh` and `live_items.tsv` (the
#           live target driver and its per-item row),
#           `docs/scripts/con158_meta_test_tree_unchanged_live.md` (the §11.4.18
#           guide); §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292,
#           §11.4.273 / §11.4.201(6)(7), §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/validation/meta_test_verification.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in git timeout sha256sum cmp mktemp; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

GATE="${REPO}/scripts/validation/run_verification.sh"
[ -f "$GATE" ] || { echo "VERDICT: FAIL the real verification gate is absent: $GATE"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con158-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── E0: the artifact is the meta-test of the verification gate ─────────────
if grep -q 'run_verification.sh' "$ARTIFACT" 2>/dev/null && grep -q 'submodules' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact names run_verification.sh and the submodules directory, so it is the CON-158 subject"
else
    bad "E0: the artifact does not name run_verification.sh and submodules" "refusing to grade a file that is not the meta-test"
fi

# mktree DIR: a fake constitution tree whose gate passes (the real gate, one directory per required submodule).
mktree() {
    local d="$1" s p
    mkdir -p "$d/scripts/validation" "$d/submodules"
    cp "$ARTIFACT" "$d/scripts/validation/meta_test_verification.sh"
    cp "$GATE" "$d/scripts/validation/run_verification.sh"
    for s in $(sed -n '/^REQUIRED_SUBMODULES=(/,/^)/p' "$GATE" | grep -o '"[^"]*"' | tr -d '"'); do mkdir -p "$d/submodules/$s"; done
    for p in $(grep -oE '\[ -f [A-Za-z0-9_./-]+ \]' "$GATE" | awk '{print $3}' | sort -u); do
        mkdir -p "$d/submodules/$(dirname "$p")"; printf 'x\n' > "$d/submodules/$p"
    done
    git -c init.defaultBranch=main init --quiet "$d" >/dev/null 2>&1 || return 1
    git -C "$d" add -A >/dev/null 2>&1 || return 1
    git -C "$d" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit --quiet -m base >/dev/null 2>&1 || return 1
}

# pristine DIR: 0 when the tree is exactly the committed one (submodule present, gate bytes
# equal to the real gate, no .mut.bak anywhere). Cheap enough to poll every 10 ms.
pristine() {
    local d="$1"
    [ -d "$d/submodules/verification" ] || return 1
    cmp -s "$d/scripts/validation/run_verification.sh" "$GATE" || return 1
    compgen -G "$d/submodules/*.mut.bak" >/dev/null 2>&1 && return 1
    compgen -G "$d/scripts/validation/*.mut.bak" >/dev/null 2>&1 && return 1
    return 0
}

# run_watched DIR LABEL: run the installed meta-test in DIR in the background and poll DIR every
# 10 ms; sets WATCH_RC (the meta-test's exit) and WATCH_SEEN (1 when the tree was ever not pristine).
run_watched() {
    local d="$1" tt="${STATION}/tt-$2" pid
    mkdir -p "$tt"
    WATCH_SEEN=0
    TMPDIR="$tt" timeout -k 5 150 bash "$d/scripts/validation/meta_test_verification.sh" >"${STATION}/out-$2.txt" 2>&1 &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        pristine "$d" || WATCH_SEEN=1
        sleep 0.01
    done
    wait "$pid"; WATCH_RC=$?
    pristine "$d" || WATCH_SEEN=1
}

T1="${STATION}/t1"
mktree "$T1" || { echo "VERDICT: FAIL could not build the fake constitution tree"; exit 2; }

# C0: the fake tree's own gate passes before any mutation.
if bash "$T1/scripts/validation/run_verification.sh" >/dev/null 2>&1; then
    ok "C0: control -- the fake tree's real gate passes before any mutation"
else
    bad "C0: the fake tree's gate fails before any mutation" "the sandbox cannot run the gate, so the meta-test result would mean nothing"
fi

# N0 / N1: the watcher has to see both polarities.
T0="${STATION}/tneedle"
mktree "$T0" || { echo "VERDICT: FAIL could not build the needle tree"; exit 2; }
if pristine "$T0"; then
    ok "N1: golden-FALSE carrier -- an untouched tree is called pristine, so the watcher does not arm everything"
else
    bad "N1: the watcher called an untouched tree not pristine" "the watcher would fail every artifact (§11.4.201(1))"
fi
mv -- "$T0/submodules/verification" "$T0/submodules/verification.mut.bak"
if pristine "$T0"; then
    bad "N0: the watcher called a tree with a renamed submodule pristine" "a quiet artifact would mean nothing (§11.4.201(6))"
else
    ok "N0: positive needle -- a tree whose submodule was renamed is called not pristine"
fi

# A0: the defect surface — the artifact must never change the checked tree while it runs.
run_watched "$T1" a0
if [ "$WATCH_RC" -eq 0 ]; then
    ok "A0a: the meta-test exits 0 on the fake tree"
else
    bad "A0a: the meta-test exited ${WATCH_RC} on the fake tree" "see out-a0 (tail: $(tail -n 2 "${STATION}/out-a0.txt" 2>/dev/null | tr '\n' '|'))"
fi
if [ "$WATCH_SEEN" -eq 0 ]; then
    ok "A0b: the checked tree was pristine at every moment of the run (no rename, no in-place edit, no .mut.bak)"
else
    bad "A0b: the checked tree was seen NOT pristine while the meta-test ran" "the CON-158 defect: it renamed a submodule or edited the tracked gate in place"
fi
first_seen="$WATCH_SEEN"

# N2: determinism — the same observation twice must agree.
run_watched "$T1" a1
if [ "$WATCH_SEEN" -eq "$first_seen" ] && { [ "$WATCH_RC" -eq 0 ] || [ "$first_seen" -ne 0 ]; }; then
    ok "N2: the live observation is repeatable"
else
    bad "N2: the live observation is not repeatable" "first seen=${first_seen}, second seen=${WATCH_SEEN}, second rc=${WATCH_RC} (§11.4.50)"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed meta-test left the checked tree pristine at every moment of a live run)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1

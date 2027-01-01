#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# scripts/custody/record_custody_pairs_tree_subject_test.sh
#
# Purpose : prove, end to end and LIVE (real recorder, real probe, real target
#           process, real guard, real git history), that the custody recorder can
#           fingerprint and observe an item whose fixed subject is a DIRECTORY
#           (CON-252: docs/optimization/.mermaid_assets). Reproduce-first
#           (§11.4.292): case X0 runs the UNEXTENDED target (the tree at
#           b6a9252b9, before this change) and must FAIL, then the extended one
#           must pass; three target-level mutants must each be killed.
# Usage   : record_custody_pairs_tree_subject_test.sh
# Cases   : X0  the pre-extension target cannot observe the directory (RED)
#           X1  `record_custody_pairs.sh --check --item CON-252` (runtime class)
#               observes RED exit!=0, CTL exit 0, GREEN exit 0 x3 on DISTINCT
#               on-target fingerprints
#           X2  the fingerprints the LIVE target reported equal an INDEPENDENT
#               computation (tree_fingerprint.py over the working tree, and over
#               the pre-fix directory materialised with `git archive`)
#           X3  the guard command the target returned really fails on the
#               pre-fix directory (7 images) and passes on the current (9)
#           XM1 target fingerprints a name list instead of contents  -> killed
#           XM2 target deploys the working tree for the pre-fix phase -> killed
#           XM3 target never swaps the deployed directory in           -> killed
# Inputs  : the repository this script lives in (git history must hold
#           85d5e3a0f and b6a9252b9).
# Outputs : PASS/FAIL/KILLED/SURVIVED lines and a final `VERDICT:` line.
# Exit    : 0 all cases passed and all mutants killed | 1 otherwise | 2 cannot run.
# Side-effects: one mktemp station plus one detached target process, stopped on
#           exit; nothing is written to docs/custody.db, config/custody_ratchet.tsv
#           or the tracker (the recorder runs with --check only).
# Deps    : bash, python3, git, tar; scripts/lib/safe_rm.sh.
# Cross-refs: docs/scripts/record_custody_pairs_tree_subject_test.md (§11.4.18
#           guide), tree_fingerprint_test.sh, §11.4.115(F), §11.4.226, §11.4.289,
#           §11.4.292, §1.1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "${HERE}/../.." && pwd)"
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load safe_rm.sh"; exit 2; }
for b in python3 git tar; do command -v "$b" >/dev/null 2>&1 || { echo "VERDICT: FAIL $b is missing"; exit 2; }; done
git -C "$REPO" cat-file -e 85d5e3a0f^{commit} 2>/dev/null && git -C "$REPO" cat-file -e b6a9252b9^{commit} 2>/dev/null \
    || { echo "VERDICT: FAIL the history lacks 85d5e3a0f / b6a9252b9 (shallow clone?)"; exit 2; }
ST="$(mktemp -d "${TMPDIR:-/tmp}/rcpTree.XXXXXX")" || { echo "VERDICT: FAIL no station"; exit 2; }
SUBJ="docs/optimization/.mermaid_assets"
GUARD="scripts/custody/guards/con252_mermaid_assets_complete_live.sh"
PROBE="${REPO}/scripts/custody/probes/live_artifact_probe.sh"
pass=0; fail=0
ok()  { echo "PASS $1"; pass=$((pass + 1)); }
bad() { echo "FAIL $1 | $2"; fail=$((fail + 1)); }

# one private table + deployment root per scenario; the target under test is named by $2
scenario() { # $1 name, $2 target py ('' = the real one) -> sets T_DATA T_ROOT T_ENV
    T_ROOT="${ST}/$1/root"; mkdir -p "${ST}/$1" || return 1
    T_DATA="${ST}/$1/items.tsv"
    printf 'CON-252\t%s\t%s\t85d5e3a0f\t%s\n' "$SUBJ" "$GUARD" "$T_ROOT" >"$T_DATA"
    T_ENV="env CUSTODY_LIVE_ITEM=CON-252 CUSTODY_LIVE_DATA=${T_DATA} CUSTODY_LIVE_TARGET_TIMEOUT=30"
    [ -z "$2" ] || T_ENV="${T_ENV} CUSTODY_LIVE_TARGET_PY=$2"
}
stop_target() { bash -c "${T_ENV} bash ${PROBE} --stop" >/dev/null 2>&1; }
run_recorder() { # -> REC_OUT REC_RC
    REC_OUT="$(nice -n 15 bash "${REPO}/scripts/custody/record_custody_pairs.sh" --check --item CON-252 \
        --evidence-class runtime --runtime-probe "${T_ENV} bash ${PROBE}" 2>&1)"; REC_RC=$?
}
cleanup() { stop_target; safe_rm_rf "${ST:?}" >/dev/null 2>&1; }
trap cleanup EXIT

# ── X0: the unextended target (tree at b6a9252b9) ────────────────────────────
mkdir -p "${ST}/orig" && git -C "$REPO" show "b6a9252b9:scripts/custody/probes/live_artifact_target.py" >"${ST}/orig/target.py" \
    && scenario orig "${ST}/orig/target.py" || { echo "VERDICT: FAIL cannot stage the original target"; exit 2; }
run_recorder; stop_target
if [ "$REC_RC" -ne 0 ] && printf '%s' "$REC_OUT" | grep -q 'PAIR: CON-252 FAIL'; then
    ok "X0 the unextended target cannot observe the directory subject (RED reproduced)"
else bad X0 "the original target was expected to fail, rc=${REC_RC}"; fi

# ── X1..X3: the real, extended target ────────────────────────────────────────
scenario real "" || exit 2
run_recorder
if [ "$REC_RC" -eq 0 ] && printf '%s' "$REC_OUT" | grep -Eq 'PAIR: CON-252 OK class=runtime red_rc=[1-9][0-9]* ctl_rc=0 green_rc=0x3 '; then
    ok "X1 --check --item CON-252 observes RED!=0, CTL=0, GREEN=0 x3 in runtime class"
else bad X1 "rc=${REC_RC}: $(printf '%s' "$REC_OUT" | tail -2 | tr '\n' ' ')"; fi

probe_field() { bash -c "${T_ENV} bash ${PROBE} $1" 2>/dev/null; }
RED_OUT="$(probe_field red)"
GC_RED="$(printf '%s\n' "$RED_OUT" | sed -n 's/^guard_cmd=//p' | head -1)"
bash -c "$GC_RED" >/dev/null 2>&1; rr=$?   # run while the PRE-fix tree is the deployed one
GREEN_OUT="$(probe_field green)"
RED_FP="$(printf '%s\n' "$RED_OUT" | sed -n 's/^fingerprint=//p' | head -1)"
GREEN_FP="$(printf '%s\n' "$GREEN_OUT" | sed -n 's/^fingerprint=//p' | head -1)"
mkdir -p "${ST}/prefix" && git -C "$REPO" archive 85d5e3a0f^ "$SUBJ" | tar -x -C "${ST}/prefix" 2>/dev/null
WANT_RED="$(python3 -I "${HERE}/tree_fingerprint.py" "${ST}/prefix/${SUBJ}" 2>/dev/null)"
WANT_GREEN="$(python3 -I "${HERE}/tree_fingerprint.py" "${REPO}/${SUBJ}" 2>/dev/null)"
if [ -n "$WANT_RED" ] && [ -n "$WANT_GREEN" ] && [ "$RED_FP" = "$WANT_RED" ] && [ "$GREEN_FP" = "$WANT_GREEN" ] && [ "$RED_FP" != "$GREEN_FP" ]; then
    ok "X2 the live target's fingerprints equal the independent tree hashes and differ"
else bad X2 "red=${RED_FP} want=${WANT_RED} green=${GREEN_FP} want=${WANT_GREEN}"; fi

GC_GREEN="$(printf '%s\n' "$GREEN_OUT" | sed -n 's/^guard_cmd=//p' | head -1)"
bash -c "$GC_GREEN" >/dev/null 2>&1; gr=$?
if [ -n "$GC_RED" ] && [ "$rr" -ne 0 ] && [ "$gr" -eq 0 ]; then ok "X3 the returned guard command fails on 7 images and passes on 9"
else bad X3 "red rc=${rr} green rc=${gr}"; fi
stop_target

# ── target mutants: each must make the suite's key assertions fail ───────────
mutant() { # $1 id, $2 old, $3 new
    local id="$1"
    mkdir -p "${ST}/${id}/probes" || return 2
    cp "${HERE}/tree_fingerprint.py" "${ST}/${id}/tree_fingerprint.py"
    python3 -I - "${HERE}/probes/live_artifact_target.py" "${ST}/${id}/probes/live_artifact_target.py" "$2" "$3" <<'PY' || return 2
import sys
src = open(sys.argv[1], encoding="utf-8").read()
if src.count(sys.argv[3]) != 1:
    sys.exit("anchor count %d" % src.count(sys.argv[3]))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(sys.argv[3], sys.argv[4], 1))
PY
    scenario "$id" "${ST}/${id}/probes/live_artifact_target.py" || return 2
    run_recorder
    local verdict_ok=1
    if [ "$REC_RC" -eq 0 ] && printf '%s' "$REC_OUT" | grep -Eq 'PAIR: CON-252 OK class=runtime'; then
        local r g rf gf
        r="$(probe_field red | sed -n 's/^fingerprint=//p' | head -1)"; g="$(probe_field green | sed -n 's/^fingerprint=//p' | head -1)"
        [ "$r" = "$WANT_RED" ] && [ "$g" = "$WANT_GREEN" ] && verdict_ok=0
    fi
    stop_target
    if [ "$verdict_ok" -eq 0 ]; then echo "SURVIVED ${id}"; fail=$((fail + 1)); else echo "KILLED ${id}"; pass=$((pass + 1)); fi
}
mutant XM1 'fingerprint = _load_tree_fingerprint().tree_fingerprint(self.artifact)' \
    'fingerprint = hashlib.sha256(str(sorted(os.listdir(self.artifact))).encode()).hexdigest()'
mutant XM2 'return self._git_tree_files(rev, rel), f"git:{rev}:{rel}"' \
    'return self._dir_files(os.path.join(self.repo, rel)), f"git:{rev}:{rel}"'
mutant XM3 '        os.rename(incoming, target)
' '        pass
'

echo ""
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS (${pass} checks, 3 of 3 target mutants killed)"; exit 0; fi
echo "VERDICT: FAIL (${fail} failed, ${pass} passed)"; exit 1

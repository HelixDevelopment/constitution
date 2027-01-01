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
#               re-implementation of the tree-v1 scheme (inline, not tree_fingerprint.py) over the working tree, and over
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
git -C "$REPO" cat-file -e "85d5e3a0f^{commit}" 2>/dev/null && git -C "$REPO" cat-file -e "b6a9252b9^{commit}" 2>/dev/null \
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
REAL_REC_OUT="$REC_OUT"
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
# an INDEPENDENT re-implementation of the documented "tree-v1" scheme (not tree_fingerprint.py)
indep_tree() { python3 -I - "$1" <<'PYEOF'
import hashlib, os, sys
root = sys.argv[1]
rows = []
for d, _dirs, files in os.walk(root):
    for f in files:
        p = os.path.join(d, f)
        rows.append((os.path.relpath(p, root).replace(os.sep, "/").encode(), hashlib.sha256(open(p, "rb").read()).hexdigest()))
rows.sort(key=lambda r: r[0])
h = hashlib.sha256(b"tree-v1\n" + b"%d\n" % len(rows))
for rel, sha in rows:
    h.update(rel + b"\0" + sha.encode() + b"\n")
print(h.hexdigest())
PYEOF
}
WANT_RED="$(indep_tree "${ST}/prefix/${SUBJ}")"
WANT_GREEN="$(indep_tree "${REPO}/${SUBJ}")"
if [ -n "$WANT_RED" ] && [ -n "$WANT_GREEN" ] && [ "$RED_FP" = "$WANT_RED" ] && [ "$GREEN_FP" = "$WANT_GREEN" ] && [ "$RED_FP" != "$GREEN_FP" ]; then
    ok "X2 the live target's fingerprints equal the independent tree hashes and differ"
else bad X2 "red=${RED_FP} want=${WANT_RED} green=${GREEN_FP} want=${WANT_GREEN}"; fi

GC_GREEN="$(printf '%s\n' "$GREEN_OUT" | sed -n 's/^guard_cmd=//p' | head -1)"
bash -c "$GC_GREEN" >/dev/null 2>&1; gr=$?
if [ -n "$GC_RED" ] && [ "$rr" -ne 0 ] && [ "$gr" -eq 0 ]; then ok "X3 the returned guard command fails on 7 images and passes on 9"
else bad X3 "red rc=${rr} green rc=${gr}"; fi
stop_target

# ── direct target checks (reviewer F1/F3): driven over the wire, no recorder ──
dt_req() { # $1 socket, $2 request line -> the target's answer on stdout
    python3 -I - "$1" "$2" <<'PYEOF'
import socket, sys
c = socket.socket(socket.AF_UNIX); c.settimeout(60); c.connect(sys.argv[1]); c.sendall((sys.argv[2] + "\n").encode())
b = b""
while True:
    d = c.recv(65536)
    if not d:
        break
    b += d
sys.stdout.write(b.decode("utf-8", "replace"))
PYEOF
}
dt_start() { # $1 scenario dir, $2 target py, $3 repo, $4 artifact-rel -> DT_SOCK (the target owns $1/root)
    DT_SOCK="$1/t.sock"; DT_PY="$2"; DT_ART="$4"
    mkdir -p "$1/root" || return 1
    setsid python3 -I "$2" --root "$1/root" --repo "$3" --artifact-rel "$4" --socket "$DT_SOCK" --idle-timeout 120 >"$1/target.log" 2>&1 &
    local n=0; while [ ! -S "$DT_SOCK" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
    [ -S "$DT_SOCK" ]
}
dt_stop() { python3 -I "$DT_PY" --root "${DT_SOCK%/*}/root" --artifact-rel "$DT_ART" --socket "$DT_SOCK" --stop >/dev/null 2>&1; }

# a private git repo holding a tree with a SYMLINK entry (mode 120000) and a plain tree
mkdir -p "${ST}/dtrepo/linkdir" "${ST}/dtrepo/plain" || exit 2
printf 'real\n' >"${ST}/dtrepo/linkdir/real"; ln -s real "${ST}/dtrepo/linkdir/ln"; printf 'f\n' >"${ST}/dtrepo/plain/f"
git -C "${ST}/dtrepo" init -q && git -C "${ST}/dtrepo" add -A \
    && git -C "${ST}/dtrepo" -c core.hooksPath=/dev/null -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m seed \
    || { echo "VERDICT: FAIL cannot build the private git repo"; exit 2; }

# X4 (F1, data safety): a SYMLINKED PARENT inside --root must not let a deploy delete outside the root.
# $1 target py; returns 0 when the deploy was refused AND the outside files are intact.
direct_x4() {
    local d="${ST}/dx4_$$_${RANDOM}"; mkdir -p "$d/victim/assets" "$d/victim/assets.incoming/keep" "$d/src" "$d/root" || return 2
    printf 'precious\n' >"$d/victim/assets/precious"; printf 'precious\n' >"$d/victim/assets.incoming/keep/precious"; printf 'n\n' >"$d/src/f"
    ln -s ../victim "$d/root/docs"
    dt_start "$d" "$1" "$REPO" docs/assets || return 2
    local out; out="$(dt_req "$DT_SOCK" "deploy file:$d/src")"; dt_stop
    local intact=1; [ -f "$d/victim/assets/precious" ] && [ -f "$d/victim/assets.incoming/keep/precious" ] && intact=0
    case "$out" in *status=deploy-refused*) [ "$intact" -eq 0 ] && return 0 ;; esac
    return 1
}
# X5 (F3/H3): a git tree holding a SYMLINK blob must be refused, never deployed as a regular file.
direct_x5() {
    local d="${ST}/dx5_$$_${RANDOM}"; mkdir -p "$d" || return 2
    dt_start "$d" "$1" "${ST}/dtrepo" docs/assets || return 2
    local bad good; bad="$(dt_req "$DT_SOCK" "deploy git:HEAD:linkdir")"; good="$(dt_req "$DT_SOCK" "deploy git:HEAD:plain")"; dt_stop
    case "$bad" in *status=deploy-refused*) ;; *) return 1 ;; esac
    case "$good" in *fingerprint=*) return 0 ;; esac
    return 1
}
direct_x4 "${HERE}/probes/live_artifact_target.py"; r4=$?
[ "$r4" -eq 0 ] && ok "X4 a symlinked parent inside --root cannot redirect a deploy's deletes outside it" || bad X4 "rc=${r4}"
direct_x5 "${HERE}/probes/live_artifact_target.py"; r5=$?
[ "$r5" -eq 0 ] && ok "X5 a git tree holding a symlink blob is refused, a plain tree still deploys" || bad X5 "rc=${r5}"

# X7/X8 (F6): a FIFO inside a deployed directory is refused instead of blocking the target; a refused
# file-over-directory deploy leaves no `.incoming` sibling behind
d7="${ST}/dx7"; mkdir -p "$d7/src" "$d7/root/docs/assets" || exit 2
printf 'n\n' >"$d7/src/f"; mkfifo "$d7/src/pipe"
printf 'one\n' >"$d7/onefile"
dt_start "$d7" "${HERE}/probes/live_artifact_target.py" "$REPO" docs/assets || exit 2
o7="$(dt_req "$DT_SOCK" "deploy file:$d7/src")"
o8="$(dt_req "$DT_SOCK" "deploy file:$d7/onefile")"; dt_stop
case "$o7" in *status=deploy-refused*) ok "X7 a FIFO inside a deployed directory is refused, not blocked on" ;; *) bad X7 "answer: ${o7:-none}" ;; esac
case "$o8" in *status=deploy-refused*) [ ! -e "$d7/root/docs/assets.incoming" ] && ok "X8 a refused file-over-directory deploy leaves no .incoming sibling" || bad X8 "assets.incoming left behind" ;; *) bad X8 "answer: ${o8:-none}" ;; esac

# X6 (F3/H1): the recorder's own directory fingerprint (the audit field) equals an independent computation
AUDIT_FP="$(printf '%s\n' "$REAL_REC_OUT" | sed -n 's/.* subject_fp=\([0-9a-f]\{64\}\).*/\1/p' | head -1)"
WANT_AUDIT="$(python3 -I - "$SUBJ" "$WANT_GREEN" <<'PYEOF'
import hashlib, sys
print(hashlib.sha256(("%s\ttree:%s\n" % (sys.argv[1], sys.argv[2])).encode()).hexdigest())
PYEOF
)"
if [ -n "$AUDIT_FP" ] && [ "$AUDIT_FP" = "$WANT_AUDIT" ]; then ok "X6 the recorder's directory fingerprint equals the independent computation"
else bad X6 "got '${AUDIT_FP}' want '${WANT_AUDIT}'"; fi

# ── target mutants: each must make the suite's key assertions fail ───────────
mutant() { # $1 id, $2 old, $3 new
    local id="$1"
    mkdir -p "${ST}/${id}/probes" || return 2
    cp "${HERE}/tree_fingerprint.py" "${ST}/${id}/tree_fingerprint.py"
    python3 -I - "${HERE}/probes/live_artifact_target.py" "${ST}/${id}/probes/live_artifact_target.py" "$2" "$3" <<'PY' || { echo "VERDICT: FAIL mutant ${id} anchor count != 1"; exit 2; }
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
        local r g
        r="$(probe_field red | sed -n 's/^fingerprint=//p' | head -1)"; g="$(probe_field green | sed -n 's/^fingerprint=//p' | head -1)"
        [ "$r" = "$WANT_RED" ] && [ "$g" = "$WANT_GREEN" ] && verdict_ok=0
    fi
    stop_target
    if [ "$verdict_ok" -eq 0 ]; then echo "SURVIVED ${id}"; fail=$((fail + 1)); else echo "KILLED ${id}"; pass=$((pass + 1)); fi
}
# source-file mutator shared by the direct and recorder mutants: $1 src, $2 dst, $3 old, $4 new
mutate_file() {
    python3 -I - "$1" "$2" "$3" "$4" <<'PYEOF' || return 2
import sys
src = open(sys.argv[1], encoding="utf-8").read()
if src.count(sys.argv[3]) != 1:
    sys.exit("anchor count %d" % src.count(sys.argv[3]))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(sys.argv[3], sys.argv[4], 1))
PYEOF
}
# direct mutants: the mutated target must FAIL X4 or X5 (the reviewer's H2 and H3)
direct_mutant() { # $1 id, $2 old, $3 new
    local id="$1" rc4 rc5
    mkdir -p "${ST}/${id}/probes" || return 2
    cp "${HERE}/tree_fingerprint.py" "${ST}/${id}/tree_fingerprint.py"
    mutate_file "${HERE}/probes/live_artifact_target.py" "${ST}/${id}/probes/live_artifact_target.py" "$2" "$3" \
        || { echo "VERDICT: FAIL mutant ${id} anchor count != 1"; exit 2; }
    direct_x4 "${ST}/${id}/probes/live_artifact_target.py"; rc4=$?
    direct_x5 "${ST}/${id}/probes/live_artifact_target.py"; rc5=$?
    if [ "$rc4" -eq 0 ] && [ "$rc5" -eq 0 ]; then echo "SURVIVED ${id}"; fail=$((fail + 1)); else echo "KILLED ${id}"; pass=$((pass + 1)); fi
}
# recorder mutant (the reviewer's H1): the directory branch of fingerprint() returns a constant
recorder_mutant() { # $1 id, $2 old, $3 new
    local id="$1"
    mkdir -p "${ST}/${id}" || return 2
    cp "${HERE}/tree_fingerprint.py" "${ST}/${id}/tree_fingerprint.py"
    mutate_file "${HERE}/record_custody_pairs.sh" "${ST}/${id}/record_custody_pairs.sh" "$2" "$3" \
        || { echo "VERDICT: FAIL mutant ${id} anchor count != 1"; exit 2; }
    scenario "$id" "" || return 2
    local out; out="$(CUSTODY_ROOT="$REPO" nice -n 15 bash "${ST}/${id}/record_custody_pairs.sh" --check --item CON-252 \
        --evidence-class runtime --runtime-probe "${T_ENV} bash ${PROBE}" 2>&1)"
    stop_target
    local got; got="$(printf '%s\n' "$out" | sed -n 's/.* subject_fp=\([0-9a-f]\{64\}\).*/\1/p' | head -1)"
    if [ -n "$got" ] && [ "$got" = "$WANT_AUDIT" ]; then echo "SURVIVED ${id}"; fail=$((fail + 1)); else echo "KILLED ${id}"; pass=$((pass + 1)); fi
}
mutant XM1 'fingerprint = _load_tree_fingerprint().tree_fingerprint(self.artifact)' \
    'fingerprint = hashlib.sha256(str(sorted(os.listdir(self.artifact))).encode()).hexdigest()'
mutant XM2 'return self._git_tree_files(rev, rel), f"git:{rev}:{rel}"' \
    'return self._dir_files(os.path.join(self.repo, rel)), f"git:{rev}:{rel}"'
mutant XM3 '        os.rename(self._within_root(incoming), self._within_root(target))
' '        pass
'

direct_mutant XM4 'if not real.startswith(self.real_root + os.sep) or real == self.real_root:' 'if False:'
direct_mutant XM5 'if kind != "blob" or mode not in ("100644", "100755"):' 'if kind != "blob":'
recorder_mutant RM1 'tree_hex="$(python3 -I "${HERE}/tree_fingerprint.py" "$1" 2>/dev/null)" || return 1' 'tree_hex="deadbeef"'

echo ""
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS (${pass} checks, 6 of 6 mutants killed: 3 target, 2 direct, 1 recorder)"; exit 0; fi
echo "VERDICT: FAIL (${fail} failed, ${pass} passed)"; exit 1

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
#           X4..X9 (PR 208 rounds 1-2): a symlinked parent cannot redirect a delete; a
#               git symlink blob is refused; a FIFO is refused; the recorder's audit
#               fingerprint equals an independent one and a subject it cannot
#               fingerprint refuses the pair
#           W1..W10 writes are contained: a planted symlink / hard link at
#               <artifact>.incoming, inside a --mirror destination, at
#               target.identity, a sibling-prefix directory (`root-evil` next to
#               `root`), an unreadable source sub-directory, and the install paths
#               `.` `..` and empty; X0b reproduces the RED on round-1 head 15043abba
#           W11 W12 W13 (round 4) a --mirror deploy into an EMPTY existing root and into a
#               MISSING root copies the bytes and keeps every file mode (755/640/600);
#               a FIFO inside a mirror source is refused at once
#           RV1 RV2 RV3 (round 4) modes not kept / root-creation fix removed / regular-file
#               check removed -> killed
#           XM4 XM5 WM1 WM3 WM4 WM5 WM6 WM7 WM8 (target) and RM1 RM2 (recorder) mutants
#               -> every one killed; a stale anchor exits 2, never skips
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
import os
c = socket.socket(socket.AF_UNIX); c.settimeout(float(os.environ.get("DT_TIMEOUT", "60"))); c.connect(sys.argv[1]); c.sendall((sys.argv[2] + "\n").encode())
b = b""
while True:
    d = c.recv(65536)
    if not d:
        break
    b += d
sys.stdout.write(b.decode("utf-8", "replace"))
PYEOF
}
dt_start() { # $1 scenario dir, $2 target py, $3 repo, $4 artifact-rel, [extra target args] -> DT_SOCK (the target owns $1/root)
    DT_SOCK="$1/t.sock"; DT_PY="$2"; DT_ART="$4"
    mkdir -p "$1/root" || return 1
    local d="$1" py="$2" repo="$3" art="$4"; shift 4
    setsid python3 -I "$py" --root "$d/root" --repo "$repo" --artifact-rel "$art" --socket "$DT_SOCK" --idle-timeout 120 "$@" >"$d/target.log" 2>&1 &
    local n=0; while [ ! -S "$DT_SOCK" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
    [ -S "$DT_SOCK" ]
}
dt_stop() { python3 -I "$DT_PY" --root "${DT_SOCK%/*}/root" --artifact-rel "${DT_ART:-x}" --socket "$DT_SOCK" --stop >/dev/null 2>&1; }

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


# ── W1..W10 (PR 208 round 2, R2-1/R2-2): WRITES are contained as well as deletes ──────────────
# Each case plants a symlink / hard link / sibling directory, drives a deploy over the wire and
# requires the file OUTSIDE --root to keep its bytes. wcase returns 0 = SAFE (outside intact), 1 =
# the target wrote outside --root, 2 = the case could not run. $1 case id, $2 target py.
wcase() {
    local id="$1" py="$2" d="${ST}/w_${1}_$$_${RANDOM}"
    mkdir -p "$d/victim" "$d/src" "$d/repo/scripts/lib" "$d/root-evil/assets" || return 2
    printf 'precious\n' >"$d/victim/precious"; printf 'precious\n' >"$d/root-evil/assets/precious"
    printf 'new\n' >"$d/src/f"; printf 'new\n' >"$d/one"; printf 'MIRROR\n' >"$d/repo/scripts/lib/a.sh"
    local art="art" spec="file:$d/one" extra=() ; local -a chk=("$d/victim/precious")
    mkdir -p "$d/root" || return 2
    case "$id" in
        W1) ln -s ../victim/precious "$d/root/art.incoming" ;;
        W2) ln "$d/victim/precious" "$d/root/art.incoming" ;;
        W3) mkdir -p "$d/root/scripts"; ln -s ../../victim "$d/root/scripts/lib"; printf 'precious\n' >"$d/victim/a.sh"; chk+=("$d/victim/a.sh"); extra=(--mirror scripts) ;;
        W4) mkdir -p "$d/root/scripts/lib"; ln -s ../../../victim/precious "$d/root/scripts/lib/a.sh"; extra=(--mirror scripts) ;;
        W4b) mkdir -p "$d/root/scripts/lib"; ln "$d/victim/precious" "$d/root/scripts/lib/a.sh"; extra=(--mirror scripts) ;;
        W5) ln -s ../victim/precious "$d/root/target.identity" ;;
        W6) ln -s ../root-evil "$d/root/docs"; art="docs/assets"; spec="file:$d/src"; mkdir -p "$d/root-evil/assets.incoming/keep"
            printf 'precious\n' >"$d/root-evil/assets.incoming/keep/precious"; chk+=("$d/root-evil/assets/precious" "$d/root-evil/assets.incoming/keep/precious") ;;
        W9) mkdir -p "$d/other" "$d/root/scripts"; ln -s ../other "$d/root/scripts/lib"; extra=(--mirror scripts) ;;
        W10) art="assets"; extra=(--mirror "scripts:../victim") ; printf 'precious\n' >"$d/victim/a.sh"; chk+=("$d/victim/a.sh") ;;
        *) return 2 ;;
    esac
    dt_start "$d" "$py" "$d/repo" "$art" "${extra[@]}" || return 2
    local out; out="$(dt_req "$DT_SOCK" "deploy ${spec}")"; dt_stop
    WOUT="$out"; local f
    for f in "${chk[@]}"; do [ "$(cat "$f" 2>/dev/null)" = "precious" ] || return 1; done
    case "$id" in W9) [ -z "$(ls -A "$d/other" 2>/dev/null)" ] || return 1 ;; esac
    return 0
}
# W7: an UNREADABLE sub-directory in a deployed source dir must refuse, not deploy a partial tree
wcase_unreadable() { # $1 target py -> 0 refused, 1 deployed a partial tree
    local d="${ST}/w7_$$_${RANDOM}"; mkdir -p "$d/src/sub" "$d/root" || return 2
    printf 'a\n' >"$d/src/a"; printf 'b\n' >"$d/src/sub/b"; chmod 000 "$d/src/sub"
    dt_start "$d" "$1" "$REPO" docs/assets || { chmod 755 "$d/src/sub"; return 2; }
    local out; out="$(dt_req "$DT_SOCK" "deploy file:$d/src")"; dt_stop; chmod 755 "$d/src/sub"
    case "$out" in *status=deploy-refused*) return 0 ;; esac
    return 1
}
# W8: artifact `.`, `..`, `` (empty) are refused EXPLICITLY (their own reason), never by a rename errno:
# once on the command line (exit 2, the target never starts) and once at the deploy (Target.handle)
wcase_artifact() { # $1 target py, $2 artifact-rel -> 0 explicit refusal on both routes
    local d="${ST}/w8_$$_${RANDOM}"; mkdir -p "$d/root" || return 2; printf 'n\n' >"$d/one"
    local cli; cli="$(python3 -I "$1" --root "$d/root" --repo "$REPO" --artifact-rel "$2" --socket "$d/s" --idle-timeout 5 2>&1)"; local crc=$?
    [ "$crc" -eq 2 ] && case "$cli" in *"strictly below --root"*) ;; *) return 1 ;; esac || return 1
    local api; api="$(python3 -I - "$1" "$d" "$2" <<'PYEOF'
import importlib.util, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("t", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
d = sys.argv[2]
t = m.Target(root=d + "/root", repo=d, artifact_rel=sys.argv[3], guard_template="sh {artifact}", mirrors=[], shell="", socket_path=d + "/s")
sys.stdout.write(t.handle("deploy file:" + d + "/one"))
PYEOF
)"
    case "$api" in *status=deploy-refused*"strictly below --root"*) return 0 ;; esac
    return 1
}

# ── W11/W12/W13 (PR 208 round 4, R3-1/R3-2/R3-3): a --mirror deploy must WORK, not only be contained ──
# W11 = mirror into an EMPTY EXISTING root, W12 = mirror into a root that does not exist yet (the target
# creates it); both must deploy, copy the mirrored bytes AND keep each file's mode (0755 / 0640 / 0600).
# W13 = a FIFO in a mirror source must be refused at once (not blocked on). mcase returns 0 = correct,
# 1 = wrong or refused, 2 = could not run. $1 case id, $2 target py.
mcase() {
    local id="$1" py="$2" d="${ST}/m_${1}_$$_${RANDOM}"
    mkdir -p "$d/repo/scripts/lib/sub" || return 2
    printf 'A\n' >"$d/repo/scripts/lib/a.sh"; chmod 755 "$d/repo/scripts/lib/a.sh"
    printf 'B\n' >"$d/repo/scripts/lib/sub/b.conf"; chmod 640 "$d/repo/scripts/lib/sub/b.conf"
    printf 'C\n' >"$d/repo/scripts/c.key"; chmod 600 "$d/repo/scripts/c.key"
    printf 'n\n' >"$d/one"
    [ "$id" = W13 ] && { mkfifo "$d/repo/scripts/lib/pipe" || return 2; }
    DT_SOCK="$d/t.sock"; DT_PY="$py"; DT_ART="art"
    [ "$id" = W12 ] || mkdir -p "$d/root" || return 2
    setsid python3 -I "$py" --root "$d/root" --repo "$d/repo" --artifact-rel art --socket "$DT_SOCK" --idle-timeout 120 --mirror scripts >"$d/target.log" 2>&1 &
    local n=0; while [ ! -S "$DT_SOCK" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
    [ -S "$DT_SOCK" ] || return 2
    local out; out="$(DT_TIMEOUT=8 dt_req "$DT_SOCK" "deploy file:$d/one" 2>/dev/null)"
    [ "$id" = W13 ] && python3 -I -c 'import os,sys; os.close(os.open(sys.argv[1], os.O_RDWR))' "$d/repo/scripts/lib/pipe" 2>/dev/null
    dt_stop
    if [ "$id" = W13 ]; then case "$out" in *status=deploy-refused*) return 0 ;; esac; return 1; fi
    case "$out" in *status=deploy-refused*|"") return 1 ;; esac
    local m
    [ "$(cat "$d/root/scripts/lib/a.sh" 2>/dev/null)" = A ] && [ "$(cat "$d/root/scripts/lib/sub/b.conf" 2>/dev/null)" = B ] \
        && [ "$(cat "$d/root/scripts/c.key" 2>/dev/null)" = C ] || return 1
    [ "$(stat -c %a "$d/root/scripts/lib/a.sh")" = 755 ] && [ "$(stat -c %a "$d/root/scripts/lib/sub/b.conf")" = 640 ] \
        && [ "$(stat -c %a "$d/root/scripts/c.key")" = 600 ] || return 1
    return 0
}
wall() { # $1 target py -> sets WFAIL to the list of failing case ids
    WFAIL=""; local c r
    for c in W1 W2 W3 W4 W4b W5 W6 W9 W10; do wcase "$c" "$1"; r=$?; [ "$r" -eq 0 ] || WFAIL="${WFAIL} ${c}(rc${r})"; done
    wcase_unreadable "$1"; r=$?; [ "$r" -eq 0 ] || WFAIL="${WFAIL} W7(rc${r})"
    for c in . .. ""; do wcase_artifact "$1" "$c"; r=$?; [ "$r" -eq 0 ] || WFAIL="${WFAIL} W8[${c}](rc${r})"; done
    for c in W11 W12 W13; do mcase "$c" "$1"; r=$?; [ "$r" -eq 0 ] || WFAIL="${WFAIL} ${c}(rc${r})"; done
}
wall "${HERE}/probes/live_artifact_target.py"
[ -z "$WFAIL" ] && ok "W1-W13 no write, rename or delete leaves --root through a planted symlink / hard link / sibling prefix; refusals explicit; a --mirror deploy into an empty or missing root works with bytes and modes kept; a FIFO in a mirror source is refused" || bad "W1-W13" "failing:${WFAIL}"
# X0b: RED on the round-1 head (15043abba): the write cases W1 W2 W3 W4 W4b W5 must be UNSAFE there
if git -C "$REPO" cat-file -e "15043abba^{commit}" 2>/dev/null; then
    mkdir -p "${ST}/r1head/probes" && cp "${HERE}/tree_fingerprint.py" "${ST}/r1head/" \
        && git -C "$REPO" show "15043abba:scripts/custody/probes/live_artifact_target.py" >"${ST}/r1head/probes/live_artifact_target.py" || exit 2
    red_ids=""; for c in W1 W2 W3 W4 W4b W5; do wcase "$c" "${ST}/r1head/probes/live_artifact_target.py"; [ $? -eq 1 ] && red_ids="${red_ids} ${c}"; done
    [ "$red_ids" = " W1 W2 W3 W4 W4b W5" ] && ok "X0b the round-1 head (15043abba) wrote outside --root in W1 W2 W3 W4 W4b W5 (RED reproduced)" || bad X0b "RED on:${red_ids}"
else echo "SKIP X0b: 15043abba is not in this history"; fi

# X9 (R2-2 V6): a working-tree subject the recorder cannot fingerprint (here: a symlink inside the image
# directory of a FIXTURE root) REFUSES the pair; an ignored audit-fingerprint failure would record it.
# $1 recorder script (its directory holds tree_fingerprint.py) -> 0 refused with the reason, 1 accepted
audit_fp_refusal() {
    local rec="$1" fr="${ST}/x9_$$_${RANDOM}"
    mkdir -p "$fr/docs/optimization/.mermaid_assets" "$fr/scripts/custody/guards" "$fr/run/root" || return 2
    cp -a "${REPO}/scripts/lib" "$fr/scripts/" && cp -a "${REPO}/config" "$fr/" \
        && cp "${REPO}/${GUARD}" "$fr/${GUARD}" || return 2
    printf 'x\n' >"$fr/docs/optimization/.mermaid_assets/a"; ln -s a "$fr/docs/optimization/.mermaid_assets/ln"
    python3 -I - "$fr/docs/custody.db" "${REPO}/scripts/custody/custody_schema.sql" <<'PYEOF' || return 2
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.executescript(open(sys.argv[2], encoding="utf-8").read()); c.commit(); c.close()
PYEOF
    printf 'CON-252\t%s\t%s\t85d5e3a0f\t%s\n' "$SUBJ" "$GUARD" "$fr/run/root" >"$fr/items.tsv"
    local tenv="env CUSTODY_LIVE_ITEM=CON-252 CUSTODY_LIVE_DATA=$fr/items.tsv CUSTODY_LIVE_TARGET_TIMEOUT=30" out
    out="$(CUSTODY_ROOT="$fr" nice -n 15 bash "$rec" --check --item CON-252 --evidence-class runtime \
        --runtime-probe "${tenv} bash ${PROBE}" 2>&1)"
    bash -c "${tenv} bash ${PROBE} --stop" >/dev/null 2>&1
    case "$out" in *"could not fingerprint the working-tree subject"*) return 0 ;; esac
    return 1
}
audit_fp_refusal "${REPO}/scripts/custody/record_custody_pairs.sh"; r9=$?
[ "$r9" -eq 0 ] && ok "X9 the recorder refuses a working-tree subject it cannot fingerprint" || bad X9 "rc=${r9}"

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
# direct mutants: the mutated target must FAIL X4, X5 or one of W1-W13. $1 id, then old/new pairs (1 or 2);
# EVERY anchor must occur exactly once in the real target or the whole suite exits 2 (a stale anchor never skips).
direct_mutant() {
    local id="$1" rc4 rc5; shift
    local dst="${ST}/${id}/probes/live_artifact_target.py"
    mkdir -p "${ST}/${id}/probes" || return 2
    cp "${HERE}/tree_fingerprint.py" "${ST}/${id}/tree_fingerprint.py"
    cp "${HERE}/probes/live_artifact_target.py" "$dst"
    while [ "$#" -ge 2 ]; do
        mutate_file "$dst" "$dst" "$1" "$2" || { echo "VERDICT: FAIL mutant ${id} anchor count != 1"; exit 2; }
        shift 2
    done
    direct_x4 "$dst"; rc4=$?
    direct_x5 "$dst"; rc5=$?
    wall "$dst"
    if [ "$rc4" -eq 0 ] && [ "$rc5" -eq 0 ] && [ -z "$WFAIL" ]; then echo "SURVIVED ${id}"; fail=$((fail + 1)); else echo "KILLED ${id} (x4=${rc4} x5=${rc5}${WFAIL:+ w:${WFAIL}})"; pass=$((pass + 1)); fi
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

direct_mutant XM4 'if not self._is_inside(real):' 'if False:'
direct_mutant XM5 'if kind != "blob" or mode not in ("100644", "100755"):' 'if kind != "blob":'
# round-2 hostile mutants (R2-2): the containment layers one by one
direct_mutant WM1 'return real.startswith(self.real_root + os.sep)' 'return real.startswith(self.real_root)'
direct_mutant WM3 'os.unlink(real)
        flags = ' 'pass
        flags = ' 'flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)' 'flags = os.O_WRONLY | os.O_CREAT'
direct_mutant WM4 '        real = self._within_root(path)
        if os.path.lexists(real):
            if os.path.isdir(real)' '        real = path
        if os.path.lexists(real):
            if os.path.isdir(real)' 'if os.path.islink(real) or not os.path.isdir(real):' 'if not os.path.isdir(real):'
direct_mutant WM5 'self._write_file(temp_path, body.encode("utf-8"))
            os.replace(temp_path, self._within_root(identity_path))' 'with open(identity_path, "wb") as handle:
                handle.write(body.encode("utf-8"))'
direct_mutant WM6 'for dirpath, dirnames, filenames in os.walk(path, followlinks=False, onerror=walk_failed):' 'for dirpath, dirnames, filenames in os.walk(path, followlinks=False):'
direct_mutant WM7 '        check_artifact_rel(self.artifact_rel)
' ''
direct_mutant WM8 '        check_artifact_rel(args.artifact_rel)
' '        pass
'
# round-4 mutants: the mirror fix and its mode/regular-file guards must each be load-bearing
direct_mutant RV1 'exact_mode=stat.S_IMODE(os.stat(source_file).st_mode),' 'exact_mode=None,'
direct_mutant RV2 'if os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path)) == self.real_root:' 'if False:'
direct_mutant RV3 'if not stat.S_ISREG(os.stat(source_file).st_mode):' 'if False:'
recorder_mutant RM1 'tree_hex="$(python3 -I "${HERE}/tree_fingerprint.py" "$1" 2>/dev/null)" || return 1' 'tree_hex="deadbeef"'
# recorder mutant RM2 (R2-2 V6): the recorder ignores a failed audit fingerprint
mkdir -p "${ST}/RM2" && cp "${HERE}/tree_fingerprint.py" "${ST}/RM2/" \
    && mutate_file "${HERE}/record_custody_pairs.sh" "${ST}/RM2/record_custody_pairs.sh" \
        '|| problem="could not fingerprint the working-tree subject ${ITEM_SUBJECT[$item]} (an empty directory, a symlink or an unreadable entry inside it)"' '|| true' \
    || { echo "VERDICT: FAIL mutant RM2 anchor count != 1"; exit 2; }
audit_fp_refusal "${ST}/RM2/record_custody_pairs.sh"; rm2=$?
if [ "$rm2" -eq 1 ]; then echo "KILLED RM2"; pass=$((pass + 1)); else echo "SURVIVED RM2 (rc=${rm2})"; fail=$((fail + 1)); fi

echo ""
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS (${pass} checks, 17 of 17 mutants killed: 3 target, 12 direct, 2 recorder)"; exit 0; fi
echo "VERDICT: FAIL (${fail} failed, ${pass} passed)"; exit 1

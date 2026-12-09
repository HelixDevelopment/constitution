#!/usr/bin/env bash
# scripts/custody/probes/con020_pretrap_window_probe.sh
#
# Purpose : the `--runtime-probe` consumer DATA for the CON-020 custody pair. It
#           drives the LIVE deployment target (con020_live_target.py) and reports
#           what that target says about itself: its identity, the fingerprint of
#           the artifact it currently has installed, and the command that runs the
#           guard against that installed artifact. The custody harness then runs
#           that command itself, so the `runtime` class is DERIVED from a live
#           target's own report rather than from a flag the caller asserted
#           (§11.4.226(2), §11.4.289(D)).
#
#           Phase contract (the harness runs `<probe> red|ctl|green`):
#             red    deploy the PRE-FIX artifact (git c2f6b3cb^ — the commit that
#                    landed the CON-020 dispositions; its parent is the artifact
#                    the guard never passed) into the live deployment root
#             ctl    deploy the CURRENT working-tree artifact (the control needle)
#             green  deploy the CURRENT working-tree artifact (idempotent)
#
#           `ctl` and `green` deploy identical bytes, so the alive target reports
#           an identical `target=` and `fingerprint=` for both — the harness
#           requires exactly that (a needle that does not cover the GREEN's target
#           is refused). The target itself is started once, on `red`, and reused:
#           its pid is part of the identity, so a restart between phases would
#           change the identity and the harness would REFUSE rather than pass —
#           the safe failure (§11.4.101).
#
# Usage   : con020_pretrap_window_probe.sh <red|ctl|green>
#           con020_pretrap_window_probe.sh --stop     (shut the live target down)
#           The custody harness invokes it as
#             --runtime-probe "bash /abs/path/to/con020_pretrap_window_probe.sh"
#
# Inputs  : $CON020_TARGET_ROOT  deployment root (default
#                                /tmp/constitution-con020-live-target). The same
#                                root is reused across phases, which is what makes
#                                it one live target rather than three.
#           $CON020_PRE_FIX_REV  the fix commit whose PARENT holds the pre-fix
#                                artifact (default c2f6b3cb)
#           the repository      read-only, for `git show` and the current bytes
#
# Outputs : exactly the three lines the harness parses (first occurrence wins):
#             target=<live target identity read at run time>
#             fingerprint=<sha256 of the artifact the target has installed>
#             guard_cmd=<command that runs the guard against it>
#           plus a `deployed=` line naming what was deployed. Raw target output is
#           also written to <root>/probe-<phase>.out for audit.
#
# Exit    : 0 the target answered | 2 the live target could not be reached or
#           refused the deployment. Never 0 on a failure: the harness treats a
#           non-zero probe as a refusal, which is the correct polarity.
#
# Side-effects: writes only inside $CON020_TARGET_ROOT and starts ONE detached
#           target process (which self-exits on an idle timeout). No recursive
#           delete anywhere (§11.4.287).
#
# Deps    : bash, python3 (3.9+), git, sha256sum.
# Cross-refs: CON-020 / review 2026-11-04 F-LS5 (the defect);
#           scripts/custody/record_custody_pairs.sh (`--runtime-probe`);
#           scripts/label-sync/adapters/tests/test_pretrap_window_live.sh (the
#           guard the target's guard_cmd runs);
#           §11.4.226(1)/(2) (defect-layer floor, class proven by machine fields),
#           §11.4.289(D) (live target: identity of what answered),
#           §11.4.273 (control-needled instruments), §11.4.292 (reproduce live).
# Classification: universal (§11.4.17) — every path and revision is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
TARGET_PY="${HERE}/con020_live_target.py"
GUARD="${ROOT}/scripts/label-sync/adapters/tests/test_pretrap_window_live.sh"
SUBJECT="scripts/label-sync/adapters/generic/label-agent-run.sh"
DEPLOY_ROOT="${CON020_TARGET_ROOT:-/tmp/constitution-con020-live-target}"
SOCK="${DEPLOY_ROOT}/target.sock"
PRE_FIX_REV="${CON020_PRE_FIX_REV:-c2f6b3cb}"

phase="${1:-}"
case "$phase" in
    red|ctl|green) ;;
    --stop|stop)
        python3 -I "$TARGET_PY" --root "$DEPLOY_ROOT" --socket "$SOCK" --stop
        exit $? ;;
    *)
        echo "usage: $(basename "$0") <red|ctl|green|--stop>" >&2
        exit 2 ;;
esac

for bin in python3 git sha256sum; do
    command -v "$bin" >/dev/null 2>&1 || { echo "probe: $bin is missing" >&2; exit 2; }
done
[ -f "$TARGET_PY" ] || { echo "probe: the live target is absent: $TARGET_PY" >&2; exit 2; }
[ -x "$GUARD" ] || { echo "probe: the guard is absent or not executable: $GUARD" >&2; exit 2; }

mkdir -p "$DEPLOY_ROOT" || { echo "probe: cannot create $DEPLOY_ROOT" >&2; exit 2; }

# ── ensure ONE live target, started once and reused for every phase ──────────
target_alive() {
    [ -S "$SOCK" ] || return 1
    python3 -I - "$SOCK" <<'PY' >/dev/null 2>&1
import socket, sys
c = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
c.settimeout(5)
try:
    c.connect(sys.argv[1])
    c.sendall(b"identity\n")
    ok = b"target=" in c.recv(65536)
finally:
    c.close()
sys.exit(0 if ok else 1)
PY
}
ensure_target() {
    target_alive && return 0
    # a socket file with no listener (a crashed target) must not block a fresh bind
    [ -e "$SOCK" ] && rm -f "$SOCK"
    setsid python3 -I "$TARGET_PY" --root "$DEPLOY_ROOT" --repo "$ROOT" \
        --socket "$SOCK" --guard "$GUARD" --idle-timeout 600 \
        >"${DEPLOY_ROOT}/target.log" 2>&1 &
    local i
    for i in $(seq 1 60); do
        target_alive && return 0
        sleep 0.25
    done
    echo "probe: the live target did not come up on $SOCK" >&2
    return 2
}

ensure_target || exit 2

# ── what to deploy for this phase ───────────────────────────────────────────
case "$phase" in
    red)   SPEC="git:${PRE_FIX_REV}^:${SUBJECT}" ;;
    ctl|green) SPEC="file:${ROOT}/${SUBJECT}" ;;
esac

# ── ask the LIVE target to deploy, and to report what it now has ─────────────
OUT="$(python3 -I - "$SOCK" "$SPEC" <<'PY' 2>&1
import socket, sys
sock, spec = sys.argv[1], sys.argv[2]
c = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
c.settimeout(60)
try:
    c.connect(sock)
    c.sendall(("deploy %s\n" % spec).encode())
    chunks = []
    while True:
        chunk = c.recv(65536)
        if not chunk:
            break
        chunks.append(chunk)
finally:
    c.close()
sys.stdout.write(b"".join(chunks).decode("utf-8", "replace"))
PY
)"; rc=$?
printf '%s\n' "$OUT" >"${DEPLOY_ROOT}/probe-${phase}.out"

if [ "$rc" -ne 0 ]; then
    echo "probe: the live target request failed (rc ${rc}) for phase ${phase}" >&2
    printf '%s\n' "$OUT" >&2
    exit 2
fi
case "$OUT" in
    *status=*) echo "probe: the live target refused the deployment for phase ${phase}" >&2
               printf '%s\n' "$OUT" >&2; exit 2 ;;
esac

# The three machine fields the harness parses. Printed verbatim from the target's
# own answer — the probe does not compute, adjust or default any of them.
printf '%s\n' "$OUT" | grep -E '^(target|fingerprint|guard_cmd)=' || {
    echo "probe: the live target answered without the required fields" >&2
    printf '%s\n' "$OUT" >&2
    exit 2
}
exit 0

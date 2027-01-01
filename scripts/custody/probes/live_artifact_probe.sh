#!/usr/bin/env bash
# scripts/custody/probes/live_artifact_probe.sh
#
# Purpose : the `--runtime-probe` consumer DATA for the runtime-class custody
#           pairs. It drives the LIVE deployment target
#           (live_artifact_target.py) and reports what that target says about
#           itself: its identity, the fingerprint of the artifact it currently
#           has installed, and the command that runs the item's guard against
#           that installed artifact. The custody harness then runs that command
#           itself, so the `runtime` class is DERIVED from a live target's own
#           report rather than from a flag the caller asserted (§11.4.226(2),
#           §11.4.289(D)).
#
#           ONE probe serves every item: the item-specific facts (subject, guard,
#           pre-fix revision, deployment root) are DATA in `live_items.tsv` and
#           the item is named by $CUSTODY_LIVE_ITEM. Three near-identical copies
#           of this file would be a byte-identical fork (§11.4.251); the
#           variation belongs in the data table, not in the code.
#
#           The target itself (`live_artifact_target.py`) is the ONE shared
#           generalisation of the CON-020 target: this probe drives it with
#           `--artifact-rel` from the row and with a guard TEMPLATE
#           (`bash <guard> --artifact {artifact}`) so the item's guard runs
#           against whatever the target has installed. Adding a second target
#           would fork the mechanism; the batch adds DATA only.
#
#           Phase contract (the harness runs `<probe> red|ctl|green`):
#             red    deploy the PRE-FIX artifact (git <prefix_ref>^:<subject> —
#                    the parent of the commit that landed the item's fix)
#             ctl    deploy the CURRENT working-tree artifact (control needle)
#             green  deploy the CURRENT working-tree artifact (idempotent)
#
#           `ctl` and `green` deploy identical bytes, so the live target reports
#           an identical `target=` and `fingerprint=` for both — the harness
#           requires exactly that (a needle that does not cover the GREEN's
#           target is refused). The target is started once, on the first phase,
#           and reused: its pid is part of the identity, so a restart between
#           phases would change the identity and the harness would REFUSE rather
#           than pass — the safe failure (§11.4.101).
#
#           One long-lived target process per root owns the deployment; the
#           support trees a row declares are copied into it on every deploy, so
#           the deployed artifact resolves the same libraries and tables it
#           resolves in place (`_mirror_support_tree` of the target). A row that
#           needs no support tree leaves the field empty, which is why five of
#           the six columns still describe an item completely.
#
# Usage   : CUSTODY_LIVE_ITEM=<ID> live_artifact_probe.sh <red|ctl|green>
#           CUSTODY_LIVE_ITEM=<ID> live_artifact_probe.sh --stop
#           The custody harness invokes it as
#             --runtime-probe "env CUSTODY_LIVE_ITEM=<ID> bash /abs/path/live_artifact_probe.sh"
#
# Inputs  : $CUSTODY_LIVE_ITEM  the row of live_items.tsv to drive (required)
#           $CUSTODY_LIVE_DATA  the data table (default: live_items.tsv beside
#                               this script)
#           $CUSTODY_LIVE_REPO  the repository (default: this script's root)
#           $CUSTODY_LIVE_TARGET_TIMEOUT  seconds to wait for the target to come
#                               up (default 60)
#           $CUSTODY_LIVE_TARGET_PY  the live target to drive (default: live_artifact_target.py
#                               beside this script; a test seam so a mutated copy can be observed)
#           the repository    read-only, for `git show` and the current bytes
#
# Outputs : exactly the three lines the harness parses (first occurrence wins):
#             target=<live target identity read at run time>
#             fingerprint=<sha256 of the artifact the target has installed>
#             guard_cmd=<command that runs the guard against it>
#           plus a `deployed=` line naming what was deployed. Raw target output is
#           also written to <root>/probe-<phase>.out for audit.
#
# Exit    : 0 the target answered | 2 the target could not be reached, refused the
#           deployment, or the item row/config is unusable. Never 0 on a failure:
#           the harness treats a non-zero probe as a refusal, which is the
#           correct polarity.
#
# Side-effects: writes only inside the item's deployment root and starts ONE
#           detached target process per root (it self-exits on an idle timeout).
#           No recursive delete anywhere (§11.4.287).
#
# Deps    : bash, python3 (3.9+), git, sha256sum, grep, seq.
#
# Cross-refs: live_artifact_target.py (the live target);
#           live_items.tsv (the per-item data);
#           scripts/custody/guards/con*_live.sh (the guards each item's row
#           names); scripts/custody/record_custody_pairs.sh (`--runtime-probe`);
#           docs/scripts/live_artifact_probe.md (the §11.4.18 guide);
#           §11.4.226(1)/(2) (defect-layer floor, class proven by machine
#           fields), §11.4.289(D) (live target: identity of what answered),
#           §11.4.273 (control-needled instruments), §11.4.292 (reproduce live),
#           §11.4.251 (one mechanism + a data table, never per-item copies).
# Classification: universal (§11.4.17) — every path and revision is a parameter
#           or a data row.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="${CUSTODY_LIVE_REPO:-$(cd "$HERE/../../.." && pwd)}"
TARGET_PY="${CUSTODY_LIVE_TARGET_PY:-${HERE}/live_artifact_target.py}"
DATA="${CUSTODY_LIVE_DATA:-${HERE}/live_items.tsv}"
ITEM="${CUSTODY_LIVE_ITEM:-}"
TARGET_TIMEOUT="${CUSTODY_LIVE_TARGET_TIMEOUT:-60}"

phase="${1:-}"
case "$phase" in
    red|ctl|green) ;;
    --stop|stop)
        [ -n "$ITEM" ] || { echo "probe: --stop needs CUSTODY_LIVE_ITEM" >&2; exit 2; }
        ;;
    *)
        echo "usage: CUSTODY_LIVE_ITEM=<ID> $(basename "$0") <red|ctl|green|--stop>" >&2
        exit 2 ;;
esac

for bin in python3 git sha256sum grep; do
    command -v "$bin" >/dev/null 2>&1 || { echo "probe: $bin is missing" >&2; exit 2; }
done
[ -f "$TARGET_PY" ] || { echo "probe: the live target is absent: $TARGET_PY" >&2; exit 2; }
[ -f "$DATA" ] || { echo "probe: the item data table is absent: $DATA" >&2; exit 2; }
[ -n "$ITEM" ] || { echo "probe: CUSTODY_LIVE_ITEM is unset; the probe does not guess which item it drives" >&2; exit 2; }

# ── resolve the item's row: id, subject, guard, pre-fix rev, deployment root ──
ROW="$(python3 -I - "$DATA" "$ITEM" <<'PY'
import sys
path, want = sys.argv[1], sys.argv[2]
try:
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            fields = line.split("\t")
            if len(fields) not in (5, 6):
                sys.exit("probe: %s: a row must have 5 or 6 tab-separated fields "
                         "(id, subject, guard, prefix_ref, target_root[, mirrors]): %r"
                         % (path, line))
            if fields[0] == want:
                print("\t".join(fields + [""] * (6 - len(fields))))
                break
        else:
            sys.exit("probe: %s has no row for %s" % (path, want))
except OSError as exc:
    sys.exit("probe: cannot read %s: %s" % (path, exc))
PY
)" || exit 2
TAB=$'\t'
IFS="$TAB" read -r _id SUBJECT GUARD PRE_FIX_REV DEPLOY_ROOT MIRRORS <<<"$ROW"
for field in SUBJECT GUARD PRE_FIX_REV DEPLOY_ROOT; do
    eval "v=\$$field"
    [ -n "$v" ] || { echo "probe: the ${ITEM} row has an empty ${field} field" >&2; exit 2; }
done
case "$GUARD" in /*) ;; *) GUARD="${ROOT}/${GUARD}" ;; esac
[ -x "$GUARD" ] || { echo "probe: the guard is absent or not executable: $GUARD" >&2; exit 2; }
SOCK="${DEPLOY_ROOT}/target.sock"

# ── the support trees the row declares (optional sixth column) ───────────────
# Comma-separated `<repo-relative-dir>[:<root-relative-dir>]` entries, forwarded
# to the target as `--mirror`. A row with no sixth field declares no support tree
# and the target deploys the artifact alone, exactly as before.
MIRROR_ARGS=()
if [ -n "${MIRRORS:-}" ]; then
    _mirror_rest="$MIRRORS"
    while [ -n "$_mirror_rest" ]; do
        case "$_mirror_rest" in
            *,*) _mirror_one="${_mirror_rest%%,*}"; _mirror_rest="${_mirror_rest#*,}" ;;
            *)   _mirror_one="$_mirror_rest"; _mirror_rest="" ;;
        esac
        [ -n "$_mirror_one" ] || continue
        MIRROR_ARGS+=(--mirror "$_mirror_one")
    done
fi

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
    mkdir -p "$DEPLOY_ROOT" || return 2
    setsid python3 -I "$TARGET_PY" --root "$DEPLOY_ROOT" --repo "$ROOT" \
        --artifact-rel "$SUBJECT" --socket "$SOCK" \
        --guard-template "bash ${GUARD} --artifact {artifact}" \
        ${MIRROR_ARGS[@]+"${MIRROR_ARGS[@]}"} \
        --idle-timeout 600 >"${DEPLOY_ROOT}/target.log" 2>&1 &
    local _wait="$TARGET_TIMEOUT"
    while [ "$_wait" -gt 0 ]; do
        if target_alive; then return 0; fi
        sleep 1
        _wait=$((_wait - 1))
    done
    echo "probe: the live target did not come up on $SOCK" >&2
    return 2
}

if [ "$phase" = "--stop" ] || [ "$phase" = "stop" ]; then
    python3 -I "$TARGET_PY" --root "$DEPLOY_ROOT" --repo "$ROOT" \
        --artifact-rel "$SUBJECT" --socket "$SOCK" --stop
    exit $?
fi

ensure_target || exit 2

# ── what to deploy for this phase ───────────────────────────────────────────
case "$phase" in
    red)       SPEC="git:${PRE_FIX_REV}^:${SUBJECT}" ;;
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

#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_git_hooks_install_script.sh — CM-GIT-HOOKS-INSTALL-SCRIPT (§11.4.164).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.164 makes the post-pull hook the seam that wires a consumer project to the
# constitution, and §11.4.234(D) makes an installable-but-blocking hook a defect. Both
# depend on ONE prerequisite nobody asserts: that a trusted, single installer exists, that
# the seams actually call it, and that it cannot trash the consumer's own hooks.
#
# §11.4.287's forensic anchor is the shape of the failure: a helper written for one path,
# copied and hand-modified for another, and the second copy carries the defect. The
# anchor's own remedy for hook wiring is "the ONE implementation of 'install a git hook
# into a consumer repository safely' (§11.4.164 hook wiring). Shared by scripts/setup.sh
# (steps 2, 3, 3b) and scripts/post_update_hook.sh (STEP 4), so both apply the same scope
# policy and the same backup rules". Nothing checked that sentence; a seam could drop its
# `source` line, or a second copy could appear, and every consumer would silently stop
# being wired while every gate stayed green.
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  ONE installer exists at scripts/lib/hook_install.sh
#   C2  both declared seams SOURCE it — scripts/setup.sh and scripts/post_update_hook.sh
#       each carry a `. "<...>/scripts/lib/hook_install.sh"` (or `source`) line
#   C3  no SECOND implementation exists: no other tracked script defines the install
#       primitive (`chi_install_hook()`) — a name collision is a fork by another spelling
#   C4  the installer REFUSES an out-of-repo hooks dir (a refusal path returning a reason)
#       and BACKS UP before overwriting (a backup call reached from the install path), so
#       "safe" in the anchor's sentence is a property of the code, not of the comment
#   C5  the install is idempotent: an identical already-installed hook is left alone
#       (the "unchanged" branch the installer's own header names)
#
# Honest boundary (§11.4.6): this proves the seam WIRING and the refusal/backup/idempotency
# PATHS exist in source. It does not execute an install, so it cannot prove a specific
# consumer's hooks dir policy is right — that behaviour is the installer's own suite.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   installer absent/unreadable · python3 absent · the control needle fails (a planted
#   second `chi_install_hook()` definition the comparator did not flag)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_git_hooks_install_script.sh [--repo DIR] [--quiet]
#   exit 0 PASS · 1 FAIL (a named seam/refusal/backup/idempotency clause is missing) · 2 BLIND
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree; the needle builds one throwaway tree under
#   `$(mktemp -d)` and removes only that tree.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, git, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/lib/hook_install.sh · scripts/setup.sh · scripts/post_update_hook.sh
#   scripts/gates/cm_hooks_never_block_push.sh (§11.4.234(B))
#   §11.4.164 · §11.4.234 · §11.4.287 · §11.4.201(6) · §1.1
set -uo pipefail

GATE="CM-GIT-HOOKS-INSTALL-SCRIPT"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)  repo="${2:-}"; shift 2 ;;
        --quiet) quiet=1; shift ;;
        -h|--help|--print-example-config)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) verdict_blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done
[ -n "$repo" ] && [ -d "$repo" ] || verdict_blind USAGE "the tree to measure '$repo' is not a directory; nothing was measured."
repo="$(cd "$repo" && pwd)"
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

work="$(mktemp -d "${TMPDIR:-/tmp}/ghs.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
cleanup() {
    [ -n "${work:-}" ] && [ -d "$work" ] || return 0
    rm -f -- "$work/impl.py" "$work/needle/scripts/lib/hook_install.sh" 2>/dev/null
    rmdir -- "$work/needle/scripts/lib" "$work/needle/scripts" "$work/needle" 2>/dev/null
    rmdir -- "$work" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$work/needle/scripts/lib" || verdict_blind USAGE "could not build the needle tree; nothing was measured."

cat >"$work/impl.py" <<'PY'
import os, re, subprocess, sys, json

INSTALLER = "scripts/lib/hook_install.sh"
SEAMS = ("scripts/setup.sh", "scripts/post_update_hook.sh")
SRC_RE = re.compile(r'^\s*(?:\.|source)\s+["\']?[^"\'\s]*hook_install\.sh["\']?\s*$')
ASSIGN_ANY_RE = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)=["\']?[^"\'\s]*hook_install\.sh["\']?')
DEF_RE = re.compile(r'^\s*(?:function\s+)?chi_install_hook\s*\(\)', re.M)

def read(p):
    try:
        return open(p, encoding='utf-8', errors='replace').read()
    except OSError:
        return None

def check(root, files):
    f = []
    inst = os.path.join(root, INSTALLER)
    text = read(inst)
    if text is None:
        return ["C1 the installer %s is absent — the anchor's 'ONE implementation' does not exist" % INSTALLER]
    for seam in SEAMS:
        st = read(os.path.join(root, seam))
        if st is None:
            f.append("C2 the declared seam %s is absent, so the installer is wired into nothing" % seam)
            continue
        lines = st.splitlines()
        sourced = any(SRC_RE.match(l) for l in lines)
        if not sourced:
            # The seams may bind the path to a local variable first (post_update_hook.sh
            # does: hlib="${SCRIPT_DIR}/lib/hook_install.sh"; . "$hlib"). Requiring the
            # literal inline spelling would assert a shape neither seam uses -- an
            # instrument error, not a hole (§11.4.201(6)). Accept a source/. line whose
            # target is a variable bound to hook_install.sh in the same file.
            # bindings can share a line with other locals (post_update_hook.sh does:
            # `local hooks_src=... hlib="${SCRIPT_DIR}/lib/hook_install.sh"`), so the
            # binding is searched anywhere on a line, never matched whole-line.
            bound = {m.group(1) for m in ASSIGN_ANY_RE.finditer("\n".join(lines))}
            for l in lines:
                m = re.match(r'^\s*(?:\.|source)\s+["\']?\$(?:\{)?([A-Za-z_][A-Za-z0-9_]*)', l)
                if m and m.group(1) in bound:
                    sourced = True
                    break
        if not sourced:
            f.append("C2 the seam %s never sources scripts/lib/hook_install.sh, so its hook wiring is not the verified implementation" % seam)
            continue
    defs = []
    for rel in files:
        if rel == INSTALLER or not rel.endswith(('.sh', '.bash')):
            continue
        t = read(os.path.join(root, rel))
        if t and DEF_RE.search(t):
            defs.append(rel)
    for d in defs:
        f.append("C3 a SECOND definition of chi_install_hook() exists in %s — a fork of the single installer (§11.4.287(A) copy-and-modify shape)" % d)
    if not re.search(r'REFUS|Refused|CHI_WHY', text):
        f.append("C4 the installer carries no refusal path, so 'safely' is a comment, not a behaviour")
    if not re.search(r'chi_backup_hook\s', text):
        f.append("C4 the installer never reaches a backup call before overwriting an existing hook")
    if not re.search(r'unchanged|Identical', text):
        f.append("C5 the installer has no 'already installed, unchanged' branch, so re-installing rewrites hooks")
    return f

if __name__ == "__main__":
    root = sys.argv[1]
    mode = sys.argv[2] if len(sys.argv) > 2 else "repo"
    if mode == "scan":
        files = sys.argv[3].split("\0") if len(sys.argv) > 3 else []
    else:
        out = subprocess.run(["git", "-C", root, "ls-files"], capture_output=True, text=True).stdout
        files = [x for x in out.split("\n") if x]
        if not files:
            print(json.dumps({"blind": "git ls-files enumerated ZERO tracked files; nothing was measured"})); sys.exit(0)
    print(json.dumps({"files": len(files), "findings": check(root, files)}))
PY

# ── control needle: a PLANTED second installer definition MUST be flagged ───
printf '%s\n' '#!/usr/bin/env bash' 'chi_install_hook() { :; }' >"$work/needle/scripts/lib/hook_install.sh"
printf '%s\n' '#!/usr/bin/env bash' 'chi_install_hook() { cp "$1" "$2"; }' >"$work/needle/scripts/fork.sh"
needle_out="$(python3 "$work/impl.py" "$work/needle" scan "scripts/fork.sh")" || verdict_blind USAGE "the needle run failed to execute; nothing was measured."
if ! printf '%s' "$needle_out" | grep -q 'SECOND definition'; then
    verdict_blind NEEDLE "the comparator did NOT flag a planted second chi_install_hook() definition, so its result below would be a §11.4.201(6) FALSE-NULL."
fi

real_out="$(python3 "$work/impl.py" "$repo")" || verdict_blind USAGE "the real scan failed to execute; nothing was measured."
printf '%s' "$real_out" | grep -q '"blind"' && verdict_blind USAGE "the scan enumerated no files; nothing was measured."

[ "$quiet" -eq 1 ] || {
    echo "$GATE: repo=$repo"
    echo "$GATE: installer=$repo/scripts/lib/hook_install.sh  seams=scripts/setup.sh scripts/post_update_hook.sh"
    echo "$GATE: needle planted a second chi_install_hook() definition and the comparator flagged it"
}

n="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["findings"]))')"
if [ "$n" -gt 0 ]; then
    printf '%s' "$real_out" | python3 -c '
import json,sys
for f in json.load(sys.stdin)["findings"]:
    print("FAIL: " + f)'
    verdict_fail "$n clause(s) of the §11.4.164 install-seam contract are unmet; needle PASS"
fi
verdict_pass "one installer, both declared seams source it, no fork, refusal + backup + idempotency paths present; needle PASS (§11.4.164)"

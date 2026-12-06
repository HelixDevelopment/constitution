#!/usr/bin/env bash
# cm_process_ownership_verified.sh — CM-PROCESS-OWNERSHIP-VERIFIED (§11.4.196(D)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.196(D) records the RB-02 footgun as a FACT, not a preference: a host-budget guard
# used a bare `pgrep -f <pattern>` and "false-REFUSED EVERY §11.4.187 spawn on a host with
# ZERO real builds because a live `claude` worker's prompt quoted the pgrep pattern". The
# anchor's remedy is precise — identify a resource "by its ACTUAL process command line read
# from the OS (`/proc/<pid>/cmdline`), NEVER a bare `pgrep -f REGEX` substring match", and
# exclude the carrier / engine / worker / self classes; an unreadable cmdline is counted
# conservatively as the real resource.
#
# That remedy lives in ONE file today (scripts/multitrack/multitrack_host_budget.sh) and is
# proven by ONE test (scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh). Both
# can silently regress: the `_mt_host_budget_pid_cmdline` helper could be deleted in a
# refactor, the RB-02 test could be dropped, or a NEW decision guard could be added that
# decides on a bare `pgrep -f` — and nothing would notice, because the footgun's signature
# is a GREEN run on an idle host.
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  the decision guard scripts/multitrack/multitrack_host_budget.sh resolves each
#       candidate PID's real command line from /proc (a `/proc/.../cmdline` read)
#   C2  it evaluates the cmdline and can EXCLUDE a matched PID by it (the carrier/engine
#       exclusion), rather than counting every pgrep hit
#   C3  its paired RB-02 test exists, is executable, and names the footgun it proves
#       (§11.4.115(F): an untested guard mints no verdicts)
#   C4  no DECISION guard decides on a bare `pgrep -f` alone: every file in the guard set
#       (scripts/hooks/guard-*, scripts/lib/critical_blocker_gate.sh, the host-budget guard)
#       that uses `pgrep` inside executable code also reads /proc/<pid>/cmdline in that same
#       file — otherwise the substring match IS the decision (the RB-02 shape)
#
# Honest boundary (§11.4.6): C4 is a per-FILE pairing, not a per-CALL-SITE proof. A file
# that reads cmdline in one branch and decides on a bare count in another passes C4; the
# per-call-site half is the RB-02 test's job, and the anchor's own conservative
# unreadable-cmdline rule is a property of the code C1/C2 locate. The gate states this
# rather than implying it has verified every call site.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   the guard set is empty / unreadable · python3 absent · the control needle fails (a
#   planted bare-pgrep guard the comparator did not flag)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_process_ownership_verified.sh [--repo DIR] [--quiet]
#   exit 0 PASS · 1 FAIL (a named clause unmet, each offender printed) · 2 BLIND
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY; the needle writes two throwaway guard files under `$(mktemp -d)`.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/multitrack/multitrack_host_budget.sh · test_multitrack_host_budget_rb02_pgrep.sh
#   scripts/lib/critical_blocker_gate.sh · scripts/hooks/guard-*.sh
#   §11.4.196(D) · §12.12 · §11.4.201(1)(7)(b) · §11.4.115(F) · §1.1
set -uo pipefail

GATE="CM-PROCESS-OWNERSHIP-VERIFIED"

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

work="$(mktemp -d "${TMPDIR:-/tmp}/pov.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
cleanup() {
    [ -n "${work:-}" ] && [ -d "$work" ] || return 0
    rm -f -- "$work/impl.py" "$work/needle/scripts/hooks/guard-bare.sh" "$work/needle/scripts/hooks/guard-ok.sh" 2>/dev/null
    rmdir -- "$work/needle/scripts/hooks" "$work/needle/scripts" "$work/needle" 2>/dev/null
    rmdir -- "$work" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$work/needle/scripts/hooks" || verdict_blind USAGE "could not build the needle tree; nothing was measured."

cat >"$work/impl.py" <<'PY'
import glob, os, re, sys, json

BUDGET = "scripts/multitrack/multitrack_host_budget.sh"
RB02 = "scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh"
PGREP_CODE = re.compile(r'(?<![\w-])pgrep\b')
CMDLINE = re.compile(r'/proc/[^\s"\']*cmdline')

def read(p):
    try:
        return open(p, encoding='utf-8', errors='replace').read()
    except OSError:
        return None

def code_uses_pgrep(text):
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith('#'):
            continue
        if PGREP_CODE.search(s):
            return True
    return False

def check(root):
    f = []
    b = read(os.path.join(root, BUDGET))
    if b is None:
        return ["C1 the decision guard %s is absent, so no resource decision is verified" % BUDGET], 0
    if not CMDLINE.search(b):
        f.append("C1 %s never reads /proc/<pid>/cmdline, so its pgrep hits are never resolved to real identities (§11.4.196(D))" % BUDGET)
    else:
        if not re.search(r'cmdline\)|cmdline"|\$1/cmdline|/cmdline', b) or not re.search(r'exclude|carrier|engine|skip', b, re.I):
            f.append("C2 %s reads cmdline but never excludes a matched PID by it, so the carrier/engine/self classes still count (§11.4.196(D))" % BUDGET)
    r = read(os.path.join(root, RB02))
    if r is None:
        f.append("C3 the RB-02 paired test %s is absent — the fix ships unproven (§11.4.115(F))" % RB02)
    else:
        if not os.access(os.path.join(root, RB02), os.X_OK):
            f.append("C3 the RB-02 paired test %s is not executable, so no seam can run it" % RB02)
        if not re.search(r'pgrep|carrier|footgun|RB-02', r):
            f.append("C3 the RB-02 paired test never names the footgun it is supposed to reproduce")
    guards = [BUDGET] + sorted(
        os.path.relpath(p, root) for p in glob.glob(os.path.join(root, "scripts/hooks/guard-*"))
        if os.path.isfile(p)
    ) + ["scripts/lib/critical_blocker_gate.sh"]
    seen = set()
    for g in guards:
        if g in seen:
            continue
        seen.add(g)
        t = read(os.path.join(root, g))
        if t is None or not code_uses_pgrep(t):
            continue
        if not CMDLINE.search(t):
            f.append("C4 %s decides on a bare `pgrep` with no /proc/<pid>/cmdline read in that file — the RB-02 substring-match shape (§11.4.196(D))" % g)
    return f, len(seen)

def c4_only(root):
    """The needle path: evaluate ONLY clause C4's guard pairing over an arbitrary tree."""
    guards = sorted(
        os.path.relpath(p, root) for p in glob.glob(os.path.join(root, "scripts/hooks/guard-*"))
        if os.path.isfile(p)
    )
    out, seen = [], set()
    for g in guards:
        if g in seen:
            continue
        seen.add(g)
        t = read(os.path.join(root, g))
        if t is None or not code_uses_pgrep(t):
            continue
        if not CMDLINE.search(t):
            out.append(g)
    return out, len(seen)

if __name__ == "__main__":
    root, mode = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "repo")
    if mode == "scan":
        bare, n = c4_only(root)
        print(json.dumps({"files": n, "findings": ["C4 %s decides on a bare `pgrep` with no /proc/<pid>/cmdline read" % g for g in bare]}))
        sys.exit(0)
    f, n = check(root)
    if n == 0:
        print(json.dumps({"blind": "the guard set is empty; nothing was measured"})); sys.exit(0)
    print(json.dumps({"files": n, "findings": f}))
PY

# ── control needle: a PLANTED bare-pgrep guard MUST be flagged by C4 ────────
printf '%s\n' '#!/usr/bin/env bash' 'n=$(pgrep -f "$PATTERN" | wc -l)' 'echo "$n"' >"$work/needle/scripts/hooks/guard-bare.sh"
printf '%s\n' '#!/usr/bin/env bash' 'for p in $(pgrep -f "$PATTERN"); do tr "\0" " " < "/proc/$p/cmdline"; done' >"$work/needle/scripts/hooks/guard-ok.sh"
needle_out="$(python3 "$work/impl.py" "$work/needle" scan)" || verdict_blind USAGE "the needle run failed to execute; nothing was measured."
if ! printf '%s' "$needle_out" | grep -q 'guard-bare.sh'; then
    verdict_blind NEEDLE "the comparator did NOT flag a planted bare-pgrep guard, so its C4 result below would be a §11.4.201(6) FALSE-NULL."
fi
if printf '%s' "$needle_out" | grep -q 'guard-ok.sh'; then
    verdict_blind NEEDLE "the comparator flagged a guard that DOES read /proc/<pid>/cmdline, so C4 would be a false-positive refusal (§11.4.201(1))."
fi

real_out="$(python3 "$work/impl.py" "$repo")" || verdict_blind USAGE "the real scan failed to execute; nothing was measured."
printf '%s' "$real_out" | grep -q '"blind"' && verdict_blind USAGE "the guard set is empty; nothing was measured."

[ "$quiet" -eq 1 ] || {
    echo "$GATE: repo=$repo"
    echo "$GATE: decision guard=scripts/multitrack/multitrack_host_budget.sh"
    echo "$GATE: needle planted a bare-pgrep guard (flagged) and a /proc-reading guard (not flagged)"
}

n="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["findings"]))')"
ng="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["files"])')"
if [ "$n" -gt 0 ]; then
    printf '%s' "$real_out" | python3 -c '
import json,sys
for f in json.load(sys.stdin)["findings"]:
    print("FAIL: " + f)'
    verdict_fail "$n clause(s) of §11.4.196(D) are unmet; needle PASS"
fi
verdict_pass "the decision guard resolves real identities from /proc and excludes carriers, its RB-02 test is runnable and names the footgun, and none of the $ng guard-file(s) decides on a bare pgrep; needle PASS"

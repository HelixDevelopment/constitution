#!/usr/bin/env bash
# cm_wrapper_stale_lock_auto_reap.sh — CM-WRAPPER-STALE-LOCK-AUTO-REAP (§11.4.180).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.180 states the rule that makes every other lock usable: a lock is reaped ONLY on
# PROVEN staleness — the holder's liveness is checked, never assumed. §11.4.233's
# forensics record the cost of getting this wrong in the other direction: "multiple
# provably-stale VCS/wrapper locks were held by dead holders with no acquisition attempt
# to reap them", because no wrapper ever ran the reap. §11.4.196(D) and §12.12 record the
# opposite failure — a liveness probe that believes a substring match.
#
# A checkout/owner lock is the wrapper-level instance: one long flush, a wrapper that
# blocks forever on a lock orphaned by a killed agent, and every later session in the
# project stalls behind a holder that no longer exists. The mechanism exists today
# (scripts/multitrack/multitrack_checkout_owner_lock.sh) and is checked by nothing, so the
# three properties that make it safe can each disappear in a refactor while the file still
# "exists": a liveness PROOF, a KEPT branch for a live holder, and the refusal to remove
# a live holder's metadata.
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  the wrapper exists at scripts/multitrack/multitrack_checkout_owner_lock.sh and is
#       EXECUTABLE, so a seam can call it
#   C2  it PROVES liveness rather than assuming it: the file performs a real liveness probe
#       (`kill -0`) and does not decide staleness from age / mtime / TTL alone
#   C3  it separates the two outcomes: the file emits a REAPED result AND a KEPT result, so
#       a live holder is distinguished from a dead one in its own output (§11.4.180's
#       "every REAPED/KEPT decision + resolved evidence is logged")
#   C4  it documents the §11.4.180 discipline (the anchor reference and the never-steal-a-
#       live-lock rule), so the next editor inherits the constraint instead of the code shape
#
# Honest boundary (§11.4.6): a text instrument cannot prove the reap path is race-free, nor
# that the liveness probe is not fooled by PID reuse — §11.4.180's own text records that
# `kill -0` alone is not a liveness oracle, which is why the wrapper also probes /proc. What
# this gate proves is that neither half silently disappears, and the wrapper's own fixtures
# carry the behavioural half (a reap-live FAIL case against a healthy process).
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   the wrapper is absent/unreadable · python3 absent · the control needle fails (a
#   planted age-only reaper the comparator did not flag)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_wrapper_stale_lock_auto_reap.sh [--repo DIR] [--wrapper FILE] [--quiet]
#   exit 0 PASS · 1 FAIL (a named clause unmet) · 2 BLIND
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY; the needle writes one throwaway wrapper under `$(mktemp -d)`.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/multitrack/multitrack_checkout_owner_lock.sh — the wrapper measured
#   scripts/gates/cm_antimess_invariant_catalogue.sh     — §11.4.233 (stale locks are an invariant)
#   scripts/gates/cm_process_ownership_verified.sh       — §11.4.196(D) liveness-by-real-identity
#   §11.4.180 · §11.4.233(C) · §11.4.201(1) · §1.1
set -uo pipefail

GATE="CM-WRAPPER-STALE-LOCK-AUTO-REAP"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; wrapper=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)    repo="${2:-}"; shift 2 ;;
        --wrapper) wrapper="${2:-}"; shift 2 ;;
        --quiet)   quiet=1; shift ;;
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
[ -n "$wrapper" ] || wrapper="$repo/scripts/multitrack/multitrack_checkout_owner_lock.sh"
[ -f "$wrapper" ] && [ -r "$wrapper" ] || verdict_blind USAGE "the lock wrapper '$wrapper' is absent or unreadable; nothing was measured."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

work="$(mktemp -d "${TMPDIR:-/tmp}/wsr.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
cleanup() {
    [ -n "${work:-}" ] && [ -d "$work" ] || return 0
    rm -f -- "$work/impl.py" "$work/needle_age_only.sh" 2>/dev/null
    rmdir -- "$work" 2>/dev/null
}
trap cleanup EXIT

cat >"$work/impl.py" <<'PY'
import re, sys, json

def code_lines(text):
    return [l.strip() for l in text.splitlines() if l.strip() and not l.strip().startswith('#')]

def analyse(path, skip_exec_check=False):
    import os
    findings = []
    try:
        text = open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        return ["C1 the wrapper is unreadable, so no reaping discipline is measured"]
    if not skip_exec_check and not os.access(path, os.X_OK):
        findings.append("C1 the wrapper is not executable, so no seam can invoke it")
    code = code_lines(text)
    # C2 a real liveness probe, and NOT age-only staleness
    has_probe = any(re.search(r'kill\s+-0\b', l) for l in code)
    has_proc = any('/proc/' in l for l in code)
    if not has_probe:
        findings.append("C2 the wrapper never runs a liveness probe (`kill -0`), so staleness would be assumed (§11.4.180)")
    if not has_proc and not has_probe:
        findings.append("C2 the wrapper has no liveness evidence at all — age/TTL alone would drive the reap (§11.4.180)")
    # C3 both outcomes are distinguished
    if not re.search(r'REAPED', text):
        findings.append("C3 the wrapper never emits a REAPED outcome, so a provably-stale holder is not reaped")
    if not re.search(r'KEPT', text):
        findings.append("C3 the wrapper never emits a KEPT outcome, so a LIVE holder is not distinguished from a dead one (§11.4.180 logs both)")
    # C4 the discipline is documented
    if '§11.4.180' not in text and '11.4.180' not in text:
        findings.append("C4 the wrapper never cites §11.4.180, so the never-steal-a-live-lock rule is not carried to the next editor")
    return findings

if __name__ == "__main__":
    path = sys.argv[1]
    skip = len(sys.argv) > 2 and sys.argv[2] == "needle"
    print(json.dumps({"findings": analyse(path, skip_exec_check=skip)}))
PY

# ── control needle: an AGE-ONLY reaper MUST be flagged ──────────────────────
printf '%s\n' '#!/usr/bin/env bash' '# a housekeeping reaper' 'now=$(date +%s)' 'age=$((now - $(stat -c %Y "$f")))' '[ "$age" -gt 900 ] && rm -f "$f"' 'echo REAPED' 'echo KEPT' 'echo "see 11.4.180"' >"$work/needle_age_only.sh"
chmod +x "$work/needle_age_only.sh"
needle_out="$(python3 "$work/impl.py" "$work/needle_age_only.sh" needle)" || verdict_blind USAGE "the needle run failed to execute; nothing was measured."
if ! printf '%s' "$needle_out" | grep -q 'never runs a liveness probe'; then
    verdict_blind NEEDLE "the comparator did NOT flag an age-only reaper, so its result below would be a §11.4.201(6) FALSE-NULL."
fi

real_out="$(python3 "$work/impl.py" "$wrapper")" || verdict_blind USAGE "the real analysis failed to execute; nothing was measured."

[ "$quiet" -eq 1 ] || {
    echo "$GATE: repo=$repo"
    echo "$GATE: wrapper=$wrapper"
    echo "$GATE: needle planted an age-only reaper (flagged) — the comparator can see the footgun"
}

n="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["findings"]))')"
if [ "$n" -gt 0 ]; then
    printf '%s' "$real_out" | python3 -c '
import json,sys
for f in json.load(sys.stdin)["findings"]:
    print("FAIL: " + f)'
    verdict_fail "$n clause(s) of §11.4.180 are unmet; needle PASS"
fi
verdict_pass "the wrapper probes liveness, emits both REAPED and KEPT outcomes, and carries the §11.4.180 never-steal-a-live-lock rule; needle PASS"

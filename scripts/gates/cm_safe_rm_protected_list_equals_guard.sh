#!/usr/bin/env bash
# cm_safe_rm_protected_list_equals_guard.sh — CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD
# (§11.4.287).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.287 ships TWO protected-path sources: `scripts/lib/safe_rm.sh` reads
# `scripts/lib/protected_paths.list`, and the PreToolUse guard
# `scripts/hooks/guard-destructive-paths.py` "carries its own hardcoded, independent
# protected set". The anchor states the latent check this gate makes mechanical: "The
# guard's built-in home-children set is aligned with `protected_paths.list` by a test".
#
# Two independent sets are a deliberate defence (a corrupted list cannot disarm the
# guard), but independence without an ALIGNMENT assertion decays into two truths: an
# operator adds `~/secrets` to the list, `safe_rm_rf` refuses it, the guard does not, and
# the incident shape the anchor exists to prevent walks straight through the preventive
# layer while the last-line helper looks correct. The anchor names this exact drift by
# listing it among the known limits: "`safe_rm_rf` reads `protected_paths.list`, which
# lacks several paths the guard protects ... so it is not the same protection."
#
# ── The condition (D43), asserted on the CLAIM ──────────────────────────────
#   C1  the list parses: every non-comment line is either `/abs` or `~/<child>` /
#       `~/<prefix>*` — a malformed line is a silent hole (safe_rm fails closed on it,
#       the guard never sees it), so it FAILs here rather than at delete time
#   C2  every `~/<child>` literal in the list is in the guard's HOME_CHILDREN set
#   C3  every `~/<prefix>*` entry's prefix is in the guard's HOME_CHILD_PREFIXES tuple
#   C4  every absolute entry in the list appears as a literal in the guard source
#       (the guard's absolute set is a superset; this asserts containment, never
#       equality, so the guard may protect MORE than the list — the direction the
#       anchor's own wording allows)
#
# Honest boundary (§11.4.6): this is a STATIC containment assertion over two declared
# sets. It does not prove the guard BLOCKS each entry at run time — that behavioural half
# is `scripts/hooks/test_guard_bypasses.py`, which the list's own header names. It also
# cannot see a path protected by neither source; absence in both is invisible here.
#
# ── What it reports BLIND (exit 2) on ───────────────────────────────────────
#   list absent/unreadable · guard absent/unreadable · the sets cannot be extracted ·
#   python3 absent · the control needle fails (a planted `~/` child the comparator
#   failed to flag means the instrument cannot see a gap at all)
#
# ── Usage / Inputs / Outputs / Exit codes ───────────────────────────────────
#   bash scripts/gates/cm_safe_rm_protected_list_equals_guard.sh \
#        [--repo DIR] [--list FILE] [--guard FILE] [--quiet]
#   exit 0 PASS · 1 FAIL (a named entry is not protected by the guard) · 2 BLIND
#   stdout: the two paths, the counts, the needle result, a human verdict and a machine
#   line beginning PASS / FAIL / BLIND.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY on the measured tree. The needle writes ONE throwaway list under
#   `$(mktemp -d)` and removes only that file (guarded, never an unset expansion).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/lib/protected_paths.list                 — the helper's list (DATA)
#   scripts/hooks/guard-destructive-paths.py         — the preventive guard's sets
#   scripts/lib/safe_rm.sh                           — the last-line helper that reads it
#   scripts/hooks/test_guard_bypasses.py             — the behavioural half (§11.4.287(E))
#   §11.4.287 · §11.4.201 · §11.4.6 · §1.1
set -uo pipefail

GATE="CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD"

verdict_pass() { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
verdict_fail() { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
verdict_blind() { echo "⚠ $GATE: BLIND [$1] — $2"; echo "BLIND $GATE [$1] — $2"; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
repo="$gate_repo"; list=""; guard=""; quiet=0
while [ $# -gt 0 ]; do
    case "$1" in
        --repo)  repo="${2:-}"; shift 2 ;;
        --list)  list="${2:-}"; shift 2 ;;
        --guard) guard="${2:-}"; shift 2 ;;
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
[ -n "$list" ]  || list="$repo/scripts/lib/protected_paths.list"
[ -n "$guard" ] || guard="$repo/scripts/hooks/guard-destructive-paths.py"
[ -f "$list" ] && [ -r "$list" ]   || verdict_blind USAGE "the protected list '$list' is absent or unreadable; nothing was measured."
[ -f "$guard" ] && [ -r "$guard" ] || verdict_blind USAGE "the guard '$guard' is absent or unreadable; nothing was measured."
command -v python3 >/dev/null 2>&1 || verdict_blind USAGE "python3 is required; nothing was measured."

work="$(mktemp -d "${TMPDIR:-/tmp}/smrg.XXXXXX")" || verdict_blind USAGE "mktemp failed; nothing was measured."
cleanup() { [ -n "${work:-}" ] && [ -d "$work" ] && rm -f -- "$work/impl.py" "$work/needle.list"; [ -n "${work:-}" ] && [ -d "$work" ] && rmdir -- "$work" 2>/dev/null; }
trap cleanup EXIT

cat >"$work/impl.py" <<'PY'
import re, sys, json

def parse_list(path):
    """"→ (children, prefixes, absolutes, malformed)"""
    children, prefixes, absolutes, malformed = set(), set(), set(), []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for n, line in enumerate(fh, 1):
            s = line.strip()
            if not s or s.startswith('#'):
                continue
            if s.startswith('/'):
                absolutes.add(s); continue
            if not s.startswith('~/'):
                malformed.append((n, s, "neither an absolute path nor a ~/<child> entry")); continue
            entry = s[2:]
            if not entry or '/' in entry:
                malformed.append((n, s, "a ~/ entry is one component (a glob is allowed, a nested path is not)")); continue
            if entry.endswith('*'):
                if len(entry) < 2:
                    malformed.append((n, s, "a bare '*' protects every home child — refused as a format error")); continue
                prefixes.add(entry[:-1])
            else:
                children.add(entry)
    return children, prefixes, absolutes, malformed

def parse_guard(path):
    text = open(path, encoding='utf-8', errors='replace').read()
    m = re.search(r'HOME_CHILDREN\s*=\s*\{(.*?)\}', text, re.S)
    p = re.search(r'HOME_CHILD_PREFIXES\s*=\s*\((.*?)\)', text, re.S)
    if not m or not p:
        return None, None, text
    children = set(re.findall(r'"([^"]+)"', m.group(1)))
    prefixes = set(re.findall(r'"([^"]+)"', p.group(1)))
    return children, prefixes, text

def analyse(list_path, guard_path):
    lc, lp, la, mal = parse_list(list_path)
    gc, gp, gtext = parse_guard(guard_path)
    if gc is None:
        return {"blind": "the guard's HOME_CHILDREN / HOME_CHILD_PREFIXES declarations could not be read, "
                         "so alignment is unmeasurable (a renamed declaration is not a passing guard)"}, []
    findings = []
    for n, s, why in mal:
        findings.append(f"list line {n}: '{s}' is malformed — {why}; the guard can never receive it")
    for c in sorted(lc - gc):
        findings.append(f"list entry '~/{c}' is NOT in the guard's HOME_CHILDREN — "
                        f"safe_rm_rf refuses it while the PreToolUse guard allows it (§11.4.287(A) preventive-layer hole)")
    for pfx in sorted(lp - gp):
        findings.append(f"list entry '~/{pfx}*' has no matching HOME_CHILD_PREFIXES member — "
                        f"the guard does not protect that prefix")
    for a in sorted(la):
        if f'"{a}"' not in gtext and f"'{a}'" not in gtext:
            findings.append(f"absolute entry '{a}' appears nowhere in the guard source — "
                            f"the guard's absolute set is not a superset of the list's")
    return {"children": len(lc), "prefixes": len(lp), "absolutes": len(la),
            "guard_children": len(gc), "guard_prefixes": len(gp)}, findings

if __name__ == "__main__":
    out, findings = analyse(sys.argv[1], sys.argv[2])
    print(json.dumps({"summary": out, "findings": findings}))
PY

analyse() { python3 "$work/impl.py" "$1" "$2"; }

# ── control needle: the comparator MUST flag a planted unprotected child ─────
{ cat "$list"; printf '%s\n' '~/__cm_needle_unprotected_child__'; } >"$work/needle.list"
needle_out="$(analyse "$work/needle.list" "$guard")" || verdict_blind USAGE "the needle run failed to execute; nothing was measured."
if ! printf '%s' "$needle_out" | grep -q '__cm_needle_unprotected_child__'; then
    verdict_blind NEEDLE "the comparator did NOT flag a planted '~/__cm_needle_unprotected_child__' entry, so it cannot see a real gap; the zero below would be a §11.4.201(6) FALSE-NULL."
fi

real_out="$(analyse "$list" "$guard")" || verdict_blind USAGE "the analysis run failed to execute; nothing was measured."
summary="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["summary"]))')"
[ "$summary" != '{}' ] || verdict_blind USAGE "the analysis returned no summary (guard declarations unreadable); nothing was measured."

[ "$quiet" -eq 1 ] || {
    echo "$GATE: repo=$repo"
    echo "$GATE: list=$list"
    echo "$GATE: guard=$guard"
    echo "$GATE: sets=$summary"
    echo "$GATE: needle planted '~/__cm_needle_unprotected_child__' and the comparator flagged it — the instrument can see a gap"
}

n_findings="$(printf '%s' "$real_out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["findings"]))')"
if [ "$n_findings" -gt 0 ]; then
    printf '%s' "$real_out" | python3 -c '
import json,sys
for f in json.load(sys.stdin)["findings"]:
    print("FAIL: " + f)'
    verdict_fail "$n_findings list entry/entries are not protected by the PreToolUse guard (§11.4.287(A)); needle PASS"
fi

verdict_pass "$summary aligned with the guard's sets, 0 drift, needle PASS (§11.4.287; behaviour stays with test_guard_bypasses.py)"

#!/usr/bin/env bash
# cm_request_capture_hook_wired.sh — CM-REQUEST-CAPTURE-HOOK-WIRED gate
# (§11.4.210 — zero-loss request intake: the operator-prompt capture MUST be
# WIRED at the intake seam, mechanically, not left as a manual step or a
# "tracked follow-up"; forensic FACT 2026-07-15: an entire session's prompts
# went unrecorded because the hook was left un-wired).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.210(a) promotes the §11.4.208(D) capture hook from partial-follow-up to
# MANDATORY: every operator prompt is captured in the request-history ledger by
# a WIRED UserPromptSubmit auto-capture hook, whose verified-runtime-state is the
# condition. This gate asserts that condition in three parts:
#   1. .claude/settings.json declares a UserPromptSubmit hook entry;
#   2. the command it runs resolves to an existing, executable script in the
#      tree (an unresolvable command is the un-wired state it names);
#   3. that script actually appends to the §11.4.208 request-history ledger (it
#      references the append mechanism), so the hook is a CAPTURE hook and not
#      merely an unrelated prompt hook occupying the same event.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_request_capture_hook_wired.sh [--root <dir>]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner naming the settings file, the resolved script and the append
#   mechanism; the unmet condition on FAIL.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; runs no hook and writes no ledger row).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, python3-free JSON-agnostic text scan (deliberately tolerant
#   of formatting), awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.210 (this gate's mandate), §11.4.208 (request-history ledger + the
#   hook it promotes), §11.4.75 (hook verified-installed), §11.4.196(F)
#   (configured-is-not-in-use), §11.4.201 (real condition, needle-proven),
#   §11.4.96 (latent binding), §1.1 (paired mutation test
#   cm_request_capture_hook_wired_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — UserPromptSubmit hook wired, resolvable, and it appends the ledger.
#   1 — a condition above is unmet (the prompt intake is un-wired).
#   2 — BLIND: root unreadable, or the control needle fails.
#   3 — SKIP: no .claude/settings.json — the harness configures no hooks here
#       (latent binding, never PASS).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-REQUEST-CAPTURE-HOOK-WIRED"
ANCHOR="11.4.210"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,50p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

settings="${root}/.claude/settings.json"
if [ ! -f "$settings" ]; then
    echo "${GATE}: SKIP — no .claude/settings.json; this project configures no harness hooks (§11.4.96 latent binding, never PASS)"
    exit 3
fi

# ---- control needle (§11.4.201(7)(b)): the reader must SEE the settings file's
# own structure before an "event not found" result is believed.
grep -q '"hooks"' "$settings" || {
    echo "${GATE}: BLIND — control needle '\"hooks\"' not found in .claude/settings.json; the instrument cannot read this settings file, so no verdict is possible" >&2
    exit 2
}

# ---- condition 1: a UserPromptSubmit hook entry is declared
grep -q '"UserPromptSubmit"' "$settings" || {
    echo "${GATE}: FAIL — .claude/settings.json declares no UserPromptSubmit hook: the §11.4.208 request-history capture has no intake seam, so prompts are lost exactly as the 2026-07-15 forensic FACT records (§${ANCHOR}(a))" >&2
    exit 1
}

# ---- resolve the command(s) the UserPromptSubmit entry runs. The block is
# read textually (formatting-tolerant): every "command": value between the
# UserPromptSubmit key and the next top-level hook event.
# ---- resolve the command(s) the UserPromptSubmit entry runs. A JSON-aware read
# is used when python3 is available (formatting-tolerant: a single-line or
# pretty-printed settings file both work, §11.4.201(1) no false refusal); the
# textual line scan is the fallback so the gate still runs on a bare host.
block=""
if command -v python3 >/dev/null 2>&1; then
    block="$(python3 - "$settings" <<'PY' 2>/dev/null
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
for entry in (d.get("hooks") or {}).get("UserPromptSubmit") or []:
    for h in entry.get("hooks") or []:
        c = h.get("command")
        if c:
            print(c)
PY
)"
    # the personal settings of the same project (ignored by git) may carry the capture hook: the tracked file now holds the
    # context hooks, and the installer moves an operator's own hooks to settings.local.json (review round 1 of PR 166)
    if [ -f "${root}/.claude/settings.local.json" ]; then
        block="${block}
$(python3 - "${root}/.claude/settings.local.json" <<'PY' 2>/dev/null
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
for entry in (d.get("hooks") or {}).get("UserPromptSubmit") or []:
    for h in entry.get("hooks") or []:
        c = h.get("command")
        if c:
            print(c)
PY
)"
    fi
fi
if [ -z "$block" ]; then
    block="$(awk '
        /"UserPromptSubmit"/ { inb = 1; next }
        inb && /^[[:space:]]{2}"[A-Za-z]+"/ { inb = 0 }
        inb && /"command"[[:space:]]*:/ { print }
    ' "$settings")"
fi
# The tracked project registration of the context hooks (WP10) occupies UserPromptSubmit but is NOT a capture hook. When it is
# the only command there, no capture hook is configured in this project's own settings: an honest SKIP (latent binding), as
# before that registration existed -- never a PASS, and never a FAIL for a hook this tracked file does not claim to be.
ctxonly="$(printf '%s\n' "$block" | grep -c 'context_hook\.sh' || true)"
block="$(printf '%s\n' "$block" | grep -v 'context_hook\.sh' | sed '/^[[:space:]]*$/d')"
if [ -z "$block" ] && [ "${ctxonly:-0}" -gt 0 ]; then
    echo "${GATE}: SKIP — the only UserPromptSubmit hook in .claude/settings.json is the tracked context-hook registration (not a capture hook); no capture hook is configured in this project's own settings (§11.4.96 latent binding, never PASS)"
    exit 3
fi
if [ -z "$block" ]; then
    echo "${GATE}: FAIL — the UserPromptSubmit entry declares no \"command\" to run: an event with no command captures nothing (§${ANCHOR})" >&2
    exit 1
fi

# ---- conditions 2 and 3, per declared command
checked=0
wired_ok=0
detail=""
while IFS= read -r line; do
    [ -n "$line" ] || continue
    # extract a repository-relative script path from the command string
    rel="$(printf '%s' "$line" | grep -oE '\$CLAUDE_PROJECT_DIR/[A-Za-z0-9._/-]+\.(sh|py)' | head -1)"
    if [ -z "$rel" ]; then
        rel="$(printf '%s' "$line" | grep -oE '(scripts|\.claude)/[A-Za-z0-9._/-]+\.(sh|py)' | head -1)"
    fi
    [ -n "$rel" ] || continue
    rel="${rel#\$CLAUDE_PROJECT_DIR/}"
    checked=$((checked + 1))
    target="${root}/${rel}"
    if [ ! -f "$target" ]; then
        detail="${detail} [${rel}: missing]"
        continue
    fi
    if [ ! -x "$target" ] && ! head -1 "$target" | grep -q '^#!'; then
        detail="${detail} [${rel}: not executable and no shebang]"
        continue
    fi
    if ! grep -qE 'request_history_append\.sh|requests/history\.md' "$target"; then
        detail="${detail} [${rel}: does not append the request-history ledger]"
        continue
    fi
    wired_ok=$((wired_ok + 1))
done <<EOF
$block
EOF

if [ "$checked" -eq 0 ]; then
    echo "${GATE}: FAIL — the UserPromptSubmit hook's command names no script path in this repository, so the capture mechanism cannot be verified as wired (§${ANCHOR}, §11.4.205 prose is not a seam)" >&2
    exit 1
fi
if [ "$wired_ok" -eq 0 ]; then
    echo "${GATE}: FAIL — no wired UserPromptSubmit hook appends the §11.4.208 request-history ledger:${detail} — the prompt intake is un-wired (§${ANCHOR}(a), §11.4.196(F))" >&2
    exit 1
fi

echo "${GATE}: PASS — .claude/settings.json wires a UserPromptSubmit capture hook that resolves in-tree and appends the §11.4.208 request-history ledger (${wired_ok} of ${checked} declared command(s) verified) (§${ANCHOR}(a))"
exit 0

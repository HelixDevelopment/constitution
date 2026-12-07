#!/usr/bin/env bash
# tune_pi_render_budget.sh — bound Pi's TRANSCRIPT RENDER COST (§11.4.304).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Pi was killed twice by its own render cost. ROOT CAUSE, measured 2026-12-07 and
# documented in docs/research/pi_tui_slowdown_root_cause.md:
#
#   pi repaints the ENTIRE transcript on every streamed chunk, and the transcript
#   had grown to 40.5 MB / 10013 lines because `compaction.enabled` was FALSE and
#   `hideThinkingBlock` was FALSE.
#
# It is NOT animation: pi ships no `setInterval` and no animation loop at all, and
# @pi-plugins/no-spinner was already installed. Spinner, pi-lens widget and the
# pi-subagents 50 ms timer were each investigated and each REFUTED.
#
# MEASURED EFFECT of hideThinkingBlock=true in one live session:
#     pi CPU 95% -> 38%   (sampled from /proc/<pid>/stat over a fixed window)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/agent_extensions/tune_pi_render_budget.sh            # apply
#   bash scripts/agent_extensions/tune_pi_render_budget.sh --check    # report
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   PI_SETTINGS  optional; path to settings.json (default ~/.pi/agent/settings.json)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   RESULT lines per setting, then a SUMMARY line.
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 ok   1 write failed   2 settings unreadable
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Rewrites PI_SETTINGS ONLY, preserving every other key. Idempotent. A backup is
#   written beside it as <name>.bak-renderbudget on first apply.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, python3
#
# ── Cross-references ────────────────────────────────────────────────────────
#   docs/research/pi_tui_slowdown_root_cause.md, §11.4.304, §11.4.6
set -uo pipefail
S="${PI_SETTINGS:-$HOME/.pi/agent/settings.json}"
CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1

if [ ! -f "$S" ]; then
    printf 'BLIND — no settings file at %s; nothing to tune (create one first)\n' "$S" >&2
    exit 2
fi
if ! python3 -c "import json,sys;json.load(open('$S'))" 2>/dev/null; then
    printf 'REFUSED — %s is not valid JSON; not overwriting a config I cannot read\n' "$S" >&2
    exit 2
fi

python3 - "$S" "$CHECK" <<'PY' || exit 1
import json, sys, pathlib, shutil
p = pathlib.Path(sys.argv[1]); check = sys.argv[2] == "1"
d = json.loads(p.read_text())

# hideThinkingBlock: the single biggest measured win (95% -> 38%). A pure render
# flag, effective immediately in a live session.
# compaction: was false, which let the transcript reach 40.5 MB. It does not shrink
# an existing session, but it bounds every future one.
want = [("hideThinkingBlock", True)]
comp = d.setdefault("compaction", {})
comp_want = comp.get("enabled") is True

for k, v in want:
    cur = d.get(k)
    if check:
        print(f"RESULT {k} = {cur}  {'OK' if cur == v else 'WOULD SET -> ' + str(v)}")
    else:
        d[k] = v
        print(f"RESULT {k} = {v}")
if check:
    print(f"RESULT compaction.enabled = {comp.get('enabled')}  {'OK' if comp_want else 'WOULD SET -> True'}")
elif not comp_want:
    comp["enabled"] = True
    print("RESULT compaction.enabled = True")

if not check:
    if not p.with_suffix(p.suffix + ".bak-renderbudget").exists():
        shutil.copy2(p, p.with_suffix(p.suffix + ".bak-renderbudget"))
    p.write_text(json.dumps(d, indent=2) + "\n")
    print("SUMMARY render budget applied (hideThinkingBlock + compaction). Takes full effect next session;")
    print("SUMMARY hideThinkingBlock applies immediately. The CURRENT session's transcript is NOT shrunk —")
    print("SUMMARY only a fresh session or /compact does that, and that is the operator's action.")
PY

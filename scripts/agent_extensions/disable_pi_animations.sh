#!/usr/bin/env bash
# disable_pi_animations.sh — turn OFF Pi's per-repaint UI work (§11.4.304).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Pi burns ~half a core WHILE IDLE because its TUI repaints, and the cost is
#   (repaint events per second) x (transcript size)
# (measured 2026-12-07, docs/research/pi_tui_slowdown_root_cause.md). The idle
# spinner is only ONE contributor and `@pi-plugins/no-spinner` is not sufficient:
# the heaviest per-repaint widget was pi-lens, rendering stacked per-file rows
# plus an LSP footer status on every frame. This script disables that UI work.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/agent_extensions/disable_pi_animations.sh            # apply
#   bash scripts/agent_extensions/disable_pi_animations.sh --check    # report only
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   PI_LENS_CONFIG  optional; path to the pi-lens config (default ~/.pi-lens/config.json)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One RESULT line per setting, then a SUMMARY line.
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 applied/reported successfully   1 write failed   2 config unreadable
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Rewrites PI_LENS_CONFIG ONLY. Preserves every other key. Idempotent.
#   Takes effect on the NEXT pi session — it cannot alter a running process.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, python3
#
# ── Cross-references ────────────────────────────────────────────────────────
#   docs/research/pi_tui_slowdown_root_cause.md
#   scripts/agent_extensions/install_pi_required_packages.sh
#   §11.4.304, §11.4.272, §11.4.6
set -uo pipefail
CFG="${PI_LENS_CONFIG:-$HOME/.pi-lens/config.json}"
CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1
if [ -f "$CFG" ] && ! python3 -c "import json,sys;json.load(open('$CFG'))" 2>/dev/null; then
    printf 'REFUSED — %s exists but is not valid JSON; not overwriting a config I cannot read\n' "$CFG" >&2
    exit 2
fi
if [ "$CHECK" = "1" ]; then
    python3 - "$CFG" <<'PY'
import json, sys, pathlib
p = pathlib.Path(sys.argv[1])
d = json.loads(p.read_text()) if p.exists() else {}
ui = d.get("ui") or {}
for k in ("hideLspStatus", "compactWidget"):
    print(f"RESULT ui.{k} = {ui.get(k, False)}")
PY
    exit 0
fi
mkdir -p "$(dirname "$CFG")" || exit 1
python3 - "$CFG" <<'PY' || exit 1
import json, sys, pathlib
p = pathlib.Path(sys.argv[1])
d = {}
if p.exists():
    try: d = json.loads(p.read_text())
    except Exception: d = {}
ui = d.setdefault("ui", {})
for k in ("hideLspStatus", "compactWidget"):
    ui[k] = True
    print(f"RESULT ui.{k} = True")
p.write_text(json.dumps(d, indent=2) + "\n")
print("SUMMARY pi-lens per-repaint UI work disabled (takes effect next pi session)")
PY

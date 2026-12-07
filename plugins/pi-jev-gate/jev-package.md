# pi decision-layer integration (§11.4.280)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T23:06:35Z |
| Status | active |
Installed by `plugins/pi-jev-gate/` — a Pi extension that intercepts tool calls and
consults a Jev decision model before a judgement-shaped call executes.

- Mechanism: `pi.on("tool_call")` (fires before execution; may return `{block:true}`).
  This is a real interception point, not the documented fallback this note used to
  describe.

- Extension file: `~/.pi/agent/extensions/pi-jev-gate.ts` (auto-discovered).
- Status command: `/jev-gate` (reports mode, endpoints, calibration; changes nothing).
- Mode: shadow by default (`~/.config/jev/env`); enforce requires a LOCAL endpoint
  and a calibrated `gate` question type (`~/.config/jev/jev-thresholds.json`).

- Decisions and degradations are logged to `~/.local/state/jev/decisions.jsonl`
  with `agent: "pi"` (same row contract as the Claude Code gate, so `jev-status.sh`
  and `jev-report.sh` read them unchanged).

## Coverage (§11.4.280(C) — the gaps are stated, not hidden)

GATED: `bash`, `write`, `edit`, `run_application`, and any tool whose name matches
the mutation pattern, plus a read-only tool carrying a destructive payload.

NOT GATED:

- MCP tool calls — a separate execution path that never reaches this process's
  `tool_call` handler.

- Subagent tool calls — same reason.
- Read-only tool calls (`read`, `grep`, `find`, `ls`, …) — not judgement-shaped, and
  deliberately excluded so decision capacity is not spent on them.

An `ask` verdict in enforce mode needs an interactive UI; a headless run steps
aside and records that it did.

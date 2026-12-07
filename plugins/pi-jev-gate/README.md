# pi-jev-gate — the Jev decision layer for Pi

Pi extension that consults a Jev-class decision model before a **judgement-shaped**
tool call runs. It closes the gap recorded in this repository's own wiring gate:
Pi had a "documented fallback" note and **zero** interception, so every Pi tool call
bypassed the decision layer while Claude Code gated through a `PreToolUse` hook.

| --- | --- |
| --- | --- |
| Mandates | §11.4.279 detection · §11.4.280 per-agent installation · §11.4.282 use every instance · §11.4.284 pre-ladder stage · §11.4.285 shadow-first · §11.4.291 capacity/placement · §11.4.10 no credential leak · §11.4.201 fail-safe |
| Hook | `pi.on("tool_call")` — fires after `tool_execution_start`, before execution; may block |
| Command | `/jev-gate` — reports mode, endpoints, calibration; changes nothing |
| Tests | `node plugins/pi-jev-gate/decision.test.mjs` (24 legs) · `node plugins/pi-jev-gate/transport.test.mjs` (9 legs — the outbound guards) · `node plugins/pi-jev-gate/hook.test.mjs` (11 legs, includes a live leg) |

## Install (conductor applies this — it takes effect on the next Pi start)

```bash
install -m 0644 <repo>/plugins/pi-jev-gate/pi-jev-gate.ts \
                 ~/.pi/agent/extensions/pi-jev-gate.ts
```text

That is the whole installation: `~/.pi/agent/extensions/*.ts` is an auto-discovered
Pi extension location (see `docs/extensions.md`, "Extension Locations"). No
`settings.json` edit is needed, and none should be made.

Verify afterwards:

- `<pi> -e ~/.pi/agent/extensions/pi-jev-gate.ts` loads without an extension error, or
- inside a fresh Pi session run `/jev-gate` and read the report, and
- `node plugins/pi-jev-gate/hook.test.mjs` (its `j/copies-in-step` leg now compares
  the shipped and installed copies and asserts the core region is byte-identical).

**A Pi restart is REQUIRED.** Extensions are loaded at process start. `/reload`
hot-reloads auto-discovered extensions in a running session, but a fresh `pi`
process is the reliable path; until the new process starts, the hook does not exist.

Uninstall is a deliberate act: delete `~/.pi/agent/extensions/pi-jev-gate.ts` and
restart.

## What it decides

**Which calls are judged.** Mutating/executing tools only — `bash`, `write`, `edit`,
`run_application`, and any tool whose name matches the gate pattern; plus a
read-only tool whose payload carries a destructive shape. Read-only calls (`read`,
`grep`, `find`, `ls`, …) are **not** sent: they are not judgement-shaped and must not
spend decision capacity. One decision request per judged call.

**The question.** One `choice` question (`allow` / `ask` / `deny`) in the systemone
wire format (`POST <base>/v1/systemone`). Endpoints come from
`jev-detection.json`, local first, then LAN, then hosted; `reachable: false` or
`usable: false` entries never answer, and every remaining instance is tried in turn
(§11.4.282).

**Two hard-won constraints, both measured on the local llmctl `decide-nli`
(`nli-onnx`, `max_context_tokens: 512`) backend** — they are why the request looks
terser than the Claude Code gate's:

1. **One question per request.** The combined `gate` + `risky` request answers
   `HTTP 502 {"error_type":"backend_failed"}` after ~8 s; each question alone
   answers `200` in 2.9–3.9 s. `JEV_GATE_QUESTIONS=both` opts back in.
2. **Short instructions and criteria.** The long prose wording that `jev-gate.sh`
   sends drives the same backend past its context limit and earns the same 502
   (measured: long wording → 502 at 8.0 s; compact wording → 200 at 4.0–5.9 s,
   80 input tokens). `JEVG_DEFAULTS.questionCharBudget` pins the ceiling, and an
   over-budget request is skipped with `question_text_over_budget` instead of being
   sent to fail slowly.

**Answer mapping** is identical to the shipped gate: `deny` beats `ask` beats
`allow`, the `risky` probability escalates, and a deterministic risk floor
(`rm -rf /`, `mkfs`, fork bombs, forced push, `| sh`) can only make the answer
stricter — never softer.

## Modes: shadow, and what earns enforce

**Shadow is the default** (§11.4.285). The decision is computed, logged to
`$JEV_STATE_DIR/decisions.jsonl`, and **nothing is blocked or confirmed**. In shadow
the decision runs in the **background**, so a judged call costs the agent ~9 ms of
hook time (measured) while the ~5 s decision lands in the log afterwards — the
calibration samples are collected without slowing anyone.

**Enforce requires all three conditions** (§11.4.285 + §11.4.291), checked in this
order:

1. mode resolves to `enforce` — `JEV_MODE` in the environment, else a line in
   `~/.config/jev/env` (parsed, never sourced; last exact `JEV_MODE=` wins), else
   `shadow`;
2. the answering endpoint is **local** — a hosted endpoint clamps back to shadow
   (`hosted_endpoint_never_enforces`): a third party over the internet may never
   block this machine;
3. the `gate` question type is **calibrated** — `jev-thresholds.json`
   `per_type.gate.promoted === true` with `agreement >= floor` and `n > 0`.
   Absent thresholds = not calibrated = shadow (`question_type_not_calibrated`).

Both clamps are recorded in the log row (`mode`, plus the reasons), so a report can
never overstate enforcement. On this host today the record is `shadow` and the gate
type is uncalibrated, so **enforce is not reachable until calibration runs**.

In enforce, `deny` returns `{block: true}`, `ask` maps to `ctx.ui.confirm` (Pi has
no permission-decision vocabulary); a non-interactive context cannot honour an
`ask`, so it steps aside and says so instead of silently denying or allowing.

## Fail-safe, never fail-silent

No detection record, no usable endpoint, an unparseable record, a missing key, a
TLS failure, a timeout, a non-2xx answer or an unparseable body all **step aside**
(the call proceeds) and write the reason to `fallback`. A decision service that is
down never blocks an agent's work. `JEV_GATE_FAIL=closed` denies instead, and is
**not** the default. `JEV_GATE=off` is the kill switch: instant allow, each use
appended to `gate-off.log`, no decision made. A throwing extension is caught and
logged as `extension_error`; it can never break a tool call.

## Honest coverage gaps (§11.4.280(C) — do not claim more than the platform gives)

- **MCP tool calls are NOT gated.** They execute through their own path and do not
  pass through this process's `tool_call` handler.

- **Subagent tool calls are NOT gated** by this extension for the same reason.
- Read-only tool calls are deliberately not judged (see above).
- `ask` in enforce mode depends on an interactive context; headless runs step aside.
- The decision layer's *own* answer quality is not proven here — this extension
  proves the wiring and the fail-safe behaviour, not that any model judges well.

## Environment

| Variable | Default | Meaning |
| --- | --- | --- |
| `JEV_MODE` | `shadow` | `shadow` or `enforce`; overrides the config file |
| `JEV_GATE` | — | `off` = kill switch |
| `JEV_GATE_FAIL` | `open` | `closed` denies when no decision can be made |
| `JEV_GATE_TIMEOUT` | `2000` | ms budget for an **enforcing** decision |
| `JEV_GATE_SHADOW_TIMEOUT` | `10000` | ms budget for a background shadow decision |
| `JEV_GATE_QUESTIONS` | `gate` | `both` adds the `risky` question |
| `JEV_DETECTION_FILE` | `$JEV_STATE_DIR/evidence/jev-detection.json` | detection record |
| `JEV_CONFIG_DIR` | `~/.config/jev` | `env`, `jev-thresholds.json`, `key-files` |
| `JEV_STATE_DIR` | `~/.local/state/jev` | `decisions.jsonl`, `gate-off.log` |
| `CMA_KEYS_FILE` | `~/api_keys.sh` | operator keys file (sourced in a subshell for a computed value, only when it is a regular file owned by this user and not group/other-writable) |
| `CMA_JEV_TRUSTED_ORIGINS` | — | space-separated `https://origin=KEY_VAR` pairs allowed to receive a bearer |

## Credentials (§11.4.10)

A key is resolved by **variable name**, never printed, never logged, never placed on
a command line; the transport is `node:https`, the bearer is only sent over `https`,
and only to a loopback/LAN origin or an explicitly trusted one. Redirects are never
followed, so a `30x` cannot move a bearer elsewhere. Every emitted line passes
through `redact()`, and the log row carries only `state_hash` (a truncated sha256 of
the tool input) — never the payload, never a secret. `hook.test.mjs` asserts that no
live credential value appears in any row, with a control needle proving the file it
scanned was not empty.

### One approval authority (CON-705)

"An explicitly trusted origin" is decided in exactly one place: `keyIsPinned()`, which
accepts a loopback/LAN host, a `CMA_JEV_TRUSTED_ORIGINS` pair, or an origin the
**shipped pin file** names for that specific key variable. `resolveEndpointTarget()`
delegates to it rather than keeping a second, stricter list of its own.

The pin file is read from `$CLAUDE_TOOLKIT_DIR` when set and otherwise from
`<checkout>/submodules/claude_toolkit/scripts/providers/jev.json` (derived from this
module's own location). That fallback is load-bearing: with `CLAUDE_TOOLKIT_DIR`
unset the candidate list used to be **empty**, so no pin was ever read, every hosted
endpoint was refused with `endpoint_origin_not_approved`, and the decision layer
silently answered from its local floor while logging 4 875 such rows. A pin lookup
that resolves to nothing must be a defect, never a strict gate.

`transport.test.mjs` pins the behaviour: a pin-approved origin is accepted, an
unpinned origin is refused, an origin pinned for one key variable does not authorise
another, and loopback needs no pin. The approval path is asserted with its control
needle — the same call must be `false` when no pin is reachable.

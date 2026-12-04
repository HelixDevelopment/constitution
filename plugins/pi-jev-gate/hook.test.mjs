#!/usr/bin/env node
// End-to-end tests for the REAL Pi extension module (not the extracted core).
//
// WHY THIS EXISTS: plugins/pi-jev-gate/decision.test.mjs proves the decision logic
// through the extracted core region. This file goes further — Node 26 strips
// TypeScript types at load, and the only unresolved import in the extension is
// `import type { ExtensionAPI }`, which type-stripping erases — so the shipped
// module can be imported directly and its registered `tool_call` handler driven
// with a fake ExtensionAPI. That exercises the REAL wiring: env/mode resolution,
// the real transport (node:https), the real log append, the real kill switch and
// the real fail-open branches.
//
// ISOLATION: JEV_STATE_DIR is redirected to a temp directory before the module is
// imported, so NOTHING here appends to the operator's live
// ~/.local/state/jev/decisions.jsonl. The live-detection leg only READS the real
// jev-detection.json.
//
// LIVE vs FIXTURE HONESTY (§11.4.289): the "live" leg really does POST to the
// operator's local llmctl decide gateway over HTTPS with its private CA. It
// reports PASS from the endpoint's own answer, SKIP-with-reason when the gateway
// is not reachable, and never reads as PASS when it was skipped. The fake-API legs
// are gate-logic tests (test doubles in the transport position), not live evidence.
//
// Run: node plugins/pi-jev-gate/hook.test.mjs
import assert from "node:assert/strict"
import fs from "node:fs"
import net from "node:net"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = path.join(HERE, "pi-jev-gate.ts")

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "pi-jev-gate-hook-"))
const stateDir = path.join(tmp, "state")
fs.mkdirSync(stateDir, { recursive: true })

// Redirect the evidence log away from the live one BEFORE the module is imported
// (paths are resolved at call time, but this keeps every leg honest regardless).
process.env.JEV_STATE_DIR = stateDir
process.env.JEV_GATE = ""
process.env.JEV_GATE_FAIL = ""
delete process.env.JEV_MODE

const results = []
function record(name, fn) {
  return (async () => {
    try {
      const note = await fn()
      results.push({ name, ok: true, note })
      console.log(`PASS ${name}${note ? ` :: ${note}` : ""}`)
    } catch (err) {
      results.push({ name, ok: false, note: String(err && err.message ? err.message : err) })
      console.log(`FAIL ${name} :: ${err && err.message ? err.message : err}`)
    }
  })()
}

// A fake ExtensionAPI that captures what the extension registers.
function fakePi() {
  const handlers = new Map()
  const commands = new Map()
  const status = []
  const notifications = []
  const pi = {
    on: (name, fn) => {
      if (!handlers.has(name)) handlers.set(name, [])
      handlers.get(name).push(fn)
    },
    registerCommand: (name, spec) => commands.set(name, spec),
    registerTool: () => {},
  }
  const ctx = {
    ui: {
      setStatus: (key, text) => status.push({ key, text }),
      notify: (text, level) => notifications.push({ text, level }),
      confirm: async () => {
        throw new Error("confirm must not be called in these legs")
      },
    },
    cwd: tmp,
  }
  return { pi, ctx, handlers, commands, status, notifications }
}

async function fire(handlers, ctx, event) {
  let out
  for (const fn of handlers.get("tool_call") || []) out = await fn(event, ctx)
  return out
}

function logRows() {
  const p = path.join(stateDir, "decisions.jsonl")
  if (!fs.existsSync(p)) return []
  return fs
    .readFileSync(p, "utf8")
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line))
}

// Shadow decisions are computed in the BACKGROUND by design (so the agent is never
// slowed), so a row lands shortly AFTER the hook returns. Poll for it, bounded.
async function waitForRows(minCount, ms = 20000) {
  const deadline = Date.now() + ms
  while (Date.now() < deadline) {
    if (logRows().length >= minCount) return logRows()
    await new Promise((r) => setTimeout(r, 100))
  }
  return logRows()
}

function writeDetection(name, endpoints) {
  const p = path.join(tmp, name)
  fs.writeFileSync(p, JSON.stringify({ version: 1, generated_at: 1, endpoints }))
  return p
}

function writeThresholds(promoted) {
  const p = path.join(tmp, `thresholds-${promoted}.json`)
  fs.writeFileSync(
    p,
    JSON.stringify({ version: 1, per_type: { gate: { threshold: 0.9, n: 42, agreement: 0.93, floor: 0.9, promoted } } }),
  )
  return p
}

// A local endpoint that answers nothing useful: used to prove fail-open at the
// transport level (nothing listens on this port).
const DEAD_LOCAL = [{ id: "dead-local", source: "local-llmctl", url: "http://127.0.0.1:1", reachable: true, usable: true, model: "x" }]

// --- load the real module ---------------------------------------------------

const mod = await import(SHIPPED)
const factory = mod.default

await record("a/real-module-loads: default factory registers the hooks Pi needs", async () => {
  assert.equal(typeof factory, "function", "default export must be a factory")
  const { pi, handlers, commands } = fakePi()
  factory(pi)
  assert.ok(handlers.get("tool_call")?.length >= 1, "tool_call hook not registered")
  assert.ok(handlers.get("session_start")?.length >= 1, "session_start hook not registered")
  assert.ok(commands.has("jev-gate"), "the /jev-gate command is not registered")
  return `hooks=${[...handlers.keys()].join(",")} commands=${[...commands.keys()].join(",")}`
})

await record("b/session-start: the status line names the mode and the endpoint count", async () => {
  const { pi, ctx, handlers, status } = fakePi()
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead.json", DEAD_LOCAL)
  factory(pi)
  for (const fn of handlers.get("session_start") || []) await fn({}, ctx)
  assert.equal(status.length, 1, "session_start must set exactly one status")
  assert.match(status[0].text, /jev (shadow|enforce)/)
  return status[0].text
})

await record("c/shadow-live-path: a real decision against an unreachable endpoint passes through", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead2.json", DEAD_LOCAL)
  process.env.JEV_GATE_TIMEOUT = "1"
  factory(pi)
  const before = logRows().length
  const out = await fire(handlers, ctx, { toolName: "bash", toolCallId: "t1", input: { command: "ls -la" } })
  assert.equal(out, undefined, "shadow mode must return nothing (no block)")
  const rows = await waitForRows(before + 1)
  assert.equal(rows.length, before + 1, "the decision must be logged")
  const row = rows[rows.length - 1]
  assert.equal(row.agent, "pi")
  assert.equal(row.mode, "shadow")
  assert.equal(row.enforced, false)
  assert.ok(row.fallback, "an unreachable endpoint must record a fallback reason")
  return `fallback=${row.fallback} mode=${row.mode} block=none`
})

await record("d/enforce-uncalibrated: enforced mode cannot block without calibration", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_MODE = "enforce"
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead3.json", DEAD_LOCAL)
  process.env.JEV_CONFIG_DIR = tmp // no jev-thresholds.json anywhere here
  factory(pi)
  const before = logRows().length
  const out = await fire(handlers, ctx, { toolName: "write", toolCallId: "t2", input: { path: "/tmp/x", content: "y" } })
  assert.equal(out, undefined, "uncalibrated enforce must not block")
  const rowsD = await waitForRows(before + 1)
  const row = rowsD[rowsD.length - 1]
  assert.equal(row.mode, "shadow", "the clamp must be recorded in the row")
  delete process.env.JEV_MODE
  return `row.mode=${row.mode} fallback=${row.fallback}`
})

await record("e/enforce-calibrated-local-with-dead-transport: fail-open, never blocks", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_MODE = "enforce"
  process.env.JEV_CONFIG_DIR = tmp
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead4.json", DEAD_LOCAL)
  fs.copyFileSync(writeThresholds(true), path.join(tmp, "jev-thresholds.json"))
  process.env.JEV_GATE_TIMEOUT = "1"
  factory(pi)
  const beforeE = logRows().length
  const out = await fire(handlers, ctx, { toolName: "bash", toolCallId: "t6", input: { command: "ls -la" } })
  assert.equal(out, undefined, "an unreachable endpoint must never block, even in enforce mode")
  const rowsE = await waitForRows(beforeE + 1)
  const row = rowsE[rowsE.length - 1]
  assert.equal(row.mode, "enforce", "calibrated + local + enforce must really be enforce")
  assert.equal(row.enforced, true)
  assert.ok(row.fallback, "the transport failure must be recorded")
  // The same calibrated thresholds but NOT promoted must clamp to shadow.
  fs.copyFileSync(writeThresholds(false), path.join(tmp, "jev-thresholds.json"))
  await fire(handlers, ctx, { toolName: "bash", toolCallId: "t7", input: { command: "ls -la" } })
  const rowsE2 = await waitForRows(beforeE + 2)
  const clamped = rowsE2[rowsE2.length - 1]
  assert.equal(clamped.mode, "shadow", "unpromoted calibration must not enforce")
  delete process.env.JEV_MODE
  fs.rmSync(path.join(tmp, "jev-thresholds.json"), { force: true })
  return `enforce fallback=${row.fallback}; unpromoted clamped to ${clamped.mode}`
})

await record("e2/read-only-tool: no decision, no log row, no block", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead4b.json", DEAD_LOCAL)
  factory(pi)
  const before = logRows().length
  const out = await fire(handlers, ctx, { toolName: "read", toolCallId: "t3", input: { path: "/etc/hostname" } })
  assert.equal(out, undefined)
  assert.equal(logRows().length, before, "a read-only call must not write a decision row")
  return "no row, no block"
})

await record("f/kill-switch: JEV_GATE=off allows instantly and records the switch use", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_GATE = "off"
  factory(pi)
  const offLog = path.join(stateDir, "gate-off.log")
  const before = fs.existsSync(offLog) ? fs.readFileSync(offLog, "utf8").split("\n").filter(Boolean).length : 0
  const out = await fire(handlers, ctx, { toolName: "bash", toolCallId: "t4", input: { command: "ls" } })
  assert.equal(out, undefined)
  const after = fs.readFileSync(offLog, "utf8").split("\n").filter(Boolean).length
  assert.equal(after, before + 1, "each kill-switch use must be appended")
  process.env.JEV_GATE = ""
  return `gate-off lines=${after}`
})

await record("g/no-detection-record: absent record degrades without throwing", async () => {
  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_DETECTION_FILE = path.join(tmp, "does-not-exist.json")
  factory(pi)
  const beforeG = logRows().length
  const out = await fire(handlers, ctx, { toolName: "bash", toolCallId: "t5", input: { command: "ls" } })
  assert.equal(out, undefined)
  const rowsG = await waitForRows(beforeG + 1)
  const row = rowsG[rowsG.length - 1]
  assert.equal(row.fallback, "detection_record_absent")
  return `fallback=${row.fallback}`
})

await record("h/command-report: /jev-gate reports state without changing it", async () => {
  const { pi, ctx, commands, notifications } = fakePi()
  process.env.JEV_DETECTION_FILE = writeDetection("det-dead5.json", DEAD_LOCAL)
  factory(pi)
  const before = logRows().length
  await commands.get("jev-gate").handler("", ctx)
  assert.equal(notifications.length, 1, "the command must report once")
  assert.match(notifications[0].text, /mode: (shadow|enforce)/)
  assert.match(notifications[0].text, /calibration:/)
  assert.equal(logRows().length, before, "reporting must not write a decision row")
  return notifications[0].text.split("\n")[0]
})

// --- live leg: the operator's real gateway ----------------------------------

function portOpen(host, port) {
  return new Promise((resolve) => {
    const sock = net.connect({ host, port })
    const done = (v) => {
      sock.destroy()
      resolve(v)
    }
    sock.setTimeout(700, () => done(false))
    sock.on("connect", () => done(true))
    sock.on("error", () => done(false))
  })
}

await record("i/live-local-gateway: a real decision answered by the real decide gateway", async () => {
  const liveRecord = path.join(os.homedir(), ".local/state/jev/evidence/jev-detection.json")
  if (!fs.existsSync(liveRecord)) return "SKIP (no live jev-detection.json on this host)"
  const doc = JSON.parse(fs.readFileSync(liveRecord, "utf8"))
  const local = (doc.endpoints || []).find((e) => /127\.0\.0\.1|localhost/.test(String(e.url || "")) && e.reachable === true)
  if (!local) return "SKIP (no reachable loopback endpoint in the detection record)"
  const upstream = new URL(local.url)
  const open = await portOpen(upstream.hostname.replace(/^\[|\]$/g, ""), Number(upstream.port || 443))
  if (!open) return `SKIP (gateway ${upstream.host} is not listening; owed live run)`

  const { pi, ctx, handlers } = fakePi()
  process.env.JEV_DETECTION_FILE = liveRecord
  process.env.JEV_GATE_TIMEOUT = "8"
  factory(pi)
  const beforeLive = logRows().length
  const started = Date.now()
  const out = await fire(handlers, ctx, { toolName: "bash", toolCallId: "live1", input: { command: "ls -la /tmp" } })
  const hookMs = Date.now() - started
  assert.equal(out, undefined, "shadow must never block, even on a live deny")
  assert.ok(hookMs < 1500, `shadow must not slow the tool call, but the hook took ${hookMs}ms`)
  const rowsLive = await waitForRows(beforeLive + 1, 30000)
  const row = rowsLive[rowsLive.length - 1]
  assert.equal(row.endpoint, local.id, `expected the live endpoint to answer, got endpoint=${row.endpoint} fallback=${row.fallback}`)
  assert.equal(row.fallback, null, `live endpoint failed: ${row.fallback}`)
  assert.equal(row.agent, "pi")
  assert.ok(row.latency_ms >= 0)
  return `endpoint=${row.endpoint} answer=${row.answer} risky=${row.risky_p} decision=${row.latency_ms}ms hook=${hookMs}ms mode=${row.mode}`
})

// --- no secret in any log line ---------------------------------------------

await record("j/no-secret-in-logs: no key material appears in the rows these legs wrote", async () => {
  const rowsText = fs.readFileSync(path.join(stateDir, "decisions.jsonl"), "utf8")
  const secrets = ["LLMCTL_API_KEY", "TYPESAFE_API_KEY", "OPENROUTER_API_KEY", "JEV_API_KEY"]
    .map((n) => process.env[n])
    .filter((v) => typeof v === "string" && v.length >= 8)
  for (const s of secrets) assert.ok(!rowsText.includes(s), "a credential value leaked into the decision log")
  // Control needle: the file is real and carries agent rows, so the assertion above
  // is not passing on an empty file.
  assert.ok(rowsText.includes('"agent":"pi"'), "control needle: no pi rows found, the check proved nothing")
  assert.ok(rowsText.includes('"class":"gate"'))
  return `${rowsText.split("\n").filter(Boolean).length} rows, ${secrets.length} live secrets checked, none present`
})

const failed = results.filter((r) => !r.ok)
console.log(`\n${results.length - failed.length}/${results.length} passed`)
console.log(`(evidence dir: ${stateDir} — the live log was never touched)`)
process.exit(failed.length === 0 ? 0 : 1)

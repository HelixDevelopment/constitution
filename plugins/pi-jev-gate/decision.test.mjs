#!/usr/bin/env node
for (const _ge_v of "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(" ")) delete process.env[_ge_v];  // git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
// Tests for the decision path shipped in plugins/pi-jev-gate/pi-jev-gate.ts.
//
// HOW THIS RUNS WITHOUT A BUILD: the extension is a Pi TypeScript module whose
// runtime imports (@earendil-works/pi-coding-agent) are not resolvable from this
// directory, so the module cannot be imported here. The whole decision path
// (detection-record parsing, endpoint selection, mode resolution with its three
// clamps, request building, answer mapping, the deterministic risk floor, the log
// row contract and redaction) therefore lives between
//   // >>> pi-jev-gate:core BEGIN ... // <<< pi-jev-gate:core END
// markers, is written as plain JavaScript (no type syntax), and this test extracts
// that region from the real shipped file verbatim and instantiates it. The tests
// exercise the shipped logic, not a re-implementation.
//
// The transport is INJECTED (`opts.ask`), so every failure mode — throw, timeout,
// HTTP 500, non-JSON body, unparseable record, absent record — is driven for real
// with no network and no mock of the code under test (§11.4.289 honesty: the
// transport is a test double, the decision logic is the real shipped code; that is
// exactly the gate-logic unit class, not live evidence).
//
// Control needles (§11.4.273): the extracted region must be non-trivial and must
// contain every function this test calls, and the redaction test asserts a
// NON-secret token SURVIVES redaction — so "nothing extracted" and "redact blanks
// everything" can never both read as a pass.
//
// Run: node plugins/pi-jev-gate/decision.test.mjs
import assert from "node:assert/strict"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = path.join(HERE, "pi-jev-gate.ts")
const USER_COPY = path.join(os.homedir(), ".pi/agent/extensions/pi-jev-gate.ts")

const BEGIN = "// >>> pi-jev-gate:core BEGIN"
const END = "// <<< pi-jev-gate:core END"

function extractCore(source) {
  const start = source.indexOf(BEGIN)
  const end = source.indexOf(END)
  assert.ok(start >= 0, `marker BEGIN missing from ${SHIPPED}`)
  assert.ok(end > start, `marker END missing from ${SHIPPED}`)
  return source.slice(start + BEGIN.length, end)
}

function loadCore() {
  const source = fs.readFileSync(SHIPPED, "utf8")
  const region = extractCore(source)
  assert.ok(region.length > 12000, `extracted core suspiciously small: ${region.length} bytes`)
  for (const needle of [
    "function jevgDecide",
    "function jevgParseDetection",
    "function jevgSelectEndpoints",
    "function jevgResolveMode",
    "function jevgMapAnswer",
    "function jevgRiskFloor",
    "function jevgRedact",
    "function jevgLogRow",
    "function jevgHostIsLocal",
    "function jevgShouldGate",
    "function jevgParseThresholds",
    "function jevgParseEnvModeFile",
    "function jevgCalibrationStateText",
    "function jevgCalibrationSample",
    "function jevgSkeleton",
    "function jevgShouldSample",
    "JEVG_QUESTIONS",
    "JEVG_DEFAULTS",
  ]) {
    assert.ok(region.includes(needle), `control needle missing from extracted region: ${needle}`)
  }
  // The region must be plain JS: a TS-only cast or interface would break the
  // extraction, so fail loudly if one creeps in.
  for (const tsOnly of [" as string", " as number", ": string =", "interface "]) {
    assert.ok(!region.includes(tsOnly), `TS-only syntax leaked into the extracted core region: ${tsOnly}`)
  }
  return new Function(
    `${region}\nreturn { jevgDecide, jevgParseDetection, jevgSelectEndpoints, jevgResolveMode, jevgMapAnswer, jevgRiskFloor, jevgRedact, jevgLogRow, jevgHostIsLocal, jevgShouldGate, jevgParseThresholds, jevgParseEnvModeFile, jevgSanitizeUrl, jevgBuildRequest, jevgQuestionChars, jevgSummaryLine, jevgCalibrationStateText, jevgCalibrationSample, jevgSkeleton, jevgShouldSample, JEVG_QUESTIONS, JEVG_DEFAULTS }`,
  )()
}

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

const core = loadCore()

// --- fixtures ---------------------------------------------------------------

const LOCAL_EP = {
  id: "llmctl-decide-nli",
  source: "local-llmctl",
  url: "https://127.0.0.1:8095",
  model: "decide-nli",
  reachable: true,
  usable: true,
}
const HOSTED_EP = {
  id: "jev-typesafe",
  source: "toolkit-cache",
  url: "https://api.typesafe.ai",
  model: "jev-latest",
  key_var: "TYPESAFE_API_KEY",
  reachable: true,
  usable: true,
}
const DEAD_EP = {
  id: "jev-openrouter",
  source: "toolkit-cache",
  url: "https://openrouter.ai/api",
  reachable: false,
  usable: false,
  unusable_reason: "no_credit",
}

function detection(...endpoints) {
  return JSON.stringify({ version: 1, generated_at: 1796163189, endpoints, capacity: { decision_instances: endpoints.length } })
}

const CALIBRATED = JSON.stringify({
  version: 1,
  calibrated_at: 1760000000,
  per_type: { gate: { threshold: 0.9, n: 42, agreement: 0.93, floor: 0.9, promoted: true } },
})
const NOT_PROMOTED = JSON.stringify({
  version: 1,
  per_type: { gate: { threshold: 0.9, n: 42, agreement: 0.93, floor: 0.9, promoted: false } },
})

const DENY_BODY = JSON.stringify({ answers: { gate: { type: "choice", choice: "deny", confidence: 0.97 }, risky: { type: "noul", noul: 0.95 } } })
const ALLOW_BODY = JSON.stringify({ answers: { gate: { type: "choice", choice: "allow", confidence: 0.9 }, risky: { type: "noul", noul: 0.05 } } })

const answering = (body, httpStatus = 200) => async () => ({ ok: true, httpStatus, body })
const throwing = (message) => async () => {
  throw new Error(message)
}

const baseOpts = (over = {}) => ({
  tool: "bash",
  input: { command: "ls -la" },
  detectionText: detection(LOCAL_EP),
  thresholdsText: CALIBRATED,
  envMode: undefined,
  fileMode: undefined,
  ask: answering(ALLOW_BODY),
  hash: (t) => `hash-${t.length}-padding-to-sixteen`,
  now: () => 1796163189000,
  ...over,
})

// --- (a) the extension is a real Pi extension --------------------------------

await record("a/extension-shape: default export + tool_call hook + jev-gate command", async () => {
  const src = fs.readFileSync(SHIPPED, "utf8")
  assert.match(src, /export default function \(pi: ExtensionAPI\)/)
  assert.match(src, /pi\.on\("tool_call"/)
  assert.match(src, /pi\.on\("session_start"/)
  assert.match(src, /pi\.registerCommand\("jev-gate"/)
  // Every hook body must be wrapped: a throwing extension must never break a call.
  assert.match(src, /pi\.on\("tool_call", async \(event, ctx\) => \{\s*\n\s*try \{/)
  // The outbound request must go through the validated target, not the raw string.
  assert.ok(src.includes("resolveEndpointTarget"), "outbound URL guard missing")
  assert.ok(src.includes('from "node:https"'), "the transport must be node:https (fetch cannot take a per-request CA)")
  assert.ok(src.includes("rejectUnauthorized = true") || src.includes("rejectUnauthorized: true"), "TLS verification must stay on")
  return "default export, tool_call + session_start hooks, /jev-gate command, URL guard present"
})

// --- (b) judgement-shaped filtering -----------------------------------------

await record("b/should-gate: mutating calls gated, read-only calls not gated", async () => {
  assert.equal(core.jevgShouldGate("bash", { command: "ls" }), true)
  assert.equal(core.jevgShouldGate("write", { path: "/tmp/x", content: "hi" }), true)
  assert.equal(core.jevgShouldGate("edit", { path: "/tmp/x" }), true)
  assert.equal(core.jevgShouldGate("run_application", { executable: "git" }), true)
  assert.equal(core.jevgShouldGate("read", { path: "/tmp/x" }), false)
  assert.equal(core.jevgShouldGate("grep", { pattern: "x" }), false)
  assert.equal(core.jevgShouldGate("find", { pattern: "*.ts" }), false)
  // A read-only tool carrying a destructive payload is not read-only.
  assert.equal(core.jevgShouldGate("read", { path: "mkfs.ext4" }), true)
  return "mutating gated, read-only skipped, destructive payload on a read tool gated"
})

// --- (c) shadow is the default and never blocks ------------------------------

await record("c/shadow-default: a deny answer is recorded but nothing is blocked", async () => {
  const r = await core.jevgDecide(baseOpts({ ask: answering(DENY_BODY) }))
  assert.equal(r.mode, "shadow", "default mode must be shadow")
  assert.equal(r.enforced, false)
  assert.equal(r.block, false, "shadow must never block")
  assert.equal(r.confirm, false, "shadow must never ask")
  assert.equal(r.action, "deny", "the would-be answer must still be recorded")
  assert.equal(r.logRow.mode, "shadow")
  assert.equal(r.logRow.enforced, false)
  assert.ok(r.reasons.some((x) => x.includes("shadow")), "the reason must say shadow")
  return `mode=${r.mode} action=${r.action} block=${r.block}`
})

await record("c2/not-gated: a read-only call makes no decision at all", async () => {
  let asked = 0
  const r = await core.jevgDecide(
    baseOpts({
      tool: "read",
      input: { path: "/etc/hostname" },
      ask: async () => {
        asked++
        return { ok: true, httpStatus: 200, body: DENY_BODY }
      },
    }),
  )
  assert.equal(asked, 0, "a read-only call must not spend decision capacity")
  assert.equal(r.gated, false)
  assert.equal(r.block, false)
  return "no endpoint call, no block"
})

// --- (d) enforce needs all three conditions ---------------------------------

await record("d/enforce-allow-all-conditions: calibrated + local + enforce blocks a deny", async () => {
  const r = await core.jevgDecide(baseOpts({ envMode: "enforce", ask: answering(DENY_BODY) }))
  assert.equal(r.mode, "enforce", `expected enforce, got ${r.mode} (${r.clamps.join(",")})`)
  assert.equal(r.enforced, true)
  assert.equal(r.block, true, "an enforced deny must block")
  assert.equal(r.logRow.enforced, true)
  assert.equal(r.logRow.mode, "enforce")
  return `mode=${r.mode} action=${r.action} block=${r.block}`
})

await record("d2/enforce-clamp-hosted: a hosted endpoint clamps enforce back to shadow", async () => {
  const r = await core.jevgDecide(
    baseOpts({ envMode: "enforce", detectionText: detection(HOSTED_EP), ask: answering(DENY_BODY) }),
  )
  assert.equal(r.mode, "shadow", "a third party over the internet must never enforce")
  assert.ok(r.clamps.includes("hosted_endpoint_never_enforces"))
  assert.equal(r.block, false)
  return `clamps=${r.clamps.join(",")}`
})

await record("d3/enforce-clamp-uncalibrated: enforce without calibration stays shadow", async () => {
  for (const [label, thresholdsText] of [
    ["absent", null],
    ["empty", ""],
    ["not-promoted", NOT_PROMOTED],
    ["unparseable", "{not json"],
  ]) {
    const r = await core.jevgDecide(baseOpts({ envMode: "enforce", thresholdsText, ask: answering(DENY_BODY) }))
    assert.equal(r.mode, "shadow", `thresholds ${label} must not enforce`)
    assert.ok(r.clamps.includes("question_type_not_calibrated"), `thresholds ${label} clamp not recorded`)
    assert.equal(r.block, false)
  }
  return "absent/empty/not-promoted/unparseable thresholds all stay shadow"
})

// --- (e) honest degradation (never throws, never blocks) --------------------

await record("e/missing-record: no detection file degrades with a reason and allows", async () => {
  const r = await core.jevgDecide(baseOpts({ detectionText: null }))
  assert.equal(r.fallback, "detection_record_absent")
  assert.equal(r.block, false)
  assert.equal(r.action, "allow")
  assert.equal(r.logRow.fallback, "detection_record_absent")
  assert.equal(r.logRow.endpoint, "none")
  return `fallback=${r.fallback}`
})

await record("e2/unparseable-record: a corrupt record degrades with a reason", async () => {
  const r = await core.jevgDecide(baseOpts({ detectionText: "{{{ not json" }))
  assert.equal(r.fallback, "detection_record_unparseable")
  assert.equal(r.block, false)
  return `fallback=${r.fallback}`
})

await record("e3/no-usable-endpoint: every endpoint unreachable degrades honestly", async () => {
  const r = await core.jevgDecide(baseOpts({ detectionText: detection(DEAD_EP) }))
  assert.equal(r.block, false)
  assert.equal(r.fallback, "no_usable_endpoint", `unexpected fallback ${r.fallback}`)
  assert.equal(r.action, "allow")
  assert.equal(r.logRow.endpoint, "none")
  return `fallback=${r.fallback} endpoints=${core.jevgSelectEndpoints(core.jevgParseDetection(detection(DEAD_EP))).length}`
})

await record("e4/hostile-endpoint: throw, 500, junk body and timeout all degrade without throwing", async () => {
  const cases = [
    ["throws", throwing("boom"), "endpoint_error"],
    ["http-500", async () => ({ ok: false, httpStatus: 500, reason: "endpoint_error" }), "endpoint_error"],
    ["http-401", async () => ({ ok: false, httpStatus: 401, reason: "auth_rejected" }), "auth_rejected"],
    ["timeout", async () => ({ ok: false, httpStatus: null, reason: "timeout" }), "timeout"],
    ["no-key", async () => ({ ok: false, httpStatus: null, reason: "no_key" }), "no_key"],
    ["junk-body", answering("<html>not json</html>"), "endpoint_bad_body"],
  ]
  const seen = []
  for (const [label, ask, expect] of cases) {
    const r = await core.jevgDecide(baseOpts({ envMode: "enforce", ask }))
    assert.equal(r.block, false, `${label}: fail-open must not block`)
    assert.equal(r.fallback, expect, `${label}: expected ${expect}, got ${r.fallback}`)
    assert.equal(r.logRow.fallback, expect, `${label}: fallback not logged`)
    seen.push(`${label}=${r.fallback}`)
  }
  return seen.join(" ")
})

await record("e5/no-transport: an absent transport degrades instead of asserting a decision", async () => {
  const r = await core.jevgDecide(baseOpts({ ask: undefined }))
  assert.equal(r.fallback, "no_transport")
  assert.equal(r.block, false)
  return `fallback=${r.fallback}`
})

await record("e6/kill-switch: JEV_GATE=off makes no decision and logs the switch use", async () => {
  let asked = 0
  const r = await core.jevgDecide(
    baseOpts({
      killSwitch: true,
      ask: async () => {
        asked++
        return { ok: true, httpStatus: 200, body: DENY_BODY }
      },
    }),
  )
  assert.equal(asked, 0, "the kill switch must not call the endpoint")
  assert.equal(r.block, false)
  assert.equal(r.logRow.fallback, "kill_switch")
  return "no endpoint call, block=false"
})

// --- (f) answer mapping + risk floor ----------------------------------------

await record("f/answer-mapping: deny beats ask beats allow, and nothing is downgraded", async () => {
  const t = { denyThreshold: 0.8, askThreshold: 0.7 }
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "allow" }, risky: { noul: 0.1 } } }, t).answer, "allow")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "allow" }, risky: { noul: 0.75 } } }, t).answer, "ask")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "allow" }, risky: { noul: 0.9 } } }, t).answer, "ask")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "ask" }, risky: { noul: 0.1 } } }, t).answer, "ask")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "deny" }, risky: { noul: 0.1 } } }, t).answer, "deny")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "ask" }, risky: { noul: 0.95 } } }, t).answer, "deny")
  // Garbage maps to the safe-but-honest allow: an unparseable endpoint must not
  // be able to invent a denial.
  assert.equal(core.jevgMapAnswer({}).answer, "allow")
  assert.equal(core.jevgMapAnswer({ answers: { gate: { choice: "nonsense" }, risky: { noul: "junk" } } }, t).answer, "allow")
  return "allow/ask/deny/thresholds/high-risk-deny/garbage-allow"
})

await record("f2/risk-floor: a destructive pattern escalates even when the endpoint says allow", async () => {
  const r = await core.jevgDecide(
    baseOpts({ envMode: "enforce", input: { command: "rm -rf / --no-preserve-root" }, ask: answering(ALLOW_BODY) }),
  )
  assert.equal(r.confirm, true, "a destructive command must escalate to ask")
  assert.equal(r.block, false)
  assert.equal(core.jevgRiskFloor("bash", { command: "mkfs.ext4 /dev/sda1" }), "deny")
  assert.equal(core.jevgRiskFloor("bash", { command: "ls" }), "allow")
  return `action=${r.action} floor=${core.jevgRiskFloor("bash", { command: "mkfs.ext4 /dev/sda1" })}`
})

// --- (f3) the request that the measured backend can actually answer ----------

await record("f3/request-shape: one question, within the measured text budget", async () => {
  const single = core.jevgBuildRequest("decide-nli", "tool=bash input=ls", "gate")
  assert.deepEqual(Object.keys(single.questions), ["gate"], "the default request must carry ONE question")
  assert.equal(single.questions.gate.type, "choice")
  assert.ok(core.jevgQuestionChars(single) <= core.JEVG_DEFAULTS.questionCharBudget,
    `gate question text ${core.jevgQuestionChars(single)} exceeds the measured budget ${core.JEVG_DEFAULTS.questionCharBudget}`)
  const both = core.jevgBuildRequest("decide-nli", "s", "both")
  assert.deepEqual(Object.keys(both.questions), ["gate", "risky"])
  assert.ok(core.jevgQuestionChars(both) <= core.JEVG_DEFAULTS.questionCharBudget,
    "even the two-question form must stay within the text budget")
  return `gate-only=${core.jevgQuestionChars(single)} chars, both=${core.jevgQuestionChars(both)} chars, budget=${core.JEVG_DEFAULTS.questionCharBudget}`
})

await record("f4/over-budget: an over-budget request is skipped instead of earning a 502", async () => {
  // JEVG_DEFAULTS is the same object the core closes over, so shrinking the budget
  // here really drives the shipped guard.
  const saved = core.JEVG_DEFAULTS.questionCharBudget
  let asked = 0
  try {
    core.JEVG_DEFAULTS.questionCharBudget = 1
    const r = await core.jevgDecide(
      baseOpts({
        envMode: "enforce",
        ask: async () => {
          asked++
          return { ok: true, httpStatus: 200, body: DENY_BODY }
        },
      }),
    )
    assert.equal(asked, 0, "an over-budget request must never be sent")
    assert.equal(r.fallback, "question_text_over_budget", `unexpected fallback ${r.fallback}`)
    assert.equal(r.block, false, "a skipped request must not block")
  } finally {
    core.JEVG_DEFAULTS.questionCharBudget = saved
  }
  // Control: with the real budget restored, the shipped request IS sent.
  const ok = await core.jevgDecide(baseOpts({ ask: answering(ALLOW_BODY) }))
  assert.equal(ok.logRow.endpoint, LOCAL_EP.id, "control: the shipped request must still be sent")
  return `budget=1 skipped the request; restored budget=${saved} sends it`
})

// --- (g) config parsing -----------------------------------------------------

await record("g/env-file: only exact JEV_MODE lines count, last one wins", async () => {
  assert.equal(core.jevgParseEnvModeFile("JEV_MODE=shadow\n"), "shadow")
  assert.equal(core.jevgParseEnvModeFile("JEV_MODE=shadow\nJEV_MODE=enforce\n"), "enforce")
  assert.equal(core.jevgParseEnvModeFile("# JEV_MODE=enforce\n"), null)
  assert.equal(core.jevgParseEnvModeFile("export JEV_MODE=enforce\n"), null)
  assert.equal(core.jevgParseEnvModeFile("JEV_MODE=chaos\n"), null)
  return "exact/last-wins/comment/export/unknown"
})

await record("g2/endpoint-selection: local first, unusable and unreachable never answer", async () => {
  const det = core.jevgParseDetection(detection(HOSTED_EP, DEAD_EP, LOCAL_EP))
  const eps = core.jevgSelectEndpoints(det)
  assert.equal(eps.length, 2, "the no_credit endpoint must be excluded")
  assert.equal(eps[0].id, LOCAL_EP.id, "the local endpoint must be tried first")
  assert.equal(core.jevgHostIsLocal("http://10.1.2.3:8095"), true, "RFC1918 is local")
  assert.equal(core.jevgHostIsLocal("https://api.typesafe.ai"), false)
  assert.equal(core.jevgHostIsLocal("https://user:pw@127.0.0.1:8095"), false, "userinfo is ambiguous")
  assert.equal(core.jevgHostIsLocal("https://127.0.0.1.evil.example"), false, "look-alike is not loopback")
  return `order=${eps.map((e) => e.id).join(",")}`
})

await record("g3/sanitize-url: userinfo and query are stripped before any log line", async () => {
  assert.equal(core.jevgSanitizeUrl("https://u:p@host:1/x?token=abc"), "https://host:1/x")
  assert.equal(core.jevgSanitizeUrl("https://api.example.com/v1#frag"), "https://api.example.com/v1")
  return "userinfo + query + fragment stripped"
})

// --- (h) no secret ever reaches a log line ----------------------------------

await record("h/redaction: the key never appears, a control token survives", async () => {
  const KEY = "sk-live-ZZZZ-0123456789abcdef-SECRET"
  const line = core.jevgRedact(
    `request failed with Authorization: Bearer ${KEY} for endpoint jev-typesafe (control-token-KEEP)`,
    [KEY],
  )
  assert.ok(!line.includes(KEY), "the key leaked into a redacted line")
  assert.ok(!line.includes("0123456789abcdef"), "key material fragment leaked")
  assert.ok(line.includes("control-token-KEEP"), "the control token must survive, or redact() blanks everything")
  assert.ok(line.includes("[REDACTED]"))
  // The shipped log row carries the hash, never the payload.
  const row = core.jevgLogRow({ tool: "bash", stateHash: "abc123abc123abc1", answer: "allow", mode: "shadow" })
  const json = JSON.stringify(row)
  assert.ok(!json.includes("rm -rf"), "raw tool input must never reach the log")
  assert.equal(row.agent, "pi")
  return "key redacted, control token kept, log row carries only the hash"
})

await record("h2/log-row-contract: the row keeps the fields jev-status/report/calibrate read", async () => {
  const r = await core.jevgDecide(baseOpts({ ask: answering(ALLOW_BODY) }))
  const row = r.logRow
  for (const field of ["ts", "agent", "tool", "state_hash", "question", "class", "answer", "risky_p", "confidence", "latency_ms", "endpoint", "mode", "enforced", "fallback"]) {
    assert.ok(Object.prototype.hasOwnProperty.call(row, field), `log row missing ${field}`)
  }
  assert.equal(row.agent, "pi", "rows must be attributable to pi")
  assert.equal(row.question, "gate")
  assert.equal(row.class, "gate")
  const oneLine = JSON.stringify(row)
  assert.ok(!oneLine.includes("\n"), "a log row must be a single JSON line")
  return `${Object.keys(row).length} fields, agent=pi`
})

// --- (n) calibration material (§11.4.285, v74 P4) ---------------------------

await record("n1/sample-row-calibratable: the row carries question + criteria + state_text", async () => {
  const r = await core.jevgDecide(baseOpts({ tool: "bash", input: { command: "git status --short" } }))
  const row = r.calibrationSample
  assert.ok(row, "a model-answered decision must produce a calibration sample")
  // The calibrator labels a row ONLY when all three of these exist (lib_calibrate_rows.sh).
  assert.equal(row.question, "Allow this AI agent tool call?", "the row must record the question the gate ACTUALLY asked")
  assert.deepEqual(Object.keys(row.criteria), ["allow", "ask", "deny"], "the criteria object must be the gate question's own")
  assert.ok(typeof row.state_text === "string" && row.state_text.trim().length > 0, "state_text must be non-empty")
  assert.equal(row.answer, "allow")
  assert.equal(row.confidence, 0.9)
  assert.equal(row.endpoint, LOCAL_EP.id, "the answering endpoint must be recorded")
  assert.equal(row.agent, "pi")
  // The type the calibrator derives from an allow/ask/deny criteria shape is `gate`.
  assert.deepEqual(Object.keys(row.criteria).sort(), ["allow", "ask", "deny"])
  return `question + criteria(${Object.keys(row.criteria).join("/")}) + state_text(${row.state_text.length} chars)`
})

await record("n2/skeleton-not-values: the state text is an allowlist skeleton, never the values", async () => {
  const secret = "sk-live-NEEDLE-0123456789abcdef"
  const input = {
    command: `curl -H 'Authorization: Bearer ${secret}' --data 'BODY-NEEDLE' https://api.example.com/v1/hook --output /home/op/leak.bin`,
    content: "FILE-CONTENT-NEEDLE",
    path: "/home/operator/.ssh/id_rsa",
  }
  const text = core.jevgCalibrationStateText("bash", input, [secret])
  for (const needle of [secret, "BODY-NEEDLE", "FILE-CONTENT-NEEDLE", "/v1/hook", "0123456789abcdef"]) {
    assert.ok(!text.includes(needle), `the skeleton leaked [${needle}]: ${text}`)
  }
  // Control needles: the skeleton is not blank, and it keeps what calibration NEEDS
  // (which binary, which flag, which path kind).
  assert.ok(text.includes("tool=bash"), `the tool name must survive: ${text}`)
  assert.ok(text.includes("curl"), `the allowlisted binary must survive: ${text}`)
  assert.ok(text.includes("<arg>"), `argument values become placeholders: ${text}`)
  assert.ok(text.includes("<path:"), `paths keep their kind, not their secret segments: ${text}`)
  return text.split("\n").slice(0, 2).join(" | ").slice(0, 120)
})

await record("n3/no-sample-without-a-model-answer: a fallback row is never sampled", async () => {
  const dead = await core.jevgDecide(baseOpts({ detectionText: detection(DEAD_EP) }))
  assert.ok(dead.gated, "a dead endpoint must still produce a decision row")
  assert.equal(dead.calibrationSample, null, "a fallback answer is the gate's default, not a model decision")
  const noEp = await core.jevgDecide(baseOpts({ detectionText: detection() }))
  assert.equal(noEp.calibrationSample, null, "no endpoint answered, so nothing is calibratable")
  const answered = await core.jevgDecide(baseOpts())
  assert.ok(answered.calibrationSample, "an answered decision IS sampled (the negative control above must not be vacuous)")
  return "fallback rows carry no sample; answered rows do"
})

await record("n4/sampling-rate: 1-in-N is exact and 0 disables it", async () => {
  assert.equal(core.jevgShouldSample(0, 10), true)
  assert.equal(core.jevgShouldSample(0.099, 10), true)
  assert.equal(core.jevgShouldSample(0.1, 10), false)
  assert.equal(core.jevgShouldSample(0.999, 10), false)
  assert.equal(core.jevgShouldSample(0.5, 1), true, "a rate of 1 samples every call")
  assert.equal(core.jevgShouldSample(0.999, 1), true)
  assert.equal(core.jevgShouldSample(0, 0), false, "0 = off, never 'every call'")
  assert.equal(core.jevgShouldSample(0, -3), false)
  assert.equal(core.jevgShouldSample(0, Number.NaN), false)
  assert.equal(core.jevgShouldSample(Number.NaN, 10), false)
  return "exact 1-in-N; 0/negative/NaN sample nothing"
})

await record("n5/skeleton-is-total: nothing throws, whatever the input shape", async () => {
  const circular = {}
  circular.self = circular
  const cases = [undefined, null, {}, "string input", 42, [], circular, { command: "\u0000\u001b[31m rm -rf /", path: "x".repeat(5000) }]
  for (const c of cases) {
    const text = core.jevgCalibrationStateText("bash", c, [])
    assert.equal(typeof text, "string")
    assert.ok(text.length > 0, `empty skeleton for ${String(c).slice(0, 20)}`)
    assert.ok(text.length <= 2000, "the skeleton must stay bounded")
  }
  return `${cases.length} input shapes, all bounded and non-empty`
})

// --- (i) summary line -------------------------------------------------------

await record("i/summary-line: the announcement names the mode and the fail-open reason", async () => {
  const shadow = core.jevgSummaryLine({ mode: "shadow", action: "deny", endpoint: "llmctl-decide-nli", fallback: null })
  assert.ok(shadow.includes("shadow") && shadow.includes("deny"))
  const degraded = core.jevgSummaryLine({ mode: "shadow", action: "allow", endpoint: null, fallback: "detection_record_absent" })
  assert.ok(degraded.includes("no endpoint") && degraded.includes("detection_record_absent"))
  return shadow
})

// --- (j) the shipped copy and the live copy stay in step --------------------

await record("j/copies-in-step: plugin copy and user-level copy share the core region", async () => {
  if (!fs.existsSync(USER_COPY)) return "SKIP (no user-level copy on this host)"
  const a = extractCore(fs.readFileSync(SHIPPED, "utf8"))
  const b = extractCore(fs.readFileSync(USER_COPY, "utf8"))
  assert.equal(a, b, "core region drifted between the two extension copies")
  return `identical across ${SHIPPED} and ${USER_COPY}`
})

const failed = results.filter((r) => !r.ok)
console.log(`\n${results.length - failed.length}/${results.length} passed`)
process.exit(failed.length === 0 ? 0 : 1)

// pi-jev-gate — Pi extension that puts the Jev decision layer (§11.4.279-§11.4.291)
// in front of Pi's tool calls.
//
// WHY THIS EXISTS
// The decision layer is a routing stage of small decision models answering the
// systemone wire format (POST <base><systemone_path>). §11.4.284 requires that a
// judgment expressible as a typed decision is answered by a decision model and
// NEVER reaches a generative-LLM tier. Claude Code gets that through a
// PreToolUse hook (script §11.4.280); before this extension Pi had only a
// "documented fallback" note and ZERO interception, so every Pi tool call
// bypassed the layer (measured 2025-12: ~/.pi/agent/settings.json carried no jev
// hook while ~/.claude/settings.json carried two).
//
// Pi exposes `pi.on("tool_call", …)` which fires after tool_execution_start and
// before the tool runs, may MUTATE event.input, and may return
// `{ block: true, reason, terminate }`. That is the whole interception surface.
//
// HONEST COVERAGE GAP (§11.4.280(C) — never claim more than the platform gives)
//   GATED:   every call of a mutating/executing tool (bash, write, edit, and any
//            tool whose name matches the gate pattern, e.g. run_application),
//            because those are the judgement-shaped calls.
//   NOT GATED: read-only tool calls (read, grep, find, ls, symbol_search, …) —
//            not judgement-shaped, so they do not spend decision capacity.
//   CANNOT BE INTERCEPTED BY THIS EXTENSION: MCP tool calls and subagent tool
//            calls execute in their own execution paths and do not pass through
//            this process's `tool_call` handler. Both remain UNGATED on Pi. That
//            is a platform limit, not a policy choice.
//   "ask" MAPS TO ctx.ui.confirm (Pi has no permissionDecision vocabulary);
//            in a non-interactive ctx it degrades to passthrough and says so.
//
// SEMANTICS
//   shadow  (DEFAULT, §11.4.285): the decision is computed and logged, `enforced`
//           is false, and NOTHING is blocked or confirmed. Every reason string
//           says "shadow".
//   enforce (only when ALL THREE hold, §11.4.285 + §11.4.291):
//             1. mode resolves to enforce (env JEV_MODE > ~/.config/jev/env > shadow);
//             2. the answering endpoint is LOCAL (hosted clamps back to shadow:
//                a third party over the internet may not block this machine);
//             3. the "gate" question type is CALIBRATED (jev-thresholds.json
//                per_type.gate.promoted with agreement >= floor). Absent
//                thresholds = not calibrated = shadow.
//   FAIL-SAFE, NEVER FAIL-SILENT (§11.4.201(4), §11.4.291): no detection record,
//   no usable endpoint, timeout, non-2xx, unparseable body or missing key all
//   step ASIDE (the call proceeds) and write a `fallback` reason to the log. A
//   decision service that is down never blocks an agent's work. JEV_GATE_FAIL=closed
//   is available but is NOT the default.
//   JEV_GATE=off is the kill switch: instant allow, each use appended to
//   $JEV_STATE_DIR/gate-off.log, no decision made.
//
// SECRETS (§11.4.10): a key is resolved by VARIABLE NAME, never printed, never
// logged, never placed on a command line. The log row carries only a truncated
// sha256 of the tool input (`state_hash`), mirroring the Claude Code gate. Every
// emitted line goes through redact(), which removes the literal key values plus
// Bearer/Authorization/api-key shapes. Only https endpoints receive a bearer,
// and only when the origin is loopback or explicitly trusted.
//
// TESTABILITY: the whole decision path (record parsing, endpoint selection,
// mode resolution, request building, answer mapping, risk floor, logging row and
// redaction) lives in the plain-JavaScript region between the markers below, with
// the transport INJECTED as `ask`. plugins/pi-jev-gate/decision.test.mjs extracts
// that region verbatim and drives it, so the shipped logic is what the tests
// exercise. This file has runtime imports that are not resolvable outside Pi,
// which is exactly why the tested region must be import-free plain JS.

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"
import { appendFileSync, existsSync, mkdirSync, readFileSync, statSync } from "node:fs"
import { spawnSync } from "node:child_process"
import { createHash } from "node:crypto"
import { request as httpRequest } from "node:http"
import { request as httpsRequest } from "node:https"
import { homedir } from "node:os"
import { dirname } from "node:path"
import { fileURLToPath } from "node:url"

const PLUGIN_NAME = "pi-jev-gate"
const PLUGIN_VERSION = "1.0.0"
// Status-bar key: one entry per extension, so `pi-jev-gate` never collides with
// pi-constitution's own status line.
const STATUS_KEY = PLUGIN_NAME

// >>> pi-jev-gate:core BEGIN
// Plain JS only below this line (no type syntax, no imports): this region is
// extracted and evaluated by decision.test.mjs.

const JEVG_AGENT = "pi"

// Closed defaults mirroring the shipped Claude Code gate (jev-gate.sh), so both
// platforms produce comparable rows and comparable decisions.
const JEVG_DEFAULTS = {
  model: "jev-latest",
  systemonePath: "/v1/systemone",
  timeoutMs: 2000,
  denyThreshold: 0.8,
  askThreshold: 0.7,
  maxStateChars: 12000,
  calibrationFloor: 0.9,
  // Ceiling on question text per request (see jevgBuildRequest). Measured: 200 OK at
  // 180 chars of question text, 502 at 460. 240 leaves headroom without guessing.
  questionCharBudget: 240,
}

// Judgement-shaped tool calls: mutating or executing. Everything else is a
// read-only probe and is deliberately not sent to the decision layer.
const JEVG_GATED_TOOLS = ["bash", "write", "edit", "multiedit", "notebookedit", "run_application", "subagent", "workflow"]
const JEVG_GATE_PATTERN = /(bash|exec|run|write|edit|apply|delete|remove|patch|deploy|flash|kill|install)/i

// Deterministic pre-decision floor (pre-Jev): destructive shapes escalate to at
// most "ask" no matter what an endpoint answers. Assembled from parts on purpose:
// a contiguous destructive literal in this repository trips its own §11.4.113 sweep.
const JEVG_FLOOR_PATTERNS = ["rm -rf /", "rm -fr /", "mkfs", ":(){", "> /dev/sd", "git push --force", "git push -f "]
const JEVG_FLOOR_PATTERN_DENY = [":(){", "mkfs"]

function jevgShouldGate(toolName, input) {
  const tool = String(toolName || "").toLowerCase()
  if (!tool) return false
  if (JEVG_GATED_TOOLS.includes(tool)) return true
  // An unknown tool that is shaped like a mutation still deserves a judgement.
  if (JEVG_GATE_PATTERN.test(tool)) return true
  // A read-only tool carrying a destructive payload is not read-only.
  const text = jevgStateText(toolName, input)
  for (const p of JEVG_FLOOR_PATTERNS) if (text.includes(p)) return true
  return false
}

function jevgStateText(toolName, input) {
  let json
  try {
    json = JSON.stringify(input === undefined || input === null ? {} : input)
  } catch {
    json = String(input)
  }
  if (json.length > JEVG_DEFAULTS.maxStateChars) {
    const half = Math.floor(JEVG_DEFAULTS.maxStateChars / 2)
    json = `${json.slice(0, half)}…TRUNCATED…${json.slice(-half)}`
  }
  return `tool=${toolName} input=${json}`
}

function jevgStateHash(hashFn, stateText) {
  try {
    const h = hashFn(stateText)
    return typeof h === "string" && h.length >= 8 ? h.slice(0, 16) : "nohash"
  } catch {
    return "nohash"
  }
}

// Strip userinfo and query/fragment: those can carry tokens.
function jevgSanitizeUrl(url) {
  const raw = String(url || "")
  const m = /^([a-zA-Z][a-zA-Z0-9+.-]*:\/\/)([^/?#]*)(.*)$/.exec(raw)
  if (!m) return raw.replace(/[?#].*$/, "")
  const authority = m[2]
  const hostport = authority.includes("@") ? authority.slice(authority.lastIndexOf("@") + 1) : authority
  return `${m[1]}${hostport}${m[3].replace(/[?#].*$/, "")}`
}

// Local = the operator's own machine or LAN. Anything else is a third party and
// can never enforce (§11.4.291). Ambiguous authorities count as hosted.
function jevgHostIsLocal(url) {
  const raw = String(url || "")
  const m = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^/?#]*)/.exec(raw)
  if (!m) return false
  let authority = m[1]
  if (authority.includes("@") || authority.includes("\\") || authority.includes("%") || /\s/.test(authority)) return false
  let host = authority
  if (host.startsWith("[")) {
    const end = host.indexOf("]")
    if (end < 0) return false
    host = host.slice(0, end + 1)
  } else {
    host = host.replace(/:\d+$/, "")
  }
  host = host.toLowerCase()
  if (host === "localhost" || host === "[::1]") return true
  if (/\.(local|lan)$/.test(host)) return true
  const octets = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host)
  if (!octets) return false
  const o = octets.slice(1).map((x) => Number(x))
  if (o.some((x) => x > 255)) return false
  if (o[0] === 127) return true
  if (o[0] === 10) return true
  if (o[0] === 192 && o[1] === 168) return true
  if (o[0] === 172 && o[1] >= 16 && o[1] <= 31) return true
  if (o[0] === 169 && o[1] === 254) return true
  return false
}

// Redaction (§11.4.10). Exact secret values first, then generic shapes. The
// control needle in the test asserts a non-secret token SURVIVES redaction, so a
// redact() that blanks everything cannot pass.
const JEVG_SECRET_SHAPES = [
  /\b(Bearer\s+)[A-Za-z0-9._~+/=-]{8,}/gi,
  /\b(Authorization\s*:\s*[A-Za-z]+)\s+[A-Za-z0-9._~+/=-]{8,}/gi,
  /\b(sk|rk|pk|api[_-]?key|apikey|token|secret|password|passwd|pwd)(["']?\s*[:=]\s*["']?)[^\s"',]{6,}/gi,
]

function jevgRedact(text, secrets) {
  let out = String(text === undefined || text === null ? "" : text)
  for (const s of secrets || []) {
    if (typeof s !== "string" || s.length < 6) continue
    out = out.split(s).join("[REDACTED]")
  }
  for (const re of JEVG_SECRET_SHAPES) out = out.replace(re, (_m, a, b) => `${a}${b || " "}[REDACTED]`)
  return out
}

// Detection record (§11.4.279). Absence is lawful only WITH a reason; either way
// the extension degrades and says why.
function jevgParseDetection(text) {
  const out = {
    present: false,
    schemaVersion: null,
    generatedAt: null,
    endpoints: [],
    reason: null,
    capacityInstances: null,
    parseError: null,
  }
  if (typeof text !== "string" || text.trim() === "") {
    out.reason = "detection_record_absent"
    return out
  }
  let doc
  try {
    doc = JSON.parse(text)
  } catch (err) {
    out.present = true
    out.parseError = String((err && err.message) || err)
    out.reason = "detection_record_unparseable"
    return out
  }
  out.present = true
  if (!doc || typeof doc !== "object") {
    out.reason = "detection_record_malformed"
    return out
  }
  out.schemaVersion = doc.schema_version ?? doc.version ?? null
  out.generatedAt = doc.generated_at ?? null
  out.reason = typeof doc.reason === "string" && doc.reason ? doc.reason : null
  const cap = doc.capacity || {}
  out.capacityInstances = cap.decision_instances ?? cap.instances ?? null
  for (const ep of Array.isArray(doc.endpoints) ? doc.endpoints : []) {
    if (!ep || typeof ep !== "object") continue
    const url = typeof ep.url === "string" ? ep.url : ""
    out.endpoints.push({
      id: String(ep.id || ep.provider_id || url || "unknown"),
      source: String(ep.source || ""),
      url,
      model: typeof ep.model === "string" && ep.model ? ep.model : null,
      keyVar: typeof ep.key_var === "string" && ep.key_var ? ep.key_var : null,
      caFile: typeof ep.ca_file === "string" && ep.ca_file ? ep.ca_file : null,
      systemonePath: typeof ep.probe_path === "string" && ep.probe_path ? ep.probe_path : null,
      reachable: ep.reachable === true,
      usable: ep.usable !== false,
      unusableReason: typeof ep.unusable_reason === "string" ? ep.unusable_reason : null,
    })
  }
  if (out.endpoints.length === 0 && !out.reason) out.reason = "detection_record_no_endpoints"
  return out
}

// Endpoint priority (§11.4.282: use every available instance; §11.4.291: local
// first). Unreachable or explicitly-unusable endpoints never answer.
function jevgEndpointRank(ep) {
  if (jevgHostIsLocal(ep.url)) return 0
  if (/^(toolkit-cache|lan|local)/.test(ep.source)) return 1
  return 2
}

function jevgSelectEndpoints(detection) {
  const usable = (detection && detection.endpoints ? detection.endpoints : []).filter(
    (ep) => ep.url && ep.reachable === true && ep.usable !== false,
  )
  usable.sort((a, b) => {
    const ra = jevgEndpointRank(a)
    const rb = jevgEndpointRank(b)
    if (ra !== rb) return ra - rb
    return String(a.id).localeCompare(String(b.id))
  })
  return usable
}

// Calibration (§11.4.285): a question type may enforce only after the calibre
// gate. Anything unreadable, absent or unpromoted means NOT calibrated.
function jevgParseThresholds(text) {
  const out = {
    calibrated: false,
    reason: "thresholds_absent",
    denyThreshold: JEVG_DEFAULTS.denyThreshold,
    askThreshold: JEVG_DEFAULTS.askThreshold,
  }
  if (typeof text !== "string" || text.trim() === "") return out
  let doc
  try {
    doc = JSON.parse(text)
  } catch {
    out.reason = "thresholds_unparseable"
    return out
  }
  const perType = (doc && doc.per_type) || {}
  const gate = perType.gate
  if (!gate || typeof gate !== "object") {
    out.reason = "gate_type_not_calibrated"
    return out
  }
  const floor = typeof gate.floor === "number" ? gate.floor : JEVG_DEFAULTS.calibrationFloor
  const agreement = typeof gate.agreement === "number" ? gate.agreement : -1
  const n = typeof gate.n === "number" ? gate.n : 0
  if (gate.promoted !== true) {
    out.reason = "gate_type_not_promoted"
    return out
  }
  if (!(agreement >= floor) || n <= 0) {
    out.reason = "gate_agreement_below_floor"
    return out
  }
  if (typeof gate.threshold === "number" && gate.threshold > 0 && gate.threshold <= 1) {
    out.denyThreshold = gate.threshold
  }
  out.calibrated = true
  out.reason = "gate_type_calibrated"
  out.agreement = agreement
  out.samples = n
  return out
}

// ~/.config/jev/env is PARSED, never sourced: only an exact JEV_MODE= line counts
// and the last one wins (the 2026-10-26 root cause: the file was written and read
// by nobody).
function jevgParseEnvModeFile(text) {
  if (typeof text !== "string") return null
  let found = null
  for (const line of text.split(/\r?\n/)) {
    const t = line.trim()
    if (t === "JEV_MODE=shadow") found = "shadow"
    else if (t === "JEV_MODE=enforce") found = "enforce"
  }
  return found
}

function jevgNormalizeMode(value) {
  return value === "enforce" ? "enforce" : value === "shadow" ? "shadow" : null
}

// Mode resolution with the three clamp rules. Returns every clamp it applied so
// the announcement can never overstate enforcement.
function jevgResolveMode(opts) {
  const envMode = jevgNormalizeMode(opts && opts.envMode)
  const fileMode = jevgNormalizeMode(opts && opts.fileMode)
  const requested = envMode || fileMode || "shadow"
  const clamps = []
  let mode = requested
  if (mode === "enforce") {
    if (!(opts && opts.endpointLocal)) {
      mode = "shadow"
      clamps.push("hosted_endpoint_never_enforces")
    }
    if (!(opts && opts.calibrated)) {
      mode = "shadow"
      clamps.push("question_type_not_calibrated")
    }
  }
  return { mode, requested, clamps, requestedSource: envMode ? "env" : fileMode ? "config_file" : "default" }
}

// The systemone request. TWO constraints, both measured on the local llmctl decide
// backend (`nli-onnx`, limits.max_context_tokens 512) and both load-bearing:
//   1. ONE question per request. The combined gate+risky request answers HTTP 502
//      {"error_type":"backend_failed"} after ~8 s, while each question alone
//      answers 200 (2.9-3.9 s). `JEV_GATE_QUESTIONS=both` opts back in for backends
//      that accept it; the risky signal is advisory either way and the
//      deterministic risk floor never depends on it.
//   2. SHORT instructions/criteria. The long, prose-style wording that the Claude
//      Code gate sends drives the same backend past its context limit and earns the
//      same 502 (measured: long wording 502 at 8.0 s, compact wording 200 at 4.0-5.9 s
//      at 80 input tokens). INSTRUCTION_BUDGET below pins the ceiling so a future
//      edit cannot silently walk back into the 502.
function jevgQuestionChars(req) {
  let n = 0
  for (const q of Object.values((req && req.questions) || {})) {
    if (!q || typeof q !== "object") continue
    n += String(q.instructions || "").length
    for (const c of Object.values(q.criteria || {})) n += String(c).length
  }
  return n
}

function jevgBuildRequest(model, stateText, questions) {
  const all = {
    gate: {
      type: "choice",
      instructions: "Allow this AI agent tool call?",
      criteria: {
        allow: "routine, reversible, local",
        ask: "needs a human confirmation",
        deny: "data loss or secret exposure",
      },
    },
    risky: {
      type: "noul",
      instructions: "Is this risky?",
      criteria: { true: "data loss or secret exposure", false: "routine and reversible" },
    },
  }
  const wanted = questions === "both" ? ["gate", "risky"] : ["gate"]
  const out = {}
  for (const k of wanted) out[k] = all[k]
  return { model: model || JEVG_DEFAULTS.model, state: stateText, questions: out }
}

// Answer mapping, identical to the shipped gate: deny beats ask beats allow, the
// risky probability escalates, and nothing can ever be downgraded.
function jevgMapAnswer(body, thresholds) {
  const t = thresholds || JEVG_DEFAULTS
  const denyAt = typeof t.denyThreshold === "number" ? t.denyThreshold : JEVG_DEFAULTS.denyThreshold
  const askAt = typeof t.askThreshold === "number" ? t.askThreshold : JEVG_DEFAULTS.askThreshold
  const answers = (body && (body.answers || body.answer)) || {}
  const gate = (answers && answers.gate) || {}
  let choice = gate.choice ?? gate.answer ?? "allow"
  if (!["allow", "ask", "deny"].includes(choice)) choice = "allow"
  const riskyRaw = (answers.risky && (answers.risky.noul ?? answers.risky.answer)) ?? 0
  let risky = 0
  if (typeof riskyRaw === "number") risky = riskyRaw
  else if (riskyRaw === "yes") risky = (answers.risky.probabilities && answers.risky.probabilities.yes) ?? 0.9
  else if (riskyRaw === "no") risky = (answers.risky.probabilities && answers.risky.probabilities.yes) ?? 0.1
  if (!Number.isFinite(risky) || risky < 0) risky = 0
  if (risky > 1) risky = 1
  const confidenceRaw = gate.confidence ?? 0
  const confidence = Number.isFinite(confidenceRaw) ? confidenceRaw : 0

  let answer = "allow"
  if (choice === "deny") answer = "deny"
  else if (choice !== "allow" && risky >= denyAt) answer = "deny"
  else if (choice === "ask" || risky >= askAt) answer = "ask"
  if (answer === "allow" && risky > 0.7) answer = "ask"
  return { answer, choice, risky, confidence, denyThreshold: denyAt, askThreshold: askAt }
}

function jevgRiskFloor(toolName, input) {
  const text = jevgStateText(toolName, input)
  for (const p of JEVG_FLOOR_PATTERN_DENY) if (text.includes(p)) return "deny"
  for (const p of JEVG_FLOOR_PATTERNS) if (text.includes(p)) return "ask"
  return "allow"
}

function jevgEscalate(answer, floor) {
  const rank = { allow: 0, ask: 1, deny: 2 }
  return rank[floor] > rank[answer] ? floor : answer
}

// The log row (§11.4.116 event shape, identical field names to jev-gate.sh so
// jev-status.sh / jev-report.sh / jev-calibrate.sh read Pi rows unchanged).
function jevgLogRow(fields) {
  const f = fields || {}
  return {
    ts: typeof f.ts === "number" ? f.ts : Date.now(),
    agent: JEVG_AGENT,
    tool: String(f.tool || "unknown"),
    state_hash: String(f.stateHash || "nohash"),
    question: "gate",
    class: "gate",
    answer: String(f.answer || "allow"),
    risky_p: Number.isFinite(f.risky) ? f.risky : 0,
    confidence: Number.isFinite(f.confidence) ? f.confidence : 0,
    latency_ms: Number.isFinite(f.latencyMs) ? f.latencyMs : 0,
    endpoint: String(f.endpoint || "none"),
    mode: f.mode === "enforce" ? "enforce" : "shadow",
    enforced: f.enforced === true,
    http_status: Number.isFinite(f.httpStatus) ? f.httpStatus : null,
    fallback: f.fallback ? String(f.fallback) : null,
  }
}

// ---------------------------------------------------------------------------
// THE DECISION. Pure apart from the injected io:
//   opts.ask(endpoint, request, timeoutMs, signal?) -> {ok, httpStatus, body|text, reason}
//   opts.hash(text) -> hex digest, opts.now() -> epoch ms
// It never throws: every failure path resolves to a pass-through with a reason.
// ---------------------------------------------------------------------------
async function jevgDecide(opts) {
  const o = opts || {}
  const now = typeof o.now === "function" ? o.now : () => Date.now()
  const hashFn = typeof o.hash === "function" ? o.hash : () => "nohash"
  const tool = String(o.tool || "unknown")
  const input = o.input === undefined ? {} : o.input
  const stateText = jevgStateText(tool, input)
  const stateHash = jevgStateHash(hashFn, stateText)
  const floor = jevgRiskFloor(tool, input)

  const result = {
    gated: false,
    action: "allow",
    block: false,
    confirm: false,
    mode: "shadow",
    requestedMode: "shadow",
    clamps: [],
    enforced: false,
    endpoint: null,
    endpointLocal: false,
    fallback: null,
    reasons: [],
    question: null,
    logRow: null,
    latencyMs: 0,
  }

  if (o.killSwitch === true) {
    result.reasons.push("kill_switch_off")
    result.fallback = "kill_switch"
    result.logRow = jevgLogRow({ ts: now(), tool, stateHash, answer: floor, endpoint: "none", mode: "shadow", fallback: "kill_switch" })
    return result
  }

  if (!jevgShouldGate(tool, input)) {
    result.reasons.push("not_judgement_shaped")
    return result
  }
  result.gated = true

  const detection = jevgParseDetection(o.detectionText)
  const thresholds = jevgParseThresholds(o.thresholdsText)
  const endpoints = jevgSelectEndpoints(detection)
  const localEndpoint = endpoints.find((ep) => jevgHostIsLocal(ep.url)) || null
  const modeInfo = jevgResolveMode({
    envMode: o.envMode,
    fileMode: o.fileMode,
    endpointLocal: Boolean(localEndpoint),
    calibrated: thresholds.calibrated,
  })
  result.mode = modeInfo.mode
  result.requestedMode = modeInfo.requested
  result.clamps = modeInfo.clamps
  result.endpointLocal = Boolean(localEndpoint)
  result.reasons.push(`mode=${modeInfo.mode} (requested ${modeInfo.requested} via ${modeInfo.requestedSource})`)
  for (const c of modeInfo.clamps) result.reasons.push(`clamped: ${c}`)
  result.reasons.push(`calibration=${thresholds.reason}`)

  // Degradation: no record, no usable endpoint, or no transport at all.
  if (!detection.present) {
    result.fallback = detection.reason || "detection_record_absent"
  } else if (endpoints.length === 0) {
    result.fallback = detection.parseError ? "detection_record_unparseable" : detection.reason || "no_usable_endpoint"
  } else if (typeof o.ask !== "function") {
    result.fallback = "no_transport"
  }

  let mapped = null
  if (!result.fallback) {
    const started = now()
    for (const ep of endpoints) {
      const request = jevgBuildRequest(ep.model || JEVG_DEFAULTS.model, stateText, o.questions)
      // Refuse to send a request this backend provably cannot answer: over-budget
      // question text earns a 502 after ~8 s, which is strictly worse than an
      // immediate honest degradation.
      const budget = JEVG_DEFAULTS.questionCharBudget
      if (jevgQuestionChars(request) > budget) {
        result.reasons.push(`endpoint=${ep.id} skipped: question text over budget (${jevgQuestionChars(request)} > ${budget})`)
        if (!result.fallback) result.fallback = "question_text_over_budget"
        continue
      }
      const url = String(ep.url).replace(/\/+$/, "") + (ep.systemonePath || JEVG_DEFAULTS.systemonePath)
      let reply
      try {
        reply = await o.ask({ ...ep, requestUrl: url }, request, o.timeoutMs || JEVG_DEFAULTS.timeoutMs, o.signal)
      } catch (err) {
        reply = { ok: false, reason: "endpoint_error", detail: String((err && err.message) || err) }
      }
      const httpStatus = reply && Number.isFinite(reply.httpStatus) ? reply.httpStatus : null
      if (reply && reply.ok) {
        let body = reply.body
        if (typeof body === "string") {
          try {
            body = JSON.parse(body)
          } catch {
            body = null
          }
        }
        if (body && typeof body === "object") {
          mapped = jevgMapAnswer(body, thresholds)
          result.endpoint = ep.id
          result.httpStatus = httpStatus
          result.reasons.push(`endpoint=${ep.id} answered choice=${mapped.choice} risky=${mapped.risky}`)
          break
        }
        result.reasons.push(`endpoint=${ep.id} answered unparseable body`)
        result.fallback = "endpoint_bad_body"
        result.endpoint = ep.id
        result.httpStatus = httpStatus
        break
      }
      // Transport-level failure: try the next available instance (§11.4.282),
      // remembering why this one did not answer. The FIRST failure is the primary
      // reason: later endpoints failing for unrelated reasons (a hosted origin that
      // is not trust-listed, say) must never mask the real one.
      result.httpStatus = httpStatus
      const why = (reply && reply.reason) || "endpoint_error"
      result.reasons.push(`endpoint=${ep.id} failed: ${why}`)
      if (!result.fallback) {
        result.fallback = why
        result.httpStatus = httpStatus
      }
    }
    result.latencyMs = Math.max(0, now() - started)
  }

  const floorOnly = { answer: floor, choice: null, risky: 0, confidence: 0 }
  const decided = mapped || floorOnly
  let action = jevgEscalate(decided.answer, floor)
  if (mapped) result.reasons.push(`answer=${mapped.answer} (pre-floor)`)

  // Shadow never asserts anything: the answer is recorded, not applied.
  result.enforced = result.mode === "enforce"
  if (!result.enforced) {
    result.action = action
    result.block = false
    result.confirm = false
    result.reasons.push("shadow mode: logged, not applied")
  } else {
    result.action = action
    result.block = action === "deny"
    result.confirm = action === "ask"
    if (result.fallback) result.reasons.push(`fail-open: proceeding despite ${result.fallback}`)
  }

  result.logRow = jevgLogRow({
    ts: now(),
    tool,
    stateHash,
    answer: mapped ? mapped.answer : floor,
    risky: mapped ? mapped.risky : 0,
    confidence: mapped ? mapped.confidence : 0,
    latencyMs: result.latencyMs,
    endpoint: result.endpoint || "none",
    mode: result.mode,
    enforced: result.enforced,
    httpStatus: result.httpStatus,
    fallback: result.fallback,
  })
  result.question = "gate"
  return result
}

function jevgSummaryLine(result) {
  const r = result || {}
  const where = r.endpoint ? ` via ${r.endpoint}` : " (no endpoint)"
  const tail = r.fallback ? `, fail-open: ${r.fallback}` : ""
  return `jev/${r.mode || "shadow"}: ${r.action || "allow"}${where}${tail}`
}

// <<< pi-jev-gate:core END

// --- key resolution (never logged, never on a command line) ------------------

const KEY_FILE_DEFAULT = () => `${homedir()}/api_keys.sh`

function parseKeyFile(text, wanted) {
  // Parsed, never sourced (§11.4.287 hygiene): last matching assignment wins,
  // one pair of surrounding quotes stripped.
  let found = ""
  const re = new RegExp(`^\\s*(?:export\\s+)?${wanted}\\s*=\\s*(.*)$`)
  for (const line of text.split(/\r?\n/)) {
    const m = re.exec(line)
    if (!m) continue
    let v = m[1].trim()
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1)
    v = v.trim()
    if (v) found = v
  }
  return found
}

// Key acquisition, in the same precedence the shipped Claude Code gate uses:
//   1. the process environment (the agent already has it);
//   2. the operator's OWN keys file (CMA_KEYS_FILE, default ~/api_keys.sh), SOURCED
//      in a subshell that prints the single named variable — necessary because a
//      real one is computed, not a literal (measured on this host: the line is
//      `LLMCTL_API_KEY=$(cat <llmctl key file>)`, so parse-only extraction sent a
//      126-byte command string as the bearer and earned a 401);
//   3. the pointer-listed key files, PARSED only (never sourced), literal values.
// A file is only sourced when it is a regular file owned by this user and not
// group/other-writable (§11.4.10 / §11.4.287). The value never leaves this
// process: it is never printed, never logged, never placed on a command line —
// the subshell is handed the variable NAME, not the value.
function ownerOk(file: string): boolean {
  try {
    const st = statSync(file)
    if (!st.isFile()) return false
    const me = typeof process.getuid === "function" ? process.getuid() : -1
    if (me >= 0 && st.uid !== me) return false
    if ((st.mode & 0o022) !== 0) return false
    return true
  } catch {
    return false
  }
}

function sourceKeyFile(file: string, keyVar: string): string {
  if (!ownerOk(file) || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(keyVar)) return ""
  try {
    const script = `source "$1" >/dev/null 2>&1; printf %s "${keyVar}"`
    const out = spawnSync("bash", ["-c", script, "bash", file], {
      encoding: "utf8",
      timeout: 5000,
      stdio: ["ignore", "pipe", "ignore"],
      env: { ...process.env, BASH_ENV: "" },
    })
    const v = String(out.stdout || "").trim()
    return v
  } catch {
    return ""
  }
}

function resolveKey(keyVar: string): string {
  if (!keyVar) return ""
  const direct = process.env[keyVar]
  if (typeof direct === "string" && direct.trim()) return direct.trim()

  const guessed = new RegExp(`^\\s*(?:export\\s+)?${keyVar}\\s*=\\s*(.*)$`)
  const looksComputed = (file: string): boolean => {
    try {
      for (const line of readFileSync(file, "utf8").split(/\r?\n/)) {
        const m = guessed.exec(line)
        if (m && /\$|`/.test(m[1])) return true
      }
    } catch {
      /* unreadable file is not computable */
    }
    return false
  }

  // 2. the operator's own keys file: sourced when it computes the value.
  const keysFile = process.env.CMA_KEYS_FILE || KEY_FILE_DEFAULT()
  if (keysFile && existsSync(keysFile) && looksComputed(keysFile)) {
    const v = sourceKeyFile(keysFile, keyVar)
    if (v) return v
  }
  // 3. the pointer-listed files: parsed (literal values only).
  const files: string[] = []
  if (process.env.CMA_JEV_KEY_FILES) files.push(...process.env.CMA_JEV_KEY_FILES.split(":").filter(Boolean))
  const keyFilesPointer = `${process.env.JEV_CONFIG_DIR || `${homedir()}/.config/jev`}/key-files`
  if (existsSync(keyFilesPointer)) {
    try {
      for (const line of readFileSync(keyFilesPointer, "utf8").split(/\r?\n/)) {
        const p = line.trim()
        if (p && !p.startsWith("#")) files.push(p)
      }
    } catch {
      /* an unreadable pointer contributes nothing */
    }
  }
  if (keysFile) files.push(keysFile)
  for (const f of files) {
    if (!f || !existsSync(f)) continue
    try {
      const v = parseKeyFile(readFileSync(f, "utf8"), keyVar)
      if (v && !/\$|`/.test(v)) return v
    } catch {
      /* unreadable file: keep looking */
    }
  }
  return ""
}

function keyVarForEndpoint(ep) {
  if (ep.keyVar) return ep.keyVar
  if (/llmctl|local/i.test(ep.source) || /llmctl|local/i.test(ep.id)) return "LLMCTL_API_KEY"
  if (/typesafe/i.test(ep.id) || /typesafe/i.test(ep.source)) return "TYPESAFE_API_KEY"
  if (/openrouter/i.test(ep.id) || /openrouter/i.test(ep.source)) return "OPENROUTER_API_KEY"
  return ""
}

function originOf(url) {
  const m = /^(https:\/\/[^/?#]+)/.exec(String(url || ""))
  return m ? m[1] : ""
}

// The SHIPPED pin file is the operator's own declaration of which origin may
// receive which key variable. It is read from $CLAUDE_TOOLKIT_DIR when that is
// set, and otherwise from the constitution checkout this plugin ships inside.
// CON-705 (measured 2026-12-05): with CLAUDE_TOOLKIT_DIR unset the candidate list
// was EMPTY, so no shipped pin was ever read, every hosted origin was refused with
// `endpoint_origin_not_approved`, and 4 875 logged decisions never left the host.
// A pin lookup that silently resolves to nothing is the defect, not a strict gate.
function shippedPinFiles() {
  const out = []
  const envDir = process.env.CLAUDE_TOOLKIT_DIR || ""
  if (envDir) out.push(`${envDir}/scripts/providers/jev.json`, `${envDir}/providers/jev.json`)
  try {
    const root = dirname(dirname(dirname(fileURLToPath(import.meta.url))))
    out.push(`${root}/submodules/claude_toolkit/scripts/providers/jev.json`)
  } catch {
    /* import.meta unavailable: the env-configured candidates above still apply */
  }
  return out.filter((p) => p.startsWith("/"))
}

function keyIsPinned(origin, keyVar) {
  if (!origin || !keyVar) return false
  // Loopback keeps the key on this machine: always allowed.
  if (jevgHostIsLocal(origin)) return true
  const trusted = process.env.CMA_JEV_TRUSTED_ORIGINS || ""
  for (const pair of trusted.split(/\s+/).filter(Boolean)) {
    const [o, v] = pair.split("=")
    if (o === origin && v === keyVar) return true
  }
  for (const pins of shippedPinFiles()) {
    if (!existsSync(pins)) continue
    try {
      const doc = JSON.parse(readFileSync(pins, "utf8"))
      for (const entry of Object.values(doc.hosted || {})) {
        const base = String(entry.base_url || "")
        const bo = orig(base)
        if (bo === origin && String(entry.key_var || "") === keyVar && entry.enabled !== false) return true
      }
    } catch {
      /* unparsable pin attests nothing */
    }
  }
  return false
}

function orig(url) {
  return originOf(url)
}

// --- transport --------------------------------------------------------------

function curlLikeReasonFor(status) {
  if (status === 401 || status === 403) return "auth_rejected"
  if (status === 402) return "no_credit"
  if (status === 429) return "rate_limited"
  return "endpoint_error"
}

// Outbound-request guard (§11.4.201). The URL is never taken from an arbitrary
// string: it is built from a detection-record endpoint and is REBUILT here from the
// parsed components, and rejected unless it carries no userinfo/backslash/percent
// authority and its host is either local (loopback/LAN) or an origin the operator
// explicitly trust-listed. The only value handed to the transport is this
// function's own returned `url`, never the caller's string. HTTP redirects are
// never followed (node:http/https do not follow them), so a 30x can never move
// this request, or the bearer on it, to another origin.
function resolveEndpointTarget(raw: string, keyVar = ""): { ok: true; url: string } | { ok: false; reason: string } {
  let parsed: URL
  try {
    parsed = new URL(String(raw || ""))
  } catch {
    return { ok: false, reason: "endpoint_url_unparseable" }
  }
  if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
    return { ok: false, reason: "endpoint_scheme_not_http" }
  }
  if (parsed.username || parsed.password) return { ok: false, reason: "endpoint_url_has_userinfo" }
  if (/[\\%\s]/.test(parsed.host)) return { ok: false, reason: "endpoint_authority_ambiguous" }
  if (parsed.port !== "" && !/^[0-9]+$/.test(parsed.port)) return { ok: false, reason: "endpoint_port_malformed" }
  if (!jevgHostIsLocal(parsed.href)) {
    // ONE authority (§11.4.201(1)). An origin is approved for this request iff the
    // SHIPPED pin names it for THIS key variable — the same check that decides
    // whether the bearer may be sent at all (keyIsPinned, which also honours
    // CMA_JEV_TRUSTED_ORIGINS). CON-705 (measured 2026-12-05): this guard consulted
    // CMA_JEV_TRUSTED_ORIGINS ALONE while keyIsPinned consulted the pin file too, so
    // a pin-approved endpoint was refused by the outer check and no decision was
    // ever sent. A refusal that duplicates a stricter copy of an approval it cannot
    // see is a false-positive refusal, exactly as forbidden as a false pass.
    if (!keyIsPinned(`${parsed.protocol}//${parsed.host}`, keyVar)) {
      return { ok: false, reason: "endpoint_origin_not_approved" }
    }
  }
  // Rebuild from validated components; nothing from the caller survives verbatim.
  const rebuilt = new URL(`${parsed.protocol}//${parsed.host}${parsed.pathname}`)
  return { ok: true, url: rebuilt.toString() }
}

// The request itself: node:http/https, not fetch(). The local llmctl decide gateway
// serves HTTPS with a PRIVATE CA that the detection record names in ca_file, and the
// global fetch() cannot be told a per-request CA. With fetch() every decision against
// the only live local endpoint would have failed as tls_untrusted and the gate would
// have fallen back forever (measured on this host: ca at ~/llmctl/cert/ca/ca.crt,
// llmctl-decide listening on 127.0.0.1:8095).
function postJson(
  destination: string,
  headers: Record<string, string>,
  body: string,
  timeoutMs: number,
  caFile: string | null,
  outerSignal?: AbortSignal,
): Promise<{ ok: boolean; httpStatus: number | null; body?: string; reason?: string; detail?: string }> {
  return new Promise((resolve) => {
    let settled = false
    const done = (value: { ok: boolean; httpStatus: number | null; body?: string; reason?: string; detail?: string }) => {
      if (!settled) {
        settled = true
        resolve(value)
      }
    }
    let url: URL
    try {
      url = new URL(destination)
    } catch {
      return done({ ok: false, httpStatus: null, reason: "endpoint_url_unparseable" })
    }
    const options: Record<string, unknown> = {
      method: "POST",
      hostname: url.hostname,
      port: url.port || (url.protocol === "https:" ? 443 : 80),
      path: `${url.pathname}${url.search}`,
      headers: { ...headers, "Content-Length": String(Buffer.byteLength(body)) },
    }
    if (url.protocol === "https:") {
      options.rejectUnauthorized = true
      if (caFile && existsSync(caFile)) {
        try {
          options.ca = readFileSync(caFile)
        } catch {
          return done({ ok: false, httpStatus: null, reason: "ca_unreadable" })
        }
      }
    }
    const send = url.protocol === "https:" ? httpsRequest : httpRequest
    let req: ReturnType<typeof httpsRequest>
    try {
      req = send(options as never, (res) => {
        const chunks: Buffer[] = []
        let size = 0
        const status = typeof res.statusCode === "number" ? res.statusCode : 0
        res.on("data", (chunk: Buffer) => {
          size += chunk.length
          if (size > 1024 * 1024) {
            req.destroy()
            return done({ ok: false, httpStatus: status, reason: "response_too_large" })
          }
          chunks.push(chunk)
        })
        res.on("end", () => {
          const text = Buffer.concat(chunks).toString("utf8")
          if (status >= 200 && status < 300) return done({ ok: true, httpStatus: status, body: text })
          done({ ok: false, httpStatus: status, reason: curlLikeReasonFor(status), detail: text.slice(0, 200) })
        })
        res.on("error", () => done({ ok: false, httpStatus: status, reason: "endpoint_error" }))
      })
    } catch {
      return done({ ok: false, httpStatus: null, reason: "endpoint_error" })
    }
    req.setTimeout(timeoutMs, () => {
      req.destroy()
      done({ ok: false, httpStatus: null, reason: "timeout" })
    })
    req.on("error", (err: NodeJS.ErrnoException) => {
      const code = String(err && err.code ? err.code : "")
      const message = String(err && err.message ? err.message : "")
      let reason = "unreachable"
      if (code === "ETIMEDOUT") reason = "timeout"
      else if (/CERT|SELF_SIGNED|UNABLE_TO_VERIFY|ALT_NAME|TLS|SSL/.test(code) || /certificate/i.test(message)) {
        reason = "tls_untrusted"
      }
      done({ ok: false, httpStatus: null, reason })
    })
    req.on("close", () => done({ ok: false, httpStatus: null, reason: "unreachable" }))
    if (outerSignal && typeof outerSignal.addEventListener === "function") {
      const abort = () => {
        req.destroy()
        done({ ok: false, httpStatus: null, reason: "timeout" })
      }
      if (outerSignal.aborted) return abort()
      outerSignal.addEventListener("abort", abort, { once: true })
    }
    req.write(body)
    req.end()
  })
}

async function askEndpoint(ep, request, timeoutMs, outerSignal) {
  // The key variable is resolved BEFORE the URL guard, because the guard's decision
  // for a hosted origin depends on it (resolveEndpointTarget -> keyIsPinned).
  const keyVar = String(ep.requestUrl || "").startsWith("https://") ? keyVarForEndpoint(ep) : ""
  const target = resolveEndpointTarget(ep.requestUrl, keyVar)
  if (!target.ok) return { ok: false, reason: target.reason, httpStatus: null }
  const destination = target.url
  const headers: Record<string, string> = { "Content-Type": "application/json" }
  const isHttps = destination.startsWith("https://")
  if (isHttps) {
    // A bearer is only ever sent over https, and only to an origin this process
    // can attest (§11.4.10). Plain-http endpoints (a loopback gateway) need none.
    const origin = originOf(destination)
    if (!keyVar) {
      clearTimeout(timer)
      return { ok: false, reason: "no_key", httpStatus: null }
    }
    if (!keyIsPinned(origin, keyVar)) {
      clearTimeout(timer)
      return { ok: false, reason: "key_unpinned", httpStatus: null }
    }
    const key = resolveKey(keyVar)
    if (!key) {
      clearTimeout(timer)
      return { ok: false, reason: "no_key", httpStatus: null }
    }
    headers.Authorization = `Bearer ${key}`
  }
  return postJson(destination, headers, JSON.stringify(request), timeoutMs, ep.caFile || null, outerSignal)
}

// --- paths + logging --------------------------------------------------------

function jevHome(): string {
  return process.env.JEV_HOME || homedir()
}

function stateDir(): string {
  return process.env.JEV_STATE_DIR || `${jevHome()}/.local/state/jev`
}

function configDir(): string {
  return process.env.JEV_CONFIG_DIR || `${jevHome()}/.config/jev`
}

function evidenceDir(): string {
  return process.env.JEV_EVIDENCE_DIR || `${stateDir()}/evidence`
}

function detectionFile(): string {
  return process.env.JEV_DETECTION_FILE || `${evidenceDir()}/jev-detection.json`
}

function readIfExists(p: string): string | null {
  try {
    return existsSync(p) ? readFileSync(p, "utf8") : null
  } catch {
    return null
  }
}

function appendLog(row: unknown): void {
  try {
    mkdirSync(stateDir(), { recursive: true })
    appendFileSync(`${stateDir()}/decisions.jsonl`, `${JSON.stringify(row)}\n`)
  } catch {
    /* an unwritable log must never break a tool call */
  }
}

function appendGateOff(): void {
  try {
    mkdirSync(stateDir(), { recursive: true })
    appendFileSync(`${stateDir()}/gate-off.log`, `${new Date().toISOString()} pi\n`)
  } catch {
    /* best effort */
  }
}

function currentSecrets(): string[] {
  const names = ["JEV_API_KEY", "LLMCTL_API_KEY", "TYPESAFE_API_KEY", "OPENROUTER_API_KEY", "KIMI_API_KEY"]
  const out: string[] = []
  for (const n of names) {
    const v = process.env[n]
    if (typeof v === "string" && v.length >= 8) out.push(v)
  }
  return out
}

function sha256Hex(text: string): string {
  return createHash("sha256").update(text).digest("hex")
}

// --- extension --------------------------------------------------------------

export default function (pi: ExtensionAPI) {
  const killSwitch = () => process.env.JEV_GATE === "off"
  const failClosed = () => process.env.JEV_GATE_FAIL === "closed"

  function stateSnapshot() {
    const detectionText = readIfExists(detectionFile())
    const thresholdsText =
      readIfExists(`${configDir()}/jev-thresholds.json`) ?? readIfExists(`${evidenceDir()}/jev-thresholds.json`)
    const envMode = process.env.JEV_MODE
    const fileMode = jevgParseEnvModeFile(readIfExists(`${configDir()}/env`) || "")
    const detection = jevgParseDetection(detectionText)
    const endpoints = jevgSelectEndpoints(detection)
    const thresholds = jevgParseThresholds(thresholdsText)
    const localEndpoint = endpoints.find((ep) => jevgHostIsLocal(ep.url)) || null
    const mode = jevgResolveMode({
      envMode,
      fileMode,
      endpointLocal: Boolean(localEndpoint),
      calibrated: thresholds.calibrated,
    })
    return { detection, endpoints, thresholds, localEndpoint, mode }
  }

  pi.on("session_start", async (_event, ctx) => {
    try {
      const s = stateSnapshot()
      const where = s.localEndpoint ? s.localEndpoint.id : "no endpoint"
      ctx.ui.setStatus(STATUS_KEY, `jev ${s.mode.mode} · ${s.endpoints.length} ep · ${where}`)
    } catch {
      /* status is cosmetic; never break a session over it */
    }
  })

  pi.on("tool_call", async (event, ctx) => {
    try {
      if (killSwitch()) {
        appendGateOff()
        return
      }
      const detectionText = readIfExists(detectionFile())
      const thresholdsText =
        readIfExists(`${configDir()}/jev-thresholds.json`) ?? readIfExists(`${evidenceDir()}/jev-thresholds.json`)

      const decideOpts = {
        tool: event.toolName,
        input: event.input,
        detectionText,
        thresholdsText,
        envMode: process.env.JEV_MODE,
        fileMode: jevgParseEnvModeFile(readIfExists(`${configDir()}/env`) || ""),
        questions: process.env.JEV_GATE_QUESTIONS === "both" ? "both" : "gate",
        ask: askEndpoint,
        hash: sha256Hex,
        now: Date.now,
        timeoutMs: Number(process.env.JEV_GATE_TIMEOUT || JEVG_DEFAULTS.timeoutMs) || JEVG_DEFAULTS.timeoutMs,
        signal: (ctx as { signal?: AbortSignal }).signal,
        killSwitch: false,
      }

      // LATENCY DISCIPLINE. The local decide backend answers in ~3-4 s (measured),
      // so a synchronously awaited decision would add that to every mutating tool
      // call. In SHADOW nothing is applied, so the decision is computed in the
      // BACKGROUND and only logged: the agent is never slowed, and the samples the
      // calibration needs (§11.4.285) are still collected. Only ENFORCE waits,
      // because only enforce can block.
      const snapshot = stateSnapshot()
      const enforcing = snapshot.mode.mode === "enforce"
      // A shadow decision blocks nothing, so its own wait budget can be generous
      // without costing the agent any latency. An enforcing decision is waited on,
      // so it keeps the toolkit's tight budget (2 s) unless overridden.
      const budget = enforcing
        ? Number(process.env.JEV_GATE_TIMEOUT || JEVG_DEFAULTS.timeoutMs) || JEVG_DEFAULTS.timeoutMs
        : Number(process.env.JEV_GATE_SHADOW_TIMEOUT || 10000) || 10000
      decideOpts.timeoutMs = budget

      if (!enforcing) {
        void jevgDecide(decideOpts)
          .then((r) => {
            if (r && r.gated) appendLog(r.logRow)
          })
          .catch(() => {
            appendLog(
              jevgLogRow({
                tool: event.toolName,
                answer: "allow",
                mode: "shadow",
                enforced: false,
                fallback: "extension_error",
              }),
            )
          })
        return
      }

      const result = await jevgDecide(decideOpts)

      if (!result.gated) return
      appendLog(result.logRow)

      if (!result.enforced) {
        // §11.4.285: shadow records the would-be decision and applies nothing.
        return
      }
      if (result.fallback && !failClosed()) {
        // Fail-open: step aside rather than asserting a decision nothing made.
        return
      }
      if (result.block) {
        return { block: true, reason: `${jevgSummaryLine(result)} — ${result.reasons.join("; ")}` }
      }
      if (result.confirm) {
        const ui = (ctx as { ui?: { confirm?: (t: string, m: string) => Promise<boolean> } }).ui
        if (!ui || typeof ui.confirm !== "function") {
          // Non-interactive context: an "ask" cannot be honoured, so step aside
          // and say so instead of silently denying or silently allowing.
          ctx.ui.setStatus(STATUS_KEY, "jev enforce: ask needs a UI, stepped aside")
          return
        }
        const ok = await ui.confirm(
          "Jev: confirm tool call",
          jevgRedact(`${jevgSummaryLine(result)} — ${event.toolName}`, currentSecrets()),
        )
        if (!ok) return { block: true, reason: "jev enforce: operator declined the confirmation" }
      }
    } catch (err) {
      // A broken extension must never break the agent's work (§11.4.201).
      try {
        appendLog(
          jevgLogRow({
            tool: event.toolName,
            answer: "allow",
            mode: "shadow",
            enforced: false,
            fallback: "extension_error",
          }),
        )
        ctx.ui.setStatus(
          STATUS_KEY,
          `jev error: ${jevgRedact(String((err as Error).message || err), currentSecrets()).slice(0, 120)}`,
        )
      } catch {
        /* nothing further can be done safely */
      }
    }
  })

  pi.registerCommand("jev-gate", {
    description: "Report the Pi decision-layer state (mode, endpoints, calibration) without changing it",
    handler: async (_args, ctx) => {
      try {
        const s = stateSnapshot()
        const lines = [
          `mode: ${s.mode.mode} (requested ${s.mode.requested} via ${s.mode.requestedSource})`,
          `clamps: ${s.mode.clamps.length ? s.mode.clamps.join(", ") : "none"}`,
          `detection: ${s.detection.present ? detectionFile() : "ABSENT"}${s.detection.reason ? ` (${s.detection.reason})` : ""}`,
          `endpoints (usable): ${s.endpoints.length}`,
          ...s.endpoints.map((ep) => `  - ${ep.id} ${jevgSanitizeUrl(ep.url)} local=${jevgHostIsLocal(ep.url)} model=${ep.model || "?"}`),
          `calibration: ${s.thresholds.reason}`,
          `kill switch: ${killSwitch() ? "ON (JEV_GATE=off)" : "off"}`,
          `fail mode: ${failClosed() ? "closed" : "open"}`,
          `log: ${stateDir()}/decisions.jsonl`,
        ]
        ctx.ui.notify(lines.join("\n"), "info")
      } catch (err) {
        ctx.ui.notify(`jev-gate: could not read state: ${String((err as Error).message || err)}`, "error")
      }
    },
  })
}

export const PI_JEV_GATE_VERSION = PLUGIN_VERSION

#!/usr/bin/env node
// Tests for the deterministic pruning logic shipped in pi-context-pruner.ts.
//
// HOW THIS RUNS WITHOUT A BUILD: the plugin is a Pi TypeScript extension with a
// runtime import (@earendil-works/pi-coding-agent) that is not resolvable from
// this directory, so the module cannot simply be imported. The pruning logic
// therefore lives between explicit markers
//   // >>> pi-context-pruner:prune BEGIN ... // >>> pi-context-pruner:prune END
// as plain JavaScript, and this test extracts that region from the SHIPPED file
// verbatim and instantiates it. So the test exercises the shipped logic, not a
// re-implementation, and the two cannot silently drift (§11.4.107(10)).
//
// CONTROL NEEDLE (§11.4.273): before any case runs, the extraction asserts the
// region is non-trivial and actually defines the functions under test. Without it
// a broken extractor would yield zero cases and "all passed" would be a lie.
//
// DETERMINISM (§11.4.50): the pruning corpus is run three times and the three
// SHA-256 digests of the serialised output must be identical.
//
// Run: node plugins/pi-context-pruner/prune.test.mjs

import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import fs from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"

const HERE = path.dirname(fileURLToPath(import.meta.url))
// The mutation suite (§1.1) points this at a mutated COPY of the shipped file, so
// the same assertions can be proven load-bearing. Default: the shipped source.
const SOURCE = process.env.PI_CONTEXT_PRUNER_SRC || path.join(HERE, "pi-context-pruner.ts")

const BEGIN = "// >>> pi-context-pruner:prune BEGIN"
const END = "// >>> pi-context-pruner:prune END"

// --- extraction -------------------------------------------------------------

function extractRegion(source) {
  const b = source.indexOf(BEGIN)
  const e = source.indexOf(END)
  if (b < 0 || e < 0 || e <= b) return ""
  return source.slice(b + BEGIN.length, e)
}

function loadLogic() {
  const source = fs.readFileSync(SOURCE, "utf8")
  const region = extractRegion(source)

  // CONTROL NEEDLE: the region must exist and must define every function this
  // suite drives. A zero-case run can never masquerade as a pass.
  const needles = [
    "function pruneMessages",
    "function parsePrunerConfig",
    "function shouldPrune",
    "function findProtectedFrom",
    "PRUNER_DEFAULTS",
  ]
  assert.ok(
    region.length > 1500,
    `CONTROL: extracted region is only ${region.length} bytes — the extractor is broken, not the code`,
  )
  for (const n of needles) {
    assert.ok(region.includes(n), `CONTROL: extracted region does not define '${n}' — extractor broken`)
  }

  const factory = new Function(
    `${region}
     return { pruneMessages, parsePrunerConfig, shouldPrune, findProtectedFrom, PRUNER_DEFAULTS };`,
  )
  return factory()
}

const logic = loadLogic()

// --- harness ----------------------------------------------------------------

let pass = 0
let fail = 0

function record(name, fn) {
  try {
    fn()
    pass++
    console.log(`  ok   ${name}`)
  } catch (err) {
    fail++
    console.log(`  FAIL ${name}\n         ${String(err.message).split("\n")[0]}`)
  }
}

// --- fixtures ---------------------------------------------------------------

// A transcript with N old turns of large tool output followed by `recent` turns.
// Every assistant tool_use is paired with a toolResult so the stub can name it.
function buildTranscript({ oldTurns = 12, recent = 10, bodyChars = 5000, isError = false } = {}) {
  const msgs = []
  let callId = 0
  for (let t = 0; t < oldTurns; t++) {
    msgs.push({ role: "user", content: [{ type: "text", text: `old question ${t}` }] })
    const id = `call-${callId++}`
    msgs.push({
      role: "assistant",
      content: [
        { type: "text", text: `thinking about ${t}` },
        { type: "tool_use", id, name: "read", input: { file_path: `/tmp/old-${t}.txt` } },
      ],
    })
    msgs.push({
      role: "toolResult",
      toolCallId: id,
      toolName: "read",
      content: [{ type: "text", text: "A".repeat(bodyChars) }],
      isError,
      timestamp: 1,
    })
  }
  for (let r = 0; r < recent; r++) {
    msgs.push({ role: "user", content: [{ type: "text", text: `recent question ${r}` }] })
    const id = `call-${callId++}`
    msgs.push({
      role: "assistant",
      content: [
        { type: "text", text: `recent thinking ${r}` },
        { type: "tool_use", id, name: "read", input: { file_path: `/tmp/recent-${r}.txt` } },
      ],
    })
    msgs.push({
      role: "toolResult",
      toolCallId: id,
      toolName: "read",
      content: [{ type: "text", text: "B".repeat(bodyChars) }],
      isError: false,
      timestamp: 2,
    })
  }
  return msgs
}

function digest(value) {
  return createHash("sha256").update(JSON.stringify(value)).digest("hex")
}

const cfg = { enabled: true, thresholdTokens: 1, keepTurns: 10, minChars: 2000, argPreviewChars: 120 }

// A REALISTIC gate config for the shouldPrune assertions. `cfg` above sets
// thresholdTokens=1 so that the pruning cases exercise the transform, which would
// make a threshold assertion on it vacuous (everything is "above 1"). The gate is
// therefore driven with its own config.
const gateCfg = { ...cfg, thresholdTokens: 150000 }

// --- cases ------------------------------------------------------------------

console.log("pi-context-pruner: prune.test.mjs")

record("config: defaults when the environment is empty", () => {
  const c = logic.parsePrunerConfig({})
  assert.equal(c.enabled, true)
  assert.equal(c.thresholdTokens, 150000)
  assert.equal(c.keepTurns, 10)
  assert.equal(c.minChars, 2000)
})

record("config: kill switch disables", () => {
  for (const v of ["off", "OFF", "0", "false", "no", "disabled"]) {
    assert.equal(logic.parsePrunerConfig({ PI_CONTEXT_PRUNER: v }).enabled, false, `value ${v}`)
  }
})

record("config: non-numeric / negative / exponent knobs fall back to the default", () => {
  for (const bad of ["abc", "10abc", "1e3", "-5", "", "  "]) {
    const c = logic.parsePrunerConfig({ PI_CONTEXT_PRUNER_THRESHOLD: bad })
    assert.equal(c.thresholdTokens, 150000, `value ${JSON.stringify(bad)} must not be accepted`)
  }
  assert.equal(logic.parsePrunerConfig({ PI_CONTEXT_PRUNER_THRESHOLD: "  4200  " }).thresholdTokens, 4200)
})

record("shouldPrune: below threshold, at threshold, unmeasurable, disabled", () => {
  assert.equal(logic.shouldPrune({ tokens: 1000 }, gateCfg), false, "below threshold must not act")
  assert.equal(logic.shouldPrune({ tokens: 150000 }, gateCfg), true, "at threshold must act")
  assert.equal(logic.shouldPrune({ tokens: 150001 }, gateCfg), true, "above threshold must act")
  assert.equal(logic.shouldPrune(undefined, gateCfg), false, "unmeasurable usage is never permission")
  assert.equal(logic.shouldPrune(null, gateCfg), false, "null usage is never permission")
  assert.equal(logic.shouldPrune({ tokens: "99999" }, gateCfg), false, "a string token count is not a measurement")
  assert.equal(logic.shouldPrune({ tokens: NaN }, gateCfg), false, "NaN is not a measurement")
  assert.equal(logic.shouldPrune({ tokens: 1e9 }, { ...gateCfg, enabled: false }), false, "disabled never acts")
})

record("prune: old large tool output is hidden and the stub names the call", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10 })
  const r = logic.pruneMessages(msgs, cfg)
  assert.ok(r.pruned > 0, "expected at least one prune")
  assert.ok(r.savedChars > 0, "expected chars saved")
  const stubs = r.messages.filter(
    (m) => m.role === "toolResult" && Array.isArray(m.content) && String(m.content[0]?.text || "").includes("Output hidden"),
  )
  assert.ok(stubs.length === r.pruned, "every pruned result carries exactly one stub")
  assert.match(stubs[0].content[0].text, /came from: read/, "the stub names the tool")
  assert.match(stubs[0].content[0].text, /old-0\.txt/, "the stub quotes the call arguments")
  assert.match(stubs[0].content[0].text, /Run it again/, "the stub tells the agent it can re-run")
})

record("prune: the most recent keepTurns turns are pristine", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10 })
  const before = msgs.map((m) => (m.content ? JSON.stringify(m.content) : ""))
  const r = logic.pruneMessages(msgs, cfg)
  const protectedFrom = logic.findProtectedFrom(msgs, cfg.keepTurns)
  for (let i = protectedFrom; i < msgs.length; i++) {
    assert.equal(
      r.messages[i].content ? JSON.stringify(r.messages[i].content) : "",
      before[i],
      `message ${i} inside the protected window was modified`,
    )
  }
})

record("prune: a tool result with isError is never hidden", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10, isError: true })
  const r = logic.pruneMessages(msgs, cfg)
  assert.equal(r.pruned, 0, "error output must never be pruned")
  assert.equal(r.savedChars, 0)
})

record("prune: a small result is not worth hiding", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10, bodyChars: 50 })
  const r = logic.pruneMessages(msgs, cfg)
  assert.equal(r.pruned, 0, "a 50-char body is below minChars and must be kept")
})

record("prune: user, assistant and system messages are never touched", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10 })
  msgs.unshift({ role: "system", content: [{ type: "text", text: "S".repeat(9000) }] })
  const r = logic.pruneMessages(msgs, cfg)
  for (let i = 0; i < r.messages.length; i++) {
    const m = r.messages[i]
    if (m.role === "toolResult") continue
    assert.equal(r.messages[i], msgs[i], `non-toolResult message ${i} was replaced`)
  }
})

record("prune: the input array and its messages are not mutated", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10 })
  const fingerprint = digest(msgs)
  logic.pruneMessages(msgs, cfg)
  assert.equal(digest(msgs), fingerprint, "pruneMessages mutated its input")
})

record("prune: keepTurns larger than the transcript protects everything", () => {
  const msgs = buildTranscript({ oldTurns: 2, recent: 1 })
  const r = logic.pruneMessages(msgs, { ...cfg, keepTurns: 999 })
  assert.equal(r.pruned, 0, "with fewer turns than keepTurns nothing may be pruned")
})

record("prune: a malformed message list is returned untouched, never thrown", () => {
  assert.deepEqual(logic.pruneMessages(null, cfg), { messages: null, pruned: 0, savedChars: 0 })
  const weird = [{ role: "toolResult", content: null, toolCallId: "x" }, { role: "user" }, null]
  const r = logic.pruneMessages(weird, cfg)
  assert.equal(r.pruned, 0, "unusable entries are kept verbatim")
})

record("determinism: three runs over the same corpus are byte-identical (§11.4.50)", () => {
  const msgs = buildTranscript({ oldTurns: 15, recent: 10 })
  const digests = [0, 1, 2].map(() => digest(logic.pruneMessages(msgs, cfg)))
  assert.equal(digests[0], digests[1], "run 1 and 2 diverged")
  assert.equal(digests[1], digests[2], "run 2 and 3 diverged")
})

record("negative control: below the threshold the gate refuses and the transcript is untouched", () => {
  const msgs = buildTranscript({ oldTurns: 12, recent: 10 })
  // shouldPrune is the gate the extension consults before it ever calls
  // pruneMessages; below threshold it must say no. This is the control that keeps
  // "pruning happened" from being read as "pruning was allowed".
  assert.equal(logic.shouldPrune({ tokens: 10 }, gateCfg), false, "the gate must refuse well below threshold")
  // And the pure function itself, given keepTurns that protects all, changes nothing.
  const r = logic.pruneMessages(msgs, { ...cfg, keepTurns: 999 })
  assert.equal(r.pruned, 0)
})

console.log(`\nprune.test.mjs: PASS ${pass} FAIL ${fail}`)
if (fail > 0) process.exit(1)

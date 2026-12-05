#!/usr/bin/env node
// Tests for the OUTBOUND GUARDS shipped in plugins/pi-jev-gate/pi-jev-gate.ts.
//
// WHY THIS FILE EXISTS (CON-705): decision.test.mjs extracts only the
// `pi-jev-gate:core` region, which ENDS before the transport. The two guards that
// decide whether a bearer may leave this process — `resolveEndpointTarget` and
// `keyIsPinned` — were therefore covered by a PRESENCE assertion only
// (`src.includes("resolveEndpointTarget")`), and nothing asserted their behaviour.
// That is exactly how the shipped defect survived: `resolveEndpointTarget` approved
// a hosted origin solely via CMA_JEV_TRUSTED_ORIGINS while `keyIsPinned` also
// honoured the shipped pin file, so with the env unset the outer guard refused every
// hosted endpoint and 4 875 decisions logged `endpoint_origin_not_approved` without
// a single request leaving the host (§11.4.201(1): a false-positive refusal).
//
// HOW THIS RUNS: same technique as decision.test.mjs — the shipped source is sliced
// VERBATIM by function boundary and instantiated here, so these are the shipped
// guards, not a re-implementation. The one unavoidable transform is narrow and
// asserted: `resolveEndpointTarget` is TypeScript (it lives outside the plain-JS
// core region), so its type annotations are stripped and the test FAILS if that
// transform did not apply. `import.meta.url` is rebound to this file's real URL so
// the plugin-relative pin lookup resolves against the real checkout.
//
// The doubles used here are the gate-logic unit class (§11.4.289(C)(2)): they prove
// the guards DECIDE correctly. They are NOT evidence that a decision reaches Jev —
// that is live evidence and is recorded separately.
import assert from "node:assert/strict"
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { existsSync, readFileSync } from "node:fs"
import { dirname } from "node:path"

const HERE = path.dirname(fileURLToPath(import.meta.url))
const SHIPPED = path.join(HERE, "pi-jev-gate.ts")

// Control needles (§11.4.273): the instrument must be able to SEE things, and must
// be able to see ABSENCE. A silent zero from a blind slicer proves nothing.
function slice(src, fromNeedle, toNeedle) {
  const a = src.indexOf(fromNeedle)
  assert.ok(a >= 0, `slicer cannot find start needle: ${fromNeedle}`)
  const b = src.indexOf(toNeedle, a)
  assert.ok(b > a, `slicer cannot find end needle after start: ${toNeedle}`)
  return src.slice(a, b)
}

const SRC = fs.readFileSync(SHIPPED, "utf8")

function loadGuards() {
  const originOfSrc = slice(SRC, "function originOf(url) {", "function keyIsPinned(")
  const shippedPinSrc = slice(SRC, "function shippedPinFiles() {", "function keyIsPinned(")
  const keyIsPinnedSrc = slice(SRC, "function keyIsPinned(origin, keyVar) {", "\nfunction orig(")
  const hostLocalSrc = slice(SRC, "function jevgHostIsLocal(url) {", "\nfunction jevgRedact(")
  let resolveSrc = slice(SRC, "function resolveEndpointTarget(", "// The request itself:")

  // The ONE transform: strip the TypeScript signature so this region can run as
  // plain JS in a .mjs harness. Asserted so a signature change cannot silently
  // leave the stripped copy dead.
  const sig = "function resolveEndpointTarget(raw: string, keyVar = \"\"): { ok: true; url: string } | { ok: false; reason: string } {"
  assert.ok(resolveSrc.includes(sig), "resolveEndpointTarget signature changed: update the test's strip transform")
  resolveSrc = resolveSrc.replace(
    sig,
    "function resolveEndpointTarget(raw, keyVar = \"\") {",
  )
  // One local declaration is annotated too (`let parsed: URL`); strip it as well.
  assert.ok(resolveSrc.includes("let parsed: URL"), "resolveEndpointTarget rewrite changed: update the test's strip transform")
  resolveSrc = resolveSrc.replace("let parsed: URL", "let parsed")
  assert.ok(!/: (string|boolean|URL)\b/.test(resolveSrc), "TS type syntax survived the strip; the copy would not run")

  // `orig` is a one-line alias; keep it verbatim from the shipped file.
  const origSrc = slice(SRC, "function orig(url) {", "\n\n")

  const factory = new Function(
    "existsSync",
    "readFileSync",
    "dirname",
    "fileURLToPath",
    "selfUrl",
    `
    ${hostLocalSrc}
    ${originOfSrc}
    ${shippedPinSrc}
    ${keyIsPinnedSrc}
    ${origSrc}
    ${resolveSrc}
    // import.meta.url is syntax, not a value: the shipped source references it
    // inside shippedPinFiles, so rebind the identifier before evaluation.
    return { jevgHostIsLocal, originOf, shippedPinFiles, keyIsPinned, resolveEndpointTarget };
    `.replace(/import\.meta\.url/g, "selfUrl"),
  )
  return factory(
    existsSync,
    readFileSync,
    dirname,
    fileURLToPath,
    `file://${SHIPPED}`,
  )
}

const guards = loadGuards()

let pass = 0
const failures = []
function record(name, fn) {
  try {
    const detail = fn()
    pass += 1
    console.log(`PASS ${name}${detail ? ` — ${detail}` : ""}`)
  } catch (err) {
    failures.push({ name, err })
    console.log(`FAIL ${name} — ${err && err.message}`)
  }
}

// --- instrument validation happens first: a blind slicer must not read as coverage
record("guard-instrument: the spliced source is the real shipped source", () => {
  assert.equal(typeof guards.shippedPinFiles, "function", "shippedPinFiles did not splice")
  assert.equal(typeof guards.keyIsPinned, "function", "keyIsPinned did not splice")
  assert.equal(typeof guards.resolveEndpointTarget, "function", "resolveEndpointTarget did not splice")
  // negative control: a function that does not exist must not appear
  assert.equal(typeof guards.endpointThatDoesNotExist, "undefined")
  return "all three guards present, absent symbol absent"
})

// --- CON-705 root cause: the shipped pin must resolve with CLAUDE_TOOLKIT_DIR unset
record("pin-lookup: shippedPinFiles derives a plugin-relative pin candidate", () => {
  const savedToolkit = process.env.CLAUDE_TOOLKIT_DIR
  delete process.env.CLAUDE_TOOLKIT_DIR
  try {
    const files = guards.shippedPinFiles()
    assert.ok(files.length > 0, "no pin candidates at all with CLAUDE_TOOLKIT_DIR unset — the CON-705 defect")
    const rel = files.find((f) => f.endsWith("/submodules/claude_toolkit/scripts/providers/jev.json"))
    assert.ok(
      rel,
      `the plugin-relative pin candidate is missing (got ${JSON.stringify(files)}) — with CLAUDE_TOOLKIT_DIR unset the pin lookup silently resolves to NOTHING, which is the measured defect`,
    )
    return `${files.length} candidate(s); plugin-relative = ${rel}`
  } finally {
    if (savedToolkit !== undefined) process.env.CLAUDE_TOOLKIT_DIR = savedToolkit
  }
})

// A minimal pin file per the documented schema, in a fixture dir. The FILE is test
// input; the guard reading it is the shipped code (§11.4.289(C)(3) fixture input).
function withFixturePin(fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "jev-pin-"))
  const providers = path.join(dir, "scripts", "providers")
  fs.mkdirSync(providers, { recursive: true })
  fs.writeFileSync(
    path.join(providers, "jev.json"),
    JSON.stringify({
      hosted: {
        typesafe: {
          key_var: "TYPESAFE_API_KEY",
          base_url: "https://api.typesafe.ai",
          systemone_path: "/v1/systemone",
          models: ["jev-latest"],
          enabled: true,
        },
      },
    }),
  )
  const savedToolkit = process.env.CLAUDE_TOOLKIT_DIR
  const savedTrusted = process.env.CMA_JEV_TRUSTED_ORIGINS
  process.env.CLAUDE_TOOLKIT_DIR = dir
  delete process.env.CMA_JEV_TRUSTED_ORIGINS
  try {
    return fn()
  } finally {
    if (savedToolkit !== undefined) process.env.CLAUDE_TOOLKIT_DIR = savedToolkit
    else delete process.env.CLAUDE_TOOLKIT_DIR
    if (savedTrusted !== undefined) process.env.CMA_JEV_TRUSTED_ORIGINS = savedTrusted
    fs.rmSync(dir, { recursive: true, force: true })
  }
}

record("pin-lookup: the shipped pin approves the origin it names for that key variable", () => {
  withFixturePin(() => {
    assert.equal(
      guards.keyIsPinned("https://api.typesafe.ai", "TYPESAFE_API_KEY"),
      true,
      "the shipped pin must approve the origin it names for that key variable",
    )
  })
  // Control needle: the SAME origin paired with a key variable the pin does NOT
  // name must be refused. That proves the approval above came from the pin's
  // key_var match and not from an always-true branch.
  //
  // Why not "no pin reachable at all": shippedPinFiles() also resolves
  // <repo>/submodules/claude_toolkit/scripts/providers/jev.json from import.meta.url,
  // which CLAUDE_TOOLKIT_DIR cannot hide. A needle that set CLAUDE_TOOLKIT_DIR to a
  // bogus path therefore still found the real repo pin and failed against a CORRECT
  // implementation (measured 2026-12-05: it asserted `false`, got `true`, and the
  // pin really did name typesafe/TYPESAFE_API_KEY). That was a broken needle, not a
  // fail-open guard. Test the property that is actually testable.
  const saved = process.env.CLAUDE_TOOLKIT_DIR
  const savedTrusted = process.env.CMA_JEV_TRUSTED_ORIGINS
  process.env.CLAUDE_TOOLKIT_DIR = "/nonexistent-jev-pin-dir"
  delete process.env.CMA_JEV_TRUSTED_ORIGINS
  try {
    assert.equal(
      guards.keyIsPinned("https://api.typesafe.ai", "SOME_OTHER_KEY"),
      false,
      "the pin names TYPESAFE_API_KEY, so the same origin with another key var must be refused (control needle)",
    )
  } finally {
    if (saved !== undefined) process.env.CLAUDE_TOOLKIT_DIR = saved
    else delete process.env.CLAUDE_TOOLKIT_DIR
    if (savedTrusted !== undefined) process.env.CMA_JEV_TRUSTED_ORIGINS = savedTrusted
  }
  return "pin approves the origin+key_var it names; another key_var is refused"
})

record("pin-lookup: an origin the pin does NOT name is refused", () => {
  assert.equal(
    guards.keyIsPinned("https://evil.example", "TYPESAFE_API_KEY"),
    false,
    "an unpinned origin must never be approved",
  )
  // A pinned origin paired with the WRONG key variable is refused too: the pin
  // names the variable per origin, so a key can never ride to another provider.
  assert.equal(
    guards.keyIsPinned("https://api.typesafe.ai", "OPENROUTER_API_KEY"),
    false,
    "the pin names TYPESAFE_API_KEY for this origin; another variable must be refused",
  )
  return "unpinned origin and mismatched key variable both refused"
})

// --- the actual defect: the outer URL guard must agree with the pin authority
record("url-guard: a pin-approved hosted endpoint is ACCEPTED (golden-TRUE, the CON-705 fix)", () => {
  withFixturePin(() => {
    const t = guards.resolveEndpointTarget("https://api.typesafe.ai/v1/systemone", "TYPESAFE_API_KEY")
    assert.equal(
      t.ok,
      true,
      `pin-approved endpoint still refused: ${t.ok ? "" : t.reason} — this is the CON-705 defect`,
    )
    assert.equal(t.url, "https://api.typesafe.ai/v1/systemone")
    return `accepted ${t.url}`
  })
  return "accepted"
})

record("url-guard: an UNPINNED origin is still refused (the security property is preserved)", () => {
  const t = guards.resolveEndpointTarget("https://evil.example/v1/systemone", "TYPESAFE_API_KEY")
  assert.equal(t.ok, false, "an unpinned origin must never be accepted")
  assert.equal(t.reason, "endpoint_origin_not_approved")
  return `refused with ${t.reason}`
})

record("url-guard: a pin for another key variable does not authorise this one", () => {
  withFixturePin(() => {
    const t = guards.resolveEndpointTarget("https://api.typesafe.ai/v1/systemone", "OPENROUTER_API_KEY")
    assert.equal(t.ok, false, "an origin pinned for one variable must not accept another")
    assert.equal(t.reason, "endpoint_origin_not_approved")
  })
  return "cross-provider key refused"
})

record("url-guard: loopback needs no pin (the local llmctl gateway path is unaffected)", () => {
  const t = guards.resolveEndpointTarget("https://127.0.0.1:8095/v1/systemone", "")
  assert.equal(t.ok, true, `loopback refused: ${t.ok ? "" : t.reason}`)
  return "loopback accepted"
})

record("url-guard: the structural checks are unchanged", () => {
  withFixturePin(() => {
    for (const [url, why] of [
      ["not-a-url", "endpoint_url_unparseable"],
      ["file:///etc/passwd", "endpoint_scheme_not_http"],
      ["https://user:pw@api.typesafe.ai/v1/systemone", "endpoint_url_has_userinfo"],
    ]) {
      const t = guards.resolveEndpointTarget(url, "TYPESAFE_API_KEY")
      assert.equal(t.ok, false, `${url} should be refused`)
      assert.equal(t.reason, why, `${url} should be refused as ${why}, got ${t.reason}`)
    }
  })
  return "unparseable / non-http / userinfo all refused"
})

console.log(`\n${pass} passed, ${failures.length} failed`)
if (failures.length) {
  for (const f of failures) console.error(`\n${f.name}\n${f.err && f.err.stack}`)
  process.exit(1)
}

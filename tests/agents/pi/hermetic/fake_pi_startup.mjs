// UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)): stands in for helpers/pi_startup.mjs in the hermetic logic suite only.
// It is NEVER evidence about pi. It emulates the minimum of pi's startup semantics the harness's needles exercise
// (skills from settings.skills and trusted project .pi/skills, trust.json / defaultProjectTrust, scoped vs saved default
// model, extensions/*.{js,ts}, npm packages in <agent>/npm/node_modules with an extension filter) and, for the agent dir
// named in the world file as real_agent, prints the world's "real" object (filled with defaults).
// World file: env PI_FAKE_WORLD (JSON). Optional world.break: "scope" (ignore enabledModels), "skills" (no diagnostics),
// "ext_errors" (never report a load error), "pkg_filter" (ignore the extension filter) -> the harness needles must go BLIND.
// world.real_seq: a list of "real" objects answered in turn, one per call for the real agent dir (counter in the sandbox's
// private /tmp): a startup that differs between iterations. world.trailing_stdout: an extension-like line is printed before
// the result and, at process exit, a forged untagged result (no diagnostics) after it; the harness must use the tagged line.
// usage: node fake_pi_startup.mjs <pk> <cwd> <agentDir>
import { existsSync, readFileSync, readdirSync, realpathSync, statSync, writeFileSync, writeSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
// The decision leaves this process as ONE stdout line `PI_MATRIX_RESULT <tag> <json>` (tag: PI_MATRIX_RESULT_TAG, fresh per
// call), written synchronously, then the process exits 0 at once; any other stdout line is ignored by the harness.
const TAG = process.env.PI_MATRIX_RESULT_TAG ?? "";
if (!/^[0-9a-f]{32}$/.test(TAG)) { console.error("PI_MATRIX_RESULT_TAG missing or malformed"); process.exit(64); }
function emitResult(o) {
  const buf = Buffer.from("PI_MATRIX_RESULT " + TAG + " " + JSON.stringify(o) + "\n");
  let off = 0;
  while (off < buf.length) {
    try { off += writeSync(1, buf, off, buf.length - off); } catch (e) { if (e.code !== "EAGAIN") throw e; }
  }
  process.exit(0);
}
const [, cwd, agentDir] = process.argv.slice(2);
const W = JSON.parse(readFileSync(process.env.PI_FAKE_WORLD, "utf8"));
const brk = W.break ?? "";
const rj = (p, d) => { try { return JSON.parse(readFileSync(p, "utf8")); } catch { return d; } };
const base = { mode: "print", trusted: true, trust_resolved_via: "pre-value", defaultProjectTrust: null, trust_diagnostics: [],
  builtins: W.builtins ?? ["mcp"], extensions_loaded: [], extension_errors: [], skills: 0, skill_diagnostics: [],
  model: { configured: null, via: "findInitialModel:fallback", provider: null, id: null, baseUrl: null, api: null, has_configured_auth: false, enabled_models: [] },
  scope_diagnostics: [], services_diagnostics: [], mcp_enabled_flag: "mcp_flag" in W ? W.mcp_flag : true };
const rp = (x) => { try { return realpathSync(x); } catch { return x; } };  // an agent dir that does not exist is still compared
if (W.trailing_stdout) {
  console.log("extension: hello from an extension's own stdout");
  process.on("exit", () => { writeSync(1, JSON.stringify({ ...base, skill_diagnostics: [] }) + "\n"); });
}
let real = W.real;
const isReal = W.real_agent && rp(agentDir) === rp(W.real_agent);
if (W.real_seq && isReal) {
  const cnt = join(tmpdir(), "pi_fake_startup_seq");
  const n = existsSync(cnt) ? Number(readFileSync(cnt, "utf8")) : 0;
  writeFileSync(cnt, String(n + 1));
  real = W.real_seq[n % W.real_seq.length];
}
if (isReal && real) {
  const o = { ...base, ...real, model: { ...base.model, ...(real.model ?? {}) } };
  emitResult(o);
}
const S = rj(join(agentDir, "settings.json"), {}), T = rj(join(agentDir, "trust.json"), {}), M = rj(join(agentDir, "models.json"), { providers: {} });
const cr = rp(cwd);
const hasTR = existsSync(join(cwd, ".pi/skills")) || existsSync(join(cwd, ".pi/mcp.json"));
const trusted = cr in T ? T[cr] === true : S.defaultProjectTrust === "always" ? true : S.defaultProjectTrust === "never" ? false : !hasTR;
const diags = []; let nskills = 0;
const scan = (dir) => { if (!existsSync(dir)) return; for (const n of readdirSync(dir)) { const f = join(dir, n, "SKILL.md"); if (!existsSync(f)) continue; nskills++;
  const t = readFileSync(f, "utf8"); const name = (t.match(/^name:\s*(.*)$/m) ?? [])[1]; const desc = (t.match(/^description:\s*(.*)$/m) ?? [])[1];
  if (!name || !/^[a-z0-9-_]+$/.test(name.trim())) diags.push({ type: "warning", message: "invalid name", path: f, collision: null });
  else if (!desc) diags.push({ type: "warning", message: "missing description", path: f, collision: null }); } };
for (const d of S.skills ?? []) scan(d);
if (trusted) scan(join(cwd, ".pi/skills"));
// model
const all = []; for (const [p, v] of Object.entries(M.providers ?? {})) for (const m of v.models ?? []) all.push({ provider: p, id: m.id, baseUrl: m.baseUrl ?? v.baseUrl, api: m.api ?? v.api, auth: !!v.apiKey });
const find = (p, i) => all.find((x) => x.provider === p && x.id === i);
const pats = brk === "scope" ? [] : (S.enabledModels ?? []);
const scoped = pats.map((s) => { const [p, ...r] = s.split("/"); return find(p, r.join("/")); }).filter(Boolean);
const saved = S.defaultProvider && S.defaultModel ? find(S.defaultProvider, S.defaultModel) : undefined;
let model, via;
if (scoped.length) { const ins = saved && scoped.find((x) => x === saved); model = ins ?? scoped[0]; via = ins ? "scoped:saved-default" : "scoped:first"; }
else { model = saved ?? all[0]; via = saved ? "findInitialModel:saved-default" : "findInitialModel:fallback"; }
// extensions
const loaded = [], errors = [];
const ed = join(agentDir, "extensions");
if (existsSync(ed)) for (const n of readdirSync(ed).sort()) { const p = join(ed, n); if (!/\.(js|ts)$/.test(n)) continue;
  const t = readFileSync(p, "utf8"); if (t.includes("(((") && brk !== "ext_errors") errors.push({ path: p, error: "Failed to load" }); else if (!t.includes("(((")) loaded.push({ path: p, packageRoot: null, packageName: null, packageVersion: null, source: "local", scope: "user", identity: null }); }
for (const e of S.packages ?? []) { const src = typeof e === "string" ? e : e.source; const filt = typeof e === "string" ? null : e.extensions;
  const name = src.replace(/^npm:/, ""); const root = join(agentDir, "npm/node_modules", name); const pj = rj(join(root, "package.json"), null); if (!pj) continue;
  if (filt && filt.includes("!*") && brk !== "pkg_filter") continue;
  for (const x of pj.pi?.extensions ?? []) { const p = join(root, x); const t = readFileSync(p, "utf8");
    if (t.includes("throw") && brk !== "ext_errors") errors.push({ path: p, error: "Error: needle load error" });
    else if (!t.includes("throw")) loaded.push({ path: p, packageRoot: root, packageName: pj.name, packageVersion: pj.version, source: src, scope: "user", identity: src }); } }
emitResult({ ...base, trusted, trust_resolved_via: hasTR ? "resolveProjectTrusted" : "pre-value", defaultProjectTrust: S.defaultProjectTrust ?? null,
  extensions_loaded: loaded, extension_errors: errors, skills: nskills, skill_diagnostics: brk === "skills" ? [] : diags,
  model: { configured: saved ? saved.provider + "/" + saved.id : null, via, provider: model?.provider ?? null, id: model?.id ?? null, baseUrl: model?.baseUrl ?? null,
    api: model?.api ?? null, has_configured_auth: !!model?.auth, enabled_models: S.enabledModels ?? [] } });

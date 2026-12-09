// STATUS: PROVISIONAL (§11.4.290). This helper has never been executed against the real pi: the hermetic suite runs a
// test double (hermetic/fake_pi_startup.mjs) in its place, and pi exists on this host only under ~/.pi, which the harness
// author may not touch. The verdicts that rest on it (the startup model, extensions loaded rather than merely resolved,
// the MCP-enable flag) are PROVISIONAL until an operator-approved live window runs it and its needles pass. Known differences from pi's
// main.js, carried as open items, not fixed here: (1) MIRROR 2 below matches the saved default in scope by provider + id,
// while pi's modelsAreEqual also compares the model type; (2) main.js runMigrations(cwd) is not modelled, so a pending
// migration can change what the real pi starts with.
//
// pi 1.8.0's OWN startup path, evaluated once, read-only, print mode, no model call, no session.
// It replaces the per-decision helpers (resolve / default / skill_diag): every verdict that depends on what pi does at
// startup reads the SAME object that pi's own startup code builds.
//
// What is called (pi's exported functions, no copies):
//   SettingsManager.create (startup + runtime), ProjectTrustStore, hasTrustRequiringProjectResources, resolveProjectTrusted
//   (with the pre-trust extension set, so extension `project_trust` handlers ARE consulted), createProjectTrustContext,
//   builtInExtensions (the extensionFactories main.js passes), createAgentSessionServices (ModelRuntime with the real
//   auth.json + models.json, DefaultResourceLoader.reload(): package resolve + extension LOAD + skills), the services'
//   getExtensions() (loaded extensions and load errors), getSkills(), resolveModelScopeWithDiagnostics, findInitialModel,
//   loadExtensionFromFactory + createExtensionRuntime (the MCP-enable flag the adapter computes).
// What is mirrored (not exported by pi 1.8.0), marked MIRROR below:
//   1. main.js createRuntime: the projectTrusted pre-value and the decision to resolve trust in reload (6 lines).
//   2. main.js buildSessionOptions: the scoped-model branch (saved default if in scope, else the first scoped model).
// Not modelled: --model/--provider/--models CLI flags (the harness models a plain `pi` start), session restore
// (a fresh session; createAgentSession only restores a model when the session has messages), interactive prompts.
// Secrets: pi's code reads auth.json inside the harness sandbox; only booleans (has configured auth) and names leave
// this process, never a value. The trust store runs on a scratch COPY of trust.json, so a handler's `remember`
// cannot write the agent dir.
// usage: node pi_startup.mjs <piPackageDir> <cwd> <agentDir>
import { existsSync, copyFileSync, mkdtempSync, rmSync, readFileSync, writeSync } from "node:fs";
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
process.env.PI_OFFLINE = "1";
const [pk, cwd, agentDir] = process.argv.slice(2);
const d = pk + "/dist";
const { SettingsManager } = await import(d + "/core/settings-manager.js");
const { ProjectTrustStore, hasTrustRequiringProjectResources } = await import(d + "/core/trust-manager.js");
const { resolveProjectTrusted } = await import(d + "/core/project-trust.js");
const { createProjectTrustContext } = await import(d + "/cli/project-trust.js");
const { builtInExtensions } = await import(d + "/extensions/index.js");
const { createAgentSessionServices } = await import(d + "/core/agent-session-services.js");
const { findInitialModel, resolveModelScopeWithDiagnostics } = await import(d + "/core/model-resolver.js");
const L = await import(d + "/core/extensions/loader.js");
const { createEventBus } = await import(d + "/core/event-bus.js");

const scratch = mkdtempSync(join(tmpdir(), "pi_startup_trust_"));
let result;
try {
  if (existsSync(join(agentDir, "trust.json"))) copyFileSync(join(agentDir, "trust.json"), join(scratch, "trust.json"));
  const trustStore = new ProjectTrustStore(scratch);
  const startupSettingsManager = SettingsManager.create(cwd, agentDir);
  // MIRROR 1 (main.js createRuntime, no CLI trust override, initial runtime)
  const hasTR = hasTrustRequiringProjectResources(cwd);
  const shouldResolve = hasTR;
  const pre = shouldResolve ? false : (trustStore.get(cwd) ?? !hasTR);
  let resolvedVia = shouldResolve ? "resolveProjectTrusted" : "pre-value";
  const settingsManager = SettingsManager.create(cwd, agentDir, { projectTrusted: pre });
  const trustDiag = [];
  const services = await createAgentSessionServices({
    cwd, agentDir, settingsManager,
    resourceLoaderOptions: { extensionFactories: [...builtInExtensions] },
    resourceLoaderReloadOptions: shouldResolve ? { resolveProjectTrust: async ({ extensionsResult }) => resolveProjectTrusted({
      cwd, trustStore, trustOverride: undefined, defaultProjectTrust: startupSettingsManager.getDefaultProjectTrust(), extensionsResult,
      projectTrustContext: createProjectTrustContext({ cwd, mode: "print", settingsManager: startupSettingsManager, hasUI: false }),
      onExtensionError: (m) => trustDiag.push(m) }) } : undefined,
  });
  const sm = services.settingsManager, rt = services.modelRuntime, rl = services.resourceLoader;
  const ext = rl.getExtensions();
  const meta = rl.resourceMetadataByPath ?? new Map();
  const pmIdent = (src, scope) => { try { return rl.packageManager.getPackageIdentity(src, scope); } catch { return null; } };
  const loaded = ext.extensions.map((e) => {
    const m = meta.get(e.path) ?? {};
    const root = m.packageRoot ?? null;
    let pkgName = null, pkgVersion = null;
    if (root) { try { const pj = JSON.parse(readFileSync(join(root, "package.json"), "utf8")); pkgName = pj.name ?? null; pkgVersion = pj.version ?? null; } catch {} }
    return { path: e.path, packageRoot: root, packageName: pkgName, packageVersion: pkgVersion, source: m.source ?? null, scope: m.scope ?? null,
      identity: m.source && !["local", "builtin", "auto"].includes(m.source) ? pmIdent(m.source, m.scope) : null };
  });
  const skills = rl.getSkills();
  // the startup model: MIRROR 2 (main.js buildSessionOptions scoped branch), else pi's findInitialModel (sdk.js fresh session)
  const pats = sm.getEnabledModels();
  const scope = pats && pats.length ? await resolveModelScopeWithDiagnostics(pats, rt, { signal: AbortSignal.timeout(15000) }) : { scopedModels: [], diagnostics: [] };
  const sp = sm.getDefaultProvider() ?? null, sid = sm.getDefaultModel() ?? null;  // MIRROR 2 input: the saved default, used only as pi's own branches use it
  let model, via;
  if (scope.scopedModels.length > 0) {
    const saved = sp && sid ? rt.getModel(sp, sid) : undefined;
    const inScope = saved ? scope.scopedModels.find((s) => s.model.provider === saved.provider && s.model.id === saved.id) : undefined;
    model = (inScope ?? scope.scopedModels[0]).model; via = inScope ? "scoped:saved-default" : "scoped:first";
  } else {
    const r = await findInitialModel({ scopedModels: [], isContinuing: false, defaultProvider: sp ?? undefined, defaultModelId: sid ?? undefined,
      defaultThinkingLevel: sm.getDefaultThinkingLevel(), modelThinkingLevels: sm.getAllModelThinkingLevels(), modelRuntime: rt });
    model = r.model; via = model && sp && sid && model.provider === sp && model.id === sid ? "findInitialModel:saved-default" : "findInitialModel:fallback";
  }
  // the adapter computes piSupportsMcp(pi) = typeof pi.registerMcpServer === "function"; read it on pi's real API object
  let mcpFlag = null;
  await L.loadExtensionFromFactory((pi) => { mcpFlag = typeof pi.registerMcpServer === "function"; }, cwd, createEventBus(), L.createExtensionRuntime());
  result = {
    mode: "print", trusted: sm.isProjectTrusted ? sm.isProjectTrusted() : null, trust_resolved_via: resolvedVia,
    defaultProjectTrust: startupSettingsManager.getDefaultProjectTrust() ?? null, trust_diagnostics: trustDiag,
    builtins: builtInExtensions.map((e) => e.name),
    extensions_loaded: loaded, extension_errors: ext.errors.map((x) => ({ path: x.path, error: String(x.error).split("\n")[0].slice(0, 200) })),
    skills: skills.skills.length,
    skill_diagnostics: skills.diagnostics.map((x) => ({ type: x.type, message: String(x.message).split("\n")[0], path: x.path ?? null, collision: x.collision ? { name: x.collision.name } : null })),
    model: { configured: sp && sid ? sp + "/" + sid : null, via, provider: model?.provider ?? null, id: model?.id ?? null, baseUrl: model?.baseUrl ?? null,
      api: model?.api ?? null, has_configured_auth: model ? rt.hasConfiguredAuth(model.provider) : false, enabled_models: pats ?? [] },
    scope_diagnostics: (scope.diagnostics ?? []).map((x) => String(x.message ?? x).split("\n")[0]),
    services_diagnostics: services.diagnostics.map((x) => ({ type: x.type, message: String(x.message).split("\n")[0].slice(0, 200) })),
    mcp_enabled_flag: mcpFlag,
  };
} finally {
  if (scratch.startsWith(join(tmpdir(), "pi_startup_trust_"))) rmSync(scratch, { recursive: true, force: true });
}
emitResult(result);

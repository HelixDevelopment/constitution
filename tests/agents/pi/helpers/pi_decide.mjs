// Read-only calls into pi 1.8.0's OWN decision functions (no copies). PI_OFFLINE=1: no install, no network.
// Run it inside the harness sandbox (bwrap overlay on $HOME, see pi_live_matrix.py): pi's SettingsManager and
// trust store take transient lock directories in the agent dir; in the sandbox those land in the overlay upper dir.
// usage:
//   node pi_decide.mjs resolve <pk> <cwd> <agentDir> [source...]   -> pi's DefaultPackageManager.resolve() + identities
//   node pi_decide.mjs default <pk> <cwd> <agentDir>               -> pi's SettingsManager effective defaultProvider/defaultModel
//   node pi_decide.mjs route   <pk> <agentDir> <provider> <model>  -> pi's ModelRuntime.getModel(): baseUrl, api, provider
//   node pi_decide.mjs authnames <pk> <authPath>                   -> pi's ReadOnlyAuthStorage.list(): provider ids + types only
import { piTrust } from "./pi_trust.mjs";
import { join } from "node:path";
process.env.PI_OFFLINE = "1";
const [cmd, pk, ...rest] = process.argv.slice(2);
const out = (o) => console.log(JSON.stringify(o));

if (cmd === "resolve") {
  const [cwd, agentDir, ...sources] = rest;
  const { DefaultPackageManager } = await import(pk + "/dist/core/package-manager.js");
  const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
  const { builtInExtensions } = await import(pk + "/dist/extensions/index.js");
  const { isBuiltinExtension } = await import(pk + "/dist/core/resource-loader.js");
  const tr = await piTrust(pk, cwd, agentDir);
  const sm = SettingsManager.create(cwd, agentDir, { projectTrusted: tr.trusted });
  // the CLI passes builtInExtensions as extension factories; the resource loader keeps the builtin ones by name (main.js, resource-loader.js)
  const builtins = builtInExtensions.filter(isBuiltinExtension).map((e) => e.name);
  const pm = new DefaultPackageManager({ cwd, agentDir, settingsManager: sm, builtinExtensions: builtins });
  const r = await pm.resolve();
  const ident = (s, scope) => { try { return pm.getPackageIdentity(s, scope); } catch { return null; } };
  out({ trusted: tr.trusted, defaultProjectTrust: tr.defaultProjectTrust, mode: "print", builtins,
    extensions: r.extensions.map((e) => ({ path: e.path, enabled: e.enabled === true, source: e.metadata?.source ?? null,
      scope: e.metadata?.scope ?? null, origin: e.metadata?.origin ?? null, packageRoot: e.metadata?.packageRoot ?? null,
      identity: e.metadata?.source && !["local", "builtin", "auto"].includes(e.metadata.source) ? ident(e.metadata.source, e.metadata.scope) : null })),
    identities: Object.fromEntries(sources.map((s) => [s, ident(s, "user")])),
    installFailures: (r.installFailures ?? []).map((f) => ({ source: f.source ?? null, scope: f.scope ?? null })) });
} else if (cmd === "default") {
  const [cwd, agentDir] = rest;
  const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
  const tr = await piTrust(pk, cwd, agentDir);
  const sm = SettingsManager.create(cwd, agentDir, { projectTrusted: tr.trusted });
  out({ trusted: tr.trusted, defaultProvider: sm.getDefaultProvider() ?? null, defaultModel: sm.getDefaultModel() ?? null });
} else if (cmd === "route") {
  const [agentDir, provider, model] = rest;
  const { ModelRuntime } = await import(pk + "/dist/core/model-runtime.js");
  const { AuthStorage } = await import(pk + "/dist/core/auth-storage.js");
  const { InMemoryCodingAgentModelsStore } = await import(pk + "/dist/core/models-store.js");
  // in-memory credentials and models store: no credential is read, nothing is persisted; models.json is pi's own config layer
  const rt = await ModelRuntime.create({ credentials: AuthStorage.inMemory(), modelsPath: join(agentDir, "models.json"),
    modelsStore: new InMemoryCodingAgentModelsStore(), refreshOnCreate: false });
  const m = rt.getModel(provider, model);
  out({ provider, model, known_provider: rt.providerIds().has(provider), found: !!m,
    baseUrl: m?.baseUrl ?? null, api: m?.api ?? null, model_provider: m?.provider ?? null });
} else if (cmd === "authnames") {
  const [authPath] = rest;
  const { ReadOnlyAuthStorage } = await import(pk + "/dist/core/auth-storage.js");
  // pi's read-only storage; only provider ids and credential types leave this process, never a value
  const list = await new ReadOnlyAuthStorage(authPath).list();
  out({ providers: list.map((c) => ({ id: c.providerId, type: c.type })) });
} else {
  console.error("unknown subcommand"); process.exit(64);
}

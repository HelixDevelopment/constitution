// Read-only: pi's startup skill path = DefaultResourceLoader with pi's OWN trust decision (helpers/pi_trust.mjs).
// Limits (stated in the output): skills contributed by extensions at runtime (e.g. pi-mcp-adapter claudePlugins
// via resources_discover) are not loaded here (noExtensions); print mode only.
// usage: node skill_diag.mjs <packageDir> <cwd> <agentDir> <ignored> [additionalSkillPath...]
import { piTrust } from "./pi_trust.mjs";
process.env.PI_OFFLINE = "1";
const [pk, cwd, agentDir, _ign, ...extra] = process.argv.slice(2);
const { DefaultResourceLoader } = await import(pk + "/dist/core/resource-loader.js");
const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
const tr = await piTrust(pk, cwd, agentDir);
const ld = new DefaultResourceLoader({ cwd, agentDir, settingsManager: SettingsManager.create(cwd, agentDir, { projectTrusted: tr.trusted }),
  additionalSkillPaths: extra, noExtensions: true, noPromptTemplates: true, noThemes: true, noContextFiles: true });
await ld.reload(); const r = ld.getSkills();
console.log(JSON.stringify({ skills: r.skills.length, trusted: tr.trusted, defaultProjectTrust: tr.defaultProjectTrust, mode: "print",
  limits: ["extension-contributed skills not loaded (noExtensions)"],
  diagnostics: r.diagnostics.map(x => ({ type: x.type, message: String(x.message).split("\n")[0], path: x.path, collision: x.collision ? { name: x.collision.name } : null })) }));

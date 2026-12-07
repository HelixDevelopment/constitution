// Read-only: pi's startup skill path = DefaultResourceLoader (project trust from <agentDir>/trust.json,
// nearest ancestor, missing => untrusted; ~/.agents/skills, package skills, settings.skills). No extensions, no model call.
// usage: node skill_diag.mjs <packageDir> <cwd> <agentDir> <ignored> [additionalSkillPath...]
import { existsSync, readFileSync, realpathSync } from "node:fs"; import { dirname } from "node:path";
process.env.PI_OFFLINE = "1";
const [pk, cwd, agentDir, _ign, ...extra] = process.argv.slice(2);
const { DefaultResourceLoader } = await import(pk + "/dist/core/resource-loader.js");
const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
const tf = agentDir + "/trust.json"; const trust = existsSync(tf) ? JSON.parse(readFileSync(tf, "utf8")) : {};
let d = realpathSync(cwd), t = false;
for (;;) { if (trust[d] === true || trust[d] === false) { t = trust[d]; break; } const p = dirname(d); if (p === d) break; d = p; }
const ld = new DefaultResourceLoader({ cwd, agentDir, settingsManager: SettingsManager.create(cwd, agentDir, { projectTrusted: t }),
  additionalSkillPaths: extra, noExtensions: true, noPromptTemplates: true, noThemes: true, noContextFiles: true });
await ld.reload(); const r = ld.getSkills();
console.log(JSON.stringify({ skills: r.skills.length, trusted: t, diagnostics: r.diagnostics.map(x => ({ type: x.type, message: String(x.message).split("\n")[0], path: x.path, collision: x.collision ? { name: x.collision.name } : null })) }));

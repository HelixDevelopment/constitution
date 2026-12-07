// Read-only: pi's OWN loadSkills (the real skill-diagnostic path); no extensions, no model call.
// usage: node skill_diag.mjs <packageDir> <cwd> <agentDir> <includeDefaults:0|1> [extraSkillPath...]
const [pk, cwd, agentDir, defaults, ...extra] = process.argv.slice(2);
const { loadSkills } = await import(pk + "/dist/core/skills.js");
const r = loadSkills({ cwd, agentDir, skillPaths: extra, includeDefaults: defaults === "1" });
console.log(JSON.stringify({ skills: r.skills.length, diagnostics: r.diagnostics.map(d => ({ type: d.type, message: String(d.message).split("\n")[0], path: d.path, collision: d.collision ? { name: d.collision.name, winner: d.collision.winnerPath, loser: d.collision.loserPath } : null })) }));

// Read-only: pi-mcp-adapter's own resolution + its own project trust gate (applyProjectServerTrust, non-interactive)
// + its own isServerDisabled; project trust from pi's own resolveProjectTrusted (helpers/pi_trust.mjs).
// MCP-enabled flag: passed in by the caller. It is the value the adapter computes, `typeof pi.registerMcpServer ===
// "function"`, read on pi's real extension API object by helpers/pi_startup.mjs (loadExtensionFromFactory); no
// string search in pi's sources (round-5 finding F). Print mode only.
// usage: node mcp_resolve.mjs <adapterDir> <cwd> <piPackageDir> <mcpFlag: true|false>
import { piTrust } from "./pi_trust.mjs";
const [dir, cwd, pk, flag] = process.argv.slice(2);
if (flag !== "true" && flag !== "false") { console.error("mcpFlag must be true or false"); process.exit(64); }
const agentDir = process.env.PI_CODING_AGENT_DIR;
const config = await import(dir + "/dist/config.js");
const trustMod = await import(dir + "/dist/project-server-trust.js");
const types = await import(dir + "/dist/types.js");
const supports = flag === "true";
config.setPiMcpConfigEnabled(supports);
const tr = await piTrust(pk, cwd, agentDir);
const loaded = config.loadMcpConfigWithSources(undefined, cwd);
const ctx = { cwd, isProjectTrusted: () => tr.trusted, hasUI: false, mode: "print", ui: { select: async () => { throw new Error("no prompt"); } } };
const r = await trustMod.applyProjectServerTrust(loaded, ctx);
const servers = {};
for (const [k, v] of Object.entries(r.config.mcpServers ?? {})) servers[k] = { disabled: types.isServerDisabled(v) === true, blocked: r.blockedServers.get(k)?.reason ?? null };
console.log(JSON.stringify({ trusted: tr.trusted, defaultProjectTrust: tr.defaultProjectTrust, mcp_enabled: supports, mode: "print", servers }));

// Read-only: pi-mcp-adapter's own resolution + its own project trust gate (applyProjectServerTrust, non-interactive)
// + its own isServerDisabled; project trust from pi's own resolveProjectTrusted (helpers/pi_trust.mjs).
// MCP-enabled flag: the adapter computes `typeof pi.registerMcpServer === "function"`; pi 1.8.0's extension
// loader is checked for registerMcpServer (tripwire) instead of hardcoding true. Print mode only.
// usage: node mcp_resolve.mjs <adapterDir> <cwd> <piPackageDir>
import { readFileSync } from "node:fs";
import { piTrust } from "./pi_trust.mjs";
const [dir, cwd, pk] = process.argv.slice(2);
const agentDir = process.env.PI_CODING_AGENT_DIR;
const config = await import(dir + "/dist/config.js");
const trustMod = await import(dir + "/dist/project-server-trust.js");
const types = await import(dir + "/dist/types.js");
const supports = readFileSync(pk + "/dist/core/extensions/loader.js", "utf8").includes("registerMcpServer");
config.setPiMcpConfigEnabled(supports);
const tr = await piTrust(pk, cwd, agentDir);
const loaded = config.loadMcpConfigWithSources(undefined, cwd);
const ctx = { cwd, isProjectTrusted: () => tr.trusted, hasUI: false, mode: "print", ui: { select: async () => { throw new Error("no prompt"); } } };
const r = await trustMod.applyProjectServerTrust(loaded, ctx);
const servers = {};
for (const [k, v] of Object.entries(r.config.mcpServers ?? {})) servers[k] = { disabled: types.isServerDisabled(v) === true, blocked: r.blockedServers.get(k)?.reason ?? null };
console.log(JSON.stringify({ trusted: tr.trusted, defaultProjectTrust: tr.defaultProjectTrust, mcp_enabled: supports, mode: "print", servers }));

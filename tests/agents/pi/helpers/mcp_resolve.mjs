// Read-only: pi-mcp-adapter's own resolution + its own project trust gate (applyProjectServerTrust, non-interactive)
// + its own isServerDisabled. Trust from $PI_CODING_AGENT_DIR/trust.json (nearest ancestor; missing => untrusted).
// usage: node mcp_resolve.mjs <adapterDir> <cwd>
import { existsSync, readFileSync, realpathSync } from "node:fs"; import { dirname } from "node:path";
const [dir, cwd] = process.argv.slice(2);
const config = await import(dir + "/dist/config.js");
const trustMod = await import(dir + "/dist/project-server-trust.js");
const types = await import(dir + "/dist/types.js");
config.setPiMcpConfigEnabled(true);
const tf = (process.env.PI_CODING_AGENT_DIR || "") + "/trust.json";
const trust = existsSync(tf) ? JSON.parse(readFileSync(tf, "utf8")) : {};
let d = realpathSync(cwd), t = false;
for (;;) { if (trust[d] === true || trust[d] === false) { t = trust[d]; break; } const p = dirname(d); if (p === d) break; d = p; }
const loaded = config.loadMcpConfigWithSources(undefined, cwd);
const ctx = { cwd, isProjectTrusted: () => t, hasUI: false, mode: "print", ui: { select: async () => { throw new Error("no prompt"); } } };
const r = await trustMod.applyProjectServerTrust(loaded, ctx);
const servers = {};
for (const [k, v] of Object.entries(r.config.mcpServers ?? {})) servers[k] = { disabled: types.isServerDisabled(v) === true, blocked: r.blockedServers.get(k)?.reason ?? null };
console.log(JSON.stringify({ trusted: t, servers }));

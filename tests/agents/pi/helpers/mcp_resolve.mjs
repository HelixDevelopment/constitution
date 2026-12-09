// Read-only: pi-mcp-adapter's own resolution + its own project trust gate (applyProjectServerTrust, non-interactive)
// + its own isServerDisabled. Project trust is NOT decided here: the caller passes the value pi's own startup resolved
// (helpers/pi_startup.mjs, resolveProjectTrust with the pre-trust extension set), so the adapter gate and the startup
// verdicts read ONE trust decision (round-2 finding RC8; the former second source helpers/pi_trust.mjs is removed).
// MCP-enabled flag: passed in by the caller. It is the value the adapter computes, `typeof pi.registerMcpServer ===
// "function"`, read on pi's real extension API object by helpers/pi_startup.mjs (loadExtensionFromFactory).
// Print mode only. The output echoes the trust value it used, so the caller can prove which trust the gate applied.
// usage: node mcp_resolve.mjs <adapterDir> <cwd> <mcpFlag: true|false> <trusted: true|false>
const [dir, cwd, flag, trusted] = process.argv.slice(2);
if (flag !== "true" && flag !== "false") { console.error("mcpFlag must be true or false"); process.exit(64); }
if (trusted !== "true" && trusted !== "false") { console.error("trusted must be true or false"); process.exit(64); }
const config = await import(dir + "/dist/config.js");
const trustMod = await import(dir + "/dist/project-server-trust.js");
const types = await import(dir + "/dist/types.js");
const supports = flag === "true";
const tr = trusted === "true";
config.setPiMcpConfigEnabled(supports);
const loaded = config.loadMcpConfigWithSources(undefined, cwd);
const ctx = { cwd, isProjectTrusted: () => tr, hasUI: false, mode: "print", ui: { select: async () => { throw new Error("no prompt"); } } };
const r = await trustMod.applyProjectServerTrust(loaded, ctx);
const servers = {};
for (const [k, v] of Object.entries(r.config.mcpServers ?? {})) servers[k] = { disabled: types.isServerDisabled(v) === true, blocked: r.blockedServers.get(k)?.reason ?? null };
console.log(JSON.stringify({ trusted: tr, mcp_enabled: supports, mode: "print", servers }));

// Read-only: resolve MCP servers through pi-mcp-adapter's OWN config code (all its sources) for a cwd.
// usage: node mcp_resolve.mjs <adapterDir> <cwd>
const [dir, cwd] = process.argv.slice(2);
const config = await import(dir + "/dist/config.js");
config.setPiMcpConfigEnabled(true);
const loaded = config.loadMcpConfigWithSources(undefined, cwd);
const out = {};
for (const [k, v] of Object.entries(loaded.config?.mcpServers ?? {})) out[k] = { disabled: !!(v && (v.disabled === true || v.enabled === false)) };
console.log(JSON.stringify({ servers: out }));

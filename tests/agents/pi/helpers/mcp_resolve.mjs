// Read-only: pi-mcp-adapter's own resolution + its own project trust gate (applyProjectServerTrust, non-interactive)
// + its own isServerDisabled. Project trust is NOT decided here: the caller passes the value pi's own startup resolved
// (helpers/pi_startup.mjs, resolveProjectTrust with the pre-trust extension set), so the adapter gate and the startup
// verdicts read ONE trust decision (the former second trust source helpers/pi_trust.mjs is removed).
// MCP-enabled flag: passed in by the caller. It is the value the adapter computes, `typeof pi.registerMcpServer ===
// "function"`, read on pi's real extension API object by helpers/pi_startup.mjs (loadExtensionFromFactory).
// Print mode only. The output echoes the trust value it used, so the caller can prove which trust the gate applied.
// usage: node mcp_resolve.mjs <adapterDir> <cwd> <mcpFlag: true|false> <trusted: true|false>
import { writeSync } from "node:fs";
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
emitResult({ trusted: tr, mcp_enabled: supports, mode: "print", servers });

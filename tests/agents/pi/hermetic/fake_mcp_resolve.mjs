// UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)): stands in for helpers/mcp_resolve.mjs (pi-mcp-adapter's resolution and its
// project-trust gate) in the hermetic logic suite only. It is NEVER evidence about the adapter or pi.
// For the agent dir named world.real_agent it answers from world.mcp_real ({servers, trusted_echo}); for any other agent dir
// it emulates the gate on <cwd>/.pi/mcp.json or <cwd>/.mcp.json with <agentDir>/mcp-adapter.json settings.projectServers:
// trusted + "allow" -> not blocked, trusted otherwise -> "approval-required", untrusted -> "untrusted".
// world.break "mcp_gate" (never block) and "mcp_echo" (echo the opposite trust on needles) must make the harness go BLIND.
// usage: node fake_mcp_resolve.mjs <adapterDir> <cwd> <mcpFlag: true|false> <trusted: true|false>
import { existsSync, readFileSync, realpathSync, writeSync } from "node:fs";
import { join } from "node:path";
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
const [, cwd, flag, trusted] = process.argv.slice(2);
if (flag !== "true" && flag !== "false") process.exit(64);
if (trusted !== "true" && trusted !== "false") process.exit(64);
const W = JSON.parse(readFileSync(process.env.PI_FAKE_WORLD, "utf8"));
const agentDir = process.env.PI_CODING_AGENT_DIR;
const rp = (x) => { try { return realpathSync(x); } catch { return x; } };
const rj = (p, d) => { try { return JSON.parse(readFileSync(p, "utf8")); } catch { return d; } };
const tr = trusted === "true";
if (W.real_agent && rp(agentDir) === rp(W.real_agent)) {
  const m = W.mcp_real ?? { servers: {} };
  emitResult({ trusted: "trusted_echo" in m ? m.trusted_echo : tr, mcp_enabled: flag === "true", mode: "print", servers: m.servers ?? {} });
}
const f = existsSync(join(cwd, ".pi/mcp.json")) ? join(cwd, ".pi/mcp.json") : join(cwd, ".mcp.json");
const cfg = rj(f, { mcpServers: {} });
const allow = rj(join(agentDir, "mcp-adapter.json"), {}).settings?.projectServers === "allow";
const servers = {};
for (const k of Object.keys(cfg.mcpServers ?? {})) servers[k] = { disabled: false, blocked: W.break === "mcp_gate" ? null : tr ? (allow ? null : "approval-required") : "untrusted" };
emitResult({ trusted: W.break === "mcp_echo" ? !tr : tr, mcp_enabled: flag === "true", mode: "print", servers });

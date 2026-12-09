// UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)): stands in for helpers/mcp_resolve.mjs (pi-mcp-adapter's resolution and its
// project-trust gate) in the hermetic logic suite only. It is NEVER evidence about the adapter or pi.
// For the agent dir named world.real_agent it answers from world.mcp_real ({servers, trusted_echo}); for any other agent dir
// it emulates the gate on <cwd>/.pi/mcp.json or <cwd>/.mcp.json with <agentDir>/mcp-adapter.json settings.projectServers:
// trusted + "allow" -> not blocked, trusted otherwise -> "approval-required", untrusted -> "untrusted".
// world.break "mcp_gate" (never block) and "mcp_echo" (echo the opposite trust on needles) must make the harness go BLIND.
// usage: node fake_mcp_resolve.mjs <adapterDir> <cwd> <mcpFlag: true|false> <trusted: true|false>
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { join } from "node:path";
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
  console.log(JSON.stringify({ trusted: "trusted_echo" in m ? m.trusted_echo : tr, mcp_enabled: flag === "true", mode: "print", servers: m.servers ?? {} }));
  process.exit(0);
}
const f = existsSync(join(cwd, ".pi/mcp.json")) ? join(cwd, ".pi/mcp.json") : join(cwd, ".mcp.json");
const cfg = rj(f, { mcpServers: {} });
const allow = rj(join(agentDir, "mcp-adapter.json"), {}).settings?.projectServers === "allow";
const servers = {};
for (const k of Object.keys(cfg.mcpServers ?? {})) servers[k] = { disabled: false, blocked: W.break === "mcp_gate" ? null : tr ? (allow ? null : "approval-required") : "untrusted" };
console.log(JSON.stringify({ trusted: W.break === "mcp_echo" ? !tr : tr, mcp_enabled: flag === "true", mode: "print", servers }));

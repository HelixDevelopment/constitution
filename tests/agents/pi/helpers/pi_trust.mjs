// Shared: pi's OWN project-trust decision (resolveProjectTrusted, incl. the default-trusted branch and
// settings.defaultProjectTrust), print mode. ProjectTrustStore.get takes a lock file, so the store runs on a
// SCRATCH COPY of <agentDir>/trust.json in a private mkdtemp dir; the agent dir is never written.
import { existsSync, copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
export async function piTrust(pk, cwd, agentDir) {
  process.env.PI_OFFLINE = "1";
  const { ProjectTrustStore } = await import(pk + "/dist/core/trust-manager.js");
  const { resolveProjectTrusted } = await import(pk + "/dist/core/project-trust.js");
  const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
  const scratch = mkdtempSync(join(tmpdir(), "pi_trust_scratch_"));
  try {
    if (existsSync(agentDir + "/trust.json")) copyFileSync(agentDir + "/trust.json", scratch + "/trust.json");
    const startup = SettingsManager.create(cwd, agentDir, { projectTrusted: false });
    const dflt = startup.getDefaultProjectTrust();
    const trusted = await resolveProjectTrusted({ cwd, trustStore: new ProjectTrustStore(scratch), trustOverride: undefined,
      defaultProjectTrust: dflt, extensionsResult: undefined, projectTrustContext: { hasUI: false, mode: "print" } });
    return { trusted, defaultProjectTrust: dflt ?? null };
  } finally {
    if (scratch.startsWith(join(tmpdir(), "pi_trust_scratch_"))) rmSync(scratch, { recursive: true, force: true });
  }
}

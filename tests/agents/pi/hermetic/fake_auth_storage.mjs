// UNIT-CLASS TEST DOUBLE (§11.4.289(C)(2)): copied by the hermetic suite to <fake package>/dist/core/auth-storage.js.
// Provider names come from the world file; no credential exists anywhere in the fixture.
import { readFileSync } from "node:fs";
export class ReadOnlyAuthStorage {
  constructor(p) { this.p = p; }
  async list() { const w = JSON.parse(readFileSync(process.env.PI_FAKE_WORLD, "utf8")); return Object.keys(w.auth ?? {}).map((k) => ({ providerId: k, type: "api_key" })); }
}

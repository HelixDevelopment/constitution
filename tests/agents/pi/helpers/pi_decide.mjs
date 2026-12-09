// Read-only call into pi 1.8.0's OWN read-only credential store. Everything else the harness decides from pi's startup
// path (helpers/pi_startup.mjs); the former resolve / default / route subcommands evaluated parts of pi's decisions and
// were removed: they evaluated parts of pi's decisions instead of pi's own startup path.
// usage:
//   node pi_decide.mjs authnames <pk> <authPath>   -> pi's ReadOnlyAuthStorage.list(): provider ids + types only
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
process.env.PI_OFFLINE = "1";
const [cmd, pk, ...rest] = process.argv.slice(2);
if (cmd === "authnames") {
  const [authPath] = rest;
  const { ReadOnlyAuthStorage } = await import(pk + "/dist/core/auth-storage.js");
  // pi's read-only storage; only provider ids and credential types leave this process, never a value
  const list = await new ReadOnlyAuthStorage(authPath).list();
  emitResult({ providers: list.map((c) => ({ id: c.providerId, type: c.type })) });
} else {
  console.error("unknown subcommand"); process.exit(64);
}

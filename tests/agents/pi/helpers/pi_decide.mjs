// Read-only call into pi 1.8.0's OWN read-only credential store. Everything else the harness decides from pi's startup
// path (helpers/pi_startup.mjs); the former resolve / default / route subcommands evaluated parts of pi's decisions and
// were removed (round-5 findings C and D).
// usage:
//   node pi_decide.mjs authnames <pk> <authPath>   -> pi's ReadOnlyAuthStorage.list(): provider ids + types only
process.env.PI_OFFLINE = "1";
const [cmd, pk, ...rest] = process.argv.slice(2);
if (cmd === "authnames") {
  const [authPath] = rest;
  const { ReadOnlyAuthStorage } = await import(pk + "/dist/core/auth-storage.js");
  // pi's read-only storage; only provider ids and credential types leave this process, never a value
  const list = await new ReadOnlyAuthStorage(authPath).list();
  console.log(JSON.stringify({ providers: list.map((c) => ({ id: c.providerId, type: c.type })) }));
} else {
  console.error("unknown subcommand"); process.exit(64);
}

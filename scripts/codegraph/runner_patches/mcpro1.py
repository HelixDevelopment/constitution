"""mcpro1 — READ-ONLY CodeGraph runner for MCP serving. Never used for init/index/sync.

Why (measured, measured on stock v1.6.0): `codegraph serve --mcp` is NOT
read-only. (1) mcp/engine.js runs `catchUpSync()` = `cg.sync()` unconditionally at
startup (a write path; only the file WATCHER has an env kill switch) and starts a file
watcher; (2) every `DatabaseConnection.open()` runs migrations, `healBulkNodeLoad`,
`healBulkSecondaryIndexes` (DDL: recreates deliberately-dropped bulk indexes) and
`healOversizedWal`; (3) `FileLock.acquire()` treats a lock whose MTIME is older than 2
minutes as stale REGARDLESS of the holder PID and unlinks it — so a stock MCP server
started next to a live bulk indexer steals its lock and syncs concurrently; (4) the
default mode spawns a detached daemon per project (daemon.pid/log/sock + up to 16
workers that each run the full heal-writing open). No stock env var or flag prevents
(1)-(3).

This patch makes the runner INCAPABLE of mutating a project (unconditionally — no env
gate, so a missing/typoed variable cannot re-enable a writer), anchor by anchor:
  db/index.js   static open(dbPath)      -> createDatabase(dbPath,{readOnly:true}) (fd O_RDONLY),
                                            PRAGMA query_only=ON, smaller page cache, NO
                                            migrations/heals; schema older than this build =>
                                            throw (never migrate). Stock body kept verbatim
                                            (unreachable) as helixLegacyOpen.
  db/index.js   static initialize(dbPath) -> throw (cannot create a database).
  utils.js      FileLock.acquire()        -> throw   (no write lock, no stale-lock unlink)
  utils.js      FileLock.release()        -> no-op   (never unlinks a lock file)
  mcp/engine.js startWatching()           -> no-op + one stderr notice (contains 'read-only')
  mcp/engine.js catchUpSync()             -> no-op
  mcp/engine.js MCPEngine option defaults -> readOnly:true, watch:false, queryPool:false on SHAPE C (>= 1.6.4),
                                            i.e. EVERY engine in this runner is read-only whatever the
                                            construction site asks for (closes the class: upstream gates the
                                            writer lock, the query pool, startWatching() and catchUpSync()
                                            on exactly these options, and 1.6.4 added an `onWorkBegins`
                                            liveness watchdog to startDirect()'s construction)
  mcp/index.js  daemonOptOutSet()         -> always true (direct mode; no daemon, no daemon files). On
                                            SHAPE C (>= 1.6.4) the declaration MOVED to mcp/daemon-paths.js
                                            and is patched there, where index.js and hook-client.js call it
  bin/codegraph.js  CLI allowlist         -> only `serve --mcp`, `status`, --version/--help/no-args run;
                                            init/index/sync/uninit/unlock/upgrade/... exit 78 before any
                                            open/lock/delete (MEASURED without this guard: the CLI index subcommand
                                            on this runner DELETED the database — removeDatabaseFiles runs
                                            before initialize() throws).
Layering: the CLI allowlist is the first line for command misuse, RO open/no-op sync/no-daemon
are the operational lines for the MCP server itself; the initialize/FileLock throws are
second-line guards for any path that bypasses the CLI (unit-tested at node level, test R12).
Because open() is the single choke point for every project the tools touch (including a
`projectPath` argument that points at another indexed project), every DB the server can
reach is opened read-only.

Exclusive: the runner key is "<ver>-mcpro1" and the patch is refused when combined with
any writer patch (runner_patches.load). Not part of the default patch set (OPT_IN):
build it explicitly with `fk_index_patch.py --patches mcpro1`.

Fail-closed: every anchor must occur exactly once (PatchPlan.replace_once) and the
package must not already carry the marker.
"""
from .common import PatchPlan, Refuse

PATCH_ID = "mcpro1"
SUMMARY = "READ-ONLY MCP runner: RO db open (no migrate/heal), no watcher/catch-up sync/daemon/write-lock; never for init/index/sync"
DBJS = "lib/dist/db/index.js"
UTILS = "lib/dist/utils.js"
ENGINE = "lib/dist/mcp/engine.js"
MCPIDX = "lib/dist/mcp/index.js"
MCPDP = "lib/dist/mcp/daemon-paths.js"
BIN = "lib/dist/bin/codegraph.js"
MARK = "helix-mcpro1"
TAG = "// helix-mcpro1 (constitution/scripts/codegraph/runner_patches/mcpro1.py)"

OPEN_ANCHOR = "    static open(dbPath) {"
OPEN_NEW = """    static open(dbPath) {
        %s: READ-ONLY open — no migration,
        // no heal, no DDL; the descriptor is O_RDONLY and query_only guards a second time.
        if (!fs.existsSync(dbPath)) {
            throw new Error(`Database not found: ${dbPath}`);
        }
        const { db, backend } = (0, sqlite_adapter_1.createDatabase)(dbPath, { readOnly: true });
        db.pragma('busy_timeout = 5000');
        db.pragma('query_only = ON');
        db.pragma('cache_size = -16000');
        db.pragma('temp_store = MEMORY');
        db.pragma('mmap_size = 268435456');
        const currentVersion = (0, migrations_1.getCurrentVersion)(db);
        if (currentVersion < migrations_1.CURRENT_SCHEMA_VERSION) {
            try {
                db.close();
            }
            catch { /* ignore */ }
            throw new Error(`helix-mcpro1: schema v${currentVersion} is older than v${migrations_1.CURRENT_SCHEMA_VERSION}; a read-only runner cannot migrate`);
        }
        return new DatabaseConnection(db, dbPath, backend);
    }
    static helixLegacyOpen(dbPath) {""".replace("%s", TAG)

INIT_ANCHOR = "    static initialize(dbPath) {"
INIT_NEW = """    static initialize(dbPath) {
        %s: a read-only runner never creates a database.
        throw new Error('helix-mcpro1: read-only runner cannot create a database (init/index need the sanctioned writer runner)');
    }
    static helixLegacyInitialize(dbPath) {""".replace("%s", TAG)

ACQ_ANCHOR = "    acquire() {"
ACQ_NEW = """    acquire() {
        %s: no write lock is ever taken, and a lock file
        // (however old) is never treated as stale and unlinked by this runner.
        console.error('helix-mcpro1: read-only runner cannot acquire the write lock (sync/index need the sanctioned writer runner)');
        throw new Error('helix-mcpro1: read-only runner cannot acquire the write lock');
    }
    helixLegacyAcquire() {""".replace("%s", TAG)

REL_ANCHOR = "    release() {"
REL_NEW = """    release() {
        return; %s: never unlinks a lock file
    }
    helixLegacyRelease() {""".replace("%s", TAG)

WATCH_ANCHOR = "    startWatching() {"
WATCH_NEW = """    startWatching() {
        %s: no file watcher in a read-only runner.
        console.error('[CodeGraph] helix-mcpro1: read-only runner - file watcher and catch-up sync are disabled');
        return;
    }
    helixLegacyStartWatching() {""".replace("%s", TAG)

SYNC_ANCHOR = "    catchUpSync() {"
SYNC_NEW = """    catchUpSync() {
        return; %s: no startup catch-up sync (cg.sync() writes)
    }
    helixLegacyCatchUpSync() {""".replace("%s", TAG)

DAEMON_ANCHOR = "function daemonOptOutSet() {"
CLI_ANCHOR = "    const program = new commander_1.Command();"
CLI_NEW = """    %s: CLI allowlist — this runner is the read-only MCP
    // server; every other command (init/index/sync/uninit/unlock/upgrade/...) is refused BEFORE
    // it can open, lock, delete or rewrite anything.
    {
        const helixArgs = process.argv.slice(2);
        const helixCmd = helixArgs[0];
        const helixOk = helixArgs.length === 0
            || ['--version', '-V', '-v', '--help', '-h', 'help', 'status'].includes(helixCmd)
            || (helixCmd === 'serve' && helixArgs.includes('--mcp'));
        if (!helixOk) {
            console.error(`helix-mcpro1: refusing 'codegraph ${helixArgs.join(' ')}' - this runner is READ-ONLY and only serves 'serve --mcp' (plus status/--version/--help); use the sanctioned writer runner for init/index/sync`);
            process.exit(78);
        }
    }
    const program = new commander_1.Command();""".replace("%s", TAG)

DAEMON_NEW = """function daemonOptOutSet() {
    return true; %s: MCP always direct (no detached daemon, no daemon files in .codegraph/)
}
function helixLegacyDaemonOptOutSet() {""".replace("%s", TAG)

# ---- shape C: CodeGraph >= 1.6.4 (measured 2026-12-04 on the installed v1.6.4) --------------------
# Upstream moved two anchors and left everything else where shape B expects it, so the builder
# refused on exactly these two (measured: "anchor 'daemonOptOutSet -> always direct' occurs 0x in
# lib/dist/mcp/index.js" and DIRECT_ANCHOR_B occurs 0x):
#   mcp/daemon-paths.js  daemonOptOutSet() now LIVES here (exported; index.js and hook-client.js
#                        call it as `(0, daemon_paths_1.daemonOptOutSet)()`), so the "always direct"
#                        guard is patched at its new home. Forcing it true also disables the hook
#                        client's daemon RPC path (hook-client.js: `if (daemonOptOutSet()) return
#                        UNAVAILABLE`), which is what a read-only runner wants.
#   mcp/engine.js        EVERY engine is now forced read-only AT THE CONSTRUCTOR: the caller-facing
#                        option defaults are replaced so `readOnly:true, watch:false, queryPool:false`
#                        hold whatever the construction site asks for. This closes the CLASS (the
#                        1.6.4 startDirect() build grew an `onWorkBegins` liveness watchdog and can
#                        grow more options next release) instead of chasing each construction literal:
#                        engine.js gates the writer lock (`writerLockRoot && !readOnly`), the query
#                        pool (`readOnly || !queryPool`), startWatching() and catchUpSync() on exactly
#                        these options, so a read-only engine cannot watch, sync, pool or lock.
# Shape C keeps every shape-A/B guarantee: the shapes above/below that still occur exactly once are
# applied unchanged; only these two are re-derived. Anything else fails closed (refuse, exit 2).
DAEMON_ANCHOR_C = "function daemonOptOutSet() {"
ENGINE_OPTS_ANCHOR_C = ("        this.opts = { readOnly: opts.readOnly ?? false, watch: opts.watch ?? true, "
                        "queryPool: opts.queryPool ?? false, queryPoolDefaultMax: opts.queryPoolDefaultMax };")
ENGINE_OPTS_NEW_C = ("        this.opts = { readOnly: true, watch: false, queryPool: false, "
                     "queryPoolDefaultMax: opts.queryPoolDefaultMax }; " + TAG +
                     ": EVERY engine in this runner is read-only\\n        // (no writer lock, no query pool, no file watcher, no catch-up sync) whatever the caller asks for")

# ---- shape B: CodeGraph >= 1.6.2 (measured 2026-10-27 on the installed v1.6.2) ---------------------
# Upstream changed the shape in four places; the 1.6.0 anchors above then occur 0x and the builder
# refused ("mcpro1: anchor 'DatabaseConnection.open -> read-only, no migrate/heal' occurs 0x") =>
# no read-only runner => codegraph_mcp.sh exited 5 before the MCP handshake => the harness showed
# "Failed to reconnect to codegraph: MCP error -32000: Connection closed". Shape B keeps every
# guarantee of shape A and closes the two NEW write paths 1.6.2 added to direct mode:
#   db/index.js   open(dbPath, options = {}) now has a NATIVE readOnly option (O_RDONLY fd, returns
#                 before migrations/heals). Forced here for every caller; schema older than this
#                 build still throws (never migrate).
#   mcp/engine.js catchUpSync(afterReopen = false)  -> no-op (signature changed).
#   mcp/index.js  startDirect() took a writer slot (tryAcquireWriterLock => .codegraph/writer.pid)
#                 and built a WRITABLE engine (watcher + catch-up sync + 16-thread query pool);
#                 makeFallbackEngine() did the same. Both now build only MCPEngine({readOnly:true}),
#                 which never claims the writer slot, never watches, never syncs.
# Watcher arming on shape B is TWO cooperating steps (read from the 1.6.2 source, then re-proven by the
# M5 mutant in tests/test_mcp_readonly_mutate.py): engine.startWatching() only creates the project lease;
# the lease's activate() (cg.watch() + the "File watcher active" log + cg.sync()) runs lazily from
# lease.ready(), and the only caller of ready() is engine.catchUpSync(). Both methods are no-ops here, and
# the engine's own `readOnly` option short-circuits both natively, so the hole is closed by three
# independent layers; the M5 mutant must revert all three before the watcher log reappears.
OPEN_ANCHOR_B = "    static open(dbPath, options = {}) {"
OPEN_NEW_B = """    static open(dbPath, options = {}) {
        %s: READ-ONLY open — whatever the caller
        // asks, the descriptor is O_RDONLY (native readOnly path: no migration, no heal, no DDL), and a
        // schema older than this build is refused rather than migrated.
        const helixConn = DatabaseConnection.helixLegacyOpen(dbPath, { ...options, readOnly: true });
        const helixVersion = (0, migrations_1.getCurrentVersion)(helixConn.db);
        if (helixVersion < migrations_1.CURRENT_SCHEMA_VERSION) {
            try {
                helixConn.db.close();
            }
            catch { /* ignore */ }
            throw new Error(`helix-mcpro1: schema v${helixVersion} is older than v${migrations_1.CURRENT_SCHEMA_VERSION}; a read-only runner cannot migrate`);
        }
        return helixConn;
    }
    static helixLegacyOpen(dbPath, options = {}) {""".replace("%s", TAG)

SYNC_ANCHOR_B = "    catchUpSync(afterReopen = false) {"
SYNC_NEW_B = """    catchUpSync(afterReopen = false) {
        return; %s: no startup catch-up sync (cg.sync() writes)
    }
    helixLegacyCatchUpSync(afterReopen = false) {""".replace("%s", TAG)

FALLBACK_ANCHOR_B = "function makeFallbackEngine(root) {"
FALLBACK_NEW_B = """function makeFallbackEngine(root) {
    return readOnlyFallback('helix-mcpro1 read-only runner'); %s: never a writer slot, never a writable engine
}
function helixLegacyMakeFallbackEngine(root) {""".replace("%s", TAG)

WRITER_ANCHOR_B = "        const writerRoot = resolveDaemonRoot(this.projectPath);"
WRITER_NEW_B = ("        const writerRoot = null; " + TAG + ": a read-only runner never claims the "
                "project's writer slot (no .codegraph/writer.pid)")

DIRECT_ANCHOR_B = "        this.engine = new engine_1.MCPEngine({ queryPool: true, queryPoolDefaultMax: DIRECT_QUERY_POOL_MAX });"
DIRECT_NEW_B = ("        this.engine = new engine_1.MCPEngine({ readOnly: true }); " + TAG + ": read-only engine "
                "(no watcher, no catch-up sync, no query pool)")


def _count(view, rel, needle):
    """Occurrences of `needle` in `rel`, or 0 when the file does not exist (a missing optional
    patch site is a shape signal, not a reason to abort with an unreadable-file refusal)."""
    import os
    if not os.path.isfile(os.path.join(view.src, rel)) and rel not in view.edits:
        return 0
    return view.read(rel).count(needle)


def plan(view):
    for rel in (DBJS, UTILS, ENGINE, MCPIDX, BIN, MCPDP):
        if _count(view, rel, MARK):
            raise Refuse(f"mcpro1: {rel} is ALREADY patched — --src must be the pristine package")
    p = PatchPlan(PATCH_ID)
    # Shape B (>= 1.6.2) is recognised by its open() signature; anything else is treated as shape A
    # (1.6.0) and refused by the exactly-once anchors if it matches neither (fail-closed).
    shape_b = view.read(DBJS).count(OPEN_ANCHOR_B) == 1
    # Shape C (>= 1.6.4) is recognised by WHERE the daemon opt-out is declared: still in mcp/index.js
    # (shapes A/B) or moved to mcp/daemon-paths.js (shape C). A package with it nowhere is neither
    # shape, and the daemon anchor then refuses (fail-closed, proven by tests/test_mcpro1_shape.sh S4).
    shape_c = _count(view, MCPIDX, DAEMON_ANCHOR_C) == 0 and _count(view, MCPDP, DAEMON_ANCHOR_C) == 1
    if shape_b:
        p.replace_once(view, DBJS, OPEN_ANCHOR_B, OPEN_NEW_B, "DatabaseConnection.open -> read-only, no migrate/heal")
    else:
        p.replace_once(view, DBJS, OPEN_ANCHOR, OPEN_NEW, "DatabaseConnection.open -> read-only, no migrate/heal")
    p.replace_once(view, DBJS, INIT_ANCHOR, INIT_NEW, "DatabaseConnection.initialize -> throw")
    p.replace_once(view, UTILS, ACQ_ANCHOR, ACQ_NEW, "FileLock.acquire -> throw (no stale-lock unlink)")
    p.replace_once(view, UTILS, REL_ANCHOR, REL_NEW, "FileLock.release -> no-op")
    p.replace_once(view, ENGINE, WATCH_ANCHOR, WATCH_NEW, "MCPEngine.startWatching -> no-op + notice")
    if shape_b:
        p.replace_once(view, ENGINE, SYNC_ANCHOR_B, SYNC_NEW_B, "MCPEngine.catchUpSync -> no-op")
    else:
        p.replace_once(view, ENGINE, SYNC_ANCHOR, SYNC_NEW, "MCPEngine.catchUpSync -> no-op")
    if shape_c:
        p.replace_once(view, MCPDP, DAEMON_ANCHOR_C, DAEMON_NEW, "daemonOptOutSet -> always direct")
        p.replace_once(view, ENGINE, ENGINE_OPTS_ANCHOR_C, ENGINE_OPTS_NEW_C,
                       "MCPEngine options -> every engine read-only (no watch/pool/writer lock)")
    else:
        p.replace_once(view, MCPIDX, DAEMON_ANCHOR, DAEMON_NEW, "daemonOptOutSet -> always direct")
    if shape_b:
        p.replace_once(view, MCPIDX, FALLBACK_ANCHOR_B, FALLBACK_NEW_B, "makeFallbackEngine -> read-only engine only")
        p.replace_once(view, MCPIDX, WRITER_ANCHOR_B, WRITER_NEW_B, "startDirect writer slot -> never claimed")
        if not shape_c:   # shape C closes the engine class in engine.js instead (see ENGINE_OPTS_*_C)
            p.replace_once(view, MCPIDX, DIRECT_ANCHOR_B, DIRECT_NEW_B, "startDirect engine -> MCPEngine({readOnly:true})")
    p.replace_once(view, BIN, CLI_ANCHOR, CLI_NEW, "CLI allowlist (serve --mcp/status/--version/--help only)")
    shape_name = ("C (>=1.6.4: daemon opt-out moved to mcp/daemon-paths.js, every engine forced read-only in "
                   "the constructor)") if shape_c else ("B (>=1.6.2: native readOnly open, writer-slot + "
                                                        "writable-engine paths closed)" if shape_b else "A (1.6.0)")
    p.detail = {"shape": shape_name, "mode": "unconditional read-only (no env gate)", "exclusive": True, "opt_in": True,
                "db_open": "createDatabase(readOnly) + query_only, no migrations/heals",
                "stale_lock_unlink": "removed (FileLock.acquire throws, release no-op)",
                "daemon": "never", "watcher": "never", "catch_up_sync": "never",
                "engine": "read-only enforced at the MCPEngine constructor" if shape_c else "read-only at the construction site"}
    return p
